#!/bin/sh

. /etc/omci/script/qca/util.sh


ACL_LIST_MAX_NUM=1024
ACL_LIST_RULE_MAX_NUM=8
ACL_LIST_QOS_BASE=0
BM_CTRL_PORT_BASE=7

# qos ingress priority source, 802.1p priority map to internal priority
# $1: port
# $2: dot1p to priority map list
#     pri_list:"<p0> <p1> <p2> <p3> <p4> <p5> <p6> <p7>"
#
qos_ext_setPortDot1PPriMap() {
	local port=$1
	local pri_list="$2"
	local acl_id=$( eval "expr $ACL_LIST_QOS_BASE + $port" )
	local q_id rule_id pri
	local bm_port
	local chip_type=$( util_soc_get_chip_type )

	ssdk_sh acl list destroy $acl_id
	ssdk_sh acl list create $acl_id 0

	for i in $(seq 0 7); do
		rule_id=$i
		pri=$i
		q_id=$(eval "echo "$pri_list" | awk -F' ' '{print $"$(expr $rule_id + 1)"}'")

		if [ "$chip_type" = "appe" ];then
			eval "ssdk_sh acl rule add $acl_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no yes 0 0 no yes $pri 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $q_id no no no no no 0"
		else
			eval "ssdk_sh acl rule add $acl_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no yes 0 0 no yes $pri 0x7 no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no no no no no no no no yes $q_id no no no no no 0"
		fi

	done

	ssdk_sh acl list bind $acl_id 0 0 $port

	bm_port=$( expr $port + $BM_CTRL_PORT_BASE )
	ssdk_sh bm ctrl set $bm_port disable

	return 0
}

#
# qos ingress priority source, 802.1p priority map to internal priority
# $1: port
#
qos_ext_getPortDot1PPriMap() {
	local port=$1
	local acl_id=$(eval "expr $ACL_LIST_QOS_BASE + $port")
	local pri_list=""
	local rule_id
	local entry

	for rule_id in $(seq 0 7); do
		entry="$(ssdk_sh acl rule query $acl_id $rule_id)"
		if [ "$(echo "$entry" | grep "operation done")" = "" ];then
			pri_list="None"
			break;
		fi

		enqueue_priority=$(echo "$entry" | grep "enqueue_priority" | cut -d: -f2)
		enqueue_priority=$(printf %d $enqueue_priority)
		if [ "$pri_list" = "" ];then
			pri_list="$enqueue_priority"
		else
			pri_list="$pri_list $enqueue_priority"
		fi
	done

	echo "$pri_list"
	return 0
}

# qos egress scheduler priority queue map
# $1: port id
# $2: priority
# $3: queue priority
qos_ext_setPortPriMapQueue() {
	local port=$1
	local pri=$2
	local queue_pri=$3
	local queue_base=$(util_qos_get_port_schedulerresource_ucastq_start $port)
	local queue_id=$(expr $queue_base + $pri)
	local qscheduler
	local sp_id e_pri c_pri c_drr_id e_drr_id e_drr_wt c_drr_wt c_drr_unit e_drr_unit drr_frame_mode
	local level=0

	if [ "$queue_base" != "" ];then
		qscheduler=$(eval "ssdk_sh qos qscheduler get $queue_id 0 | sed 's/[ \t]//g' | sed 's/\[/\n[/g'")
	else
		return 1
	fi

	e_pri=$queue_pri
	c_pri=$queue_pri

	sp_id=$(printf %d "$(echo "$qscheduler" | grep "sp_id" | awk -F':' '{print $2}')")
	c_drr_id=$(printf %d "$(echo "$qscheduler" | grep "c_drr_id" | awk -F':' '{print $2}')")
	e_drr_id=$(printf %d "$(echo "$qscheduler" | grep "e_drr_id" | awk -F':' '{print $2}')")
	e_drr_wt=$(printf %d "$(echo "$qscheduler" | grep "e_drr_wt" | awk -F':' '{print $2}')")
	c_drr_wt=$(printf %d "$(echo "$qscheduler" | grep "c_drr_wt" | awk -F':' '{print $2}')")
	c_drr_unit=$(printf %d "$(echo "$qscheduler" | grep "c_drr_unit" | awk -F':' '{print $2}')")
	e_drr_unit=$(printf %d "$(echo "$qscheduler" | grep "e_drr_unit" | awk -F':' '{print $2}')")
	drr_frame_mode=$(printf %d "$(echo "$qscheduler" | grep "drr_frame_mode" | awk -F':' '{print $2}')")

	eval ssdk_sh qos qscheduler set $queue_id $level $port $sp_id $e_pri $c_pri $c_drr_id $e_drr_id $e_drr_wt $c_drr_wt $c_drr_unit $e_drr_unit $drr_frame_mode

	return 0
}

# qos egress scheduler priority queue map
# $1: port
# $2: priority
qos_ext_getPortPriMapQueue() {
	local port=$1
	local pri=$2
	local queue_pri=""
	local queue_base=$(util_qos_get_port_schedulerresource_ucastq_start $port)
	local queue_id=$(expr $queue_base + $pri)

	if [ "$queue_base" != "" ];then
		qscheduler=$(eval "ssdk_sh qos qscheduler get $queue_id 0 | sed 's/[ \t]//g' | sed 's/\[/\n[/g'")
	else
		echo "$queue_pri"
		return 1
	fi

	e_pri=$(printf %d "$(echo "$qscheduler" | grep "e_pri" | awk -F':' '{print $2}')")
	c_pri=$(printf %d "$(echo "$qscheduler" | grep "c_pri" | awk -F':' '{print $2}')")

	queue_pri=$c_pri

	echo "$queue_pri"

	return 0
}
