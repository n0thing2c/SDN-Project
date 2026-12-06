#!/usr/bin/env bash

set -euo pipefail

CENTRAL_IP="192.168.56.10"
NAME=$(hostname -s)

case "$NAME" in
    central)
        ENCAP_IP="192.168.56.10"
        ;;
    host1)
        ENCAP_IP="192.168.56.11"
        ;;
    host2)
        ENCAP_IP="192.168.56.12"
        ;;
    *)
        echo "Error: Unknown hostname: $NAME"
        exit 1
        ;;
esac

echo "Configuring chassis: $NAME"
echo "Encapsulation IP: $ENCAP_IP"

sudo systemctl stop ovn-controller

# Persist system ID across reboots
echo "$NAME" | sudo tee /etc/openvswitch/system-id.conf

sudo ovs-vsctl set open_vswitch . \
    external_ids:ovn-remote=tcp:$CENTRAL_IP:6642 \
    external_ids:ovn-encap-type=geneve \
    external_ids:ovn-encap-ip="$ENCAP_IP" \
    external_ids:system-id="$NAME"

sudo systemctl start ovn-controller

echo "Chassis configuration completed."

sudo ovs-vsctl get open_vswitch . external_ids