#!/bin/sh
#cmd=add package=omci section=iphost option=ifname value=eth4.3668 /usr/bin/ifname.sh
#cmd=del package=omci section=iphost option=ifname value=eth4.3619 /usr/bin/ifname.sh
#cmd=get package=omci section=iphost option=ifname ./ifname.sh
#cmd=new section=wan2 value=eth4.1688 /usr/bin/ifname.sh
#cmd=new proto=dhcp section=wan2 value=eth4.1688 /usr/bin/ifname.sh

handle_interface_add() {
    local old_value
    local new_value

    old_value=$(util_uci get $pkgname.$section.$option)
    if [ "$old_value" = "uci:entry_not_found" ]; then
        old_value=""
    fi
    old_value=${old_value##*=}
    for item in $old_value; do
        if [ "$item" == "$value" ]; then
            return
        fi
    done

    new_value="${old_value} ${value}"
    new_value=${new_value# }

    /usr/bin/util_uci << EOF
set $pkgname.$section.$option=${new_value}
commit $pkgname
EOF

}
handle_interface_del() {
    local old_value
    local new_value=""
    local found="1"

    old_value=$(util_uci get $pkgname.$section.$option)
    if [ "$old_value" = "uci:entry_not_found" ]; then
        echo $pkgname.$section.$option is empty
        exit
    fi
    old_value=${old_value##*=}
    for item in $old_value; do
        if [ "$item" != "$value" ]; then
            new_value="$new_value $item"
        else
            found="0"
        fi
    done

    [ "$found" == "1" ] && return

    new_value=${new_value# }

    /usr/bin/util_uci << EOF
set $pkgname.$section.$option=${new_value}
commit $pkgname
EOF

}

handle_interface_get() {
    local value

    value=$(util_uci get $pkgname.$section.$option)
    if [ "$old_value" = "uci:entry_not_found" ]; then
        echo $pkgname.$section.$option is empty
        exit
    fi
    value=${value##*=}
    echo $value
}

handle_interface_new() {
    /usr/bin/util_uci << EOF
del network.$section
set network.$section=interface
set network.$section.ifname=$value
set network.$section.proto=$proto
commit network
EOF
}

show_help() {
    echo "Usage: cmd=[add|del|get] package=pkgname section=secname option=optname [value=str] $0"
    echo "Usage: cmd=new [proto=string] section=secname value=interface_name $0"
}

if [ -n "$cmd" ]; then
    case "$cmd" in
    new)
        if [ -n "$section" ] && [ -n "$value" ]; then
            if [ -z "$proto" ]; then
                proto="none"
            fi
            handle_interface_${cmd}
        else
            show_help
        fi
       ;;
    add|del)
        if [ -n "$package" ] && [ -n "$section" ] && [ -n "$option" ] && [ -n "$value" ]; then
            pkgname=$package
            handle_interface_${cmd}
        else
            show_help
        fi
       ;;
    get)
        if [ -n "$package" ] && [ -n "$section" ] && [ -n "$option" ]; then
            pkgname=$package
            handle_interface_${cmd}
        else
            show_help
        fi
       ;;
     *)
        echo "cmd not found!"
       ;;
    esac
else
    show_help
fi
