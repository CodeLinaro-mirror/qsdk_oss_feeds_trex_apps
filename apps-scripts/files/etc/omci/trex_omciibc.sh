#!/bin/sh
if [ -d /etc/trex ]; then
	TREX_DIR=/etc/trex
elif [ -d /etc/omci ]; then
	TREX_DIR=/etc/omci
elif [ -d /nvram/trex ]; then
	TREX_DIR=/nvram/trex
else
	TREX_DIR=$(dirname $0); [ "$TREX_DIR" = "." ] && TREX_DIR=$(pwd)
fi
TREX_KO_DIR=$TREX_DIR/ko
TREX_KO_EXT=ko
TREX_VID=2184
TREX_ETHERTYPE=0x88E4
TREX_FPGA=0
TREX_FAKERECV=0
TREX_US_PBM_MASK=0xffffffff
IBC_IFX=omciibc
PLAT_CFG_INC=1

if [ ! -d $TREX_KO_DIR ]; then
LINUX_VERSION_STR=`uname -r`
TREX_KO_DIR=/lib/modules/$LINUX_VERSION_STR
fi
[ -f $TREX_KO_DIR/trex.ko.gz ] && TREX_KO_EXT=ko.gz
[ -f /nvram/trex.fpga -o -f /tmp/trex.fpga ] && TREX_FPGA=1
[ -f /nvram/trex.fakerecv -o -f /tmp/trex.fakerecv ] && TREX_FAKERECV=1
[ "$TREX_FPGA" = "1" ] && TREX_US_PBM_MASK=0xffffff	# 0xffffff(3MB) for fpga, 0xffffffff(4MB) for chip

if [ "$PLAT_CFG_INC" = "1" ]; then
PLAT_CFG_SH="/etc/omci/script/qca/plat_cfg.sh"
fi

# routines ################################################################
echo "=====$TREX_KO_DIR , $TREX_US_PBM_MASK, $TREX_DIR========="
# remove non trex gpon drivers
unload_legacy_gpon_driver() {
	if lsmod|grep -q ^ifomci; then
		echo "unload non_trex_gpon_driver"
		ifconfig ifomci down
		rmmod dgasp	#refer ifomci by dev_get_byname
		rmmod ifomci
	fi
}

enable_vlan_on_all_uni() {
	# enable all vlan on all uni
	[ -f /usr/bin/omcimain ] && /usr/bin/omcimain --init_vlan
	return 0
}

# stop & unload trex
trex_stop () {
	local trex_dev
	# setting to speedup the module removal
	if [ -d /proc/trex ]; then
		# trex_dev: enp2s0.2184 (up), target revision: 0x4a (2021w10), pmci_id: 0x46e9, asic_init: 1
		set - $(cat /proc/trex/sys/global |grep trex_dev)
		trex_dev=$2
		echo "timeout 10 60" > /proc/trex/sys/ibc
		echo "regrw_retry 0" > /proc/trex/sys/ibc
		echo "timer_interval 1000 1000 1000" > /proc/trex/sys/intr
		echo "drop_all 1" > /proc/trex/trap/global
	fi

	if [ ! -z "$omci_script" ]; then
		echo "stop omci"
		$omci_script stop
	fi

	if [ -d /proc/trex ]; then
		echo "unload trex driver from $trex_dev"
		if lsmod|grep -q ^trex_ifhost; then
			ifconfig ifhost_wan down
			ifconfig ifhost_lan down
			rmmod trex_ifhost
		fi
		if lsmod|grep -q ^trex_iftrap; then
			ifconfig iftrap_wan down
			ifconfig iftrap_lan down
			rmmod trex_iftrap
		fi
		if lsmod|grep -q ^trex_ifomci; then
			ifconfig ifomci down
			rmmod trex_ifomci
		fi
		for mod in trex_discan trex_otag trex_sniffer trex_vtagid_ext trex_mactab_ext trex_xge_ext trex_syscall trex trex_os $IBC_IFX; do
			if lsmod|grep -q ^$mod; then
				rmmod $mod
			fi
		done

		echo "delete dev $trex_dev"
		#vconfig rem $trex_dev
		ip link delete $trex_dev
	fi
}

trex_dev_prepare() {
	#local i

	# chk $basedev existance
	if ! ifconfig | grep -qw $basedev > /dev/null; then
		echo "basedev $basedev not exist?"
		exit 1
	fi
	# add $basedev.$TREX_VID
	#if ! ifconfig | grep -qw $basedev.$TREX_VID > /dev/null; then
	#	echo "create dev $basedev.$TREX_VID"
	#	if ! ip link add link $basedev name $basedev.$TREX_VID type vlan id $TREX_VID; then
	#		if [ -f /sbin/vconfig ]; then
	#			vconfig set_name_type DEV_PLUS_VID_NO_PAD
	#			vconfig add $basedev $TREX_VID
	#		fi
	#	fi
	#	if ! ifconfig $basedev.$TREX_VID > /dev/null; then
	#		echo "dev $basedev.$TREX_VID create error"
	#		exit 1
	#	fi
	#fi
	# mapping skb->priority to interface pbit
	#if ! ip link set dev $basedev.$TREX_VID type vlan egress-qos-map 0:0 1:1 2:2 3:3 4:4 5:5 6:6 7:7 8:0 9:1 10:2 11:3 12:4 13:5 14:6 15:7 2>/dev/null; then
	#	if [ -f /sbin/vconfig ]; then
	#		for i in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
	#			vconfig set_egress_map $basedev.$TREX_VID $i $(($i%8))
	#		done
	#	fi
	#fi

	insmod $IBC_IFX omciibc_devname=$basedev omciibc_vid=$TREX_VID omciibc_ethtype=$TREX_ETHERTYPE

	ifconfig $basedev down
	sleep 1
	ifconfig $basedev up
	sleep 3
	ifconfig $IBC_IFX up
	#ifconfig $basedev.$TREX_VID up
}

# load & start trex
trex_start() {
	local trex_cpuid_str mod

	echo "load trex driver in $basedev.$TREX_VID"

	insmod $TREX_KO_DIR/trex_os.$TREX_KO_EXT
	if [ -n "$cpuid_hi" -a -n "$cpuid_md" -a -n "$cpuid_lo" ]; then
		trex_cpuid_str="trex_cpuid=$cpuid_hi,$cpuid_md,$cpuid_lo"
	elif [ $(cat /proc/cpuinfo |grep processor|wc -l) -ge 4 ]; then
		trex_cpuid_str="trex_cpuid=3,1,2"
	fi
	insmod $TREX_KO_DIR/trex.$TREX_KO_EXT trex_devname=$IBC_IFX trex_vid=$TREX_VID trex_ethertype=$TREX_ETHERTYPE trex_us_pbm_en=$TREX_US_PBM_MASK $trex_cpuid_str
	if [ "$TREX_FAKERECV" = "1" ]; then
		echo fakerecv 1 > /proc/trex/sys/ibc
		echo init > /proc/trex/sys/ibc
	fi
	for mod in trex_syscall trex_xge_ext trex_mactab_ext trex_vtagid_ext trex_sniffer trex_otag trex_ifomci trex_iftrap trex_ifhost; do
		insmod $TREX_KO_DIR/$mod.$TREX_KO_EXT
	done

	ifconfig ifomci up
	echo 1 > /proc/sys/net/ipv6/conf/iftrap_wan/disable_ipv6
	echo 1 > /proc/sys/net/ipv6/conf/iftrap_lan/disable_ipv6
	ifconfig iftrap_wan up
	ifconfig iftrap_lan up
	ifconfig ifhost_wan 0.0.0.0 up
	ifconfig ifhost_lan 0.0.0.0 up

	# wait onu TO2 timeout(default 200ms)
	# ensure onu is not in O6, so it wont back to O5 when disable_psync is cleared in default.sh
	sleep 1

	# load default setting for trex
	[ -f $TREX_DIR/trex_default.sh ] && $TREX_DIR/trex_default.sh

	# start omci
	#if [ ! -z "$omci_script" ]; then
	#	echo "start omci"
	#	$omci_script start
	#	omci -c "misc console off"
	#fi
}

# main ######################################################################

if [ -z "$1" ]; then
	echo "trex.sh [basedev|stop]"
	echo "basedev could be eth0.3, eth0.2, pon0 or any linux devname"
	exit 0
fi
basedev=$1
[ -n "$2" ] && cpuid_hi=$2
[ -n "$3" ] && cpuid_md=$3
[ -n "$4" ] && cpuid_lo=$4

omci_script=""
if [ -f /usr/sbin/omcimain.sh ]; then
	omci_script=/usr/sbin/omcimain.sh
elif [ -f /etc/init.d/omcimain.sh ]; then
	omci_script=/etc/init.d/omcimain.sh
elif [ -f /etc/omci/omcimain.sh ]; then
	omci_script=/etc/omci/omcimain.sh
elif [ -f /etc/omci/00base/script/omcimain.sh ]; then
	omci_script=/etc/omci/00base/script/omcimain.sh
fi

cd $TREX_DIR

unload_legacy_gpon_driver

# platform cfg reset
if [ "$PLAT_CFG_INC" = "1" ]; then
eval $PLAT_CFG_SH reset
fi

# stop & unload
trex_stop
[ "$basedev" = "stop" ] && exit 0

# prepare trex_dev, vlan, linkup...
trex_dev_prepare
enable_vlan_on_all_uni

# platform cfg init
if [ "$PLAT_CFG_INC" = "1" ]; then
eval $PLAT_CFG_SH init $basedev $TREX_ETHERTYPE $TREX_VID
fi

# load & start
trex_start

# platform cfg post init
if [ "$PLAT_CFG_INC" = "1" ]; then
eval $PLAT_CFG_SH init_post $basedev
fi

