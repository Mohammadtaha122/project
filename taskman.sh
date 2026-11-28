#!/bin/bash
# =========================================================
# Task & Project Manager - ENCS3130 Linux Lab
# Students: mohammed taha - 1240040, tamer shehadeh - 1241215
# =========================================================
#
# Owner tags used below:
#   [Mohammed] [Tamer] [Both]  -> who writes the function
#   [DONE]                     -> already implemented
#
# Every "TODO" function currently prints "Not implemented yet".
# Replace its body with the real code, keep its name and its
# inputs/outputs exactly as described in the comment above it,
# so the other partner can use it before it is finished.
# =========================================================

# ---------------------------------------------------------
# Global settings
# ---------------------------------------------------------
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"          # can be changed by -f

PROJECTS_FILE=""                     # set by set_data_paths
TASKS_FILE=""
COUNTERS_FILE=""
ACTIVITY_LOG=""
NOTIFY_LOG=""

# Field numbers in tasks.txt (use these instead of raw numbers)
T_ID=1; T_PROJECT=2; T_TITLE=3; T_PRIORITY=4; T_STATUS=5; T_DUE=6
T_CATEGORY=7; T_DEPENDS=8; T_RECUR=9; T_CREATED=10; T_COMPLETED=11

# Field numbers in projects.txt
P_ID=1; P_NAME=2; P_OWNER=3; P_CREATED=4; P_STATUS=5

# Small helper used by every function that is not written yet
not_implemented() {
    echo "[$1] Not implemented yet."
}


# =========================================================
# 1. SETUP HELPERS
# =========================================================

# ---------------------------------------------------------
# set_data_paths  [DONE]
#   Builds the full paths of all data files from DATA_DIR.
#   Call it again if DATA_DIR changes (option -f).
# ---------------------------------------------------------
set_data_paths() {
    PROJECTS_FILE="$DATA_DIR/projects.txt"
    TASKS_FILE="$DATA_DIR/tasks.txt"
    COUNTERS_FILE="$DATA_DIR/counters.txt"
    ACTIVITY_LOG="$DATA_DIR/activity.log"
    NOTIFY_LOG="$DATA_DIR/notifications.log"
}

# ---------------------------------------------------------
# init_data_dir  [DONE]
#   Creates the data directory and any missing file (empty).
# ---------------------------------------------------------
init_data_dir() {
    mkdir -p "$DATA_DIR"
    local f
    for f in "$PROJECTS_FILE" "$TASKS_FILE" "$ACTIVITY_LOG" "$NOTIFY_LOG"; do
        [[ -f "$f" ]] || touch "$f"
    done
    if [[ ! -f "$COUNTERS_FILE" ]]; then
        printf 'LAST_PROJECT=0\nLAST_TASK=0\n' > "$COUNTERS_FILE"
    fi
}


# =========================================================
# 2. DATE HELPERS
# =========================================================

# ---------------------------------------------------------
# is_valid_date DATE  [DONE]
#   Returns 0 if DATE is YYYY-MM-DD and a real calendar date.
# ---------------------------------------------------------
is_valid_date() {
    local d="$1"
    [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
    [[ "$(date -d "$d" +%F 2>/dev/null)" == "$d" ]]
}

# ---------------------------------------------------------
# set_today [OPTION_DATE]  [DONE]
#   Sets the global TODAY (Rule 3.1): -t value, then the
#   TODAY environment variable, then the real date.
#   Invalid date -> message on stderr, exit 2.
# ---------------------------------------------------------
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

# ---------------------------------------------------------
# days_between FROM TO  [Mohammed]
#   Prints the number of days from FROM to TO (TO - FROM).
#   Example: days_between 2026-11-22 2026-11-24  -> 2
#            days_between 2026-11-24 2026-11-22  -> -2
# ---------------------------------------------------------
days_between() {
    not_implemented "days_between"
}

# ---------------------------------------------------------
# add_period DATE RECURRENCE  [Mohammed]
#   Prints DATE shifted by one period (Rule 3.5):
#     daily -> +1 day, weekly -> +7 days,
#     monthly -> same day next month, or the last day of
#                next month if that day does not exist.
#   Example: add_period 2026-01-31 monthly -> 2026-02-28
# ---------------------------------------------------------
add_period() {
    not_implemented "add_period"
}


# =========================================================
# 3. VALIDATION HELPERS
# =========================================================

# ---------------------------------------------------------
# normalize_value VALUE ALLOWED1 ALLOWED2 ...  [Mohammed]
#   Case-insensitive match of VALUE against the allowed list.
#   Prints the allowed value in its exact form and returns 0,
#   or returns 1 if there is no match.
#   Example: normalize_value "high" High Medium Low -> High
#            normalize_value "in-progress" Pending In-Progress Completed
# ---------------------------------------------------------
normalize_value() {
    not_implemented "normalize_value"
    return 1
}

# ---------------------------------------------------------
# is_valid_text TEXT  [Mohammed]
#   Returns 0 if TEXT is not empty and has no '|' character.
#   (Used for task titles and project names.)
# ---------------------------------------------------------
is_valid_text() {
    not_implemented "is_valid_text"
    return 1
}

# ---------------------------------------------------------
# is_valid_word WORD  [Mohammed]
#   Returns 0 if WORD is one word made of letters only.
#   (Used for category and owner.)
# ---------------------------------------------------------
is_valid_word() {
    not_implemented "is_valid_word"
    return 1
}


# =========================================================
# 4. FILE / ID / LOG HELPERS
# =========================================================

# ---------------------------------------------------------
# safe_write FILE  [Tamer]
#   Reads the NEW full content of FILE from standard input,
#   writes it to a temp file created INSIDE the data dir
#   (mktemp "$DATA_DIR/.tmp.XXXXXX"), then mv's it over FILE.
#   Returns non-zero (and leaves FILE untouched) on failure.
#   Example: awk ... "$TASKS_FILE" | safe_write "$TASKS_FILE"
# ---------------------------------------------------------
safe_write() {
    not_implemented "safe_write"
    return 1
}

# ---------------------------------------------------------
# next_id TYPE  [Tamer]
#   TYPE is P (project) or T (task).
#   Reads counters.txt, adds 1, saves it back with safe_write,
#   and prints the new zero-padded ID (P004, T017, ...).
# ---------------------------------------------------------
next_id() {
    not_implemented "next_id"
    return 1
}

# ---------------------------------------------------------
# log_action ACTION ID DETAILS  [Tamer]
#   Appends one line to activity.log:
#   [YYYY-MM-DD HH:MM:SS] ACTION ID - DETAILS
#   ACTION: ADD_PROJECT ARCHIVE_PROJECT ADD_TASK UPDATE
#           STATUS RECUR DELETE
# ---------------------------------------------------------
log_action() {
    not_implemented "log_action"
}

# ---------------------------------------------------------
# confirm QUESTION  [Tamer]
#   Asks "QUESTION (y/N): ". Returns 0 only for y or Y.
#   Anything else (including Enter) means No -> returns 1.
# ---------------------------------------------------------
confirm() {
    not_implemented "confirm"
    return 1
}


# =========================================================
# 5. DATA ACCESS HELPERS  [Both - write them together]
# =========================================================

# ---------------------------------------------------------
# get_task_line TASK_ID
#   Prints the full line of the task from tasks.txt
#   (nothing if it does not exist).
# ---------------------------------------------------------
get_task_line() {
    not_implemented "get_task_line"
}

# ---------------------------------------------------------
# get_task_field TASK_ID FIELD_NUMBER
#   Prints one field of the task. Use the T_* constants.
#   Example: get_task_field T004 "$T_STATUS" -> Pending
# ---------------------------------------------------------
get_task_field() {
    not_implemented "get_task_field"
}

# ---------------------------------------------------------
# task_exists TASK_ID      -> returns 0 if the task exists
# project_exists PROJECT_ID -> returns 0 if the project exists
# project_is_active PROJECT_ID -> returns 0 if it is Active
# ---------------------------------------------------------
task_exists() {
    not_implemented "task_exists"
    return 1
}

project_exists() {
    not_implemented "project_exists"
    return 1
}

project_is_active() {
    not_implemented "project_is_active"
    return 1
}

# ---------------------------------------------------------
# blocking_tasks TASK_ID
#   Prints (one per line) the IDs in DEPENDS_ON of TASK_ID
#   that are NOT Completed. Prints nothing if none.
# ---------------------------------------------------------
blocking_tasks() {
    not_implemented "blocking_tasks"
}

# ---------------------------------------------------------
# is_blocked TASK_ID
#   Returns 0 if the task is not Completed and at least one
#   of its dependencies is not Completed (Rule 3.4).
# ---------------------------------------------------------
is_blocked() {
    not_implemented "is_blocked"
    return 1
}

# ---------------------------------------------------------
# dependents_of TASK_ID
#   Prints (one per line) the IDs of all tasks that list
#   TASK_ID in their DEPENDS_ON field.
# ---------------------------------------------------------
dependents_of() {
    not_implemented "dependents_of"
}


# =========================================================
# 6. SERVICES (one function per menu item)
# =========================================================

# ---------------------------------------------------------
# startup_alert  [Mohammed]
#   Before the first menu: prints
#   "*** N task(s) OVERDUE, M task(s) due within 2 days. ... ***"
#   Prints nothing if both are 0.
# ---------------------------------------------------------
startup_alert() {
    : # TODO - prints nothing for now
}

# 1. Manage Projects: add / list (with task count) / archive  [Tamer]
#    Archive only if all its tasks are Completed, ask y/N.
manage_projects() { not_implemented "Manage Projects"; }

# 2. Add Task: read and validate all fields, show new ID  [Mohammed]
add_task() { not_implemented "Add Task"; }

# 3. Update Task: title / priority / due date / category  [Tamer]
#    Not for Completed tasks. Log shows old -> new value.
update_task() { not_implemented "Update Task"; }

# 4. Change Task Status: forward only, dependencies,  [Mohammed]
#    recurrence (new task + STATUS and RECUR log lines).
change_status() { not_implemented "Change Task Status"; }

# 5. Delete Task: refuse if other tasks depend on it, ask y/N  [Tamer]
delete_task() { not_implemented "Delete Task"; }

# 6. List Tasks: aligned columns, sort by priority then due,  [Tamer]
#    optional project/status filter, mark [BLOCKED].
list_tasks() { not_implemented "List Tasks"; }

# 7. Search Tasks: by title keyword / category / priority + count  [Tamer]
search_tasks() { not_implemented "Search Tasks"; }

# 8. Deadline View: Overdue / Due Today / Next 7 Days  [Mohammed]
deadline_view() { not_implemented "Deadline View"; }

# 9. Blocked Tasks Report: each blocked task + its blockers  [Mohammed]
blocked_report() { not_implemented "Blocked Tasks Report"; }

# 10. Project Progress Report: counts, %, [#####-----], overdue  [Mohammed]
progress_report() { not_implemented "Project Progress Report"; }

# 11. Statistics Summary  [Tamer]
statistics_summary() { not_implemented "Statistics Summary"; }

# 12. Export Completed Tasks to completed_YYYY-MM-DD.txt  [Mohammed]
export_completed() { not_implemented "Export Completed Tasks"; }

# 13. Activity History: last N lines, or by project/task ID  [Tamer]
activity_history() { not_implemented "Activity History"; }


# =========================================================
# 7. MENU
# =========================================================

# ---------------------------------------------------------
# show_menu  [Both]
#   Prints the list of services.
# ---------------------------------------------------------
show_menu() {
    echo
    echo "================ Task & Project Manager ($TODAY) ================"
    echo " 1) Manage Projects          8) Deadline View"
    echo " 2) Add Task                 9) Blocked Tasks Report"
    echo " 3) Update Task             10) Project Progress Report"
    echo " 4) Change Task Status      11) Statistics Summary"
    echo " 5) Delete Task             12) Export Completed Tasks"
    echo " 6) List Tasks              13) Activity History"
    echo " 7) Search Tasks             0) Exit"
    echo "=================================================================="
}

# ---------------------------------------------------------
# run_menu  [Both]
#   Shows the alert once, then loops on the menu until 0.
# ---------------------------------------------------------
run_menu() {
    local choice
    startup_alert
    while true; do
        show_menu
        IFS= read -r -p "Choose a service: " choice || exit 0
        case "$choice" in
            1)  manage_projects ;;
            2)  add_task ;;
            3)  update_task ;;
            4)  change_status ;;
            5)  delete_task ;;
            6)  list_tasks ;;
            7)  search_tasks ;;
            8)  deadline_view ;;
            9)  blocked_report ;;
            10) progress_report ;;
            11) statistics_summary ;;
            12) export_completed ;;
            13) activity_history ;;
            0)  echo "Goodbye."; exit 0 ;;
            *)  echo "Invalid choice: '$choice'. Enter a number from 0 to 13." ;;
        esac
    done
}


# =========================================================
# 8. COMMAND-LINE MODE
# =========================================================

# ---------------------------------------------------------
# usage  [Tamer]
#   Prints how to use the script.
# ---------------------------------------------------------
usage() {
    echo "Usage: $(basename "$0")                      interactive menu"
    echo "       $(basename "$0") [-f DIR] [-t DATE] -l VIEW | -R | -n"
    echo "       $(basename "$0") -h"
    echo "  VIEW: all, overdue, today, week, blocked"
}

# ---------------------------------------------------------
# list_view VIEW  [Tamer]
#   For -l: prints all / overdue / today / week / blocked.
#   Unknown VIEW -> stderr, exit 2.
# ---------------------------------------------------------
list_view() { not_implemented "list_view $1"; }

# ---------------------------------------------------------
# notify_mode  [Mohammed]
#   For -n (cron): appends OVERDUE / DUE-SOON lines (or one
#   OK line) to notifications.log. Prints nothing. Read-only.
# ---------------------------------------------------------
notify_mode() { not_implemented "notify_mode"; }

# ---------------------------------------------------------
# parse_options "$@"  [Tamer]
#   Uses getopts "hf:t:l:Rn". Rules (Section 5.1):
#   - exactly one action (-l, -R, -n); -f and -t are modifiers
#   - -h alone; errors -> stderr, exit 1
#   Then: set DATA_DIR / set_data_paths / set_today / init_data_dir
#   and run the chosen action, then exit 0.
# ---------------------------------------------------------
parse_options() {
    not_implemented "parse_options"
    exit 1
}


# =========================================================
# 9. MAIN
# =========================================================
main() {
    if [[ $# -gt 0 ]]; then
        parse_options "$@"          # command-line mode (never returns)
    fi
    set_data_paths
    set_today ""
    init_data_dir
    run_menu
}

main "$@"