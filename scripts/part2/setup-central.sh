#!/usr/bin/env bash

set -euo pipefail

if [[ "$(hostname -s)" != "central" ]]; then
    echo "Error: Run this script on central."
    exit 1
fi

echo "Creating logical switch ls1..."

sudo ovn-nbctl --may-exist ls-add ls1

# Logical port for vm1
sudo ovn-nbctl --may-exist lsp-add ls1 ls1-vm1

sudo ovn-nbctl lsp-set-addresses ls1-vm1 \
    "00:00:00:00:01:10 10.0.1.10"

sudo ovn-nbctl lsp-set-port-security ls1-vm1 \
    "00:00:00:00:01:10 10.0.1.10"

# Logical port for vm2
sudo ovn-nbctl --may-exist lsp-add ls1 ls1-vm2

sudo ovn-nbctl lsp-set-addresses ls1-vm2 \
    "00:00:00:00:01:20 10.0.1.20"

sudo ovn-nbctl lsp-set-port-security ls1-vm2 \
    "00:00:00:00:01:20 10.0.1.20"

echo "Logical network configured successfully."

sudo ovn-nbctl show