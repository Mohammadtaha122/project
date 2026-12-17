ENCS3130 Linux Lab - Shell Scripting Project: Task & Project Manager
====================================================================

Group members:
  1. mohammed taha - 1240040
  2. tamer shehadeh - 1241215

How to run:
  ./taskman.sh                          interactive menu
  ./taskman.sh [-f DIR] [-t DATE] -l VIEW | -R | -n
  ./taskman.sh -h                       usage


1. Cron environment
-------------------
Cron runs the script in a different environment than the terminal:
the PATH is short and the working directory is the home directory,
not the project folder. So a relative path like ./data would point
to the wrong place.

Our script does not depend on the working directory. It finds its
own folder with $(dirname "$(readlink -f "$0")") and uses the data
directory next to it. The crontab entry also uses the full path of
the script, so cron can find it.

We tested cron on Ubuntu (VirtualBox) with */2 * * * * and got the
lines in data/notifications.log, then changed it to 0 8 * * *.
At that time tasks.txt on the Ubuntu machine was empty, so the three
lines are "OK - no overdue or upcoming tasks".


2. Test cases
-------------
All tests use the sample data in data/ and the reference date
2026-11-24. Menu tests change the data, so each one starts again
from the original sample files.

Format: # | command or menu input | reference date | expected result

Command-line mode
 1 | ./taskman.sh -h | - | usage message, exit 0
 2 | ./taskman.sh -t 2026-11-24 -l overdue | 2026-11-24 | T010, T003, T004
 3 | ./taskman.sh -t 2026-11-24 -l today | 2026-11-24 | T006, T005
 4 | ./taskman.sh -t 2026-11-24 -l week | 2026-11-24 | T015 T013 T023 T017 T016 T008 T009 T025 T007, T016 and T017 marked [BLOCKED]
 5 | ./taskman.sh -t 2026-11-24 -l blocked | 2026-11-24 | T016 (by T015), T017 (by T016), T018 (by T003)
 6 | TODAY=2026-11-24 ./taskman.sh -R | 2026-11-24 | P001 27% 3/11 overdue 2, P002 16% 2/12 overdue 1, P003 100% 2/2
 7 | ./taskman.sh -l all -R | - | "exactly one action" on stderr, exit 1
 8 | ./taskman.sh -t 2026-11-24 | 2026-11-24 | no action, error on stderr, exit 1
 9 | ./taskman.sh -l | - | missing argument, usage on stderr, exit 1
10 | ./taskman.sh -x | - | unknown option, usage on stderr, exit 1
11 | ./taskman.sh -h -R | - | "-h must be used alone", exit 1
12 | ./taskman.sh -t 2026-02-30 -R | 2026-02-30 | invalid reference date on stderr, exit 2
13 | ./taskman.sh -t 2026-11-24 -l xyz | 2026-11-24 | unknown view on stderr, exit 2
14 | ./taskman.sh -f /tmp/newdata -t 2026-11-24 -R | 2026-11-24 | creates /tmp/newdata with empty files, exit 0

Menu
15 | start the menu | 2026-11-24 | "*** 3 task(s) OVERDUE, 6 task(s) due within 2 days ..."
16 | 2, P003 | 2026-11-24 | error: project is Archived, asked again
17 | 2, title "A|B" / priority "urgent" / due 2026-02-30 / due 2026-11-20 / category "Lab work" / depends T099 | 2026-11-24 | an error for each one, asked again
18 | 2, P001, "New report", high, 2026-12-10, Study, T019, none | 2026-11-24 | "Task added: T026", stored as High, LAST_TASK=26, ADD_TASK in log
19 | 4, T006, Completed | 2026-11-24 | refused: must be In-Progress first
20 | 4, T016, In-Progress | 2026-11-24 | T016: Pending -> In-Progress (allowed even if blocked)
21 | 4, T016, Completed (after test 20) | 2026-11-24 | refused, blocking task T015 (In-Progress) listed
22 | 4, T019 | 2026-11-24 | "Task is already Completed"
23 | 4, T005, Completed (weekly, due 2026-11-24) | 2026-11-24 | new task T026 due 2026-12-01, STATUS and RECUR in log
24 | 4, T010, Completed (monthly, due 2026-10-31) | 2026-11-24 | new task T026 due 2026-11-30 (last day of November)
25 | 5, T014 | 2026-11-24 | refused, dependent tasks T015 and T018 listed
26 | 5, T025, y | 2026-11-24 | task deleted, DELETE T025 "Save backup to C:\project\backup" in log
27 | 5, T025, Enter | 2026-11-24 | "Cancelled.", nothing changed
28 | 1, 3, P001 | 2026-11-24 | cannot archive: unfinished tasks exist
29 | 3, T001 | 2026-11-24 | "Completed tasks cannot be updated"
30 | 3, T007, 2, high | 2026-11-24 | priority Low -> High, UPDATE in log with old and new value
31 | 6, Enter, Enter | 2026-11-24 | all 25 tasks, High first then by due date, [BLOCKED] on T016 T017 T018
32 | 7, 1, LAB | 2026-11-24 | case-insensitive title search, "Total matches: 9"
33 | 8 | 2026-11-24 | Overdue: T010 T004 T003; Today: T006 T005; Next 7 days with days left
34 | 9 | 2026-11-24 | same as test 5
35 | 11 | 2026-11-24 | 25 tasks, 7 Completed, last 7 days: 2, on time: 5, late: 2
36 | 12, Enter | 2026-11-24 | data/completed_2026-11-24.txt with 7 tasks sorted by completion date
37 | 13, 1, abc | 2026-11-24 | "Invalid number."
38 | 99 | 2026-11-24 | "Invalid choice", menu shown again
