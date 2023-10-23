#!/bin/sh
. /etc/omci/script/qca/util.sh

LOG_LVL=${DHCP_DBG:-3}
SOC_TYPE=`util_soc_get_chip_type | awk '{print toupper($0)}'`

help_usage() {
	echo "[ip6] [ip4] $0 interface"
	echo "ip6 - dhcpv6 control , 1 : enable , 0 : disable"
	echo "ip4 - dhcpv4 control , 1 : enable , 0 : disable"
	echo "interface - logical interface name"
	echo "example:"
	echo "ip4=1 ip6=1 $0 lan"
	echo "ip6=1 $0 lan"
	return
}

set_ip6_acl() {
	local outport
	local RULES KEYWORD

	if [ -f /etc/omci/uni_mapping ]; then
		debug_log $LOG_LV_DBG "uni mapping"
		outport=$(omci -c "info conv_uni" | grep WAN | awk '{print $3}')
	else
		if [ $SOC_TYPE != "APPE" ]; then
			debug_log $LOG_LV_DBG "HPPE -> user define outport=eth4"
			outport="eth4"
		else
			debug_log $LOG_LV_DBG "APPE -> user define outport=eth0"
			outport="eth0"
		fi
	fi

	debug_log $LOG_LV_DBG "port=$outport"
	KEYWORD="00:02 \-o $outport"

	RULES=$(ebtables -L FORWARD | grep -i "$KEYWORD")
	[ -n "$RULES" ] && return
	ebtables -A FORWARD -d 33:33:00:01:00:02 -o $outport -j DROP
	ebtables -A FORWARD -d 33:33:00:00:00:02 -o $outport -j DROP

	return
}

del_ip6_acl() {
	local outport
	local RULES KEYWORD

	if [ -f /etc/omci/uni_mapping ]; then
		debug_log $LOG_LV_DBG "uni mapping"
		outport=$(omci -c "info conv_uni" | grep WAN | awk '{print $3}')
	else
		if [ $SOC_TYPE != "APPE" ]; then
			debug_log $LOG_LV_DBG "HPPE -> user define outport=eth4"
			outport="eth4"
		else
			debug_log $LOG_LV_DBG "APPE -> user define outport=eth0"
			outport="eth0"
		fi
	fi

	debug_log $LOG_LV_DBG "port=$outport"
	KEYWORD="00:02 \-o $outport"

	RULES=$(ebtables -L FORWARD | grep -i "$KEYWORD")

	if [[ -n "$RULES" ]]; then
		debug_log $LOG_LV_DBG "Deleting ebtables FORWARD chain rules matching keyword: $KEYWORD"
		echo "$RULES" | while read -r RULE_NUM; do
		ebtables -D FORWARD $RULE_NUM
	done
	else
		debug_log $LOG_LV_DBG "No ebtables FORWARD chain rules matching keyword: $KEYWORD"
	fi

	return
}

if [ -z "$1" ] || [ "$1" == "help" ]; then
	help_usage
	exit 1
fi

ifname=$1

olt=$(uci -q get omci.global.olt_vendor)
if [ -z "$olt" ]; then
	if [ -f /etc/omci/olt_vendor ]; then
		olt=$(cat /etc/omci/olt_vendor)
	else
		olt=""
	fi
fi
debug_log $LOG_LV_DBG "olt_vendor=$olt"
tmpfile=/var/run/set_dhcp.$ifname.$$
echo "" > $tmpfile

if [ "$ip4" == "1" ]; then
echo "set dhcp.$ifname.dhcpv4=server" >> $tmpfile
elif [ "$ip4" == "0" ]; then
echo "set dhcp.$ifname.dhcpv4=disable" >> $tmpfile
fi

if [ "$ip6" == "1" ]; then
echo "set dhcp.$ifname.dhcpv6=server" >> $tmpfile
echo "set dhcp.$ifname.ra=server" >> $tmpfile
#echo "set dhcp.$ifname.ra_flags=managed-config other-config" >> $tmpfile
elif [ "$ip6" == "2" ]; then
echo "set dhcp.$ifname.dhcpv6=relay" >> $tmpfile
echo "set dhcp.$ifname.ra=relay" >> $tmpfile
elif [ "$ip6" == "0" ]; then
echo "set dhcp.$ifname.dhcpv6=disable" >> $tmpfile
echo "set dhcp.$ifname.ra=disable" >> $tmpfile
#echo "set dhcp.$ifname.ra_flags=none" >> $tmpfile
fi

if [ "$ip4" == "0" ] && [ "$ip6" == "0" ]; then
echo "set dhcp.$ifname.ignore=1" >> $tmpfile
else
echo "set dhcp.$ifname.ignore=0" >> $tmpfile
fi

echo "commit dhcp" >> $tmpfile

util_uci -f $tmpfile
rm $tmpfile

if [ "$olt" == "alu" ]; then
	if [ "$ip6" == "1" ]; then
		debug_log $LOG_LV_DBG "dhcpv6 server enable"
		set_ip6_acl
	elif [ "$ip6" == "0" ]; then
		debug_log $LOG_LV_DBG "dhcpv6 server disable"
		del_ip6_acl
	fi
fi
