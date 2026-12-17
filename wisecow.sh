#!/usr/bin/env bash
set -m

SRVPORT=${SRVPORT:-4499}
RSPFILE=${RSPFILE:-response}

cleanup() {
	local p
	for p in $(jobs -p 2>/dev/null || true); do
		kill -TERM -"$p" 2>/dev/null || kill -TERM "$p" 2>/dev/null || true
	done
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
	command -v cowsay >/dev/null 2>&1 &&
	command -v fortune >/dev/null 2>&1 &&
	command -v nc >/dev/null 2>&1 ||
		{
			echo "Install prerequisites (cowsay, fortune, nc)."
			exit 1
		}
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
