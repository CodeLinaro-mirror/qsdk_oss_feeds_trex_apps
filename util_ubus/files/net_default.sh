#!/bin/sh
ifname=${1:-$(uci -q get omci.global.trexifname)}
trap_mode=${2:-$(uci -q get omci.global.trapmode)}
singel_mode=${3:-$(uci -q get omci.global.singlemode)}
cf_veip_rules_reassign=$4
etcpath=$(uci -q get omci.global.app_etc_omci_path)
defname=$etcpath/$(uci -q get omci.global.netdefconf)
netdef=$(uci -q get omci.global.netdefault)
[ -f /usr/bin/util_ubus_event ] && UTIL_DBG=0 /usr/bin/util_ubus_event &
sleep 1
ubus send util_ubus_event_ctl "{\"ifname\":\"${ifname}\",\"trap_mode\":${trap_mode},\"single_mode\":${singel_mode}}"

if [ "$netdef" == "1" ] || [ "$netdef" == "" ]; then
    /usr/bin/util_uci << EOF
set omci.global.netdefault=0
set omci.global.trapmode=$trap_mode
set omci.global.singlemode=$singel_mode
set omci.global.trexifname=$ifname
commit omci
EOF
    if [ "$cf_veip_rules_reassign" == "3" ]; then
        /usr/bin/util_uci -f ${defname}_hybrid
    elif [ "$singel_mode" == "1" ]; then
        /usr/bin/util_uci -f $defname
    else
        /usr/bin/util_uci -f ${defname}_ani
    fi
else
    ifname=$ifname trap_mode=$trap_mode single_mode=$singel_mode /usr/bin/network_cb.sh
fi
