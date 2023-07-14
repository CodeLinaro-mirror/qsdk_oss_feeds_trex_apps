#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/acl.inc
. /etc/omci/script/qca/util.sh

acl_util_info_init(){
	local next start end mod tmp

	if [ -f $ACL_INFO ];then
		echo "" > $ACL_INFO
	fi

	for mod in $ACL_MOD_ORDER; do
		num="$(eval echo \$ACL_MOD_${mod}_NUM)"
		start="$(eval echo \$ACL_MOD_${mod}_START)"
		end=$( expr $start + $num \- 1 )

		echo -e "acl_module: $mod\n" >> $ACL_INFO
		for acl_id in $(seq $start $end); do
			echo "acl_${acl_id}_used: no" >> $ACL_INFO
			echo "acl_${acl_id}_rule_count: 0" >> $ACL_INFO
			echo "acl_${acl_id}_rule_list:" >> $ACL_INFO
			echo "" >> $ACL_INFO
		done
	done

	return 0
}

# $1: mod
# $2: acl id
acl_util_mod_acl_parameter_check() {
	local mod=$1
	local acl_id=$2
	local start end curr_used

	if [ `acl_util_mod_is_exist $mod` ];then
		return 1
	fi

	if [ ! $(echo "$acl_id" | grep '^[0-9]*$') ];then
		return 1
	fi

	start=$(acl_util_mod_get_start $mod)
	end=$(acl_util_mod_get_end $mod)

	if [ $acl_id -lt $start -o $acl_id -gt $end ];then
		return 1
	fi

	return 0
}

# $1: module name
# $2: acl_id
acl_util_mod_refresh(){
	local start end mod tmp
	local mod_order=$ACL_MOD_ORDER
	local mod_name=$(echo "$1" | awk '{print toupper($0)}')
	local mod_acl_id=$2
	local found=0

	if [ "$mod_name" = "" -o "$mod_name" = "ALL" ];then
		mod_order=$ACL_MOD_ORDER
	else
		for mod in $ACL_MOD_ORDER; do
			if [ "$mod" = "$mod_name" ];then
				mod_order=$mod
				found=1
				break
			fi
		done
		if [ "$found" = "0" ];then
			echo "Error module name $mod_name"
			return 1
		fi
	fi

	for mod in $mod_order; do
		num="$(eval echo \$ACL_MOD_${mod}_NUM)"
		start="$(eval echo \$ACL_MOD_${mod}_START)"
		end=$( expr $start + $num \- 1 )

		if [ $(echo "$mod_acl_id" | grep '^[0-9]*$') ];then
			if [ $mod_acl_id -ge $start -a $mod_acl_id -le $end ];then
				start=$mod_acl_id
				end=$mod_acl_id
			else
				echo "Mod: $mod, input acl id out of range. (range: $start ~ $end, input acl_id: $mod_acl_id)"
				return 1
			fi
		fi

		for acl_id in $(seq $start $end); do
			local op_list="used rule_count rule_list"
			local used="no"
			local rule_list=""
			local rule_count=0

			for rule_id in $(seq 0 $ACL_RULE_MAX );do
				rule_entry=$(ssdk_sh acl rule query $acl_id $rule_id | grep "Entry not found" | sed 's/[ \t]*$//')
				if [ "$rule_entry" != "Entry not found" ];then
					if [ "$rule_list" = "" ];then
						rule_list=$rule_id
					else
						rule_list=$(printf %s,%d $rule_list $rule_id)
					fi
					rule_count=$(expr $rule_count + 1)
				fi
			done

			if [ "$rule_count" != "0" ];then
				used="yes"
			fi

			for op in $op_list;do
				entry=$(grep -n acl_${acl_id}_${op} $ACL_INFO | sed 's/[ \t]//g')
				if [ "$entry" != "" ];then
					line_addr=$(echo $entry | cut -d: -f1)
					prev_value=$(echo $entry | cut -d: -f3)
					value=$(eval echo \$${op})

					if [ "$value" != "$prev_value" ];then
						info_cfg="acl_${acl_id}_${op}: $value"
						eval "sed -i '${line_addr}c\ ${info_cfg}' $ACL_INFO"
					fi
				fi
			done
		done
	done

	return 0
}

# $1: module name
# $2: acl_id
acl_util_mod_flush(){
	local start end mod tmp
	local mod_order=$ACL_MOD_ORDER
	local mod_name=$(echo "$1" | awk '{print toupper($0)}')
	local mod_acl_id=$2
	local found=0

	if [ "$mod_name" = "" -o "$mod_name" = "ALL" ];then
		mod_order=$ACL_MOD_ORDER
	else
		for mod in $ACL_MOD_ORDER; do
			if [ "$mod" = "$mod_name" ];then
				mod_order=$mod
				found=1
				break
			fi
		done
		if [ "$found" = "0" ];then
			echo "Error module name $mod_name"
			return 1
		fi
	fi

	for mod in $mod_order; do
		num="$(eval echo \$ACL_MOD_${mod}_NUM)"
		start="$(eval echo \$ACL_MOD_${mod}_START)"
		end=$( expr $start + $num \- 1 )

		if [ $(echo "$mod_acl_id" | grep '^[0-9]*$') ];then
			if [ $mod_acl_id -ge $start -a $mod_acl_id -le $end ];then
				start=$mod_acl_id
				end=$mod_acl_id
			else
				echo "Mod: $mod, input acl id out of range. (range: $start ~ $end, input acl_id: $mod_acl_id)"
				return 1
			fi
		fi

		for acl_id in $(seq $start $end); do
			local op_list="used rule_count rule_list"
			local used="no"
			local rule_list=""
			local rule_count=0
			local entry curr_used

			entry=$(grep -n acl_${acl_id}_used $ACL_INFO | sed 's/[ \t]//g')

			if [ "$entry" != "" ];then
				curr_used=$(echo $entry | cut -d: -f3)

				if [ "$curr_used" = "yes" ];then
					# Destroy an acl list
					eval ssdk_sh acl list destroy $acl_id > /dev/null

					for op in $op_list;do
						entry=$(grep -n acl_${acl_id}_${op} $ACL_INFO | sed 's/[ \t]//g')
						if [ "$entry" != "" ];then
							line_addr=$(echo $entry | cut -d: -f1)
							value=$(eval echo \$${op})
							info_cfg="acl_${acl_id}_${op}: $value"
							eval "sed -i '${line_addr}c\ ${info_cfg}' $ACL_INFO"
						fi
					done
				fi
			fi
		done
	done

	return 0
}

# $1: acl_id
acl_util_get_acl_used(){
	local acl_id=$1
	local acl_used="no"
	local entry

	if [ $(echo "$acl_id" | grep '^[0-9]*$') ];then
		entry=$(grep acl_${acl_id}_used $ACL_INFO | sed 's/[ \t]//g')
		if [ "$entry" != "" ];then
			acl_used="$(echo $entry | cut -d: -f2)"
			acl_used=$(echo "$acl_used" | awk '{print tolower($0)}')
		fi

		echo "$acl_used"

		return 0
	fi

	echo "Input parameter incorrect format. ($acl_id)"
	return 1
}

# $1: acl_id
acl_util_get_acl_rule_count(){
	local acl_id=$1
	local rule_count=0
	local entry

	if [ $(echo "$acl_id" | grep '^[0-9]*$') ];then
		entry=$(grep acl_${acl_id}_rule_count $ACL_INFO | sed 's/[ \t]//g')
		if [ "$entry" != "" ];then
			rule_count="$(echo $entry | cut -d: -f2)"
		fi

		echo "$rule_count"

		return 0
	fi

	echo "Input parameter incorrect format. ($acl_id)"
	return 1
}

# $1: acl_id
acl_util_get_acl_rule_list(){
	local acl_id=$1
	local rule_list=""
	local entry

	if [ $(echo "$acl_id" | grep '^[0-9]*$') ];then
		entry=$(grep acl_${acl_id}_rule_list $ACL_INFO | sed 's/[ \t]//g')
		if [ "$entry" != "" ];then
			rule_list="$(echo $entry | cut -d: -f2)"
		fi

		echo "$rule_list"

		return 0
	fi

	echo "Input parameter incorrect format. ($acl_id)"
	return 1
}

# $1: module name
acl_util_mod_is_exist(){
	local in_mod=$(echo "$1" | awk '{print toupper($0)}')
	local found=0

	for mod in $ACL_MOD_ORDER; do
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
acl_util_mod_get_num(){
	local mod=$(echo "$1" | awk '{print toupper($0)}')
	local num

	if [ `acl_util_mod_is_exist $mod` ];then
		return 1
	fi

	num=$(eval echo \$ACL_MOD_${mod}_NUM)
	echo "$num"
	return 0
}

# $1: module name
acl_util_mod_get_start(){
	local mod=$(echo "$1" | awk '{print toupper($0)}')
	local start

	if [ `acl_util_mod_is_exist $mod` ];then
		echo ""
		return 1
	fi

	start=$(eval echo \$ACL_MOD_${mod}_START)
	echo "$start"
	return 0
}

# $1: module name
acl_util_mod_get_end(){
	local mod=$(echo "$1" | awk '{print toupper($0)}')
	local start end num

	if [ `acl_util_mod_is_exist $mod` ];then
		echo ""
		return 1
	fi

	num="$(eval echo \$ACL_MOD_${mod}_NUM)"
	start="$(eval echo \$ACL_MOD_${mod}_START)"
	end=$( expr $start + $num \- 1 )

	echo "$end"
	return 0
}

# $1: module name
acl_util_mod_get_pri(){
	local mod=$(echo "$1" | awk '{print toupper($0)}')
	local pri="$(eval echo \$ACL_MOD_${mod}_PRI)"

	if [ `acl_util_mod_is_exist $mod` ];then
		echo ""
		return 1
	fi

	echo "$pri"
	return 0
}

# $1: mod
# $2: acl id
# $3: priority
acl_util_mod_acl_list_create() {
	local mod=$1
	local acl_id=$2
	local pri=$3
	local used

	if [ `acl_util_mod_acl_parameter_check $mod $acl_id` ];then
		return 1
	fi

	used=$(acl_util_get_acl_used $acl_id)
	if [ "$used" = "no" ];then
		eval ssdk_sh acl list destroy $acl_id > /dev/null
		eval ssdk_sh acl list create $acl_id $pri > /dev/null
	fi

	return 0
}

# $1: mod
# $2: acl id
acl_util_mod_acl_list_destroy() {
	local mod=$1
	local acl_id=$2

	if [ `acl_util_mod_acl_parameter_check $mod $acl_id` ];then
		return 1
	fi

	eval ssdk_sh acl list destroy $acl_id > /dev/null

	eval acl_util_mod_refresh $mod $acl_id > /dev/null

	return 0
}

# $1: mod
# $2: acl id
# $3: rule id
acl_util_mod_acl_rule_delete() {
	local mod=$1
	local acl_id=$2
	local rule_id=$3

	if [ `acl_util_mod_acl_parameter_check $mod $acl_id` ];then
		return 1
	fi

	if [ ! $(echo "$rule_id" | grep '^[0-9]*$') ];then
		return 1
	fi

	if [ $rule_id -gt $ACL_RULE_MAX ];then
		return 1
	fi

	eval ssdk_sh acl rule del $acl_id $rule_id 1 > /dev/null

	eval acl_util_mod_refresh $mod $acl_id

	return 0
}

# $1: port
# $2: meter type 0: port, 1: multicast 2: broadcast
# $3: meter id
acl_util_mod_acl_set_port_rate() {
	local mod="port_rate"
	local port=$1
	local meter_type=$2
	local meter_id=$3
	local port_base=$(acl_util_mod_get_start $mod)
	local acl_id=$(expr $port_base + $port)
	local soc_t=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local rule_id rule_pri mac_da mac_da_mask
	local acl_pri=$(acl_util_mod_get_pri $mod)

	case $meter_type in
		0)	rule_id=$ACL_PORT_RATE_RULE
			rule_pri=$ACL_PORT_RATE_RULE_PRI
			;;
		1)	rule_id=$ACL_STORM_MULTICAST_RULE
			rule_pri=$ACL_STORM_MULTICAST_RULE_PRI
			;;
		2)	rule_id=$ACL_STORM_BROADCAST_RULE
			rule_pri=$ACL_STORM_BROADCAST_RULE_PRI
			;;
		*)	echo "Input incorrect meter type ($meter_type)"
			return 1
			;;
	esac

	eval acl_util_mod_acl_list_create $mod $acl_id $acl_pri > /dev/null

	# Delete acl rule
	eval ssdk_sh acl rule del $acl_id $rule_id 1 > /dev/null

	case $meter_type in
		0)	if [ "$soc_t" = "APPE" ];then
				ret=$(eval "ssdk_sh acl rule add $acl_id $rule_id 1 no $rule_pri 0 mac no no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no yes $meter_id no no no no no no no no no no no no 0")
			else
				ret=$(eval "ssdk_sh acl rule add $acl_id $rule_id 1 no $rule_pri 0 mac no no no no no no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no yes $meter_id no no no no no no no no no no no no 0")
			fi
			;;
		1|2)	if [ "$meter_type" = "1" ];then
				mac_da=$ACL_MAC_MCAST
				mac_da_mask=$ACL_MAC_MCAST_MASK
			else
				mac_da=$ACL_MAC_BCAST
				mac_da_mask=$ACL_MAC_BCAST_MASK
			fi


			if [ "$soc_t" = "APPE" ];then
				ret=$(eval "ssdk_sh acl rule add $acl_id $rule_id 1 no $rule_pri 0 mac no no no no no yes $mac_da $mac_da_mask no no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no yes $meter_id no no no no no no no no no no no no 0")
			else
				ret=$(eval "ssdk_sh acl rule add $acl_id $rule_id 1 no $rule_pri 0 mac no no no no no yes $mac_da $mac_da_mask no no no no no no no no no no no no no no no no no no no no no no no yes no no no no no no no no no no 0 0 no no no no no no no yes $meter_id no no no no no no no no no no no no 0")
			fi
			;;
		*)	echo "Input incorrect meter type ($meter_type)"
			return 1
			;;
	esac

	ret=$(echo "$ret" | grep "operation done" | sed 's/\.//g')
	if [ "$ret" = "operation done" ];then
		eval ssdk_sh acl list bind $acl_id 0 0 $port  > /dev/null
		eval acl_util_mod_refresh $mod $acl_id
		return 0
	else
		echo "$cmd"
		echo "ret: $ret"
		return 1
	fi
}

# $1: port
# $2: meter type 0: port, 1: multicast 2: broadcast
acl_util_mod_acl_get_port_rate_meter_id() {
	local mod="port_rate"
	local port=$1
	local meter_type=$2
	local meter_id
	local port_base=$(acl_util_mod_get_start $mod)
	local acl_id=$(expr $port_base + $port)
	local rule_id rule_policer policer_en meter_id

	case $meter_type in
		0)	rule_id=$ACL_PORT_RATE_RULE
			;;
		1)	rule_id=$ACL_STORM_MULTICAST_RULE
			;;
		2)	rule_id=$ACL_STORM_BROADCAST_RULE
			;;
		*)	echo "Input incorrect meter type ($meter_type)"
			return 1
			;;
	esac

	rule_policer=$(ssdk_sh acl rule query $acl_id $rule_id | grep "policer_en")
	policer_en=$(expr "$rule_policer" : '.*\[policer_en\]:\([a-zA-Z]\{1,3\}\)')
	meter_id=$(expr "$rule_policer" : '.*\[policer_ptr\]:\([0-9]\{1,3\}\)')

	if [ "$policer_en" = "yes" -a "$meter_id" ];then
		echo "$meter_id"
		return 0
	fi

	return 1
}

# $1: module name
acl_util_get_status(){
	local module start end used free total

	printf "Module     Total Start End   Free\n"
	printf "---------- ----- ----- ----- -----\n"

	for mod in $ACL_MOD_ORDER; do
		module=$(echo "$mod" | awk '{print tolower($0)}')
		total=$(acl_util_mod_get_num $mod)
		start=$(acl_util_mod_get_start $mod)
		end=$(acl_util_mod_get_end $mod)
		free=0
		for i in $(seq $start $end);do
			used=$(acl_util_get_acl_used $i)
			if [ "$used" = "no" ];then
				free=$(expr $free + 1)
			fi
		done
		printf "%-10s %5d %5d %5d %5d\n" $module $total $start $end $free
	done
	return 0
}

# $1: module name
acl_util_mod_get_status(){
	local mod=$(echo "$1" | awk '{print tolower($0)}')
	local start end total pri

	if [ `acl_util_mod_is_exist $mod` ];then
		echo "Input module $mod is not exist."
		return 1
	fi

	total=$(acl_util_mod_get_num $mod)
	start=$(acl_util_mod_get_start $mod)
	end=$(acl_util_mod_get_end $mod)
	pri=$(acl_util_mod_get_pri $mod)

	printf "Module: %s\n" $mod
	printf "ACL Total: %d\n" $total
	printf "ACL Priority: %d\n\n" $pri
	printf "ACL ID Used Rule Count Rule List\n"
	printf "------ ---- ---------- --------------------\n"

	for acl_id in $(seq $start $end); do
		local used rule_list rule_count
		local entry curr_used

		used=$(acl_util_get_acl_used $acl_id)

		if [ "$?" != "0" ] ; then
			used="none"
		else
			rule_count=$(acl_util_get_acl_rule_count $acl_id)
			if [ "$rule_count" = "0" ];then
				rule_list="empty"
			else
				rule_list=$(acl_util_get_acl_rule_list $acl_id)
			fi
		fi

		printf "%-6d %-4s %-10d %-20s\n" $acl_id $used $rule_count $rule_list
	done
	echo ""

	return 0
}

acl_util_init(){
	acl_util_info_init
	acl_util_mod_refresh system_mgr
	acl_util_mod_refresh system_qos

	return 0
}

# main ##########################################################

if [ ! -f $ACL_INFO ];then
	acl_util_init
fi

usage () {
	# Command help
	echo -e "$0 init\n"
	echo -e "$0 refresh <module> <acl_id>\n"
	echo -e "$0 flush <module> <acl_id>\n"
	echo -e "$0 [getAclUsed|getAclRuleCount|getAclRuleList] <acl_id>\n"
	echo -e "$0 [getModNum|getModStart|getModEnd] <module>\n"
	echo -e "$0 getStatus\n"
	echo -e "$0 getModStatus <module>\n"
	echo -e "$0 createAclList <module> <acl_id> <acl_pri>\n"
	echo -e "$0 destroyAclList <module> <acl_id>\n"
	echo -e "$0 delAclRule <module> <acl_id> <rule_id>\n"
	echo -e "$0 setAclPortRate <port> <meter_type> <meter_id>\n"
	echo -e "$0 getAclPortRateMeter <port> <meter_type>\n"

	# Parameters
	echo -e "<module>     : \"system_mgr\" \"system_qos\" \"macfilter\" \"mcast\" \"port_rate\""
	echo -e "<acl_id>     : acl id range is 0 - 1023"
	echo -e "<acl_pri>    : acl priority range is 0 - 63, 0: lowest, 63: highest"
	echo -e "<rule_id>    : acl rule range is 0 - 7"
	echo -e "<rule_pri>   : acl rule priority range is 0 - 7, 0: lowest, 7: highest"
	echo -e "<meter_id>   : meter id range is 0 - 511"
	echo -e "<meter_type> : 0: port rate, 1: multicast storm, 2: broadcast storm"
	echo -e ""

	exit 1
}

[ $# -ne 1 -a "$1" == "init" ] && usage;
[ $# -gt 3 -a "$1" == "refresh" ] && usage;
[ $# -gt 3 -a "$1" == "flush" ] && usage;
[ $# -ne 2 -a "$1" == "getAclUsed" ] && usage;
[ $# -ne 2 -a "$1" == "getAclRuleCount" ] && usage;
[ $# -ne 2 -a "$1" == "getAclRuleList" ] && usage;
[ $# -ne 2 -a "$1" == "getModNum" ] && usage;
[ $# -ne 2 -a "$1" == "getModStart" ] && usage;
[ $# -ne 2 -a "$1" == "getModEnd" ] && usage;
[ $# -ne 1 -a "$1" == "getStatus" ] && usage;
[ $# -ne 2 -a "$1" == "getModStatus" ] && usage;
[ $# -ne 4 -a "$1" == "createAclList" ] && usage;
[ $# -ne 3 -a "$1" == "destroyAclList" ] && usage;
[ $# -ne 4 -a "$1" == "delAclRule" ] && usage;
[ $# -ne 4 -a "$1" == "setAclPortRate" ] && usage;
[ $# -ne 3 -a "$1" == "getAclPortRateMeter" ] && usage;

case $1 in
	init)			acl_util_init;;
	refresh)		acl_util_mod_refresh $2 $3;;
	flush)			acl_util_mod_flush $2 $3;;
	getAclUsed)		acl_util_get_acl_used $2;;
	getAclRuleCount)	acl_util_get_acl_rule_count $2;;
	getAclRuleList)		acl_util_get_acl_rule_list $2;;
	getModNum)		acl_util_mod_get_num $2;;
	getModStart)		acl_util_mod_get_start $2;;
	getModEnd)		acl_util_mod_get_end $2;;
	getStatus)		acl_util_get_status $2;;
	getModStatus)		acl_util_mod_get_status $2;;
	createAclList)		acl_util_mod_acl_list_create $2 $3 $4;;
	destroyAclList)		acl_util_mod_acl_list_destroy $2 $3;;
	delAclRule)		acl_util_mod_acl_rule_delete $2 $3 $4;;
	setAclPortRate)		acl_util_mod_acl_set_port_rate $2 $3 $4;;
	getAclPortRateMeter)	acl_util_mod_acl_get_port_rate_meter_id $2 $3;;
	*)			usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
