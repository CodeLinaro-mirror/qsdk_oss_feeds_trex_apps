#!/bin/sh

#/etc/pots/pots_config_kv.sh general
#/etc/pots/pots_config_kv.sh pots0
#/etc/pots/pots_config_kv.sh pots0 dial_plan


help() {
	echo "$0 <general|pots0|pots1> [dial_plan]"
}

get_setting() {
	uci_bin="/sbin/uci"
	echo `$uci_bin -q get $1`
}

if [ -z "$1" ]; then
	help
	exit 1
fi

if [ x"$2" == x"dial_plan" ]; then
	for i in 0 1 ; do
		pots_name=$(get_setting pots.dial_plan$i.pots)
		if [ x"$pots_name" == x"$1" ]; then
			for digitmap in $(get_setting pots.dial_plan$i.digitmap); do echo $digitmap; done
			break
		fi
	done
elif [ x"$1" == x"general" ]; then
	echo "sip_mode=$(get_setting pots.$1.sip_mode)"
else
	echo "administrative_state=$(get_setting pots.$1.administrative_state)"
	echo "impedance=$(get_setting pots.$1.impedance)"
	echo "rxgain=$(get_setting pots.$1.rxgain)"
	echo "txgain=$(get_setting pots.$1.txgain)"
	echo "user=$(get_setting pots.$1.user)"
	echo "display_name=$(get_setting pots.$1.display_name)"
	echo "auth_user=$(get_setting pots.$1.auth_user)"
	echo "auth_password=$(get_setting pots.$1.auth_password)"
	echo "registrar=$(get_setting pots.$1.registrar)"
	echo "proxy=$(get_setting pots.$1.proxy)"
	echo "outbound_proxy=$(get_setting pots.$1.outbound_proxy)"
	echo "primary_dns=$(get_setting pots.$1.primary_dns)"
	echo "secondary_dns=$(get_setting pots.$1.secondary_dns)"
	echo "sip_reg_exp_time=$(get_setting pots.$1.sip_reg_exp_time)"
	echo "sip_rereg_head_start_time=$(get_setting pots.$1.sip_rereg_head_start_time)"
	echo "domain=$(get_setting pots.$1.domain)"
	echo "tcpudp_port=$(get_setting pots.$1.tcpudp_port)"
	echo "tcpudp_protocol=$(get_setting pots.$1.tcpudp_protocol)"
	echo "tcpudp_tos=$(get_setting pots.$1.tcpudp_tos)"
	echo "iphost_devname=$(get_setting pots.$1.iphost_devname)"
	echo "iphost_addr=$(get_setting pots.$1.iphost_addr)"
	echo "dial_plan_table_max_size=$(get_setting pots.$1.dial_plan_table_max_size)"
	echo "dial_critical_timeout=$(get_setting pots.$1.dial_critical_timeout)"
	echo "dial_partial_timeout=$(get_setting pots.$1.dial_partial_timeout)"
	echo "voicemail_server=$(get_setting pots.$1.voicemail_server)"
	echo "sub_exp_time=$(get_setting pots.$1.sub_exp_time)"
	echo "release_timer=$(get_setting pots.$1.release_timer)"
	echo "roh_timer=$(get_setting pots.$1.roh_timer)"
	echo "cid_calling_number=$(get_setting pots.$1.cid_calling_number)"
	echo "cid_calling_name=$(get_setting pots.$1.cid_calling_name)"
	echo "cid_blocking=$(get_setting pots.$1.cid_blocking)"
	echo "cid_anonymous_blocking=$(get_setting pots.$1.cid_anonymous_blocking)"
	echo "call_waiting=$(get_setting pots.$1.call_waiting)"
	echo "call_waiting_cid=$(get_setting pots.$1.call_waiting_cid)"
	echo "call_3way=$(get_setting pots.$1.call_3way)"
	echo "call_transfer=$(get_setting pots.$1.call_transfer)"
	echo "call_do_not_disturb=$(get_setting pots.$1.call_do_not_disturb)"
	echo "flash_on_emergency_service_call=$(get_setting pots.$1.flash_on_emergency_service_call)"
	echo "mwi_special_dial_tone=$(get_setting pots.$1.mwi_special_dial_tone)"
	echo "mwi_visual_indication=$(get_setting pots.$1.mwi_visual_indication)"
	echo "direct_connect=$(get_setting pots.$1.direct_connect)"
	echo "direct_connect_uri=$(get_setting pots.$1.direct_connect_uri)"
	echo "direct_connect_dial_tone_delay_option=$(get_setting pots.$1.direct_connect_dial_tone_delay_option)"
	echo "direct_connect_dial_tone_delay_time=$(get_setting pots.$1.direct_connect_dial_tone_delay_time)"
	echo "fax_mode=$(get_setting pots.$1.fax_mode)"
	echo "oob_dtmf=$(get_setting pots.$1.oob_dtmf)"
	echo "codec_1=$(get_setting pots.$1.codec_1)"
	echo "pkt_period_1=$(get_setting pots.$1.pkt_period_1)"
	echo "silence_suppression_1=$(get_setting pots.$1.silence_suppression_1)"
	echo "codec_2=$(get_setting pots.$1.codec_2)"
	echo "pkt_period_2=$(get_setting pots.$1.pkt_period_2)"
	echo "silence_suppression_2=$(get_setting pots.$1.silence_suppression_2)"
	echo "codec_3=$(get_setting pots.$1.codec_3)"
	echo "pkt_period_3=$(get_setting pots.$1.pkt_period_3)"
	echo "silence_suppression_3=$(get_setting pots.$1.silence_suppression_3)"
	echo "codec_4=$(get_setting pots.$1.codec_4)"
	echo "pkt_period_4=$(get_setting pots.$1.pkt_period_4)"
	echo "silence_suppression_4=$(get_setting pots.$1.silence_suppression_4)"
	echo "rtp_local_port_min=$(get_setting pots.$1.rtp_local_port_min)"
	echo "rtp_local_port_max=$(get_setting pots.$1.rtp_local_port_max)"
	echo "rtp_dscp=$(get_setting pots.$1.rtp_dscp)"
	echo "jitter_target=$(get_setting pots.$1.jitter_target)"
	echo "jitter_buff_max=$(get_setting pots.$1.jitter_buff_max)"
	echo "echo_cancel=$(get_setting pots.$1.echo_cancel)"
	echo "pstn_protocol_variant=$(get_setting pots.$1.pstn_protocol_variant)"
	echo "hook_flash_min_time=$(get_setting pots.$1.hook_flash_min_time)"
	echo "hook_flash_max_time=$(get_setting pots.$1.hook_flash_max_time)"
	echo "ringing_event_224=$(get_setting pots.$1.ringing_event_224)"
fi
