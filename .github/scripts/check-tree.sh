#!/bin/bash
set -u
export LC_ALL=C

allowed_comments=()

vendored_sha256='a234e2e2b83d8d32c884a89594b5d87d3c18e22c9026a7044d3906c07da6a38d'
max_lines=400
no_rule='there is no rule for this kind of file, add one to .github/scripts/check-tree.sh'
not_regular='is a symbolic link, a submodule or a directory where a file is tracked, and the rules are checked in regular files only'
newline=$'\n'

checked=0
exempt=0
binary=0
violations=0

die() {
    echo "check-tree: $1" >&2
    exit 1
}

violation() {
    violations=$((violations + 1))
    printf '%s\n' "${1//[[:cntrl:]]/?}"
}

is_text() {
    [ ! -s "$1" ] || grep -Iq '' < "$1"
}

is_allowed() {
    local entry
    for entry in "${allowed_comments[@]}"; do
        if [ "${entry}" = "$1" ]; then
            return 0
        fi
    done
    return 1
}

check_comments() {
    local path=$1 pattern=$2 hit
    while IFS= read -r hit; do
        if [[ ${path} != *.sh || ${hit} != '1:#!'* ]] && ! is_allowed "${path}:${hit#*:}"; then
            violation "${path}:${hit%%:*}: comment line"
        fi
    done < <(grep -anE "${pattern}" < "${path}")
}

check_length() {
    local lines
    lines=$(awk 'END{print NR}' < "$1")
    if [ "${lines}" -gt "${max_lines}" ]; then
        violation "$1: ${lines} lines, the limit is ${max_lines}"
    fi
}

((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 404)) || die "bash 4.4 or newer is needed, and this is bash ${BASH_VERSION}"
[ "$#" -le 1 ] || die "usage: check-tree.sh [<base-ref>]"
top=$(git rev-parse --show-toplevel) || die "the current directory is not inside a git work tree"
cd "${top}" || die "cannot enter ${top}"

base_ref=${1:-}
if [ -n "${base_ref}" ]; then
    governing=$(git diff --name-only --no-renames --end-of-options "${base_ref}...HEAD" -- .github/ .claude/ .mcp.json) ||
        die "cannot compare HEAD with ${base_ref}: is the ref known and its history fetched?"
    if [ -n "${governing}" ]; then
        echo "Governing files changed:"
        echo "  ${governing//${newline}/${newline}  }"
        if [ "${GITHUB_ACTIONS:-}" = true ]; then
            escaped=${governing//%/%25}
            echo "::notice title=Governing files changed::${escaped//${newline}/, }"
        fi
    fi
fi

listing=$(mktemp) || die "cannot create a temporary file"
trap 'rm -f "${listing}"' EXIT
git ls-files -z > "${listing}" || die "cannot list the tracked files"
mapfile -d '' -t paths < "${listing}"

for path in "${paths[@]}"; do
    if [ -L "${path}" ] || [ -d "${path}" ]; then
        violation "${path}: ${not_regular}"
        continue
    fi
    [ -f "${path}" ] || continue
    if [ "${path}" = LICENSE ]; then
        exempt=$((exempt + 1))
        continue
    fi
    [ -r "${path}" ] || die "cannot read ${path}"
    if [[ ${path} =~ ^unity-[^/]+/[^/]+/\.devcontainer/install\.sh$ ]]; then
        sum=$(sha256sum < "${path}")
        if [ "${sum%% *}" = "${vendored_sha256}" ]; then
            exempt=$((exempt + 1))
        else
            violation "${path}: differs from the vendored copy and is exempt only while unchanged (its SHA-256 is pinned in .github/scripts/check-tree.sh)"
        fi
        continue
    fi
    name=${path##*/}
    case "${name}" in
        *.md) kind=document ;;
        *.sh | Dockerfile | *.yml | *.yaml | .gitignore | .gitattributes | .dockerignore) kind=hash ;;
        *.json) kind=json ;;
        *.gif | *.png | *.jpg | *.jpeg) kind=image ;;
        *) kind=other ;;
    esac
    if ! is_text "${path}"; then
        case "${kind}" in
            image) binary=$((binary + 1)) ;;
            other) violation "${path}: ${no_rule}" ;;
            *) violation "${path}: is not a text file, so its lines cannot be checked" ;;
        esac
        continue
    fi
    checked=$((checked + 1))
    case "${kind}" in
        document)
            if [ "${name}" != README.md ] && [ "${path}" != .claude/CLAUDE.md ] && [ "${path%/*}" != .github/ISSUE_TEMPLATE ]; then
                violation "${path}: documents live in files named README.md, in issues and in pull requests, not in the tree"
            fi
            ;;
        hash)
            check_comments "${path}" '^[[:space:]]*#'
            ;;
        json)
            check_comments "${path}" '^[[:space:]]*(//|/\*)'
            ;;
        image | other)
            violation "${path}: ${no_rule}"
            ;;
    esac
    check_length "${path}"
done

if [ "${violations}" -gt 0 ]; then
    exit 1
fi
echo "check-tree: no violations (files checked: ${checked}, exempt: ${exempt}, binary: ${binary})"
