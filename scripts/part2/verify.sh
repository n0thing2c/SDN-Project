#!/usr/bin/env bash

set -euo pipefail

NAME=$(hostname -s)

case "$NAME" in
    central)
        echo "=== Logical Network ==="
        sudo ovn-nbctl show

        echo "=== Chassis and Port Bindings ==="
        sudo ovn-sbctl show

        echo "=== Datapath Keys ==="
        sudo ovn-sbctl \
            --columns=external_ids,tunnel_key \
            list Datapath_Binding

        echo "=== Port Keys ==="
        sudo ovn-sbctl \
            --columns=logical_port,tunnel_key,chassis,up \
            list Port_Binding
        ;;

    host1)
        echo "=== OVS Configuration ==="
        sudo ovs-vsctl show

        echo "=== Network Namespace ==="
        sudo ip netns exec vm1 ip -br addr

        echo "=== Connectivity Test ==="
        sudo ip netns exec vm1 ping -c 3 10.0.1.20
        ;;

    host2)
        echo "=== OVS Configuration ==="
        sudo ovs-vsctl show

        echo "=== Network Namespace ==="
        sudo ip netns exec vm2 ip -br addr

        echo "=== Connectivity Test ==="
        sudo ip netns exec vm2 ping -c 3 10.0.1.10
        ;;

    *)
        echo "Error: Unknown hostname: $NAME"
        exit 1
        ;;
esac