#!/bin/sh

# PHY MDIO Operation functions:
#    - read45 <id> <dev> <reg>
#    - write45 <id> <dev> <reg> <val>
#    - read <id> <reg>
#    - write <id> <reg>

QCA=1
PON_DRV_DIR=/proc/trex
DEBUG=0

RET_DATA=""

### PHY REG Related
# MDIO Manageable Devices (MMDs)
MDIO_MMD_PMAPMD=0x1			# Physical Medium Attachment, Physical Medium Dependent
MDIO_MMD_PCS=0x3			# Physical Coding Sublayer
MDIO_MMD_PHYXS=0x4			# PHY Extender Sublayer
MDIO_MMD_AN=0x7				# Auto-Negotiation

AQ_AN_VNDR_PROV=0xC400 			# AN vendor control register
AQ_AN_VNDR_STAT=0xC800			# AN vendor status register

# Generic MDIO registers.
MDIO_CTRL1=0x00
MDIO_STAT1=0x01
MDIO_DEVID1=0x02
MDIO_DEVID2=0x03
MDIO_SPEED=0x04				# Speed ability
MDIO_DEVS1=0x05				# Devices in package
MDIO_DEVS2=0x06
MDIO_CTRL2=0x07				# 10G control 2
MDIO_STAT2=0x08				# 10G status 2
MDIO_PMA_TXDIS=0x09			# 10G PMA/PMD transmit disable
MDIO_PMA_RXDET=0x0a			# 10G PMA/PMD receive signal detect
MDIO_PMA_EXTABLE=0x0b			# 10G PMA/PMD extended ability
MDIO_PKGID1=0x0e			# Package identifier
MDIO_PKGID2=0x0f
MDIO_AN_LPA=0x13			# AN LP abilities (base page)
MDIO_PCS_EEE_ABLE=0x14			# EEE Capability register
MDIO_PCS_EEE_WK_ERR=0x16		# EEE wake error counter
MDIO_PHYXS_LNSTAT=0x18			# PHY XGXS lane state
MDIO_AN_EEE_ADV=0x3c			# EEE advertisement
MDIO_AN_EEE_LPABLE=0x3d			# EEE link partner ability

MDIO_AN_ADVERTISE=0x10			# AN advertising (base page)
MDIO_AN_10GBT_CTRL=0x20

# Basic mode control register.
BMCR_RESV=0x003f
BMCR_SPEED1000=0x0040
BMCR_CTST=0x0080
BMCR_FULLDPLX=0x0100
BMCR_ANRESTART=0x0200
BMCR_ISOLATE=0x0400
BMCR_PDOWN=0x0800
BMCR_ANENABLE=0x1000
BMCR_SPEED100=0x2000
BMCR_LOOPBACK=0x4000
BMCR_RESET=0x8000

# Control register 1.
# Enable extended speed selection
MDIO_CTRL1_SPEEDSELEXT=0x2040
# All speed selection bits
MDIO_CTRL1_SPEEDSEL=0x207c
MDIO_CTRL1_FULLDPLX=0x0100
MDIO_CTRL1_LPOWER=0x0800
MDIO_CTRL1_RESET=0x8000
MDIO_PMA_CTRL1_LOOPBACK=0x0001
MDIO_PMA_CTRL1_SPEED1000=0x0040
MDIO_PMA_CTRL1_SPEED100=0x2000
MDIO_PCS_CTRL1_LOOPBACK=0x4000
MDIO_PHYXS_CTRL1_LOOPBACK=0x4000
MDIO_AN_CTRL1_RESTART=0x0200
MDIO_AN_CTRL1_ENABLE=0x1000
MDIO_AN_CTRL1_XNP=0x2000			# Enable extended next page
MDIO_PCS_CTRL1_CLKSTOP_EN=0x400			# Stop the clock during LPI

MDIO_CTRL1_SPEED2G5=0x2058
MDIO_CTRL1_SPEED5G=0x205c
MDIO_CTRL1_SPEED10G=0x2040

# Status register 1.
MDIO_STAT1_LPOWERABLE=0x0002			# Low-power ability
MDIO_STAT1_LSTATUS=0x0004
MDIO_STAT1_RECV_FAULT=0x0010
MDIO_STAT1_FAULT=0x0080				# Fault
MDIO_AN_STAT1_LPABLE=0x0001			# Link partner AN ability
MDIO_AN_STAT1_ABLE=0x0008
MDIO_AN_STAT1_RFAULT=0x0010
MDIO_AN_STAT1_COMPLETE=0x0020
MDIO_AN_STAT1_PAGE=0x0040			# Page received
MDIO_AN_STAT1_XNP=0x0080			# Extended next page status

MDIO_STAT2_RECV_FAULT=0x0400
MDIO_STAT2_DEV_PRESENT=0xc000

# Speed register.
MDIO_SPEED_10G=0x0001				# 10G capable
MDIO_PMA_SPEED_2B=0x0002			# 2BASE-TL capable
MDIO_PMA_SPEED_10P=0x0004			# 10PASS-TS capable
MDIO_PMA_SPEED_1000=0x0010			# 1000M capable
MDIO_PMA_SPEED_100=0x0020			# 100M capable
MDIO_PMA_SPEED_10=0x0040			# 10M capable
MDIO_PCS_SPEED_10P2B=0x0002			# 10PASS-TS/2BASE-TL capable

MDIO_AN_10BT_FULLDPLEX=0x0040
MDIO_AN_10BT_HALFDPLEX=0x0020
MDIO_AN_10BT_AUTODPLEX=0x0060

MDIO_AN_100BT_FULLDPLEX=0x0100
MDIO_AN_100BT_HALFDPLEX=0x0080
MDIO_AN_100BT_AUTODPLEX=0x0180

MDIO_AN_1000BT_FULLDPLEX=0x8000
MDIO_AN_1000BT_HALFDPLEX=0x4000
MDIO_AN_1000BT_AUTODPLEX=0xc000
MDIO_AN_5GBT_AUTODPLEX=0x0800
MDIO_AN_2G5BT_AUTODPLEX=0x0400

MDIO_AN_10GBT_FULLDPLEX=0x1000
MDIO_AN_5GBT_FULLDPLEX=0x0100
MDIO_AN_2G5BT_FULLDPLEX=0x0080

# Control register 2.
MDIO_PMA_CTRL2_TYPE=0x000f			# PMA/PMD type selection
MDIO_PMA_CTRL2_10GBT=0x0009			# 10GBASE-T type
MDIO_PMA_CTRL2_1000BT=0x000c			# 1000BASE-T type
MDIO_PMA_CTRL2_100BTX=0x000e			# 100BASE-TX type
MDIO_PMA_CTRL2_10BT=0x000f			# 10BASE-T type
MDIO_PMA_CTRL2_2G5BT=0x0030			# 2.5GBASE-T type
MDIO_PMA_CTRL2_5GBT=0x0031			# 5GBASE-T type

# Duplex, half or full.
DUPLEX_HALF=0x1
DUPLEX_FULL=0x2
DUPLEX_AUTO=0x3

MDIO_AN_SPEED=0x000e
MDIO_AN_DUPLEX=0x0001


# Function: port_phy_get_port_phyad()
#    $1: port id
port_phy_get_port_mii_support(){
	local if_mode=`ssdk_sh port interfaceMode get $1 | grep "Interface Mode" | cut -d: -f2`
	local mii_mode=""

	case $if_mode in
		QSGMII)		mii_mode="c22";;
		USXGMII)	mii_mode="c45";;
		*)		mii_mode="";;
	esac

	echo "$mii_mode"

	return 0
}

# Function: port_phy_get_port_phyad()
#    $1: port id
port_phy_get_port_phyad(){
	local ifname=`eval util_port_to_interface $1`
	local phyad=""

	if [ "$ifname" != "" ];then
		phyad=`ethtool $ifname | grep PHYAD | cut -d: -f2 | sed 's/[ \t]//g'`
		echo "$phyad"
	else
		phyad=""
		echo "$phyad"
		return 1
	fi
	return 0
}

# Function: port_phy_mii_read()
#    $1: phy id
#    $2: register address
#    $3: sleep time (usec)
port_phy_mii_read(){
	local phy_id=$1
	local addr=$(printf "0x%x" $2)
	local time=$3
	local value

	value=`ssdk_sh debug phy get $phy_id $addr | grep 'Data' | cut -d':' -f2`

	if [ -n "$value" ];then
		RET_DATA=$value
	else
		return 1
	fi

	if [ -n "$time" -a "$time" != "0" ];then
		eval usleep "$time"
	fi

	echo "$RET_DATA"
	return 0
}

# Function: port_phy_mii_write()
#    $1: phy id
#    $2: register address
#    $3: value
#    $4: sleep time (usec)
port_phy_mii_write(){
	local phy_id=$1
	local addr=$(printf "0x%x" $2)
	local data=$(printf "0x%08x" $3)
	local time="$4"

	ssdk_sh debug phy set $phy_id $addr $data

	if [ -n "$time" -a "$time" != "0" ];then
		eval usleep "$time"
	fi

	return 0
}

# Function: port_phy_mii_read45()
#    $1: phy id
#    $2: device address
#    $3: register address
#    $4: sleep time (usec)
port_phy_mii_read45(){
	local phy_id=$1
	local devad=$(printf "0x%x" $(( $2 | 0x20 )))
	local reg=$3
	local time=$4
	local value

	if [ "$QCA" -ne 0 ]; then
		local addr=`printf "0x%02x%02x%04x" 0x40 $devad $reg`
		value=`ssdk_sh debug phy get $phy_id $addr | grep 'Data' | cut -d':' -f2`
	else
		echo read $phy_id $devad $reg > $PON_DRV_DIR/xge/mdio && value=`cat $PON_DRV_DIR/xge/mdio|grep data:|cut -d: -f2`
	fi

	if [ -n "$value" ];then
		RET_DATA=$value
	else
		return 1
	fi

	if [ -n "$time" -a "$time" != "0" ];then
		eval usleep "$time"
	fi

	echo "$RET_DATA"
	return 0
}

# Function: port_phy_mii_write45()
#    $1: phy id
#    $2: device address
#    $3: register address
#    $4: value
#    $5: sleep time (usec)
port_phy_mii_write45(){
	local phy_id=$1
	local devad=$(printf "0x%x" $2)
	local reg=$3
	local val=$4
	local data=$(printf "0x%08x" $(( ($val << 16) | ($reg) )))
	local time="$5"

	if [ "$QCA" -ne 0 ]; then
		local addr=`printf "0x%02x%02x%04x" 0x40 $devad $reg`
		ssdk_sh debug phy set $phy_id $addr $val
	else
		echo write $phy_id $devad $reg $val > $PON_DRV_DIR/xge/mdio
	fi

	if [ -n "$time" -a "$time" != "0" ];then
		eval usleep "$time"
	fi

	return 0
}

#############################################################################################

# Function: port_phy_getPortStateCtl()
#    $1: Port ID
port_phy_getPortStateCtl() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi
		value=`printf 0x%04x $value`

		state_ctrl=$(($(($value & $MDIO_CTRL1_LPOWER)) >> 11))
		if [ -n "$state_ctrl" -a $state_ctrl -eq 1 ]; then
			echo "0"
		else
			echo "1"
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_setPortStateCtl()
#    $1: Port ID
#    $2: port state, 0: disabled, 1: enabled
port_phy_setPortStateCtl() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local state=$2
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi
		value=`printf 0x%04x $value`

		if [ "$state" = "1" ];then
			value=$(( $value & ~ $MDIO_CTRL1_LPOWER ))
		else
			value=$(( $value | $MDIO_CTRL1_LPOWER ))
		fi
		value=`printf 0x%04x $value`

		if [ "$mode" = "c45" ];then
			port_phy_mii_write45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 $value 0
		else
			port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_getPortPhyIsolate()
#    $1: Port ID
port_phy_getPortPhyIsolate() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PHYXS $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			value=$(($value & $MDIO_PHYXS_CTRL1_LOOPBACK))
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			value=$(($value & $BMCR_ISOLATE))
		fi

		if [ -n "$value" -a $value -eq 0 ]; then
			echo "0"
		else
			echo "1"
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_setPortPhyIsolate()
#    $1: Port ID
#    $2: port phy isolate state, 0: disabled, 1: enabled
port_phy_setPortPhyIsolate() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local state=$2
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PHYXS $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			if [ "$state" = "0" ];then
				value=$(( $value & ~ $MDIO_PHYXS_CTRL1_LOOPBACK ))
			else
				value=$(( $value | $MDIO_PHYXS_CTRL1_LOOPBACK ))
			fi

			value=`printf 0x%04x $value`

			port_phy_mii_write45 $phyad $MDIO_MMD_PHYXS $MDIO_CTRL1 $value 0
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			if [ "$state" = "0" ];then
				value=$(( $value & ~ $BMCR_ISOLATE ))
			else
				value=$(( $value | $BMCR_ISOLATE ))
			fi

			value=`printf 0x%04x $value`

			port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_getPortPhyLB()
#    $1: Port ID
port_phy_getPortPhyLB() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`
			lb_ctrl=$(($value & $MDIO_PMA_CTRL1_LOOPBACK))
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`
			lb_ctrl=$(($value & $BMCR_LOOPBACK))
		fi

		if [ -n "$lb_ctrl" -a $lb_ctrl -eq 0 ]; then
			echo "0"
		else
			echo "1"
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_setPortPhyLB()
#    $1: Port ID
#    $2: port phy loopback state, 0: disabled, 1: enabled
port_phy_setPortPhyLB() {
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local state=$2
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			if [ "$state" = "0" ];then
				value=$(( $value & ~ $MDIO_PMA_CTRL1_LOOPBACK ))
			else
				value=$(( $value | $MDIO_PMA_CTRL1_LOOPBACK ))
			fi

			value=`printf 0x%04x $value`
			port_phy_mii_write45 $phyad $MDIO_MMD_PMAPMD $MDIO_CTRL1 $value 0
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
			value=`printf 0x%04x $value`

			if [ "$state" = "0" ];then
				value=$(( $value & ~ $BMCR_LOOPBACK ))
			else
				value=$(( $value | $BMCR_LOOPBACK ))
			fi

			value=`printf 0x%04x $value`
			port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_getPortAutoNegoMode()
#    $1: Port ID
port_phy_getPortAutoNegoMode(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi
		value=`printf 0x%04x $value`

		aneg=$(($value & $MDIO_AN_CTRL1_ENABLE))
		if [ $aneg -ne 0 ]; then
			echo "Enabled"
		else
			echo "Disabled"
		fi
	else
		echo "Unknown"
		return 1
	fi

	return 0
}

# Function: port_ext_setPortAutoNegoMode()
#    $1: Port ID
port_phy_setPortAutoNegoMode(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local state=$2
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi

		value=`printf 0x%04x $value`

		if [ "$state" = "0" ];then
			value=$(( $value & ~ $MDIO_AN_CTRL1_ENABLE ))
		else
			value=$(( $value | $MDIO_AN_CTRL1_ENABLE ))
		fi

		value=`printf 0x%04x $value`

		if [ "$mode" = "c45" ];then
			eval port_phy_mii_write45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 $value 0
		else
			eval port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi

	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_phy_getPortAnegDone()
#    $1: Port ID
port_phy_getPortAnegDone(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_STAT1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_STAT1 0`
		fi

		value=`printf 0x%04x $value`

		value=$(( $value & $MDIO_AN_STAT1_COMPLETE ))
		if [ -n "$value" -a $value -eq 0 ]; then
			echo "0"
		else
			echo "1"
		fi
	else
		echo "Port $port_id get Auto-Negotiation Done fail."
		return 1
	fi
	return 0
}

# Function: port_phy_setPortAnegRestart()
#    $1: Port ID
port_phy_setPortAnegRestart(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi

		value=`printf 0x%04x $value`

		value=$(( $value | $MDIO_AN_CTRL1_RESTART ))

		value=`printf 0x%04x $value`

		if [ "$mode" = "c45" ];then
			port_phy_mii_write45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 $value 0
		else
			port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi
	else
		echo "Port $port_id restart Auto-Negotiation fail."
		return 1
	fi
	return 0
}

# Function: port_phy_setPortAnegState()
#    $1: Port ID
#    $2: port auto-negotiation state, 0: disabled, 1: enabled
#    $3: restart auto-negotiation, 1: restart auto-nego
port_phy_setPortAnegState(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local state=$2
	local restart=$3

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi

		value=`printf 0x%04x $value`

		if [ "$state" = "0" ];then
			value=$(( $value & ~ $MDIO_AN_CTRL1_ENABLE ))
		else
			value=$(( $value | $MDIO_AN_CTRL1_ENABLE ))
		fi

		if [ "$restart" = "1" ];then
			value=$(( $value | $MDIO_AN_CTRL1_RESTART ))
		fi

		value=`printf 0x%04x $value`

		if [ "$mode" = "c45" ];then
			port_phy_mii_write45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 $value 0
		else
			port_phy_mii_write $phyad $MDIO_CTRL1 $value 0
		fi
	else
		echo "Unknown"
		return 1
	fi
	return 0
}

# Function: port_ext_getPortAnegState()
#    $1: Port ID
port_ext_getPortAnegState(){
	local port_id=$1
	local mode=`eval port_phy_get_port_mii_support $port_id`
	local phyad=`eval port_phy_get_port_phyad $port_id`
	local value

	if [ "$mode" != "" -a "$?" = "0" ];then
		if [ "$mode" = "c45" ];then
			value=`eval port_phy_mii_read45 $phyad $MDIO_MMD_AN $MDIO_CTRL1 0`
		else
			value=`eval port_phy_mii_read $phyad $MDIO_CTRL1 0`
		fi

		value=`printf 0x%04x $value`

		aneg=$(($value & $MDIO_AN_CTRL1_ENABLE))
		if [ -n "aneg" -a $aneg -ne 0 ]; then
			echo "Enabled"
		else
			echo "Disabled"
		fi
	else
		echo "Unknown"
		return 1
	fi

	return 0
}
