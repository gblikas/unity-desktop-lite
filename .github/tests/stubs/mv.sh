#!/bin/bash
dest="${*: -1}"
if [ -n "${FAIL_MV_TO:-}" ] && [[ "$dest" == "$FAIL_MV_TO"* ]]; then
    echo "mv: cannot move to '$dest': simulated failure" >&2
    exit 1
fi
rest=""
IFS=: read -r -a dirs <<< "$PATH"
for dir in "${dirs[@]}"; do
    [ "${dir:-.}/mv" -ef "$0" ] || rest="${rest:+$rest:}$dir"
done
PATH="$rest"
exec mv "$@"
