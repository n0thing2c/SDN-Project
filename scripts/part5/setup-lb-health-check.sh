#!/usr/bin/env bash
set -euo pipefail

if [[ "$(hostname -s)" != central ]]; then
    echo 'Run this script on central.' >&2
    exit 1
fi

sudo ovn-nbctl --timeout=10 \
    -- get Load_Balancer lb-web 'vips:"10.0.100.100:80"' \
    -- --id=@hc create Load_Balancer_Health_Check vip='"10.0.100.100:80"' \
    -- set Load_Balancer lb-web health_check=@hc \
        'ip_port_mappings:"10.0.1.10"="ls1-vm1:10.0.1.254"' \
        'ip_port_mappings:"10.0.1.20"="ls1-vm2:10.0.1.254"' \
    -- set NB_Global . options:svc_monitor_mac=02:00:00:00:ff:10
