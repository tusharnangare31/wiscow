#!/usr/bin/env bash
# System Health Monitoring Script
# Checks CPU, memory, disk usage and processes against thresholds and
# writes alerts to the console and a log file.
#
# Usage:  ./system_health_monitor.sh [-i SECONDS]   (-i = repeat every N seconds)
# Config (env vars): CPU_THRESHOLD MEM_THRESHOLD DISK_THRESHOLD PROC_THRESHOLD
#                    ZOMBIE_THRESHOLD REQUIRED_PROCS ("sshd cron") LOG_FILE
# Exit code: 0 = healthy, 1 = at least one alert (single-run mode)

CPU_THRESHOLD=${CPU_THRESHOLD:-80}
MEM_THRESHOLD=${MEM_THRESHOLD:-80}
DISK_THRESHOLD=${DISK_THRESHOLD:-80}
PROC_THRESHOLD=${PROC_THRESHOLD:-300}
ZOMBIE_THRESHOLD=${ZOMBIE_THRESHOLD:-5}
REQUIRED_PROCS=${REQUIRED_PROCS:-}
LOG_FILE=${LOG_FILE:-./system_health.log}

INTERVAL=0
while getopts "i:h" opt; do
  case $opt in
    i) INTERVAL=$OPTARG ;;
    *) sed -n '2,10p' "$0"; exit 0 ;;
  esac
done

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG_FILE"; }

ALERTS=0
alert() { ALERTS=$((ALERTS + 1)); log "[ALERT] $*"; }

cpu_usage() {
  # Sample /proc/stat twice, 1s apart
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
  local idle1=$((i1 + w1)) idle2=$((i2 + w2))
  local tot1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1 + st1))
  local tot2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2 + st2))
  local dt=$((tot2 - tot1)) di=$((idle2 - idle1))
  [ "$dt" -le 0 ] && { echo 0; return; }
  echo $(( (100 * (dt - di)) / dt ))
}

mem_usage() {
  awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%d", (t-a)*100/t}' /proc/meminfo
}

check_once() {
  ALERTS=0

  local cpu mem
  cpu=$(cpu_usage)
  mem=$(mem_usage)
  log "[INFO] CPU=${cpu}% MEM=${mem}%"
  [ "$cpu" -gt "$CPU_THRESHOLD" ] && alert "CPU usage ${cpu}% exceeds ${CPU_THRESHOLD}%"
  [ "$mem" -gt "$MEM_THRESHOLD" ] && alert "Memory usage ${mem}% exceeds ${MEM_THRESHOLD}%"

  # Disk: every real filesystem
  while read -r usage mount; do
    usage=${usage%\%}
    log "[INFO] DISK ${mount}=${usage}%"
    [ "$usage" -gt "$DISK_THRESHOLD" ] && alert "Disk usage on ${mount} is ${usage}% (limit ${DISK_THRESHOLD}%)"
  done < <(df -P -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null | awk 'NR>1{print $5, $6}')

  # Processes
  local procs zombies
  procs=$(ps -e --no-headers | wc -l)
  zombies=$(ps -eo stat --no-headers | grep -c '^Z')
  log "[INFO] PROCESSES total=${procs} zombies=${zombies}"
  [ "$procs" -gt "$PROC_THRESHOLD" ] && alert "Process count ${procs} exceeds ${PROC_THRESHOLD}"
  [ "$zombies" -gt "$ZOMBIE_THRESHOLD" ] && alert "Zombie processes ${zombies} exceed ${ZOMBIE_THRESHOLD}"
  for p in $REQUIRED_PROCS; do
    pgrep -x "$p" >/dev/null || alert "Required process '${p}' is not running"
  done

  if [ "$ALERTS" -eq 0 ]; then log "[OK] System healthy"; else log "[SUMMARY] ${ALERTS} alert(s) raised"; fi
}

if [ "$INTERVAL" -gt 0 ]; then
  while true; do check_once; sleep "$INTERVAL"; done
else
  check_once
  [ "$ALERTS" -eq 0 ]
fi
