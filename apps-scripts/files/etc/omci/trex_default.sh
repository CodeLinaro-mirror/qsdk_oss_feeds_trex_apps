#!/bin/sh

#######################################################################
# load default setting for trex

#SERIAL_NUM=TREX00000001
#REG_ID=DEFAULT
#reset bosa
/etc/init.d/bosa.sh reset

SERIAL_NUM=$(fw_printenv onu_serial | cut -d '=' -f 2)


if [ -z "$SERIAL_NUM" -a  -f /nvram/gpon.dat ]; then
       SERIAL_NUM=$(cat /nvram/gpon.dat | grep onu_serial | cut -d= -f 2 | sed 's/[ \t]//g' )
fi

[  -z "$SERIAL_NUM" ] && SERIAL_NUM=QCOM$(cat /sys/devices/soc0/serial_number | xargs printf "%.8x")

REG_ID=$(fw_printenv onu_regid | cut -d '=' -f 2)

if [  -z "$REG_ID" -a -f /nvram/gpon.dat ]; then
        REG_ID=$(cat /nvram/gpon.dat | grep onu_password | cut -d= -f 2 | sed 's/[ \t]//g' )
fi

[  -z "$REG_ID" ] && REG_ID=DEFAULT$(cat /sys/devices/soc0/serial_number | xargs printf "%.8x")

echo "sn $SERIAL_NUM"			> /proc/trex/gpon/onu

if [ -z "$REG_ID" ]; then
	echo "flush registration_id"	> /proc/trex/gpon/onu
else
	echo "registration_id $REG_ID"	> /proc/trex/gpon/onu
fi

# check chip revision
r=`cat /proc/trex/sys/global | grep revision | cut -d' ' -f6`
revision=`printf "%d\n" $r`

# for shuttle chip only
if [ $revision -le 65 ]; then
	# enlarge xge tx swing to 21 and onu tx swing to 31
	echo "serdes_reg 0x39 0x15"	> /proc/trex/serdes/xge_prbs
	echo "serdes_reg 0x39 0x1f"	> /proc/trex/serdes/onu_prbs

	# enable auto equalizer
	echo "serdes_reg 0x56 0x2e"	> /proc/trex/serdes/xge_prbs
	echo "serdes_reg 0x56 0x2e"	> /proc/trex/serdes/onu_prbs

	# set equalizer value to 17
	echo "serdes_reg 0x5f 0x88"	> /proc/trex/serdes/xge_prbs
	echo "serdes_reg 0x5f 0x88"	> /proc/trex/serdes/onu_prbs
fi

echo "serdes_idle_pattern 0x55aa55aa" 	> /proc/trex/gpon/mac

# this is for debugging onu mac fsm
#echo "disable_tox_timer 1" 		> /proc/trex/gpon/mac

# this is required for tibit olt key exchange
echo "timer_tk4_num 1000" 		> /proc/trex/gpon/mac

# enable onu to see ploamu flag after burst 4
echo "burst_onu_limit 16"		> /proc/trex/gpon/mac

# enable fsm sync for O6
echo "actfsm_resync_enable 0x11"	> /proc/trex/gpon/mac

#echo "debug 1" > /proc/trex/global
echo "debug 1" > /proc/trex/gpon/global

# reset dbru options
echo "dbru_option reset" > /proc/trex/tm/us_misc

# default trap mode 0
#echo "mode 0" > /proc/trex/trap/global

# set xgmac speed (0:10G/1:5G/2:2.5G/3:1G)
#echo "speed_mode_config 0" > /proc/trex/xge/port
#echo "speed_mode_config 1" > /proc/trex/xge/port
#echo "speed_mode_config 2" > /proc/trex/xge/port
#echo "speed_mode_config 3" > /proc/trex/xge/port
#echo "pcs_autonego_enabled 1" > /proc/trex/xge/port

# last line! enable psync and dstx and bosa, so onu starts to work
echo "disable_psync 0" > /proc/trex/gpon/mac
echo "disable_dstx 0" > /proc/trex/tm/global
#echo "bosa_txpower output 1" > /proc/trex/io/misc

# create ds pq
echo "clear" > /proc/trex/tm/ds_tsa
echo "pgrp_mode 0 0 0 0" > /proc/trex/tm/ds_tsa
echo "attach 7 0 0 0" > /proc/trex/tm/ds_tsa
echo "attach 6 1 0 0" > /proc/trex/tm/ds_tsa
echo "attach 5 2 0 0" > /proc/trex/tm/ds_tsa
echo "attach 4 3 0 0" > /proc/trex/tm/ds_tsa
echo "attach 3 4 0 0" > /proc/trex/tm/ds_tsa
echo "attach 2 5 0 0" > /proc/trex/tm/ds_tsa
echo "attach 1 6 0 0" > /proc/trex/tm/ds_tsa
echo "attach 0 7 0 0" > /proc/trex/tm/ds_tsa

# enable speedtest
echo onu_macaddr auto > /proc/trex/spdtest/prot_uut

# enable auto-negotiation in uni port with external xgphy
#echo "phy_type 2" > /proc/trex/xge_ext/global
#echo "speed_mode_config 4" > /proc/trex/xge/port

# set reset script path
echo "script /etc/omci/trex_reset.sh" > /proc/trex/io/global

# set port id offset as 1
machid=$(fw_printenv machid)
if [ "$machid" == "machid=8010000" -o "$machid" == "machid=8050001" ]; then
	echo "offset 1" > /proc/trex/mactab_ext/global
fi

#set color marking
echo option de_drop_threshold 2048 > /proc/trex/tm/us_pq
echo option de_drop_threshold 2048 > /proc/trex/tm/ds_pq

# disable burst profile sw_ploam handler by default
echo bstpf_support 0 > /proc/trex/gpon/sw_ploam
