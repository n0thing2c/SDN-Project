#!/usr/bin/env bash

restore_error() {
    echo "Restore failed: $*" >&2
    exit 1
}

begin_restore() {
    [[ $EUID -eq 0 ]] || restore_error "Run with sudo: sudo bash $1"

    restore_node=$(hostname -s)
    case "$restore_node" in
        central|host1|host2) ;;
        *) restore_error "Unexpected hostname: $restore_node (expected central, host1 or host2)" ;;
    esac

    runtime_dir=/run/sdn-lab
    install -d -m 0755 "$runtime_dir"
    exec {restore_lock_fd}>"$runtime_dir/restore.lock"
    flock -n "$restore_lock_fd" || restore_error "Another restore is running on $restore_node."
}

ovn_set_contains() {
    awk -v value="$2" '
        {
            gsub(/\[|\]|,/, " ")
            for (i = 1; i <= NF; i++) {
                if ($i == value) found = 1
            }
        }
        END { exit !found }
    ' <<< "$1"
}

namespace_listeners() {
    local namespace=$1 port=$2
    ip netns exec "$namespace" ss -H -ltnp "sport = :$port"
}

http_ready() {
    local namespace=$1 address=$2 expected_body=$3 response
    local -a curl_args=(--noproxy '*' --fail --silent --max-time 2)

    if [[ -z "$expected_body" ]]; then
        response=$(ip netns exec "$namespace" curl "${curl_args[@]}" \
            --output /dev/null --write-out '%{http_code}' "http://$address/") || return 1
        [[ "$response" == 200 ]]
    else
        response=$(ip netns exec "$namespace" curl "${curl_args[@]}" "http://$address/") || return 1
        [[ "$response" == "$expected_body" ]]
    fi
}

start_namespace_service() {
    local unit=$1 namespace=$2
    shift 2
    systemd-run --quiet --collect --unit="$unit" --service-type=exec \
        "$(command -v ip)" netns exec "$namespace" "$@" ||
        restore_error "Could not start $unit. Check journalctl -u $unit."
}

restore_http_service() {
    local namespace=$1 address=$2 body=$3 listeners attempt
    local unit="sdn-lab-$1-http.service" directory="$runtime_dir/$1-www"

    if http_ready "$namespace" "$address" "$body"; then
        echo "$namespace HTTP/80 already responds."
        return
    fi

    listeners=$(namespace_listeners "$namespace" 80) ||
        restore_error "Could not inspect TCP/80 in $namespace."
    if [[ -n "$listeners" ]]; then
        restore_error "$namespace TCP/80 is already in use but the expected HTTP response is missing: $listeners"
    fi

    if ! systemctl is-active --quiet "$unit"; then
        install -d -m 0755 "$directory"
        printf '%s\n' "${body:-served by $namespace}" > "$directory/index.html"
        start_namespace_service "$unit" "$namespace" python3 -m http.server 80 --directory "$directory"
    fi

    for ((attempt=0; attempt<10; attempt++)); do
        if http_ready "$namespace" "$address" "$body"; then
            echo "$namespace HTTP/80 is ready."
            return
        fi
        sleep 0.5
    done
    restore_error "$namespace HTTP/80 did not respond as expected. Check journalctl -u $unit."
}

restore_vm3_tcp_listener() {
    local unit=sdn-lab-vm3-tcp2222.service listeners attempt
    local netcat_process='"(nc([.]openbsd|[.]traditional)?|netcat)"'

    listeners=$(namespace_listeners vm3 2222) ||
        restore_error "Could not inspect TCP/2222 in vm3."
    if [[ "$listeners" =~ $netcat_process ]]; then
        echo "vm3 netcat TCP/2222 is already listening."
        return
    fi
    if [[ -n "$listeners" ]]; then
        restore_error "vm3 TCP/2222 is already in use by another process: $listeners"
    fi

    if ! systemctl is-active --quiet "$unit"; then
        start_namespace_service "$unit" vm3 nc -lk 2222
    fi

    for ((attempt=0; attempt<10; attempt++)); do
        listeners=$(namespace_listeners vm3 2222) ||
            restore_error "Could not inspect TCP/2222 in vm3."
        if [[ "$listeners" =~ $netcat_process ]]; then
            echo "vm3 netcat TCP/2222 is ready."
            return
        fi
        sleep 0.5
    done
    restore_error "vm3 netcat TCP/2222 did not start. Check journalctl -u $unit."
}
