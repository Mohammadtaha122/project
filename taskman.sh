#!/bin/bash
# =========================================================
# Task & Project Manager - ENCS3130 Linux Lab
# Students: mohammed taha - 1240040, tamer shehadeh - 1241215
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


# =========================================================
# 1. SETUP HELPERS
# =========================================================

# ---------------------------------------------------------
# set_data_paths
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
# init_data_dir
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


# ---------------------------------------------------------
# print_file FILE
#   prints the file and makes sure it ends with a newline,
#   so a new line added after it never sticks to the last line
# ---------------------------------------------------------
print_file() {
    local file="$1"

    cat "$file"
    # the last character is not a newline -> add one
    if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then
        echo
    fi
}


# =========================================================
# 2. DATE HELPERS
# =========================================================

# ---------------------------------------------------------
# is_valid_date DATE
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
# set_today [OPTION_DATE]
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
# days_between FROM TO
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
# add_period DATE RECURRENCE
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
# normalize_value VALUE ALLOWED1 ALLOWED2 ...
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
# is_valid_text TEXT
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
# is_valid_word WORD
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
# safe_write FILE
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
# next_id TYPE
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
# log_action ACTION ID DETAILS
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
# confirm QUESTION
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
# 5. DATA ACCESS HELPERS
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
    local depends dep status

    depends=$(get_task_field "$id" "$T_DEPENDS")

    # no dependencies
    if [ -z "$depends" ] || [ "$depends" = "-" ]; then
        return 0
    fi

    # check each dependency
    for dep in $(echo "$depends" | tr ',' ' '); do
        if task_exists "$dep"; then
            status=$(get_task_field "$dep" "$T_STATUS")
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
    local id="$1"
    local blockers
    local status=$(get_task_field "$id" "$T_STATUS")
    if [ "$status" = "Completed" ]; then
        return 1
    fi

    blockers=$(blocking_tasks "$id")
    if [ -z "$blockers" ]; then
        return 1
    else
        return 0
    fi
}


# ---------------------------------------------------------
# display_tasks
#   reads task lines from standard input and prints them in
#   aligned columns, sorted by priority (High, Medium, Low)
#   then by due date; blocked tasks are marked [BLOCKED]
# ---------------------------------------------------------
display_tasks() {
    local line priority rank sorted
    local id project title status due rest mark

    # put a number in front of each line for its priority,
    # sort by that number and then by the due date (field 7 now),
    # then remove the number again
    sorted=$(while IFS= read -r line || [ -n "$line" ]; do
                 if [ -z "$line" ]; then
                     continue
                 fi
                 priority=$(echo "$line" | cut -d'|' -f4)
                 case "$priority" in
                     High)   rank=1 ;;
                     Medium) rank=2 ;;
                     *)      rank=3 ;;
                 esac
                 printf '%s|%s\n' "$rank" "$line"
             done | sort -t'|' -k1,1n -k7,7 | cut -d'|' -f2-)

    if [ -z "$sorted" ]; then
        echo "No tasks to show."
        return
    fi

    printf '%-6s %-7s %-30s %-8s %-12s %-11s\n' \
        "ID" "Project" "Title" "Priority" "Status" "Due"
    printf '%s\n' "$sorted" | while IFS='|' read -r id project title priority status due rest; do
        mark=""
        if is_blocked "$id"; then
            mark="[BLOCKED]"
        fi
        printf '%-6s %-7s %-30s %-8s %-12s %-11s %s\n' \
            "$id" "$project" "$title" "$priority" "$status" "$due" "$mark"
    done
}


# =========================================================
# 6. SERVICES (one function per menu item)
# =========================================================

# ---------------------------------------------------------
# startup_alert
#   before the first menu: prints how many tasks are overdue
#   and how many are due within the next 2 days
#   (prints nothing if both are 0)
# ---------------------------------------------------------
startup_alert() {
    local id project title priority status due rest days
    local overdue=0
    local soon=0

    while IFS='|' read -r id project title priority status due rest || [ -n "$id" ]; do
        if [ -n "$id" ] && [ "$status" != "Completed" ]; then
            days=$(days_between "$TODAY" "$due")
            if [ "$days" -lt 0 ]; then
                overdue=$((overdue + 1))
            elif [ "$days" -le 2 ]; then
                soon=$((soon + 1))
            fi
        fi
    done < "$TASKS_FILE"

    if [ "$overdue" -gt 0 ] || [ "$soon" -gt 0 ]; then
        echo "*** $overdue task(s) OVERDUE, $soon task(s) due within 2 days. Choose service 8 for details. ***"
    fi
}

# 1. Manage Projects: add / list (with task count) / archive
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
                print_file "$PROJECTS_FILE"
                printf '%s|%s|%s|%s|Active\n' \
                    "$id" "$name" "$owner" "$TODAY"
            } | safe_write "$PROJECTS_FILE" || return 1

            log_action "ADD_PROJECT" "$id" "$name"
            echo "Project added: $id"
            ;;

        2)
            printf '%-8s %-25s %-15s %-12s %-10s %s\n' \
                "ID" "Name" "Owner" "Created" "Status" "Tasks"

            while IFS='|' read -r id name owner created status || [ -n "$id" ]; do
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
                id=$(echo "$id" | tr '[a-z]' '[A-Z]')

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
# ---------------------------------------------------------
# 2. add_task
#   asks for all the fields of a new task, checks each one,
#   saves the task and shows its new ID
# ---------------------------------------------------------
add_task() {
    local project title priority due category depends valid dep recur id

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
        if [ "$?" -eq 0 ]; then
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
        print_file "$TASKS_FILE"
        printf '%s|%s|%s|%s|Pending|%s|%s|%s|%s|%s|-\n' \
            "$id" "$project" "$title" "$priority" "$due" \
            "$category" "$depends" "$recur" "$TODAY"
    } | safe_write "$TASKS_FILE" || return 1

    log_action "ADD_TASK" "$id" "\"$title\" added to $project"
    echo "Task added: $id"
}

# 3. Update Task: title / priority / due date / category
#    Not for Completed tasks. Log shows old -> new value.
update_task() {
    local id choice field old new field_name

    while true; do
        IFS= read -r -p "Task ID: " id || return
        id=$(echo "$id" | tr '[a-z]' '[A-Z]')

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

# ---------------------------------------------------------
# 4. change_status
#   moves a task to its next status (Rules 3.4, 3.5, 3.6):
#   - status only moves forward, one step at a time
#   - a Completed task cannot be changed
#   - a task can be Completed only if all its dependencies
#     are Completed (otherwise the blocking tasks are listed)
#   - completing a recurring task creates its next occurrence
# ---------------------------------------------------------
change_status() {
    local id status new_status blockers dep completed_date old_line new_line line
    local recurrence project title priority due category new_due new_id

    # task ID: must exist
    while true; do
        IFS= read -r -p "Task ID: " id || return
        id=$(echo "$id" | tr '[a-z]' '[A-Z]')
        if task_exists "$id"; then
            break
        fi

        echo "Task does not exist."
    done

    # a Completed task cannot be changed (Rule 3.6)
    status=$(get_task_field "$id" "$T_STATUS")
    if [ "$status" = "Completed" ]; then
        echo "Task is already Completed."
        return
    fi

    echo "Current status: $status"

    # new status
    while true; do
        IFS= read -r -p "New status (Pending/In-Progress/Completed): " new_status || return
        new_status=$(normalize_value "$new_status" Pending In-Progress Completed)
        if [ "$?" -eq 0 ]; then
            break
        fi
        echo "Invalid status."
    done

    # status only moves forward, one step (Rule 3.6)
    if [ "$status" = "$new_status" ]; then
        echo "No changes made."
        return

    elif [ "$status" = "Pending" ] && [ "$new_status" = "In-Progress" ]; then
        # starting a task is always allowed
        :

    elif [ "$status" = "In-Progress" ] && [ "$new_status" = "Completed" ]; then
        # Completed only if all dependencies are Completed (Rule 3.4)
        blockers=$(blocking_tasks "$id")
        if [ -n "$blockers" ]; then
            echo "Error: $id cannot be completed. Blocking tasks:"
            for dep in $blockers; do
                echo "  $dep  $(get_task_field "$dep" "$T_TITLE")  ($(get_task_field "$dep" "$T_STATUS"))"
            done
            return
        fi

    elif [ "$status" = "Pending" ] && [ "$new_status" = "Completed" ]; then
        echo "Error: $id must be In-Progress before it can be Completed."
        return

    else
        echo "Invalid status transition."
        return
    fi

    # completed date: today if Completed, - otherwise
    if [ "$new_status" = "Completed" ]; then
        completed_date="$TODAY"
    else
        completed_date="-"
    fi

    # build the new line of this task
    old_line=$(get_task_line "$id")
    new_line="$(echo "$old_line" | cut -d'|' -f1-4)|$new_status|$(echo "$old_line" | cut -d'|' -f6-10)|$completed_date"

    # rewrite tasks.txt: put the new line instead of the old one
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$line" = "$old_line" ]; then
            printf '%s\n' "$new_line"
        else
            printf '%s\n' "$line"
        fi
    done < "$TASKS_FILE" | safe_write "$TASKS_FILE" || return 1

    log_action "STATUS" "$id" "$status -> $new_status"
    echo "$id: $status -> $new_status"

    # recurring task: create the next occurrence (Rule 3.5)
    recurrence=$(get_task_field "$id" "$T_RECUR")
    if [ "$new_status" = "Completed" ] && [ "$recurrence" != "none" ]; then
        project=$(get_task_field "$id" "$T_PROJECT")
        title=$(get_task_field "$id" "$T_TITLE")
        priority=$(get_task_field "$id" "$T_PRIORITY")
        due=$(get_task_field "$id" "$T_DUE")
        category=$(get_task_field "$id" "$T_CATEGORY")

        new_due=$(add_period "$due" "$recurrence") || return 1
        new_id=$(next_id T) || return 1

        {
            print_file "$TASKS_FILE"
            printf '%s|%s|%s|%s|Pending|%s|%s|%s|%s|%s|-\n' \
                "$new_id" "$project" "$title" "$priority" "$new_due" \
                "$category" "-" "$recurrence" "$TODAY"
        } | safe_write "$TASKS_FILE" || return 1

        log_action "RECUR" "$new_id" "created from $id, due $new_due"
        echo "Recurring task: created $new_id, due $new_due"
    fi
}

# 5. Delete Task: refuse if other tasks depend on it, ask y/N
delete_task() {
    local id dependents title

    while true; do
        IFS= read -r -p "Task ID: " id || return
        id=$(echo "$id" | tr '[a-z]' '[A-Z]')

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
        echo "Cancelled."
        return
    fi

    # keep the title for the log before the line is removed
    title=$(get_task_field "$id" "$T_TITLE")

    awk -F'|' -v id="$id" '$1 != id' "$TASKS_FILE" |
        safe_write "$TASKS_FILE" || return 1

    log_action "DELETE" "$id" "\"$title\""

    echo "Task deleted successfully."
}
# 6. List Tasks: aligned columns, sort by priority then due,
#    optional project/status filter, mark [BLOCKED].
list_tasks() {
    local project status

    while true; do
        IFS= read -r -p "Project ID (Enter for all): " project || return
        project=$(echo "$project" | tr '[a-z]' '[A-Z]')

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

# 7. Search Tasks: by title keyword / category / priority + count
search_tasks() {
    local choice keyword results count

    echo "1) Search by title"
    echo "2) Search by category"
    echo "3) Search by priority"
    echo "0) Back"

    IFS= read -r -p "Choose: " choice || return

    case "$choice" in
        1)
            IFS= read -r -p "Title keyword: " keyword || return

            results=$(KEYWORD="$keyword" awk -F'|' '
                index(tolower($3), tolower(ENVIRON["KEYWORD"])) > 0
            ' "$TASKS_FILE")
            ;;

        2)
            IFS= read -r -p "Category: " keyword || return

            results=$(awk -F'|' -v k="$keyword" '
                tolower($7) == tolower(k)
            ' "$TASKS_FILE")
            ;;

        3)
            IFS= read -r -p "Priority: " keyword || return

            if ! keyword=$(normalize_value "$keyword" High Medium Low); then
                echo "Invalid priority."
                return
            fi

            results=$(awk -F'|' -v k="$keyword" '
                $4 == k
            ' "$TASKS_FILE")
            ;;

        0)
            return
            ;;

        *)
            echo "Invalid choice."
            return
            ;;
    esac

    if [ -z "$results" ]; then
        echo "No matching tasks found."
        echo "Total matches: 0"
        return
    fi

    printf '%s\n' "$results" | display_tasks

    count=$(printf '%s\n' "$results" | wc -l)

    echo "Total matches: $count"
}
# ---------------------------------------------------------
# 8. deadline_view
#   shows non-completed tasks in 3 groups, sorted by due date:
#   overdue, due today, and due in the next 7 days
# ---------------------------------------------------------
deadline_view() {
    local id project title priority status due rest days

    echo "===== Overdue ====="
    sort -t'|' -k6,6 "$TASKS_FILE" | while IFS='|' read -r id project title priority status due rest; do
        if [ -n "$id" ] && [ "$status" != "Completed" ]; then
            days=$(days_between "$TODAY" "$due")
            if [ "$days" -lt 0 ]; then
                echo "  $id  $title  $due  ($((-days)) day(s) overdue)"
            fi
        fi
    done

    echo "===== Due Today ====="
    sort -t'|' -k6,6 "$TASKS_FILE" | while IFS='|' read -r id project title priority status due rest; do
        if [ -n "$id" ] && [ "$status" != "Completed" ]; then
            days=$(days_between "$TODAY" "$due")
            if [ "$days" -eq 0 ]; then
                echo "  $id  $title  $due"
            fi
        fi
    done

    echo "===== Due in the Next 7 Days ====="
    sort -t'|' -k6,6 "$TASKS_FILE" | while IFS='|' read -r id project title priority status due rest; do
        if [ -n "$id" ] && [ "$status" != "Completed" ]; then
            days=$(days_between "$TODAY" "$due")
            if [ "$days" -ge 1 ] && [ "$days" -le 7 ]; then
                echo "  $id  $title  $due  ($days day(s) left)"
            fi
        fi
    done
}

# ---------------------------------------------------------
# 9. blocked_report
#   for every blocked task, shows the dependencies that
#   block it and their current status
# ---------------------------------------------------------
blocked_report() {
    local id project title rest dep

    echo "===== Blocked Tasks ====="
    while IFS='|' read -r id project title rest || [ -n "$id" ]; do
        if [ -n "$id" ] && is_blocked "$id"; then
            echo "$id  $title"
            for dep in $(blocking_tasks "$id"); do
                echo "    blocked by $dep  $(get_task_field "$dep" "$T_TITLE")  ($(get_task_field "$dep" "$T_STATUS"))"
            done
        fi
    done < "$TASKS_FILE"
}

# ---------------------------------------------------------
# 10. progress_report
#   for each project: number of tasks, Pending / In-Progress /
#   Completed, completion %, a 10-character bar, and overdue tasks
# ---------------------------------------------------------
progress_report() {
    local pid name rest total pending progress done_count overdue
    local percent filled bar i tid project title priority status due days

    echo "============= Project Progress Report ($TODAY) ============="
    while IFS='|' read -r pid name rest || [ -n "$pid" ]; do
        if [ -z "$pid" ]; then
            continue
        fi
        # count the tasks of this project (field 2 = project, field 5 = status)
        total=$(cut -d'|' -f2 "$TASKS_FILE" | grep "^$pid$" | wc -l)
        pending=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|Pending$" | wc -l)
        progress=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|In-Progress$" | wc -l)
        done_count=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|Completed$" | wc -l)

        # completion percentage (0 if the project has no tasks)
        if [ "$total" -eq 0 ]; then
            percent=0
        else
            percent=$((done_count * 100 / total))
        fi

        # progress bar: one # for every 10%, - for the rest
        filled=$((percent / 10))
        bar=""
        for ((i = 1; i <= 10; i++)); do
            if [ "$i" -le "$filled" ]; then
                bar="$bar#"
            else
                bar="$bar-"
            fi
        done

        # overdue: not Completed and due date before today
        overdue=0
        while IFS='|' read -r tid project title priority status due rest || [ -n "$tid" ]; do
            if [ "$project" = "$pid" ] && [ "$status" != "Completed" ]; then
                days=$(days_between "$TODAY" "$due")
                if [ "$days" -lt 0 ]; then
                    overdue=$((overdue + 1))
                fi
            fi
        done < "$TASKS_FILE"

        printf '%-5s %-22s [%s] %3d%%  %d/%d done  (Pending %d, In-Progress %d)  Overdue: %d\n' \
            "$pid" "$name" "$bar" "$percent" "$done_count" "$total" \
            "$pending" "$progress" "$overdue"
    done < "$PROJECTS_FILE"
}

# 11. Statistics Summary
statistics_summary() {
    local week_ago

    # the date 7 days before the reference date
    week_ago=$(date -d "$TODAY -7 days" +%F)

    awk -F'|' -v today="$TODAY" -v week_ago="$week_ago" '
        NF > 0 {
            total++

            status[$5]++
            priority[$4]++
            category[$7]++

            if ($5 == "Completed") {
                # completed in the last 7 days (dates compare as text)
                if ($11 > week_ago && $11 <= today) {
                    last_week++
                }
                # on time: completed on or before the due date
                if ($11 <= $6) {
                    on_time++
                } else {
                    late++
                }
            }
        }

        END {
            print "===== Statistics Summary ====="

            printf "Total tasks: %d\n", total

            print "\nBy Status:"
            printf "Pending: %d\n", status["Pending"]
            printf "In-Progress: %d\n", status["In-Progress"]
            printf "Completed: %d\n", status["Completed"]

            print "\nBy Priority:"
            printf "High: %d\n", priority["High"]
            printf "Medium: %d\n", priority["Medium"]
            printf "Low: %d\n", priority["Low"]

            print "\nBy Category:"
            for (c in category) {
                printf "%s: %d\n", c, category[c]
            }

            if (total > 0) {
                percent = status["Completed"] * 100 / total
            } else {
                percent = 0
            }

            printf "\nCompletion rate: %.2f%%\n", percent

            printf "Completed in the last 7 days: %d\n", last_week
            printf "Completed on time: %d\n", on_time
            printf "Completed late: %d\n", late
        }
    ' "$TASKS_FILE"
}

# ---------------------------------------------------------
# 12. export_completed
#   writes the Completed tasks (all, or of one project) to
#   data/completed_YYYY-MM-DD.txt, sorted by completion date,
#   with a header line; tasks.txt is not changed
# ---------------------------------------------------------
export_completed() {
    local project file line status task_project tasks count

    # which project? (Enter = all projects)
    while true; do
        IFS= read -r -p "Project ID (Enter for all): " project || return
        project=$(echo "$project" | tr '[a-z]' '[A-Z]')
        if [ -z "$project" ] || project_exists "$project"; then
            break
        fi
        echo "Error: project '$project' does not exist."
    done

    # the report file is named after the reference date
    file="$DATA_DIR/completed_$TODAY.txt"
    if [ -f "$file" ]; then
        if ! confirm "File $file already exists. Overwrite?"; then
            echo "Cancelled."
            return
        fi
    fi

    # the Completed tasks we want, sorted by completion date (field 11)
    tasks=$(while IFS= read -r line || [ -n "$line" ]; do
                status=$(echo "$line" | cut -d'|' -f5)
                task_project=$(echo "$line" | cut -d'|' -f2)
                if [ "$status" = "Completed" ]; then
                    if [ -z "$project" ] || [ "$task_project" = "$project" ]; then
                        printf '%s\n' "$line"
                    fi
                fi
            done < "$TASKS_FILE" | sort -t'|' -k11,11)

    # how many tasks
    if [ -z "$tasks" ]; then
        count=0
    else
        count=$(printf '%s\n' "$tasks" | wc -l)
    fi

    # write the report (header line, then the tasks)
    {
        echo "Completed tasks report - reference date $TODAY - $count task(s)"
        if [ -n "$tasks" ]; then
            printf '%s\n' "$tasks"
        fi
    } | safe_write "$file" || return 1

    echo "Exported $count task(s) to $file"
}

# 13. Activity History: last N lines, or by project/task ID
activity_history() {
    local choice n id

    echo "1) Show last N activities"
    echo "2) Search by project/task ID"
    echo "0) Back"

    IFS= read -r -p "Choose: " choice || return

    case "$choice" in
        1)
            IFS= read -r -p "Number of activities: " n || return

            if ! echo "$n" | grep '^[1-9][0-9]*$' > /dev/null; then
                echo "Invalid number."
                return
            fi

            tail -n "$n" "$ACTIVITY_LOG"
            ;;

        2)
            IFS= read -r -p "Project or Task ID: " id || return
            id=$(echo "$id" | tr '[a-z]' '[A-Z]')

            if ! echo "$id" | grep '^[PT][0-9][0-9]*$' > /dev/null; then
                echo "Invalid ID."
                return
            fi

            grep -w -- "$id" "$ACTIVITY_LOG" ||
                echo "No matching activities."
            ;;

        0)
            return
            ;;

        *)
            echo "Invalid choice."
            return
            ;;
    esac
}


# =========================================================
# 7. MENU
# =========================================================

# ---------------------------------------------------------
# show_menu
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
# run_menu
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
# usage
#   Prints how to use the script.
# ---------------------------------------------------------
usage() {
    echo "Usage: $(basename "$0")                      interactive menu"
    echo "       $(basename "$0") [-f DIR] [-t DATE] -l VIEW | -R | -n"
    echo "       $(basename "$0") -h"
    echo "  VIEW: all, overdue, today, week, blocked"
}

# ---------------------------------------------------------
# list_view VIEW
#   For -l: prints all / overdue / today / week / blocked.
#   Unknown VIEW -> stderr, exit 2.
# ---------------------------------------------------------
list_view() {
    local view="$1"

    case "$view" in
        all)
            display_tasks < "$TASKS_FILE"
            ;;

        overdue)
            awk -F'|' -v today="$TODAY" '
                $5 != "Completed" && $6 < today
            ' "$TASKS_FILE" | display_tasks
            ;;

        today)
            awk -F'|' -v today="$TODAY" '
                $5 != "Completed" && $6 == today
            ' "$TASKS_FILE" | display_tasks
            ;;

        week)
            local end_date
            end_date=$(date -d "$TODAY +7 days" +%F)

            awk -F'|' -v today="$TODAY" -v end="$end_date" '
                $5 != "Completed" &&
                $6 > today && $6 <= end
            ' "$TASKS_FILE" | display_tasks
            ;;

        blocked)
            blocked_report
            ;;

        *)
            echo "Error: unknown view '$view'." >&2
            exit 2
            ;;
    esac
}

# ---------------------------------------------------------
# notify_mode  (option -n, used by cron)
#   appends one line to notifications.log for every
#   non-completed task that is overdue or due within 2 days,
#   or one OK line if there is nothing to report.
#   It prints nothing and changes no other file.
# ---------------------------------------------------------
notify_mode() {
    local id project title priority status due rest days now
    local found=no

    now=$(date '+%Y-%m-%d %H:%M:%S')

    while IFS='|' read -r id project title priority status due rest || [ -n "$id" ]; do
        if [ -n "$id" ] && [ "$status" != "Completed" ]; then
            days=$(days_between "$TODAY" "$due")
            if [ "$days" -lt 0 ]; then
                printf '[%s] OVERDUE  %s "%s" (%s) - %d day(s) overdue\n' \
                    "$now" "$id" "$title" "$project" $((-days)) >> "$NOTIFY_LOG"
                found=yes
            elif [ "$days" -le 2 ]; then
                printf '[%s] DUE-SOON %s "%s" (%s) - due in %d day(s)\n' \
                    "$now" "$id" "$title" "$project" "$days" >> "$NOTIFY_LOG"
                found=yes
            fi
        fi
    done < "$TASKS_FILE"

    if [ "$found" = "no" ]; then
        echo "[$now] OK - no overdue or upcoming tasks" >> "$NOTIFY_LOG"
    fi
}

# ---------------------------------------------------------
# parse_options "$@"
#   Uses getopts "hf:t:l:Rn". Rules (Section 5.1):
#   - exactly one action (-l, -R, -n); -f and -t are modifiers
#   - -h alone; errors -> stderr, exit 1
#   Then: set DATA_DIR / set_data_paths / set_today / init_data_dir
#   and run the chosen action, then exit 0.
# ---------------------------------------------------------
parse_options() {
    local opt action="" view="" opt_date=""
    local actions=0

    OPTIND=1

    if [ "$#" -eq 1 ] && [ "$1" = "-h" ]; then
        usage
        exit 0
    fi

    while getopts "hf:t:l:Rn" opt; do
        case "$opt" in
            f)
                DATA_DIR="$OPTARG"
                ;;

            t)
                opt_date="$OPTARG"
                ;;

            l)
                action="list"
                view="$OPTARG"
                actions=$((actions + 1))
                ;;

            R)
                action="report"
                actions=$((actions + 1))
                ;;

            n)
                action="notify"
                actions=$((actions + 1))
                ;;

            h)
                echo "Error: -h must be used alone." >&2
                exit 1
                ;;

            *)
                usage >&2
                exit 1
                ;;
        esac
    done

    shift $((OPTIND - 1))

    if [ "$#" -ne 0 ] || [ "$actions" -ne 1 ]; then
        echo "Error: exactly one action is required." >&2
        exit 1
    fi

    set_data_paths
    set_today "$opt_date"
    init_data_dir

    case "$action" in
        list)
            list_view "$view"
            ;;

        report)
            progress_report
            ;;

        notify)
            notify_mode
            ;;
    esac

    exit 0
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