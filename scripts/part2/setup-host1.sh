#!/usr/bin/env bash

set -euo pipefail

if [[ "$(hostname -s)" != "host1" ]]; then
    echo "Error: Run this script on host1."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "$SCRIPT_DIR/add-vm.sh" \
    vm1 \
    ls1-vm1 \
    00:00:00:00:01:10 \
    10.0.1.10/24 \
    10.0.1.1