#!/bin/bash
# Run with bash .github/tests/unity-license.sh as an unprivileged user.
set -euo pipefail
if (( EUID == 0 )); then
    echo "Run the license tests as a non-root user." >&2
    exit 2
fi

here=$(dirname "$(readlink -f "$0")")
helper="$here/../../.devcontainer/local-features/unity-license-activate/unity-license.sh"
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
trap 'echo "Failed at line $LINENO: $BASH_COMMAND" >&2' ERR
install -D -m 755 "$here/fake-unity.sh" "$home/Editor/Unity"
serial="$home/.local/share/unity3d/Unity/Unity_lic.ulf"
named="$home/.config/unity3d/Unity/licenses/UnityEntitlementLicense.xml"
logs="$home/.cache/unity-license"
username=developer@example.com
password='fake password * with spaces'
credentials=()

run() {
    local expected=$1 scenario=$2 status=0 output
    shift 2
    rm -f "$home/args"
    # Even when tracing is enabled, the helper must keep credentials out of the output.
    output=$(env -i PATH="$PATH" HOME="$home" UNITY_INSTALL_DIR="$home" \
        SCENARIO="$scenario" "${credentials[@]}" bash -x "$helper" "$@" 2>&1) || status=$?
    if [[ $output == *"$password"* ]]; then
        echo "The helper printed the password." >&2
        exit 1
    fi
    if (( status != expected )); then
        echo "$*: expected exit $expected, got $status. $output" >&2
        exit 1
    fi
}

expect_call() {
    local operation=$1
    shift
    diff -u <(printf '%s\n' -quit -batchmode -nographics "$@" \
        -username "$username" -password "$password" -logFile "$logs/$operation.log") "$home/args"
}

echo "Missing credentials allow startup but prevent a return"
run 0 serial activate
[[ ! -e $home/args ]]
run 1 return-serial return
[[ ! -e $home/args ]]

echo "Editor success without a license file leaves a private failure log"
credentials=("UNITY_USERNAME=$username" "UNITY_PASSWORD=$password" UNITY_SERIAL=SC-123)
run 0 no-result activate
[[ $(stat -c %a "$logs/activate.log") == 600 && ! -e $serial ]]

echo "Serial activation runs only once"
run 0 serial activate
expect_call activate -serial SC-123
[[ -s $serial && ! -e $logs/activate.log ]]
run 0 serial activate
[[ ! -e $home/args ]]

echo "Failed forced activation restores the old license and removes the refused one"
credentials=("UNITY_USERNAME=$username" "UNITY_PASSWORD=$password")
run 0 refused activate --force
expect_call activate -serial
[[ $(cat "$serial") == "serial license" && ! -e $named ]]
[[ $(stat -c %a "$logs/activate.log") == 600 ]]

echo "A stale log and a zero exit code do not confirm a return"
echo "Successfully returned ULF license" > "$logs/return.log"
run 1 no-result return
expect_call return -returnlicense
[[ -s $serial ]]

echo "A partial return keeps the license that Unity did not return"
echo "another entitlement" > "$named"
run 1 return-named return
[[ -s $serial && ! -e $named ]]
run 0 return-serial return
[[ ! -e $serial && ! -e $logs/return.log ]]

echo "Named-user activation and a confirmed return with a nonzero exit code"
run 0 named activate
expect_call activate -serial
[[ -s $named && ! -e $logs/activate.log ]]
run 0 named activate
[[ ! -e $home/args ]]
run 0 return-named return
expect_call return -returnlicense
[[ ! -e $named && ! -e $logs/return.log ]]
