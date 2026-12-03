#!/bin/bash
if [ "$*" = "-u" ]; then
    echo 0
    exit 0
fi
rest=""
IFS=: read -r -a dirs <<< "$PATH"
for dir in "${dirs[@]}"; do
    [ "${dir:-.}/id" -ef "$0" ] || rest="${rest:+$rest:}$dir"
done
PATH="$rest"
exec id "$@"
