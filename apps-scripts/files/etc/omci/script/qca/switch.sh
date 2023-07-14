#!/bin/sh

LOG_LVL=${SWITCH_SH_DBG:-3}

. /etc/omci/script/qca/util.sh

MACFILTER_SH=/etc/omci/script/qca/macfilter.sh
PTP_UTIL_SH=/etc/omci/script/qca/ptp_util.sh

L2_LEARN_LIMIT_COUNT_MAX=4095
L2_FDB_ENTRY_AGE_TIME_MAX=1048575
L2_FDB_ENTRY_FID_MAX=31

SWITCH_LAN_ISOLATION_ALL=0xFFF
SWITCH_LAN_BMP=0x7E			# 1~5

SWITCH_LAN_PORT_START=1
SWITCH_LAN_PORT_END=6

# srcprofile: 0 ~ 3
QM_SRC_PF_DEFAULT=0			# default profile id
QM_SRC_PF_RESERVED=1			# reserved profile id for system
QM_SRC_PF_MAX=3				# 1: reserved, 2 to max: could be used for more than two ports

QM_SRC_PF_START=0
QM_SRC_PF_END=$QM_SRC_PF_MAX


SWITCH_FID_NOT_ASSIGNED=65535

# Note:
#	1. While port is assigned to a bridge, the fid should return an assigned fid value.
#	2. While prot is not assigned to a bridge,
#	   (1) If port interface is link down, the fid returned a not assigned value 0xfff.
#	   (2) If port interface is link up,  the fid returned an assigned value that base on port's id.
#
# $1: port
switch_mac_ext_getPortFid() {
	local port=$1
	local tmp fid

	if [ $port -lt $SWITCH_LAN_PORT_START -o $port -gt $SWITCH_LAN_PORT_END ];then
		echo "Input port out of range. (port=$port)"
		return 1
	fi

	tmp=$(ssdk_sh vsi portbasedvsi get $port | grep "\[VSI value\]")
	fid=$(expr "$tmp" : '.*\[VSI value\]:\(0x[0-9a-fA-F]\{1,4\}\)')

	fid=`printf %d $fid`

	if [ $fid -eq $SWITCH_FID_NOT_ASSIGNED ];then
		fid=$(( $port - 1 ))
	fi

	echo "$fid"

	return 0
}

# $1: port
switch_mac_ext_getPortMacLimitCtrlCnt() {
	local port=$1
	local tmp=$(ssdk_sh fdb ptmaclimitctrl get $port | grep "\[maclimit counter\]")
	local count=$(expr "$tmp" : '.*\[maclimit counter\]:\(0x[0-9a-fA-F]\{1,4\}\)')

	count=`printf %d $count`

	echo "$count"

	return 0
}

# $1: port
switch_mac_ext_getPortMacLimitCtrlAction() {
	local port=$1
	local tmp=$(ssdk_sh fdb ptmaclimitctrl get $port | grep "\[maclimit exceed action\]")
	local act_str=$(expr "$tmp" : '.*\[maclimit exceed action\]:\(.*\)')
	local action

	case "$act_str" in
		forward|FORWARD)	action=0;;
		drop|DROP)		action=1;;
		rdtcpu|RDTCPU)		action=2;;
		cpycpu|CPYCPU)		action=3;;
		*)			return 1;;
	esac

	echo "$action"

	return 0
}

# $1: port
# $2: mac limit count
# $3: mac limit exceed action
switch_mac_ext_setPortMacLimitCtrl() {
	local port=$1
	local status="yes"
	local count=$2
	local action=$3
	local exceed_action

	if [ $count -gt $L2_LEARN_LIMIT_COUNT_MAX ];then
		count=$L2_LEARN_LIMIT_COUNT_MAX
	fi

	case "$action" in
		0|"forward")	exceed_action="forward";;
		1|"drop")	exceed_action="drop";;
		2|"rdtcpu")	exceed_action="rdtcpu";;
		3|"cpycpu")	exceed_action="cpycpu";;
		*)		return 1;;
	esac

	ssdk_sh fdb ptmaclimitctrl set $port $status $count $exceed_action

	return 0
}

# $1: port
# $2: is static, 0: dynamic only, 1: dynamic and static
switch_mac_ext_flushPortFDBEntry() {
	local port=$1
	local is_static=$2

	ssdk_sh fdb portentry flush $port $is_static

	return 0
}

# $1: is static, 0: dynamic only, 1: dynamic and static
switch_mac_ext_flushFDBEntry() {
	local is_static=$1

	ssdk_sh fdb entry flush $is_static

	return 0
}

# $1: fdb entry aging status, 0: disable, 1: enable
switch_mac_ext_setAgeCtrl() {
	local state=$1

	if [ "$1" -eq "0" ];then
		state="disable"
	else
		state="enable"
	fi

	ssdk_sh fdb agectrl set $state

	return 0
}

switch_mac_ext_getAgeCtrl() {
	local ret_state
	local tmp=$(ssdk_sh fdb agectrl get | grep "\[Age\]")
	local state=$(echo $tmp | cut -d: -f2)

	if [ "$state" = "DISABLE" -o "$state" = "disable" ];then
		ret_state=0
	else
		ret_state=1
	fi

	echo "$ret_state"

	return 0
}

# $1: the time of the fdb entry aging out, unit: second
switch_mac_ext_setAgeTime() {
	local time=$1

	if [ $time -gt $L2_FDB_ENTRY_AGE_TIME_MAX ];then
		time=$L2_FDB_ENTRY_AGE_TIME_MAX
	fi

	ssdk_sh fdb agetime set $time

	return 0
}

switch_mac_ext_getAgeTime() {
	local time=$(ssdk_sh fdb agetime get | grep "\[Time\]" | cut -d: -f2)

	time=$(printf %d $time)

	echo "$time"

	return 0
}

# $1: port id
switch_mac_ext_getPortEtherMacAddr() {
	local port=$1
	local ifname=`eval util_port_to_interface $port`
	local mac_addr=`cat /sys/class/net/$ifname/address`

	echo "$mac_addr"

	return 0
}

# $1: port id
# $2: mac address
switch_mac_ext_setPortEtherMacAddr() {
	local port=$1
	local mac_addr=$2
	local ifname=`eval util_port_to_interface $port`

	ifconfig $ifname down
	eval ifconfig $ifname hw eth $mac_addr
	ifconfig $ifname up

	return 0
}

# $1: ethernet mac address
# $2: filter id
# $3: is static
# $4: port
switch_mac_ext_addFDBEntry() {
	local mac_addr=$1
	local fid=$2
	local is_static=$3
	local port=$4
	local fdbentry_type
	local mac_valid=`echo $mac_addr | grep -E ^\([0-9a-fA-F]{2}[:.-]?\){5}[0-9a-fA-F]{2}`

	if [ -n $mac_valid ];then
		mac_addr=`echo $mac_addr | sed s/[:.]/-/g`
	else
		echo "Invalid ethernet MAC address format. (Input mac_addr:$mac_addr)"
		return 1
	fi

	if [ $fid -lt 0 -o $fid -gt $L2_FDB_ENTRY_FID_MAX ];then
		echo "FID is out of range. (fid=$fid)"
		return 2
	fi

	case "$is_static" in
		yes|YES|"1")		fdbentry_type="yes";;	# static
		no|NO|"0")		fdbentry_type="no";;	# dynamic
		*)			echo "Incorrect entry type. ($is_static)"
					return 3;;
	esac

	# Apply
	ssdk_sh fdb entry add $mac_addr $fid forward forward $port $fdbentry_type no no no no no no no

	return 0
}

# $1: ethernet mac address
# $2: filter id
switch_mac_ext_delFDBEntry() {
	local mac_addr=$1
	local fid=$2
	local mac_valid=`echo $mac_addr | grep -E ^\([0-9a-fA-F]{2}[:.-]?\){5}[0-9a-fA-F]{2}`

	if [ -n $mac_valid ];then
		mac_addr=`echo $mac_addr | sed s/[:.]/-/g`
	else
		echo "Invalid ethernet MAC address format. (Input mac_addr:$mac_addr)"
		return 1
	fi

	if [ $fid -lt 0 -o $fid -gt $L2_FDB_ENTRY_FID_MAX ];then
		echo "FID is out of range. (fid=$fid)"
		return 2
	fi

	# Apply
	ssdk_sh fdb entry del $mac_addr $fid forward forward 0 no no no no no no no no

	return 0
}

# $1: ethernet mac address
# $2: filter id
switch_mac_ext_findFDBEntry() {
	local mac_addr=$1
	local fid=$2
	local mac_valid=`echo $mac_addr | grep -E ^\([0-9a-fA-F]{2}[:.-]?\){5}[0-9a-fA-F]{2}`
	local fdb_entry
	local dest_port port

	if [ -n $mac_valid ];then
		mac_addr=`echo $mac_addr | sed s/[:.]/-/g`
	else
		echo "Invalid ethernet MAC address format. (Input mac_addr:$mac_addr)"
		return 1
	fi

	if [ $fid -lt 0 -o $fid -gt $L2_FDB_ENTRY_FID_MAX ];then
		echo "FID is out of range. (fid=$fid)"
		return 2
	fi

	fdb_entry=`ssdk_sh fdb entry find $mac_addr $fid forward forward 0 no no no no no no no no`
	dest_port=$(echo $fdb_entry | grep "\[dest_port\]")
	port=$(expr "$dest_port" : '.*\[dest_port\]:\([0-9]\{1,2\}\)')

	echo "$port"

	return 0
}

switch_mac_ext_get_PortIso_SrcProfile_valid() {
	local src_pf src_port port_src_pf is_invalid

	for src_pf in $(seq $QM_SRC_PF_START $QM_SRC_PF_END);do

		[ "$src_pf" -eq "$QM_SRC_PF_DEFAULT" -o "$src_pf" -eq "$QM_SRC_PF_RESERVED" ] && continue

		is_invalid=0
		for src_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END);do
			port_src_pf=$(ssdk_sh qm srcprofile get $src_port|grep "Source profile" | cut -d: -f2)
			port_src_pf=$(printf %d $port_src_pf)
			if [ $src_pf -eq $port_src_pf ];then
				is_invalid=1
				break
			fi
		done

		[ $is_invalid = "0" ] && break
	done

	if [ $is_invalid = "0" ];then
		echo "$src_pf"
	else
		echo ""
	fi

	return 0
}

switch_mac_ext_get_PortIso_SrcProfile_PortIsoAll() {
	local src_pf src_port port_src_pf is_found

	for src_pf in $(seq $QM_SRC_PF_START $QM_SRC_PF_END);do

		[ "$src_pf" -eq "$QM_SRC_PF_DEFAULT" -o "$src_pf" -eq "$QM_SRC_PF_RESERVED" ] && continue

		is_found=0
		for src_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END);do
			port_src_pf=$(ssdk_sh qm srcprofile get $src_port|grep "Source profile" | cut -d: -f2)
			port_src_pf=$(printf %d $port_src_pf)
			if [ $src_pf -eq $port_src_pf ];then
				port_ucastq_base=$(util_qos_get_port_schedulerresource_ucastq_start $src_port)
				src_port_qbase=$(ssdk_sh qm ucastqbase get $src_pf n 0 n 0 $src_port | grep "Queue base" | cut -d: -f2)
				src_port_qbase=$(printf %d $src_port_qbase)
				if [ $port_ucastq_base -ne $src_port_qbase ];then
					is_found=1
					for dst_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END);do
						qbase=$(ssdk_sh qm ucastqbase get $src_pf n 0 n 0 $dst_port | grep "Queue base" | cut -d: -f2)
						qbase=$(printf %d $qbase)
						if [ "$src_port_qbase" != "$qbase" ];then
							is_found=0
							break
						fi
					done
				fi
			fi

			if [ "$is_found" = "1" ];then
				echo "$src_pf"
				return 0
			fi
		done
	done

	if [ $is_found = "1" ];then
		echo "$src_pf"
	else
		echo ""
	fi

	return 0
}

# $1: source port
switch_mac_ext_getPortIsolation() {
	local src_port=$1
	local tmp=$(ssdk_sh qm srcprofile get $src_port | grep "\[Source profile\]")
	local src_profile=$(expr "$tmp" : '.*\[Source profile\]:\(0x[0-9a-fA-F]\{1,3\}\)')
	local port_bitmap=0
	local dst_port qbase
	local port_sch_q

	src_profile=$(printf %d $src_profile)

	for dst_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END); do
		tmp=$(ssdk_sh qm ucastqbase get $src_profile n 0 n 0 $dst_port)
		qbase=$(expr "$tmp" : '.*\[Queue base\]:\(0x[0-9a-fA-F]\{1,3\}\)')
		qbase=$(printf %d $qbase)
		port_sch_q=$(util_qos_get_port_schedulerresource_ucastq_start $dst_port)

		if [ $qbase -eq $port_sch_q ];then
			port_bitmap=$(( $port_bitmap | 1 << $dst_port ))
		fi
	done

	echo "$port_bitmap"
	return 0
}

# $1: source port
# $2: egress port mask (destination port bitmap)
# $3: src profile id
# $4: wan port
switch_mac_ext_setPortIsolation() {
	local src_port=$1
	local egress_dportmask=$2
	local src_profile=$3
	local wan_port=$4
	local invert_dportmask=$(( ~ $egress_dportmask & $SWITCH_LAN_BMP ))
	local dst_port port_ucastq_base wan_ucastq_base profile

	if [ $src_profile -eq $QM_SRC_PF_DEFAULT ]; then
		ssdk_sh qm srcprofile set $src_port $src_profile > /dev/null
		debug_log $LOG_LV_DBG "Set src_port: $src_port, src_profile: $src_profile"
	elif [ $src_profile -le $QM_SRC_PF_MAX ]; then
		ssdk_sh qm srcprofile set $src_port $src_profile > /dev/null
		debug_log $LOG_LV_DBG "Set src_port: $src_port, src_profile: $src_profile"
		wan_ucastq_base=$(util_qos_get_port_schedulerresource_ucastq_start $wan_port)
		for dst_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END); do
			profile=$dst_port
			if [ $(( (0x1 << $dst_port) & $invert_dportmask )) -ne 0 ]; then
				# forbidden ports, redirect to wan port only
				debug_log $LOG_LV_DBG "Set QM UCASTQBASE, src_profile=$src_profile, src_port=$src_port, dst_port=$dst_port, q_base=$wan_ucastq_base"
				ssdk_sh qm ucastqbase set $src_profile n 0 n 0 $dst_port $wan_ucastq_base $profile > /dev/null
			else
				# forwarding ports
				port_ucastq_base=$(util_qos_get_port_schedulerresource_ucastq_start $dst_port)
				debug_log $LOG_LV_DBG "Set QM UCASTQBASE, src_profile=$src_profile, src_port=$src_port, dst_port=$dst_port, q_base=$port_ucastq_base"
				ssdk_sh qm ucastqbase set $src_profile n 0 n 0 $dst_port $port_ucastq_base $profile > /dev/null
			fi
		done
	else
		echo "Input parameter out of range. (src_profile=%src_profile)"
		return 1
	fi

	return 0
}

# $1: source port
# $2: egress port mask (destination port bitmap)
# $3: wan port
# $4: is default src profile
switch_mac_ext_setPortIsolation2() {
	local src_port=$1
	local egress_dportmask=$2
	local wan_port=$3
	local default_pf=$4
	local invert_dportmask=$(( ~ $egress_dportmask & $SWITCH_LAN_BMP ))
	local src_profile dst_port port_ucastq_base wan_ucastq_base profile

	if [ "$default_pf" = "1" ];then
		src_profile=$QM_SRC_PF_DEFAULT
	else
		if [ "$egress_dportmask" = "0x0" -o "$egress_dportmask" = "0" ];then
			src_profile=$(switch_mac_ext_get_PortIso_SrcProfile_PortIsoAll)
		fi

		if [ "$src_profile" = "" ];then
			local src_port_fid=$(switch_mac_ext_getPortFid $src_port)
			local wan_port_fid=$(switch_mac_ext_getPortFid $wan_port)

			if [ $src_port_fid -eq $wan_port_fid ];then
				port_src_pf=$(ssdk_sh qm srcprofile get $src_port | grep "Source profile" | cut -d: -f2)
				port_src_pf=$(printf %d $port_src_pf)
				if [ "$port_src_pf" != "$QM_SRC_PF_DEFAULT" ];then
					# update
					src_profile=$port_src_pf
				else
					# new
					src_profile=$(switch_mac_ext_get_PortIso_SrcProfile_valid)
				fi
			else
				src_profile=$QM_SRC_PF_DEFAULT
			fi
		fi
	fi

	if [ "$src_profile" = "" ];then
		echo "Can't find available SrcProfile ID." > /dev/console
		return 1
	fi

	if [ $src_profile -eq $QM_SRC_PF_DEFAULT ]; then
		ssdk_sh qm srcprofile set $src_port $src_profile > /dev/null
		debug_log $LOG_LV_DBG "Set src_port: $src_port, src_profile: $src_profile"
	elif [ $src_profile -le $QM_SRC_PF_MAX ]; then
		ssdk_sh qm srcprofile set $src_port $src_profile > /dev/null
		debug_log $LOG_LV_DBG "Set src_port: $src_port, src_profile: $src_profile"
		wan_ucastq_base=$(util_qos_get_port_schedulerresource_ucastq_start $wan_port)
		for dst_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END); do
			profile=$dst_port
			if [ $(( (0x1 << $dst_port) & $invert_dportmask )) -ne 0 ]; then
				# forbidden ports, redirect to wan port only
				debug_log $LOG_LV_DBG "Set QM UCASTQBASE, src_profile=$src_profile, src_port=$src_port, dst_port=$dst_port, q_base=$wan_ucastq_base"
				ssdk_sh qm ucastqbase set $src_profile n 0 n 0 $dst_port $wan_ucastq_base $profile > /dev/null
			else
				# forwarding ports
				port_ucastq_base=$(util_qos_get_port_schedulerresource_ucastq_start $dst_port)
				debug_log $LOG_LV_DBG "Set QM UCASTQBASE, src_profile=$src_profile, src_port=$src_port, dst_port=$dst_port, q_base=$port_ucastq_base"
				ssdk_sh qm ucastqbase set $src_profile n 0 n 0 $dst_port $port_ucastq_base $profile > /dev/null
			fi
		done
	else
		echo "Input parameter out of range. (src_profile=%src_profile)"
		return 1
	fi

	return 0
}

# $1: source port
switch_mac_ext_getPortIsolation_slowpath() {
	local src_port=$1
	local src_ifname=$(util_port_to_interface $src_port)
	local rule_entry entry
	local i=0
	local dst_port dst_ifname port_bitmap=$SWITCH_LAN_BMP

	if [ "$src_ifname" = "" ];then
		echo "Can not get source port ($src_port) interface." > /dev/console
		return 1
	fi

	rule_entry=$(ebtables -L FORWARD | grep "\-i $src_ifname")
	count=$(echo "$rule_entry" | grep -c "\-i $src_ifname")
	if [ "$rule_entry" != "" ] && [ $count -gt 0 ];then
		i=1
		port_bitmap=$SWITCH_LAN_BMP
		while [ $i -le $count ]; do
			entry=$(echo "$rule_entry" | sed -n "$i","$i"p)
			if [ "$entry" != "" ];then
				dst_ifname=$(echo "$entry" | awk '{print $4}')
				dst_port=$(util_interface_to_port $dst_ifname)

				port_bitmap=$(( $port_bitmap & (~(0x1 << $dst_port)) ))

			fi
			i=$(( $i + 1 ))
		done
	fi

	echo "$port_bitmap"
	return 0
}

# $1: source port
# $2: egress port mask (destination port bitmap)
# $3: wan port
switch_mac_ext_setPortIsolation_slowpath() {
	local src_port=$1
	local wan_port=$3
	local egress_dportmask=$2
	local src_ifname=$(util_port_to_interface $src_port)
	local dst_ifname
	local rule_entry entry
	local i=0

	if [ "$src_ifname" = "" ];then
		echo "Can not get source port ($src_port) interface." > /dev/console
		return 1
	fi

	# Clear interface rule
	rule_entry=$(ebtables -L FORWARD | grep "\-i $src_ifname")
	count=$(echo "$rule_entry" | grep -c "\-i $src_ifname")
	if [ "$rule_entry" != "" ] && [ $count -gt 0 ];then
		i=1
		while [ $i -le $count ]; do
			entry=$(echo "$rule_entry" | sed -n "$i","$i"p)
			if [ "$entry" != "" ];then
				eval ebtables -D FORWARD $entry
			fi
			i=$(( $i + 1 ))
		done
	fi

	# Set rules
	for dst_port in $(seq 0 7); do

		if [ "$dst_port" = "$src_port" -o "$dst_port" = "$wan_port" ];then
			continue
		fi

		if [ $(( (0x1 << $dst_port) & $egress_dportmask )) -eq 0 ]; then
			dst_ifname=$(util_port_to_interface $dst_port)

			if [ "$dst_ifname" != "" ];then
				ebtables -A FORWARD -i $src_ifname -o $dst_ifname -j DROP
			fi
		fi
	done

	return 0
}

switch_mac_ext_initMacFtr() {

	eval $MACFILTER_SH init

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

# $1 : port id
# $2 : destination mac address fiter control
# $3 : destination mac address
# $4 : source mac address fiter control
# $5 : source mac address
# $6 : action, 0: forward, 1: drop
switch_mac_ext_addMacFtrEntry() {

	index=$(eval $MACFILTER_SH addEntry $1 $2 $3 $4 $5 $6)

	if [ "$?" != "0" ];then
		return 1
	fi

	echo "$index"
	return 0
}

switch_mac_ext_delMacFtrEntry() {

	eval $MACFILTER_SH delEntry $1 $2

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

switch_mac_ext_commitMacFtr() {

	eval $MACFILTER_SH commit  $1 $2

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

switch_mac_ext_flushMacFtr() {

	eval $MACFILTER_SH flush $1 $2

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

switch_mac_ext_setPTPGlobalAdminState() {

	eval $PTP_UTIL_SH setGlobalState $1

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

switch_mac_ext_getPTPGlobalAdminState() {
	local state=$(eval $PTP_UTIL_SH getGlobalState)

	if [ "$?" != "0" ];then
		echo "0"
	else
		echo "$state"
	fi

	return 0
}

switch_mac_ext_setPTPPortAdminState() {

	eval $PTP_UTIL_SH setPortState $1 $2

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

switch_mac_ext_getPTPPortAdminState() {
	local state=$(eval $PTP_UTIL_SH getPortState $1)

	if [ "$?" != "0" ];then
		echo "0"
	else
		echo "$state"
	fi

	return 0
}
