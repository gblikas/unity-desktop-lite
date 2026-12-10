#!/bin/bash
mapfile -t repo_env < <(git rev-parse --local-env-vars)
unset GITHUB_ACTIONS "${repo_env[@]}"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null LC_ALL=C
work=$(mktemp -d) || exit 1
trap 'rm -rf "${work}"' EXIT
export GIT_CEILING_DIRECTORIES=${work}
export TMPDIR=${work}/tmp HOME=${work}/home XDG_CONFIG_HOME=${work}/home/.config
mkdir "${TMPDIR}" "${HOME}"

new() {
    R=$(mktemp -d "${work}/repo.XXXXXX") || exit 1
    git -C "${R}" init -q -b main
    git -C "${R}" config user.name tester
    git -C "${R}" config user.email tester@example.com
}

put() {
    mkdir -p "$(dirname "${R}/$1")"
    printf '%s\n' "${@:2}" > "${R}/$1"
    git -C "${R}" add -- "$1"
}

fill() {
    seq "$2" > "${R}/$1"
    git -C "${R}" add -- "$1"
}

commit() {
    git -C "${R}" commit -q -m "$1"
}

run() {
    OUT=$(cd "${R}" && "$@" 2>&1 < /dev/null)
    RC=$?
}

check() {
    run bash "${subject}" "$@"
}

only() {
    new
    put "$@"
    check
}
