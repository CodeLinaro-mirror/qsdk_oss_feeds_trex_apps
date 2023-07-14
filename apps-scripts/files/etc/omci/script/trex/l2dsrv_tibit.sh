#!/bin/sh

echo flush_data > /proc/trex/gpon/xgem
echo add 1 0x440 0 0 > /proc/trex/gpon/xgem
echo add 2 0x441 0 0 > /proc/trex/gpon/xgem
echo add_ds 5 0x7ffe 0 > /proc/trex/gpon/xgem

echo clear > /proc/trex/l2dsrv/rule
echo add 0 0 1 0 0 0 0 0 0 0 0x0 0 0 0 0x0 0 0 0 0x0800 0 15 0 0x0 0 4 6 0x8100 4001 0 0 > /proc/trex/l2dsrv/rule
echo add 0 1 1 0 0 0 0 0 0 0 0x0 0 0 0 0x0 0 0 0 0x0800 0 15 0 0x0 0 4 6 0x8100 1619 0 0 > /proc/trex/l2dsrv/rule
echo add 0 2 1 0 0 0 0 0 0 0 0x0 0 0 0 0x0 0 0 0 0x0806 0 15 0 0x0 0 4 6 0x8100 1619 0 0 > /proc/trex/l2dsrv/rule
echo add 0 3 1 0 0 0 0 0 0 0 0x0 0 0 0 0x0 0 0 0 0x8863 0 15 0 0x0 0 0 6 0x8100 2619 0 0 > /proc/trex/l2dsrv/rule
echo add 0 4 1 0 0 0 0 0 0 0 0x0 0 0 0 0x0 0 0 0 0x8864 0 15 0 0x0 0 0 6 0x8100 2619 0 0 > /proc/trex/l2dsrv/rule
echo add 0 5 1 0 0 0 0 0 0 0 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 0 6 1 0 0 0 0 0 0 1 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 0 0 0x0 0 0 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 0 7 1 0 0 0 0 0 0 2 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 0 0 0x0 0 0 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 0 1 0 0 0 0 0 0 0 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 1 1 0 0 0 0 0 0 1 0x0 0 0 0 0x8100 4 2 1619 0x0800 1 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 2 1 0 0 0 0 0 0 1 0x0 0 0 0 0x8100 4 2 1619 0x0806 1 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 3 1 0 0 0 0 0 0 1 0x0 0 0 0 0x8100 0 2 2619 0x8863 1 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 4 1 0 0 0 0 0 0 1 0x0 0 0 0 0x8100 0 2 2619 0x8864 1 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 5 1 0 0 0 0 0 0 1 0x0 0 0 0 0x8100 4 2 4001 0 1 15 0 0x0 0 15 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 6 1 0 0 0 0 0 0 1 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 0 0 0x0 0 0 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 7 1 0 0 0 0 0 0 2 0x0 8 2 4096 0x0 8 2 4096 0x0000 3 0 0 0x0 0 0 0 0x0 0 0 0 > /proc/trex/l2dsrv/rule
# IGMP VLAN 4001
echo set 0 0 0 00:00:00 0 00:00:00:00:00:00 0 0 00:00:00:00:00:00 0 0 0 1 2 0 0 0 0.0.0.0 0 0 0.0.0.0 0 0 ::0 0 0 ::0 0 0 0 0 0 0 0 > /proc/trex/l2dsrv/pvl
echo commit > /proc/trex/l2dsrv/rule

echo mode set 1 > /proc/trex/l2dsrv/dot1p
echo clear > /proc/trex/l2dsrv/dot1p
echo add 0 1 4096 4 4001 32 1 > /proc/trex/l2dsrv/dot1p
echo add 1 1 4096 4 1619 32 1 > /proc/trex/l2dsrv/dot1p
echo add 2 1 4096 0 2619 32 2 > /proc/trex/l2dsrv/dot1p
echo commit > /proc/trex/l2dsrv/dot1p

echo origpbit2virtpbit set 0 1 2 3 4 5 6 7 > /proc/trex/l2dsrv/qos
echo virtpbit2pq set 0 1 2 3 4 5 6 7 > /proc/trex/l2dsrv/qos

echo flow_to_pq 1 1 > /proc/trex/tm/us_misc
echo flow_to_pq 2 2 > /proc/trex/tm/us_misc

#echo tm reset > /proc/trex/tm/us_rst
for i in $(seq 1 31); do echo clear $i > /proc/trex/tm/us_tsa; done
echo pgrp_mode 1 0 0 0 0 > /proc/trex/tm/us_tsa
echo attach 1 1 0 0 0 > /proc/trex/tm/us_tsa
echo pgrp_mode 2 0 0 0 0 > /proc/trex/tm/us_tsa
echo attach 2 2 0 0 0 > /proc/trex/tm/us_tsa

#echo tm reset > /proc/trex/tm/ds_rst
echo clear > /proc/trex/tm/ds_tsa
echo pgrp_mode 0 0 0 0 > /proc/trex/tm/ds_tsa
echo attach 7 0 0 0 > /proc/trex/tm/ds_tsa
echo attach 6 1 0 0 > /proc/trex/tm/ds_tsa
echo attach 5 2 0 0 > /proc/trex/tm/ds_tsa
echo attach 4 3 0 0 > /proc/trex/tm/ds_tsa
echo attach 3 4 0 0 > /proc/trex/tm/ds_tsa
echo attach 2 5 0 0 > /proc/trex/tm/ds_tsa
echo attach 1 6 0 0 > /proc/trex/tm/ds_tsa
echo attach 0 7 0 0 > /proc/trex/tm/ds_tsa