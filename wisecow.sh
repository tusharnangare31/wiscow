#!/usr/bin/env bash
set -m

SRVPORT=${SRVPORT:-4499}
RSPFILE=${RSPFILE:-response}

cleanup() {
	local p
	while read -r p; do
		if [ -n "$p" ]; then
			kill -TERM -"$p" 2>/dev/null || kill -TERM "$p" 2>/dev/null || true
		fi
	done < <(jobs -p 2>/dev/null || true)
	wait 2>/dev/null || true
	rm -f "$RSPFILE"
	exit 0
}

trap cleanup SIGTERM SIGINT

get_api() {
	local line
	read -r line || true
}

handleRequest() {
	# 1) Process the request
	get_api
	local mod body byte_len
	mod=$(fortune)
	body="<pre>$(cowsay "$mod")</pre>"$'\n'
	byte_len=$(printf '%s' "$body" | wc -c | tr -d ' ')

	{
		printf 'HTTP/1.1 200 OK\r\n'
		printf 'Content-Type: text/html; charset=utf-8\r\n'
		printf 'Content-Length: %s\r\n' "$byte_len"
		printf 'Connection: close\r\n'
		printf '\r\n'
		printf '%s' "$body"
	} > "$RSPFILE"
}

prerequisites() {
	local cmd
	for cmd in cowsay fortune nc; do
		if ! command -v "$cmd" >/dev/null 2>&1; then
			echo "Install prerequisites (missing: $cmd)."
			exit 1
		fi
	done
}

main() {
	prerequisites
	rm -f "$RSPFILE"
	mkfifo "$RSPFILE"
	echo "Wisdom served on port=$SRVPORT..."

	while true; do
		cat "$RSPFILE" | nc -lN "$SRVPORT" | handleRequest &
		wait
		sleep 0.01
	done
}

main
