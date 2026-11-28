#!/bin/bash
# =========================================================
# Task & Project Manager - ENCS3130 Linux Lab
# Students: mohammed taha - 1240040, tamer shehadeh - 1241215
# =========================================================
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"

is_valid_date() {
    local d="$1"
    [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [[ "$(date -d "$d" +%F 2>/dev/null)" == "$d" ]]
}

set_today() {
    local opt_date="$1"
    if [[ -n "$opt_date" ]]; then
        TODAY="$opt_date"
    elif [[ -z "$TODAY" ]]; then
        TODAY="$(date +%F)"
    fi
    if ! is_valid_date "$TODAY"; then
        echo "Error: invalid reference date: $TODAY" >&2
        exit 2
    fi
}

init_data_dir() {
    mkdir -p "$DATA_DIR"
    local f
    for f in projects.txt tasks.txt activity.log notifications.log; do
        [[ -f "$DATA_DIR/$f" ]] || touch "$DATA_DIR/$f"
    done
    if [[ ! -f "$DATA_DIR/counters.txt" ]]; then
        printf 'LAST_PROJECT=0\nLAST_TASK=0\n' > "$DATA_DIR/counters.txt"
    fi
}

main() {
    set_today ""
    init_data_dir
    echo "Today is: $TODAY"
    echo "Data dir: $DATA_DIR"
}

main "$@"
