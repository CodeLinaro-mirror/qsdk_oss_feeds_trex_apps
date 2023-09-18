#!/bin/sh
# xml_file: default to omcienv.xml extracted from omcimain.tgz while preparing targetfs
# custom_file: each line could be blank, comment(started with #) or key/value pair

xml_file=$1
custom_file=$2
change_xml=0

OMCIENV_LOCKFILE="/var/run/omcienv_chg.lock"                 
OMCIENV_LOCKFILE_TO=30


# Function: port_ext_create_lockfile()
#    $1: lock file path
#    $2: timeout, unit: 0.1 second
# Return:
#      0: Success
#    127: Can not create lock file
util_create_lockfile(){
	local lockf=$1
	local to=$2
	local curr_pid=$$

	for i in $(seq 0 $(( $to * 10))); do
		if [ ! -e "$lockf" ];then
			touch "$lockf"
			echo $$ > "$lockf"
			usleep 1000
			pid_lock=`cat $lockf | cut -f1`
			if [ "$pid_lock" = "$curr_pid" ];then
				return 0
            fi
		fi

		usleep 100000           # 0.1 sec
	done

	#echo "$0: Doesn't create lock file \"$lockf\"" > /dev/console
	return 127
}

# Function: port_ext_release_lockfile()
#    $1: lock file path
util_release_lockfile(){
	local lockf=$1

	if [ -e "$1" ];then
		rm -f "$1"
	fi

	return 0
}

util_int_handler() {
	echo "SIGINT detect !!"
	util_release_lockfile $OMCIENV_LOCKFILE
	exit 1
}

change_omcienv_xml() {
	local xml; xml=$1
	local key; key=$2
	local value; value=$3
	local key_value

	[ -z "$xml" ] && return 1
	[ -z "$key" ] && return 1
	[ -z "$value" ] && return 1

	if [ ! -f $xml ]; then
		echo "$xml doesn't exit "
		return 1
	fi
	key_value=`cat $xml | grep $key | cut -d">" -f2 | cut -d"<" -f1`

	[ "$key_value" = "$value" ] && return 1

	sed -i "s|<$key>.*</$key>|<$key>$value</$key>|" $xml
	sync

	return 0;

}

usage () {
	echo "$0 [omcienv.xml] [custom_omeienv]"
	exit 1
}

[ -z "$2" -o ! -f $xml_file -o ! -f $custom_file ] && usage

util_create_lockfile $OMCIENV_LOCKFILE $OMCIENV_LOCKFILE_TO

if [ "$?" != "0" ];then
        echo "$0: Create lock file fail."
        return 127
fi

trap util_int_handler INT
cp $xml_file /tmp/omcienv.xml.$$

while read line ; do
	set -- $line
	# ignore blank line
	if [ -z "$2" ]; then
		continue
	fi
	# ignore comment line
	if echo $1|grep -q '^#'; then
		continue
	fi
	change_omcienv_xml /tmp/omcienv.xml.$$ $1 $2

	if [ "$?" = "0" ]; then
		change_xml=1                
	fi

done < $custom_file

if [ "$change_xml" = "1" ]; then
	cp -f /tmp/omcienv.xml.$$ $xml_file
	sync      
fi

rm -f /tmp/omcienv.xml.$$

util_release_lockfile $OMCIENV_LOCKFILE

exit 0
