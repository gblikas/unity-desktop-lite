#!/bin/bash
if [ "$1 $2 $3" = "buildx imagetools inspect" ] && [ -n "${STUB_FAIL_TAG}" ] && [[ "$4" == *":${STUB_FAIL_TAG}" ]]; then
    printf '%s\n' "${STUB_STDERR}" >&2
    exit 1
fi
if [ "$1 $2 $3" = "buildx imagetools create" ] && [ -n "${STUB_SKIP_CREATE}" ]; then
    exit 0
fi
mapfile -t candidates < <(type -a -P docker)
for candidate in "${candidates[@]}"; do
    [ "${candidate}" -ef "$0" ] || exec "${candidate}" "$@"
done
echo "the docker stub found no other docker on PATH" >&2
exit 127
