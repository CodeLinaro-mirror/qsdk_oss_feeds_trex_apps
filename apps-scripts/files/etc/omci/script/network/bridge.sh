#!/bin/sh
SCRIPT=$0

#Linux Bridge, group_fwd_mask(1u << dest[5])
BRIDGE_GROUP_FWD_MASK_LLDP_EVENT_FLAG=1


BR_FWD_MASK_LLDP=0x4000		# 1 << 14, 802.1AB LLDP

bridge_group_fwd_mask_set() {
	local brif=$1
	local fwd_mask=$(printf "0x%x" $2)
	local devif=$(eval brctl show | grep br | awk '{print $1}' | grep "\b${brif}\b")

	if [ "$devif" != "" ];then
		echo $fwd_mask > /sys/class/net/${devif}/bridge/group_fwd_mask
	else
		echo "Can not find bridge if. (brif_name: $brif)"
		return 1
	fi

	return 0
}

bridge_group_fwd_mask_get() {
	local brif=$1
	local devif=$(eval brctl show | grep br | awk '{print $1}' | grep "\b${brif}\b")
	local fwd_mask

	if [ "$devif" != "" ];then
		fwd_mask=$(eval cat /sys/class/net/${devif}/bridge/group_fwd_mask)
		echo "$devif group forward mask is \"$fwd_mask\""
	else
		echo "Can not find bridge if. (brif_name: $brif)"
		return 1
	fi

	return 0
}

bridge_group_fwd_mask_bitmap_add() {
	local brif=$1
	local set_fwd_mask=$(printf "0x%x" $2)
	local devif=$(eval brctl show | grep br | awk '{print $1}' | grep "\b${brif}\b")
	local curr_fwd_mask fwd_mask

	if [ "$devif" != "" ];then
		curr_fwd_mask=$(cat /sys/class/net/${devif}/bridge/group_fwd_mask | sed 's/[ \t]//g')
		if [ "$curr_fwd_mask" != "" ];then
			fwd_mask=$(printf "0x%x" $(( $curr_fwd_mask | $set_fwd_mask )))
			echo $fwd_mask > /sys/class/net/${devif}/bridge/group_fwd_mask
		fi
	else
		echo "Can not find bridge if. (brif_name: $brif)"
		return 1
	fi

	return 0
}

bridge_group_fwd_mask_bitmap_clear() {
	local brif=$1
	local rm_fwd_mask=$(printf "0x%x" $2)
	local devif=$(eval brctl show | grep br | awk '{print $1}' | grep "\b${brif}\b")
	local curr_fwd_mask fwd_mask
	local invert_rm_fwd_mask=$(( ~ $rm_fwd_mask & 0xffff ))

	if [ "$devif" != "" ];then
		curr_fwd_mask=$(cat /sys/class/net/${devif}/bridge/group_fwd_mask | sed 's/[ \t]//g')
		if [ "$curr_fwd_mask" != "" ];then
			fwd_mask=$(printf "0x%x" $(( $curr_fwd_mask & $invert_rm_fwd_mask )))
			echo $fwd_mask > /sys/class/net/${devif}/bridge/group_fwd_mask
		fi
	else
		echo "Can not find bridge if. (brif_name: $brif)"
		return 1
	fi

	return 0
}

bridge_group_fwd_mask_lldp_set() {
	local state=$1
	local wanif=$(uci -q get omci.global.trexifname)
	local brif_def=$(brctl show | grep "br-" | sed -n '1p' | awk '{print $1}')
	local brif
	local lldp_dst_mac=$(omci -c "env lldp" | grep "lldp_dst_mac" | sed 's/[ \t]//g' | cut  -d= -f2)
	local offset=$(printf '%d' $lldp_dst_mac)
	local lldp_fwd_mask_bit=$(( 0x1 << $offset ))

	#echo "Bridge group fwd mask lldp set -> $1" > /dev/console

	if [ "$wanif" != "" ];then
		brif=$(bridge link show dev $wanif | awk '{print $7}')
		if [ "$brif" = "" ];then
			brif=$brif_def
		fi
	else
		brif=$brif_def
	fi

	if [ "$lldp_dst_mac" != "" ];then
		lldp_fwd_mask_bit=$(( 0x1 << $offset ))
	else
		lldp_fwd_mask_bit=$BR_FWD_MASK_LLDP
	fi

	if [ "$state" = "1" ];then
		eval bridge_group_fwd_mask_bitmap_add $brif $lldp_fwd_mask_bit
	else
		eval bridge_group_fwd_mask_bitmap_clear $brif $lldp_fwd_mask_bit
	fi

	if [ $? != "0" ] ; then
		exit 1
	fi

	return 0
}

bridge_group_fwd_mask_lldp_get() {
	local wanif=$(uci -q get omci.global.trexifname)
	local brif_def=$(brctl show | grep "br-" | sed -n '1p' | awk '{print $1}')
	local brif br_fwd_mask lldp_mask
	local lldp_dst_mac=$(omci -c "env lldp" | grep "lldp_dst_mac" | sed 's/[ \t]//g' | cut  -d= -f2)
	local offset=$(printf '%d' $lldp_dst_mac)
	local lldp_fwd_mask_bit=$(( 0x1 << $offset ))

	if [ "$wanif" != "" ];then
		brif=$(bridge link show dev $wanif | awk '{print $7}')
		if [ "$brif" = "" ];then
			brif=$brif_def
		fi
	else
		brif=$brif_def
	fi

	if [ "$lldp_dst_mac" != "" ];then
		lldp_fwd_mask_bit=$(( 0x1 << $offset ))
	else
		lldp_fwd_mask_bit=$BR_FWD_MASK_LLDP
	fi

	br_fwd_mask=$(eval cat /sys/class/net/${brif}/bridge/group_fwd_mask)

	lldp_mask=$(( $br_fwd_mask & $lldp_fwd_mask_bit ))
	lldp_mask=$(printf "0x%x" $lldp_mask)

	if [ "$lldp_mask" = "0x0" ];then
		echo "0"
	else
		echo "1"
	fi

	return 0
}

bridge_group_fwd_mask_lldp_event_handler() {
	local lldp_enable=$(omci -c "env lldp" | grep "lldp_enable" | sed 's/[ \t]//g' | cut -d= -f2)

	if [ "$lldp_enable" = "1" ];then
		bridge_group_fwd_mask_lldp_set 1
	fi

	return 0
}

bridge_linkchange_ifup() {

	# 1. Set bridge group fwd mask
	if [ "$BRIDGE_GROUP_FWD_MASK_LLDP_EVENT_FLAG" = "1" ];then
		bridge_group_fwd_mask_lldp_event_handler
		if [ $? != "0" ] ; then
			echo "$SCRIPT/$0, execute fail, if=$brif, mask=$BR_FWD_MASK_LLDP"
			return 1
		fi
	fi

	return 0
}

bridge_linkchange_ifdown() {
	echo "$SCRIPT/$0 do not thing."

	return 0
}

bridge_link_event() {
	local event=$(echo $1 | awk '{print tolower($0)}')

	#echo "Bridge link event -> $1"

	case "$event" in
		"0"|"down")		bridge_linkchange_ifdown;;
		"1"|"up")		bridge_linkchange_ifup;;
		*)			echo "Link evnet $event is not define."
					return 1;;
	esac

	return 0
}

# main ##########################################################

usage () {
	echo -e ""

	# Command help
	echo -e "$0 setFwdMask <brif_name> <bitmap>\n"
	echo -e "$0 getFwdMask <brif_name>\n"
	echo -e "$0 addFwdMask <brif_name> <bitmap>\n"
	echo -e "$0 clearFwdMask <brif_name> <bitmap>\n"
	echo -e "$0 setLLDPFwd <fwd_state>\n"
	echo -e "$0 getLLDPFwd\n"
	echo -e "$0 linkevent <link_event>\n"

	# Parameters
	echo -e "<brif_name>      : bridge interface name"
	echo -e "<bitmap>         : L2 mac group forward bit mask"
	echo -e "<fwd_state>      : 0: forward disable, 1: forward enable"
	echo -e "<link_event>     : 0,down: link down, 1,up: link up"
	echo -e ""

	exit 1
}

[ $# -ne 3 -a "$1" == "setFwdMask" ] && usage;
[ $# -ne 2 -a "$1" == "getFwdMask" ] && usage;
[ $# -ne 3 -a "$1" == "addFwdMask" ] && usage;
[ $# -ne 3 -a "$1" == "clearFwdMask" ] && usage;
[ $# -ne 2 -a "$1" == "setLLDPFwd" ] && usage;
[ $# -ne 1 -a "$1" == "getLLDPFwd" ] && usage;
[ $# -ne 2 -a "$1" == "linkevent" ] && usage;

case $1 in
	setFwdMask)		bridge_group_fwd_mask_set $2 $3;;
	getFwdMask)		bridge_group_fwd_mask_get $2;;
	addFwdMask)		bridge_group_fwd_mask_bitmap_add $2 $3;;
	clearFwdMask)		bridge_group_fwd_mask_bitmap_clear $2 $3;;
	setLLDPFwd)		bridge_group_fwd_mask_lldp_set $2;;
	getLLDPFwd)		bridge_group_fwd_mask_lldp_get;;
	linkevent)		bridge_link_event $2;;
	*)			usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
