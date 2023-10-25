#!/bin/sh

. /etc/omci/script/qca/util.sh

ENV_FOR_ME7=/var/run/swimage/env_for_me7.log
ENV_FOR_SELECT_IMAGE=/var/run/swimage/env_for_select_image.log
#STATUS_FILE="/etc/download_status.txt"
STATUS_FILE="/dev/null"
DEV_MSG=/dev/console

#0:OMCI, 1:OPENWRT
VERSION_PREFERER=1

version=
sw_version_alternate=


#it should be better update it each time after mib reset
fw_printenv sw_commit sw_tryactive sw_active0_ok sw_active1_ok sw_valid0 sw_valid1 > /var/run/fw_printenv.conf
. /var/run/fw_printenv.conf

logmsg() {
	echo "$1" > $DEV_MSG
	echo "$1" >> $STATUS_FILE
	#logger -p4 -t FIRMWARE "$1"
}

free_mem() {
	echo "" > $DEV_MSG
	echo "$1" > $DEV_MSG
	free > $DEV_MSG
	df > $DEV_MSG
}

on_sighup() {
	logmsg "skip signal"
}

dump_env_get_version() {
	active=$sw_tryactive
	if [ "$active" = "2" ]; then
		if [ "$sw_active0_ok" = "1" ]; then
			active=0
		else
			active=1
		fi
	fi

	if [ "$VERSION_PREFERER" = "0" ]; then
		if [ -f /etc/omci/image_version ]; then
			version=`cat /etc/omci/image_version | grep "version" | cut -d'=' -f2`
		fi

		if [ -z $version ]; then
			version=`cat /etc/openwrt_version | cut -c 1-13`
		fi
	else
		if [ -f /etc/openwrt_version ]; then
			version=`cat /etc/openwrt_version | cut -c 1-13`
		fi

		if [ -z $version ]; then
			version=`cat /etc/omci/image_version | grep "version" | cut -d'=' -f2`
		fi
	fi

	[ ! -d /var/run/swimage/Rimage1 ] && mkdir /var/run/swimage/Rimage1
	mtdpart=$(grep "\"rootfs_1\"" /proc/mtd | awk -F: '{print $1}')
	ubiattach -p /dev/${mtdpart} > /dev/null 2>&1

	if mount -t squashfs /dev/mtdblock`cat /proc/mtd | grep "ubi_rootfs" | tail -n 1 |cut -d':' -f1|cut -c4-` /var/run/swimage/Rimage1/ -o ro; then
		if [ "$VERSION_PREFERER" = "0" ]; then
			if [ -f /var/run/swimage/Rimage1/etc/omci/image_version ]; then
				sw_version_alternate=`cat /var/run/swimage/Rimage1/etc/omci/image_version | grep "version" | cut -d'=' -f2`
			fi

			if [ -z $sw_version_alternate ]; then
				sw_version_alternate=`cat /var/run/swimage/Rimage1/etc/openwrt_version | cut -c 1-13`
			fi
		else
			if [ -f /var/run/swimage/Rimage1/etc/openwrt_version ]; then
				sw_version_alternate=`cat /var/run/swimage/Rimage1/etc/openwrt_version | cut -c 1-13`
			fi

			if [ -z $sw_version_alternate ]; then
				sw_version_alternate=`cat /var/run/swimage/Rimage1/etc/omci/image_version | grep "version" | cut -d'=' -f2`
			fi

		fi
		umount /var/run/swimage/Rimage1/ > /dev/null 2>&1
	fi
	ubidetach -f -p /dev/${mtdpart} > /dev/null 2>&1

	if [ "$active" = "0" ]; then
		sw_version0=$version
		sw_version1=$sw_version_alternate
	elif [ "$active" = "1" ]; then
		sw_version1=$version
		sw_version0=$sw_version_alternate
	fi

}

. /lib/upgrade/platform.sh

trap on_sighup SIGHUP

[ ! -d /var/run/swimage ] && mkdir /var/run/swimage/


case $1 in
	start_download)
			#echo mode 0 > /proc/qoshook 	#(0:si>rt>np, 1:rt>si>np, 2:rt>np>si
			sync && echo 3 >/proc/sys/vm/drop_caches
			free_mem "Start Software Download"
			echo 1 > /tmp/led_sw_upgrade # slow blink
			;;
	end_download)
			mv $2 $2.$$
			logmsg "update image_name $2.$$ instance $3"
			sync && echo 3 >/proc/sys/vm/drop_caches

			[ -f $ENV_FOR_ME7 ] && rm -f $ENV_FOR_ME7

			free_mem "before sysupgrade_omci"
			ls -al /var/run/swimage/ > $DEV_MSG
			/sbin/sysupgrade -v -a -c $2.$$
			err=$?
			if [ "$err" != "0" ]; then
				logmsg "firmware upgrade error"
				[ -f /usr/bin/logger ] && logger -p4 -t FIRMWARE "firmware upgrade error"
			else
				logmsg "firmware upgrade success"
				[ -f /usr/bin/logger ] && logger -p4 -t FIRMWARE "firmware upgrade success"
			fi
			free_mem "after sysupgrade_omci"
			rm -f $2.$$
			rm -f $ENV_FOR_ME7

			exit "$err"
			;;
	end_download_voip_config)
			;;
	end_download_rg_config)
			;;
	activate)
			activate_bootconfig $2
			logmsg "activate instance $2.$$"
			logmsg "wait message response"
			(usleep 10000; reboot) &
			;;
	activate_voip_config)
			;;
	activate_rg_config)
			;;
	commit)
			commit_bootconfig $2
			logmsg "commit instance $2.$$"
			[ -f $ENV_FOR_ME7 ] && rm -f $ENV_FOR_ME7
			;;
	commit_voip_config)
			logmsg "commit instance $2.$$"
			;;
	commit_rg_config)
			logmsg "commit instance $2.$$"
			;;
	dump_env)
			if [ -f $ENV_FOR_ME7 ]; then
				#don't need to read again
				exit 0
			fi

			logmsg "dump uboot env parameter and rimage version"

			fw_printenv sw_commit sw_tryactive sw_active0_ok sw_active1_ok sw_valid0 sw_valid1 > $ENV_FOR_SELECT_IMAGE
			. $ENV_FOR_SELECT_IMAGE

			for i in 1 2 3
			do
				dump_env_get_version
				[ -n "$sw_version_alternate" ] && break
				sleep 1
			done

			[ -z "$sw_version0" ] && sw_version0="v_xxx"
			[ -z "$sw_version1" ] && sw_version1="v_xxx"

			cat > $ENV_FOR_ME7 << EOF
sw_tryactive=$active
sw_commit=$sw_commit
sw_active0_ok=$sw_active0_ok
sw_active1_ok=$sw_active1_ok
sw_valid0=$sw_valid0
sw_valid1=$sw_valid1
sw_version0=$sw_version0
sw_version1=$sw_version1
EOF
			;;
	*)
			logmsg "Error parameter"
			exit -1
			;;
esac



exit 0
