#!/bin/sh

. /etc/omci/script/qca/acl_map
. /etc/omci/script/qca/util.sh

PROTO_VLAN_ACL_INFO_PATH=/var/run/proto_vlan_acl_info
PROTO_VLAN_ACL_DEBUG_PATH=/var/run/proto_vlan_acl_debug

MACTAB_EXT_GLOBAL="/proc/trex/mactab_ext/global"
UNIMAP_FILE="/etc/omci/uni_mapping"

SCRIPT=$0
SOC_TYPE=`util_soc_get_chip_type | awk '{print toupper($0)}'`
LOG_LVL=${PROTO_VLAN_DBG:-3}

zero_mac="00:00:00:00:00:00"
zero_ip="0.0.0.0"
zero_v6ip="0::0"

uniport=
dp_port=
dp_port_uni=
dp_port_trex=
ifname=
swacl_act_redirect=


cidr_to_netmask() {
    value=$(( 0xffffffff ^ ((1 << (32 - $1)) - 1) ))
    echo "$(( (value >> 24) & 0xff )).$(( (value >> 16) & 0xff )).$(( (value >> 8) & 0xff )).$(( value & 0xff ))"
}

cidr_to_hostmask() {
    echo $(($(($((1 << $1)) - 1)) << $((32 - $1))))
}

prefix_to_mac_mask() {
    mask=$(echo $(($(($((1 << $1)) - 1)) << $((48 - $1)))))
    printf '%.2X\n' "$mask" | sed -r 's/(..)/\1-/g' | cut -d- -f -6
}

expand_ipv6() {
    ip=$1

	ip=$(echo $ip | sed 's/::$/::0/')
    # expand 0 if prefixed with ":"
    echo $ip | grep -qs "^:" && ip="0${ip}"

    # expand "::"
    if echo $ip | grep -qs "::"; then
        colons=$(echo $ip | sed 's/[^:]//g')
        missing=$(echo ":::::::::" | sed "s/$colons//")
        expanded=$(echo $missing | sed 's/:/:0/g')
		expanded=$(echo $expanded | sed 's/.$//')
        ip=$(echo $ip | sed "s/::/$expanded/")
    fi
    blocks=$(echo $ip | grep -o "[0-9a-f]\+")
    set $blocks

    printf "%04x:%04x:%04x:%04x:%04x:%04x:%04x:%04x\n"  0x$1 0x$2 0x$3 0x$4 0x$5 0x$6 0x$7 0x$8
}

is_valid_oui(){
	if [ `echo $1 | egrep "^([0-9a-fA-F]{2}:){2}[0-9a-fA-F]{2}$"` ]; then
		# valid
		echo "0"
	else
		# invalid
		echo "1"
	fi
}

is_valid_mac(){
	if [ `echo $1 | egrep "^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$"` ]; then
		# valid
		echo "0"
	else
		# invalid
		echo "1"
	fi
}

is_valid_ipv4(){

	if [ `echo $1 | egrep "(^[0-2][0-5]{1,2}?\.|^[3-9][0-9]?\.)([0-2][0-5]{1,2}?\.|[3-9][0-9]?\.)([0-2][0-5]{1,2}?\.|[3-9][0-9]?\.)([0-2][0-5]{1,2}?$|[3-9][0-9]?$)"` ]; then
		# valid
		echo "0"
	else
		# invalid
		echo "1"
	fi
}

is_valid_ipv6(){
	regex='^([0-9a-fA-F]{0,4}:){1,7}[0-9a-fA-F]{0,4}$'
	echo -n "$1" | awk '$0 !~ /'"$regex"'/{exit 1}'
	echo $?
}

prefixlen_to_ipv6_mask() {
	prefixlen=$1
	ipv6_mask=""

	for i in $(seq 0 7); do
		if [ $prefixlen -gt 17 ]; then
			ipv6_mask=$ipv6_mask"FFFF"
			prefixlen=$((prefixlen - 16))
		else
			if [ $prefixlen -gt 0 ]; then
				mask=$(echo $(($(($((1 << prefixlen)) - 1)) << $((16 - prefixlen)))))
				ipv6_mask=$ipv6_mask$(printf '%02X\n' "$mask")
				prefixlen=0
			else
				ipv6_mask=$ipv6_mask"0000"
			fi
		fi

		if [ $i -lt 7 ]; then
			ipv6_mask=$ipv6_mask":"
		fi
    done

	echo $ipv6_mask
}


proto_vlan_max_uni_port(){

	sw_logical_port_uni_mask=$(sed -n '/sw_logical_port_uni_mask/{s/.*<sw_logical_port_uni_mask>//;s/<\/sw_logical_port_uni_mask.*//;p;}' /etc/omci/omcienv.xml)

	max_uni_port=0
	for i in $(seq 0 31);do
		if [ "$(($sw_logical_port_uni_mask >> $i))" == "0" ];then
			break
		fi
		max_uni_port=$((max_uni_port+1))
	done	

	echo $max_uni_port
}
# Function: proto_vlan_acl_uni_to_dp_port()
#    $1: port id
proto_vlan_acl_uni_to_dp_port(){
	local port=$1
	local use_unimap unimap_list unimap_if_list
	local tmp

	if [ ! -f $MACTAB_EXT_GLOBAL -o ! -f $UNIMAP_FILE ];then
		return 1
	fi

	use_unimap=$(cat $MACTAB_EXT_GLOBAL | grep "use_unimap" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_list=$(cat $MACTAB_EXT_GLOBAL | grep "uni_map:" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_if_list=$(cat $UNIMAP_FILE | grep "l2eth=" | cut -d'=' -f2)

	if [ "$use_unimap" = "" -o "$use_unimap" = 0 ];then
		return 1
	fi

	for i in $(seq 1 32);do
		tmp=$(eval "echo "$unimap_list" | awk -F',' '{print $"$i"}'")
		dp_port=$(echo "$tmp" | cut -d'=' -f2)
		uni_port=$(echo "$tmp" | cut -d'=' -f1 | grep -E -o "[0-9]+" )

		if [ "$dp_port" != "" -a "$uni_port" = "$port" ];then
			debug_log $LOG_LV_DBG "uni port: $1 ==> dp_port: $dp_port "
			break
		fi
	done

	dp_port_uni=$dp_port
	echo "$dp_port"

	return 0
}


# add field
proto_vlan_acl_rule_add_mac_field(){
	mac_field_str=""

	# 5 NULL items
	# Fake mac header field, SNAP/LLC other field, ethernet/other field, IP/NON-IP field, IPv4/IPv6 field
	mac_field_str="no no no no no"

	# mac dst addr field
	if [ "$dmac" = $zero_mac ]; then
		mac_field_str=$mac_field_str" no"
	else
		# dst mac addr, dst mac addr mask
		mac_field_str=$mac_field_str" yes "$(echo $dmac | sed 's/:/-/g')" "$(prefix_to_mac_mask $dmac_prefix)
		swacl_rule_str=$swacl_rule_str" dmac "$dmac" dmac_prefix "$dmac_prefix
	fi

	# mac src addr field
	if [ "$smac" = $zero_mac ]; then
		mac_field_str=$mac_field_str" no"
	else
		# src mac addr, src mac addr mask
		mac_field_str=$mac_field_str" yes "$(echo $smac | sed 's/:/-/g')" "$(prefix_to_mac_mask $smac_prefix)
		swacl_rule_str=$swacl_rule_str" smac "$smac" smac_prefix "$smac_prefix
	fi

	# ethernet type field
	if [ "$ethertype" = "0x0000" ]; then
		mac_field_str=$mac_field_str" no"
	else
		# ethernet type, ethernet type mask
		mac_field_str=$mac_field_str" yes "$ethertype" 0xFFFF"
		swacl_rule_str=$swacl_rule_str" ethertype "$ethertype
	fi

	# 9 NULL items
	# vlanid field, vlan tagged field, up field, cfi field, svlan tagged field,
	# stag vid field, stag pri field, stag dei field, cvlan tagged field
	mac_field_str=$mac_field_str" no no no no no no no no no"

	if [ "$vlantag_enable" = "0" ] ; then
		# ctag vid field, ctag pri field
		mac_field_str=$mac_field_str" no no"
	else
		# ctag vid field-> ctag vid opration-> ctag vid, ctag vid mask
		if [ "$vlantag_id" = "4097" ]; then
			mac_field_str=$mac_field_str" no"
		else
			mac_field_str=$mac_field_str" yes mask "$vlantag_id" 0xFFF"
			swacl_rule_str=$swacl_rule_str" vlanid "$vlantag_id
		fi

		#ctag pri field -> ctag pri, ctag pri mask
		if [ "$vlantag_pbit" = "8" ]; then
			mac_field_str=$mac_field_str" no"
		else
			mac_field_str=$mac_field_str" yes "$vlantag_pbit" 7"
			swacl_rule_str=$swacl_rule_str" pbit "$vlantag_pbit
		fi
	fi

	# 4 NULL items
	# ctag cfi field, vsi valid field, vsi field, pppoe session id field
	mac_field_str=$mac_field_str" no no no no"

	acl_rule_str=$acl_rule_str" "$mac_field_str

	#debug_log $LOG_LV_DBG "proto_vlan_acl_rule_add_mac_field(), acl_rule_str: $acl_rule_str"
}

proto_vlan_acl_rule_add_ip4_field(){
	ip4_field_str=""

	# ip4 src address field
	if [ "$sip" = "0.0.0.0" ]; then
		ip4_field_str="no"
	else
		# ip4 src addr, ip4 src addr mask
		ip4_field_str="yes "$sip" "$(cidr_to_netmask $sip_prefix)
		swacl_rule_str=$swacl_rule_str" sip "$sip " sip_prefix "$sip_prefix
	fi

	# ip4 dst address field
	if [ "$dip" = "0.0.0.0" ]; then
		ip4_field_str=$ip4_field_str" no"
	else
		# ip4 dst addr, ip4 dst addr mask
		ip4_field_str=$ip4_field_str" yes "$dip" "$(cidr_to_netmask $dip_prefix)
		swacl_rule_str=$swacl_rule_str" dip "$dip " dip_prefix "$dip_prefix
	fi

	# 3 NULL items
	# ripv1 field, dhcpv4 field, ipv4 option field
	ip4_field_str=$ip4_field_str" no no no"

	acl_rule_str=$acl_rule_str" "$ip4_field_str
}

proto_vlan_acl_rule_add_ip6_field(){
	ip6_field_str=""

	# ip6 src address field
	if [ "$v6sip" = $zero_v6ip ]; then
		ip6_field_str="no"
	else
		# ip6 src addr, ip6 src addr mask
		ip6_field_str="yes "$v6sip" "$(prefixlen_to_ipv6_mask $v6sip_prefix)
		swacl_rule_str=$swacl_rule_str" v6sip "$v6sip" v6sip_prefix "$v6sip_prefix
	fi

	# ip6 dst address field
	if [ "$v6dip" = $zero_v6ip ]; then
		ip6_field_str=$ip6_field_str" no"
	else
		# ip6 dst addr, ip6 dst addr mask
		ip6_field_str=$ip6_field_str" yes "$v6dip" "$(prefixlen_to_ipv6_mask $v6dip_prefix)
		swacl_rule_str=$swacl_rule_str" v6dip "$v6dip" v6dip_prefix "$v6dip_prefix
	fi

	# 5 NULL items
	# ip6 flow label field, dhcpv6 field, mobility header field, fragment header field, other header field
	ip6_field_str=$ip6_field_str" no no no no no"

	acl_rule_str=$acl_rule_str" "$ip6_field_str
}

proto_vlan_acl_rule_add_ip_field(){
	ip_field_str=""

	# ip protocol field
	if [ "$v4_protocol" = 0 -a "$v6_next_header" = 0 ]; then
		ip_field_str="no"
	elif [ "$rule_type_ip4_flag" = 1 ]; then
			ip_field_str="yes "$v4_protocol" 255"
		swacl_rule_str=$swacl_rule_str" v4_proto "$v4_protocol
	else
		ip_field_str="yes "$v6_next_header" 255"
		swacl_rule_str=$swacl_rule_str" v6_next_header "$v6_next_header
	fi

	# 1 NULL items
	# ip dscp field
	ip_field_str=$ip_field_str" no"

	if [ "$dport_start" = 0 ]; then
		# ip l4 dst port field
		ip_field_str=$ip_field_str" no"
	else
		# ip l4 dst port field, ip l4 dst port opration, ip l4 dst port low, ip l4 dst port high
		ip_field_str=$ip_field_str" yes range "$dport_start" "$dport_end
		swacl_rule_str=$swacl_rule_str" dport_start "$dport_start" dport_end "$dport_end
	fi

	if [ "$sport_start" = 0 ]; then
		# ip l4 src port field
		ip_field_str=$ip_field_str" no"
	else
		# ip l4 src port field, ip l4 src port opration, ip l4 src port low, ip l4 src port high
		ip_field_str=$ip_field_str" yes range "$sport_start" "$sport_end
		swacl_rule_str=$swacl_rule_str" sport_start "$sport_start" sport_end "$sport_end
	fi

	# 9 NULL items
	# tcp flags field, icmp type code field, fragment field, first fragment field, l3 ttl field,
	# l3 length field, l3 packet type field, ah header field, esp header field
	ip_field_str=$ip_field_str" no no no no no no no no no"

	acl_rule_str=$acl_rule_str" "$ip_field_str
}

proto_vlan_acl_rule_add_udf_field(){
	udf_field_str=""

	# 5 NULL items
	# user define field, udf0, udf1, udf2, udf3
	udf_field_str="no no no no no"

	if [ "$SOC_TYPE" = "APPE" ]; then
		# 1 NULL itmes
		# udfprofile
		udf_field_str=$udf_field_str" no"
	fi

	##################################
	# 1 NULL itmes
	# rule inverse
	udf_field_str=$udf_field_str" no"
	##################################

	acl_rule_str=$acl_rule_str" "$udf_field_str
}

proto_vlan_acl_rule_add_acl_action(){
	acl_act_str=""

	# permit
	acl_act_str="yes"

	# 2 NULL items
	# deny, rdt to cpu
	acl_act_str=$acl_act_str" no no"

	# rdt to port
	if [ "$rule_revert" = "0" ]; then
		acl_act_str=$acl_act_str" yes $dp_port_trex"
	else
		acl_act_str=$acl_act_str" yes $dp_port_uni"
	fi

	# 8 NULL items
	# copy to cpu, mirror, remark dscp, remark up, remark queue, modify vlan, nest vlan, stag vid
	acl_act_str=$acl_act_str" no no no no no no no 0"

	# ctag vid
	if [ "$vlan_mark" = "4097" ] ; then
		acl_act_str=$acl_act_str" 0"
	else
		acl_act_str=$acl_act_str" "$vlan_mark
		if [ "$cf_add_protocol_vlan_rules" = "2" ] ; then
			swacl_rule_str=$swacl_rule_str" vlanid_mark "$vlan_mark
		fi
	fi


	# 4 NULL items
	# lookup vid change, stag vid change, stag pri change, stag dei change
	acl_act_str=$acl_act_str" no no no no"

	if [ "$vlantag_enable" = "0" -a "$vlan_mark" = "4097" -a "$pbit_mark" = "8" ] ; then
		# ctag vid change, ctag pri change
		acl_act_str=$acl_act_str" no no"
	elif [ "$vlantag_enable" = "1" -a "$vlan_mark" = "4097" -a "$pbit_mark" = "8" ] ; then
		# ctag vid change, ctag format, ctag pri change
		acl_act_str=$acl_act_str" yes 0 no"
		if [ "$cf_add_protocol_vlan_rules" = "2" ] ; then
			swacl_rule_str=$swacl_rule_str" act_vlan_remove"
		fi
	else
		if [ $pbit_mark -lt 8 ] ; then
			# ctag vid change, ctag format, ctag pri change, ctag pri
			acl_act_str=$acl_act_str" yes 1 yes "$pbit_mark
			if [ "$cf_add_protocol_vlan_rules" = "2" ] ; then
				swacl_rule_str=$swacl_rule_str" pbit_mark "$pbit_mark
			fi
		else
			# ctag vid change, ctag format, ctag pri change
			acl_act_str=$acl_act_str" yes 1 no"
		fi
	fi

	# 15 NULL items
	# ctag cfi change, policer en, wcmp en, arp en, policy en, eg bypass, trigger intr, bypass bitmap change, enqueue priority change, 
	# internal dp change, service code change, cpu code change, sync toggle, meta data enable, qos res prec
	acl_act_str=$acl_act_str" no no no no no no no no no no no no no no 0"

	acl_rule_str=$acl_rule_str" "$acl_act_str

	#debug_log $LOG_LV_DBG "proto_vlan_acl_rule_add_acl_action(), acl_rule_str: $acl_rule_str"
}

proto_vlan_acl_rule_list_id_get(){
	found_flag=0

	# list exist?
	for i in $list_id_array; do
		eval "list_id_port="$"list_id_${i}_port"
		eval "list_id_rule_num="$"list_id_${i}_rule_num"

		if [ "$list_id_port" = "$dp_port" ] && [ $list_id_rule_num -ne 8 ]; then
			found_flag=1
			list_id=$i
			return 0
		fi
	done

	# find empty list
	for i in $list_id_array; do
		eval "list_id_port="$"list_id_${i}_port"
		eval "list_id_rule_num="$"list_id_${i}_rule_num"

		if [ "$list_id_port" = "99" ] ; then
			found_flag=1
			list_id=$i
			list_id_port=$dp_port
			eval "list_id_"$list_id"_port=$list_id_port"
			list_id_rule_num=0

			return 0
		fi
	done

	return 1
}

# add mac_rule/ip4_rule/ip6_rule
proto_vlan_acl_rule_add_mac(){
	acl_rule_str=""
	swacl_rule_str=""

	proto_vlan_acl_rule_add_mac_field
	proto_vlan_acl_rule_add_udf_field
	proto_vlan_acl_rule_add_acl_action

	proto_vlan_acl_rule_list_id_get

	# ssdk_sh acl rule add <list_id> <rule_id> <rule_nr> ,post routing enable, priority, acl pool, rule type
	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 mac $acl_rule_str > /dev/null
		#debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 mac $acl_rule_str "
		echo "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 mac $acl_rule_str" >> $PROTO_VLAN_ACL_DEBUG_PATH
	fi

	list_id_rule_num=$((list_id_rule_num+1))
	eval "list_id_"$list_id"_rule_num=$list_id_rule_num"

	if [ "$rule_revert" = "0" ]; then
		#add swacl
		echo rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect > /proc/swacl/cmd
		echo "rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect" >> $PROTO_VLAN_ACL_DEBUG_PATH
		#debug_log $LOG_LV_DBG "rule_add $swacl_rule_str ifname $ifname"
	fi
}

proto_vlan_acl_rule_add_ip4(){
	acl_rule_str=""
	swacl_rule_str=""

	proto_vlan_acl_rule_add_mac_field
	proto_vlan_acl_rule_add_ip4_field
	proto_vlan_acl_rule_add_ip_field
	proto_vlan_acl_rule_add_udf_field
	proto_vlan_acl_rule_add_acl_action
	proto_vlan_acl_rule_list_id_get

	# ssdk_sh acl rule add <list_id> <rule_id> <rule_nr> ,post routing enable, priority, acl pool, rule type
	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip4 $acl_rule_str > /dev/null
		#debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip4 $acl_rule_str "
		echo "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip4 $acl_rule_str" >> $PROTO_VLAN_ACL_DEBUG_PATH
	fi

	list_id_rule_num=$((list_id_rule_num+1))
	eval "list_id_"$list_id"_rule_num=$list_id_rule_num"

	if [ "$rule_revert" = "0" ]; then
		#add swacl
		echo rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect > /proc/swacl/cmd
		echo "rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect" >> $PROTO_VLAN_ACL_DEBUG_PATH
		debug_log $LOG_LV_DBG "rule_add $swacl_rule_str ifname $ifname"
	fi
}

proto_vlan_acl_rule_add_ip6(){
	acl_rule_str=""
	swacl_rule_str=""

	proto_vlan_acl_rule_add_mac_field
	proto_vlan_acl_rule_add_ip6_field
	proto_vlan_acl_rule_add_ip_field
	proto_vlan_acl_rule_add_udf_field
	proto_vlan_acl_rule_add_acl_action

	proto_vlan_acl_rule_list_id_get

	# ssdk_sh acl rule add <list_id> <rule_id> <rule_nr> ,post routing enable, priority, acl pool, rule type
	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip6 $acl_rule_str > /dev/null
		#debug_log $LOG_LV_DBG "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip6 $acl_rule_str "
		echo "ssdk_sh acl rule add $list_id $list_id_rule_num 1 no 0 0 ip6 $acl_rule_str" >> $PROTO_VLAN_ACL_DEBUG_PATH
	fi

	list_id_rule_num=$((list_id_rule_num+1))
	eval "list_id_"$list_id"_rule_num=$list_id_rule_num"

	if [ "$rule_revert" = "0" ]; then
		#add swacl
		echo rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect > /proc/swacl/cmd
		echo "rule_add $swacl_rule_str ifname $ifname $swacl_act_redirect" >> $PROTO_VLAN_ACL_DEBUG_PATH
		#debug_log $LOG_LV_DBG "rule_add $swacl_rule_str ifname $ifname"
	fi
}

proto_vlan_acl_rule_revert(){
	local tmp_str=""

	# dmac <-> smac
	tmp_str=$dmac
	dmac=$smac
	smac=$tmp_str

	# dmac_prefix <-> smac_prefix
	tmp_str=$dmac_prefix
	dmac_prefix=$smac_prefix
	smac_prefix=$tmp_str

	# dip <-> sip
	tmp_str=$dip
	dip=$sip
	sip=$tmp_str

	# dip_prefix <-> sip_prefix
	tmp_str=$dip_prefix
	dip_prefix=$sip_prefix
	sip_prefix=$tmp_str

	# v6dip <-> v6sip
	tmp_str=$v6dip
	v6dip=$v6sip
	v6sip=$tmp_str

	# v6dip_prefix <-> v6sip_prefix
	tmp_str=$v6dip_prefix
	v6dip_prefix=$v6sip_prefix
	v6sip_prefix=$tmp_str

	# dport_start <-> sport_start
	tmp_str=$dport_start
	dport_start=$sport_start
	sport_start=$tmp_str

	# dport_end <-> sport_end
	tmp_str=$dport_end
	dport_end=$sport_end
	sport_end=$tmp_str

	pre_vlantag_enable=$vlantag_enable

	if [ "$vlan_mark" != 4097 ] || [ "$pbit_mark" != 8 ]; then
		vlantag_enable=1
	else
		vlantag_enable=0
	fi

	# vlantag_id <-> vlan_mark
	tmp_str=$vlantag_id
	vlantag_id=$vlan_mark
	vlan_mark=$tmp_str

	# vlantag_pbit <-> pbit_mark
	tmp_str=$vlantag_pbit
	vlantag_pbit=$pbit_mark
	pbit_mark=$tmp_str

	if [ "$pre_vlantag_enable" = "0" ]; then
		vlan_mark=4097
		pbit_mark=8
	fi

	# find revert port
	ifname=$ifname_trex
	dp_port=$dp_port_trex

	rule_revert=1
}

proto_vlan_acl_rule_read(){
	local is_valid=""

	proto_vlan_enable=`uci -q get protocol_vlan.vlan$1.enable | sed 's/^[ \t]*//g'`

	oui=`uci -q get protocol_vlan.vlan$1.oui | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_oui $oui)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid oui: $oui! " > /dev/console
		return 1
	fi

	ethertype=`uci -q get protocol_vlan.vlan$1.ethertype | sed 's/^[ \t]*//g'`

	dmac=`uci -q get protocol_vlan.vlan$1.dmac | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_mac $dmac)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid dmac: $dmac! " > /dev/console
		return 1
	fi

	dmac_prefix=`uci -q get protocol_vlan.vlan$1.dmac_prefix | sed 's/^[ \t]*//g'`
	if [ $dmac_prefix -eq 0 ]; then
		dmac_prefix=48
	fi
	if [ $dmac_prefix -lt 0 ] || [ $dmac_prefix -gt 48 ]; then
		echo "proto_vlan_acl_rule_read(), invalid dmac_prefix: $dmac_prefix! " > /dev/console
		return 1
	fi

	smac=`uci -q get protocol_vlan.vlan$1.smac | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_mac $smac)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid smac: $smac! " > /dev/console
		return 1
	fi

	smac_prefix=`uci -q get protocol_vlan.vlan$1.smac_prefix | sed 's/^[ \t]*//g'`
	if [ $smac_prefix -eq 0 ]; then
		smac_prefix=48
	fi
	if [ $smac_prefix -lt 0 ] || [ $smac_prefix -gt 48 ]; then
		echo "proto_vlan_acl_rule_read(), invalid smac_prefix: $smac_prefix! " > /dev/console
		return 1
	fi

	uniport=`uci -q get protocol_vlan.vlan$1.uniport | sed 's/^[ \t]*//g'`
	if [ $uniport -lt 0 ] || [ $uniport -gt 5 ]; then
		echo "proto_vlan_acl_rule_read(), invalid uniport: $uniport! " > /dev/console
		return 1
	fi

	v4_protocol=`uci -q get protocol_vlan.vlan$1.v4_protocol | sed 's/^[ \t]*//g'`
	if [ $v4_protocol -lt 0 ] || [ $v4_protocol -gt 255 ]; then
		echo "proto_vlan_acl_rule_read(), invalid v4_protocol: $v4_protocol! " > /dev/console
		return 1
	fi

	v6_next_header=`uci -q get protocol_vlan.vlan$1.v6_next_header | sed 's/^[ \t]*//g'`
	if [ $v6_next_header -lt 0 ] || [ $v6_next_header -gt 255 ]; then
		echo "proto_vlan_acl_rule_read(), invalid v6_next_header: $v6_next_header! " > /dev/console
		return 1
	fi

	dip=`uci -q get protocol_vlan.vlan$1.dip | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_ipv4 $dip)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid dip: $dip! " > /dev/console
		return 1
	fi

	dip_prefix=`uci -q get protocol_vlan.vlan$1.dip_prefix | sed 's/^[ \t]*//g'`
	if [ $dip_prefix -eq 0 ]; then
		dip_prefix=32
	fi
	if [ $dip_prefix -lt 0 ] || [ $dip_prefix -gt 32 ]; then
		echo "proto_vlan_acl_rule_read(), invalid dip_prefix: $dip_prefix! " > /dev/console
		return 1
	fi

	sip=`uci -q get protocol_vlan.vlan$1.sip | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_ipv4 $sip)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid sip: $sip! " > /dev/console
		return 1
	fi

	sip_prefix=`uci -q get protocol_vlan.vlan$1.sip_prefix | sed 's/^[ \t]*//g'`
	if [ $sip_prefix -eq 0 ]; then
		sip_prefix=32
	fi
	if [ $sip_prefix -lt 0 ] || [ $sip_prefix -gt 32 ]; then
		echo "proto_vlan_acl_rule_read(), invalid sip_prefix: $sip_prefix! " > /dev/console
		return 1
	fi

	v6dip=`uci -q get protocol_vlan.vlan$1.v6dip | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_ipv6 $v6dip)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid v6dip: $v6dip! " > /dev/console
		return 1
	fi

	v6dip_prefix=`uci -q get protocol_vlan.vlan$1.v6dip_prefix | sed 's/^[ \t]*//g'`
	if [ $v6dip_prefix -eq 0 ]; then
		v6dip_prefix=128
	fi
	if [ $v6dip_prefix -lt 0 ] || [ $v6dip_prefix -gt 128 ]; then
		echo "proto_vlan_acl_rule_read(), invalid v6dip_prefix: $v6dip_prefix! " > /dev/console
		return 1
	fi

	v6sip=`uci -q get protocol_vlan.vlan$1.v6sip | sed 's/^[ \t]*//g'`
	is_valid=$(is_valid_ipv6 $v6sip)
	if [ $is_valid == "1" ]; then
		echo "proto_vlan_acl_rule_read(), invalid v6sip: $v6sip! " > /dev/console
		return 1
	fi

	v6sip_prefix=`uci -q get protocol_vlan.vlan$1.v6sip_prefix | sed 's/^[ \t]*//g'`
	if [ $v6sip_prefix -eq 0 ]; then
		v6sip_prefix=128
	fi
	if [ $v6sip_prefix -lt 0 ] || [ $v6sip_prefix -gt 128 ]; then
		echo "proto_vlan_acl_rule_read(), invalid v6sip_prefix: $v6sip_prefix! " > /dev/console
		return 1
	fi

	dport_start=`uci -q get protocol_vlan.vlan$1.dport_start | sed 's/^[ \t]*//g'`
	if [ $dport_start -lt 0 ] || [ $dport_start -gt 65535 ]; then
		echo "proto_vlan_acl_rule_read(), invalid dport_start: $dport_start! " > /dev/console
		return 1
	fi

	dport_end=`uci -q get protocol_vlan.vlan$1.dport_end | sed 's/^[ \t]*//g'`
	if [ $dport_end -lt 0 ] || [ $dport_end -gt 65535 ]; then
		echo "proto_vlan_acl_rule_read(), invalid dport_end: $dport_end! " > /dev/console
		return 1
	fi

	sport_start=`uci -q get protocol_vlan.vlan$1.sport_start | sed 's/^[ \t]*//g'`
	if [ $sport_start -lt 0 ] || [ $sport_start -gt 65535 ]; then
		echo "proto_vlan_acl_rule_read(), invalid sport_start: $sport_start! " > /dev/console
		return 1
	fi

	sport_end=`uci -q get protocol_vlan.vlan$1.sport_end | sed 's/^[ \t]*//g'`
	if [ $sport_end -lt 0 ] || [ $sport_end -gt 65535 ]; then
		echo "proto_vlan_acl_rule_read(), invalid sport_end: $sport_end! " > /dev/console
		return 1
	fi

	vlantag_enable=`uci -q get protocol_vlan.vlan$1.vlantag_enable | sed 's/^[ \t]*//g'`
	vlantag_id=`uci -q get protocol_vlan.vlan$1.vlantag_id | sed 's/^[ \t]*//g'`
	if [ $vlantag_id -lt 0 ] || [ $vlantag_id -gt 4097 ]; then
		echo "proto_vlan_acl_rule_read(), invalid vlantag_id: $vlantag_id! " > /dev/console
		return 1
	fi

	vlantag_pbit=`uci -q get protocol_vlan.vlan$1.vlantag_pbit | sed 's/^[ \t]*//g'`
	if [ $vlantag_pbit -lt 0 ] || [ $vlantag_pbit -gt 8 ]; then
		echo "proto_vlan_acl_rule_read(), invalid vlantag_pbit: $vlantag_pbit! " > /dev/console
		return 1
	fi

	vlan_mark=`uci -q get protocol_vlan.vlan$1.vlan_mark | sed 's/^[ \t]*//g'`
	if [ $vlan_mark -lt 0 ] || [ $vlan_mark -gt 4097 ]; then
		echo "proto_vlan_acl_rule_read(), invalid vlan_mark: $vlan_mark! " > /dev/console
		return 1
	fi

	pbit_mark=`uci -q get protocol_vlan.vlan$1.pbit_mark | sed 's/^[ \t]*//g'`
	if [ $pbit_mark -lt 0 ] || [ $pbit_mark -gt 8 ]; then
		echo "proto_vlan_acl_rule_read(), invalid pbit_mark: $pbit_mark! " > /dev/console
		return 1
	fi

	return 0
}

proto_vlan_acl_list_bind(){

	echo "" >> $PROTO_VLAN_ACL_DEBUG_PATH
	echo "# ACL LIST Bind" >> $PROTO_VLAN_ACL_DEBUG_PATH

	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		# acl list bind <list_id> <0-0:direction> <0-0:objtype> <objindex>
		for i in $list_id_array; do
			eval "list_id_port="$"list_id_${i}_port"

			if [ "$list_id_port" != "99" ] ; then
				ssdk_sh acl list bind $i 0 0 $list_id_port > /dev/null
				#debug_log $LOG_LV_DBG "ssdk_sh acl list bind $i 0 0 $list_id_port"
				echo "ssdk_sh acl list bind $i 0 0 $list_id_port" >> $PROTO_VLAN_ACL_DEBUG_PATH
			fi
		done
	fi
}

proto_vlan_acl_rule_add(){
	local mac_field=0
	local ip4_field=0
	local ip6_field=0
	local ip_field=0
	local rule_type_mac_flag=0
	local rule_type_ip4_flag=0
	local rule_type_ip6_flag=0


	uci -q get protocol_vlan.vlan$1.enable
	if [ $? = 1 ] ; then
		debug_log $LOG_LV_DBG "proto_vlan_acl_rule_add(), enable error!"
		return 1
	fi

	proto_vlan_enable=`uci -q get protocol_vlan.vlan$1.enable | sed 's/^[ \t]*//g'`
	if [ $proto_vlan_enable == "0" -o $? = 1 ] ; then
		debug_log $LOG_LV_DBG "proto_vlan_acl_rule_add(), proto_vlan_enable=0 || \$?=1 error!"
		return 1
	fi

	# read protocol vlan entry
	proto_vlan_acl_rule_read $1
	if [ $? != "0" ] ; then
		debug_log $LOG_LV_DBG "proto_vlan_acl_rule_add(), proto_vlan_acl_rule_read, error!"
		return 1
	fi
	dp_port=$uniport
	proto_vlan_acl_uni_to_dp_port $uniport
	ifname=$(util_port_to_interface_by_unimap $dp_port)

	# check mac_field, ip4_field, ip6_field and ip_field
	if [ $oui != "00:00:00" ] || [ $dmac != $zero_mac ] || [ $smac != $zero_mac ] || [ $vlantag_enable != "0" ] || [ $ethertype != "0x0000" ]; then
		mac_field=1
	fi

	if [ $dip != $zero_ip ] || [ $sip != $zero_ip ] || [ $v4_protocol != "0" ]; then
		ip4_field=1
	fi

	if [ $v6dip != $zero_v6ip ] || [ $v6sip != $zero_v6ip ] || [ $v6_next_header != "0" ]; then
		ip6_field=1
	fi

	if [ $dport_start != "0" ] || [ $dport_end != "0" ] || [ $sport_start != "0" ]  || [ $sport_end != "0" ]; then
		ip_field=1
	fi

	echo "# ACL Rule" >> $PROTO_VLAN_ACL_DEBUG_PATH

	rule_revert=0

	# determine rule type and add acl rule
	if [ $ip4_field == "1" ]; then
		rule_type_ip4_flag=1
		proto_vlan_acl_rule_add_ip4
		proto_vlan_acl_rule_revert
		proto_vlan_acl_rule_add_ip4
	elif [ $ip6_field == "1" ]; then
		rule_type_ip6_flag=1
		proto_vlan_acl_rule_add_ip6
		proto_vlan_acl_rule_revert
		proto_vlan_acl_rule_add_ip6
	elif [ $ip_field == "1" ]; then
		rule_type_ip4_flag=1
		rule_type_ip6_flag=1
		proto_vlan_acl_rule_add_ip4
		proto_vlan_acl_rule_add_ip6
		proto_vlan_acl_rule_revert
		proto_vlan_acl_rule_add_ip4
		proto_vlan_acl_rule_add_ip6
	elif [ $ip4_field == "0" ] && [ $ip6_field == "0" ] && [ $ip_field == "0" ] && [ $mac_field == "1" ]; then
		rule_type_mac_flag=1
		proto_vlan_acl_rule_add_mac
		proto_vlan_acl_rule_revert
		proto_vlan_acl_rule_add_mac
	fi

	echo "" > /dev/console

	return 0
}

proto_vlan_acl_save(){
	[ -f $PROTO_VLAN_ACL_INFO_PATH ] && rm -f $PROTO_VLAN_ACL_INFO_PATH

	echo "is_proto_vlan_acl_init=$is_proto_vlan_acl_init" >> $PROTO_VLAN_ACL_INFO_PATH
	echo "is_proto_vlan_acl_ready=$is_proto_vlan_acl_ready" >> $PROTO_VLAN_ACL_INFO_PATH
	echo "" >> $PROTO_VLAN_ACL_INFO_PATH
	echo "# Protocol VLAN ACL info" >> $PROTO_VLAN_ACL_INFO_PATH
	echo "list_id_array=\"$list_id_array\"" >> $PROTO_VLAN_ACL_INFO_PATH
	for i in $list_id_array; do
		eval "echo "list_id_${i}_port="$"list_id_${i}_port >> $PROTO_VLAN_ACL_INFO_PATH""
		eval "echo "list_id_${i}_rule_num="$"list_id_${i}_rule_num >> $PROTO_VLAN_ACL_INFO_PATH""
	done
}

proto_vlan_acl_add(){

	for i in $(seq 0 7); do
		proto_vlan_acl_rule_add $i
	done

	# Bind an ACL list to a port
	proto_vlan_acl_list_bind
	is_proto_vlan_acl_ready=1

	proto_vlan_acl_save
}

proto_vlan_acl_flush(){

	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		for i in $list_id_array; do
			eval "list_id_port="$"list_id_${i}_port"
			eval "list_id_rule_num="$"list_id_${i}_rule_num"

			if [ "$list_id_port" != "99" ] ; then
				for j in $(seq 0 $((list_id_rule_num-1))); do
					# ssdk_sh acl rule del <list_id> <rule_id> <rule_nr>
					debug_log $LOG_LV_DBG "ssdk_sh acl rule del $i $j 1"
					ssdk_sh acl rule del $i $j 1 > /dev/null
				done
			fi

			# ssdk_sh acl list unbind <list_id> <0-0:direction> <0-0:objtype> <objindex>
			debug_log $LOG_LV_DBG "ssdk_sh acl list unbind $i 0 0 $list_id_port"
			ssdk_sh acl list unbind $i 0 0 $list_id_port > /dev/null

			# acl list destroy <list_id>
			debug_log $LOG_LV_DBG "ssdk_sh acl list destroy $i"
			ssdk_sh acl list destroy $i > /dev/null
		done
	fi

	echo rule_del_all > /proc/swacl/cmd

	[ -f $PROTO_VLAN_ACL_INFO_PATH ] && rm -f $PROTO_VLAN_ACL_INFO_PATH
	[ -f $PROTO_VLAN_ACL_DEBUG_PATH ] && rm -f $PROTO_VLAN_ACL_DEBUG_PATH
	is_proto_vlan_acl_ready=0

	proto_vlan_acl_init
}

proto_vlan_acl_show(){

	if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
		for i in $list_id_array; do
			eval "list_id_port="$"list_id_${i}_port"
			eval "list_id_rule_num="$"list_id_${i}_rule_num"

			if [ "$list_id_port" != "99" ] ; then
				for j in $(seq 0 $((list_id_rule_num-1))); do
					# ssdk_sh acl rule query <list_id> <rule_id>
					debug_log $LOG_LV_DBG "ssdk_sh acl rule query $i $j"
					ssdk_sh acl rule query $i $j > /dev/console
				done
			fi
		done
	fi

	cat /proc/swacl/entry
}

proto_vlan_acl_isvalid(){

	for i in $(seq 0 7); do
		proto_vlan_acl_rule_read $i
	done
}


proto_vlan_acl_apply(){

	if [ "$is_proto_vlan_acl_ready" = "1" ]; then
		return
	fi

	if [ -f $PROTO_VLAN_ACL_INFO_PATH ]; then
		proto_vlan_acl_flush
	fi

	proto_vlan_acl_add
}

proto_vlan_acl_init(){
	local list_id
	local prv_list_id=99

	list_id_array=""
	#proto_vlan_acl_flush
	for i in $(seq 1 $proto_vlan_num); do
		list_id=$((proto_vlan_list+(i-1)/8))
		if [ $list_id -ne $prv_list_id ]; then
			list_id_array=$list_id_array""$list_id" "
			if [ "$cf_add_protocol_vlan_rules" = "2" ]; then
				debug_log $LOG_LV_DBG "ssdk_sh acl list create $list_id $proto_vlan_pri"
				ssdk_sh acl list create $list_id $proto_vlan_pri > /dev/null
			fi
			prv_list_id=$list_id
		fi
	done

	for i in $list_id_array; do
		eval "list_id_"${i}"_port=99"
		eval "list_id_"${i}"_rule_num=0"
	done

	is_proto_vlan_acl_init=1
	proto_vlan_acl_save
}


usage(){
		echo "$0 [add|flush|show|isvalid|init]"
		echo "PROTO_VLAN_DBG=7 print debug log"
        exit 1
}

if [ -f $PROTO_VLAN_ACL_INFO_PATH ]; then
	. $PROTO_VLAN_ACL_INFO_PATH

	eval "is_proto_vlan_acl_ready="$"is_proto_vlan_acl_ready"
	eval "is_proto_vlan_acl_init="$"is_proto_vlan_acl_init"
else
	is_proto_vlan_acl_ready=0
	is_proto_vlan_acl_init=0
fi

cf_add_protocol_vlan_rules=$(sed -n '/cf_add_protocol_vlan_rules/{s/.*<cf_add_protocol_vlan_rules>//;s/<\/cf_add_protocol_vlan_rules.*//;p;}' /etc/omci/omcienv.xml)
if [ "$cf_add_protocol_vlan_rules" = "1" ] ; then
	swacl_act_redirect="act_redirect $(uci -q get omci.global.trexifname)"
else
	swacl_act_redirect=""
fi

ifname_trex="$(uci -q get omci.global.trexifname)"
dp_port_trex=$(util_interface_to_port_by_unimap $ifname_trex)



[ $# -ne 1 -a "$1" == "add" ] && usage;
[ $# -ne 1 -a "$1" == "flush" ] && usage;
[ $# -ne 1 -a "$1" == "show" ] && usage;
[ $# -ne 1 -a "$1" == "isvalid" ] && usage;
[ $# -ne 1 -a "$1" == "init" ] && usage;

case $1 in
	add)		proto_vlan_acl_add;;
	flush)		proto_vlan_acl_flush;;
	show)		proto_vlan_acl_show;;
	isvalid)	proto_vlan_acl_isvalid;;
	apply)		proto_vlan_acl_apply;;
	init)		proto_vlan_acl_init;;
	*)			usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0

