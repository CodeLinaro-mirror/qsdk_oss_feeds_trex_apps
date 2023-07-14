#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/policer.inc
. /etc/omci/script/qca/util.sh

policer_init(){
	local next start end mod tmp

	next=0
	for mod in $POLICER_MOD_ORDER; do
		num="$(eval echo \$POLICER_MOD_${mod}_NUM)"
		start=$next
		next=$( expr $start + $num )
		end=$( expr $next - 1 )
		mod_name=$(echo "$mod" | awk '{print tolower($0)}')

		echo "policer_map_${mod_name}_num=$num" >> $POLICER_MAP
		echo "policer_map_${mod_name}_start=$start" >> $POLICER_MAP
		echo "policer_map_${mod_name}_end=$end" >> $POLICER_MAP
		echo "" >> $POLICER_MAP
	done
}

# $1: index
policer_mod_entry_is_valid(){
	local index=$1
	local tmp

	tmp=$(ssdk_sh policer aclentry get $index | grep meter_enable | sed 's/[ \t]//g' | cut -d':' -f2)

	if [ "$tmp" = "no" ];then
		echo "$POLICER_ENTRY_VALID"
	else
		echo "$POLICER_ENTRY_INVALID"
	fi

	return 0
}

# $1: module name
policer_mod_is_exist(){
	local in_mod=$(echo "$1" | awk '{print toupper($0)}')
	local found=0

	for mod in $POLICER_MOD_ORDER; do
		if [ "$in_mod" = "$mod" ];then
			found=1
			break
		fi
	done

	if [ "$found" = "0" ];then
		echo "$in_mod is not found."
		return 1
	fi
}

# $1: module name
policer_mod_get_num(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local num

	if [ `policer_mod_is_exist $mod` ];then
		return 1
	fi

	num=$(eval echo \$policer_map_${mod}_num)
	echo "$num"
	return 0
}

# $1: module name
policer_mod_get_start(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local start

	if [ `policer_mod_is_exist $mod` ];then
		echo ""
		return 1
	fi

	start=$(eval echo \$policer_map_${mod}_start)
	echo "$start"
	return 0
}

# $1: module name
policer_mod_get_end(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local end

	if [ `policer_mod_is_exist $mod` ];then
		echo ""
		return 1
	fi

	end=$(eval echo \$policer_map_${mod}_end)
	echo "$end"
	return 0
}

# $1: module name
policer_mod_get_first_valid_index(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local start end index valid

	if [ `policer_mod_is_exist $mod` ];then
		return 1
	fi

	start=$(eval echo \$policer_map_${mod}_start)
	end=$(eval echo \$policer_map_${mod}_end)

	for i in $(seq $start $end);do
		valid=`policer_mod_entry_is_valid $i`

		if [ "$valid" = "$POLICER_ENTRY_VALID" ];then
			echo "$i"
			return 0
		fi
	done

	echo ""
	return 1
}

# $1: module name
policer_mod_get_all_mod_num(){
	local mod num total

	total=0
	for i in $POLICER_MOD_ORDER; do
		mod=$(echo "$i" | awk '{print tolower($0)}')
		num=$(eval echo \$policer_map_${mod}_num)
		total=$(expr $total + $num)
	done

	echo "$total"
	return 0
}

# $1: module name
policer_mod_get_all_mod_start(){
	local mod start

	for i in $POLICER_MOD_ORDER; do
		mod=$(echo "$i" | awk '{print tolower($0)}')
		start=$(eval echo \$policer_map_${mod}_start)

		if [ "$start" != "" ];then
			echo "$start"
			return 0
		fi
	done

	return 1
}

# $1: module name
policer_mod_get_all_mod_end(){
	local mod end

	for i in $POLICER_MOD_ORDER; do
		mod=$(echo "$i" | awk '{print tolower($0)}')
		end=$(eval echo \$policer_map_${mod}_end)
	done

	if [ "$end" != "" ];then
		echo "$end"
		return 0
	fi

	return 1
}

# $1: module name
# $2: index
policer_mod_flush_entry(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local start end valid
	local meter_state="no"
	local soc_t=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local index=$2

	if [ "$mod" = "all" ];then
		start=$POLICER_ENTRY_START
		end=$POLICER_ENTRY_END
	elif [ "$mod" = "all_mod" ];then
		start=$(policer_mod_get_all_mod_start)
		end=$(policer_mod_get_all_mod_end)
	elif [ "$mod" = "index" ];then
		if [ $(echo "$index" | grep '^[0-9]*$') ];then
			start=$index
			end=$index
		else
			echo "Input is incorrect format. (index=$index)"
			return 1
		fi
	else
		start=$(policer_mod_get_start $mod)
		end=$(policer_mod_get_end  $mod)
	fi

	if [ "$start" = "" -o "$end" = "" -o $start -lt $POLICER_ENTRY_START -o $end -gt $POLICER_ENTRY_END ];then
		echo "Range error, start=$start, end=$end"
		return 1
	fi

	for i in $(seq $start $end);do
		valid=`policer_mod_entry_is_valid $i`
		if [ "$valid" = "$POLICER_ENTRY_INVALID" ];then
			if [ "$soc_t" = "APPE" ];then
				eval ssdk_sh policer aclentry set $i \$${soc_t}_METER_TYPE_DEF $meter_state \$${soc_t}_POLICER_ENTRY_DEF > /dev/null
			else
				eval ssdk_sh policer aclentry set $i $meter_state \$${soc_t}_POLICER_ENTRY_DEF > /dev/null
			fi
		fi
	done

	return 0
}

# $1: index
policer_meter_get_entry_rate() {
	local index=$1
	local tmp_entry=$(ssdk_sh policer aclentry get $index)
	#local tmp
	local cir=$(echo "$tmp_entry" | sed 's/\[/\n\[/g' | grep "\[cir\]" | cut -d: -f2)
	local cbs=$(echo "$tmp_entry" | sed 's/\[/\n\[/g' | grep "\[cbs\]" | cut -d: -f2)
	local rx_rate rx_burst

	rx_rate=`printf %d $cir`
	rx_burst=`printf %d $cbs`

	echo "rx_rate=$rx_rate, rx_burst=$rx_burst"

	return 0
}

# $1: index
# $2: limit rate, unit: bps
# $3: burst size, unit: byte
policer_meter_set_entry_rate() {
	local index=$1
	local rate=$2
	local burst=$3
	local max_rate=$POLICER_MAX_RATE
	local min_rate=$POLICER_MIN_RATE
	local soc_t=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local limit_rate limit_rate_eir
	local burst_size burst_size_ebs
	local state

	if [ $rate -gt $max_rate ]; then
		limit_rate=$max_rate
	elif [ $rate -lt $min_rate -a $rate -ne 0 ]; then
		limit_rate=$min_rate
	else
		limit_rate=$rate
	fi

	if [ $limit_rate -eq 0 ];then
		state="$METER_DIS"
		burst_size=0
	else
		state="$METER_EN"
		if [ "$soc_t" != "HPPE" -a "$soc_t" != "APPE" ];then
			echo "Not support. SOC Type: $soc_t" > /dev/console
			return 1
		fi

		for i in $(seq 1 8) ; do
			local tmp_max_rate=$(eval echo \$${soc_t}_POLICER_METER_0${i}_MAX_RATE)
			local tmp_burst=$(eval echo \$${soc_t}_POLICER_METER_0${i}_BURST_DEF)

			if [ $limit_rate -le $tmp_max_rate ];then
				if [ $burst -lt $tmp_burst ];then
					burst_size=$tmp_burst
				else
					burst_size=$burst
				fi
				break
			fi
		done
	fi

	# Apply command
	if [ "$METER_MODE" = "$SRTCM" ];then
		limit_rate_eir=0
		burst_size_ebs=0
	else
		limit_rate_eir=$limit_rate
		burst_size_ebs=$burst_size
	fi

	if [ "$soc_t" = "APPE" ];then
		eval ssdk_sh policer aclentry set $index $METER_TYPE $state no $COLOR_BLIND $METER_MODE $UNIT_BYTE $limit_rate 0 $burst_size $limit_rate_eir 0 $burst_size_ebs 0 no no \$${soc_t}_YELLOW_TRAFFIC_DEF $RED_ACT \$${soc_t}_RED_TRAFFIC_DEF
	else
		eval ssdk_sh policer aclentry set $index $state no $COLOR_BLIND $METER_MODE $UNIT_BYTE $limit_rate $burst_size $limit_rate_eir $burst_size_ebs \$${soc_t}_YELLOW_TRAFFIC_DEF $RED_ACT \$${soc_t}_RED_TRAFFIC_DEF
	fi

	return 0
}

# $1: port id
policer_port_get_entry_rate() {
	local port=$1
	local tmp_entry=$(ssdk_sh policer portentry get $port)
	local cir=$(echo "$tmp_entry" | sed 's/\[/\n\[/g' | grep "\[cir\]" | cut -d: -f2)
	local cbs=$(echo "$tmp_entry" | sed 's/\[/\n\[/g' | grep "\[cbs\]" | cut -d: -f2)
	local rx_rate rx_burst

	rx_rate=`printf %d $cir`
	rx_burst=`printf %d $cbs`

	echo "rx_rate=$rx_rate, rx_burst=$rx_burst"

	return 0
}

# $1: port id
# $2: limit rate, unit: bps
# $3: burst size, unit: byte
# $4: frame type. Specifies the policer traffic frame type bitmap.
#     The range is 0x1-0x1f.
#     0x1 ¡V unicast
#     0x2 ¡V unknown unicast
#     0x4 ¡V multicast
#     0x8 ¡V unknown multicast
#     0x10 ¡V broadcast
policer_port_set_entry_rate() {
	local port=$1
	local rate=$2
	local burst=$3
	local frame_type=$(printf "0x%x" $4)
	local max_rate=$POLICER_MAX_RATE
	local min_rate=$POLICER_MIN_RATE
	local soc_t=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local limit_rate limit_rate_eir
	local burst_size burst_size_ebs
	local state

	if [ "$frame_type" = "" -o "$frame_type" = "0x0" ];then
		frame_type=$PORT_POLICER_FRAME_ALL
	else
		frame_type=$(( $frame_type & $PORT_POLICER_FRAME_ALL ))
		frame_type=$(printf "0x%x" $frame_type)
	fi

	if [ $rate -gt $max_rate ]; then
		limit_rate=$max_rate
	elif [ $rate -lt $min_rate -a $rate -ne 0 ]; then
		limit_rate=$min_rate
	else
		limit_rate=$rate
	fi

	if [ $limit_rate -eq 0 ];then
		state="$METER_DIS"
		burst_size=0
	else
		state="$METER_EN"
		if [ "$soc_t" != "HPPE" -a "$soc_t" != "APPE" ];then
			echo "Not support. SOC Type: $soc_t" > /dev/console
			return 1
		fi

		for i in $(seq 1 8) ; do
			local tmp_max_rate=$(eval echo \$${soc_t}_POLICER_METER_0${i}_MAX_RATE)
			local tmp_burst=$(eval echo \$${soc_t}_POLICER_METER_0${i}_BURST_DEF)

			if [ $limit_rate -le $tmp_max_rate ];then
				if [ $burst -lt $tmp_burst ];then
					burst_size=$tmp_burst
				else
					burst_size=$burst
				fi
				break
			fi
		done
	fi

	# Apply command
	if [ "$METER_MODE" = "$SRTCM" ];then
		limit_rate_eir=0
		burst_size_ebs=0
	else
		limit_rate_eir=$limit_rate
		burst_size_ebs=$burst_size
	fi

	# Apply command
	if [ "$soc_t" = "APPE" ];then
		eval ssdk_sh policer portentry set $port $METER_TYPE $state 0 no $COLOR_BLIND $frame_type $METER_MODE $UNIT_BYTE $limit_rate 0 $burst_size $limit_rate_eir 0 $burst_size_ebs 0 no no \$${soc_t}_YELLOW_TRAFFIC_DEF $RED_ACT \$${soc_t}_RED_TRAFFIC_DEF
	else
		eval ssdk_sh policer portentry set $port $state no $COLOR_BLIND $frame_type $METER_MODE $UNIT_BYTE $limit_rate $burst_size $limit_rate_eir $burst_size_ebs \$${soc_t}_YELLOW_TRAFFIC_DEF $RED_ACT \$${soc_t}_RED_TRAFFIC_DEF
	fi

	return 0
}

# $1: module name
policer_mod_get_status(){
	local module start end valid free total

	printf "Module    Total Start End   Free\n"
	printf "--------- ----- ----- ----- -----\n"

	for mod in $POLICER_MOD_ORDER; do
		module=$(echo "$mod" | awk '{print tolower($0)}')
		total=$(policer_mod_get_num $mod)
		start=$(policer_mod_get_start $mod)
		end=$(policer_mod_get_end $mod)
		free=0
		for i in $(seq $start $end);do
			valid=$(policer_mod_entry_is_valid $i)
			if [ "$valid" = "$POLICER_ENTRY_VALID" ];then
				free=$(expr $free + 1)
			fi
		done
		printf "%-9s %5d %5d %5d %5d\n" $module $total $start $end $free
	done
	return 0
}

# main ##########################################################

if [ ! -f $POLICER_MAP ];then
	policer_init
fi

. $POLICER_MAP

usage () {
	echo -e "$0 [getModNum|getModStart|getModEnd] <module>\n"
	echo -e "$0 [getModNumAll|getModStartAll|getModEndAll]\n"
	echo -e "$0 getMod1stValid <module>\n"
	echo -e "$0 getMeterRate index <int>\n"
	echo -e "$0 setMeterRate index <int> rate <kbps> burst <KByte>\n"
	echo -e "$0 getPortRate port <int>\n"
	echo -e "$0 setPortRate port <int> rate <kbps> burst <KByte> frame_type <bitmap>\n"
	echo -e "$0 flushEntry [all|all_mod|<module>|index <int>]\n"
	echo -e "$0 getStatus\n"
	echo -e "<module> : \"port\" \"storm_bc\" \"storm_mc\" \"policing\" \"mcast\"\n"
	echo -e "<frame_type> :"
	echo -e "\t\"0x1 unicast\""
	echo -e "\t\"0x2 unknown unicast\""
	echo -e "\t\"0x4 multicast\""
	echo -e "\t\"0x8 unknown multicast\""
	echo -e "\t\"0x10 broadcast\"\n"

	exit 1
}

[ $# -ne 2 -a "$1" == "getModNum" ] && usage;
[ $# -ne 2 -a "$1" == "getModStart" ] && usage;
[ $# -ne 2 -a "$1" == "getModEnd" ] && usage;
[ $# -ne 1 -a "$1" == "getModNumAll" ] && usage;
[ $# -ne 1 -a "$1" == "getModStartAll" ] && usage;
[ $# -ne 1 -a "$1" == "getModEndAll" ] && usage;
[ $# -ne 2 -a "$1" == "getMod1stValid" ] && usage;
[ $# -ne 3 -a "$1" == "getMeterRate" ] && usage;
[ $# -ne 7 -a "$1" == "setMeterRate" ] && usage;
[ $# -ne 3 -a "$1" == "getPortRate" ] && usage;
[ $# -ne 9 -a "$1" == "setPortRate" ] && usage;
[ $# -ne 2 -a $# -ne 3 -a "$1" == "flushEntry" ] && usage;
[ $# -ne 1 -a "$1" == "getStatus" ] && usage;

case $1 in
	getModNum)		policer_mod_get_num $2;;
	getModStart)		policer_mod_get_start $2;;
	getModEnd)		policer_mod_get_end $2;;
	getModNumAll)		policer_mod_get_all_mod_num;;
	getModStartAll)		policer_mod_get_all_mod_start;;
	getModEndAll)		policer_mod_get_all_mod_end;;
	getMod1stValid)		policer_mod_get_first_valid_index $2;;
	getMeterRate)		policer_meter_get_entry_rate $3;;
	setMeterRate)		policer_meter_set_entry_rate $3 $5 $7;;
	getPortRate)		policer_port_get_entry_rate $3;;
	setPortRate)		policer_port_set_entry_rate $3 $5 $7 $9;;
	flushEntry)		policer_mod_flush_entry $2 $3;;
	getStatus)		policer_mod_get_status $2;;
	*)			usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
