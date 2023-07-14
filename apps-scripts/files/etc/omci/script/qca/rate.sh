#!/bin/sh
SCRIPT=$0

. /etc/omci/script/qca/util.sh
. /etc/omci/script/qca/policer.inc
. /etc/omci/script/qca/shaper.inc
. /etc/omci/script/qca/acl.inc

POLICER_SH="/etc/omci/script/qca/policer.sh"
ACL_UTIL_SH="/etc/omci/script/qca/acl_util.sh"

PORT_RX_RATE_MODE=1				# Port RX rate Mode: 0: POLICER PORT mode, 1: POLICER ACL mode

STORM_UNKNOWN_UNICAST=0
STORM_MULTICAST=1
STORM_BROADCAST=2

# ssdk_sh shaper portshaper get <port>
# $1: port
rate_ext_getPortTxRate() {
	local port=$1
	local tmp=$(ssdk_sh shaper portshaper get $port)
	local cir=$(echo $tmp | sed 's/\[/\n\[/g' | grep "shaper_cir" | cut -d: -f2)
	local cbs=$(echo $tmp | sed 's/\[/\n\[/g' | grep "shaper_cbs" | cut -d: -f2)
	local tx_rate tx_burst

	tx_rate=`printf %d $cir`
	tx_burst=`printf %d $cbs`

	echo "tx_rate=$tx_rate, tx_burst=$tx_burst"

	return 0
}

# $1: port id
# $2: rate, unit: kbps
# $3: burst, unit: kbyte
rate_ext_setPortTxRate() {
	local port=$1
	local rate=$2
	local burst=$3
	local max_rate=$PORT_SHAPER_MAX_RATE
	local min_rate=$PORT_SHAPER_MIN_RATE
	local soc_t=`util_soc_get_chip_type | awk '{print toupper($0)}'`
	local limit_rate local burst_size local state

	if [ $rate -gt $max_rate ]; then
		limit_rate=$max_rate
	elif [ $rate -lt $min_rate -a $rate -ne 0 ]; then
		limit_rate=$min_rate
	else
		limit_rate=$rate
	fi

	if [ $limit_rate -eq 0 ];then
		burst_size=0
		state="$PORT_SHAPER_ENTRY_DIS"
	else
		if [ "$soc_t" != "HPPE" -a "$soc_t" != "APPE" ];then
			echo "Not support. SOC Type: $soc_t" > /dev/console
			return 1
		fi

		for i in $(seq 1 8) ; do
			tmp_max_rate=$(eval echo \$${soc_t}_PORT_SHAPER_METER_0${i}_MAX_RATE)
			tmp_burst=$(eval echo \$${soc_t}_PORT_SHAPER_METER_0${i}_BURST_DEF)

			if [ $limit_rate -le $tmp_max_rate ];then
				if [ $burst -lt $tmp_burst ];then
					burst_size=$tmp_burst
				else
					burst_size=$burst
				fi
				break
			fi
		done
		state="$PORT_SHAPER_ENTRY_EN"
	fi

	# Apply command
	eval ssdk_sh shaper portshaper set $port $PORT_SHAPER_METER_UNIT_DEF $state $limit_rate $burst_size $PORT_SHAPER_FRAME_MODE_DEF

	return 0
}

# $1: port
rate_ext_getPortRxRate() {
	local port=$1
	local rate rx_rate rx_burst

	if [ "$PORT_RX_RATE_MODE" = "1" ];then
		local meter_type=0
		local meter_id=$(eval $ACL_UTIL_SH getAclPortRateMeter $port $meter_type)

		if [ "$meter_id" != "" ];then
			rate=$( eval $POLICER_SH getMeterRate index $meter_id)
		else
			rate="rx_rate=0, rx_burst=0"
		fi
	else
		rate=$( eval $POLICER_SH getPortRate port $port )
	fi

	rx_rate=$(echo "$rate" | sed 's/[ \t]//g' | awk -F',' '{print $1}'| cut -d'=' -f2)
	rx_burst=$(echo "$rate" | sed 's/[ \t]//g' | awk -F',' '{print $2}'| cut -d'=' -f2)

	if [ "$rx_rate" = "" -o "$rx_burst" = "" ];then
		rx_rate=0
		rx_burst=0
	fi

	echo "rx_rate=$rx_rate, rx_burst=$rx_burst"

	return 0
}

# $1: lan port number
# $2: limit rate, unit: bps
# $3: burst size, unit: byte
rate_ext_setPortRxRate() {
	local port=$1
	local rate=$2
	local burst=$3

	if [ "$PORT_RX_RATE_MODE" = "1" ];then
		local meter_start=$(eval $POLICER_SH getModStart port)
		local meter_id=$(expr $meter_start + $port)
		local meter_type=0

		eval $POLICER_SH setMeterRate index $meter_id rate $rate burst $burst
		eval $ACL_UTIL_SH setAclPortRate $port $meter_type $meter_id
	else
		eval $POLICER_SH setPortRate port $port rate $rate burst $burst frame_type $PORT_POLICER_FRAME_ALL
	fi

	return 0
}

# $1: port
# $2: storm type, 0: unknown unicast, 1: multicast, 2: broadcast
rate_ext_getPortStormRate() {
	local port=$1
	local type=$2
	local rate rx_rate rx_burst

	if [ "$type" = "$STORM_UNKNOWN_UNICAST" ];then
		if [ "$PORT_RX_RATE_MODE" = "1" ];then
			rate=$( eval $POLICER_SH getPortRate port $port )
		else
			rate="rx_rate=0, rx_burst=0"
		fi

	elif [ "$type" = "$STORM_MULTICAST" -o "$type" = "$STORM_BROADCAST" ];then
		local meter_id meter_type

		if [ "$type" = "$STORM_MULTICAST" ];then
			meter_type=1
		else
			meter_type=2
		fi

		meter_id=$(eval $ACL_UTIL_SH getAclPortRateMeter $port $meter_type)

		if [ "$meter_id" != "" ];then
			rate=$( eval $POLICER_SH getMeterRate index $meter_id)
		else
			rate="rx_rate=0, rx_burst=0"
		fi
	else
		echo "Input error type. (port=$port, type=$type)"
		return 1
	fi

	rx_rate=$(echo "$rate" | sed 's/[ \t]//g' | awk -F',' '{print $1}'| cut -d'=' -f2)
	rx_burst=$(echo "$rate" | sed 's/[ \t]//g' | awk -F',' '{print $2}'| cut -d'=' -f2)

	if [ "$rx_rate" = "" -o "$rx_burst" = "" ];then
		rx_rate=0
		rx_burst=0
	fi

	echo "rate=$rx_rate"

	return 0
}

# $1: port
# $2: storm type, 0: unknown unicast, 1: multicast, 2: broadcast
# $3: rate
rate_ext_setPortStormRate() {
	local port=$1
	local type=$2
	local rate=$3
	local burst=0

	if [ "$type" = "$STORM_UNKNOWN_UNICAST" ];then
		local frame_type="0x2"
		if [ "$PORT_RX_RATE_MODE" = "1" ];then
			eval $POLICER_SH setPortRate port $port rate $rate burst $burst frame_type $frame_type
		fi

	elif [ "$type" = "$STORM_MULTICAST" -o "$type" = "$STORM_BROADCAST" ];then
		local meter_start local meter_id local meter_type

		if [ "$type" = "$STORM_MULTICAST" ];then
			meter_start=$(eval $POLICER_SH getModStart storm_mc)
			meter_id=$(expr $meter_start + $port)
			meter_type=1
		else
			meter_start=$(eval $POLICER_SH getModStart storm_bc)
			meter_id=$(expr $meter_start + $port)
			meter_type=2
		fi

		eval $POLICER_SH setMeterRate index $meter_id rate $rate burst $burst
		eval $ACL_UTIL_SH setAclPortRate $port $meter_type $meter_id
	else
		echo "Input error type. (port=$port, type=$type)"
		return 1
	fi

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}
