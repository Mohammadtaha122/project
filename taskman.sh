#!/bin/bash
# Task & Project Manager - ENCS3130 Linux Lab
# Students: mohammed taha - 1240040, tamer shehadeh - 1241215

# data directory is next to the script (works from cron too)
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"
DATA_DIR="$SCRIPT_DIR/data"

PROJECTS_FILE=""
TASKS_FILE=""
COUNTERS_FILE=""
ACTIVITY_LOG=""
NOTIFY_LOG=""

# field numbers in tasks.txt
T_ID=1; T_PROJECT=2; T_TITLE=3; T_PRIORITY=4; T_STATUS=5; T_DUE=6
T_CATEGORY=7; T_DEPENDS=8; T_RECUR=9; T_CREATED=10; T_COMPLETED=11

# field numbers in projects.txt
P_ID=1; P_NAME=2; P_OWNER=3; P_CREATED=4; P_STATUS=5

# ========================= MAIN AND MENU =========================

# main: starts the menu, or the command-line mode if options are given
# by: Both
main() {
    if [ "$#" -gt 0 ]; then
        parse_options "$@"
    fi
    set_data_paths
    set_today ""
    init_data_dir
    run_menu
}

# parse_options: reads the command-line options with getopts
# by: Tamer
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

# usage: prints how to use the script
# by: Tamer
usage() {
    echo "Usage: $(basename "$0")                      interactive menu"
    echo "       $(basename "$0") [-f DIR] [-t DATE] -l VIEW | -R | -n"
    echo "       $(basename "$0") -h"
    echo "  VIEW: all, overdue, today, week, blocked"
}

# show_menu: prints the menu
# by: Both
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

# run_menu: shows the alert, then the menu until the user picks 0
# by: Both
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

# ========================= SERVICES =========================

# startup_alert: prints the number of overdue and due-soon tasks
# by: Mohammed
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

# manage_projects: 1. add, list or archive a project
# by: Tamer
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

# add_task: 2. reads a new task, checks it and saves it
# by: Mohammed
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

        # remove spaces, capital letters (t001, T002 -> T001,T002)
        depends=$(echo "$depends" | tr -d ' ' | tr '[a-z]' '[A-Z]')

        if [ -z "$depends" ] || [ "$depends" = "-" ]; then
            depends="-"
            break
        fi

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

    while true; do
        IFS= read -r -p "Recurrence (none/daily/weekly/monthly): " recur || return

        recur=$(normalize_value "$recur" none daily weekly monthly)
        if [ "$?" -eq 0 ]; then
            break
        fi

        echo "Error: recurrence must be none, daily, weekly or monthly."
    done

    # save the new task and log it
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

# update_task: 3. changes the title, priority, due date or category
# by: Tamer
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

# change_status: 4. moves a task to its next status (Rules 3.4 - 3.6)
# by: Mohammed
change_status() {
    local id status new_status blockers dep completed_date old_line new_line line
    local recurrence project title priority due category new_due new_id

    while true; do
        IFS= read -r -p "Task ID: " id || return
        id=$(echo "$id" | tr '[a-z]' '[A-Z]')
        if task_exists "$id"; then
            break
        fi

        echo "Task does not exist."
    done

    # Completed tasks cannot change (Rule 3.6)
    status=$(get_task_field "$id" "$T_STATUS")
    if [ "$status" = "Completed" ]; then
        echo "Task is already Completed."
        return
    fi

    echo "Current status: $status"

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
        :

    elif [ "$status" = "In-Progress" ] && [ "$new_status" = "Completed" ]; then
        # all dependencies must be Completed (Rule 3.4)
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

    if [ "$new_status" = "Completed" ]; then
        completed_date="$TODAY"
    else
        completed_date="-"
    fi

    old_line=$(get_task_line "$id")
    new_line="$(echo "$old_line" | cut -d'|' -f1-4)|$new_status|$(echo "$old_line" | cut -d'|' -f6-10)|$completed_date"

    # rewrite tasks.txt with the new line
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$line" = "$old_line" ]; then
            printf '%s\n' "$new_line"
        else
            printf '%s\n' "$line"
        fi
    done < "$TASKS_FILE" | safe_write "$TASKS_FILE" || return 1

    log_action "STATUS" "$id" "$status -> $new_status"
    echo "$id: $status -> $new_status"

    # recurring task: create the next one (Rule 3.5)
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

# delete_task: 5. deletes a task if no other task depends on it
# by: Tamer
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

    title=$(get_task_field "$id" "$T_TITLE")

    awk -F'|' -v id="$id" '$1 != id' "$TASKS_FILE" |
        safe_write "$TASKS_FILE" || return 1

    log_action "DELETE" "$id" "\"$title\""

    echo "Task deleted successfully."
}

# list_tasks: 6. lists tasks, with optional project and status filter
# by: Tamer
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

# search_tasks: 7. searches by title, category or priority
# by: Tamer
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

# deadline_view: 8. shows overdue, due today and next 7 days
# by: Mohammed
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

# blocked_report: 9. shows blocked tasks and what blocks them
# by: Mohammed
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

# progress_report: 10. shows the progress of every project
# by: Mohammed
progress_report() {
    local pid name rest total pending progress done_count overdue
    local percent filled bar i tid project title priority status due days

    echo "============= Project Progress Report ($TODAY) ============="
    while IFS='|' read -r pid name rest || [ -n "$pid" ]; do
        if [ -z "$pid" ]; then
            continue
        fi
        # count tasks of this project by status
        total=$(cut -d'|' -f2 "$TASKS_FILE" | grep "^$pid$" | wc -l)
        pending=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|Pending$" | wc -l)
        progress=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|In-Progress$" | wc -l)
        done_count=$(cut -d'|' -f2,5 "$TASKS_FILE" | grep "^$pid|Completed$" | wc -l)

        if [ "$total" -eq 0 ]; then
            percent=0
        else
            percent=$((done_count * 100 / total))
        fi

        # bar: one # for every 10%
        filled=$((percent / 10))
        bar=""
        for ((i = 1; i <= 10; i++)); do
            if [ "$i" -le "$filled" ]; then
                bar="$bar#"
            else
                bar="$bar-"
            fi
        done

        # overdue tasks of this project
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

# statistics_summary: 11. shows totals and completion statistics
# by: Tamer
statistics_summary() {
    local week_ago

    week_ago=$(date -d "$TODAY -7 days" +%F)

    awk -F'|' -v today="$TODAY" -v week_ago="$week_ago" '
        NF > 0 {
            total++

            status[$5]++
            priority[$4]++
            category[$7]++

            if ($5 == "Completed") {
                # completed in the last 7 days
                if ($11 > week_ago && $11 <= today) {
                    last_week++
                }
                # on time = completed on or before due date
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

# export_completed: 12. writes Completed tasks to a report file
# by: Mohammed
export_completed() {
    local project file line status task_project tasks count

    while true; do
        IFS= read -r -p "Project ID (Enter for all): " project || return
        project=$(echo "$project" | tr '[a-z]' '[A-Z]')
        if [ -z "$project" ] || project_exists "$project"; then
            break
        fi
        echo "Error: project '$project' does not exist."
    done

    file="$DATA_DIR/completed_$TODAY.txt"
    if [ -f "$file" ]; then
        if ! confirm "File $file already exists. Overwrite?"; then
            echo "Cancelled."
            return
        fi
    fi

    # Completed tasks, sorted by completion date
    tasks=$(while IFS= read -r line || [ -n "$line" ]; do
                status=$(echo "$line" | cut -d'|' -f5)
                task_project=$(echo "$line" | cut -d'|' -f2)
                if [ "$status" = "Completed" ]; then
                    if [ -z "$project" ] || [ "$task_project" = "$project" ]; then
                        printf '%s\n' "$line"
                    fi
                fi
            done < "$TASKS_FILE" | sort -t'|' -k11,11)

    if [ -z "$tasks" ]; then
        count=0
    else
        count=$(printf '%s\n' "$tasks" | wc -l)
    fi

    {
        echo "Completed tasks report - reference date $TODAY - $count task(s)"
        if [ -n "$tasks" ]; then
            printf '%s\n' "$tasks"
        fi
    } | safe_write "$file" || return 1

    echo "Exported $count task(s) to $file"
}

# activity_history: 13. shows the last N log lines or lines of one ID
# by: Tamer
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

# list_view: option -l: prints all / overdue / today / week / blocked
# by: Tamer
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

# notify_mode: option -n: writes deadline warnings to notifications.log
# by: Mohammed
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

# ========================= HELPER FUNCTIONS =========================

# set_data_paths: builds the paths of the data files
# by: Mohammed
set_data_paths() {
    PROJECTS_FILE="$DATA_DIR/projects.txt"
    TASKS_FILE="$DATA_DIR/tasks.txt"
    COUNTERS_FILE="$DATA_DIR/counters.txt"
    ACTIVITY_LOG="$DATA_DIR/activity.log"
    NOTIFY_LOG="$DATA_DIR/notifications.log"
}

# init_data_dir: creates the data directory and missing files
# by: Mohammed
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

# print_file: prints a file and makes sure it ends with a newline
# by: Mohammed
print_file() {
    local file="$1"

    cat "$file"
    # add a newline if the file does not end with one
    if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then
        echo
    fi
}

# is_valid_date: returns 0 if the date is YYYY-MM-DD and real
# by: Mohammed
is_valid_date() {
    local d="$1"

    case "$d" in
        [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
        *) return 1 ;;
    esac

    if [ "$(date -d "$d" +%F 2>/dev/null)" = "$d" ]; then
        return 0
    else
        return 1
    fi
}

# set_today: sets TODAY from -t, the TODAY variable or the real date
# by: Mohammed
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

# days_between: prints the days from the first date to the second
# by: Mohammed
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

# add_period: prints the next due date (daily, weekly, monthly)
# by: Mohammed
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
            local day=$(date -d "$date" +%d)
            # start from day 1, so +1 month never skips a month
            local first_day=$(echo "$date" | cut -d'-' -f1,2)-01
            local next_month=$(date -d "$first_day +1 month" +%m)
            local year=$(date -d "$first_day +1 month" +%Y)

            local new_date="$year-$next_month-$day"
            # day does not exist (like 02-31): use the last day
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

# normalize_value: prints the allowed value in its exact form, or returns 1
# by: Mohammed
normalize_value() {
    local input="$1"
    shift

    local small_input=$(echo "$input" | tr '[A-Z]' '[a-z]')

    for allowed in "$@"
    do
        local small_allowed=$(echo "$allowed" | tr '[A-Z]' '[a-z]')

        if [ "$small_input" = "$small_allowed" ]; then
            echo "$allowed"
            return 0
        fi
    done

    return 1
}

# is_valid_text: returns 0 if the text is not empty and has no |
# by: Mohammed
is_valid_text() {
    local text="$1"

    if [ -z "$text" ]; then
        return 1
    fi

    case "$text" in
        *"|"*) return 1 ;;
    esac

    return 0
}

# is_valid_word: returns 0 if the text is one word of letters
# by: Mohammed
is_valid_word() {
    local word="$1"

    if echo "$word" | grep '^[A-Za-z][A-Za-z]*$' > /dev/null; then
        return 0
    else
        return 1
    fi
}

# safe_write: writes standard input to a temp file, then mv over FILE
# by: Tamer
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

# next_id: prints the next project or task ID and updates counters
# by: Tamer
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

# log_action: adds one line to activity.log
# by: Tamer
log_action() {
    local action="$1"
    local id="$2"
    local details="$3"

    printf '[%s] %s %s - %s\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" \
        "$action" "$id" "$details" >> "$ACTIVITY_LOG"
}

# confirm: asks a y/N question; returns 0 only for y
# by: Tamer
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

# get_task_line: prints the line of a task
# by: Mohammed
get_task_line() {
    local id="$1"

    if ! echo "$id" | grep '^T[0-9][0-9]*$' > /dev/null; then
        return 1
    fi

    grep "^$id|" "$TASKS_FILE"
}

# get_task_field: prints one field of a task
# by: Mohammed
get_task_field() {
    local id="$1"
    local field="$2"

    get_task_line "$id" | cut -d'|' -f"$field"
}

# task_exists: returns 0 if the task exists
# by: Mohammed
task_exists() {
    local id="$1"

    if get_task_line "$id" > /dev/null; then
        return 0
    else
        return 1
    fi
}

# project_exists: returns 0 if the project exists
# by: Mohammed
project_exists() {
    local id="$1"

    if ! echo "$id" | grep '^P[0-9][0-9]*$' > /dev/null; then
        return 1
    fi

    if grep "^$id|" "$PROJECTS_FILE" > /dev/null; then
        return 0
    else
        return 1
    fi
}

# project_is_active: returns 0 if the project exists and is Active
# by: Mohammed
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

# blocking_tasks: prints the dependencies that are not Completed
# by: Mohammed
blocking_tasks() {
    local id="$1"
    local depends dep status

    depends=$(get_task_field "$id" "$T_DEPENDS")

    if [ -z "$depends" ] || [ "$depends" = "-" ]; then
        return 0
    fi

    for dep in $(echo "$depends" | tr ',' ' '); do
        if task_exists "$dep"; then
            status=$(get_task_field "$dep" "$T_STATUS")
            if [ "$status" != "Completed" ]; then
                echo "$dep"
            fi
        fi
    done
}

# is_blocked: returns 0 if the task is blocked (Rule 3.4)
# by: Mohammed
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

# display_tasks: prints tasks in columns, sorted, with [BLOCKED]
# by: Mohammed
display_tasks() {
    local line priority rank sorted
    local id project title status due rest mark

    # add a priority number in front, sort by it and by due date,
    # then remove the number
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

main "$@"
