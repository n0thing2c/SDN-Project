#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo 'Run: sudo bash restore-part3.sh' >&2
    exit 1
fi

node=$(hostname -s)
case "$node" in
    central|host1|host2) ;;
    *) echo "Unexpected hostname: $node (expected central, host1 or host2)" >&2; exit 1 ;;
esac

systemctl start openvswitch-switch
if [[ "$node" == central ]]; then
    systemctl start ovn-central
fi
systemctl start ovn-controller

restore_vm() {
    local name=$1 lport=$2 mac=$3 addr=$4 gw=$5
    local i binding
    if ip netns list | awk '{print $1}' | grep -Fx "$name" >/dev/null; then
        binding=$(ovs-vsctl --if-exists get Interface "$name" external_ids:iface-id 2>/dev/null || true)
        binding=${binding//\"/}
        if ip -n "$name" link show dev "$name" >/dev/null 2>&1 && \
           [[ "$binding" == "$lport" ]] && \
           [[ $(ovs-vsctl port-to-br "$name") == br-int ]]; then
            echo "$name already exists; leaving its configuration untouched."
            ip -n "$name" -br addr
            ip -n "$name" route
            return
        fi
        echo "$name exists but is incomplete; inspect manually. No namespace deleted." >&2
        return 1
    fi

    # Remove only a stale workload port, never a logical OVN port or database.
    ovs-vsctl --if-exists del-port br-int "$name"
    ip netns add "$name"
    ovs-vsctl add-port br-int "$name" -- set Interface "$name" type=internal external_ids:iface-id="$lport"
    for ((i=0; i<20; i++)); do
        if ip link show dev "$name" >/dev/null 2>&1; then break; fi
        sleep 1
    done
    ip link set "$name" netns "$name"
    ip -n "$name" link set lo up
    ip -n "$name" link set "$name" address "$mac" mtu 1400 up
    ip -n "$name" addr add "$addr" dev "$name"
    ip -n "$name" route replace default via "$gw" dev "$name"
    ip -n "$name" -br addr
    ip -n "$name" route
}

case "$node" in
    central)
        # The Part 3 logical topology must already be present in the exported databases.
        ovn-nbctl lrp-get-gateway-chassis lr1-public
        ovn-nbctl lr-nat-list lr1
        ovs-vsctl br-exists br-ex
        mapping=$(ovs-vsctl get Open_vSwitch . external_ids:ovn-bridge-mappings)
        mapping=${mapping//\"/}
        if [[ ",$mapping," != *,physnet1:br-ex,* ]]; then
            echo "Expected physnet1:br-ex mapping is missing: $mapping" >&2
            exit 1
        fi
        ip addr replace 172.16.0.1/24 dev br-ex
        ip link set br-ex up
        ip -br addr show br-ex
        ;;
    host1)
        ovs-vsctl br-exists br-int
        restore_vm vm1 ls1-vm1 00:00:00:00:01:10 10.0.1.10/24 10.0.1.1
        restore_vm vm3 ls2-vm3 00:00:00:00:02:10 10.0.2.10/24 10.0.2.1
        ;;
    host2)
        ovs-vsctl br-exists br-int
        restore_vm vm2 ls1-vm2 00:00:00:00:01:20 10.0.1.20/24 10.0.1.1
        ;;
esac

echo "Restore finished on $node. Verify connectivity after all three nodes are ready."
