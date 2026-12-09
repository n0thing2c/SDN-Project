#!/usr/bin/env bash
set -euo pipefail

part5_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$part5_dir/../part4/restore_part4.sh"

check_part5_config() {
    local dhcp_options cidr lb_uuid switch_lbs protocol backends
    dhcp_options=$(ovn-nbctl --timeout=10 --bare get Logical_Switch_Port ls2-vm4 dhcpv4_options) ||
        restore_error "Missing logical port ls2-vm4. See Part 5 in README.md."
    [[ -n "$dhcp_options" && "$dhcp_options" != '[]' ]] ||
        restore_error "ls2-vm4 has no DHCPv4 options."
    cidr=$(ovn-nbctl --timeout=10 --bare get DHCP_Options "$dhcp_options" cidr)
    [[ "${cidr//\"/}" == 10.0.2.0/24 ]] || restore_error "Expected DHCPv4 subnet 10.0.2.0/24 on ls2-vm4."
    ovn-nbctl --timeout=10 lsp-get-dhcpv4-options ls2-vm4

    lb_uuid=$(ovn-nbctl --timeout=10 --bare get Load_Balancer lb-web _uuid) ||
        restore_error "Missing load balancer lb-web. See Part 5 in README.md."
    switch_lbs=$(ovn-nbctl --timeout=10 --bare get Logical_Switch ls2 load_balancer)
    if ! ovn_set_contains "$switch_lbs" "$lb_uuid"; then
        restore_error "Load balancer lb-web must be attached to ls2."
    fi
    protocol=$(ovn-nbctl --timeout=10 --bare get Load_Balancer lb-web protocol)
    backends=$(ovn-nbctl --timeout=10 --bare get Load_Balancer lb-web 'vips:"10.0.100.100:80"') ||
        restore_error "Missing VIP 10.0.100.100:80 on lb-web."
    backends=${backends//\"/}
    if [[ "$protocol" != tcp ]] ||
       [[ "$backends" != '10.0.1.10:80,10.0.1.20:80' && "$backends" != '10.0.1.20:80,10.0.1.10:80' ]]; then
        restore_error "Expected lb-web TCP backends 10.0.1.10:80 and 10.0.1.20:80 for VIP 10.0.100.100:80."
    fi
    ovn-nbctl --timeout=10 ls-lb-list ls2
}

ensure_vm4_namespace() {
    local namespaces binding bridge
    namespaces=$(ip netns list)
    if ! awk '$1 == "vm4" {found=1} END {exit !found}' <<< "$namespaces"; then
        if ! bash "$part5_dir/../part2/add-vm.sh" vm4 ls2-vm4 00:00:00:00:02:20 dhcp; then
            # This invocation only owns a namespace that was absent when it started.
            ip netns del vm4 2>/dev/null || true
            ovs-vsctl --timeout=10 --if-exists del-port br-int vm4 || true
            restore_error "Could not create vm4 with scripts/part2/add-vm.sh."
        fi
    fi

    binding=$(ovs-vsctl --timeout=10 --if-exists get Interface vm4 external_ids:iface-id 2>/dev/null || true)
    bridge=$(ovs-vsctl --timeout=10 port-to-br vm4 2>/dev/null || true)
    if [[ "${binding//\"/}" != ls2-vm4 || "$bridge" != br-int ]] ||
       ! ip -n vm4 link show dev vm4 >/dev/null 2>&1; then
        restore_error "Existing vm4 must have interface vm4 on br-int with iface-id=ls2-vm4."
    fi
}

vm4_lease_ready() {
    ip -n vm4 -4 -o addr show dev vm4 scope global |
        awk '$4 == "10.0.2.20/24" {found=1} END {exit !found}' &&
    ip -n vm4 -4 route show default dev vm4 |
        awk '$1 == "default" && $2 == "via" && $3 == "10.0.2.1" {found=1} END {exit !found}'
}

vm4_dhcp_running() {
    local pids pid process
    pids=$(ip netns pids vm4) || restore_error "Could not inspect DHCP processes in vm4."
    while IFS= read -r pid; do
        [[ -n "$pid" ]] || continue
        process=$(cat "/proc/$pid/comm" 2>/dev/null) || continue
        [[ "$process" == dhclient ]] && return 0
    done <<< "$pids"
    return 1
}

restore_vm4() {
    local attempt
    ensure_vm4_namespace
    if ! vm4_lease_ready; then
        if vm4_dhcp_running; then
            for ((attempt=0; attempt<30; attempt++)); do
                vm4_lease_ready && break
                sleep 1
            done
        else
            echo "Requesting a DHCPv4 lease for vm4."
            (
                # The DHCP client stays in the namespace after this restore exits.
                exec {restore_lock_fd}>&-
                ip netns exec vm4 dhclient -4 -1 -v \
                    -pf "$runtime_dir/vm4-dhclient.pid" -lf "$runtime_dir/vm4-dhclient.leases" vm4
            ) || restore_error "vm4 could not obtain a DHCPv4 lease. Check Part 5 on central."
        fi
    fi
    vm4_lease_ready || restore_error "Expected vm4 to have 10.0.2.20/24 and a default route via 10.0.2.1."
    ip -n vm4 -br -4 addr show dev vm4
    ip -n vm4 -4 route show dev vm4
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    begin_restore "$0"
    restore_part4
    case "$restore_node" in
        central) check_part5_config ;;
        host1) restore_http_service vm1 10.0.1.10 'served by vm1' ;;
        host2)
            restore_http_service vm2 10.0.1.20 'served by vm2'
            restore_vm4
            ;;
    esac
    echo "Part 5 restore finished on $restore_node."
fi
