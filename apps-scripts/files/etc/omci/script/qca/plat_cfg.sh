#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/util.sh
. /etc/omci/script/qca/acl_map

ACL_LIST_ID_MGR_RULE_IBC_FILTER_PRI_ENABLE=0
QOS_PCPMAP_REMMAPPING_ENABLE=0

CPU_QUEUE_PRIORITY_MAX="3"
PLAT_CFG_TREX_IFNAME="eth4"
PLAT_CFG_TREX_VID_DEF="2184"
PLAT_CFG_TREX_ETHERTYPE_DEF="0x88e4"

MGR_IBC_QUEUE=23

# ACL List ID reservation
ACL_LIST_ID_MGR=$system_mgr_list

# ACL List ID priority
ACL_LIST_ID_PRI_MGR=$system_mgr_pri

# ACL List/Rule ID reservation
ACL_LIST_ID_MGR_RULE_IBC=0

plat_cfg_netif_init_post() {
	local type=$(util_soc_get_chip_subtype)
	local port=$(util_interface_to_port $1)
	
	# IBC infterface flowCtrl 
	if [ "$type" = "mppe" ];then
		if [ -f /proc/trex/bs/xgmac ];then
			echo "rx_pause_disable 0" > /proc/trex/bs/xgmac
		fi
		eval ssdk_sh port flowCtrl set $port enable > /dev/null
	elif [ "$type" = "appe" ];then
		if [ -f /proc/trex/bs/xgmac ];then
			echo "rx_pause_disable 1" > /proc/trex/bs/xgmac
		fi
		eval ssdk_sh port flowCtrl set $port disable > /dev/null
	fi

	return 0
}

plat_cfg_netif_reset() {
	local port=$(util_port_get_wan_pport)
	
	if [ -f /proc/trex/bs/xgmac ];then
		echo "rx_pause_disable 1" > /proc/trex/bs/xgmac
	fi

	eval ssdk_sh port flowCtrl set $port enable > /dev/null

	return 0
}

plat_cfg_qos_init() {
	local group_id=0
	local pcp priority dei ipriority ipri_en
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`

	[ "$QOS_PCPMAP_REMMAPPING_ENABLE" = "0" ] && return 0
	
	if [ "$chip_type" = "APPE" ]; then
		for priority in $(seq 0 7); do
			for dei in $(seq 0 1); do
				pcp=$(( $priority << 1 | $dei ))
				ipriority=$priority
				ipri_en="yes"
				eval "ssdk_sh qos pcpmap set $group_id $pcp 0 0 $ipriority 0 0 0 no no no $ipri_en no 0" > /dev/null
			done
		done
	fi

	return 0
}

plat_cfg_qos_reset() {
	local group_id=0
	local pcp priority dei ipriority ipri_en
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`

	[ "$QOS_PCPMAP_REMMAPPING_ENABLE" = "0" ] && return 0

	if [ "$chip_type" = "APPE" ]; then
		for priority in $(seq 0 7); do
			for dei in $(seq 0 1); do
				pcp=$(( $priority << 1 | $dei ))
				ipriority=0
				ipri_en="no"
				eval "ssdk_sh qos pcpmap set $group_id $pcp 0 0 $ipriority 0 0 0 no no no $ipri_en no 0" > /dev/null
			done
		done
	fi

	return 0
}

# $1: port
# $2: acl filter ether type
# $3: acl filter vlan id
plat_cfg_mgr_init() {
	local port=$(util_interface_to_port $1)
	local eth_t="$2"
	local vlan_id="$3"
	local act_rdt_cpu="yes"
	local cpu_enqueue_pri=$CPU_QUEUE_PRIORITY_MAX
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local rule_id queue_id queue_id_min

	# Trap manager message to CPU
	eval "ssdk_sh acl list destroy $ACL_LIST_ID_MGR" > /dev/null
	eval "ssdk_sh acl list create $ACL_LIST_ID_MGR $ACL_LIST_ID_PRI_MGR" > /dev/null

	if [ "$ACL_LIST_ID_MGR_RULE_IBC_FILTER_PRI_ENABLE" = "1" ];then
		queue_id_min=$(( $MGR_IBC_QUEUE - 7 ))
		for pri in $(seq 0 7);do
			rule_id=$pri
			queue_id=$(( $queue_id_min + $pri ))
			if [ "$chip_type" = "APPE" ];then
				eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 mac no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff yes $pri 0x7 no no no no no no no no no no no yes no $act_rdt_cpu no no no no no yes $queue_id no no 0 0 no no no no no no no no no no no no no no no no no no no no 0" > /dev/null
			else
				eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 mac no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff yes $pri 0x7 no no no no no no no no no no yes no $act_rdt_cpu no no no no no yes $queue_id no no 0 0 no no no no no no no no no no no no no no no no no no no no 0" > /dev/null
			fi
		done
	else
		rule_id=$ACL_LIST_ID_MGR_RULE_IBC
		queue_id=$MGR_IBC_QUEUE
		if [ "$chip_type" = "APPE" ];then
			eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 mac no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff no no no no no no no no no no no no yes no $act_rdt_cpu no no no no no yes $queue_id no no 0 0 no no no no no no no no no no no no no no no no no no no no 0" > /dev/null
		else
			eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 mac no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff no no no no no no no no no no no yes no $act_rdt_cpu no no no no no yes $queue_id no no 0 0 no no no no no no no no no no no no no no no no no no no no 0" > /dev/null
		fi
	fi

	eval "ssdk_sh acl list bind $ACL_LIST_ID_MGR 0 0 $port" > /dev/null

	return 0
}

plat_cfg_mgr_reset() {

	# Destroy trap manager message to CPU ACL list
	eval "ssdk_sh acl list destroy $ACL_LIST_ID_MGR" > /dev/null

	return 0
}

# Function: plat_cfg_init()
# $1: if name
# $2: ether type
# $3: vlan id
plat_cfg_init() {
	local ifname ethertype vlanid

	if [ $# -eq 3 ]; then
		ifname=$1
		ethertype=$2
		vlanid=$3
	else
		ifname=$PLAT_CFG_TREX_IFNAME
		ethertype=$PLAT_CFG_TREX_ETHERTYPE_DEF
		vlanid=$PLAT_CFG_TREX_VID_DEF
	fi

	# QoS
	plat_cfg_qos_init

	# Management
	plat_cfg_mgr_init $ifname $ethertype $vlanid

	return 0
}

# Function: plat_cfg_init_post()
# $1: if name
plat_cfg_init_post() {
	local ifname

	if [ "$1" != "" ]; then
		ifname=$1
	else
		ifname=$PLAT_CFG_TREX_IFNAME
	fi

	# Network interface
	plat_cfg_netif_init_post $ifname

	return 0
}

# Function: plat_cfg_reset()
plat_cfg_reset() {

	# QoS reset
	plat_cfg_qos_reset

	# Management reset
	plat_cfg_mgr_reset

	# Net interface reset
	plat_cfg_netif_reset

	return 0
}

########## Main ##########

usage () {
	echo -e "$0 init <ifname> <ether_type> <vlan_id>\n"
	echo -e "$0 init_post <ifname>\n"
	echo -e "$0 reset\n"
	exit 1
}

[ $# -ne 4 -a "$1" == "init" ] && usage;
[ $# -ne 2 -a "$1" == "init_post" ] && usage;
[ $# -ne 1 -a "$1" == "reset" ] && usage;

case $1 in
	init)		plat_cfg_init $2 $3 $4;;
	init_post)	plat_cfg_init_post $2;;
	reset)		plat_cfg_reset;;
	*)		usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
