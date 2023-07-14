#!/bin/sh

. /etc/omci/script/qca/acl.inc
. /etc/omci/script/qca/util.sh

SCRIPT=$0
MACFILTER_TABLE=/var/macfilter_table
ACL_UTIL_SH=/etc/omci/script/qca/acl_util.sh

LOG_LVL=${MAC_FILTER_DBG:-3}

ENTRY_MAC_CHK=1		# MAC addr check, 0: disable, 1: enable

max_rule_num=$(( $ACL_RULE_NUM - 1 ))
max_group_num=$(( $ACL_MOD_MACFILTER_NUM - 1 ))
max_index_num=$(( $ACL_MOD_MACFILTER_NUM * $ACL_RULE_NUM - 1 ))
acl_list_macfilter_base=$ACL_MOD_MACFILTER_START

MAX_PORT_NUM=8
MAX_PORT_ID=7
MIN_PORT_ID=0
DEF_MAC_ADDR="00-00-00-00-00-00"
DEF_MAC_MASK="ff-ff-ff-ff-ff-ff"
SOC_TYPE=""

MACFILTER_LOCKFILE="/var/run/macfilter.lock"			# This lock file is used to protect mac filter table
MACFILTER_LOCKFILE_TO=30


# $1 : port
# $3 : da_addr
# $5 : sa_addr
macfilter_find_table_entry_duplicated_index() {
	local port=$1
	local da_addr=$2
	local sa_addr=$3
	local gid eid
	local g_used g_port
	local e_used e_da_addr e_sa_addr e_index
	local i j

	for i in $(seq 0 $max_group_num);do
		g_used="$(eval echo \$macfilter_group${i}_used)"
		if [ "$g_used" = "1" ];then
			g_port="$(eval echo \$macfilter_group${i}_port)"
			if [ "$g_port" = "$port" ];then
				for j in $(seq 0 $max_rule_num);do
					e_used="$(eval echo \$macfilter_group${i}_e${j}_used)"
					if [ "$e_used" = "1" ];then
						e_da_addr="$(eval echo \$macfilter_group${i}_e${j}_da_addr)"
						e_sa_addr="$(eval echo \$macfilter_group${i}_e${j}_sa_addr)"
						if [ "$da_addr" = "$e_da_addr" ] && [ "$sa_addr" = "$e_sa_addr" ];then
							e_index="$(eval echo \$macfilter_group${i}_e${j}_index)"
							echo "$e_index"
							return 0
						fi
					fi
				done
			fi
		fi
	done

	echo "$e_index"
	return 0
}

# $1 : port
macfilter_find_table_entry_vaild_index() {
	local port=$1
	local gid eid vindex
	local g_used g_port e_used may_index
	local i j

	for i in $(seq 0 $max_group_num);do
		g_used="$(eval echo \$macfilter_group${i}_used)"
		if [ "$g_used" = "1" ];then
			g_port="$(eval echo \$macfilter_group${i}_port)"
			if [ "$g_port" = "$port" ];then
				for j in $(seq 0 $max_rule_num);do
					e_used="$(eval echo \$macfilter_group${i}_e${j}_used)"
					if [ "$e_used" = "0" ];then
						vindex="$(eval echo \$macfilter_group${i}_e${j}_index)"
						gid=$i
						eid=$j
						break
					fi
				done
				[ "$vindex" != "" ] && break
			fi
		else
			if [ "$may_index" = "" ];then
				may_index="$(eval echo \$macfilter_group${i}_e0_index)"
				gid=$i
				eid=0
			fi
		fi
	done

	if [ "$vindex" != "" ];then
		echo "$vindex"
	elif [ "$may_index" != "" ];then
		echo "$may_index"
	else
		echo ""
		return 1
	fi

	return 0
}

# $1 : group
macfilter_update_table_by_group() {
	local gid=$1
	local count=0
	local bitmap=0x0
	local acl_list
	local g_used
	local i

	for i in $(seq 0 $max_rule_num);do
		e_used="$(grep macfilter_group${gid}_e${i}_used $MACFILTER_TABLE | cut -d= -f2)"
		if [ "$e_used" = "1" ];then
			count=$(( $count + 1 ))
			bitmap=$(( $bitmap | 0x1 << $i ))
		fi
	done

	bitmap=`printf 0x%x $bitmap`
	if [ "$count" = "0" ];then
		acl_list=$(( $acl_list_macfilter_base + $gid ))
		g_used="$(grep macfilter_group${gid}_used $MACFILTER_TABLE | cut -d= -f2 )"

		sed -i 's/macfilter_group'"${gid}"'_used=.*/macfilter_group'"${gid}"'_used=0/g' $MACFILTER_TABLE
		sed -i 's/macfilter_group'"${gid}"'_port=.*/macfilter_group'"${gid}"'_port=/g' $MACFILTER_TABLE
		sed -i 's/macfilter_group'"${gid}"'_rule_count=.*/macfilter_group'"${gid}"'_rule_count=0/g' $MACFILTER_TABLE
		sed -i 's/macfilter_group'"${gid}"'_rule_bitmap=.*/macfilter_group'"${gid}"'_rule_bitmap=0x0/g' $MACFILTER_TABLE

		if [ "$g_used" != "0" ];then
			eval $ACL_UTIL_SH destroyAclList $ACL_MOD_MACFILTER $acl_list
		fi
	else
		sed -i 's/macfilter_group'"${gid}"'_used=.*/macfilter_group'"${gid}"'_used=1/g' $MACFILTER_TABLE
		sed -i 's/macfilter_group'"${gid}"'_rule_count=.*/macfilter_group'"${gid}"'_rule_count='"${count}"'/g' $MACFILTER_TABLE
		sed -i 's/macfilter_group'"${gid}"'_rule_bitmap=.*/macfilter_group'"${gid}"'_rule_bitmap='"${bitmap}"'/g' $MACFILTER_TABLE
	fi

	return 0
}

# $1 : group id
# $2 : entry id
macfilter_clear_table_by_group_entry() {
	local gid=$1
	local eid=$2

	# Default Value
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_used=.*/macfilter_group'"${gid}"'_e'"${eid}"'_used=0/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_action=.*/macfilter_group'"${gid}"'_e'"${eid}"'_action=0/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_da_en=.*/macfilter_group'"${gid}"'_e'"${eid}"'_da_en=0/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_da_addr=.*/macfilter_group'"${gid}"'_e'"${eid}"'_da_addr=0/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_sa_en=.*/macfilter_group'"${gid}"'_e'"${eid}"'_sa_en=0/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_sa_addr=.*/macfilter_group'"${gid}"'_e'"${eid}"'_sa_addr=0/g' $MACFILTER_TABLE

	return 0
}

# $1 : index
macfilter_clear_table_by_index() {
	local index=$1
	local gid=$(( $index / $ACL_RULE_NUM ))
	local eid=$(( $index % $ACL_RULE_NUM ))
	local e_index=$(eval echo \$macfilter_group${gid}_e${eid}_index)

	if [ "$index" = "$e_index" ];then
		macfilter_clear_table_by_group_entry $gid $eid
		macfilter_update_table_by_group $gid
	fi

	return 0
}

# $1 : group
macfilter_clear_table_by_group() {
	local group=$1
	local i

	for i in $(seq 0 $max_rule_num);do
		macfilter_clear_table_by_group_entry $group $i
	done

	macfilter_update_table_by_group $group

	return 0
}

# $1 : port
macfilter_clear_table_by_port() {
	local port=$1
	local g_used g_port
	local i

	for i in $(seq 0 $max_group_num);do
		g_used="$(eval echo \$macfilter_group${i}_used)"
		g_port="$(eval echo \$macfilter_group${i}_port)"
		if [ "$g_used" = "1" -a "$g_port" = "$port" ];then
			macfilter_clear_table_by_group $i
		fi
	done

	return 0
}

# $1 : group id
# $2 : port
macfilter_set_table_group_port() {
	local gid=$1
	local port=$2
	local g_used="$(eval echo \$macfilter_group${gid}_used)"
	local g_port="$(eval echo \$macfilter_group${gid}_port)"

	if [ "$g_used" = "1" ];then
		if [ "$g_port" != "" ] && [ "$port" != "" ] && [ "$g_port" != "$port" ];then
			echo "macfilter set port error."
			return 1
		elif [ "$g_port" = "$port" ];then
			return 0
		fi
	fi

	if [ "$port" = "" ];then
		sed -i 's/macfilter_group'"${gid}"'_port=.*/macfilter_group'"${gid}"'_port=/g' $MACFILTER_TABLE
	else
		sed -i 's/macfilter_group'"${gid}"'_port=.*/macfilter_group'"${gid}"'_port='"${port}"'/g' $MACFILTER_TABLE
	fi

	return 0
}

macfilter_set_table_group_rule() {
	local gid=$1
	local eid=$2
	local mac_dst_cfg mac_src_cfg action_cfg
	local mac_mask="ff-ff-ff-ff-ff-ff"
	local acl_list=$(( $acl_list_macfilter_base + $gid ))

	e_action="$(eval echo \$macfilter_group${gid}_e${eid}_action)"
	e_da_en="$(eval echo \$macfilter_group${gid}_e${eid}_da_en)"
	e_sa_en="$(eval echo \$macfilter_group${gid}_e${eid}_sa_en)"

	if [ "$e_da_en" = "1" ];then
		e_da_addr="$(eval echo \$macfilter_group${gid}_e${eid}_da_addr)"
		mac_dst_cfg="yes $e_da_addr $mac_mask"
	else
		mac_dst_cfg="no"
	fi

	if [ "$e_sa_en" = "1" ];then
		e_sa_addr="$(eval echo \$macfilter_group${gid}_e${eid}_sa_addr)"
		mac_src_cfg="yes $e_sa_addr $mac_mask"
	else
		mac_src_cfg="no"
	fi

	if [ "$e_action" = "0" ];then
		action_cfg="yes no"
	else
		action_cfg="no yes"
	fi

	if [ "$SOC_TYPE" = "" ];then
		SOC_TYPE=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	fi

	if [ "$SOC_TYPE" = "APPE" ];then
		ret=$(eval "ssdk_sh acl rule add $acl_list $eid 1 no 0 0 mac no no no no no $mac_dst_cfg $mac_src_cfg no no no no no no no no no no no no no no no no no no no no no no no $action_cfg no no no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0" > /dev/null)
	else
		ret=$(eval "ssdk_sh acl rule add $acl_list $eid 1 no 0 0 mac no no no no no $mac_dst_cfg $mac_src_cfg no no no no no no no no no no no no no no no no no no no no no no $action_cfg no no no no no no no no no 0 0 no no no no no no no no no no no no no no no no no no no no 0 > /dev/null")
	fi

	return 0
}

# $1 : group id
macfilter_set_table_entry_by_group() {
	local gid=$1
	local e_used
	local i

	for i in $(seq 0 $max_rule_num);do
		e_used="$(eval echo \$macfilter_group${gid}_e${i}_used)"
		if [ "$e_used" = "1" ];then
			macfilter_set_table_group_rule $gid $i
		fi
	done

	return 0
}

# $1 : group id
# $2 : port
macfilter_bind_table_group_port() {
	local gid=$1
	local port=$2
	local acl_list=$(( $acl_list_macfilter_base + $gid ))

	eval ssdk_sh acl list bind $acl_list 0 0 $port > /dev/null

	return 0
}

# $1 : <string> mode: "all"|"", "port", "force"
# $2 : port
macfilter_flush_table() {
	local mode=$(echo "$1" | awk '{print toupper($0)}')
	local flush_all=0 force=0
	local port acl_list acl_rule g_used g_port
	local i

	case $mode in
		"ALL"|"")	flush_all=1;;
		"FORCE")	force=1;;
		"PORT")		if [ "$2" = "" ];then
					flush_all=1
				else
					port=$2
				fi
				;;
		*)		return 1;;
	esac

	for i in $(seq 0 $max_group_num);do
		acl_list=$(( $acl_list_macfilter_base + $i ))
		if [ "$force" = "1" ];then
			eval macfilter_clear_table_by_group $i
		else
			g_used="$(eval echo \$macfilter_group${i}_used)"
			g_port="$(eval echo \$macfilter_group${i}_port)"
			if [ "$g_used" = "1" ];then
				if [ "$flush_all" = "1" ]||[ "$flush_all" = "0" -a "$g_port" = "$port" ] ;then
					eval macfilter_clear_table_by_group $i
				fi
			fi
		fi
	done

	return 0
}

# $1 : <string> mode: "all"|"", "port"
# $2 : port
macfilter_commit_table() {
	local mode=$(echo "$1" | awk '{print toupper($0)}')
	local commit_all=0
	local port acl_list acl_rule g_used g_port
	local i

	case $mode in
		"ALL"|"")	commit_all=1;;
		"PORT")		if [ "$2" = "" ];then
					commit_all=1
				else
					port=$2
				fi
				;;
		*)		return 1;;
	esac

	for i in $(seq 0 $max_group_num);do
		g_used="$(eval echo \$macfilter_group${i}_used)"
		if [ "$g_used" = "1" ];then
			acl_list=$(( $acl_list_macfilter_base + $i ))
			g_port="$(eval echo \$macfilter_group${i}_port)"
			if [ "$commit_all" = "1" -a "$g_port" != "" ] || [ "$commit_all" = "0" -a "$g_port" = "$port" ];then
				eval $ACL_UTIL_SH destroyAclList $ACL_MOD_MACFILTER $acl_list
				eval $ACL_UTIL_SH createAclList $ACL_MOD_MACFILTER $acl_list $ACL_MOD_MACFILTER_PRI
				eval macfilter_set_table_entry_by_group $i
				eval macfilter_bind_table_group_port $i $g_port
			fi
		fi
	done
	return 0
}

# $1 : port
# $2 : da_en, 0: disable, 1: enable
# $3 : da_addr
# $4 : sa_en, 0: disable, 1: enable
# $5 : sa_addr
# $6 : action, 0:forward, 1: drop
macfilter_add_table_entry() {
	local port=$1
	local da_en=$2
	local da_mac_addr=$3
	local sa_en=$4
	local sa_mac_addr=$5
	local action=$6
	local v_index gid eid dup_index
	local da_mac_valid sa_mac_valid

	if [ $port -ge $MAX_PORT_NUM ];then
		echo "Invalid port ragne $MIN_PORT_ID ~ $MAX_PORT_ID. (Input port: $port)"
		return 1
	fi

	if [ "$da_en" = "1" ];then
		da_mac_valid=`echo $da_mac_addr | grep -E ^\([0-9a-fA-F]{2}[:.-]?\){5}[0-9a-fA-F]{2}`
		if [ -n $da_mac_valid ];then
			da_mac_addr=`echo $da_mac_addr | sed s/[:.]/-/g`
		else
			echo "Invalid ethernet MAC address format. (Input da_mac_addr:$da_mac_addr)"
			return 1
		fi
	else
		da_mac_addr=$DEF_MAC_ADDR
		da_en=0
	fi

	if [ "$sa_en" = "1" ];then
		sa_mac_valid=`echo $sa_mac_addr | grep -E ^\([0-9a-fA-F]{2}[:.-]?\){5}[0-9a-fA-F]{2}`
		if [ -n $sa_mac_valid ];then
			sa_mac_addr=`echo $sa_mac_addr | sed s/[:.]/-/g`
		else
			echo "Invalid ethernet MAC address format. (Input sa_mac_addr:$sa_mac_addr)"
			return 1
		fi
	else
		sa_mac_addr=$DEF_MAC_ADDR
		sa_en=0
	fi

	if [ "$action" != "1" ];then
		action=0
	fi

	if [ "$ENTRY_MAC_CHK" = "1" ];then
		dup_index=$(macfilter_find_table_entry_duplicated_index $port $da_mac_addr $sa_mac_addr)
		if [ "$dup_index" != "" ];then
			echo "Add macfilter table entry is duplicated. (index: $dup_index)"
			return 1
		fi
	fi

	v_index=$(macfilter_find_table_entry_vaild_index $port)
	if [ "$v_index" != "" ];then
		gid=$(( $v_index / $ACL_RULE_NUM ))
		eid=$(( $v_index % $ACL_RULE_NUM ))
	else
		echo "Can't find a valid macfilter table entry."
		return 1
	fi

	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_used=.*/macfilter_group'"${gid}"'_e'"${eid}"'_used=1/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_action=.*/macfilter_group'"${gid}"'_e'"${eid}"'_action='"${action}"'/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_da_en=.*/macfilter_group'"${gid}"'_e'"${eid}"'_da_en='"${da_en}"'/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_da_addr=.*/macfilter_group'"${gid}"'_e'"${eid}"'_da_addr='"${da_mac_addr}"'/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_sa_en=.*/macfilter_group'"${gid}"'_e'"${eid}"'_sa_en='"${sa_en}"'/g' $MACFILTER_TABLE
	sed -i 's/macfilter_group'"${gid}"'_e'"${eid}"'_sa_addr=.*/macfilter_group'"${gid}"'_e'"${eid}"'_sa_addr='"${sa_mac_addr}"'/g' $MACFILTER_TABLE

	eval macfilter_set_table_group_port $gid $port
	eval macfilter_update_table_by_group $gid

	echo "$v_index"
	return 0
}

# $1 : type
# $2 : v1
# $3 : v2
macfilter_del_table_entry() {
	local type=$(echo "$1" | awk '{print toupper($0)}')
	local index port mac_addr

	if [ "$type" = "INDEX" ];then
		index=$2
		eval macfilter_clear_table_by_index $index
	elif [ "$type" = "PORT" ];then
		port=$2
		eval macfilter_clear_table_by_port $port
	else
		echo "Input type incorrect. ($type)"
	fi

	return 0
}

# $1 : dump all
macfilter_get_status() {
	local dump_all=$(echo "$1" | awk '{print toupper($0)}')
	local total=$(( $ACL_MOD_MACFILTER_NUM * $ACL_RULE_NUM ))
	local used=0
	local free=0
	local i j

	printf "Group Used Port RuleCnt RuleBmp\n"
	printf "----- ---- ---- ------- -------\n"

	for i in $(seq 0 $max_group_num);do
		local g_used="$(eval echo \$macfilter_group${i}_used)"
		local g_port="$(eval echo \$macfilter_group${i}_port)"
		local g_rule_cnt="$(eval echo \$macfilter_group${i}_rule_count)"
		local g_rule_bmp="$(eval echo \$macfilter_group${i}_rule_bitmap)"

		if [ "$g_port" = "" ];then
			g_port="N/A"
		fi

		printf "%-5d %-4d %-4s %-7d %-7s\n" $i $g_used $g_port $g_rule_cnt "$g_rule_bmp"
	done

	printf "\n"

	printf "Index Group Entry Used Action  DA_EN   DA_Addr           SA_EN   SA_Addr\n"
	printf "----- ----- ----- ---- ------- ------- ----------------- ------- -----------------\n"

	for i in $(seq 0 $max_group_num);do
		for j in $(seq 0 $max_rule_num);do
			local e_used="$(eval echo \$macfilter_group${i}_e${j}_used)"
			local e_action e_da_en e_da_addr e_sa_en e_sa_addr e_index

			if [ "$dump_all" = "ALL" -o "$e_used" = "1" ];then
				e_index="$(eval echo \$macfilter_group${i}_e${j}_index)"
				e_action="$(eval echo \$macfilter_group${i}_e${j}_action)"
				e_da_en="$(eval echo \$macfilter_group${i}_e${j}_da_en)"
				e_da_addr="$(eval echo \$macfilter_group${i}_e${j}_da_addr)"
				e_sa_en="$(eval echo \$macfilter_group${i}_e${j}_sa_en)"
				e_sa_addr="$(eval echo \$macfilter_group${i}_e${j}_sa_addr)"

				if [ "$e_action" = "0" ];then
					e_action="Forward"
				else
					e_action="Drop"
				fi

				if [ "$e_da_en" = "0" ];then
					e_da_en="Disable"
				else
					e_da_en="Enable"
				fi

				if [ "$e_sa_en" = "0" ];then
					e_sa_en="Disable"
				else
					e_sa_en="Enable"
				fi

				if [ "$dump_all" = "ALL" -a "$j" = "0" -a "$i" != "0" ];then
					printf "\n"
				fi

				printf "%-5d %-5s %-5d %-4d %-7s %-7s %-17s %-7s %-17s\n" $e_index $i $j $e_used $e_action $e_da_en $e_da_addr $e_sa_en $e_sa_addr
			fi

			if [ "$e_used" = "1" ];then
				used=$(( $used + 1 ))
			fi
		done
	done
	printf "----------------------------------------------------------------------------------\n"
	free=$(( $total - $used ))
	printf "Total: %d, Used: %d, Free: %d\n" $total $used $free
	printf "\n"

	return 0
}

macfilter_init(){
	local i j

	if [ -f $MACFILTER_TABLE ];then
		macfilter_flush_table all
		rm -f $MACFILTER_TABLE
	fi

	echo "# MACFILTER Table Group/Rule information" >> $MACFILTER_TABLE
	echo "" >> $MACFILTER_TABLE

	for i in $(seq 0 $max_group_num);do
		echo "# Group ${i}" >> $MACFILTER_TABLE
		echo "macfilter_group${i}_used=0" >> $MACFILTER_TABLE
		echo "macfilter_group${i}_port=" >> $MACFILTER_TABLE
		echo "macfilter_group${i}_rule_count=0" >> $MACFILTER_TABLE
		echo "macfilter_group${i}_rule_bitmap=0x0" >> $MACFILTER_TABLE
		echo "" >> $MACFILTER_TABLE

		for j in $(seq 0 $max_rule_num);do
			local index=$(( $i * $ACL_RULE_NUM + $j ))
			echo "macfilter_group${i}_e${j}_index=$index" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_used=0" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_action=0" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_da_en=0" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_da_addr=\"00-00-00-00-00-00\"" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_sa_en=0" >> $MACFILTER_TABLE
			echo "macfilter_group${i}_e${j}_sa_addr=\"00-00-00-00-00-00\"" >> $MACFILTER_TABLE
			echo "" >> $MACFILTER_TABLE
		done
	done

	#echo "macfilter table init!"

	return 0
}

# main ##########################################################

if [ ! -f $MACFILTER_TABLE ];then
	macfilter_init
fi

. $MACFILTER_TABLE

usage () {
		echo "$0 init"
		echo "$0 addEntry <port> <da_en> <da_addr> <sa_en> <sa_addr> <action>"
		echo "$0 delEntry [index <index> | port <port>]"
		echo "$0 commit {all | port <port_id>}"
		echo "$0 flush {all | port <port_id> | force}"
		echo "$0 getStatus {all}"

		exit 1
}

[ $# -ne 1 -a "$1" == "init" ] && usage;
[ $# -ne 7 -a "$1" == "addEntry" ] && usage;
[ $# -gt 3 -a "$1" == "delEntry" ] && usage;
[ $# -gt 3 -a "$1" == "commit" ] && usage;
[ $# -gt 3 -a "$1" == "flush" ] && usage;
[ $# -gt 2 -a "$1" == "getStatus" ] && usage;

util_create_lockfile $MACFILTER_LOCKFILE $MACFILTER_LOCKFILE_TO
if [ "$?" != "0" ];then
	echo "$0: Create lock file fail."
	return 127
fi

case $1 in
	init)		macfilter_init;;
	addEntry)	macfilter_add_table_entry $2 $3 $4 $5 $6 $7;;
	delEntry)	macfilter_del_table_entry $2 $3;;
	commit)		macfilter_commit_table $2 $3;;
	flush)		macfilter_flush_table $2 $3;;
	getStatus)	macfilter_get_status $2;;
	*)		util_release_lockfile $MACFILTER_LOCKFILE
			usage;;
esac

util_release_lockfile $MACFILTER_LOCKFILE

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
