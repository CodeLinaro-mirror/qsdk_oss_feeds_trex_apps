#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/util.sh
. /etc/omci/script/qca/acl_map

ACL_LIST_ID_MGR_RULE_IBC_FILTER_PRI=1

CPU_QUEUE_PRIORITY_MAX="3"
PLAT_CFG_TREX_IFNAME="eth4"
PLAT_CFG_TREX_VID_DEF="2184"
PLAT_CFG_TREX_ETHERTYPE_DEF="0x88e4"

# ACL List ID reservation
ACL_LIST_ID_MGR=$system_mgr_list
ACL_LIST_ID_QOS=$system_qos_list

# ACL List ID priority
ACL_LIST_ID_PRI_QOS=$system_qos_pri
ACL_LIST_ID_PRI_MGR=$system_mgr_pri

# ACL List/Rule ID reservation
ACL_LIST_ID_MGR_RULE_IBC=0

plat_cfg_qos_init() {
	local pf_id=0
	local class
	local priority
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`

	# QM unicast queue priority class mapping
	if [ "$chip_type" = "APPE" ];then
		class=0
		for priority in $(seq 0 15); do
			eval "ssdk_sh qm ucastpriclass set $pf_id $priority $class" > /dev/null
		done
	fi

	return 0
}

plat_cfg_qos_reset() {
	local pf_id=0
	local class=0
	local priority
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`

	# QM unicast queue priority class mapping
	if [ "$chip_type" = "APPE" ];then
		max_class=7
		for priority in $(seq 0 15); do
			if [ $priority -le $max_class ];then
				class=$priority
			else
				class=$max_class
			fi
			eval "ssdk_sh qm ucastpriclass set $pf_id $priority $class" > /dev/null
		done
	fi

	return 0
}

# $1: if name
plat_cfg_acl_init() {
	local port=$(util_interface_to_port $1)
	local chip_type=`util_soc_get_chip_type | awk '{print toupper($0)}'`

	# QoS Dot1P priority mapping by ACL
	eval "ssdk_sh acl list destroy $ACL_LIST_ID_QOS" > /dev/null
	eval "ssdk_sh acl list create $ACL_LIST_ID_QOS $ACL_LIST_ID_PRI_QOS" > /dev/null

	for i in $(seq 0 7); do
		if [ "$chip_type" = "APPE" ];then
			eval "ssdk_sh acl rule add $ACL_LIST_ID_QOS $i 1 no 0 0 ip4 no no no no no no no no no no no no no no no no yes 0 0 no yes $i 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $i no no no no no 0" > /dev/null
		else
			eval "ssdk_sh acl rule add $ACL_LIST_ID_QOS $i 1 no 0 0 ip4 no no no no no no no no no no no no no no no no yes 0 0 no yes $i 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $i no no no no no 0" > /dev/null
		fi
	done

	eval "ssdk_sh acl list bind $ACL_LIST_ID_QOS 0 0 $port" > /dev/null

	return 0
}

plat_cfg_acl_reset() {

	# Destroy QoS Dot1P priority mapping by ACL list
	eval "ssdk_sh acl list destroy $ACL_LIST_ID_QOS" > /dev/null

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
	local rule_id

	# Trap manager message to CPU
	eval "ssdk_sh acl list destroy $ACL_LIST_ID_MGR" > /dev/null
	eval "ssdk_sh acl list create $ACL_LIST_ID_MGR $ACL_LIST_ID_PRI_MGR" > /dev/null

	if [ "$ACL_LIST_ID_MGR_RULE_IBC_FILTER_PRI" = "1" ];then
		for pri in $(seq 0 7);do
			rule_id=$pri
			if [ "$chip_type" = "APPE" ];then
				eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 ip4 no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff yes $pri 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no $act_rdt_cpu no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $cpu_enqueue_pri no no no no no 0" > /dev/null
			else
				eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 ip4 no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff yes $pri 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no $act_rdt_cpu no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $cpu_enqueue_pri no no no no no 0" > /dev/null
			fi
		done
	else
		rule_id=$ACL_LIST_ID_MGR_RULE_IBC
		if [ "$chip_type" = "APPE" ];then
			eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 ip4 no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff no no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no $act_rdt_cpu no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $cpu_enqueue_pri no no no no no 0" > /dev/null
		else
			eval "ssdk_sh acl rule add $ACL_LIST_ID_MGR $rule_id 1 no 0 0 ip4 no no no no no no no yes $eth_t 0xffff no no no no no no no no yes 0 0 yes mask $vlan_id 0xfff no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no $act_rdt_cpu no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $cpu_enqueue_pri no no no no no 0" > /dev/null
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

	# ACL
	plat_cfg_acl_init $ifname

	# Management
	plat_cfg_mgr_init $ifname $ethertype $vlanid

	return 0
}

# Function: plat_cfg_reset()
plat_cfg_reset() {

	# QoS reset
	plat_cfg_qos_reset

	# ACL rest
	plat_cfg_acl_reset

	# Management reset
	plat_cfg_mgr_reset

	return 0
}

########## Main ##########

usage () {
	echo -e "$0 init <ifname> <ether_type> <vlan_id>\n"
	echo -e "$0 reset\n"
	exit 1
}

[ $# -ne 4 -a "$1" == "init" ] && usage;
[ $# -ne 1 -a "$1" == "reset" ] && usage;

case $1 in
	init)		plat_cfg_init $2 $3 $4;;
	reset)		plat_cfg_reset;;
	*)		usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
