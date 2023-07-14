#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin:/etc/init.d:/etc/bin; export PATH

ubi_num_by_mtd () {
	local i
	for i in `seq 0 15`; do
		if [ -d /sys/class/ubi/ubi$i ]; then
			if [ "$(cat /sys/class/ubi/ubi$i/mtd_num 2>/dev/null)" = "$1" ]; then
				echo $i
				return 0
			fi
		fi
	done
	return 1
}

ubi_num_by_mtd_name () {
	local i
	local ubi_num=$(ubinfo | grep "Count of UBI devices" | cut -d: -f2 | sed 's/[ \t]//g')
	local found

	for i in `seq 0 $ubi_num`; do
		found=$(ubinfo -d $i -a | grep "$1")
		if [ "$found" != "" ]; then
			echo $i
			return 0
		fi
	done
	return 1
}

ubi_mount () {
	local mtd_partition=$1
	local mount_point=$2
	local mtd_num ubi_num ubi_dev
	local fs_type mtd_name

	[ -z "$mtd_partition" -o -z "$mount_point" ] && return 1

	mtd_num=`/bin/grep -iw "\"$mtd_partition\"" /proc/mtd|cut -d: -f1|cut -c4-|head -1`
	[ -z "$mtd_num" ] && echo "mtd partition (=$mtd_partition) does not exist." && return 0

	# binding ubi_num for mtd_num
	ubi_num=`ubi_num_by_mtd $mtd_num`
	if [ -z "$ubi_num" ]; then
		ubiattach /dev/ubi_ctrl -m $mtd_num -O 2048 || return 3
		ubi_num=`ubi_num_by_mtd $mtd_num`
		[ -z "$ubi_num" ] && return 3
	fi

	if [ ! -d $mount_point ]; then
		mkdir $mount_point
	fi

	mtd_name=$(ubinfo -d $ubi_num -a | grep "Name" | sed 's/[ \t]//g' | cut -d: -f2)
	fs_type=$(echo $mtd_name | cut -d_ -f1)

	if [ "$fs_type" = "jffs2" ];then
		if ! mount -t jffs2 "mtd:$mtd_name" $mount_point ; then
			ubidetach -d $ubi_num
			return 4
		fi
	else
		if ! mount -t ubifs -o chk_data_crc "ubi"$ubi_num":"$mtd_name $mount_point ; then
			ubidetach -d $ubi_num
			return 4
		fi
	fi

	return 0
}

ubi_umount () {
	local mount_point=$1
	local ubi_num
	local fs_type mtd_name

	fs_type=$(mount | grep -w $mount_point | awk '{print $5}')

	if [ "$fs_type" = "jffs2" ];then
		mtd_name=$(mount | grep -w "$mount_point" | awk '{print $1}' | cut -d: -f2)
		ubi_num=$(ubi_num_by_mtd_name $mtd_name)
	else
		ubi_num=`mount |grep -w $mount_point|grep ^ubi|cut -d':' -f1|cut -c4-`
	fi

	[ -z "$ubi_num" ] && return 1

	umount $mount_point
	ubidetach -d $ubi_num

	return 0
}

### main #############################

usage () {

	echo ""
	echo "$0 mount <mtd_partition_name> <mount_point>"
	echo "$0 umount <mount_point>"
	echo ""
	echo "Example 1: ubi_mount.sh mount NVRAM /nvram"
	echo "Example 2: ubi_mount.sh umount /nvram"
	echo ""
	exit 1
}

# Usage message check
[ -z "$1" ] && usage;

[ $# -ne 3 -a "$1" == "mount" ] && usage;
[ $# -ne 2 -a "$1" == "umount" ] && usage;

# Commnad dispatch & excute
case $1 in
	mount)		ubi_mount $2 $3;;
	umount)		ubi_umount $2;;
	*)		usage;;
esac

if [ $? != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
