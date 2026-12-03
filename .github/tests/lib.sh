#!/bin/bash
pass=0
fail=0
OUT=""
RC=0

ok() {
    pass=$((pass + 1))
    echo "  ok   $1"
}

bad() {
    fail=$((fail + 1))
    echo "  FAIL $1"
    echo "       rc=${RC} out: $(echo "${OUT}" | tr '\n' '|')"
}

has() {
    case "${OUT}" in
        *"$2"*) ok "$1" ;;
        *) bad "$1 (expected: $2)" ;;
    esac
}

hasnt() {
    case "${OUT}" in
        *"$2"*) bad "$1 (unexpected: $2)" ;;
        *) ok "$1" ;;
    esac
}

rc() {
    if [ "${RC}" -eq "$2" ]; then
        ok "$1"
    else
        bad "$1 (expected rc $2)"
    fi
}

yes_() {
    if eval "$2"; then
        ok "$1"
    else
        bad "$1"
    fi
}

line() {
    if grep -q -F -x -e "$2" <<< "${OUT}"; then
        ok "$1"
    else
        bad "$1 (expected the line: $2)"
    fi
}

lines() {
    local seen
    seen=$(printf '%s' "${OUT}" | grep -c '')
    if [ "${seen}" -eq "$2" ]; then
        ok "$1"
    else
        bad "$1 (expected $2 lines of output, saw ${seen})"
    fi
}

finish() {
    echo
    echo "passed: ${pass}, failed: ${fail}"
    [ "${fail}" -eq 0 ]
}
