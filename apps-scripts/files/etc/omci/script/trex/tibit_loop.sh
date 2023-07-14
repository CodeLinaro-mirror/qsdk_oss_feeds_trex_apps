#!/bin/sh
while :; do
	if [ -f /proc/trex/gpon/onu ]; then
		onu_state=`cat /proc/trex/gpon/onu | grep state | cut -d':' -f2 | cut -d'(' -f1`
		if [ "$onu_state" = "O5.1" -a -f /proc/trex/gpon/xgem ]; then
			allocid=`cat /proc/trex/gpon/allocid | grep use | cut -d':' -f3 | cut -d',' -f1`
			xgem=`cat /proc/trex/gpon/xgem | grep 'us total' | grep 'in use' | cut -d':' -f3`
			rule=`cat /proc/trex/l2dsrv/rule | grep rule | cut -d' ' -f4 | cut -d',' -f1`
			if [ $allocid -gt 1 -a $xgem -le 1 ]; then
				/etc/omci/script/trex/tibit_test.sh
			elif [ $allocid -gt 1 -a $rule -lt 1 ]; then
				/etc/omci/script/trex/tibit_test.sh
			fi
		fi
	fi
	sleep 10
done
