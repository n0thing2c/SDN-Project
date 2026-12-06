#!/usr/bin/env bash

set -euo pipefail

if [[ "$(hostname -s)" != "host2" ]]; then
    echo "Error: Run this script on host2."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "$SCRIPT_DIR/add-vm.sh" \
    vm2 \
    ls1-vm2 \
    00:00:00:00:01:20 \
    10.0.1.20/24 \
    10.0.1.1