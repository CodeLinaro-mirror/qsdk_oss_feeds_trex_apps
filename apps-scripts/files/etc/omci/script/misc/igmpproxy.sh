#!/bin/sh
prog=${prog:-igmpproxy}
sec=${section:-wan}
opt=${option:-network}
igmp_version=$(uci -q get omci.igmp.version)

if [ -n "$cmd" ]; then
    case "$cmd" in
    del)
	if [ -n "$value" ]; then
		cmd=del package=$prog section=$sec option=$opt value=$value /usr/bin/ifname.sh
	fi
    ;;
    add)
	if [ -n "$value" ]; then
		cmd=add package=$prog section=$sec option=$opt value=$value /usr/bin/ifname.sh
	fi
    ;;
    set)
        if [ -n "$value" ]; then
            echo "set $prog.$sec.$opt=$value" > /tmp/igmpproxy_tmp$$
            echo "commit $prog" >> /tmp/igmpproxy_tmp$$
            /usr/bin/util_uci -f /tmp/igmpproxy_tmp$$
            rm /tmp/igmpproxy_tmp$$
        fi
    ;;
    start)
        echo $igmp_version > /proc/sys/net/ipv4/conf/all/force_igmp_version
        /etc/init.d/$prog $cmd
    ;;
    restart)
        echo $igmp_version > /proc/sys/net/ipv4/conf/all/force_igmp_version
        killall $prog 2>/dev/null
	/etc/init.d/$prog $cmd
    ;;
    stop)
        echo 0 > /proc/sys/net/ipv4/conf/all/force_igmp_version
        killall $prog 2>/dev/null
    ;;
    *)
	echo "cmd not found!"
    esac
fi
