#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin:/etc/init.d:/etc/bin; export PATH

# cmd option ###############################################################

start () {
	if killall -0 dir_monitor 2>/dev/null; then
		echo dir_monitor already running
		return 0
	fi

	[ ! -f /usr/bin/dir_monitor ] && exit 1

	mkdir -p /var/run/cmd_queue/
	# unlimit coredump size for omcimain
	ulimit -c unlimited

	dir_monitor -d --outfile /var/log/cmd_queue.log -qq -u \
		-e close_write,moved_to --timefmt "[ %v %H:%M:%S ]" \
		--format "%T%e %w%f" --exclude "/\..*" \
		/var/run/cmd_queue/

	# set corelimit 0 so other process won't coredump
	ulimit -c 0
	ulimit -f unlimited
	return 0
}

stop () {
	if ! killall -0 dir_monitor 2>/dev/null; then
		echo dir_monitor server is not running
		return 0
	fi

	# stop dir monitor daemon
	kill -9 `ps | grep dir_monitor | cut -c1-5`
	return 0
}

usage () {
	echo "$0 [start|stop|restart]"
	exit 1
}

# main #####################################################################

[ -z "$1" ] && usage
err=0

for action in $*; do
	case $action in
		start)		start
				;;
		stop)		stop
				;;
		restart)	stop; usleep 1000; start
				;;
		*)		usage
				;;
	esac


	if [ $? = "0" ] ; then
		echo $0 $action ok
	else
		echo $0 $action error
		err=1
	fi
done

exit $err
