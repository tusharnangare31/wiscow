#!/usr/bin/env bash
# Application Health Checker
# Determines whether an application is UP or DOWN from its HTTP status code.
#
# Usage:  ./app_health_checker.sh [-k] [-L] [-r RETRIES] [-t TIMEOUT] [-i SECONDS] [-l LOGFILE] [-h] URL [URL...]
#   -k  allow self-signed TLS certificates
#   -L  follow HTTP redirects
#   -r  retries before declaring DOWN (default 3, >= 1)
#   -t  per-request timeout in seconds (default 5, >= 1)
#   -i  repeat check every N seconds (default 0 = single run)
#   -l  log file (default ./app_health.log)
#   -h  show this help
# UP   = HTTP 2xx or 3xx.  DOWN = 4xx/5xx, timeout, or connection failure.
# Exit code: 0 = all UP, 1 = at least one DOWN, 2 = invalid args

RETRIES=3
TIMEOUT=5
INTERVAL=0
LOG_FILE=./app_health.log
CURL_OPTS=()

usage() {
  sed -n '2,14p' "$0"
}

is_pos_int() {
  [[ $1 =~ ^[1-9][0-9]*$ ]]
}

is_uint() {
  [[ $1 =~ ^[0-9]+$ ]]
}

while getopts "kLr:t:i:l:h" opt; do
  case $opt in
    k) CURL_OPTS+=(-k) ;;
    L) CURL_OPTS+=(-L) ;;
    r) RETRIES=$OPTARG ;;
    t) TIMEOUT=$OPTARG ;;
    i) INTERVAL=$OPTARG ;;
    l) LOG_FILE=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))

if [ $# -eq 0 ]; then
  usage >&2
  exit 2
fi

if ! is_pos_int "$RETRIES" || ! is_pos_int "$TIMEOUT" || ! is_uint "$INTERVAL"; then
  echo "Error: -r and -t must be >= 1, and -i must be >= 0." >&2
  exit 2
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "Error: curl is required but not installed." >&2
  exit 1
fi

mkdir -p "$(dirname "$LOG_FILE")" || {
  echo "Error: cannot create log directory for '$LOG_FILE'." >&2
  exit 1
}

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG_FILE"
}

check_url() {
  local url=$1 code=000 elapsed=0 attempt rc=0 out
  for ((attempt = 1; attempt <= RETRIES; attempt++)); do
    rc=0
    out=$(curl -s -o /dev/null -w '%{http_code} %{time_total}' \
      --max-time "$TIMEOUT" "${CURL_OPTS[@]}" "$url") || rc=$?
    read -r code elapsed <<< "$out"
    code=${code:-000}
    elapsed=${elapsed:-0}
    if [[ $code =~ ^[23][0-9][0-9]$ ]]; then
      log "[UP]   $url -> HTTP $code (${elapsed}s, attempt $attempt)"
      return 0
    fi
    if [ "$attempt" -lt "$RETRIES" ]; then
      sleep 1
    fi
  done

  if [ "$code" = "000" ]; then
    log "[DOWN] $url -> no response (timeout/connection failure, curl exit $rc)"
  else
    log "[DOWN] $url -> HTTP $code (${elapsed}s)"
  fi
  return 1
}

run_checks() {
  local status=0 url
  for url in "$@"; do
    check_url "$url" || status=1
  done
  return "$status"
}

if [ "$INTERVAL" -gt 0 ]; then
  while true; do
    run_checks "$@" || true
    sleep "$INTERVAL"
  done
else
  run_checks "$@"
fi
