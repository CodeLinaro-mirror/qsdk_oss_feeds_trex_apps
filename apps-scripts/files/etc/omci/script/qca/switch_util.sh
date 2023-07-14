#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/util.sh
. /etc/omci/script/qca/switch.sh

# $1: source port
switch_util_get_Port_Isolation() {
	local src_port=$1
	local portmask_hw=$(eval switch_mac_ext_getPortIsolation $src_port)
	local portmask_sw=$(eval switch_mac_ext_getPortIsolation_slowpath $src_port)

	portmask_hw=$(printf "0x%X" $portmask_hw)
	portmask_sw=$(printf "0x%X" $portmask_sw)

	echo "HW: $portmask_hw, SW: $portmask_sw"

	return 0
}

# $1: source port
# $2: egress port mask (destination port bitmap)
# $3: src profile id
# $4: wan port
# $5: isolation type, 0x1: HW, 0x2: SW, 0x3: Both HW and SW
switch_util_set_Port_Isolation() {
	local src_port=$1
	local egress_dportmask=$2
	local profile_id=$3
	local wan_port=$4
	local type=$5

	if [ $(( $type & 0x1 )) -ne 0 ];then
		eval switch_mac_ext_setPortIsolation $src_port $egress_dportmask $profile_id $wan_port

		if [ "$?" != "0" ];then
			return 1
		fi
	fi

	if [ $(( $type & 0x2 )) -ne 0 ];then
		eval switch_mac_ext_setPortIsolation_slowpath $src_port $egress_dportmask $wan_port

		if [ "$?" != "0" ];then
			return 1
		fi
	fi

	return 0
}

# $1: source port
# $2: egress port mask (destination port bitmap)
# $3: wan port
# $4: use default source profile, 0: not used, 1: used
# $5: isolation type, 0x1: HW, 0x2: SW, 0x3: Both HW and SW
switch_util_set_Port_Isolation2() {
	local src_port=$1
	local egress_dportmask=$2
	local wan_port=$3
	local srcpf_def=$4
	local type=$5

	if [ $(( $type & 0x1 )) -ne 0 ];then
		eval switch_mac_ext_setPortIsolation2 $src_port $egress_dportmask $wan_port $srcpf_def

		if [ "$?" != "0" ];then
			return 1
		fi
	fi

	if [ $(( $type & 0x2 )) -ne 0 ];then
		eval switch_mac_ext_setPortIsolation_slowpath $src_port $egress_dportmask $wan_port

		if [ "$?" != "0" ];then
			return 1
		fi
	fi

	return 0
}

switch_util_get_Port_Isolation_Status() {
	local src_port src_pf dst_port
	local pf_iso_all=$(switch_mac_ext_get_PortIso_SrcProfile_PortIsoAll)

	printf "\n"
	printf "Port Isolation Status\n"
	printf "Note: SRC.PF, 0: Default, 1: Reserved\n\n"

	if [ "$pf_iso_all" = "" ];then
		printf "Port Isolation ALL SRC.PF: None\n\n"
	else
		printf "Port Isolation ALL SRC.PF: %s\n\n" "$pf_iso_all"
	fi

	#local src_members=$(ssdk_sh vsi member get $src_port_fid | grep "\[membership\]" | cut -d: -f2)
	#src_members=$(( $src_members & $SWITCH_LAN_BMP ))

	printf "Port SRC.PF Forward Port Bitmap FID\n"
	printf "---- ------ ------------ ------ ---\n"
	for src_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END); do
		local port_list="-"
		local portmask_hw=$(eval switch_mac_ext_getPortIsolation $src_port)
		local src_port_fid=$(switch_mac_ext_getPortFid $src_port)
		local src_members=$(ssdk_sh vsi member get $src_port_fid | grep "\[membership\]" | cut -d: -f2)
		local portmask_fwd=$(( $portmask_hw & $src_members))

		src_pf=$(ssdk_sh qm srcprofile get $src_port|grep "Source profile" | cut -d: -f2)

		for i in $(seq 0 7);do
			if [ $(( $portmask_fwd >> $i & 0x1 )) -ne 0 ];then
				if [ "$port_list" = "-" ];then
					port_list=$i
				else
					port_list=$(printf %s,%d $port_list $i)
				fi
			fi
		done

		if [ "$src_pf" != "" ];then
			if [ "$port_list" = "-" -a $portmask_fwd -eq 0 ];then
				printf "%-4d %-6d %-12s %-6s %3d\n" $src_port $src_pf $port_list "-" $src_port_fid
			else
				printf "%-4d %-6d %-12s 0x%-4X %3d\n" $src_port $src_pf $port_list $portmask_fwd $src_port_fid
			fi
		else
			printf "%-4d %-6s %-12s %-6s %3d\n" $src_port "-" "-" "-" $src_port_fid
		fi
	done

	printf "\n"
	printf "SRC.PF Forward Port Bitmap\n"
	printf "------ ------------ ------\n"

	for src_pf in $(seq $QM_SRC_PF_START $QM_SRC_PF_END); do
		local port_bitmap=0
		local qbase port_sch_q port_list="-"
		for dst_port in $(seq $SWITCH_LAN_PORT_START $SWITCH_LAN_PORT_END); do
			qbase=$(ssdk_sh qm ucastqbase get $src_pf n 0 n 0 $dst_port | grep "Queue base" | cut -d: -f2)
			qbase=$(printf %d $qbase)
			port_sch_q=$(util_qos_get_port_schedulerresource_ucastq_start $dst_port)
			if [ $qbase -eq $port_sch_q ];then
				port_bitmap=$(( $port_bitmap | 1 << $dst_port ))
				if [ "$port_list" = "-" ];then
					port_list=$dst_port
				else
					port_list=$(printf %s,%d $port_list $dst_port)
				fi
			fi
		done

		if [ "$port_list" = "-" -a $port_bitmap -eq 0 ];then
			printf "%-6d %-12s %-6s\n" $src_pf $port_list "-"
		else
			printf "%-6d %-12s 0x%-4X\n" $src_pf $port_list $port_bitmap
		fi
	done
	printf "\n"

	return 0
}

switch_util_get_Port_Isolation_First_Valid() {
	local pf_valid=$(switch_mac_ext_get_PortIso_SrcProfile_valid)

	if [ "$pf_valid" != "" ];then
		echo "Found valid SrcProfile ID $pf_valid"
	else
		echo "Can't find available SrcProfile ID."
	fi

	return 0
}

# main ##########################################################

usage () {
	echo -e ""

	# Command help
	echo -e "$0 getPortIsolation <src_port>\n"
	echo -e "$0 setPortIsolation <src_port> <portmask> <src_profile_id> <wan_port> <iso_type>\n"
	echo -e "$0 setPortIsolation2 <src_port> <portmask> <wan_port> <srcpf_def> <iso_type>\n"
	echo -e "$0 getPortIsoStatus\n"
	echo -e "$0 getPortIsoFirstValid\n"

	# Parameters
	echo -e "<src_port>       : source port"
	echo -e "<wan_port>       : wan port"
	echo -e "<portmask>       : port bitmap"
	echo -e "<iso_type>       : isolation type, 0x1:HW, 0x2:SW, 0x3:Both"
	echo -e "<src_profile_id> : source profile id, range is 0 ~ 3. 0: for default bridging, 1: reserved"
	echo -e "<src_pf_def>     : use default source profile, 0: not used, 1: used"
	echo -e ""

	exit 1
}

[ $# -ne 2 -a "$1" == "getPortIsolation" ] && usage;
[ $# -ne 6 -a "$1" == "setPortIsolation" ] && usage;
[ $# -ne 6 -a "$1" == "setPortIsolation2" ] && usage;
[ $# -ne 1 -a "$1" == "getPortIsoStatus" ] && usage;
[ $# -ne 1 -a "$1" == "getPortIsoFirstValid" ] && usage;

case $1 in
	getPortIsolation)		switch_util_get_Port_Isolation $2;;
	setPortIsolation)		switch_util_set_Port_Isolation $2 $3 $4 $5 $6;;
	setPortIsolation2)		switch_util_set_Port_Isolation2 $2 $3 $4 $5 $6;;
	getPortIsoStatus)		switch_util_get_Port_Isolation_Status;;
	getPortIsoFirstValid)		switch_util_get_Port_Isolation_First_Valid;;
	*)				usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
