#!/usr/bin/env bash
# Application Health Checker
# Determines whether an application is UP or DOWN from its HTTP status code.
#
# Usage:  ./app_health_checker.sh [-k] [-r RETRIES] [-t TIMEOUT] [-l LOGFILE] URL [URL...]
#   -k  allow self-signed TLS certificates
#   -r  retries before declaring DOWN (default 3)
#   -t  per-request timeout in seconds (default 5)
#   -l  log file (default ./app_health.log)
# UP   = HTTP 2xx or 3xx.  DOWN = 4xx/5xx, timeout, or connection failure.
# Exit code: 0 = all UP, 1 = at least one DOWN

RETRIES=3; TIMEOUT=5; LOG_FILE=./app_health.log; CURL_OPTS=()
while getopts "kr:t:l:" opt; do
  case $opt in
    k) CURL_OPTS+=(-k) ;;
    r) RETRIES=$OPTARG ;;
    t) TIMEOUT=$OPTARG ;;
    l) LOG_FILE=$OPTARG ;;
    *) sed -n '2,11p' "$0"; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 0 ] && { sed -n '2,11p' "$0"; exit 2; }

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG_FILE"; }

check_url() {
  local url=$1 code attempt
  for ((attempt = 1; attempt <= RETRIES; attempt++)); do
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" "${CURL_OPTS[@]}" "$url")
    if [[ $code =~ ^[23][0-9][0-9]$ ]]; then
      log "[UP]   $url -> HTTP $code (attempt $attempt)"
      return 0
    fi
    sleep 1
  done
  if [ "$code" = "000" ]; then
    log "[DOWN] $url -> no response (timeout/connection refused)"
  else
    log "[DOWN] $url -> HTTP $code"
  fi
  return 1
}

status=0
for url in "$@"; do check_url "$url" || status=1; done
exit $status
