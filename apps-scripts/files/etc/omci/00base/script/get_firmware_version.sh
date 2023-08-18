#!/bin/sh

# $1: image id
# $2: The file record the version number
get_firmware_version() {
	local image_id=$1
	local version=`cat $2`

	[ -z "$version" ] && version=none

	echo "$version"

	return 0
}

# main ##########################################################

usage () {

	echo "$0 get_firmware_version <image_id> <version_file>"

	exit 1
}


# Usage message check
[ -z "$1" ] && usage;

[ $# -ne 3 -a "$1" == "get_firmware_version" ] && usage;


# Commnad dispatch & excute
case $1 in 
	get_firmware_version)		get_firmware_version $2 $3;;
	*)				usage;;
esac

if [ "$?" != "0" ] ; then
	echo $SCRIPT $action error
	exit 1
fi

#echo $SCRIPT $action ok

exit 0
