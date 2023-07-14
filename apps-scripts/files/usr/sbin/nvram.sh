#!/bin/sh
# usage:
# 1. after saving a file in /nvram/,
#    execute nvram.sh commit <filename>
# 2. before reading a file from /nvram/,
#    execute nvram.sh validate <filename>
#
# how file /nvram/[A-Za-z0-9]* is protected
# 1. error detection:
#    md5 for each data file
# 2. error recovery:
#    redundnacy in multiple partition, /nvram, /nvram1
#    redundnacy in multiple backup dir, .nvram_backup/[0..3]


BACKUP=.nvram_backup

# pathname related func #######################################################

nvram_md5_check() {
	local pathname; pathname=$1
	local md5

	if [ -f $pathname -a -f $pathname.md5 ]; then
		md5=`md5sum $pathname|cut -d' ' -f1`
		if [ "$md5" = `cat $pathname.md5` ]; then
			return 0
		fi
	fi
	return 1;
}

nvram_md5_create() {
	local pathname; pathname=$1

	if [ -f $pathname ]; then
		md5sum $pathname|cut -d' ' -f1 > $pathname.md5 || return 1
		return 0
	fi
	return 1;
}

# filename related func (/nvram/filename is assumed) ############################

nvram_commit() {
	local filename; filename=$1
	local dirlist d

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1
	# skip *.md5
	echo $filename |grep -iq '\.md5$' && return 2
	# check file existance
	[ -f /nvram/$filename ] || return 3

	# create md5 and backup in /nvram
	nvram_md5_create /nvram/$filename

	# prepare dirlist
	for d in 0 1 2 3; do
		dirlist="$dirlist /nvram/$BACKUP/$d"
	done
	if mount|grep -qw /nvram1; then
		dirlist="/nvram1 $dirlist"
		for d in 0 1 2 3; do
			dirlist="$dirlist /nvram1/$BACKUP/$d"
		done
	fi

	# save backup/md5 in dirlist
	for d in $dirlist; do
		[ -d $d ] || mkdir -p $d
		cp /nvram/$filename $d/$filename
		nvram_md5_create $d/$filename
	done
	sync
	sync
	sync
	return 0
}

nvram_validate() {
	local filename; filename=$1
	local dirlist d

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1
	echo $filename |grep -iq '\.md5$' && return 2

	if nvram_md5_check /nvram/$filename; then
		return 0
	fi
	if [ -f $filename.md5 ]; then
		echo "/nvram/$filename md5 mismatch"
	else
		echo "/nvram/$filename md5 missing"
	fi

	# prepare dirlist
	for d in 0 1 2 3; do
		[ -d /nvram/$BACKUP/$d ] && dirlist="$dirlist /nvram/$BACKUP/$d"
	done
	if mount|grep -qw /nvram1; then
		dirlist="/nvram1 $dirlist"
		for d in 0 1 2 3; do
			[ -d /nvram1/$BACKUP/$d ] && dirlist="$dirlist /nvram1/$BACKUP/$d"
		done
	fi

	# try to recover file from dirlist
	for d in $dirlist; do
		if nvram_md5_check $d/$filename; then
			echo "recover from $d/$filename"
			cp $d/$filename /nvram/$filename
			nvram_md5_create /nvram/$filename
			return 0
		fi
	done

	if [ -f $filename.md5 ]; then
		# show error only if md5 exist, but always try to recover even md5 file not exist
		echo "/nvram/$filename broken & not recovered"
	fi
	return 1
}

nvram_commit_all() {
	local curdir; curdir=`pwd`
	local filename

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1

	cd /nvram
	for filename in *; do
		if [ -f $filename ]; then
			case $filename in
				*_log|*_LOG)	continue;;
				*.md5|*.MD5)	continue;;
				[A-Za-z0-9]*)	echo "commit $filename"; nvram_commit $filename;;
			esac
		fi
	done
	cd $curdir

	return 0
}

nvram_validate_all() {
	local curdir; curdir=`pwd`
	local filename

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1

	cd /nvram
	for filename in *; do
		if [ -f $filename ]; then
			case $filename in
				*_log|*_LOG)	continue;;
				*.md5|*.MD5)	continue;;
				[A-Za-z0-9]*)	echo "validate $filename"; nvram_validate $filename;;
			esac
		fi
	done
	cd $curdir

	return 0
}

nvram_clear_backup() {
	local curdir; curdir=`pwd`
	local dirlist d f f2

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1

	# prepare dirlist
	for d in 0 1 2 3; do
		[ -d /nvram/$BACKUP/$d ] && dirlist="$dirlist /nvram/$BACKUP/$d"
	done
	if mount|grep -qw /nvram1; then
		dirlist="$dirlist /nvram1"
		for d in 0 1 2 3; do
			[ -d /nvram1/$BACKUP/$d ] && dirlist="$dirlist /nvram1/$BACKUP/$d"
		done
	fi

	# clear stale files in dirlist
	for d in $dirlist; do
		cd $d
		for f in *; do
			if [ -f $f ]; then
				case $f in
					*.md5)	f2=`echo $f|sed -e 's/\.md5$//'`;
						[ ! -f /nvram/$f2 ] && rm $f;;
					*.MD5)	f2=`echo $f|sed -e 's/\.MD5$//'`
						[ ! -f /nvram/$f2 ] && rm $f;;
					*)	[ ! -f /nvram/$f ] && rm $f;;
				esac
			fi
		done
	done

	cd $curdir
	return 0
}

nvram_remove_backup() {

	# ensure /nvram is mount point
	mount|grep -qw /nvram || return 1

	rm -Rf /nvram/$BACKUP
	rm /nvram/*.md5 /nvram/*.MD5 2>/dev/null

	if mount|grep -qw /nvram1; then
		rm -Rf /nvram1/$BACKUP
		rm /nvram1/*.md5 /nvram1/*.MD5 2>/dev/null
	fi

	return 0
}

# key/value related function #######################################

nvram_kvget() {
	local filename; filename=$1
	local key; key=$2
	local oldkey

	mount|grep -qw /nvram || return 1
	[ -f /nvram/$filename ] || return 2
	[ -z "$key" ] && return 3

	oldkey=`cat /nvram/$filename | grep "^$key=" | cut -d= -f1`
	[ -z $oldkey ] && return 4

	cat /nvram/$filename | grep "^$key=" | cut -d= -f2
	return 0
}

nvram_kvset() {
	local filename; filename=$1
	local key; key=$2
	local value; value=$3
	local oldkey

	mount|grep -qw /nvram || return 1
	[ -f /nvram/$filename ] || touch /nvram/$filename
	[ -z "$key" ] && return 3
	oldkey=`cat /nvram/$filename | grep "^$key=" | cut -d= -f1`

	if [ -z "$oldkey" ]; then
		echo $key=$value >> /nvram/$filename
	else
		cat /nvram/$filename | sed -e "s;^$key=.*;$key=$value;" > /tmp/.nvram.kvset.$$
		if [ $? = "0" ]; then
			mv /tmp/.nvram.kvset.$$ /nvram/$filename
		fi
	fi
	return 0
}

nvram_kvmerge () {
	local filename; filename=$1
	local kvfile; kvfile=$2

	mount|grep -qw /nvram || return 1
	[ -f /nvram/$filename ] || return 2
	[ -f $kvfile ] || return 3

	if ! kvtool --kvmerge_update_only /nvram/$filename $kvfile > /tmp/.nvram.kvmerge.$$; then
		rm /tmp/.nvram.kvmerge.$$
		return 4
	fi
	if ! kvtool --kvprint_url_unescaped /tmp/.nvram.kvmerge.$$ > /nvram/$filename; then
		rm /tmp/.nvram.kvmerge.$$
		return 5
	fi
	rm /tmp/.nvram.kvmerge.$$
	return 0
}

# main #########################################################

nvram_help() {
	echo "nvram.sh  kvget   <filename> <key>"
	echo "nvram.sh  kvset   <filename> <key> <value>"
	echo "nvram.sh  kvmerge <filename> <kvfile>"
	echo "nvram.sh  [commit | validate]  <filename>"
	echo "nvram.sh  [commit_all | validate_all]"
	echo "nvram.sh  [clear_backup | remove_backup]"
	exit 1
}

case $1 in
	validate)	nvram_validate $2;;
	validate_all)	nvram_validate_all;;
	commit)		nvram_commit $2;;
	commit_all)	nvram_commit_all;;
	clear_backup)	nvram_clear_backup;;
	remove_backup)	nvram_remove_backup;;
	kvget)		nvram_kvget $2 $3;;
	kvset)		nvram_kvset $2 $3 $4;;
	kvmerge)	nvram_kvmerge $2 $3;;
	*)		nvram_help;;
esac
