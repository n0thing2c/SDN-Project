#!/usr/bin/env bash

set -euo pipefail

if [[ $# -lt 4 || $# -gt 5 ]]; then
    echo "Usage: $0 <name> <logical-port> <mac> <ip/prefix|dhcp> [gateway]"
    exit 1
fi

NAME=$1
LPORT=$2
MAC=$3
IP=$4
GW=${5:-}

# Remove previous workload configuration
sudo ovs-vsctl --if-exists del-port br-int "$NAME"

if sudo ip netns list | awk '{print $1}' | grep -Fxq "$NAME"; then
    sudo ip netns del "$NAME"
fi

# Create network namespace
sudo ip netns add "$NAME"

# Attach interface to OVS
sudo ovs-vsctl add-port br-int "$NAME" \
    -- set interface "$NAME" type=internal \
    external_ids:iface-id="$LPORT"

# Configure interface
sudo ip link set "$NAME" netns "$NAME"

sudo ip netns exec "$NAME" ip link set lo up

sudo ip netns exec "$NAME" ip link set "$NAME" \
    address "$MAC" mtu 1400 up

# Configure static IP
if [[ "$IP" != "dhcp" ]]; then
    sudo ip netns exec "$NAME" ip addr add "$IP" dev "$NAME"

    if [[ -n "$GW" ]]; then
        sudo ip netns exec "$NAME" ip route add default via "$GW"
    fi
fi

echo "Workload $NAME created successfully."

sudo ip netns exec "$NAME" ip -br addr