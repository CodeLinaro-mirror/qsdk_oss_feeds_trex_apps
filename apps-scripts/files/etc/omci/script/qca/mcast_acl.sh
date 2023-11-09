#!/bin/sh

. /etc/omci/script/qca/acl_map
. /etc/omci/script/qca/acl_mcast_entry
. /etc/omci/script/qca/util.sh

SCRIPT=$0
#Hawkeye (ipq8074) soc_type: hppe, subtype: hppe
#Alder (ipq9574)       soc_type: appe , subtype: appe
#Miami (ipq5332)      soc_type: appe, subtype: mppe
SOC_TYPE=`util_soc_get_chip_type | awk '{print toupper($0)}'`
SUB_TYPE=`util_soc_get_chip_subtype | awk '{print toupper($0)}'`
MCAST_ENTRY_PATH=/etc/omci/script/qca/acl_mcast_entry

LOG_LVL=${MCAST_DBG:-3}

# $1: is ipv6
# $2: sip
# $3: gip
# $4: ports
# $5: bitrate
add_mcast (){
	local match_entry=0
	local match_port=""
	local empty_entry=0
	local match_bitrate=0
	local match_policer=0
	local list_id list_pri rule_id
	local policer_id=0
	local found=0
	local new_add=0
	local add_port org_port i
	local alias_valid alias_ipv6 alias_sip alias_gip
	local alias_port alias_bitrate alias_policer

	#find same entry
	for i in $(seq 1 36); do
		eval "alias_valid="$"mcast_entry_valid_${i}"
		eval "alias_ipv6="$"mcast_entry_ipv6_${i}"
		eval "alias_sip="$"mcast_entry_sip_${i}"
		eval "alias_gip="$"mcast_entry_gip_${i}"
		eval "alias_port="$"mcast_entry_port_${i}"
		eval "alias_bitrate="$"mcast_entry_bitrate_${i}"
		eval "alias_policer="$"mcast_entry_policer_${i}"
        #echo "$alias_valid $alias_ipv6 $alias_sip $alias_gip $alias_port"
		if [ "$alias_valid" = "1" -a  "$alias_ipv6" = "$1" -a  "$alias_sip" = "$2" -a "$alias_gip" = "$3" ]; then
			match_entry=$i
			match_port=$alias_port
			match_bitrate=$alias_bitrate
			match_policer=$alias_policer
			break
		elif [ "$empty_entry" = "0" -a "$alias_valid" = "0" ]; then
			empty_entry=$i
		fi
	done
	debug_log $LOG_LV_DBG "match_entry=$match_entry, empty_entry=$empty_entry"
	#yes , modify port
	if [ $match_entry -gt 0 ]; then
		list_id=$((mcast_list+(match_entry-1)/8))
		list_pri=$mcast_pri
		rule_id=$(((match_entry-1)%8))
		debug_log $LOG_LV_DBG "list_id=$list_id, list_pri=$list_pri, rule_id=$rule_id"
	# add new port into list
		##if [ "$match_port" = "0" -a "$4" != "0" ]; then
		##	echo "modify entry port $match_port to $4"
		##	sed -i 's/mcast_entry_port_'"${match_entry}"'=.*/mcast_entry_port_'"${match_entry}"'='"$4"'/g' $MCAST_ENTRY_PATH
		#if [ "$4" != "0" ]; then
		#	add_port="${4//,/ }"
		#	org_port=${match_port//,/ }
		#	new_add=0
		#	debug_log $LOG_LV_DBG "$add_port , $org_port"
		#for i in $add_port; do
		#	found=0
		#	for j in $org_port; do
		#		if [ "$i" = "$j" ]; then
		#			found=1
		#			break
		#		fi
		#	done
		#	if [ $found -eq 0 ]; then
		#		match_port="$match_port,$i"
		#		new_add=1
		#	fi
		#done
		#if [ $new_add -eq 1 ]; then
		#	debug_log $LOG_LV_DBG "entry port $match_port"
		#		sed -i 's/mcast_entry_port_'"${match_entry}"'=.*/mcast_entry_port_'"${match_entry}"'='"$match_port"'/g' $MCAST_ENTRY_PATH
		#		flush_mcast_rule $list_id $rule_id 0
		#		commit_mcast $list_id $rule_id $alias_ipv6 $2 $3 $match_port $match_policer
		#	fi
		#fi
		if [ "$4" != "0" ]; then
			match_port=$4
			debug_log $LOG_LV_DBG "entry port $match_port"
			sed -i 's/mcast_entry_port_'"${match_entry}"'=.*/mcast_entry_port_'"${match_entry}"'='"$match_port"'/g' $MCAST_ENTRY_PATH
			flush_mcast_rule $list_id $rule_id 0
			commit_mcast $list_id $rule_id $alias_ipv6 $2 $3 $match_port $match_policer
		fi
		
		# bitrate = -1 -> don't change database value
		if [ $match_bitrate -ne $5 -a $5 -ge 0 ]; then
			flush_mcast_rule $list_id $rule_id $match_policer
			if [ $match_policer -gt 0 ]; then
				#/etc/omci/script/qca/policer.sh flushEntry index $match_policer
				sed -i 's/mcast_entry_policer_'"${match_entry}"'=.*/mcast_entry_policer_'"${match_entry}"'='"0"'/g' $MCAST_ENTRY_PATH
			fi
			debug_log $LOG_LV_DBG "modify entry bitrate $match_bitrate to $5"
			sed -i 's/mcast_entry_bitrate_'"${match_entry}"'=.*/mcast_entry_bitrate_'"${match_entry}"'='"$5"'/g' $MCAST_ENTRY_PATH
			if [ $5 -gt 0 ]; then
				policer_id=$(/etc/omci/script/qca/policer.sh getMod1stValid mcast)
				sed -i 's/mcast_entry_policer_'"${match_entry}"'=.*/mcast_entry_policer_'"${match_entry}"'='"$policer_id"'/g' $MCAST_ENTRY_PATH
				/etc/omci/script/qca/policer.sh setMeterRate index $policer_id rate $5 burst 0 > /dev/null
			fi
			commit_mcast $list_id $rule_id $alias_ipv6 $2 $3 $match_port $policer_id
		fi
	elif [ $empty_entry -gt 0 ]; then
	#no find empty entry , create acl
		debug_log $LOG_LV_DBG "create acl"
		sed -i 's/mcast_entry_valid_'"${empty_entry}"'=.*/mcast_entry_valid_'"${empty_entry}"'=1/g' $MCAST_ENTRY_PATH
		sed -i 's/mcast_entry_ipv6_'"${empty_entry}"'=.*/mcast_entry_ipv6_'"${empty_entry}"'='"$1"'/g' $MCAST_ENTRY_PATH
		sed -i 's/mcast_entry_sip_'"${empty_entry}"'=.*/mcast_entry_sip_'"${empty_entry}"'='"$2"'/g' $MCAST_ENTRY_PATH
		sed -i 's/mcast_entry_gip_'"${empty_entry}"'=.*/mcast_entry_gip_'"${empty_entry}"'='"$3"'/g' $MCAST_ENTRY_PATH
		sed -i 's/mcast_entry_port_'"${empty_entry}"'=.*/mcast_entry_port_'"${empty_entry}"'='"$4"'/g' $MCAST_ENTRY_PATH
		if [ $5 -gt 0 ]; then
			sed -i 's/mcast_entry_bitrate_'"${empty_entry}"'=.*/mcast_entry_bitrate_'"${empty_entry}"'='"$5"'/g' $MCAST_ENTRY_PATH
		else
			sed -i 's/mcast_entry_bitrate_'"${empty_entry}"'=.*/mcast_entry_bitrate_'"${empty_entry}"'=0/g' $MCAST_ENTRY_PATH
		fi
		list_id=$((mcast_list+(empty_entry-1)/8))
		list_pri=$mcast_pri
		rule_id=$(((empty_entry-1)%8))
		debug_log $LOG_LV_DBG "list_id=$list_id, list_pri=$list_pri, rule_id=$rule_id"
		if [ $5 -gt 0 ]; then
			policer_id=$(/etc/omci/script/qca/policer.sh getMod1stValid mcast)
			sed -i 's/mcast_entry_policer_'"${empty_entry}"'=.*/mcast_entry_policer_'"${empty_entry}"'='"$policer_id"'/g' $MCAST_ENTRY_PATH
			/etc/omci/script/qca/policer.sh setMeterRate index $policer_id rate $5 burst 0 > /dev/null
		fi
		commit_mcast $list_id $rule_id $1 $2 $3 $4 $policer_id
	fi
}

del_mcast (){
	local match_entry=0
	local match_port del_port
	local empty_entry=0
	local new_port=""
	local match_bitrate=0
	local match_policer=0
	local list_id list_pri rule_id i
	local modify=0
	local alias_valid alias_ipv6 alias_sip alias_gip
	local alias_port alias_bitrate alias_policer

	#find same entry
	for i in $(seq 1 36); do
		eval "alias_valid="$"mcast_entry_valid_${i}"
		eval "alias_ipv6="$"mcast_entry_ipv6_${i}"
		eval "alias_sip="$"mcast_entry_sip_${i}"
		eval "alias_gip="$"mcast_entry_gip_${i}"
		eval "alias_port="$"mcast_entry_port_${i}"
		eval "alias_bitrate="$"mcast_entry_bitrate_${i}"
		eval "alias_policer="$"mcast_entry_policer_${i}"
		if [ "$alias_valid" = "1" -a  "$alias_ipv6" = "$1" -a  "$alias_sip" = "$2" -a "$alias_gip" = "$3" ]; then
			match_entry=$i
			match_port=${alias_port//,/ }
			match_bitrate=$alias_bitrate
			match_policer=$alias_policer
			break
		fi
	done
    debug_log $LOG_LV_DBG "match_entry=$match_entry , match_port=$match_port"
	#del port , if port is none , del this acl
	if [ $match_entry -gt 0 ]; then
		list_id=$((mcast_list+(match_entry-1)/8))
		list_pri=$mcast_pri
		rule_id=$(((match_entry-1)%8))
		del_port="${4//,/ }"
		#if port=99 ignore port match , remove match entry
		if [ "$4" != "99" ]; then
			modify=0
    		for i in $match_port; do
    			found=0
    			for j in $del_port; do
    				if [ "$i" = "$j" ]; then
    					found=1
    					modify=1
    					break
    				fi
    			done
    			if [ $found -eq 0 ]; then
    				new_port="$new_port$i,"
    			fi
    		done
    		[ $modify -eq 0 ] && echo "port $4 not found!" && return;
    	fi
    	if [ -n "$new_port" ]; then
				debug_log $LOG_LV_DBG "delete entry port $4"
                new_port=${new_port%,}
				debug_log $LOG_LV_DBG "new_port=$new_port"
				sed -i 's/mcast_entry_port_'"${match_entry}"'=.*/mcast_entry_port_'"${match_entry}"'='"$new_port"'/g' $MCAST_ENTRY_PATH
				flush_mcast_rule $list_id $rule_id 0
				commit_mcast $list_id $rule_id $alias_ipv6 $2 $3 $new_port $match_policer
		else
				debug_log $LOG_LV_DBG "delete entry $match_entry"
				sed -i 's/mcast_entry_valid_'"${match_entry}"'=.*/mcast_entry_valid_'"${match_entry}"'=0/g' $MCAST_ENTRY_PATH
				sed -i 's/mcast_entry_bitrate_'"${match_entry}"'=.*/mcast_entry_bitrate_'"${match_entry}"'=0/g' $MCAST_ENTRY_PATH
				sed -i 's/mcast_entry_policer_'"${match_entry}"'=.*/mcast_entry_policer_'"${match_entry}"'=0/g' $MCAST_ENTRY_PATH
				flush_mcast_rule $list_id $rule_id $match_policer
		fi
	fi
}

flush_mcast_rule(){
	local list_id=$1
	local rule_id=$2
	local policer_id=$3
	debug_log $LOG_LV_DBG "ssdk_sh acl rule del $list_id $rule_id 1"
	ssdk_sh acl rule del $list_id $rule_id 1 > /dev/null
	if [ $policer_id -gt 0 ]; then
		/etc/omci/script/qca/policer.sh flushEntry index $policer_id > /dev/null
	fi
}

flush_mcast_all(){
	local list_id list_pri rule_id
	local prv_list_id=0
	local ifname bind_port
	if [ -f /etc/omci/uni_mapping ]; then
		debug_log $LOG_LV_DBG "uni mapping"
		#bind_port=$(omci -c "info conv_uni" | grep WAN | awk '{print $2}')
		ifname=$(uci -q get omci.global.trexifname)
		bind_port=$(util_interface_to_port $ifname)
		debug_log $LOG_LV_DBG "wan : $ifname , dp = $bind_port"
	else
		if [ $SOC_TYPE != "APPE" ]; then
			debug_log $LOG_LV_DBG "HPPE -> user define bind_port=5"
			bind_port=5
		else
			debug_log $LOG_LV_DBG "APPE -> user define bind_port=1"
			bind_port=1
		fi
	fi

	/etc/omci/script/qca/policer.sh flushEntry mcast > /dev/null
	for i in $(seq 1 36); do
		eval "alias_valid="$"mcast_entry_valid_${i}"
		eval "alias_policer="$"mcast_entry_policer_${i}"
		if [ "$alias_valid" = "1" ]; then
			list_id=$((mcast_list+(i-1)/8))
			list_pri=$mcast_pri
			rule_id=$(((i-1)%8))
			ssdk_sh acl rule del $list_id $rule_id 1 > /dev/null
			sed -i 's/mcast_entry_valid_'"${i}"'=.*/mcast_entry_valid_'"${i}"'=0/g' $MCAST_ENTRY_PATH
			sed -i 's/mcast_entry_bitrate_'"${i}"'=.*/mcast_entry_bitrate_'"${i}"'=0/g' $MCAST_ENTRY_PATH
			if [ $alias_policer -ne 0 ]; then
				#/etc/omci/script/qca/policer.sh flushEntry index $alias_policer
				sed -i 's/mcast_entry_policer_'"${i}"'=.*/mcast_entry_policer_'"${i}"'=0/g' $MCAST_ENTRY_PATH
			fi
			if [ $list_id -ne $prv_list_id ]; then
				prv_list_id=$list_id
				debug_log $LOG_LV_DBG "ssdk_sh acl list unbind $list_id 0 0 $bind_port"
				ssdk_sh acl list unbind $list_id 0 0 $bind_port > /dev/null
			fi
		fi
	done
	return 0
}

show_mcast_all(){
	local list_id list_pri rule_id
	local cnt=0
	echo -e "index list pri rule \tipv6\tsip\t\tgip\t\tport\t\tbitrate policer"
    echo "==============================================================================================="
	for i in $(seq 1 36); do
		eval "alias_valid="$"mcast_entry_valid_${i}"
		eval "alias_ipv6="$"mcast_entry_ipv6_${i}"
		eval "alias_sip="$"mcast_entry_sip_${i}"
		eval "alias_gip="$"mcast_entry_gip_${i}"
		eval "alias_port="$"mcast_entry_port_${i}"
		eval "alias_bitrate="$"mcast_entry_bitrate_${i}"
		eval "alias_policer="$"mcast_entry_policer_${i}"
		if [ "$alias_valid" = "1" ]; then
			cnt=$((cnt+1))
			list_id=$((mcast_list+(i-1)/8))
			list_pri=$mcast_pri
			rule_id=$(((i-1)%8))
            printf '%-2d    %-3d  %-2d  %-1d\t%d\t%-15s\t%-15s\t%-9s\t%-7d %-7d\n' $i $list_id $list_pri $rule_id $alias_ipv6 "$alias_sip" "$alias_gip" "$alias_port" $alias_bitrate $alias_policer
		fi
	done
	echo "==============================================================================================="
	echo "$cnt entrys"
	return 0
}

commit_mcast(){
	local list_id=$1
	local rule_id=$2
	local is_ip6=$3
	local sip=$4
	local gip=$5
	local port="$6"
	local policer_id=$7
	local policer_str="no"
	local sip_str="no"
	local ifname bind_port

	if [ -f /etc/omci/uni_mapping ]; then
		debug_log $LOG_LV_DBG "uni mapping"
		#bind_port=$(omci -c "info conv_uni" | grep WAN | awk '{print $2}')
		ifname=$(uci -q get omci.global.trexifname)
		bind_port=$(util_interface_to_port $ifname)
		debug_log $LOG_LV_DBG "wan : $ifname , dp = $bind_port"
	else
		if [ $SOC_TYPE != "APPE" ]; then
			debug_log $LOG_LV_DBG "HPPE -> user define bind_port=5"
			bind_port=5
		else
			debug_log $LOG_LV_DBG "APPE -> user define bind_port=1"
			bind_port=1
		fi
	fi

	debug_log $LOG_LV_DBG "commit_mcast $list_id $rule_id $is_ip6 $sip $gip $port $policer_id"
	[ $policer_id -ne 0 ] && policer_str="yes $policer_id"
	[ "$sip" != "0.0.0.0" -a "$is_ip6" = "0" ] && sip_str="yes $sip 255.255.255.255"
	[ "$sip" != "0:0:0:0:0:0:0:0" -a "$is_ip6" = "1" ] && sip_str="yes $sip $sip"
	if [ $SOC_TYPE = "APPE" ]; then
		#QCA957X
		debug_log $LOG_LV_DBG "APPE mode!"
		if [ "$is_ip6" = "0" ]; then
			debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip 255.255.255.255 no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0"
			ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip 255.255.255.255 no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0 > /dev/null
		else
			debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip6 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip $gip no no no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0"
			ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip6 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip $gip no no no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0	> /dev/null
		fi
		debug_log $LOG_LV_DBG "ssdk_sh acl list bind $list_id 0 0 $bind_port"
		ssdk_sh acl list bind $list_id 0 0 $bind_port > /dev/null
	else
		#QCA807X
		debug_log $LOG_LV_DBG "HPPE mode!"
		#if [ "$is_ip6" = "0" ]; then
		#	debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip 255.255.255.255 no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0"
		#	ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip4 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip 255.255.255.255 no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0 > /dev/null
		#else
		#	debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip6 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip $gip no no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0"
		#	ssdk_sh acl rule add $list_id $rule_id 1 no 0 0 ip6 no no no no no no no no no no no no no no no no no no no no no no no $sip_str yes $gip $gip no no no no no no no no no no no no no no no no no no no no no no no no yes no no yes $port no no no no no no no 0 0 no no no no no no no $policer_str no no no no no no no no no no no no 0 > /dev/null
		#fi
		#debug_log $LOG_LV_DBG "ssdk_sh acl list bind $list_id 0 0 $bind_port"
		#ssdk_sh acl list bind $list_id 0 0 $bind_port > /dev/null
	fi
}

commit_mcast_all(){
	local list_id list_pri rule_id policer_id i
	local alias_valid alias_ipv6 alias_sip alias_gip
	local alias_port alias_bitrate alias_policer

	/etc/omci/script/qca/policer.sh flushEntry mcast
	for i in $(seq 1 36); do
		eval "alias_valid="$"mcast_entry_valid_${i}"
		eval "alias_ipv6="$"mcast_entry_ipv6_${i}"
		eval "alias_sip="$"mcast_entry_sip_${i}"
		eval "alias_gip="$"mcast_entry_gip_${i}"
		eval "alias_port="$"mcast_entry_port_${i}"
		eval "alias_bitrate="$"mcast_entry_bitrate_${i}"
		eval "alias_policer="$"mcast_entry_policer_${i}"

		if [ "$alias_valid" = "1" ]; then
			list_id=$((mcast_list+(i-1)/8))
			list_pri=$mcast_pri
			rule_id=$(((i-1)%8))
			ssdk_sh acl rule del $list_id $rule_id 1 > /dev/null
			if [ $alias_bitrate -gt 0 ]; then
				policer_id=$(/etc/omci/script/qca/policer.sh getMod1stValid mcast)
            	/etc/omci/script/qca/policer.sh setMeterRate index $policer_id rate $alias_bitrate burst 0 > /dev/null
            	sed -i 's/mcast_entry_policer_'"${i}"'=.*/mcast_entry_policer_'"${i}"'='"$policer_id"'/g' $MCAST_ENTRY_PATH
            fi
        	printf '%-3d\t%-2d\t%-2d\t%-3d\t%d\t%-15s\t%-15s\t%-7s\n' $list_id $list_pri $rule_id $policer_id $alias_ipv6 "$alias_sip" "$alias_gip" "$alias_port"
        	commit_mcast $list_id $rule_id $alias_ipv6 $alias_sip $alias_gip $alias_port $policer_id
		fi
	done
	return 0
}

init(){
	local list_id list_pri
	local prv_list_id=0
	local prv_list_pri=0

	flush_mcast_all
	for i in $(seq 1 36); do
		list_id=$((mcast_list+(i-1)/8))
		list_pri=$mcast_pri
		if [ $list_id -ne $prv_list_id -o $list_pri -ne $prv_list_pri ]; then
			debug_log $LOG_LV_DBG "ssdk_sh acl list create $list_id $list_pri"
			ssdk_sh acl list create $list_id $list_pri > /dev/null
			prv_list_id=$list_id
			prv_list_pri=$list_pri
		fi
	done
	echo "mcast acl init!"
}

usage () {
        echo "$0 [addm|delm] ipv6 sip gip ports [bitrate]"
		echo "ipv6 [0|1] sip x.x.x.x gip x.x.x.x ports x,x bitrate kbps"
		echo "$0 [flush_all|show|commit|init]"
		echo "MCAST_DBG=7 print debug log"
        exit 1
}

[ $# -ne 6 -a "$1" == "addm" ] && usage;
[ $# -ne 5 -a "$1" == "delm" ] && usage;
[ $# -ne 1 -a "$1" == "flush_all" ] && usage;
[ $# -ne 1 -a "$1" == "show" ] && usage;
[ $# -ne 1 -a "$1" == "commit" ] && usage;
[ $# -ne 1 -a "$1" == "init" ] && usage;

case $1 in
	addm)		add_mcast $2 $3 $4 $5 $6;;
	delm)		del_mcast $2 $3 $4 $5;;
	flush_all)		flush_mcast_all;;
	show)		show_mcast_all;;
	commit)		commit_mcast_all;;
	init)		init;;
	*)			usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
