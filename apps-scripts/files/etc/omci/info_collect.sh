#!/bin/sh
#IPTABLE_BIN="iptables -w"
INFONAME="info_"$(date +"%Y%m%d_%H%M%S")
[ -f /nvram/wan.dat ] && . /nvram/wan.dat

COLLECT_MODE="full"
STORAGE_SAVE="0"
for argv in $*; do
	if [ "$argv" = "fast" ]; then
		# full mode takes 45s, fast mode takes only 14s
		# fast mode is used for critical cases that prevent the ont enter the O5
		COLLECT_MODE="fast"
	elif [ "$argv" = "save" ]; then
		# STORAGE_SAVE will cp the lastest generated info collect into /storage partition
		STORAGE_SAVE="1"
	fi
done

info_global () {
	#
	# OMCI/TRAF global config provisioning
	#
	echo ""
	omcimain -v
	# 1st get for rate estimate in 2nd get
	omci -c "gpon cnt" > /dev/null
	omci -c "switch pkt" > /dev/null

	for cmd in  \
		"h" \
		"erd bridge" \
		"cf hw" \
		"cf dbg" \
		"erd igmp" \
		"erd igmp config" \
		"erd igmp member" \
		"erd igmp counter" \
		"mib me 309" \
		"mib me 310" \
		"erd tcont" \
		"gpon" \
		"gpon cnt" \
		"switch pkt" \
		"info anig" \
		"info conv_uni"; do
		echo ""
		echo "-- $cmd -------------------------------"
		omci -c "$cmd" | grep -v "omci_client:"
	done

	for file in \
		"trex/mactab/global" \
		"trex/mactab/table" \
		"trex/ipmcast/global" \
		"trex/ipmcast/table" \
		"trex/l2dsrv/rule_h" \
		"trex/l2dsrv/rule_h_pvl" \
		"trex/tm/ds_tsa" \
		"trex/tm/ds_rst" \
		"trex/tm/ds_pq" \
		"trex/tm/us_tsa" \
		"trex/tm/us_rst" \
		"trex/tm/us_pq" \
		"trex/sys/ibc" \
		"trex/pmhd/ibc" \
		"trex/pmhd/l2dsrv" \
		"trex/pmhd/summary" \
		"trex/pmhd/ustm" \
		"trex/pmhd/dstm" \
		"trex/mactab_ext/global"; do
		echo ""
		echo "-- cat /proc/$file -------------------------------"
		cat /proc/$file
	done

	for cmd in  \
		"env" \
		"info thread" \
		"info ipcq" \
		"info wanif" \
		"switch"; do
		echo ""
		echo "-- $cmd -------------------------------"
		omci -c "$cmd" | grep -v "omci_client:"
	done
	echo -n "." > /dev/console

	echo ""
	echo "-- dmesg -------------------------------"
	dmesg
	echo -n "." > /dev/console

	echo ""
	echo "-- util event rule ---------------------"
	ubus send util_ubus_event_ctl '{"cfg_dump":1}'
	echo -n "." > /dev/console

	echo ""
	echo "-- omci global config ------------------"
	util_uci get omci.global
	echo -n "." > /dev/console
}

info_bat_classf_vacl () {
	#
	# OMCI/TRAF  batchtab, classf, ratelimit...
	#
	echo ""
	for cmd in  \
		"bt dump *" \
		"cf dbg" \
		"cf hw"; do
		echo ""
		echo "-- $cmd -------------------------------"
		omci -c "$cmd" | grep -v "omci_client:"
	done
	echo -n "." > /dev/console
}

info_switch_l2_l3 () {
	#
	# switch L2 related
	#
	echo ""
	for cmd in  \
		"switch" \
		"switch mactab" \
		"switch qos *" \
		"switch storm" \
		"switch rate *" \
		"switch pkt *"; do
		echo ""
		echo "-- $cmd -------------------------------"
		omci -c "$cmd" | grep -v "omci_client:"

	done
	echo -n "." > /dev/console

	echo ""
	for cmd in  \
		"ssdk_sh fdb entry show" \
		"ssdk_sh vsi table dump" \
		"ssdk_sh flow flowipv43tuple show" \
		"ssdk_sh flow flowipv45tuple show" \
		"ssdk_sh flow flowipv63tuple show" \
		"ssdk_sh flow flowipv65tuple show" \
		"ssdk_sh debug aclRule dump" \
		"cat /sys/ssdk/dts_dump"; do
		echo ""
		echo "-- $cmd -------------------------------"
		#omci -c "$cmd" | grep -v "omci_client:"
		$cmd 2>/dev/null
	done
	echo -n "." > /dev/console
	#
	# switch L3 related, rg hwnat
	#
	echo -n "." > /dev/console

	echo ""
	echo "-- mcast acl ---------------------------"
	/etc/omci/script/qca/mcast_acl.sh show
	echo -n "." > /dev/console

	echo ""
	echo "-- Port Isolation ---------------------------"
	/etc/omci/script/qca/switch_util.sh getPortIsoStatus
	echo -n "." > /dev/console

	echo ""
	echo "-- PPE DEBUG ---------------------------"
	sfe_dump
	ecm_dump.sh
	cat /sys/kernel/debug/qca-nss-ppe/stats/common_stats
	echo -n "." > /dev/console
}

info_ipv4_ipv6 () {
	#
	# wan ipv4/ipv6 related
	#
	for cmd in \
		"history" \
		"ebtables -L" \
		"iptables -L -n" \
		"ifconfig -a" \
		"brctl show" \
		"cat /proc/net/nf_conntrack" \
		"netstat -tunlp"; do
		echo ""
		echo "-- $cmd -------------------------------"
		$cmd 2>/dev/null
	done
	echo -n "." > /dev/console
}

info_bridging_routing_path () {
	#
	# bridge/route path config
	#
	echo ""

	local level=$(cat /proc/sys/kernel/printk|cut -f1)

	dmesg -n$level

	echo -n "." > /dev/console

	echo ""
	echo "-- mcast snooper ----------------------"
	cat /proc/net/mcastd/snooper
	echo -n "." > /dev/console
}

info_wifi () {
	#
	# WIFI
	#
	echo ""
	echo -n "." > /dev/console
}

info_voip () {
	#
	# VOIP
	#

	echo ""
	echo "-- voip.cfg -------------------------------"

	echo -n "." > /dev/console
}

info_poe () {
	echo ""
	echo "-- poe.sh info_collect -------------------------------"
	echo -n "." > /dev/console
}


info_ps_mem_fs () {
	#
	# process/mem/fs status
	#
	for cmd in \
		"ps" \
		"pstree" \
		"pstree -p" \
		"top -b -n1"; do
		echo ""
		echo "-- $cmd -------------------------------"
		$cmd 2>/dev/null
	done
	echo ""
	echo "-- /proc/meminfo before drop cache ---------------"
	free
	cat /proc/meminfo
	echo ""
	echo "-- /proc/meminfo after drop cache ----------------------"
	echo 3 > /proc/sys/vm/drop_caches
	sleep 1	# wait mem working set to stable
	free
	cat /proc/meminfo

	echo ""
	if [ -d /storage ]; then
		ls -ltr /var/run /tmp /nvram /storage
	else
		ls -ltr /var/run /tmp /nvram
	fi
	echo -n "." > /dev/console
}

info_fw () {
	#
	# Firmware
	#
	echo ""
	echo "-- Firmware info ----------------------"
	echo -n "." > /dev/console
	omci -c "mib me 7"
	echo ""

}

info () {
	date
	echo ""
	cat /etc/image_version
	echo -n "." > /dev/console

	if [ "$COLLECT_MODE" = "fast" ]; then
		# fast mode is used for critical cases that prevent the ont enter the O5
		# so only global and memory usage is collected
		info_global
		info_bridging_routing_path
		info_ps_mem_fs
		info_fw
	else
		info_global
		info_bat_classf_vacl
		info_switch_l2_l3
		info_ipv4_ipv6
		info_bridging_routing_path
		info_ps_mem_fs
		info_fw
	fi
}

########################################################

#syslogd.sh stop > /dev/null

echo "$INFONAME info collecting ($COLLECT_MODE)" > /dev/console
rm /tmp/info_20??????_??????.* /tmp/info_1970????_??????.* 2>/dev/null

if [ "$COLLECT_MODE" = "fast" ]; then
	# collect runtime information
	info > /tmp/$INFONAME.log
	# collect files
	filelist=$(ls -d \
		/etc/omci/image_version \
		/var/log/* \
		/var/run/* \
		/nvram/gpon.dat \
		#/nvram/calix.dat \
		#/storage/messages \
		#/storage/messages.* \
		#/storage/omci_list_debug.log \
		/etc/omci/omcienv.xml \
		/tmp/omci_list_debug.log \
		/tmp/debug.script.log \
		/tmp/$INFONAME.log 2>/dev/null |grep -v voip |grep -v cwmp)
else

	# collect runtime information
	info > /tmp/$INFONAME.log
	if [ "$uplink_type" = "gpon" ]; then
		# OMCI history
		omci -c "h save /tmp/$INFONAME.omci.log" >/dev/null
		# proprietary me config
		#for classid in `omci -c "mib me"|grep ^65|cut -d' ' -f1`; do omci -c "mib me $classid"; done > /tmp/$INFONAME.me65xxx.log 2>/dev/null
	fi
	# iptable filter/nat chain
	#$IPTABLE_BIN -nL -v > /tmp/$INFONAME.iptables.log
	#$IPTABLE_BIN -nL -t nat -v >> /tmp/$INFONAME.iptables.log
	# collect files
	filelist=$(ls -d \
		/etc/omci/image_version \
		/var/log/* \
		/var/run/* \
		/nvram/gpon.dat \
		/etc/omci/omcienv.xml \
		/tmp/omci_list_debug.log \
		/tmp/debug.script.log \
		/tmp/$INFONAME.omci.log \
		/tmp/$INFONAME.log 2>/dev/null |grep -v /etc/cwmp/mib |grep -v /etc/cwmp/script)
fi
echo "." > /dev/console


echo "$INFONAME tarball building" > /dev/console
tar -zcf /tmp/$INFONAME.tgz $filelist 2> /dev/null &
pid=$!
for i in $(seq 1 30); do
	kill -0 $pid >/dev/null 2>/dev/null || break
	echo -n "." > /dev/console
	sleep 2
done
echo "" > /dev/console

rm /tmp/$INFONAME.omci.log /tmp/$INFONAME.me65xxx.log /tmp/$INFONAME.iptables.log 2>/dev/null
du -sh /tmp/$INFONAME.log /tmp/$INFONAME.tgz

if [ "$STORAGE_SAVE" = "1" ]; then
	# keep the lastest info collect to standalone /storage partition
	if mount|grep -q storage; then
		rm /storage/info_20??????_??????.* /storage/info_1970????_??????.* 2>/dev/null
		cp /tmp/$INFONAME.log /tmp/$INFONAME.tgz /storage
	fi
fi

#syslogd.sh start > /dev/null
