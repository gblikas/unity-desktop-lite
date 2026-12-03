#!/bin/bash
set -e

fail() {
  echo "::error::$*"
  exit 1
}
digest() {
  docker buildx imagetools inspect "$1" --format '{{.Manifest.Digest}}'
}

[ -n "${RETAG_FROM}" ] && [ -n "${RETAG_TO}" ] || fail "Set both retag_from and retag_to (got '${RETAG_FROM}' and '${RETAG_TO}')."
[[ "${RETAG_FROM}" =~ ^([A-Za-z0-9_][A-Za-z0-9_.-]{0,127}|sha256:[0-9a-f]{64})$ ]] || fail "retag_from must be a tag name or a sha256: digest, not '${RETAG_FROM}'."
[[ "${RETAG_TO}" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] || fail "retag_to must be a tag name, not '${RETAG_TO}'."
[ "${RETAG_FROM}" != "${RETAG_TO}" ] || fail "retag_from and retag_to are both '${RETAG_TO}', so there is nothing to copy. To roll back, retag_from is the rollback point and retag_to is latest."
case "${RETAG_FROM}" in
  sha256:*) source="${IMAGE}@${RETAG_FROM}" ;;
  *) source="${IMAGE}:${RETAG_FROM}" ;;
esac
target="${IMAGE}:${RETAG_TO}"

from="$(digest "${source}")" || fail "Cannot read ${source}."
echo "${source} is ${from}"
if previous="$(digest "${target}" 2> "${RUNNER_TEMP}/inspect.err")"; then
  echo "${target} was ${previous}"
elif grep -q -F -- "${target}: not found" "${RUNNER_TEMP}/inspect.err"; then
  previous=""
  echo "${target} does not exist yet"
else
  cat "${RUNNER_TEMP}/inspect.err"
  fail "Cannot tell whether ${target} already exists."
fi
if [ "${previous}" = "${from}" ]; then
  echo "${target} is already that image; nothing to do."
  exit 0
fi
[ -z "${previous}" ] || [ "${RETAG_TO}" = "latest" ] || fail "${target} already exists and is a different image. Choose a tag name that is not in use."

docker buildx imagetools create --prefer-index=false --tag "${target}" "${source}"
to="$(digest "${target}")"
echo "${target} is ${to}"
[ "${from}" = "${to}" ] || fail "${target} is ${to}, expected ${from}."
