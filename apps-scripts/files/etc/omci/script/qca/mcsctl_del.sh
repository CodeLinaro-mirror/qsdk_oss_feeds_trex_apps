#!/bin/sh
ifindex=${ifindex:-3}
group=${group:-"239.1.1.1"}
mac=${mac:-"00:00:00:00:00:00"}

trap_mode=${trap_mode:-$(uci -q get omci.global.trapmode)}
single_mode=${single_mode:-$(uci -q get omci.global.singlemode)}

if [ "$trap_mode" == "1" ] && [ "$single_mode" == "0" ]; then
	br="br-lan1"
else
	br="br-lan"
fi
echo "mcsctl -s $br del $ifindex $group $mac"
mcsctl -s $br del $ifindex $group $mac
