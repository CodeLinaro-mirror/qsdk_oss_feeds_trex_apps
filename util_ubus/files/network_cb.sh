#!/bin/sh
. /etc/omci/script/qca/util.sh
LOG_LVL=${SET_IGMP_ROUTE_DBG:-3}

BRIDGE_EVENT_FLAG=1

ifname=${ifname:-$(uci -q get omci.global.trexifname)}
trap_mode=${trap_mode:-$(uci -q get omci.global.trapmode)}
single_mode=${single_mode:-$(uci -q get omci.global.singlemode)}
olt=$(uci -q get omci.global.olt_vendor)
if [ -z "$olt" ]; then
	if [ -f /etc/omci/olt_vendor ]; then
		olt=$(cat /etc/omci/olt_vendor)
	else
		olt=""
	fi
fi

debug_log $LOG_LV_DBG "set igmp route $ifname"
echo 0 > /proc/sys/net/ipv6/conf/$ifname/disable_ipv6
[ -f /var/stop_network_cb ] && rm -f /var/stop_network_cb
cf_veip_rules_reassign=$(sed -n '/cf_veip_rules_reassign/{s/.*<cf_veip_rules_reassign>//;s/<\/cf_veip_rules_reassign.*//;p;}' /etc/omci/omcienv.xml)

if [ "$trap_mode" == "1" ] && [ "$single_mode" == "0" ]; then
#set static fdb entry for iphost in ani trap mode
	trex_if_mac=`cat /sys/class/net/$ifname/address | sed 's/:/-/g'`
	ssdk_sh fdb entry add $trex_if_mac 0 forward forward 0 yes no no no no no no no > /dev/null
	CNT=1
	while [ $CNT -le 10 ]
	do
		usleep 500000
		[ -f /var/stop_network_cb ] && debug_log $LOG_LV_ERR "[[[ stop pid=$$ script ]]]" && return
		CNT="$((CNT+1))"
	done

	if [ "$cf_veip_rules_reassign" == "3" ]; then
		debug_log $LOG_LV_ERR "set hybrid mode route"
		mcsctl -s br-lan route specify $ifname
		cmd=stop /etc/omci/script/misc/igmpproxy.sh
	else
		debug_log $LOG_LV_ERR "set ani mode route specify br-lan1 $ifname"
		mcsctl -s br-lan1 state enable
		mcsctl -s br-lan1 mcrouter enable
		mcsctl -s br-lan1 route specify $ifname
		cmd=restart /etc/omci/script/misc/igmpproxy.sh
	fi

	[ -f /var/stop_network_cb ] && rm -f /var/stop_network_cb

	if [ -f /var/run/tr247_mvb_if_pbit.sh ]; then
		/var/run/tr247_mvb_if_pbit.sh
	fi

elif [ "$single_mode" == "1" ]; then
	mcsctl -s br-lan state enable
	mcsctl -s br-lan mcrouter enable
	debug_log $LOG_LV_ERR "set single mode route"
	cmd=restart /etc/omci/script/misc/igmpproxy.sh
fi

if [ "$olt" == "alu" ]; then
	debug_vid=$(sed -n '/olt_remote_debug_vid/{s/.*<olt_remote_debug_vid>//;s/<\/olt_remote_debug_vid.*//;p;}' /etc/omci/omcienv.xml)
	if [ -d /sys/class/net/${ifname}.$debug_vid ]; then
		ip neighbor replace 192.168.2.1 lladdr 06:00:00:00:00:80 nud permanent dev ${ifname}.$debug_vid
	fi
fi

# network bridge linkchange event handler
if [ "$BRIDGE_EVENT_FLAG" = "1" ];then
	/etc/omci/script/network/bridge.sh linkevent up
fi

if [ -f /var/run_netdefault ]; then
	touch /var/netrestart_finish
	rm /var/run_netdefault
fi
