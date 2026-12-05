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
        [ -f "$f" ] || touch "$f"
    done
    if [ ! -f "$COUNTERS_FILE" ]; then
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

    # check the shape YYYY-MM-DD
    case "$d" in
        [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
        *) return 1 ;;
    esac

    # check that the date really exists
    if [ "$(date -d "$d" +%F 2>/dev/null)" = "$d" ]; then
        return 0
    else
        return 1
    fi
}

# ---------------------------------------------------------
# set_today [OPTION_DATE]  [DONE]
#   Sets the global TODAY (Rule 3.1): -t value, then the
#   TODAY environment variable, then the real date.
#   Invalid date -> message on stderr, exit 2.
# ---------------------------------------------------------
set_today() {
    local opt_date="$1"
    if [ -n "$opt_date" ]; then
        TODAY="$opt_date"
    elif [ -z "$TODAY" ]; then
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
    if [ "$#" -ne 2 ]; then
        echo "Error: days_between requires exactly 2 arguments." >&2
        return 1
    fi
    local from="$1"
    local to="$2"
    if ! is_valid_date "$from" || ! is_valid_date "$to"; then
        echo "Error: invalid date(s) provided to days_between." >&2
        return 1
    fi
    local from_s=$(date -u -d "$from" +%s)
    local to_s=$(date -u -d "$to" +%s)
    local diff_seconds=$((to_s - from_s))

    local diff_days=$((diff_seconds / 86400))
    echo "$diff_days"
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
    if [ "$#" -ne 2 ]; then
        echo "Error: add_period requires exactly 2 arguments." >&2
        return 1
    fi
    local date="$1"
    local recurrence="$2"

    if ! is_valid_date "$date"; then
        echo "Error: invalid date provided to add_period." >&2
        return 1
    fi

    case "$recurrence" in
        daily)
            date -d "$date +1 day" +%F
            ;;
        weekly)
            date -d "$date +7 days" +%F
            ;;
        monthly)
            # the day of the month (for example 31)
            local day=$(date -d "$date" +%d)
            # day 1 of the same month, so adding a month never jumps too far
            local first_day=$(echo "$date" | cut -d'-' -f1,2)-01
            # the next month and its year
            local next_month=$(date -d "$first_day +1 month" +%m)
            local year=$(date -d "$first_day +1 month" +%Y)

            # same day in the next month
            local new_date="$year-$next_month-$day"
            # if this day does not exist (like 02-31), take the last day of the month
            if ! is_valid_date "$new_date"; then
                new_date=$(date -d "$year-$next_month-01 +1 month -1 day" +%F)
            fi
            echo "$new_date"
            ;;
        *)
            echo "Error: invalid recurrence value '$recurrence'." >&2
            return 1
            ;;
    esac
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
    local input="$1"
    shift

    # make the user input small letters
    local small_input=$(echo "$input" | tr '[A-Z]' '[a-z]')

    for allowed in "$@"
    do
        # make the allowed value small letters too
        local small_allowed=$(echo "$allowed" | tr '[A-Z]' '[a-z]')

        if [ "$small_input" = "$small_allowed" ]; then
            echo "$allowed"
            return 0
        fi
    done

    # no allowed value matched
    return 1
}

# ---------------------------------------------------------
# is_valid_text TEXT  [Mohammed]
#   Returns 0 if TEXT is not empty and has no '|' character.
#   (Used for task titles and project names.)
# ---------------------------------------------------------
is_valid_text() {
    local text="$1"

    # the text must not be empty
    if [ -z "$text" ]; then
        return 1
    fi

    # the text must not have the | character
    case "$text" in
        *"|"*) return 1 ;;
    esac

    return 0
}

# ---------------------------------------------------------
# is_valid_word WORD  [Mohammed]
#   Returns 0 if WORD is one word made of letters only.
#   (Used for category and owner.)
# ---------------------------------------------------------
is_valid_word() {
    local word="$1"

    # one word, letters only (from start to end)
    if echo "$word" | grep '^[A-Za-z][A-Za-z]*$' > /dev/null; then
        return 0
    else
        return 1
    fi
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
    local file="$1"
    local temp

    temp=$(mktemp "$DATA_DIR/.tmp.XXXXXX") || return 1

    if cat > "$temp"; then
        if mv -- "$temp" "$file"; then
            return 0
        fi
    fi

    rm -f -- "$temp"
    return 1
}

# ---------------------------------------------------------
# next_id TYPE  [Tamer]
#   TYPE is P (project) or T (task).
#   Reads counters.txt, adds 1, saves it back with safe_write,
#   and prints the new zero-padded ID (P004, T017, ...).
# ---------------------------------------------------------
next_id() {
    local type="$1"
    local project
    local task
    local number

    project=$(grep '^LAST_PROJECT=' "$COUNTERS_FILE" | cut -d'=' -f2)
    task=$(grep '^LAST_TASK=' "$COUNTERS_FILE" | cut -d'=' -f2)

    project=${project:-0}
    task=${task:-0}

    case "$type" in
        P)
            project=$((project + 1))
            number="$project"
            ;;
        T)
            task=$((task + 1))
            number="$task"
            ;;
        *)
            return 1
            ;;
    esac

    printf 'LAST_PROJECT=%s\nLAST_TASK=%s\n' \
        "$project" "$task" | safe_write "$COUNTERS_FILE" || return 1

    printf '%s%03d\n' "$type" "$number"
}

# ---------------------------------------------------------
# log_action ACTION ID DETAILS  [Tamer]
#   Appends one line to activity.log:
#   [YYYY-MM-DD HH:MM:SS] ACTION ID - DETAILS
#   ACTION: ADD_PROJECT ARCHIVE_PROJECT ADD_TASK UPDATE
#           STATUS RECUR DELETE
# ---------------------------------------------------------
log_action() {
    local action="$1"
    local id="$2"
    local details="$3"

    printf '[%s] %s %s - %s\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" \
        "$action" "$id" "$details" >> "$ACTIVITY_LOG"
}

# ---------------------------------------------------------
# confirm QUESTION  [Tamer]
#   Asks "QUESTION (y/N): ". Returns 0 only for y or Y.
#   Anything else (including Enter) means No -> returns 1.
# ---------------------------------------------------------
confirm() {
    local question="$1"
    local answer

    IFS= read -r -p "$question (y/N): " answer || return 1

    case "$answer" in
        y|Y)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}


# =========================================================
# 5. DATA ACCESS HELPERS  [Both - write them together]
# =========================================================

# ---------------------------------------------------------
# ---------------------------------------------------------
# get_task_line TASK_ID
#   prints the whole line of the task (nothing if not found)
# ---------------------------------------------------------
get_task_line() {
    local id="$1"

    # the ID must look like T followed by digits
    if ! echo "$id" | grep '^T[0-9][0-9]*$' > /dev/null; then
        return 1
    fi

    # the line that starts with the ID and then |
    grep "^$id|" "$TASKS_FILE"
}

# ---------------------------------------------------------
# get_task_field TASK_ID FIELD_NUMBER
#   prints one field of the task, for example the status
# ---------------------------------------------------------
get_task_field() {
    local id="$1"
    local field="$2"

    get_task_line "$id" | cut -d'|' -f"$field"
}

# ---------------------------------------------------------
# task_exists TASK_ID
#   returns 0 if the task is in tasks.txt
# ---------------------------------------------------------
task_exists() {
    local id="$1"

    if get_task_line "$id" > /dev/null; then
        return 0
    else
        return 1
    fi
}

# ---------------------------------------------------------
# project_exists PROJECT_ID
#   returns 0 if the project is in projects.txt
# ---------------------------------------------------------
project_exists() {
    local id="$1"

    # the ID must look like P followed by digits
    if ! echo "$id" | grep '^P[0-9][0-9]*$' > /dev/null; then
        return 1
    fi

    if grep "^$id|" "$PROJECTS_FILE" > /dev/null; then
        return 0
    else
        return 1
    fi
}

# ---------------------------------------------------------
# project_is_active PROJECT_ID
#   returns 0 if the project exists and its status is Active
# ---------------------------------------------------------
project_is_active() {
    local id="$1"

    if ! project_exists "$id"; then
        return 1
    fi

    local status=$(grep "^$id|" "$PROJECTS_FILE" | cut -d'|' -f"$P_STATUS")
    if [ "$status" = "Active" ]; then
        return 0
    else
        return 1
    fi
}

# ---------------------------------------------------------
# blocking_tasks TASK_ID
#   Prints (one per line) the IDs in DEPENDS_ON of TASK_ID
#   that are NOT Completed. Prints nothing if none.
# ---------------------------------------------------------
blocking_tasks() {
   local id="$1"
   local depends

   depends=$(get_task_field "$id" "$T_DEPENDS")

    # no dependencies
    if [ -z "$depends" ] || [ "$depends" = "-" ]; then
        return 0
    fi

    # check each dependency
    for dep in $(echo "$depends" | tr ',' ' '); do
        if task_exists "$dep"; then
            local status=$(get_task_field "$dep" "$T_STATUS")
            if [ "$status" != "Completed" ]; then
                echo "$dep"
            fi
        fi
    done
}

# ---------------------------------------------------------
# is_blocked TASK_ID
#   Returns 0 if the task is not Completed and at least one
#   of its dependencies is not Completed (Rule 3.4).
# ---------------------------------------------------------
is_blocked() {
    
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
manage_projects() {
    local choice name owner id status count

    echo "1) Add Project"
    echo "2) List Projects"
    echo "3) Archive Project"
    echo "0) Back"

    IFS= read -r -p "Choose: " choice

    case "$choice" in
        1)
            while true; do
                IFS= read -r -p "Project name: " name || return

                if is_valid_text "$name"; then
                    break
                fi

                echo "Invalid project name."
            done

            while true; do
                IFS= read -r -p "Owner: " owner || return

                if is_valid_word "$owner"; then
                    break
                fi

                echo "Owner must contain letters only."
            done

            id=$(next_id P) || return 1

            {
                cat "$PROJECTS_FILE"
                printf '%s|%s|%s|%s|Active\n' \
                    "$id" "$name" "$owner" "$TODAY"
            } | safe_write "$PROJECTS_FILE" || return 1

            log_action "ADD_PROJECT" "$id" "$name"
            echo "Project added: $id"
            ;;

        2)
            printf '%-8s %-25s %-15s %-12s %-10s %s\n' \
                "ID" "Name" "Owner" "Created" "Status" "Tasks"

            while IFS='|' read -r id name owner created status; do
                [ -z "$id" ] && continue

                count=$(awk -F'|' -v id="$id" \
                    '$2 == id {n++} END {print n+0}' \
                    "$TASKS_FILE")

                printf '%-8s %-25s %-15s %-12s %-10s %s\n' \
                    "$id" "$name" "$owner" \
                    "$created" "$status" "$count"
            done < "$PROJECTS_FILE"
            ;;

        3)
            while true; do
                IFS= read -r -p "Project ID: " id || return

                if project_exists "$id"; then
                    break
                fi

                echo "Project does not exist."
            done

            if ! project_is_active "$id"; then
                echo "Project is already archived."
                return
            fi

            count=$(awk -F'|' -v id="$id" \
                '$2 == id && $5 != "Completed" {n++}
                 END {print n+0}' "$TASKS_FILE")

            if [ "$count" -gt 0 ]; then
                echo "Cannot archive: unfinished tasks exist."
                return
            fi

            if confirm "Archive project $id?"; then
                awk -F'|' -v OFS='|' -v id="$id" \
                    '$1 == id {$5="Archived"} {print}' \
                    "$PROJECTS_FILE" |
                    safe_write "$PROJECTS_FILE" || return 1

                log_action "ARCHIVE_PROJECT" "$id" \
                    "Active -> Archived"

                echo "Project archived."
            else
                echo "Cancelled."
            fi
            ;;

        0)
            return
            ;;

        *)
            echo "Invalid choice."
            ;;
    esac
}
# 2. Add Task: read and validate all fields, show new ID  [Mohammed]
add_task() { 
    while true; do
        IFS= read -r -p "Project ID: " project || return

        project=$(echo "$project" | tr '[a-z]' '[A-Z]')
        if project_is_active "$project"; then
            break
        fi

        echo "Error: project '$project' does not exist or is Archived."
    done

    while true; do
        IFS= read -r -p "Title: " title || return

        if is_valid_text "$title"; then
            break
        fi

        echo "Error: title must not be empty and cannot contain '|'."
    done

    while true; do
        IFS= read -r -p "Priority (High/Medium/Low): " priority || return

        priority=$(normalize_value "$priority" High Medium Low)
        if [ $? -eq 0 ]; then
            break
        fi

        echo "Error: priority must be High, Medium, or Low."
    done


    while true; do
        IFS= read -r -p "Due date (YYYY-MM-DD): " due || return

        if ! is_valid_date "$due"; then
            echo "Error: due date must be a valid date in YYYY-MM-DD format."
    
        elif [ "$(days_between "$TODAY" "$due")" -lt 0 ]; then
            echo "Error: due date cannot be in the past."
        else
            break
        fi 

    done

    while true; do
        IFS= read -r -p "Category: " category || return

        if is_valid_word "$category"; then
            break
        fi

        echo "Error: category must be a single word with letters only."
    done

       while true; do
        IFS= read -r -p "Dependencies (e.g. T001,T002 or -): " depends || return

        # remove spaces and make letters capital (t001, T002 -> T001,T002)
        depends=$(echo "$depends" | tr -d ' ' | tr '[a-z]' '[A-Z]')

        # no dependencies
        if [ -z "$depends" ] || [ "$depends" = "-" ]; then
            depends="-"
            break
        fi

        # check every ID in the list
        valid=true
        for dep in $(echo "$depends" | tr ',' ' '); do
            if ! task_exists "$dep"; then
                echo "Error: dependency '$dep' does not exist."
                valid=false
                break
            fi
        done

        if [ "$valid" = "true" ]; then
            break
        fi
    done

        # recurrence: none, daily, weekly or monthly
    while true; do
        IFS= read -r -p "Recurrence (none/daily/weekly/monthly): " recur || return

        recur=$(normalize_value "$recur" none daily weekly monthly)
        if [ "$?" -eq 0 ]; then
            break
        fi

        echo "Error: recurrence must be none, daily, weekly or monthly."
    done

        # save: new ID, add the line to tasks.txt, write to the log
    id=$(next_id T) || return 1

    {
        cat "$TASKS_FILE"
        printf '%s|%s|%s|%s|Pending|%s|%s|%s|%s|%s|-\n' \
            "$id" "$project" "$title" "$priority" "$due" \
            "$category" "$depends" "$recur" "$TODAY"
    } | safe_write "$TASKS_FILE" || return 1

    log_action "ADD_TASK" "$id" "\"$title\" added to $project"
    echo "Task added: $id"
    


    }

# 3. Update Task: title / priority / due date / category  [Tamer]
#    Not for Completed tasks. Log shows old -> new value.
update_task() {
    local id choice field old new field_name

    while true; do
        IFS= read -r -p "Task ID: " id || return

        if task_exists "$id"; then
            break
        fi

        echo "Task does not exist."
    done

    if [ "$(get_task_field "$id" "$T_STATUS")" = "Completed" ]; then
        echo "Completed tasks cannot be updated."
        return
    fi

    echo "1) Title"
    echo "2) Priority"
    echo "3) Due Date"
    echo "4) Category"

    IFS= read -r -p "Choose field: " choice || return

    case "$choice" in
        1)
            field="$T_TITLE"
            field_name="Title"

            while true; do
                IFS= read -r -p "New title: " new || return

                if is_valid_text "$new"; then
                    break
                fi

                echo "Invalid title."
            done
            ;;

        2)
            field="$T_PRIORITY"
            field_name="Priority"

            while true; do
                IFS= read -r -p "New priority: " new || return

                if new=$(normalize_value "$new" High Medium Low); then
                    break
                fi

                echo "Invalid priority."
            done
            ;;

        3)
            field="$T_DUE"
            field_name="Due Date"

            while true; do
                IFS= read -r -p "New due date: " new || return

                if is_valid_date "$new"; then
                    break
                fi

                echo "Invalid date."
            done
            ;;

        4)
            field="$T_CATEGORY"
            field_name="Category"

            while true; do
                IFS= read -r -p "New category: " new || return

                if is_valid_word "$new"; then
                    break
                fi

                echo "Invalid category."
            done
            ;;

        *)
            echo "Invalid choice."
            return
            ;;
    esac

    old=$(get_task_field "$id" "$field")

    if [ "$old" = "$new" ]; then
        echo "No changes made."
        return
    fi

    NEW_VALUE="$new" awk -F'|' -v OFS='|' -v id="$id" -v field="$field" '
        $1 == id {
            $field = ENVIRON["NEW_VALUE"]
        }
        {print}
    ' "$TASKS_FILE" | safe_write "$TASKS_FILE" || return 1

    log_action "UPDATE" "$id" "$field_name: $old -> $new"

    echo "Task updated successfully."
}

# 4. Change Task Status: forward only, dependencies,  [Mohammed]
#    recurrence (new task + STATUS and RECUR log lines).
change_status() { 
    a,
 }

# 5. Delete Task: refuse if other tasks depend on it, ask y/N  [Tamer]
delete_task() {
    local id dependents

    while true; do
        IFS= read -r -p "Task ID: " id || return

        if task_exists "$id"; then
            break
        fi

        echo "Task does not exist."
    done

    dependents=$(awk -F'|' -v id="$id" '
        {
            n = split($8, deps, ",")

            for (i = 1; i <= n; i++) {
                if (deps[i] == id) {
                    print $1
                    break
                }
            }
        }
    ' "$TASKS_FILE")

    if [ -n "$dependents" ]; then
        echo "Cannot delete $id."
        echo "The following tasks depend on it:"
        echo "$dependents"
        return
    fi

    if ! confirm "Delete task $id?"; then
        return
    fi

    awk -F'|' -v id="$id" '$1 != id' "$TASKS_FILE" |
        safe_write "$TASKS_FILE" || return 1

    log_action "DELETE" "$id" "Task deleted"

    echo "Task deleted successfully."
}
# 6. List Tasks: aligned columns, sort by priority then due,  [Tamer]
#    optional project/status filter, mark [BLOCKED].
list_tasks() {
    local project status

    while true; do
        IFS= read -r -p "Project ID (Enter for all): " project || return

        if [ -z "$project" ] || project_exists "$project"; then
            break
        fi

        echo "Unknown project."
    done

    while true; do
        IFS= read -r -p "Status (Enter for all): " status || return

        if [ -z "$status" ]; then
            break
        fi

        if status=$(normalize_value "$status" Pending In-Progress Completed); then
            break
        fi

        echo "Invalid status."
    done

    awk -F'|' -v p="$project" -v s="$status" '
        (p == "" || $2 == p) && (s == "" || $5 == s)
    ' "$TASKS_FILE" | display_tasks
}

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
    if [ "$#" -gt 0 ]; then
        parse_options "$@"          # command-line mode (never returns)
    fi
    set_data_paths
    set_today ""
    init_data_dir
    run_menu
}

main "$@"