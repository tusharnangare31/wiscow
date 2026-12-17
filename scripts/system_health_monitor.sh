#!/usr/bin/env bash
# System Health Monitoring Script
# Checks CPU, memory, disk usage, and running processes against thresholds
# and writes alerts to the console and a log file.
#
# Usage:  ./system_health_monitor.sh [-c CPU%] [-m MEM%] [-d DISK%] [-p PROCS] [-z ZOMBIES] [-i SECONDS] [-l LOGFILE] [-h]
# Config (env vars): CPU_THRESHOLD MEM_THRESHOLD DISK_THRESHOLD PROC_THRESHOLD
#                    ZOMBIE_THRESHOLD REQUIRED_PROCS ("sshd cron") LOG_FILE
# Exit code: 0 = healthy, 1 = alert raised or metric check failed, 2 = invalid args

CPU_THRESHOLD=${CPU_THRESHOLD:-80}
MEM_THRESHOLD=${MEM_THRESHOLD:-80}
DISK_THRESHOLD=${DISK_THRESHOLD:-80}
PROC_THRESHOLD=${PROC_THRESHOLD:-300}
ZOMBIE_THRESHOLD=${ZOMBIE_THRESHOLD:-5}
REQUIRED_PROCS=${REQUIRED_PROCS:-}
LOG_FILE=${LOG_FILE:-./system_health.log}
PROC_STAT=${PROC_STAT:-/proc/stat}
PROC_MEMINFO=${PROC_MEMINFO:-/proc/meminfo}
INTERVAL=0

usage() {
  sed -n '2,9p' "$0"
}

is_uint() {
  [[ $1 =~ ^[0-9]+$ ]]
}

while getopts "c:m:d:p:z:i:l:h" opt; do
  case $opt in
    c) CPU_THRESHOLD=$OPTARG ;;
    m) MEM_THRESHOLD=$OPTARG ;;
    d) DISK_THRESHOLD=$OPTARG ;;
    p) PROC_THRESHOLD=$OPTARG ;;
    z) ZOMBIE_THRESHOLD=$OPTARG ;;
    i) INTERVAL=$OPTARG ;;
    l) LOG_FILE=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

for val in "$CPU_THRESHOLD" "$MEM_THRESHOLD" "$DISK_THRESHOLD" "$PROC_THRESHOLD" "$ZOMBIE_THRESHOLD" "$INTERVAL"; do
  if ! is_uint "$val"; then
    echo "Error: thresholds and interval must be non-negative integers (got '$val')." >&2
    exit 2
  fi
done

mkdir -p "$(dirname "$LOG_FILE")" || {
  echo "Error: cannot create log directory for '$LOG_FILE'." >&2
  exit 1
}

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG_FILE"
}

ALERTS=0
alert() {
  ALERTS=$((ALERTS + 1))
  log "[ALERT] $*"
}

cpu_usage() {
  if [ -r "$PROC_STAT" ]; then
    # Sample /proc/stat twice, 1s apart
    local _ u1 n1 s1 i1 w1 q1 sq1 st1 u2 n2 s2 i2 w2 q2 sq2 st2
    read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < "$PROC_STAT" || return 1
    sleep 1
    read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < "$PROC_STAT" || return 1
    local idle1=$((i1 + w1)) idle2=$((i2 + w2))
    local tot1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1 + st1))
    local tot2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2 + st2))
    local dt=$((tot2 - tot1)) di=$((idle2 - idle1))
    [ "$dt" -le 0 ] && { echo 0; return 0; }
    echo $(( (100 * (dt - di)) / dt ))
    return 0
  elif [ "$(uname -s)" = "Darwin" ]; then
    top -l 1 -n 0 2>/dev/null | awk '
      /CPU usage:/ {
        for (i = 1; i <= NF; i++) {
          if ($i ~ /idle/) {
            gsub(/%/, "", $(i-1))
            printf "%d", 100 - $(i-1)
            found = 1
            exit
          }
        }
      }
      END { if (!found) exit 1 }
    '
    return $?
  fi
  return 1
}

mem_usage() {
  if [ -r "$PROC_MEMINFO" ]; then
    awk '
      /^MemTotal:/     { total = $2 }
      /^MemAvailable:/ { avail = $2; has_avail = 1 }
      /^MemFree:/      { free = $2 }
      /^Buffers:/      { buffers = $2 }
      /^Cached:/       { cached = $2 }
      END {
        if (total <= 0) exit 1
        if (!has_avail) avail = free + buffers + cached
        printf "%d", ((total - avail) * 100) / total
      }
    ' "$PROC_MEMINFO"
    return $?
  elif [ "$(uname -s)" = "Darwin" ]; then
    local total_bytes pagesize
    total_bytes=$(sysctl -n hw.memsize 2>/dev/null) || return 1
    pagesize=$(sysctl -n hw.pagesize 2>/dev/null) || pagesize=4096
    vm_stat 2>/dev/null | awk -v total="$total_bytes" -v ps="$pagesize" '
      /Pages free:/        { gsub(/\./, "", $3); free = $3 }
      /Pages inactive:/    { gsub(/\./, "", $3); inactive = $3 }
      /Pages speculative:/ { gsub(/\./, "", $3); spec = $3 }
      END {
        if (total <= 0) exit 1
        avail = (free + inactive + spec) * ps
        used_pct = ((total - avail) * 100) / total
        if (used_pct < 0) used_pct = 0
        printf "%d", used_pct
      }
    '
    return $?
  fi
  return 1
}

list_disks() {
  if [ "$(uname -s)" = "Linux" ]; then
    df -P -x tmpfs -x devtmpfs -x overlay -x squashfs -x efivarfs -x cgroup2 2>/dev/null
  else
    df -Pl 2>/dev/null
  fi | awk '
    NR > 1 && $5 ~ /^[0-9]+%$/ {
      pct = $5
      sub(/%$/, "", pct)
      mount = $0
      sub(/^([^[:space:]]+[[:space:]]+){5}/, "", mount)
      print pct "\t" mount
    }
  '
}

check_once() {
  ALERTS=0

  local cpu mem
  if cpu=$(cpu_usage) && is_uint "$cpu"; then
    log "[INFO] CPU=${cpu}%"
    [ "$cpu" -gt "$CPU_THRESHOLD" ] && alert "CPU usage ${cpu}% exceeds ${CPU_THRESHOLD}%"
  else
    alert "Unable to measure CPU usage"
  fi

  if mem=$(mem_usage) && is_uint "$mem"; then
    log "[INFO] MEM=${mem}%"
    [ "$mem" -gt "$MEM_THRESHOLD" ] && alert "Memory usage ${mem}% exceeds ${MEM_THRESHOLD}%"
  else
    alert "Unable to measure memory usage"
  fi

  # Disk: every local real filesystem
  local disk_count=0 usage mount
  while IFS=$'\t' read -r usage mount; do
    [ -n "$usage" ] || continue
    disk_count=$((disk_count + 1))
    log "[INFO] DISK ${mount}=${usage}%"
    [ "$usage" -gt "$DISK_THRESHOLD" ] && alert "Disk usage on ${mount} is ${usage}% (limit ${DISK_THRESHOLD}%)"
  done < <(list_disks)
  [ "$disk_count" -eq 0 ] && alert "Unable to measure disk usage"

  # Processes
  local ps_out procs zombies
  if ps_out=$(ps -e 2>/dev/null); then
    procs=$(printf '%s\n' "$ps_out" | awk 'NR > 1 { c++ } END { print c + 0 }')
    zombies=$(ps -eo stat= 2>/dev/null | awk '/^Z/ { c++ } END { print c + 0 }')
    log "[INFO] PROCESSES total=${procs} zombies=${zombies}"
    [ "$procs" -gt "$PROC_THRESHOLD" ] && alert "Process count ${procs} exceeds ${PROC_THRESHOLD}"
    [ "$zombies" -gt "$ZOMBIE_THRESHOLD" ] && alert "Zombie processes ${zombies} exceed ${ZOMBIE_THRESHOLD}"
  else
    alert "Unable to query running processes"
  fi

  local p
  for p in $REQUIRED_PROCS; do
    pgrep -x "$p" >/dev/null 2>&1 || alert "Required process '${p}' is not running"
  done

  if [ "$ALERTS" -eq 0 ]; then
    log "[OK] System healthy"
  else
    log "[SUMMARY] ${ALERTS} alert(s) raised"
  fi
}

if [ "$INTERVAL" -gt 0 ]; then
  while true; do
    check_once
    sleep "$INTERVAL"
  done
else
  check_once
  [ "$ALERTS" -eq 0 ]
fi
