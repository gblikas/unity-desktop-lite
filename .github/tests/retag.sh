#!/bin/bash
here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
. "${here}/lib.sh"
subject="${1:-${here}/../scripts/retag.sh}"
REGISTRY="${REGISTRY:-localhost:5000}"
IMG="${REGISTRY}/retag-test-$(date +%s)-$$-${RANDOM}/unity-2022/2022.3.11f1"
T="$(mktemp -d)" || exit 1
trap 'rm -rf "${T}"' EXIT
export RUNNER_TEMP="${T}/runner-temp"
export BUILDX_CONFIG="${T}/buildx"
mkdir "${RUNNER_TEMP}" "${T}/image" "${T}/stub"
cp "${here}/stubs/docker.sh" "${T}/stub/docker"
chmod +x "${T}/stub/docker"
printf 'FROM scratch\nCOPY marker /marker\n' > "${T}/image/Dockerfile"

registry_answers() {
    local deadline=$((SECONDS + 30)) direct_hosts="${no_proxy:-${NO_PROXY:-}}"
    [ "${direct_hosts}" = '*' ] || direct_hosts="localhost,127.0.0.1,::1${direct_hosts:+,${direct_hosts}}"
    until OUT="$(curl -fsS -o /dev/null --noproxy "${direct_hosts}" --max-time 5 "http://${REGISTRY}/v2/" 2>&1)"; do
        RC=$?
        [ "${SECONDS}" -lt "${deadline}" ] || return 1
        sleep 1
    done
}

publish() {
    local status=0
    echo "$1" > "${T}/image/marker"
    BUILDX_NO_DEFAULT_ATTESTATIONS=1 docker build -q -t "${IMG}:latest" "${T}/image" > /dev/null || return 1
    docker push -q "${IMG}:latest" > /dev/null || status=1
    docker image rm "${IMG}:latest" > /dev/null
    return "${status}"
}

inspect() {
    docker buildx imagetools inspect "${IMG}:$1" --format "{{.Manifest.$2}}" 2> /dev/null
}

dig() {
    inspect "$1" Digest
}

repeat() {
    local blank
    printf -v blank '%*s' "$2" ''
    echo "${blank// /$1}"
}

run() {
    OUT="$(IMAGE="${IMG}" RETAG_FROM="$1" RETAG_TO="$2" bash "${subject}" 2>&1)"
    RC=$?
}

stubbed() {
    PATH="${T}/stub:${PATH}" run "$@"
}

is() {
    local actual
    actual="$(dig "$2")"
    if [ -n "${actual}" ] && [ "${actual}" = "$3" ]; then
        ok "$1"
    else
        OUT="$2 is '${actual}', expected '$3'"
        bad "$1"
    fi
}

absent() {
    local actual
    actual="$(dig "$2")"
    if [ -z "${actual}" ]; then
        ok "$1"
    else
        OUT="$2 exists and is '${actual}'"
        bad "$1"
    fi
}

differ() {
    if [ -n "$2" ] && [ -n "$3" ] && [ "$2" != "$3" ]; then
        ok "$1"
    else
        OUT="'$2' and '$3'"
        bad "$1"
    fi
}

kind() {
    local media shape=manifest
    media="$(inspect "$2" MediaType)"
    case "${media}" in
        "") shape=unreadable ;;
        application/vnd.oci.image.index.v1+json) shape=index ;;
        application/vnd.docker.distribution.manifest.list.v2+json) shape=index ;;
    esac
    if [ "${shape}" = "$3" ]; then
        ok "$1"
    else
        OUT="$2 has media type '${media}'"
        bad "$1"
    fi
}

filled() {
    if [ -n "$(ls -A "$2" 2> /dev/null)" ]; then
        ok "$1"
    else
        OUT="$2 is empty or missing"
        bad "$1"
    fi
}

if registry_answers; then
    ok "the registry answers on /v2/"
else
    bad "the registry answers on /v2/ (http://${REGISTRY}/v2/ did not return 200 within 30 seconds; start a throwaway registry with 'docker run -d --rm -p 127.0.0.1:5000:5000 registry:2' or set REGISTRY to one that is running; every run of this test leaves a small repository retag-test-* there)"
    finish
    exit 1
fi

curl() { printf '%s\n' "$@"; }
no_proxy='' NO_PROXY='' registry_answers
line "with no exclusions in the environment, the probe gives curl the loopback names to ask without a proxy" 'localhost,127.0.0.1,::1'
no_proxy=a.example NO_PROXY=b.example registry_answers
line "with a list in no_proxy, the probe adds it after the loopback names, because --noproxy replaces the lists of the environment" 'localhost,127.0.0.1,::1,a.example'
no_proxy='' NO_PROXY=b.example registry_answers
line "with no_proxy empty, the probe adds the list in NO_PROXY, as curl itself would choose" 'localhost,127.0.0.1,::1,b.example'
no_proxy='*' NO_PROXY='' registry_answers
line "with a lone * in no_proxy, the probe gives curl the * without the loopback names: curl takes * for every host only when it is the whole list" '*'
unset -f curl

publish old-image
OLD="$(dig latest)"
echo "OLD=${OLD}"
kind "the old image is a single manifest" latest manifest
filled "buildx writes its state into the temporary directory" "${T}/buildx"

echo "1. missing inputs"
run "" 2023-12
rc "empty retag_from fails" 1
has "says to set both" "Set both retag_from and retag_to"
run latest ""
rc "empty retag_to fails" 1
has "says to set both" "Set both retag_from and retag_to"
absent "nothing was created" 2023-12

echo "2. same tag on both sides"
run latest latest
rc "latest -> latest fails" 1
has "explains" "nothing to copy"
has "reports it as a GitHub error annotation" "::error::retag_from and retag_to are both"

echo "3. keep a rollback point"
run latest 2023-12
rc "exit 0" 0
has "notes the tag is new" "does not exist yet"
is "2023-12 is the old image" 2023-12 "${OLD}"

echo "4. repeat: idempotent"
run latest 2023-12
rc "exit 0" 0
has "says nothing to do" "nothing to do"

echo "5. publish a new image as latest, then repeat the same command"
publish new-image
NEW="$(dig latest)"
echo "NEW=${NEW}"
differ "latest moved to a different image" "${NEW}" "${OLD}"
kind "the new image is a single manifest" latest manifest
run latest 2023-12
rc "moving a rollback point is refused" 1
has "explains" "already exists and is a different image"
is "2023-12 is still the old image" 2023-12 "${OLD}"
run "${NEW}" 2023-12
rc "moving a rollback point to an image named by digest is refused" 1
is "2023-12 is still the old image after that" 2023-12 "${OLD}"
run 2023-12 Latest
rc "a tag named Latest can be created like any other new tag" 0
run latest Latest
rc "moving a tag named Latest is refused: only latest itself, in lower case, may be moved" 1
is "Latest is still the old image" Latest "${OLD}"

echo "6. new rollback point for the new image"
run latest 2026-11
rc "exit 0" 0
is "2026-11 is the new image" 2026-11 "${NEW}"

echo "7. roll back"
run 2023-12 latest
rc "exit 0" 0
has "prints what latest was" ":latest was ${NEW}"
is "latest is the old image" latest "${OLD}"
is "2026-11 still is the new image" 2026-11 "${NEW}"

echo "8. undo the rollback by digest"
run "${NEW}" latest
rc "exit 0" 0
has "prints what latest was" ":latest was ${OLD}"
is "latest is the new image again" latest "${NEW}"

echo "9. source does not exist"
run no-such-tag latest
rc "fails" 1
has "explains" "Cannot read"
is "latest unchanged" latest "${NEW}"
run "sha256:$(repeat 0 64)" latest
rc "unknown digest fails" 1
is "latest unchanged" latest "${NEW}"

echo "10. source is an image index"
docker buildx imagetools create --tag "${IMG}:as-index" "${IMG}:2023-12" > /dev/null 2>&1
IDX="$(dig as-index)"
echo "as-index: ${IDX} ($(inspect as-index MediaType))"
kind "as-index is an image index" as-index index
differ "the index has its own digest" "${IDX}" "${OLD}"
run as-index index-copy
rc "exit 0" 0
is "copy has the index's digest" index-copy "${IDX}"

echo "11. registry error other than 'not found' when reading the target"
STUB_FAIL_TAG=2027-01 STUB_STDERR="ERROR: failed to authorize: failed to fetch oauth token: unexpected status: 403 Forbidden" stubbed latest 2027-01
rc "fails closed" 1
has "explains" "Cannot tell whether"
has "shows the registry's message" "403 Forbidden"
absent "nothing was created" 2027-01
filled "the script keeps its scratch file in RUNNER_TEMP" "${RUNNER_TEMP}"

echo "12. inputs that are not a tag name or a digest"
before_2023="$(dig 2023-12)"
for value in 'bad tag!' "2023-12@sha256:$(repeat a 64)" "latest@sha256:$(repeat b 64)" '-x' 'a/b' "${IMG}:latest" "$(repeat x 129)" "sha256:$(repeat d 64)"; do
    run latest "${value}"
    rc "retag_to '${value:0:24}' is refused" 1
    has "says why" "retag_to must be a tag name"
done
for value in 'la test' 'sha256:abc' "latest@sha256:$(repeat c 64)" '../x'; do
    run "${value}" 2099-01
    rc "retag_from '${value:0:24}' is refused" 1
    has "says why" "retag_from must be a tag name or a sha256: digest"
done
is "latest unchanged" latest "${NEW}"
is "2023-12 unchanged" 2023-12 "${before_2023}"
absent "nothing was created" 2099-01

echo "12b. an error that merely mentions 'not found' is not taken for a missing tag"
STUB_FAIL_TAG=2023-12 STUB_STDERR=$'WARNING: credential helper not found\nERROR: unexpected status from HEAD request: 503 Service Unavailable' stubbed latest 2023-12
rc "fails closed" 1
has "explains" "Cannot tell whether"
is "2023-12 unchanged" 2023-12 "${before_2023}"

echo "12c. the copy reports success but the tag is still another image"
STUB_SKIP_CREATE=1 stubbed 2023-12 latest
rc "fails" 1
has "says what the tag is and what was expected" ":latest is ${NEW}, expected ${OLD}."

echo "12d. the copy reports success but the tag does not exist"
STUB_SKIP_CREATE=1 stubbed latest 2031-01
rc "fails" 1
hasnt "stops at the failed read instead of comparing an empty digest" ":2031-01 is , expected"

echo "12e. the release workflow, whose re-tag step runs only by hand"
OUT="$( { cd "${here}/../.." && grep -x -E ' +run: bash \.github/scripts/retag\.sh' .github/workflows/devcontainer-build-and-push-release.yml && ls .github/scripts/retag.sh; } 2>&1)"
RC=$?
rc "it runs .github/scripts/retag.sh, and that file is in the repository" 0

echo "13. final state"
for tag in latest 2023-12 2026-11; do
    echo "   ${tag} -> $(dig "${tag}")"
done
finish
