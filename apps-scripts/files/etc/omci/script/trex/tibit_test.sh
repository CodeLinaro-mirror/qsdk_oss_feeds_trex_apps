#!/bin/sh

XGEM=`cat /proc/trex/gpon/allocid | grep 'alloc_intid= 1' | cut -d'=' -f2 | cut -d'(' -f1`

echo flush_data > /proc/trex/gpon/xgem
echo add 1 $XGEM 0 0 > /proc/trex/gpon/xgem
echo add_ds 2 0x7ffe 0 > /proc/trex/gpon/xgem

echo clear > /proc/trex/l2dsrv/rule
echo add 0 0 1 0 0 0 0 0 0 0 0x0 8 2 4096 0x0 8 2 4096 0x0000 0 15 0 0x0 0 15 0 0x0 4096 0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 0 1 1 0 0 0 0 0 0 1 0x0 8 2 4096 0x0 8 2 4096 0x0000 1 15 0 0x0 0 8 0 0x0 4096 0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 0 2 1 0 0 0 0 0 0 2 0x0 8 2 4096 0x0 8 2 4096 0x0000 2 9 1 0x0 4097 8 0 0x0 4096 0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 0 1 0 0 0 0 0 0 0 0x0 8 2 4096 0x0 8 2 4096 0x0000 0 15 0 0x0 0 15 0 0x0 0 0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 1 1 0 0 0 0 0 0 1 0x0 8 2 4096 0x0 8 2 4096 0x0000 1 15 0 0x0 0 15 0 0x0 0 0 0 0 0 > /proc/trex/l2dsrv/rule
echo add 1 2 1 0 0 0 0 0 0 2 0x0 8 2 4096 0x0 8 2 4096 0x0000 2 15 0 0x0 0 15 0 0x0 0 0 0 0 0 > /proc/trex/l2dsrv/rule
echo commit > /proc/trex/l2dsrv/rule

echo mode set 1 > /proc/trex/l2dsrv/dot1p
echo clear > /proc/trex/l2dsrv/dot1p
echo add 0 1 4096 8 4096 32 1 > /proc/trex/l2dsrv/dot1p
echo commit > /proc/trex/l2dsrv/dot1p

echo origpbit2virtpbit set 0 1 2 3 4 5 6 7 > /proc/trex/l2dsrv/qos
echo virtpbit2pq set 0 1 2 3 4 5 6 7 > /proc/trex/l2dsrv/qos

echo flow_to_pq 1 1 > /proc/trex/tm/us_misc

for i in $(seq 1 31); do echo clear $i > /proc/trex/tm/us_tsa; done
echo pgrp_mode 1 0 0 0 0 > /proc/trex/tm/us_tsa
echo attach 1 1 0 0 0 > /proc/trex/tm/us_tsa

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
