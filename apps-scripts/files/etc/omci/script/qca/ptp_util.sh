#!/bin/sh

. /etc/omci/script/qca/acl.inc
. /etc/omci/script/qca/util.sh

SCRIPT=$0
PTP_CFG=/var/ptp_cfg
ACL_UTIL_SH=/etc/omci/script/qca/acl_util.sh

LOG_LVL=${MAC_FILTER_DBG:-3}

acl_list_ptp_base=$ACL_MOD_PTP_START
acl_rule_ptp_id=0
ptp_master_acl=$acl_list_ptp_base
ptp_slave_acl=$(( $acl_list_ptp_base + 1 ))

MAX_PORT_NUM=8
MAX_PORT_ID=7
MIN_PORT_ID=0

PTP_DMAC_ADDR="01-1b-19-00-00-00"
PTP_DMAC_MASK="ff-ff-ff-ff-ff-ff"
PTP_PROTO_TYPE="0x88f7"
PTP_PROTO_MASK="0xffff"
SOC_TYPE=""

PTP_LOCKFILE="/var/run/ptp_cfg.lock"			# This lock file is used to protect ptp cfg
PTP_LOCKFILE_TO=30

ptp_get_status() {
	local i state prt_state act prt_act
	local tmp port_list
	local dev_if=$(util_port_get_wan_interface)
	local dev_port=$(util_port_get_wan_pport)

	. $PTP_CFG

	printf "\n"
	printf "PTP ACL Configuration\n\n"
	printf "Admin State : %d\n" "$(eval echo $ptp_global_state)"
	printf "Dest. MAC ADDR : %s\n" "$(eval echo $ptp_global_dmac_addr)"
	printf "PTP Ether Protocol : 0x%x\n" "$(eval echo $ptp_global_ether_proto)"
	printf "Master IF : %d (%s)\n" $dev_port $dev_if
	printf "\n"

	tmp="$(ssdk_sh acl rule query $acl_list_master $acl_rule_ptp_id | grep "dest_port")"
	if [ "$tmp" = "" ];then
		port_list=""
	else
		port_list=$(expr "$tmp" : '.*\[dest_port\]:\(.*\)')
	fi

	printf "Port State Activated\n"
	printf "---- ----- ---------\n"

	for i in $(seq $MIN_PORT_ID $MAX_PORT_ID);do
		state=$(eval echo \$ptp_port${i}_state | cut -d= -f2)
		if [ "$state" = "1" ];then
			prt_state="En"
		else
			prt_state="Dis"
		fi

		act=$(echo $port_list | grep $i)
		if [ "$act" != "" ];then
			prt_act="Yes"
		else
			prt_act="No"
		fi

		printf "%-4d %-5s %-9s\n" $i $prt_state $prt_act
	done
	printf "\n"

	return 0
}

ptp_update_entry() {
	local ptp_admin
	local i state port_list
	local soc_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local wan_port=$(util_port_get_wan_pport)
	local port_bitmap=0x0

	if [ -f $PTP_CFG ];then
		ptp_admin=$(cat $PTP_CFG | grep ptp_global_state | cut -d= -f2)
	else
		echo "PTP CFG is empty"
		return 1
	fi

	eval $ACL_UTIL_SH destroyAclList $ACL_MOD_PTP $ptp_master_acl
	eval $ACL_UTIL_SH destroyAclList $ACL_MOD_PTP $ptp_slave_acl

	if [ "$ptp_admin" = "1" ];then
		port_list=""
		for i in $(seq $MIN_PORT_ID $MAX_PORT_ID);do
			[ $i -eq 0 ] && continue
			state=$(cat $PTP_CFG | grep "ptp_port${i}_state" | cut -d= -f2)
			if [ "$state" = "1" ];then
				port_bitmap=$(( ($port_bitmap) | (0x1 << $i) ))
				port_bitmap=$(printf "0x%x" $port_bitmap)
				if [ "$port_list" = "" ];then
					port_list="$i"
				else
					port_list="$port_list,$i"
				fi
			fi
		done

		# PTP master interface
		if [ "$port_list" != "" -a "$port_bitmap" != "0x0" ];then
			local pptp_dmac=$(echo $PTP_CFG | grep "ptp_global_dmac_addr" | cut -d= -f2)
			local pptp_etype=$(echo $PTP_CFG | grep "ptp_global_ether_proto" | cut -d= -f2)

			if [ "$soc_type" = "APPE" ];then
				# Master
				eval $ACL_UTIL_SH createAclList $ACL_MOD_PTP $ptp_master_acl $ACL_MOD_PTP_PRI
				eval ssdk_sh acl rule add $ptp_master_acl $acl_rule_ptp_id 1 no 0x0 0x0 mac no no no no no yes $PTP_DMAC_ADDR $PTP_DMAC_MASK no yes $PTP_PROTO_TYPE $PTP_PROTO_MASK no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port_list no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0 > /dev/null
				eval ssdk_sh acl list bind $ptp_master_acl 0 0 $wan_port > /dev/null

				# Slave
				eval $ACL_UTIL_SH createAclList $ACL_MOD_PTP $ptp_slave_acl $ACL_MOD_PTP_PRI
				eval ssdk_sh acl rule add $ptp_slave_acl $acl_rule_ptp_id 1 no 0x0 0x0 mac no no no no no yes $PTP_DMAC_ADDR $PTP_DMAC_MASK no yes $PTP_PROTO_TYPE $PTP_PROTO_MASK no no no no no no no no no no no no no no no no no no no no no no yes no no yes $wan_port no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0 > /dev/null
				eval ssdk_sh acl list bind $ptp_slave_acl 0 1 $port_bitmap > /dev/null
			else
				# Master
				eval $ACL_UTIL_SH createAclList $ACL_MOD_PTP $ptp_master_acl $ACL_MOD_PTP_PRI
				eval ssdk_sh acl rule add $ptp_master_acl $acl_rule_ptp_id 1 no 0x0 0x0 mac no no no no no yes $PTP_DMAC_ADDR $PTP_DMAC_MASK no yes $PTP_PROTO_TYPE $PTP_PROTO_MASK no no no no no no no no no no no no no no no no no no no no no yes no no yes $port_list no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0 > /dev/null
				eval ssdk_sh acl list bind $ptp_master_acl 0 0 $wan_port > /dev/null

				# Slave
				eval $ACL_UTIL_SH createAclList $ACL_MOD_PTP $ptp_slave_acl $ACL_MOD_PTP_PRI
				eval ssdk_sh acl rule add $ptp_slave_acl $acl_rule_ptp_id 1 no 0x0 0x0 mac no no no no no yes $PTP_DMAC_ADDR $PTP_DMAC_MASK no yes $PTP_PROTO_TYPE $PTP_PROTO_MASK no no no no no no no no no no no no no no no no no no no no no yes no no yes $wan_port no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0 > /dev/null
				eval ssdk_sh acl list bind $ptp_slave_acl 0 1 $port_bitmap > /dev/null
			fi
		fi
	fi

	return 0
}

ptp_set_global_state() {
	local state=$1
	local old_state

	if [ "$state" != "0" -a "$state" != "1" ];then
		echo "Input error state=$1"
		return 1
	fi

	if [ -f $PTP_CFG ];then
		old_state=$(cat $PTP_CFG | grep ptp_global_state | cut -d= -f2)
		if [ "$state" != "$old_state" ];then
			sed -i 's/ptp_global_state=.*/ptp_global_state='"${state}"'/g' $PTP_CFG
			#if [ "$state" = "0" ];then
			#	for i in $(seq $MIN_PORT_ID $MAX_PORT_ID);do
			#		sed -i 's/ptp_port'"${i}"'_state=.*/ptp_port'"${i}"'_state=0/g' $PTP_CFG
			#	done
			#fi
			ptp_update_entry
		fi
	else
		echo "PTP CFG is empty"
		return 1
	fi

	return 0
}

ptp_get_global_state() {
	local state

	if [ -f $PTP_CFG ];then
		state=$(cat $PTP_CFG | grep ptp_global_state | cut -d= -f2)
	else
		echo "PTP CFG is empty"
		return 1
	fi

	echo "$state"

	return 0
}

ptp_set_port_state() {
	local port=$1
	local state=$2
	#local admin_state
	local old_port_state
	local wan_port=$(util_port_get_wan_pport)

	if [ "$state" != "0" -a "$state" != "1" ];then
		echo "Input error state=$1"
		return 1
	fi

	if [ $port -lt $MIN_PORT_ID -o $port -gt $MAX_PORT_ID ];then
		echo "Input port out of range. $port"
		return 1
	fi

	if [ -f $PTP_CFG ];then
		#admin_state=$(cat $PTP_CFG | grep ptp_global_state | cut -d= -f2)
		#if [ "$admin_state" = "1" ];then
			if [ "$port" != "$wan_port" ];then
				old_port_state=$(cat $PTP_CFG | grep "ptp_port${port}_state" | cut -d= -f2)
				if [ "$state" != "$old_port_state" ];then
					sed -i 's/ptp_port'"${port}"'_state=.*/ptp_port'"${port}"'_state='"${state}"'/g' $PTP_CFG
					ptp_update_entry
				fi
			else
				old_port_state=$(cat $PTP_CFG | grep "ptp_port0_state" | cut -d= -f2)
				if [ "$state" != "$old_port_state" ];then
					local i
					for i in $(seq 0 6);do
						[ "$i" = "$wan_port" ] && continue
						sed -i 's/ptp_port'"${i}"'_state=.*/ptp_port'"${i}"'_state='"${state}"'/g' $PTP_CFG
					done
					ptp_update_entry
				fi
			fi
		#fi
	else
		echo "PTP CFG is empty"
		return 1
	fi

	return 0
}

ptp_get_port_state() {
	local port=$1
	local admin_state port_state
	local wan_port=$(util_port_get_wan_pport)

	if [ $port -lt $MIN_PORT_ID -o $port -gt $MAX_PORT_ID ];then
		echo "Input port out of range. $port"
		return 1
	fi

	if [ -f $PTP_CFG ];then
		admin_state=$(cat $PTP_CFG | grep ptp_global_state | cut -d= -f2)
		if [ "$admin_state" = "1" ];then
			if [ "$port" != "$wan_port" ];then
				port_state=$(cat $PTP_CFG | grep "ptp_port${port}_state" | cut -d= -f2)
			else
				port_state=$(cat $PTP_CFG | grep "ptp_port0_state" | cut -d= -f2)
			fi
		else
			port_state="0"
		fi
	else
		echo "PTP CFG is empty"
		return 1
	fi

	echo "$port_state"

	return 0
}

ptp_flush_entry() {
	local i

	if [ -f $PTP_CFG ];then
		sed -i 's/ptp_global_state=.*/ptp_global_state=0/g' $PTP_CFG

		for i in $(seq $MIN_PORT_ID $MAX_PORT_ID);do
			sed -i 's/ptp_port'"${i}"'_state=.*/ptp_port'"${i}"'_state=0/g' $PTP_CFG
		done

		ptp_update_entry
	else
		echo "PTP CFG is empty"
		return 1
	fi

	return 0
}

ptp_init(){
	local i

	if [ -f $PTP_CFG ];then
		ptp_flush_entry
		rm -f $PTP_CFG
	fi

	echo "# PTP ACL Configuration" >> $PTP_CFG
	echo "" >> $PTP_CFG

	echo "# Global" >> $PTP_CFG
	echo "ptp_global_state=0" >> $PTP_CFG
	echo "ptp_global_dmac_addr=\"$PTP_DMAC_ADDR\"" >> $PTP_CFG
	echo "ptp_global_ether_proto=\"$PTP_PROTO_TYPE\"" >> $PTP_CFG
	echo "" >> $PTP_CFG

	echo "# PTP Port" >> $PTP_CFG
	for i in $(seq $MIN_PORT_ID $MAX_PORT_ID);do
		echo "ptp_port${i}_state=0" >> $PTP_CFG
	done

	#echo "PTP CFG init!"

	return 0
}

# main ##########################################################

if [ ! -f $PTP_CFG ];then
	ptp_init
fi

usage () {
	echo "$0 init"
	echo "$0 flush"
	echo "$0 commit"
	echo "$0 setGlobalState <state>"
	echo "$0 getGlobalState"
	echo "$0 setPortState <port> <state>"
	echo "$0 getPortState <port>"
	echo "$0 getStatus"

	exit 1
}

[ $# -ne 1 -a "$1" == "init" ] && usage;
[ $# -ne 1 -a "$1" == "flush" ] && usage;
[ $# -ne 1 -a "$1" == "commit" ] && usage;
[ $# -ne 2 -a "$1" == "setGlobalState" ] && usage;
[ $# -ne 1 -a "$1" == "getGlobalState" ] && usage;
[ $# -ne 3 -a "$1" == "setPortState" ] && usage;
[ $# -ne 2 -a "$1" == "getPortState" ] && usage;
[ $# -gt 1 -a "$1" == "getStatus" ] && usage;

util_create_lockfile $PTP_LOCKFILE $PTP_LOCKFILE_TO
if [ "$?" != "0" ];then
	echo "$0: Create lock file fail."
	return 127
fi

case $1 in
	init)		ptp_init;;
	flush)		ptp_flush_entry;;
	commit)		ptp_update_entry;;
	setGlobalState)	ptp_set_global_state $2;;
	getGlobalState)	ptp_get_global_state;;
	setPortState)	ptp_set_port_state $2 $3;;
	getPortState)	ptp_get_port_state $2;;
	getStatus)	ptp_get_status;;
	*)		util_release_lockfile $PTP_LOCKFILE
			usage;;
esac

util_release_lockfile $PTP_LOCKFILE

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
