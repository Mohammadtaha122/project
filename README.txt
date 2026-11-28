ENCS3130 Linux Lab - Shell Scripting Project: Task & Project Manager
====================================================================

Group members:
  1. NAME1 mohammed taha - 1240040
  2. NAME2 tamer shehadeh - 1241215

How to run:
  ./taskman.sh                          interactive menu
  ./taskman.sh [-f DIR] [-t DATE] -l VIEW | -R | -n
  ./taskman.sh -h                       usage


1. Cron environment
-------------------
(Explain here how the cron environment differs from the terminal:
 short PATH, working directory is the home directory, no user environment.
 Explain how the script handles it: it finds the data directory relative
 to its own location using $(dirname "$(readlink -f "$0")").)


2. Test cases
-------------
Format: # | command or menu input | reference date | expected result

1 | TODAY=2026-02-30 ./taskman.sh -R | 2026-02-30 | error on stderr, exit code 2
2 |                                   |            |
3 |                                   |            |
