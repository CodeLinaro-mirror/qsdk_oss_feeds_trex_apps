#!/bin/sh

SSDK_V2002="2.0.0.2"
SSDK_V3002="3.0.0.2"

OMCIIBC="/proc/omciibc"
MACTAB_EXT_GLOBAL="/proc/trex/mactab_ext/global"
UNIMAP_FILE="/etc/omci/uni_mapping"
UNIMAP_SUPPORT=1
UCI_SUPPORT=1
OMCIIBC_SUPPORT=1
MACHINEID=$(fw_printenv machid | cut -d '=' -f 2)

LOG_LV_ERR=3
LOG_LV_WARN=4
LOG_LV_INFO=6
LOG_LV_DBG=7

debug_log(){
	local dbg_level=$1
	local str=$2
	[ "$LOG_LVL" != "" ] && [ $LOG_LVL -ge $dbg_level ] && echo $str
	return 0
}

# Function: bswap16()
#    $1: input value for swap byte edianness
util_bswap16() {
	local val=$(printf "0x%04x" $(( (( $1 & 0xFF ) << 8) | (($1 >> 8) & 0xFF) )))
	echo "$val"
	return 0
}

# Function: shift_bits_pos_seek()
#    $1: input value for find filed position
util_shift_bits_pos_seek() {

	input=$(printf "0x%04x" $(( $1 & 0xFFFF )))

	for i in $(seq 0 15); do
		if [ $((( ($input >> $i) & 0x1 ))) -eq 0x1 ];then
			break
		fi
	done

	echo "$i"
	return 0
}

# Function: util_port_to_interface_by_unimap()
#    $1: port id
util_port_to_interface_by_unimap(){
	local port=$1
	local ifname=""
	local use_unimap unimap_list unimap_l2p_list dp_port unimap_if_list l2p_uni tmp
	local tmp=$(grep misc_trex_trap_mode /etc/omci/omcienv.xml)
	local trap_mode=$(expr "$tmp" : '.*<misc_trex_trap_mode>\([0-9]\)</misc_trex_trap_mode>.*')

	if [ ! -f $MACTAB_EXT_GLOBAL -o ! -f $UNIMAP_FILE -o "$trap_mode" = "2" ];then
		echo "$ifname"
		return 1
	fi

	use_unimap=$(cat $MACTAB_EXT_GLOBAL | grep "use_unimap" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_list=$(cat $MACTAB_EXT_GLOBAL | grep "uni_map:" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_l2p_list=$(cat $UNIMAP_FILE | grep "l2p=" | cut -d'=' -f2)
	unimap_if_list=$(cat $UNIMAP_FILE | grep "l2eth=" | cut -d'=' -f2)

	if [ "$use_unimap" = "" -o "$use_unimap" = 0 ];then
		echo "$ifname"
		return 0
	fi

	for i in $(seq 1 32);do #uni port
		tmp=$(eval "echo "$unimap_list" | awk -F',' '{print $"$i"}'")
		dp_port=$(echo "$tmp" | cut -d'=' -f2)

		if [ "$dp_port" != "" -a "$dp_port" = "$port" ];then
			uni_port=$(( $i - 1 ))
			for j in $(seq 1 32);do #lport
				l2p_uni=$(eval "echo "$unimap_l2p_list" | awk -F',' '{print $"$j"}'")
				if [ "$l2p_uni" != "" -a "$l2p_uni" != "-1" -a "$l2p_uni" = "$uni_port" ];then
					ifname=$(eval "echo "$unimap_if_list" | awk -F',' '{print $"$j"}'")
				fi
			done
		fi
		[ "$ifname" != "" ] && break
	done

	echo "$ifname"
	return 0
}

# Function: util_interface_to_port_by_unimap()
#    $1: ifname
util_interface_to_port_by_unimap(){
	local ifname=$1
	local port=""
	local unimap_if_list unimap_l2p_list ifname_get tmp index
	local tmp=$(grep misc_trex_trap_mode /etc/omci/omcienv.xml)
	local trap_mode=$(expr "$tmp" : '.*<misc_trex_trap_mode>\([0-9]\)</misc_trex_trap_mode>.*')

	if [ ! -f $MACTAB_EXT_GLOBAL -o ! -f $UNIMAP_FILE -o "$trap_mode" = "2" ];then
		echo "$port"
		return 1
	fi

	use_unimap=$(cat $MACTAB_EXT_GLOBAL | grep "use_unimap" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_list=$(cat $MACTAB_EXT_GLOBAL | grep "uni_map:" | sed 's/[ \t]//g' | cut -d':' -f2)
	unimap_l2p_list=$(cat $UNIMAP_FILE | grep "l2p=" | cut -d'=' -f2)
	unimap_if_list=$(cat $UNIMAP_FILE | grep "l2eth=" | cut -d'=' -f2)

	if [ "$use_unimap" = "" -o "$use_unimap" = 0 ];then
		echo "$port"
		return 0
	fi

	for i in $(seq 1 32);do #lport
		ifname_get=$(eval "echo "$unimap_if_list" | awk -F',' '{print $"$i"}'")

		if [ "$ifname_get" != "" -a "$ifname_get" != "x" -a "$ifname_get" = "$ifname" ];then
			l2p_uni=$(eval "echo "$unimap_l2p_list" | awk -F',' '{print $"$i"}'")
			index=$(( $l2p_uni + 1 ))
			tmp=$(eval "echo "$unimap_list" | awk -F',' '{print $"$index"}'")
			port=$(echo "$tmp" | cut -d'=' -f2)
			break
		fi
	done

	echo "$port"
	return 0
}

# Function: util_port_to_interface()
#    $1: port id
util_port_to_interface(){
	local port=$1
	local ifname=""

	# Get from unimap
	if [ "$UNIMAP_SUPPORT" = "1" ];then
		if [ -f $MACTAB_EXT_GLOBAL -a -f $UNIMAP_FILE ];then
			ifname=$(util_port_to_interface_by_unimap $port)
		fi
	fi

	# Get from default
	if [ "$ifname" = "" ];then
		if [ "$MACHINEID" = "8050001" ]; then
			case $port in
				1)	ifname="eth0";;
				5)	ifname="eth1";;
				6)	ifname="eth2";;
			esac
		elif [ "$MACHINEID" = "8060001" -o "$MACHINEID" = "8060002" -o "$MACHINEID" = "8060201" ];then
			case $port in
				1)	ifname="eth1";;
				2)	ifname="eth0";;
			esac
		elif [ "$MACHINEID" = "8050003" ];then
			case $port in
				1)	ifname="eth0";;
				2)	ifname="eth1";;
				3)	ifname="eth2";;
				4)	ifname="eth3";;
				5)	ifname="eth4";;
				6)	ifname="eth5";; # SFP
			esac
		elif [ "$MACHINEID" = "8050004" ];then
			case $port in
				1)	ifname="eth0";;
				2)	ifname="eth1";;
				3)	ifname="eth2";;
				4)	ifname="eth3";;
				5)	ifname="eth4";; # SFP
				6)	ifname="eth5";;
			esac
		else
			case $port in
				1)	ifname="eth0";;
				2)	ifname="eth1";;
				3)	ifname="eth2";;
				4)	ifname="eth3";;
				5)	ifname="eth4";;
				6)	ifname="eth5";;
			esac
		fi
	fi

	echo "$ifname"
	return 0
}

# Function: util_interface_to_port()
#    $1: ifname
util_interface_to_port(){
	local ifname=$1
	local tmp
	local port=""

	# Get from unimap
	if [ "$UNIMAP_SUPPORT" = "1" ];then
		if [ -f $MACTAB_EXT_GLOBAL -a -f $UNIMAP_FILE ];then
			port=$(util_interface_to_port_by_unimap $ifname)
		fi
	fi

	# Get from default
	if [ "$port" = "" ];then
		if [ "$MACHINEID" = "8050001" ]; then
			case $ifname in
				eth0)	port="1";;
				eth1)	port="5";;
				eth2)	port="6";;
			esac
		elif [ "$MACHINEID" = "8060001" -o "$MACHINEID" = "8060002" -o "$MACHINEID" = "8060201" ];then
			case $ifname in
				eth0)	port="2";;
				eth1)	port="1";;
			esac
		elif [ "$MACHINEID" = "8050003" ];then
			case $ifname in
				eth0)	port="1";;
				eth1)	port="2";;
				eth2)	port="3";;
				eth3)	port="4";;
				eth4)	port="5";;
				eth5)	port="6";;
			esac
		elif [ "$MACHINEID" = "8050004" ];then
			case $ifname in
				eth0)	port="1";;
				eth1)	port="2";;
				eth2)	port="3";;
				eth3)	port="4";;
				eth4)	port="5";;
				eth5)	port="6";;
			esac
		else
			case $ifname in
				eth0)	port="1";;
				eth1)	port="2";;
				eth2)	port="3";;
				eth3)	port="4";;
				eth4)	port="5";;
				eth5)	port="6";;
			esac
		fi
	fi

	echo "$port"
	return 0
}

# Function: util_soc_get_chip_type()
util_soc_get_chip_type(){
	local tmp=$(ssdk_sh debug ssdk config | grep "chip type" | sed -n 1p)
	local chip_type=$(expr "$tmp" : '.*\[chip type\]:\([a-z]\{4\}\)')

	echo "$chip_type"
	return 0
}

# Function: util_soc_get_chip_subtype()
util_soc_get_chip_subtype(){
	local model=$(cat /proc/device-tree/model)
	local soc_subtype=$(expr "$model" : '.*AP-\([a-zA-Z]\{2\}\)')

	if [ "$soc_subtype" = "HK" ];then
		echo "hppe"
	elif [ "$soc_subtype" = "AL" ];then
		echo "appe"
	elif [ "$soc_subtype" = "MI" ];then
		echo "mppe"
	else
		echo "none"
		return 1
	fi

	return 0
}

# Function: util_soc_get_ssdk_version()
util_ssdk_get_version(){
	local tmp=$(ssdk_sh debug ssdk config | grep "build verison" | sed -n 1p)
	local ssdk_ver=$(expr "$tmp" : '.*\[build verison\]:\(\d\.\d\.\d\.\d\)')

	echo "$ssdk_ver"
	return 0
}

# $1: Compare version
util_ssdk_compare_version(){
	local curr_ver=`util_ssdk_get_version`
	local cmp_ver=$1

	if [ "$cmp_ver" > "$curr_ver" ];then
		return 0
	elif [ "$cmp_ver" = "$curr_ver" ];then
		return 0
	else
		return 1
	fi
}


# $1: port id
util_qos_get_port_schedulerresource_ucastq_start(){
	local port=$1
	local tmp=$(ssdk_sh qos schedulerresource get $port | grep "\[ucastq_start\]")
	local ucastq_start=$(expr "$tmp" : '.*\[ucastq_start\]:\(0x[0-9a-fA-F]\{1,3\}\)')

	ucastq_start=$(printf %d $ucastq_start)

	echo "$ucastq_start"

	return 0
}

# $1: port id
util_qos_get_port_schedulerresource_mcastq_start(){
	local port=$1
	local tmp=$(ssdk_sh qos schedulerresource get $port | grep "\[mcastq_start\]")
	local mcastq_start=$(expr "$tmp" : '.*\[mcastq_start\]:\(0x[0-9a-fA-F]\{1,3\}\)')

	mcastq_start=$(printf %d $mcastq_start)

	echo "$mcastq_start"

	return 0
}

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

		usleep 100000		# 0.1 sec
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

# OMCI wan if to Linux network device interface
util_port_get_wan_interface() {
	local wan_dev

	if [ "$UCI_SUPPORT" = "1" ];then
		wan_dev=$(uci get omci.global.trexifname)
		if [ "$wan_dev" != "" ];then
			echo "$wan_dev"
			return 0
		fi
	fi

	if [ "$UNIMAP_SUPPORT" = "1" ];then
		if [ -f $UNIMAP_FILE ];then
			local wan_if_port=$(omci -c "env sw_logical_port" | grep sw_logical_port_wan_id | sed 's/[ \t]//g' | cut -d= -f2)
			local port_shift=$(( $wan_if_port + 1 ))
			local wan_dev=$(cat $UNIMAP_FILE | grep "l2eth=" | cut -d= -f2 | awk -F',' '{print $"$port_shift"}')
		fi

		if [ "$wan_dev" != "" ];then
			echo "$wan_dev"
			return 0
		fi
	fi

	if [ "$OMCIIBC_SUPPORT" = "1" ];then
		if [ -f $OMCIIBC ];then
			local wan_dev=$(cat /proc/omciibc | grep "\-omciibc" | cut -d- -f1)
		fi

		if [ "$wan_dev" != "" ];then
			echo "$wan_dev"
			return 0
		fi
	fi

	echo ""
	return 0
}

# OMCI wan if to qca physical port (dp_port)
util_port_get_wan_pport() {
	local pport wan_dev

	if [ "$UCI_SUPPORT" = "1" ];then
		wan_dev=$(uci get omci.global.trexifname)

		if [ "$wan_dev" != "" ];then
			pport=`util_interface_to_port $wan_dev`
		fi

		if [ "$pport" != "" ];then
			echo "$pport"
			return 0
		fi
	fi

	if [ "$UNIMAP_SUPPORT" = "1" ];then
		if [ -f $UNIMAP_FILE ];then
			local wan_if_port=$(omci -c "env sw_logical_port" | grep sw_logical_port_wan_id | sed 's/[ \t]//g' | cut -d= -f2)
			local port_shift=$(( $wan_if_port + 1 ))
			local wan_dev=$(cat $UNIMAP_FILE | grep "l2eth=" | cut -d= -f2 | awk -F',' '{print $"$port_shift"}')
			pport=`util_interface_to_port $wan_dev`
		fi

		if [ "$pport" != "" ];then
			echo "$pport"
			return 0
		fi
	fi

	if [ "$OMCIIBC_SUPPORT" = "1" ];then
		if [ -f $OMCIIBC ];then
			local wan_dev=$(cat /proc/omciibc | grep "\-omciibc" | cut -d- -f1)
			pport=`util_interface_to_port $wan_dev`
		fi

		if [ "$pport" != "" ];then
			echo "$pport"
			return 0
		fi
	fi

	echo ""
	return 0
}
