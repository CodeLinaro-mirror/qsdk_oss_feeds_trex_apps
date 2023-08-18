#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin:/etc/init.d:/etc/bin; export PATH

# cmd option ###############################################################

det_process (){

	killall -0 $1 2>/dev/null && echo "1" && return 0

	echo "0"
	return 0
}

det_bt (){
	local ret
	ret=$(omci -c "bt isidle" | grep isidle | cut -d'=' -f2)
	echo $ret
	return 0
}

det_omci_done(){
	local net=0 bt
	local CNT=1
	while [ $CNT -le 4 ]
	do
		killall -0 network 2>/dev/null && net=1
		killall -0 lock 2>/dev/null && net=1
		bt=$(omci -c "bt isidle" | grep isidle | cut -d'=' -f2)
		if [ $net -eq 1 ] || [ $bt != "1" ]; then
			echo "BUSY"
			return 0
		fi	
		usleep 500000
		CNT="$((CNT+1))"
	done
	echo "IDLE"
	return 0
}

usage () {
	echo "$0 [detect | detect_bt | omci_done]"
	exit 1
}

[ -z "$1" ] && usage
err=0


case $1 in
	detect)		det_process $2
			;;		
	detect_bt)	det_bt 
			;;
	omci_done)	det_omci_done
			;;				
	*)		usage
			;;
esac	
	


exit 0
