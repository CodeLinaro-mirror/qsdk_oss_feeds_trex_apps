#!/bin/sh
# xml_file: default to omcienv.xml extracted from omcimain.tgz while preparing targetfs
# custom_file: each line could be blank, comment(started with #) or key/value pair

xml_file=$1
custom_file=$2

change_omcienv_xml() {
	local xml; xml=$1
	local key; key=$2
	local value; value=$3
	local key_value

	[ -z "$xml" ] && return 1
	[ -z "$key" ] && return 1
	[ -z "$value" ] && return 1
		
	if [ ! -f /tmp/omcienv.xml.$$ ]; then
		echo "/tmp/omcienv.xml.$$ doesn't exit "
		return 1
	fi
	key_value=`cat /tmp/omcienv.xml.$$ | grep $key | cut -d">" -f2 | cut -d"<" -f1`
       

	[ "$key_value" = "$value" ] && return 1

	sed -i "s|<$key>.*</$key>|<$key>$value</$key>|" /tmp/omcienv.xml.$$
		
	[ ! -f /tmp/omcienv.chg.$$  ] && echo 1 > /tmp/omcienv.chg.$$
		
	sync

	return 0;

}

usage () {
        echo "$0 [omcienv.xml] [custom_omeienv]"
        exit 1
}

[ -z "$2" -o ! -f $xml_file -o ! -f $custom_file ] && usage


cp $xml_file /tmp/omcienv.xml.$$
cat $custom_file | while read line ; do
	set -- $line
	# ignore blank line
	if [ -z "$2" ]; then
		continue
	fi
	# ignore comment line
	if echo $1|grep -q '^#'; then
		continue
	fi
	change_omcienv_xml $xml_file $1 $2
done

if [ -f /tmp/omcienv.chg.$$ ]; then 
	cp -f /tmp/omcienv.xml.$$ $xml_file
	sync
	rm -f /tmp/omcienv.chg.$$
fi 

rm -f /tmp/omcienv.xml.$$
