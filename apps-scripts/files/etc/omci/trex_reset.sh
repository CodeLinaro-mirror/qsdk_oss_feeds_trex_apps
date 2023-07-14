#!/bin/sh
PATH='/usr/sbin:/usr/bin:/sbin:/bin:/etc/trex'; export PATH
if [ -d /etc/trex ]; then
	TREX_DIR=/etc/trex
elif [ -d /etc/omci ]; then
	TREX_DIR=/etc/omci
elif [ -d /nvram/trex ]; then
	TREX_DIR=/nvram/trex
else
	TREX_DIR=$(dirname $0)
	[ "$TREX_DIR" = "." ] && TREX_DIR=$(pwd)
fi
cd $TREX_DIR
# reset onu
echo sw_rst > /proc/trex/io/global &
sleep 5
# init onu
echo init > /proc/trex/sys/ibc
echo flush_all > /proc/trex/sys/global
echo reset > /proc/trex/l2dsrv/global
ifconfig ifomci down up
[ -f $TREX_DIR/trex_default.sh ] && $TREX_DIR/trex_default.sh
# restart omci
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
if [ ! -z "$omci_script" ]; then
	echo "restart omci"
	$omci_script restart
	omci -c "misc console off"
fi
