#!/bin/sh

. /etc/omci/script/qca/util.sh
. /etc/omci/script/qca/port_phy.sh

# AutoNeg Advertisement
PHY_ADV_10T_HD=0x01
PHY_ADV_10T_FD=0x02
PHY_ADV_100TX_HD=0x04
PHY_ADV_100TX_FD=0x08
#PHY_ADV_1000T_HD=0x100
PHY_ADV_1000T_FD=0x200
PHY_ADV_1000BX_HD=0x400
PHY_ADV_1000BX_FD=0x800
PHY_ADV_2500T_FD=0x1000
PHY_ADV_5000T_FD=0x2000
PHY_ADV_10000T_FD=0x4000
PHY_ADV_10G_R_FD=0x8000

PHY_ADV_PAUSE=0x10
PHY_ADV_ASY_PAUSE=0x20

PHY_ADV_PAUSE_ALL=0x30
PHY_ADV_SPEED_ALL=0xFF0F
PHY_ADV_SPEED_FD_ALL=0xFA0A
PHY_ADV_SPEED_HD_ALL=0x0405

PHY_ADV_FE_SPEED_ALL=0xF
PHY_ADV_GE_SPEED_ALL=0x20F
PHY_ADV_BX_SPEED_ALL=0x8C00
PHY_ADV_XGE_SPEED_ALL=0x7000

PHY_FE_ADV_ALL=0x3F
PHY_GE_ADV_ALL=0x23F
PHY_COMBO_ADV_ALL=0xFE3F

# Phy 10GE AutoNeg Advertisement Support, for aquantia phy
# Default: 10000TX_FD|5000TX_FD|2500TX_FD|1000T_FD|100TX_FD|PAUSE|ASY_PAUSE
PHY_10GE_AN_ADV_DEF=0x7238

# Phy GE AutoNeg Advertisement Support
# Default: 1000T_FD|100TX_FD|100TX_HD|10T_HD|10T_FD|PAUSE|ASY_PAUSE malibu phy
PHY_GE_AN_ADV_DEF=0x023F

PORT_GMAC_TYPE=1
PORT_XGMAC_TYPE=2

IBC_PACKET_SIZE_MIN=1564

# Function: port_ext_getPortLinkStatus()
#    $1: Port ID
port_ext_getPortLinkStatus(){
	local port=$1
	local pstatus=$(ssdk_sh port linkstatus get $port | grep Status | cut -d: -f2)

	if [ "$pstatus" = "ENABLE" ];then
		echo "Up"
	else
		echo "Down"
	fi

	return 0
}

# Function: port_ext_getPortStatusSpeed()
#    $1: Port ID
port_ext_getPortStatusSpeed(){
	local port=$1
	local speed=$(ssdk_sh port speed get $port | grep speed | cut -d: -f2 | sed 's/(Mbps)//g')

	echo "$speed"

	return 0
}

# Function: port_ext_getPortStatusDuplex()
#    $1: Port ID
port_ext_getPortStatusDuplex() {
	local port=$1
	local duplex=$(ssdk_sh port duplex get $port | grep duplex | cut -d: -f2 | awk '{print toupper($0)}')

	if [ "$duplex" = "FULL" ];then
		echo "FD"
	else
		echo "HD"
	fi

	return 0
}

# Function: port_ext_setPortSpeed()
#    $1: Port ID
#    $2: Speed
port_ext_getPortCFGSpeed(){
	local port=$1
	local spd
	local curr_spd=$(ssdk_sh port speed get $port | grep speed | cut -d: -f2 | sed 's/(Mbps)//g')

	case "$2" in
		10)		spd=10;;
		100)		spd=100;;
		1000)		spd=1000;;
		2500)		spd=2500;;
		5000)		spd=5000;;
		10000)		spd=10000;;
		*)		return 1;;
	esac

	if [ "$spd" != "$curr_spd" ];then
		eval ssdk_sh port speed set $port $spd
	fi

	return 0
}

# Function: port_ext_setPortSpeed()
#    $1: Port ID
#    $2: Speed
port_ext_setPortCFGSpeed(){
	local port=$1
	local spd
	local curr_spd=$(ssdk_sh port speed get $port | grep speed | cut -d: -f2 | sed 's/(Mbps)//g')

	case "$2" in
		10)		spd=10;;
		100)		spd=100;;
		1000)		spd=1000;;
		2500)		spd=2500;;
		5000)		spd=5000;;
		10000)		spd=10000;;
		*)		return 1;;
	esac

	if [ "$spd" != "$curr_spd" ];then
		eval ssdk_sh port speed set $port $spd
	fi

	return 0
}

# Function: port_ext_setPortDuplex()
#    $1: Port ID
#    $2: duplex
port_ext_getPortCFGDuplex() {
	local port=$1
	local duplex
	local curr_duplex=$(ssdk_sh port duplex get $port | grep duplex | cut -d: -f2 | awk '{print toupper($0)}')

	case "$2" in
		FD|fd)		duplex="FULL";;
		HD|hd)		duplex="HALF";;
		*)		return 1;;
	esac

	if [ "$duplex" != "$curr_duplex" ];then
		eval ssdk_sh port duplex set $port $duplex
	fi

	return 0
}

# Function: port_ext_setPortDuplex()
#    $1: Port ID
#    $2: duplex
port_ext_setPortCFGDuplex() {
	local port=$1
	local duplex
	local curr_duplex=$(ssdk_sh port duplex get $port | grep duplex | cut -d: -f2 | awk '{print toupper($0)}')

	case "$2" in
		FD|fd)		duplex="FULL";;
		HD|hd)		duplex="HALF";;
		*)		return 1;;
	esac

	if [ "$duplex" != "$curr_duplex" ];then
		eval ssdk_sh port duplex set $port $duplex
	fi

	return 0
}

# Function: port_ext_getPortFlowCtl()
#    $1: Port ID
port_ext_getPortFlowCtl(){
	local txfc=$(ssdk_sh port txfcstatus get $port | grep Value | cut -d: -f2 | awk '{print toupper($0)}')
	local rxfc=$(ssdk_sh port rxfcstatus get $port | grep Value | cut -d: -f2 | awk '{print toupper($0)}')
	local fc_status=0

	if [ "$txfc" = "ENABLE" ];then
		fc_status=$(( $fc_status | $(( 0x1 << 0 ))))
	fi

	if [ "$rxfc" = "ENABLE" ];then
		fc_status=$(( $fc_status | $(( 0x1 << 1 ))))
	fi

	#fc_status=`printf 0x%x $fc_status`
	fc_status=`printf %d $fc_status`

	echo "$fc_status"

	return 0
}

# Function: port_ext_setPortFlowCtl()
#    $1: Port ID
#    $2: txfc state
#    $3: rxfc state
port_ext_setPortFlowCtl(){
	local txfc
	local rxfc
	local curr_txfc=$(ssdk_sh port txfcstatus get $port | grep Value | cut -d: -f2 | awk '{print toupper($0)}')
	local curr_rxfc=$(ssdk_sh port rxfcstatus get $port | grep Value | cut -d: -f2 | awk '{print toupper($0)}')
	local fc_status=0x0

	case "$2" in
		ENABLE|enable|1)	txfc="ENABLE";;
		DISABLE|disable|0)	txfc="DISABLE";;
		*)			return 1;;
	esac

	case "$3" in
		ENABLE|enable|1)	rxfc="ENABLE";;
		DISABLE|disable|0)	rxfc="DISABLE";;
		*)			return 1;;
	esac

	if [ "$txfc" != "$curr_txfc" ];then
		eval ssdk_sh port txfcstatus set $port $txfc
	fi

	if [ "$rxfc" != "$curr_rxfc" ];then
		eval ssdk_sh port rxfcstatus set $port $rxfc
	fi

	return 0
}

# Function: port_ext_getPortStateCtl()
#    $1: Port ID
port_ext_getPortStateCtl() {
	local port=$1
	local value=`eval port_phy_getPortStateCtl $port`

	if [ "$value" = "1" ];then
		echo "1"
	else
		echo "0"
	fi

	return 0
}

# Function: port_ext_setPortStateCtl()
#    $1: Port ID
#    $2: port state, 0: disabled, 1: enabled
port_ext_setPortStateCtl() {
	local port=$1
	local value=$2

	eval port_phy_setPortStateCtl $port $value

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

# Function: port_ext_getPortPhyLB()
#    $1: Port ID
port_ext_getPortPhyLB() {
	local port=$1
	local value=`eval ssdk_sh port localLoopback get $port | grep "Loopback Status" | cut -d: -f2`

	if [ "$value" = "ENABLE" ];then
		echo "1"
	else
		echo "0"
	fi

	return 0
}

# Function: port_ext_setPortPhyLB()
#    $1: Port ID
#    $2: port phy loopback state, 0: disabled, 1: enabled
port_ext_setPortPhyLB() {
	local port=$1
	local state

	if [ "$2" = "1" ];then
		state="enable"
	else
		state="disable"
	fi

	eval ssdk_sh port localLoopback set $port $state

	return 0
}

# Function: port_ext_getPortPhyIsolate()
#    $1: Port ID
port_ext_getPortPhyIsolate() {
	local port=$1
	local value=`eval port_phy_getPortPhyIsolate $port`

	if [ "$value" = "1" ];then
		echo "1"
	else
		echo "0"
	fi

	return 0
}

# Function: port_ext_setPortPhyIsolate()
#    $1: Port ID
#    $2: port phy isolate state, 0: disabled, 1: enabled
port_ext_setPortPhyIsolate() {
	local port=$1
	local value=$2

	eval port_phy_setPortPhyIsolate $port $value

	if [ "$?" != "0" ];then
		return 1
	fi

	return 0
}

# Function: port_ext_getPortAutoNegoMode()
#    $1: Port ID
port_ext_getPortAutoNegoMode(){
	local port=$1
	local value=$(ssdk_sh port autoNeg get $port | grep Value | cut -d: -f2 | awk '{print toupper($0)}')

	if [ "$value" = "ENABLE" ];then
		echo "Enabled"
	else
		echo "Disabled"
	fi

	return 0
}

# Function: port_ext_setPortAutoNegoMode()
#    $1: Port ID
#    $2: auto negotiation state, "Enable" or "Disable"
port_ext_setPortAutoNegoMode(){
	local port=$1
	local state=$2

	if [ "$state" = "Enable" ];then
		eval ssdk_sh port autoNeg enable $port
	else
		echo "Not support"
	fi

	return 0
}

# Function: port_ext_getPortAnegDone()
#    $1: Port ID
port_ext_getPortAnegDone(){
	local port=$1
	local value=`eval port_phy_getPortAnegDone $port`

	if [ "$?" = "0" ];then
		echo "$value"
	else
		echo "Unknown"
		return 1
	fi

	return 0
}

# Function: port_ext_setPortAnegRestart()
#    $1: Port ID
port_ext_setPortAnegRestart(){
	local port=$1
	local value=`eval port_phy_setPortAnegRestart $port`

	if [ "$?" != "0" ];then
		echo "Unknown"
		return 1
	fi

	return 0
}

# Function: port_ext_getPortAnegState()
#    $1: Port ID
port_ext_getPortAnegState(){
	local port=$1
	local autoNeg=$(ssdk_sh port autoNeg get $port | grep autoneg | cut -d: -f2 | awk '{print toupper($0)}')

	if [ "$autoNeg" = "ENABLE" ];then
		echo "Enabled"
	else
		echo "Disabled"
	fi

	return 0
}

# Function: port_ext_setPortAnegState()
#    $1: Port ID
#    $2: port auto-negotiation state, 0: disabled, 1: enabled
#    $3: restart auto-negotiation, 1: restart auto-nego
port_ext_setPortAnegState(){
	local port=$1
	local an_state=$2
	local restart_an=$3
	local value=`eval port_phy_setPortAnegState $port $an_state $restart_an`

	if [ "$?" = "0" ];then
		echo "Unknown"
		return 1
	fi

	return 0
}

# Function: port_ext_setPortAnegState()
#    $1: Port ID
#    $2: port auto-negotiation state, 0: disabled, 1: enabled
#    $3: restart auto-negotiation, 1: restart auto-nego
port_ext_setPortAnegState(){
	local port=$1
	local an_state=$2
	local restart_an=$3
	local value=`eval port_phy_setPortAnegState $port $an_state $restart_an`

	if [ "$?" = "0" ];then
		echo "Unknown"
		return 1
	fi

	return 0
}

#============================================================================
# Function: port_ext_getPortAnegAdverSupport()
#    $1: Port ID
port_ext_getPortAnegAdverSupport(){
	local port_id=$1
	local if_mode=`ssdk_sh port interfaceMode get $port_id | grep "Interface Mode" | cut -d: -f2`
	local value=0x0

	if [ "$if_mode" = "USXGMII" ];then
		value=$PHY_10GE_AN_ADV_DEF
	elif [ "$if_mode" = "QSGMII" -o "$if_mode" = "PSGMII_BASET" -o "$if_mode" = "uqxgmii" ];then
		value=$PHY_GE_AN_ADV_DEF
	else
		echo "Not support."
		return 1
	fi

	echo "$value"
	return 0
}

# Function: port_ext_getPortANAdverAbility()
#    $1: Port ID
port_ext_getPortANAdverAbility(){
	local port=$1
	local an_adver=$(ssdk_sh port autoAdv get $port | grep "autoneg" | cut -d: -f2 | sed 's/|/ /g')
	local value=0

	for i in $an_adver; do
		case $i in
			"10T_HD")	value=$(( $value | $PHY_ADV_10T_HD ));;
			"10T_FD")	value=$(( $value | $PHY_ADV_10T_FD ));;
			"100TX_HD")	value=$(( $value | $PHY_ADV_100TX_HD ));;
			"100TX_FD")	value=$(( $value | $PHY_ADV_100TX_FD ));;
			"1000T_FD")	value=$(( $value | $PHY_ADV_1000T_FD ));;
			"1000BX_HD")	value=$(( $value | $PHY_ADV_1000BX_HD ));;
			"1000BX_FD")	value=$(( $value | $PHY_ADV_1000BX_FD ));;
			"2500TX_FD")	value=$(( $value | $PHY_ADV_2500T_FD ));;
			"5000TX_FD")	value=$(( $value | $PHY_ADV_5000T_FD ));;
			"10000TX_FD")	value=$(( $value | $PHY_ADV_10000T_FD ));;
			"PAUSE")	value=$(( $value | $PHY_ADV_PAUSE ));;
			"ASY_PAUSE")	value=$(( $value | $PHY_ADV_ASY_PAUSE ));;
			*)		;;
		esac
	done

	value=`printf 0x%04x $value`

	echo "$value"

	return 0
}

# Function: port_ext_setPortANAbilitySpeedDuplex()
#    $1: Port ID
#    $2: Autoneg Advertisment ability
port_ext_setPortANAdverAbility(){
	local port=$1
	local an_adver=$2
	local an_adv_support=$(port_ext_getPortAnegAdverSupport $port)
	local value

	value=$(( $an_adver & $an_adv_support ))

	if [ "$an_adver" != "0" -a "$value" = "0" ];then
		#echo "Illegal parameter(s), port=$1, aneg_adv=$2"
		return 0
	fi

	value=`printf 0x%04x $value`

	eval ssdk_sh port autoAdv set $port $value

	return 0
}

# Function: port_ext_setPortANAbilitySpeedDuplex()
#    $1: Port ID
#    $2: Port speed
#    $3: Port duplex
port_ext_setPortANAbilitySpeedDuplex(){
	local port=$1
	local speed=$2
	local duplex=$3
	local an_adv_support=$(port_ext_getPortAnegAdverSupport $port)
	local an_adver=$(( $(port_ext_getPortANAdverAbility $port) &  ~ $PHY_ADV_SPEED_ALL ))
	local adv_speed_duplex
	local tmp ret_str

	if [ "$speed" = "0" -a "$duplex" = "auto" ];then
		adv_speed_duplex=$PHY_ADV_SPEED_ALL
	elif [ "$speed" = "0" ];then
		if [ "$duplex" = "hd" ];then
			adv_speed_duplex=$PHY_ADV_SPEED_HD_ALL
		else
			adv_speed_duplex=$PHY_ADV_SPEED_FD_ALL
		fi
	elif [ "$duplex" = "auto" ];then
		case "$speed" in
			"10")	 adv_speed_duplex=$(( $PHY_ADV_10T_HD | $PHY_ADV_10T_FD ))
				 ;;
			"100")	 adv_speed_duplex=$(( $PHY_ADV_100TX_HD | $PHY_ADV_100TX_FD ))
				 ;;
			"1000")	 adv_speed_duplex=$PHY_ADV_1000T_FD
				 ;;
			"2500")	 adv_speed_duplex=$PHY_ADV_2500T_FD
				 ;;
			"5000")	 adv_speed_duplex=$PHY_ADV_5000T_FD
				 ;;
			"10000") adv_speed_duplex=$PHY_ADV_10000T_FD
				 ;;
			*) 	 adv_speed_duplex=$PHY_ADV_SPEED_ALL
				 ;;
		esac
	else
		case "$speed" in
			"10")
				 if [ "$duplex" = "hd" ];then
				 	adv_speed_duplex=$PHY_ADV_10T_HD
				 elif [ "$duplex" = "fd" ];then
				 	adv_speed_duplex=$PHY_ADV_10T_FD
				 else
				 	adv_speed_duplex=$(( $PHY_ADV_10T_HD | $PHY_ADV_10T_FD ))
				 fi
				 ;;
			"100")
				 if [ "$duplex" = "hd" ];then
				 	adv_speed_duplex=$PHY_ADV_100TX_HD
				 elif [ "$duplex" = "fd" ];then
				 	adv_speed_duplex=$PHY_ADV_100TX_FD
				 else
				 	adv_speed_duplex=$(( $PHY_ADV_100TX_HD | $PHY_ADV_100TX_FD ))
				 fi
				 ;;
			"1000")
				 adv_speed_duplex=$PHY_ADV_1000T_FD
				 ;;
			"2500")
				 adv_speed_duplex=$PHY_ADV_2500T_FD
				 ;;
			"5000")
				 adv_speed_duplex=$PHY_ADV_5000T_FD
				 ;;
			"10000")
				 adv_speed_duplex=$PHY_ADV_10000T_FD
				 ;;
			*)	 adv_speed_duplex=$PHY_ADV_SPEED_ALL
				 ;;
		esac
	fi

	tmp=$(( $adv_speed_duplex & $an_adv_support ))

	if [ "$tmp" = "0" ];then
		echo "Illegal parameter(s), port=$1, speed=$2, duplex=$3 "
		return 1
	fi

	an_adver=$(( $tmp | $an_adver ))

	ret_str=`eval port_ext_setPortANAdverAbility $port $an_adver`

	if [ "$?" != "0" ];then
		echo "port_ext_setPortANAdverAbility fail, err: $ret_str"
		return 1
	else
		return 0
	fi
}

# Function: port_ext_getPortMTU()
#    $1: Port ID
port_ext_getPortMTU(){
	local port=$1
	local mtu=$(( $(ssdk_sh port mtu get $port | grep mtu_size | cut -d: -f2 | awk '{printf("%d\n", $1)}') - 14 ))

	echo "$mtu"

	return 0
}

# Function: port_ext_setPortMTU()
#    $1: Port ID
#    $2: mtu size
#port_ext_setPortMTU(){
#	local port=$1
#	local mtu=$2
#	local ifname=`eval util_port_to_interface $port`
#
#	eval ifconfig $ifname mtu $mtu
#
#	return 0
#}

# Function: port_ext_setPortMTU()
#    $1: Port ID
#    $2: mtu size
port_ext_setPortMTU(){
	local port=$1
	local mtu=$2
	local ifname=`eval util_port_to_interface $port`
	local wan_if=$(util_port_get_wan_interface)
	local wan_port=$(util_port_get_wan_pport)
	local curr_wan_mtu=$(port_ext_getPortMTU $wan_port)
	local curr_lan_max_mtu port_mtu port_if wan_mtu
	local ibc_mtu=$IBC_PACKET_SIZE_MIN

	for i in $(seq 1 6); do
		port_if=$(util_port_to_interface $i)
		if [ ! -z "$port_if" ];then
			port_mtu=$(eval cat /sys/class/net/$port_if/mtu)
			if [ "$port_if" = "$wan_if" ];then
				curr_wan_mtu=$port_mtu
				continue
			fi
			if [ -z "$curr_lan_max_mtu" ];then
				curr_lan_max_mtu=$port_mtu
			elif [ $port_mtu -gt $curr_lan_max_mtu ];then
				curr_lan_max_mtu=$port_mtu
			fi
		fi
	done

	# criteria: wan_mtu >= all lan mtu && wan_mtu >= ibc_mtu
	if [ "$port" = "$wan_port" ];then
		[ $mtu -lt $curr_lan_max_mtu ] && mtu=$curr_lan_max_mtu
		[ $mtu -lt $ibc_mtu ] && mtu=$ibc_mtu
		eval ifconfig $ifname mtu $mtu
	else
		ifconfig $ifname mtu $mtu
		wan_mtu=$curr_wan_mtu
		[ $wan_mtu -lt $mtu ] && wan_mtu=$mtu
		[ $wan_mtu -lt $curr_lan_max_mtu ] && wan_mtu=$curr_lan_max_mtu
		[ $wan_mtu -lt $ibc_mtu ] && want_mtu=$ibc_mtu
		eval ifconfig $wan_if mtu $wan_mtu
	fi

	return 0
}

# Function: port_ext_getPortMACType()
#    $1: Port ID
port_ext_getPortMACType(){
	local port=$1
	local if_mode=`ssdk_sh port interfaceMode get $port | grep "Interface Mode" | cut -d: -f2`
	local portmac_mode

	if [ "$if_mode" = "USXGMII" -o "$if_mode" = "10gbase_r" -o "$if_mode" = "SGMII PLUS" ];then
		portmac_mode=$PORT_XGMAC_TYPE
	else
		portmac_mode=$PORT_GMAC_TYPE
	fi

	echo "$portmac_mode"

	return 0
}

# Function: port_ext_setPortCounterReset()
#    $1: Port ID
port_ext_setPortCounterReset(){
	local port=$1

	eval ssdk_sh mib counters flush $port

	return 0
}

# Function: port_ext_ConvertPort2IfName()
#    $1: Port ID
port_ext_ConvertPort2IfName(){
	local port=$1
	local ifname=$(util_port_to_interface $port)

	if [ "$?" != "0" ];then
		echo ""
		return 1
	else
		echo "$ifname"
		return 0
	fi
}

# Function: port_ext_ConvertIfName2Port()
#    $1: Network device interface name
port_ext_ConvertIfName2Port(){
	local ifname=$1
	local port=$(util_interface_to_port $ifname)

	if [ "$?" != "0" ];then
		echo ""
		return 1
	else
		echo "$port"
		return 0
	fi
}

port_ext_mii_read45(){
	local value=`eval port_phy_mii_read45 "$1" "$2" "$3" "$4"`

	if [ $? -ne 0 ];then
		echo "$0 error: $?"
		return 1
	fi

	value=`printf "0x%04X" $value`

	echo "$value"

	return 0
}

port_ext_mii_write45(){
	eval port_phy_mii_write45 $1 $2 $3 $4 $5

	if [ $? -ne 0 ];then
		echo "$0 error: $?"
		return 1
	fi

	return 0

}

port_ext_mii_read(){
	local value=`eval port_phy_mii_read "$1" "$2" "$3"`

	if [ $? -ne 0 ];then
		echo "$0 error: $?"
		return 1
	fi

	value=`printf "0x%04X" $value`

	echo "$value"

	return 0

}

port_ext_mii_write(){
	eval port_phy_mii_write $1 $2 $3 $4

	if [ $? -ne 0 ];then
		echo "$0 error: $?"
		return 1
	fi

	return 0
}