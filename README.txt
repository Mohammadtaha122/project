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

2. Test cases
-------------
Format: # | command or menu input | reference date | expected result

1 | TODAY=2026-02-30 ./taskman.sh -R | 2026-02-30 | error on stderr, exit code 2
2 |                                   |            |
3 |                                   |            |
