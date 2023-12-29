#!/bin/sh
PON_DRV_DIR="/proc/trex"
MCU_MDIO_ADDR=5
MCU_MDIO_DEV=0
MCU_MDIO_RETRY=10
MCU_MDIO_USE_C45=0
MCU_MDIO_C22_DATA=0
MCU_MDIO_C22_ACT=1
RTK_I2C=0
QCA_I2C=1
DEBUG=0

act_previous=""

i2c_init () {
	if [ $QCA_I2C -ne 0 ]; then
		i2cdetect -r -y 0 > /dev/null
	elif [ $RTK_I2C -ne 0 ]; then
		diag i2c set port 0 dev 0x71 reg 0x00 data 0x04 > /dev/null
	else
		if [ $MCU_MDIO_USE_C45 -eq 0 ]; then
			mask=$((1<<$MCU_MDIO_ADDR))
		else
			mask=$((0<<$MCU_MDIO_ADDR))
		fi
		echo c22_portmask $mask > $PON_DRV_DIR/xge/mdio
		echo clk_sel 0 1 > $PON_DRV_DIR/xge/mdio
	fi

}

i2c_read () {
	if [ $QCA_I2C -ne 0 ]; then
		ret=`i2cget -y 0 $1 $2`
		[ ! -z $ret ] && return $(($ret&0xFF)) || return 255
	elif [ $RTK_I2C -ne 0 ]; then
		ret=`diag i2c get port 0 dev $1 reg $2 | grep data | cut -d':' -f4 | tr -d ' '`
		[ ! -z $ret ] && return $(($ret&0xFF)) || return 255
	else
		if [ $MCU_MDIO_USE_C45 -eq 0 ]; then
			local act=`printf "0x%04X" $(($(($1<<1))|0x01))`
			[ "$act" != "$act_previous" ] && echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_ACT $act > $PON_DRV_DIR/xge/mdio
			act_previous=$act
			for r in $(seq 0 $MCU_MDIO_RETRY); do
				reg=`printf "0x%02X%02X" $2 0x00`
				echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_DATA $reg > $PON_DRV_DIR/xge/mdio
				echo read $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_DATA > $PON_DRV_DIR/xge/mdio
				data=`cat $PON_DRV_DIR/xge/mdio|grep data:|cut -d: -f2`
				ret=$(($(($data>>8))&0xFF))
				if [ $(($ret&0x80)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: MCU doesn't exist: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x08)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: I2C has no ack: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x40)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: MCU is busy: ret=$ret" > /dev/console
					continue
				elif [ $(($ret&0xFF)) -eq 0 ]; then
					#[ $DEBUG -ne 0 ] && echo "I2C_READ: No error: ret=$ret" > /dev/console
					break
				else
					[ $DEBUG -ne 0 ] && echo "I2C_READ: Unknown error: ret=$ret" > /dev/console
					continue
				fi
			done
			[ $ret -eq 0 ] && return $(($data&0xFF)) || return 255
		else
			for r in $(seq 0 $MCU_MDIO_RETRY); do
				reg=`printf "0x%02X%02X" $1 $2`
				echo read $MCU_MDIO_ADDR $MCU_MDIO_DEV $reg > $PON_DRV_DIR/xge/mdio
				data=`cat $PON_DRV_DIR/xge/mdio|grep data:|cut -d: -f2`
				ret=$(($(($data>>8))&0xFF))
				if [ $(($ret&0x80)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: MCU doesn't exist: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x08)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: I2C has no ack: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x40)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_READ: MCU is busy: ret=$ret" > /dev/console
					continue
				elif [ $(($ret&0xFF)) -eq 0 ]; then
					#[ $DEBUG -ne 0 ] && echo "I2C_READ: No error: ret=$ret" > /dev/console
					break
				else
					[ $DEBUG -ne 0 ] && echo "I2C_READ: Unknown error: ret=$ret" > /dev/console
					continue
				fi
			done
			[ $ret -eq 0 ] && return $(($data&0xFF)) || return 255
		fi
	fi
}

i2c_write () {
	if [ $QCA_I2C -ne 0 ]; then
		usleep 1000
		i2cset -y 0 $1 $2 $3 > /dev/null
	elif [ $RTK_I2C -ne 0 ]; then
		diag i2c set port 0 dev $1 reg $2 data $3 > /dev/null
	else
		if [ $MCU_MDIO_USE_C45 -eq 0 ]; then
			local act=`printf "0x%04X" $(($(($1<<1))|0x00))`
			[ "$act" != "$act_previous" ] && echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_ACT $act > $PON_DRV_DIR/xge/mdio
			act_previous=$act
			for r in $(seq 0 $MCU_MDIO_RETRY); do
				reg=`printf "0x%02X%02X" $2 $3`
				echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_DATA $reg > $PON_DRV_DIR/xge/mdio
				echo read $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_DATA > $PON_DRV_DIR/xge/mdio
				data=`cat $PON_DRV_DIR/xge/mdio|grep data:|cut -d: -f2`
				ret=$(($(($data>>8))&0xFF))
				if [ $(($ret&0x80)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: MCU doesn't exist: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x08)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: I2C has no ack: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x40)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: MCU is busy: ret=$ret" > /dev/console
					continue
				elif [ $(($ret&0xFF)) -eq 0 ]; then
					#[ $DEBUG -ne 0 ] && echo "I2C_WRITE: No error: ret=$ret" > /dev/console
					break
				else
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: Unknown error: ret=$ret" > /dev/console
					continue
				fi
			done
		else
			for r in $(seq 0 $MCU_MDIO_RETRY); do
				reg=`printf "0x%02X%02X" $1 $2`
				echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $reg $3 > $PON_DRV_DIR/xge/mdio
				echo read $MCU_MDIO_ADDR $MCU_MDIO_DEV $reg > $PON_DRV_DIR/xge/mdio
				data=`cat $PON_DRV_DIR/xge/mdio|grep data:|cut -d: -f2`
				ret=$(($(($data>>8))&0xFF))
				if [ $(($ret&0x80)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: MCU doesn't exist: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x08)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: I2C has no ack: ret=$ret" > /dev/console
					return 255
				elif [ $(($ret&0x40)) -ne 0 ]; then
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: MCU is busy: ret=$ret" > /dev/console
					continue
				elif [ $(($ret&0xFF)) -eq 0 ]; then
					#[ $DEBUG -ne 0 ] && echo "I2C_WRITE: No error: ret=$ret" > /dev/console
					break
				else
					[ $DEBUG -ne 0 ] && echo "I2C_WRITE: Unknown error: ret=$ret" > /dev/console
					continue
				fi
			done
		fi
	fi
}

i2c_dump () {
	if [ $QCA_I2C -ne 0 ]; then
		[ -z $2 ] && return 0
		printf "i2cset -y 0 0x%02X 0x%02X 0x%02X\n" $1 $2 $3
	elif [ $RTK_I2C -ne 0 ]; then
		[ -z $2 ] && return 0
		printf "diag i2c set port 0 dev 0x%02X reg 0x%02X data 0x%02X\n" $1 $2 $3
	else
		if [ $MCU_MDIO_USE_C45 -eq 0 ]; then
			if [ -z $2 ]; then
				local act=`printf "0x%04X" $(($(($1<<1))|0x00))`
				printf "echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_ACT 0x%04X > $PON_DRV_DIR/xge/mdio\n" $act
			else
				printf "echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV $MCU_MDIO_C22_DATA 0x%02X%02X > $PON_DRV_DIR/xge/mdio\n" $2 $3
			fi
		else
			[ -z $2 ] && return 0
			printf "echo write $MCU_MDIO_ADDR $MCU_MDIO_DEV 0x%02X%02X 0x%04X > $PON_DRV_DIR/xge/mdio\n" $1 $2 $3
		fi
	fi
}

i2c_raw () {
	printf "0x%02X 0x%02X 0x%02X\n" $1 $2 $3
}

# the bosa_init() & bosa_report_cmd() should be customized for different bosa implementation
bosa_init () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Write default threshold settings if temperature msb is default value 0xFF (255)
	i2c_read $dev 0x00 ; thr=$?
	if [ $thr -eq 255 ]; then
		# Default temperature alarm thresholds (-40~80 C)
		i2c_write $dev 0x00 0x50
		i2c_write $dev 0x01 0x00
		i2c_write $dev 0x02 0xD8
		i2c_write $dev 0x03 0x00
		# Default temperature warning thresholds (-35~75 C)
		i2c_write $dev 0x04 0x4B
		i2c_write $dev 0x05 0x00
		i2c_write $dev 0x06 0xDD
		i2c_write $dev 0x07 0x00
		# Default vcc alarm thresholds (3.0~3.6 V)
		i2c_write $dev 0x08 0x8C
		i2c_write $dev 0x09 0xA0
		i2c_write $dev 0x0A 0x75
		i2c_write $dev 0x0B 0x30
		# Default vcc warning thresholds (3.1~3.5 V)
		i2c_write $dev 0x0C 0x88
		i2c_write $dev 0x0D 0xB8
		i2c_write $dev 0x0E 0x79
		i2c_write $dev 0x0F 0x18
		# Default bias alarm thresholds (1~50 mA)
		i2c_write $dev 0x10 0x61
		i2c_write $dev 0x11 0xA8
		i2c_write $dev 0x12 0x01
		i2c_write $dev 0x13 0xF4
		# Default bias warning thresholds (2.5~45 mA)
		i2c_write $dev 0x14 0x57
		i2c_write $dev 0x15 0xE4
		i2c_write $dev 0x16 0x04
		i2c_write $dev 0x17 0xE2
		# Default tx alarm thresholds (3~8 dBm)
		i2c_write $dev 0x18 0xF6
		i2c_write $dev 0x19 0x77
		i2c_write $dev 0x1A 0x4D
		i2c_write $dev 0x1B 0xF0
		# Default tx warning thresholds (4~7.5 dBm)
		i2c_write $dev 0x1C 0xDB
		i2c_write $dev 0x1D 0xAA
		i2c_write $dev 0x1E 0x62
		i2c_write $dev 0x1F 0x1E
		# Default rx alarm thresholds (-7~-30 dBm)
		i2c_write $dev 0x20 0x07
		i2c_write $dev 0x21 0xCB
		i2c_write $dev 0x22 0x00
		i2c_write $dev 0x23 0x0A
		# Default rx warning thresholds (-8~-28.86 dBm)
		i2c_write $dev 0x24 0x06
		i2c_write $dev 0x25 0x31
		i2c_write $dev 0x26 0x00
		i2c_write $dev 0x27 0x0D
		# Default aux alarm thresholds (3.0~3.6 V)
		i2c_write $dev 0x28 0x8C
		i2c_write $dev 0x29 0xA0
		i2c_write $dev 0x2A 0x75
		i2c_write $dev 0x2B 0x30
		# Default aux warning thresholds (3.1~3.5 V)
		i2c_write $dev 0x2C 0x88
		i2c_write $dev 0x2D 0xB8
		i2c_write $dev 0x2E 0x79
		i2c_write $dev 0x2F 0x18
	fi

	# Switch to table 2
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data|0x22))
	# Write default calibration settings if tx power slope is default value 0xFF (255)
	i2c_read $dev 0x50 ; txp=$?
	if [ $txp -eq 255 ]; then
		# Default values from datasheet
		for i in $(seq 68 94); do
			i2c_write $dev $i 0x00
		done
		i2c_write $dev 0x45 0x80
		i2c_write $dev 0x58 0x01
		# Default temperature
		i2c_write $dev 0x55 0x1F
		i2c_write $dev 0x56 0xDC
		i2c_write $dev 0x57 0x70
		# Default vcc-r
		#i2c_write $dev 0x5A 0x00
		# Default vcc-t
		#i2c_write $dev 0x4C 0x00
		# Default bias
		#i2c_write $dev 0x44 0x00
		# Default tx
		i2c_write $dev 0x50 0x72
		# Default rx
		#i2c_write $dev 0x48 0x00
		#i2c_write $dev 0x54 0x00
		#i2c_write $dev 0x5C 0x00
	fi
	# Calculate and set ddm_checksum
	csum=0
	for i in $(seq 0 94); do
		i2c_read $dev $i ; data=$?
		csum=$(($(($data+$csum))&0xFF))
	done
	i2c_write $dev 0x5F $csum

	# Switch to table 2
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data&0xDF))
	# Write default control settings if checksum is default value 0x55 (85)
	i2c_read $dev 0x80 ; csum=$?
	if [ $csum -eq 85 ]; then
		# Intialize procedure
		# 1	Write password
		# 2	Reset
		# 3	Write password again after reset
		# 4	Terminate the EEPROM controller
		# 5	Set Table 2 registers
		# 6	Set Table 4 0x9B[0]=1

		# Enter MACOM password for Table 04h access
		i2c_write $dev 0x7F 0x00
		i2c_write $dev 0x7B 0x53
		i2c_write $dev 0x7C 0x60
		i2c_write $dev 0x7D 0x67
		i2c_write $dev 0x7E 0x73

		# Reset
		i2c_write $dev 0x7F 0x04
		i2c_write $dev 0x9D 0x03

		# Enter MACOM password for Table 04h access
		i2c_write $dev1 0x7F 0x00
		i2c_write $dev1 0x7B 0x53
		i2c_write $dev1 0x7C 0x60
		i2c_write $dev1 0x7D 0x67
		i2c_write $dev1 0x7E 0x73

		# Terminate EEPROM controller
		#i2c_write $dev1 0x7F 0x04
		#i2c_write $dev1 0x81 0x20

		# Set Table 2 registers
		i2c_write $dev1 0x7F 0x02
		i2c_write $dev1 0x80 0x03
		#i2c_write $dev1 0x81 0x32 # cal
		i2c_write $dev1 0x81 0x12
		i2c_write $dev1 0x82 0x00
		i2c_write $dev1 0x83 0x00
		i2c_write $dev1 0x84 0x20
		i2c_write $dev1 0x85 0x00
		#i2c_write $dev1 0x86 0x1C # rx
		i2c_write $dev1 0x86 0x18
		i2c_write $dev1 0x87 0x00
		i2c_write $dev1 0x88 0x50
		i2c_write $dev1 0x89 0x20
		i2c_write $dev1 0x8A 0x00
		i2c_write $dev1 0x8B 0x01
		i2c_write $dev1 0x8C 0x01
		i2c_write $dev1 0x8D 0x90
		i2c_write $dev1 0x8E 0x10
		i2c_write $dev1 0x8F 0x00
		i2c_write $dev1 0x90 0x00
		i2c_write $dev1 0x91 0x03
		i2c_write $dev1 0x92 0x02
		i2c_write $dev1 0x93 0x00
		i2c_write $dev1 0x94 0x1A
		i2c_write $dev1 0x95 0xAA
		i2c_write $dev1 0x96 0x06
		#i2c_write $dev1 0x97 0x03 #rx
		i2c_write $dev1 0x97 0x06
		i2c_write $dev1 0x98 0xFF
		i2c_write $dev1 0x99 0xC2
		# BEN low actived; Single-ended CMOS BEN selected
		i2c_write $dev1 0x9A 0x2A
		# Internal signal enabled
		#i2c_write $dev1 0x9B 0x01
		i2c_write $dev1 0x9B 0x00
		i2c_write $dev1 0x9C 0x0C
		#i2c_write $dev1 0x9D 0x58 # bias
		i2c_write $dev1 0x9D 0x50
		i2c_write $dev1 0x9E 0x02
		i2c_write $dev1 0x9F 0x40
		i2c_write $dev1 0xA0 0x08
		i2c_write $dev1 0xA1 0x01
		i2c_write $dev1 0xA2 0x01
		#i2c_write $dev1 0xA3 0x70 # nok for xgpon
		i2c_write $dev1 0xA3 0x30
		i2c_write $dev1 0xA4 0x00
		i2c_write $dev1 0xA5 0x60
		i2c_write $dev1 0xA6 0x0A
		i2c_write $dev1 0xA7 0x6D
		# Pout target
		i2c_write $dev1 0xA8 0x60
		i2c_write $dev1 0xA9 0x20
		i2c_write $dev1 0xAA 0x18
		# Wait states
		i2c_write $dev1 0xAB 0x31
		i2c_write $dev1 0xAC 0x30
		i2c_write $dev1 0xAD 0x11
		# DCL calibration needed
		i2c_write $dev1 0xAE 0x5D
		i2c_write $dev1 0xAF 0x50
		i2c_write $dev1 0xB0 0x00
		i2c_write $dev1 0xB1 0xB9
		i2c_write $dev1 0xB2 0x00
		# DCL calibration needed, need to be devided by 2
		i2c_write $dev1 0xB3 0x40
		# Ib and Imod
		i2c_write $dev1 0xB4 0x51
		i2c_write $dev1 0xB5 0x4B
		i2c_write $dev1 0xB6 0x26
		i2c_write $dev1 0xB7 0x3A
		i2c_write $dev1 0xB8 0x68
		i2c_write $dev1 0xB9 0x7F
		i2c_write $dev1 0xBA 0x7F
		i2c_write $dev1 0xBB 0x54
		i2c_write $dev1 0xBC 0xAA
		i2c_write $dev1 0xBD 0x22
		i2c_write $dev1 0xBE 0x00
		i2c_write $dev1 0xBF 0x60
		i2c_write $dev1 0xC0 0x27
		i2c_write $dev1 0xC1 0x07
		i2c_write $dev1 0xC2 0x00
		i2c_write $dev1 0xC3 0x00
		i2c_write $dev1 0xC4 0x00
		i2c_write $dev1 0xC5 0x00
		i2c_write $dev1 0xC6 0xFF
		i2c_write $dev1 0xC7 0xFF
		i2c_write $dev1 0xC8 0x01
		i2c_write $dev1 0xC9 0x00
		i2c_write $dev1 0xCA 0x10
		#i2c_write $dev1 0xCA 0x11 # temperature
		i2c_write $dev1 0xCB 0x00
		i2c_write $dev1 0xCC 0x50
		i2c_write $dev1 0xCD 0x40
		i2c_write $dev1 0xCE 0x7F
		i2c_write $dev1 0xE0 0x01

		# Ok to send 1st data to DACs
		i2c_write $dev1 0x7F 0x04
		i2c_write $dev1 0x9B 0x01

		# Calculate and set checksum
		i2c_write $dev1 0x7F 0x02
		csum=0
		for i in $(seq 129 164); do
			i2c_read $dev1 $i ; data=$?
			csum=$(($(($data+$csum))&0xFF))
		done
		[ $csum -le 152 ] && csum=$(($((152-$csum))&0xFF)) || csum=$(($((153+$(($csum^255))))&0xFF))
		i2c_write $dev1 0x80 $csum

		# Save to EEPROM
		i2c_write $dev1 0x7F 0x04
		i2c_write $dev1 0x80 0x02
	fi

	#echo "bosa init done"
	return 0
}

bosa_init2 () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Switch to table 2
	i2c_write $dev 0x7F 0x02

	# Write default control settings if checksum is default value 0x55 (85)
	i2c_read $dev 0x80 ; csum=$?
	if [ $csum -eq 85 ]; then
		# Intialize procedure
		# 1	Write password
		# 2	Reset
		# 3	Write password again after reset
		# 4	Terminate the EEPROM controller
		# 5	Set Table 2 registers
		# 6	Set Table 4 0x9B[0]=1

		# Enter MACOM password for Table 04h access
		i2c_write $dev 0x7F 0x00
		i2c_write $dev 0x7B 0x53
		i2c_write $dev 0x7C 0x60
		i2c_write $dev 0x7D 0x67
		i2c_write $dev 0x7E 0x73

		# Reset
		i2c_write $dev 0x7F 0x04
		i2c_write $dev 0x9D 0x03

		# Enter MACOM password for Table 04h access
		i2c_write $dev1 0x7F 0x00
		i2c_write $dev1 0x7B 0x53
		i2c_write $dev1 0x7C 0x60
		i2c_write $dev1 0x7D 0x67
		i2c_write $dev1 0x7E 0x73

		# Terminate EEPROM controller
		#i2c_write $dev1 0x7F 0x04
		#i2c_write $dev1 0x81 0x20

		# Set Table 2 registers
		i2c_write $dev1 0x7F 0x02
		# diag_mode=2
		i2c_write $dev1 0x81 0x12
		# soft_ratesel=1
		i2c_write $dev1 0x84 0x20
		# apd_cntl_en=1
		i2c_write $dev1 0x97 0x07
		# ben_force=0, polflip_ldd_ben=1
		i2c_write $dev1 0x9A 0x2A
		# tx_mode=2
		i2c_write $dev1 0xA6 0x0A
		# pavg_t=400uA
		i2c_write $dev1 0xA8 0x60
		# im0=5, ib0=1
		i2c_write $dev1 0xB4 0x51
		# ib0=75 (ib=331)
		i2c_write $dev1 0xB5 0x4B
		# im0=138 (im=1318)
		i2c_write $dev1 0xB6 0x26
		# ext_uc_control=1
		i2c_write $dev1 0xC8 0x01
		# dwnld_done=1
		i2c_write $dev1 0xE0 0x01

		# Ok to send 1st data to DACs
		i2c_write $dev1 0x7F 0x04
		i2c_write $dev1 0x9B 0x01

		# Calculate and set checksum
		i2c_write $dev1 0x7F 0x02
		csum=0
		for i in $(seq 129 164); do
			i2c_read $dev1 $i ; data=$?
			csum=$(($(($data+$csum))&0xFF))
		done
		[ $csum -le 152 ] && csum=$(($((152-$csum))&0xFF)) || csum=$(($((153+$(($csum^255))))&0xFF))
		i2c_write $dev1 0x80 $csum

		# Save to EEPROM
		i2c_write $dev1 0x7F 0x04
		i2c_write $dev1 0x80 0x02
	fi

	#echo "bosa init done"
	return 0
}

bosa_reset () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit
	
	if [ "$dev" = "0x4F" ]; then
		# Enter MACOM password for Table 04h access
		echo "Reset MACOM M02180 laser driver" > /dev/console
		i2c_write $dev 0x7F 0x00
		i2c_write $dev 0x7B 0x53
		i2c_write $dev 0x7C 0x60
		i2c_write $dev 0x7D 0x67
		i2c_write $dev 0x7E 0x73

		# Initiate soft_reset
		i2c_write $dev 0x7F 0x04
		i2c_write $dev 0x9D 0x02
		
		#AL06 laser driver workaround:
                sleep 1
                echo "Workaround MACOM M02180 laser driver" > /dev/console
        	i2c_write $dev 0x7F 0x02
        	i2c_write $dev 0x9A 0x3A
        	i2c_write $dev 0x9A 0x2A
	fi

	if [ "$dev" = "0x51" ]; then
		echo "Reset Semtech GN28L98 laser driver" > /dev/console
		i2c_write $dev 0x7B 0x5D
		i2c_write $dev 0x7C 0x2C
		i2c_write $dev 0x7D 0x6A
		i2c_write $dev 0x7E 0xC9
		i2c_write $dev 0x7F 0x8B
	fi
}

bosa_report_raw () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Get DDMI values
	i2c_read $dev 0x60 ; degree_msb=$?
	i2c_read $dev 0x61 ; degree_lsb=$?
	i2c_read $dev 0x62 ; vcc_msb=$?
	i2c_read $dev 0x63 ; vcc_lsb=$?
	i2c_read $dev 0x64 ; bias_msb=$?
	i2c_read $dev 0x65 ; bias_lsb=$?
	i2c_read $dev 0x66 ; tx_msb=$?
	i2c_read $dev 0x67 ; tx_lsb=$?
	i2c_read $dev 0x68 ; rx_msb=$?
	i2c_read $dev 0x69 ; rx_lsb=$?

	# Calculate DDMI values
	degree=$(($(($degree_msb<<8))|$degree_lsb))
	vcc=$(($(($vcc_msb<<8))|$vcc_lsb))
	bias=$(($(($bias_msb<<8))|$bias_lsb))
	tx=$(($(($tx_msb<<8))|$tx_lsb))
	rx=$(($(($rx_msb<<8))|$rx_lsb))

	# Calculate DDMI integter and fraction
	degree_i=$(($degree/256))
	degree_f=$(($(($(($degree-$(($degree_i*256))))*100))/256))
	vcc_i=$(($vcc/10000))
	vcc_f=$(($vcc-$(($vcc_i*10000))))
	bias_i=$(($bias/500))
	bias_f=$(($(($bias-$(($bias_i*500))))*2))
	tx_i=$(($tx/10))
	tx_f=$(($tx-$(($tx_i*10))))
	rx_i=$(($rx/10))
	rx_f=$(($rx-$(($rx_i*10))))

	# print the cmd that can be used to print 5 floats, including degree(C), vcc(V), bias current(mA), tx power(uw), rx power(uw)
	echo "$degree_i.$degree_f $vcc_i.$vcc_f $bias_i.$bias_f $tx_i.$tx_f $rx_i.$rx_f"
}

bosa_report_cmd () {
	# print the cmd that can be used to print 5 floats, including degree(C), vcc(V), bias current(mA), tx power(uw), rx power(uw)
	[ -f /etc/init.d/bosa_report.sh ] && echo "/etc/init.d/bosa_report.sh" || echo "/etc/init.d/bosa.sh report_raw"
}

bosa_report () {
	if [ -f `bosa_report_cmd` ]; then
		cmd=`bosa_report_cmd`
		set -- `$cmd` ""
	else
		cmd=`bosa_report_raw`
		set -- $cmd ""
	fi
	echo "degree = $1 C"
	echo "vcc = $2 V"
	echo "bias = $3 mA"
	echo "tx = $4 uW"
	echo "rx = $5 uW"
}

bosa_rogue_check () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Set rogue_dis=0
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0xA0 ; data=$?
	rogue_dis=$(($data&0x1))
	[ "$rogue_dis" = "0x01" ] && i2c_write $dev 0xA0 $(($rogue_dis|0x0))

	# Enter MACOM password for Table 04h access
	i2c_write $dev 0x7F 0x00
	i2c_write $dev 0x7B 0x53
	i2c_write $dev 0x7C 0x60
	i2c_write $dev 0x7D 0x67
	i2c_write $dev 0x7E 0x73

	# Check fault
	i2c_write $dev 0x7F 0x04
	i2c_read $dev 0xA8 ; data=$?
	rogue=$(($data&0x1))
	[ "$rogue" = "0x01" ] && echo 1 || echo 0
}

bosa_tx_enable () {
	#echo "bosa tx enable"
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Set soft_dis=0
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0x99 ; data=$?
	i2c_write $dev 0x99 $(($data|0xFB))
	i2c_write $dev 0x81 0x12

	# Set ben_force=1
	#i2c_write $dev 0x7F 0x02
	#i2c_read $dev 0x1A ; data=$?
	#i2c_write $dev 0x1A $(($data|0x40))

	return 0
}

bosa_tx_disable () {
	#echo "bosa tx disable"
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Set soft_dis=1
	i2c_write $dev 0x7F 0x02
	i2c_write $dev 0x81 0x10
	i2c_read $dev 0x99 ; data=$?
	i2c_write $dev 0x99 $(($data|0x04))

	# Set ben_force=0
	#i2c_write $dev 0x7F 0x02
	#i2c_read $dev 0x1A ; data=$?
	#i2c_write $dev 0x1A $(($data|0xBF))

	return 0
}

bosa_save () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Calculate and set checksum
	i2c_write $dev 0x7F 0x02
	csum=0
	for i in $(seq 129 164); do
		i2c_read $dev $i ; data=$?
		csum=$(($(($data+$csum))&0xFF))
	done
	[ $csum -le 152 ] && csum=$(($((152-$csum))&0xFF)) || csum=$(($((153+$(($csum^255))))&0xFF))
	i2c_write $dev 0x80 $csum

	# Enter MACOM password for Table 04h access
	i2c_write $dev 0x7F 0x00
	i2c_write $dev 0x7B 0x53
	i2c_write $dev 0x7C 0x60
	i2c_write $dev 0x7D 0x67
	i2c_write $dev 0x7E 0x73

	# Save to EEPROM
	i2c_write $dev 0x7F 0x04
	i2c_write $dev 0x80 0x02
}

bosa_dump () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Dump EEPROM
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data|0x20))
	i2c_dump $dev
	for i in $(seq 0 95) $(seq 128 206) 224; do
		i2c_read $dev $i ; data=$?
		i2c_dump $dev $i $data
	done
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data&0xDF))
}

bosa_raw () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Dump EEPROM
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data|0x20))
	for i in $(seq 0 206) 224; do
		i2c_read $dev $i ; data=$?
		i2c_raw $dev $i $data
	done
	i2c_read $dev 0x81 ; data=$?
	i2c_write $dev 0x81 $(($data&0xDF))
}

bosa_default () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Enter MACOM password for Table 04h access
	i2c_write $dev 0x7F 0x00
	i2c_write $dev 0x7B 0x53
	i2c_write $dev 0x7C 0x60
	i2c_write $dev 0x7D 0x67
	i2c_write $dev 0x7E 0x73

	# Initiate soft_reset
	i2c_write $dev 0x7F 0x04
	i2c_write $dev 0x9D 0x03
}

bosa_sfp () {
	local addr=40
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Check device address
	i2c_write $dev 0x7F 0x02
	i2c_read $dev 0xC0 ; data=$?
	if [ $data -ne $addr ]; then
		# Change device address to standard
		i2c_write $dev 0xC0 $addr
		dev=$(($(($addr*2))+1))

		# Calculate and set checksum
		i2c_write $dev 0x7F 0x02
		csum=0
		for i in $(seq 129 164); do
			i2c_read $dev $i ; data=$?
			csum=$(($(($data+$csum))&0xFF))
		done
		[ $csum -le 152 ] && csum=$(($((152-$csum))&0xFF)) || csum=$(($((153+$(($csum^255))))&0xFF))
		i2c_write $dev 0x80 $csum

		# Enter MACOM password for Table 04h access
		i2c_write $dev 0x7F 0x00
		i2c_write $dev 0x7B 0x53
		i2c_write $dev 0x7C 0x60
		i2c_write $dev 0x7D 0x67
		i2c_write $dev 0x7E 0x73

		# Save to EEPROM
		i2c_write $dev 0x7F 0x04
		i2c_write $dev 0x80 0x02
	fi

	# Write default threshold settings if sfp is default value 0xFF (255)
	dev=$(($addr*2))
	i2c_read $dev 0x00 ; sfp=$?
	if [ $sfp -eq 255 ]; then
		# Identifier
		i2c_write $dev 0x00 0x03
		# Ext. Identifier
		i2c_write $dev 0x01 0x04
		# Connector
		i2c_write $dev 0x02 0x01
		# Transceiver
		i2c_write $dev 0x03 0x00
		i2c_write $dev 0x04 0x00
		i2c_write $dev 0x05 0x00
		i2c_write $dev 0x06 0x00
		i2c_write $dev 0x07 0x00
		i2c_write $dev 0x08 0x00
		i2c_write $dev 0x09 0x00
		i2c_write $dev 0x0A 0x00
		# Encoding
		i2c_write $dev 0x0B 0x06
		# BR, Nominal
		i2c_write $dev 0x0C 0x67
		# Rate Identifier
		i2c_write $dev 0x0D 0x00
		# Length(SMF,km)
		i2c_write $dev 0x0E 0x14
		# Length (SMF)
		i2c_write $dev 0x0F 0xC8
		# Length (50um)
		i2c_write $dev 0x10 0x00
		# Length (62.5um)
		i2c_write $dev 0x11 0x00
		# Length (OM4 or copper cable)
		i2c_write $dev 0x12 0x00
		# Length (OM3)
		i2c_write $dev 0x13 0x00
		# Vendor name (OptiCore Tech.  )
		i2c_write $dev 0x14 0x4F
		i2c_write $dev 0x15 0x70
		i2c_write $dev 0x16 0x74
		i2c_write $dev 0x17 0x69
		i2c_write $dev 0x18 0x43
		i2c_write $dev 0x19 0x6F
		i2c_write $dev 0x1A 0x72
		i2c_write $dev 0x1B 0x65
		i2c_write $dev 0x1C 0x20
		i2c_write $dev 0x1D 0x54
		i2c_write $dev 0x1E 0x65
		i2c_write $dev 0x1F 0x63
		i2c_write $dev 0x20 0x68
		i2c_write $dev 0x21 0x2E
		i2c_write $dev 0x22 0x20
		i2c_write $dev 0x23 0x20
		# Transceiver
		i2c_write $dev 0x24 0x00
		# Vendor OUI
		i2c_write $dev 0x25 0x00
		i2c_write $dev 0x26 0x00
		i2c_write $dev 0x27 0x00
		# Vendor PN (TREX1001 PON MAC)
		i2c_write $dev 0x28 0x54
		i2c_write $dev 0x29 0x52
		i2c_write $dev 0x2A 0x45
		i2c_write $dev 0x2B 0x58
		i2c_write $dev 0x2C 0x31
		i2c_write $dev 0x2D 0x30
		i2c_write $dev 0x2E 0x30
		i2c_write $dev 0x2F 0x31
		i2c_write $dev 0x30 0x20
		i2c_write $dev 0x31 0x50
		i2c_write $dev 0x32 0x4F
		i2c_write $dev 0x33 0x4E
		i2c_write $dev 0x34 0x20
		i2c_write $dev 0x35 0x4D
		i2c_write $dev 0x36 0x41
		i2c_write $dev 0x37 0x43
		# Vendor rev (v1.0)
		i2c_write $dev 0x38 0x76
		i2c_write $dev 0x39 0x31
		i2c_write $dev 0x3A 0x2E
		i2c_write $dev 0x3B 0x30
		# Wavelength (1270nm)
		i2c_write $dev 0x3C 0x04
		i2c_write $dev 0x3D 0xF6
		# Unallocated
		i2c_write $dev 0x3E 0x00
		# CC_BASE
		csum=0
		for i in $(seq 0 62); do
			i2c_read $dev $i ; data=$?
			csum=$(($(($data+$csum))&0xFF))
		done
		i2c_write $dev 0x3F $csum
		# Options
		i2c_write $dev 0x40 0x00
		i2c_write $dev 0x41 0x1A
		# BR, max
		i2c_write $dev 0x42 0x00
		# BR, min
		i2c_write $dev 0x43 0x00
		# Vendor SN (TREX1001SFPSTICK)
		i2c_write $dev 0x44 0x54
		i2c_write $dev 0x45 0x52
		i2c_write $dev 0x46 0x45
		i2c_write $dev 0x47 0x58
		i2c_write $dev 0x48 0x31
		i2c_write $dev 0x49 0x30
		i2c_write $dev 0x4A 0x30
		i2c_write $dev 0x4B 0x31
		i2c_write $dev 0x4C 0x53
		i2c_write $dev 0x4D 0x46
		i2c_write $dev 0x4E 0x50
		i2c_write $dev 0x4F 0x53
		i2c_write $dev 0x50 0x54
		i2c_write $dev 0x51 0x49
		i2c_write $dev 0x52 0x43
		i2c_write $dev 0x53 0x4B
		# Date code
		date=`date -u +"%y%m%d"`
		y1=`echo $date | cut -c1`
		y2=`echo $date | cut -c1`
		m1=`echo $date | cut -c3`
		m2=`echo $date | cut -c4`
		d1=`echo $date | cut -c5`
		d2=`echo $date | cut -c6`
		i2c_write $dev 0x54 $((0x30+$y1))
		i2c_write $dev 0x55 $((0x30+$y2))
		i2c_write $dev 0x56 $((0x30+$m1))
		i2c_write $dev 0x57 $((0x30+$m2))
		i2c_write $dev 0x58 $((0x30+$d1))
		i2c_write $dev 0x59 $((0x30+$d2))
		i2c_write $dev 0x5A 0x20
		i2c_write $dev 0x5B 0x20
		# Diagnostic Monitoring Type
		i2c_write $dev 0x5C 0x68
		# Enhanced Options
		i2c_write $dev 0x5D 0xF0
		i2c_write $dev 0x5E 0x08
		# CC_EXT
		csum=0
		for i in $(seq 64 94); do
			i2c_read $dev $i ; data=$?
			csum=$(($(($data+$csum))&0xFF))
		done
		i2c_write $dev 0x5F $csum
	fi
}

apd_default () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Enter MACOM password for Table 04h access
	i2c_write $dev 0x7B 0x53
	i2c_write $dev 0x7C 0x60
	i2c_write $dev 0x7D 0x67
	i2c_write $dev 0x7E 0x73
	i2c_write $dev 0x7F 0x04
	# Enable EEPROM pass-through mode
	i2c_write $dev 0x81 0x03
	i2c_write $dev 0x81 0x0B
	# Write default APD LUT (100K/6.8K/28V) to EEPROM
	i2c_write 0x50 0x80 0x07
	i2c_write 0x50 0x81 0x08
	i2c_write 0x50 0x82 0x09
	i2c_write 0x50 0x83 0x0A
	i2c_write 0x50 0x84 0x0B
	i2c_write 0x50 0x85 0x0C
	i2c_write 0x50 0x86 0x0D
	i2c_write 0x50 0x87 0x0E
	i2c_write 0x50 0x88 0x0F
	i2c_write 0x50 0x89 0x10
	i2c_write 0x50 0x8A 0x12
	i2c_write 0x50 0x8B 0x13
	i2c_write 0x50 0x8C 0x14
	i2c_write 0x50 0x8D 0x15
	i2c_write 0x50 0x8E 0x16
	i2c_write 0x50 0x8F 0x17
	i2c_write 0x50 0x90 0x18
	i2c_write 0x50 0x91 0x19
	i2c_write 0x50 0x92 0x1A
	i2c_write 0x50 0x93 0x1C
	i2c_write 0x50 0x94 0x1D
	i2c_write 0x50 0x95 0x1E
	i2c_write 0x50 0x96 0x1F
	i2c_write 0x50 0x97 0x20
	i2c_write 0x50 0x98 0x21
	i2c_write 0x50 0x99 0x22
	i2c_write 0x50 0x9A 0x23
	i2c_write 0x50 0x9B 0x24
	i2c_write 0x50 0x9C 0x26
	i2c_write 0x50 0x9D 0x27
	i2c_write 0x50 0x9E 0x28
	i2c_write 0x50 0x9F 0x29
	i2c_write 0x50 0xA0 0x2A
	i2c_write 0x50 0xA1 0x2B
	i2c_write 0x50 0xA2 0x2C
	i2c_write 0x50 0xA3 0x2D
	i2c_write 0x50 0xA4 0x2E
	i2c_write 0x50 0xA5 0x2F
	i2c_write 0x50 0xA6 0x31
	i2c_write 0x50 0xA7 0x32
	i2c_write 0x50 0xA8 0x33
	i2c_write 0x50 0xA9 0x34
	i2c_write 0x50 0xAA 0x35
	i2c_write 0x50 0xAB 0x36
	i2c_write 0x50 0xAC 0x37
	i2c_write 0x50 0xAD 0x38
	i2c_write 0x50 0xAE 0x39
	i2c_write 0x50 0xAF 0x3B
	i2c_write 0x50 0xB0 0x3C
	i2c_write 0x50 0xB1 0x3D
	i2c_write 0x50 0xB2 0x3E
	i2c_write 0x50 0xB3 0x3F
	i2c_write 0x50 0xB4 0x40
	i2c_write 0x50 0xB5 0x41
	i2c_write 0x50 0xB6 0x42
	i2c_write 0x50 0xB7 0x43
	i2c_write 0x50 0xB8 0x45
	i2c_write 0x50 0xB9 0x46
	i2c_write 0x50 0xBA 0x47
	i2c_write 0x50 0xBB 0x48
	i2c_write 0x50 0xBC 0x49
	i2c_write 0x50 0xBD 0x4A
	i2c_write 0x50 0xBE 0x4B
	i2c_write 0x50 0xBF 0x4C
	i2c_write 0x50 0xC0 0x4D
	i2c_write 0x50 0xC1 0x4E
	i2c_write 0x50 0xC2 0x50
	i2c_write 0x50 0xC3 0x51
	i2c_write 0x50 0xC4 0x52
	i2c_write 0x50 0xC5 0x53
	i2c_write 0x50 0xC6 0x54
	i2c_write 0x50 0xC7 0x55
	i2c_write 0x50 0xC8 0x56
	i2c_write 0x50 0xC9 0x57
	i2c_write 0x50 0xCA 0x58
	i2c_write 0x50 0xCB 0x5A
	i2c_write 0x50 0xCC 0x5B
	i2c_write 0x50 0xCD 0x5C
	i2c_write 0x50 0xCE 0x5D
	i2c_write 0x50 0xCF 0x5E
	i2c_write 0x50 0xD0 0x5F
	i2c_write 0x50 0xD1 0x60
	i2c_write 0x50 0xD2 0x61
	i2c_write 0x50 0xD3 0x62
	# Disable EEPROM pass-through mode
	i2c_write $dev 0x81 0x08
}

apd_dump () {
	local dev1="0x4F"
	local dev2="0x51"
	local dev=""

	# Switch i2c selector to bosa
	i2c_init

	# Check bosa device address is default or standard
	i2c_read $dev1 0x60 ; ret1=$?
	if [ -z "$dev" -a $ret1 -ne 255 ]; then
		dev=$dev1
	else
		i2c_read $dev2 0x60 ; ret2=$?
		[ -z "$dev" -a $ret2 -ne 255 ] && dev=$dev2
	fi
	[ -z "$dev" ] && exit

	# Enter MACOM password for Table 04h access
	i2c_write $dev 0x7B 0x53
	i2c_write $dev 0x7C 0x60
	i2c_write $dev 0x7D 0x67
	i2c_write $dev 0x7E 0x73
	i2c_write $dev 0x7F 0x04
	# Enable EEPROM pass-through mode
	i2c_write $dev 0x81 0x03
	i2c_write $dev 0x81 0x0B
	# Dump APD look-up table from EEPROM
	for i in $(seq 128 211); do
		i2c_read 0x50 $i ; data=$?
		i2c_dump 0x50 $i $data
	done
	# Disable EEPROM pass-through mode
	i2c_write $dev 0x81 0x08
}

usage () {
	echo "$0 [init|reset|report|report_cmd|report_raw|rogue|tx_en|tx_dis|save|dump|raw|default|sfp|apd_default|apd_dump]"
	exit 1
}

[ -z "$1" ] && usage;
err=0

case $1 in
	init)		bosa_init;;
	init2)		bosa_init2;;
	reset)		bosa_reset;;
	report)		bosa_report;;
	report_cmd)	bosa_report_cmd;;
	report_raw)	bosa_report_raw;;
	rogue)		bosa_rogue_check;;
	tx_en)		bosa_tx_enable;;
	tx_dis)		bosa_tx_disable;;
	save)		bosa_save;;
	dump)		bosa_dump;;
	raw)		bosa_raw;;
	default)	bosa_default;;
	sfp)		bosa_sfp;;
	apd_default)	apd_default;;
	apd_dump)	apd_dump;;
	*)		usage;;
esac
if [ $? != "0" ] ; then
	echo $0 $1 error
	err=1
fi

exit $err
