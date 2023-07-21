#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin:/etc/init.d:/etc/bin; export PATH

# cmd option ###############################################################
trap_model=$(cat /proc/trex/trap/global | grep mode=0)
single_mode=1
trex_ifx=eth4
pots_support=none

omci_preinit () {
        local p olt_vendor onu_model
        local qca_model
        local qca_model_tmp
        local omci_vendor
        local platform_product=0


        [ "$1" != "" ] && trex_ifx=$1
        [ "$2" != "" ] && single_mode=$2
        [ "$3" != "" ] && platform_product=$3
        [ "$4" != "" ] && pots_support=$4

        if [ ! -z "$trap_model" -a  "$single_mode" != "1" ]; then
                qca_model_tmp=qcahost

        elif [ "$single_mode" = "1" ]; then
                qca_model_tmp=qcaanisingle
        else
                if [ "$platform_product" = "1" ]; then
                        qca_model_tmp=qcaani_9574_3port
                elif [ "$platform_product" = "2" ]; then
                        qca_model_tmp=qcaani_miami
                else
                        qca_model_tmp=qcaani
                fi
        fi

        if [ "$pots_support" = "1pots" -o  "$pots_support" = "2pots" ]; then
                qca_model=${qca_model_tmp}_${pots_support}
        else
                qca_model=$qca_model_tmp
        fi

        [ -z "$qca_model" ] && qca_model=qcahost && echo "qca model not specified , assume host model" > /dev/console && sleep 5

        echo "qcamodel =$qca_model " > /dev/console

        # get onu_model
        [ -f /nvram/onu.dat ] && . /nvram/onu.dat

        [ -z "$onu_model" ] && onu_model=$qca_model

        # get olt vendor
        if [ -f /etc/omci/olt_vendor ]; then
                olt_vendor=`cat /etc/omci/olt_vendor`
        elif [ -f /nvram/.olt_vendor ]; then
                # for backward compatibility
                olt_vendor=`cat /nvram/.olt_vendor`
        else
                olt_vendor=""
        fi

        # locate me_chain.conf, me_chain_99.conf, custom_env
        for p in \
                /etc/omci/00base/me_chain/me_chain.conf \
                /etc/omci/$olt_vendor/me_chain/me_chain_99.conf \
                /etc/omci/custom_env; do
                # force symbolic link if model specific file exists
                if [ -f $p.$onu_model ]; then
                        [ -f $p ] && rm $p
                        fname=`basename $p.$onu_model`

                        if [ "$p" = "/etc/omci/custom_env" ]; then
                                if [ ! "$(grep "iphost_if" $p.$onu_model)" = "" ]; then
                                        sed -i '/iphost_if/d' $p.$onu_model
                                fi
                                echo "iphost_if $trex_ifx" >> $p.$onu_model
                        fi

                        ln -s $fname $p
                        # do something when symlink 1st created
                        if [ "$p" = "/etc/omci/custom_env" ]; then
                                /etc/omci/custom_omcienv.sh /etc/omci/omcienv.xml /etc/omci/custom_env
                        fi
                fi
        done

        # locate /etc/omci/custom_mib smartly
        if [ -f /etc/omci/custom_mib.$onu_model.$olt_vendor ]; then
                ln -sf /etc/omci/custom_mib.$onu_model.$olt_vendor /etc/omci/custom_mib
        elif [ -f /etc/omci/custom_mib.$olt_vendor ]; then
                ln -sf /etc/omci/custom_mib.$olt_vendor /etc/omci/custom_mib
        elif [ -f /etc/omci/custom_mib.$onu_model ]; then
                ln -sf /etc/omci/custom_mib.$onu_model /etc/omci/custom_mib
        elif [ -L /etc/omci/custom_mib -a -f /rom/etc/omci/custom_mib ]; then
                ln -sf /etc/omci/custom_mib /rom/etc/omci/custom_mib
        fi

        # apply /etc/omci/$olt_vendor/custom_env only if olt_vendor_config_change is 1
        if grep -q 'olt_vendor_config_change>1<' /etc/omci/omcienv.xml; then
                if [ ! -z $olt_vendor -a -f /etc/omci/$olt_vendor/custom_env ]; then
                        omci_vendor=`cat /etc/omci/omcienv.xml | grep olt_proprietary_support | cut -d">" -f2 | cut -d"<" -f1`
                        if [ "$omci_vendor" != "$olt_vendor" ]; then
                                /etc/omci/custom_omcienv.sh /etc/omci/omcienv.xml /etc/omci/$olt_vendor/custom_env
                        fi
                fi
        fi

        cfm_mac_ifname=$(sed -n '/cfm_mac_ifname/{s/.*<cfm_mac_ifname>//;s/<\/cfm_mac_ifname.*//;p;}' /etc/omci/omcienv.xml)
        if [ "$cfm_mac_ifname" != "$trex_ifx" ]; then
                cp /etc/omci/omcienv.xml /tmp/omcienv.xml.$$
                cat /tmp/omcienv.xml.$$ | sed -e "s|<cfm_mac_ifname>.*</cfm_mac_ifname>|<cfm_mac_ifname>eth4</cfm_mac_ifname>|"  > /etc/omci/omcienv.xml
                rm -f /tmp/omcienv.xml.$$
        fi

        # mark sw_active_ok flag for omci
        # for ethernet project system boot ok, change sw_commit to current partition
#       eval $(fw_printenv sw_commit 2>/dev/null)
#       eval $(fw_printenv sw_active 2>/dev/null)
#       if [ "$sw_active" == "1" ]; then
#               #currently in image=1
#               eval $(fw_printenv sw_active1_ok 2>/dev/null)
#               [ "$sw_active1_ok" != "1" ] && fw_setenv sw_active1_ok 1
#               [ "$uplink_type" = "ethernet" -a "$sw_commit" != "1" ] && fw_setenv sw_commit 1
#       else
#               #currently in image=0
#               eval $(fw_printenv sw_active0_ok 2>/dev/null)
#               [ "$sw_active0_ok" != "1" ] && fw_setenv sw_active0_ok 1
#               [ "$uplink_type" = "ethernet" -a "$sw_commit" != "0" ] && fw_setenv sw_commit 0
#       fi

#       sync
}

start () {

        # prepare start_cmd to be loaded by omcimain (default: /var/run/omci.start_cmd)
        echo "" > /var/run/omci.start_cmd

        if killall -0 omcimain 2>/dev/null; then
                echo omcimain server already running
                return 0
        fi

        [ ! -f /usr/bin/omcimain ] && exit 1

        # enable proprietary ploam support
        #vendor=`grep olt_proprietary_support /etc/omci/omcienv.xml|cut -d'>' -f2|cut -d'<' -f1`
        #echo "olt_proprietary_support $vendor" > /proc/ploam

        # create devname referred by iphost(me134)
#       config_file=/etc/omci/$vendor/config/config_9_04.xml; [ ! -f $config_file ] && config_file=/etc/omci/00base/config/config_9_04.xml
#       iphost_iflist=`grep devname $config_file| cut -d'>' -f2 | cut -d'<' -f1`
#       for ifname in $iphost_iflist; do
#               grep -q "$ifname:" /proc/net/dev || iphost_create_interface $ifname
#       done

        # unlimit coredump size for omcimain
        ulimit -c unlimited
        # constrain all files size to 49152 blocks(24MByte) (ignored, as coredump is always larger than this)
        #ulimit -f 49152
        # start omcimain daemon in /tmp
        cd /tmp
        for i in 3 6 9 9 9 9 9 9 9; do
                omcimain 2>&1 >/dev/null &
                sleep 1
                killall -0 omcimain 2>/dev/null && break
                sleep $i
                echo omcimain retry
        done
        # set corelimit 0 so other process won't coredump
        ulimit -c 0
        ulimit -f unlimited

        killall -0 omcimain || return 1

        # wait server to up & init done
        for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
                omci -c "misc check_ready" 2>/dev/null |grep -q is_omci_ready=1 && break
                sleep 1
        done


        # below is not required as any write to me134 will trigger wan.sh start through cmd_dispatcher.sh
        # enable devname referred by iphost(me134),
        #iphost_iflist=`omci -c "mib me 134"|grep devname|cut -d' ' -f6`
        #for ifname in $iphost_iflist; do
        #       ifconfig $ifname up
        #done

        # start watchdog
        #watchdog.sh start
        # turn on power led
    #    echo 0 > /tmp/led_sw_upgrade
        return 0
}

stop () {
        if ! killall -0 omcimain 2>/dev/null; then
                echo omcimain server is not running
                return 0
        fi

        omci -c  "misc omci_exit" > /dev/null
        # wait all threads to terminate
        sleep 2
        # stop gpon_moniter_srv related threads if any still exists
        pids=`ps | grep "} omci" | cut -c1-5`
        [ ! -z "$pids" ] && sleep 2 && kill -9 $pids 2>/dev/null >/dev/null

        # stop watchdog
        #echo 0 > /proc/sys/vm/watchdog_timer_init
        return 0
}

usage () {
        echo "$0 [start|stop|restart]"
        exit 1
}

# main #####################################################################

[ -z "$1" ] && usage
err=0

# net.sh must run first in all cases
# as the omci me134 will try to fetch ip from interface ifcpu0_00
for action in $1; do
        case $action in
                start)          start
                                ;;
                stop)           stop
                                ;;
                preinit)        omci_preinit $2 $3 $4 $5
                                ;;
                restart)        stop; start
                                ;;
                *)              usage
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
