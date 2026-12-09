#!/usr/bin/env bash
set -euo pipefail

part4_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$part4_dir/../lib/restore-services.sh"

check_part4_acl() {
    local vm3_port members acls
    vm3_port=$(ovn-nbctl --timeout=10 --bare get Logical_Switch_Port ls2-vm3 _uuid) ||
        restore_error "Missing logical port ls2-vm3. Complete Part 3 first."
    members=$(ovn-nbctl --timeout=10 --bare get Port_Group pg_web ports) ||
        restore_error "Missing port group pg_web. See Part 4 in README.md."
    if ! ovn_set_contains "$members" "$vm3_port"; then
        restore_error "Port group pg_web must contain ls2-vm3."
    fi

    acls=$(ovn-nbctl --timeout=10 acl-list pg_web) ||
        restore_error "Could not read ACLs for pg_web."
    if ! grep -Eq 'to-lport[[:space:]]+1000.*outport == @pg_web && ip4\).*drop.*web-deny' <<< "$acls" ||
       ! grep -Eq 'to-lport[[:space:]]+1001.*outport == @pg_web && ip4 && tcp[.]dst == 80\).*allow-related' <<< "$acls" ||
       ! grep -Eq 'to-lport[[:space:]]+1001.*outport == @pg_web && ip4 && icmp4 && ip4[.]src == 10[.]0[.]1[.]10\).*allow-related' <<< "$acls"; then
        restore_error "Expected web-deny and both allow-related rules in pg_web. See Part 4 in README.md."
    fi
    printf '%s\n' "$acls"
}

restore_part4() {
    bash "$part4_dir/../part3/restore_part3.sh"
    case "$restore_node" in
        central) check_part4_acl ;;
        host1)
            restore_http_service vm3 10.0.2.10 ''
            restore_vm3_tcp_listener
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    begin_restore "$0"
    restore_part4
    echo "Part 4 restore finished on $restore_node."
fi
