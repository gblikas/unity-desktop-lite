#!/bin/bash
here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
. "$here/lib.sh"
subject="${1:-$here/../../.devcontainer/local-features/unity-license-activate/unity-license.sh}"
SCRIPT="$(readlink -f "$subject")"
if [ ! -f "$SCRIPT" ]; then
    echo "usage: $0 [<path to unity-license.sh>]; not a file: $subject" >&2
    exit 2
fi
if [ "${EUID}" -eq 0 ]; then
    printf -v again ' %q' "$0" "$@"
    echo "$0: refusing to run as root: this test runs unity-license.sh, and a faulty copy of it that runs as root can move or delete system files. Run it as another user, for example: runuser -u nobody -- bash${again}" >&2
    exit 2
fi
T="$(mktemp -d)" || exit 2
trap 'rm -rf "$T"' EXIT

install -D -m 755 "$here/stubs/unity.sh" "$T/unity/Editor/Unity"
install -D -m 755 "$here/stubs/mv.sh" "$T/stubmv/mv"
install -D -m 755 "$here/stubs/id.sh" "$T/stubid/id"
install -D -m 755 "$here/stubs/unity.sh" "$T/stubtimeout/timeout"

newhome() { H="$(mktemp -d "$T/home.XXXX")" || exit 2; }

ul() {
    local envs=()
    while [ "$1" != "--" ]; do envs+=("$1"); shift; done
    shift
    OUT="$(env -i PATH="$PATH" HOME="$H" UNITY_INSTALL_DIR="$T/unity" FAKE_ARGV_LOG="$H/argv.log" "${envs[@]}" bash "$SCRIPT" "$@" 2>&1)"
    RC=$?
}

calls() { local n; n="$(grep -c '^CALL' "$H/argv.log" 2>/dev/null)"; if [ "${n:-0}" -eq "$2" ]; then ok "$1"; else bad "$1 (expected $2 Unity calls, saw ${n:-0})"; fi; }
argv_has() { if grep -q -F -x -- "  <$2>" "$H/argv.log" 2>/dev/null; then ok "$1"; else bad "$1 (no argument <$2>)"; fi; }
ULF() { echo "$H/.local/share/unity3d/Unity/Unity_lic.ulf"; }
XML() { echo "$H/.config/unity3d/Unity/licenses/UnityEntitlementLicense.xml"; }
LOGS() { echo "$H/.cache/unity-license"; }
CREDS=(UNITY_USERNAME=dev@example.com "UNITY_PASSWORD=Pa55 w*rd")

echo "1. no credentials"
newhome
ul -- activate
rc "exit 0 so the container still starts" 0
has "names both missing secrets" "UNITY_USERNAME UNITY_PASSWORD not set"
has "mentions write access" "write access"
calls "Unity not started" 0
ul UNITY_USERNAME=dev@example.com -- activate
has "names only the missing one" "not activated: UNITY_PASSWORD not set"
ul --
has "no argument means activate" "not activated"

echo "2. serial activation"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 -- activate
rc "exit 0" 0
has "reports activation" "Unity license activated"
calls "Unity started once" 1
argv_has "-serial passed" "-serial"
argv_has "serial key passed" "SC-1234"
argv_has "password is one argument" "Pa55 w*rd"
hasnt "password not echoed" "Pa55"
yes_ "log removed after success" '[ ! -e "$(LOGS)/activate.log" ]'

echo "3. already licensed"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 -- activate
rc "exit 0" 0
has "says a file is present" "already present"
has "points to --force" "activate --force"
calls "Unity not started again" 1
ul -- status
has "status: present" "A Unity license file is present"

echo "4. forced activation"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 -- activate --force
has "reports activation" "Unity license activated"
calls "Unity started again" 2
yes_ "nothing left behind in the log directory" '[ -z "$(ls -A "$(LOGS)")" ]'
echo "old license" > "$(ULF)"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 FAKE_MODE=fail -- activate --force
rc "a failed forced activation exits 0" 0
has "and is reported" "activation failed; see"
has "says the old files are back" "previous license files were put back"
yes_ "the previous license file is back, unchanged" '[ "$(cat "$(ULF)")" = "old license" ]'
yes_ "no copy is left behind" '! ls -d "$(LOGS)"/replaced.* > /dev/null 2>&1'
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 FAKE_MODE=named-nogrant -- activate --force
has "a forced activation that leaves a useless new file is a failure" "activation failed; see"
yes_ "the previous license file is back" '[ "$(cat "$(ULF)")" = "old license" ]'
yes_ "the useless new file is gone" '[ ! -e "$(XML)" ]'
ul -- activate --force
has "--force without credentials says so" "not activated: UNITY_USERNAME UNITY_PASSWORD not set"
yes_ "and removes nothing" '[ -s "$(ULF)" ]'
ul "${CREDS[@]}" UNITY_INSTALL_DIR=/nonexistent -- activate --force
has "--force without the Editor says so" "Unity Editor not found"
yes_ "and removes nothing" '[ -s "$(ULF)" ]'

echo "4a. forced activation when license files cannot be moved"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 -- activate
echo "old license" > "$(ULF)"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 PATH="$T/stubmv:$PATH" FAIL_MV_TO="$(LOGS)/replaced" -- activate --force
rc "exit 0" 0
has "says the file could not be set aside" "aside; nothing was activated"
calls "Unity not started" 1
yes_ "the license file is untouched" '[ "$(cat "$(ULF)")" = "old license" ]'
yes_ "no folder is left behind" '! ls -d "$(LOGS)"/replaced.* > /dev/null 2>&1'
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=fail PATH="$T/stubmv:$PATH" FAIL_MV_TO="$H/.local/share" -- activate --force
rc "exit 0" 0
has "reports the failed activation" "activation failed; see"
has "says where the old files are kept" "they are kept in $(LOGS)/replaced."
hasnt "does not claim they were put back" "were put back"
yes_ "the only copy of the old license is still there" '[ "$(cat "$(LOGS)"/replaced.*/Unity_lic.ulf)" = "old license" ]'
newhome
ul "${CREDS[@]}" FAKE_MODE=named -- activate
echo "old named-user license" > "$(XML)"
ul "${CREDS[@]}" FAKE_MODE=fail -- activate --force
has "a named-user file is put back too" "previous license files were put back"
yes_ "unchanged" '[ "$(cat "$(XML)")" = "old named-user license" ]'
yes_ "no folder is left behind" '! ls -d "$(LOGS)"/replaced.* > /dev/null 2>&1'

echo "5. return (serial)"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1234 -- activate
ul -- return
rc "return without credentials fails" 1
has "explains" "Cannot return the license"
has "does not tell you to run activate" "run this command again"
ul "${CREDS[@]}" UNITY_INSTALL_DIR=/nonexistent -- return
rc "return without the Editor fails" 1
has "says so" "Unity Editor not found"
yes_ "license file kept" '[ -s "$(ULF)" ]'
ul "${CREDS[@]}" -- return
rc "exit 0" 0
has "reports return" "Unity license returned"
argv_has "-returnlicense passed" "-returnlicense"
yes_ "log removed after success" '[ ! -e "$(LOGS)/return.log" ]'
ul -- status
has "status: none" "No Unity license file is present"

echo "5a. return with no license file still asks Unity"
newhome
ul "${CREDS[@]}" FAKE_MODE=fail -- return
rc "nothing returned and nothing here exits 0" 0
has "says what happened" "did not report a returned license"
has "points to My Seats" "id.unity.com"
calls "Unity was asked" 1
ul "${CREDS[@]}" FAKE_MODE=named -- return
rc "a seat Unity can return without a local file is returned" 0
has "reports return" "Unity license returned"

echo "6. named-user activation (no serial)"
newhome
ul "${CREDS[@]}" FAKE_MODE=named -- activate
has "reports activation" "Unity license activated"
if grep -A1 -F -x -- "  <-serial>" "$H/argv.log" | grep -q -F -x -- "  <-username>"; then ok "-serial is followed directly by -username"; else bad "-serial is followed directly by -username"; fi
ul -- status
has "status: present" "A Unity license file is present"
ul "${CREDS[@]}" FAKE_MODE=named -- return
rc "named-user return exits 0 although Unity exits 1: after a named-user return Unity prints 'Successfully returned the entitlement license' and then exits 1" 0
has "reports return" "Unity license returned"
ul -- status
has "status: none (leftover file removed)" "No Unity license file is present"
ul "${CREDS[@]}" FAKE_MODE=named -- activate
has "next activation runs again" "Unity license activated"

echo "6a. what Unity's log says, not its exit status"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=serial62 -- activate
ul "${CREDS[@]}" FAKE_MODE=serial62 -- return
rc "serial return confirmed in the log exits 0 although Unity exits 1: after a serial return 2022.3.62f3 exits 1, 2022.3.11f1 exits 0" 0
has "reports return" "Unity license returned"
yes_ "returned license file removed" '[ ! -e "$(ULF)" ]'
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=both -- activate
has "serial plus named-user activation" "Unity license activated"
ul "${CREDS[@]}" FAKE_MODE=both -- return
rc "partial return exits 1" 1
has "reports failure" "Returning the license failed"
yes_ "the license that was not returned is kept" '[ -s "$(ULF)" ]'
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 -- activate
ul "${CREDS[@]}" FAKE_MODE=exit0 -- return
rc "exit 0 without a return in the log is a failure" 1
yes_ "license file kept" '[ -s "$(ULF)" ]'
ul "${CREDS[@]}" FAKE_MODE=nolog -- return
rc "exit 0 without any log is a failure: Unity does that when an argument equals -version" 1
yes_ "license file kept" '[ -s "$(ULF)" ]'
mkdir -p "$(LOGS)" && echo 'Successfully returned ULF license with serial number : "X"' > "$(LOGS)/return.log"
ul "${CREDS[@]}" FAKE_MODE=nolog -- return
rc "the log of an earlier run does not count" 1
yes_ "license file kept" '[ -s "$(ULF)" ]'
newhome
ul "${CREDS[@]}" FAKE_MODE=named-nogrant -- activate
has "a processed request without a license is a failure: 'Successfully activated the entitlement license' means the request was processed, not that a seat was granted" "activation failed; see"
yes_ "log kept" '[ -s "$(LOGS)/activate.log" ]'
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-BAD FAKE_MODE=serial-refused -- activate
has "a refused serial key is a failure, whatever else was activated: Unity exits 0 only after the license check passed, with or without a serial key" "activation failed; see"

echo "6b. XDG directories"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 XDG_DATA_HOME="$H/xdg-data" XDG_CONFIG_HOME="$H/xdg-config" XDG_CACHE_HOME="$H/xdg-cache" -- activate
has "activation found in XDG_DATA_HOME" "Unity license activated"
ul XDG_DATA_HOME="$H/xdg-data" XDG_CONFIG_HOME="$H/xdg-config" -- status
has "status: present" "A Unity license file is present"
yes_ "nothing created under the default path" '[ ! -e "$H/.local/share/unity3d" ] && [ ! -e "$H/.config/unity3d" ] && [ ! -e "$H/.cache/unity-license" ]'

echo "7. empty license files do not count"
newhome
mkdir -p "$(dirname "$(XML)")" "$(dirname "$(ULF)")"
: > "$(XML)"
: > "$(ULF)"
ul -- status
has "status: none" "No Unity license file is present"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 -- activate
calls "activation is attempted" 1
has "and works" "Unity license activated"

echo "8. failures"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=fail -- activate
rc "failed activation still exits 0" 0
has "reports failure" "activation failed; see"
yes_ "log kept, mode 600" '[ "$(stat -c %a "$(LOGS)/activate.log")" = "600" ]'
yes_ "log dir mode 700" '[ "$(stat -c %a "$(LOGS)")" = "700" ]'
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=nolicense -- activate
has "exit 0 without a license file is a failure" "activation failed; see"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 -- activate
ul "${CREDS[@]}" FAKE_MODE=fail -- return
rc "failed return exits 1" 1
has "reports failure" "Returning the license failed"
has "points to My Seats" "id.unity.com"
has "warns about the kept log" "delete it when done"
yes_ "license file kept after a failed return" '[ -s "$(ULF)" ]'
yes_ "return log kept, mode 600" '[ "$(stat -c %a "$(LOGS)/return.log")" = "600" ]'
newhome
ul "${CREDS[@]}" UNITY_INSTALL_DIR=/nonexistent -- activate
rc "missing Editor exits 0" 0
has "says the Editor is missing" "Unity Editor not found"

echo "9. hostile values, tracing and umask"
newhome
OUT="$(cd "$H" && umask 0000 && env -i PATH="$PATH" HOME="$H" UNITY_INSTALL_DIR="$T/unity" FAKE_ARGV_LOG="$H/argv.log" UNITY_USERNAME='a b@example.com' 'UNITY_PASSWORD=$(touch pwned) `touch pwned2` "q" *' UNITY_SERIAL='S 1' bash "$SCRIPT" activate 2>&1)"; RC=$?
argv_has "password passed literally" '$(touch pwned) `touch pwned2` "q" *'
argv_has "username with a space is one argument" "a b@example.com"
argv_has "serial with a space is one argument" "S 1"
yes_ "nothing executed" '[ ! -e "$H/pwned" ] && [ ! -e "$H/pwned2" ]'
yes_ "license dir private despite umask 0000" '[ "$(stat -c %a "$(dirname "$(ULF)")")" = "700" ]'
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 SHELLOPTS=xtrace -- activate
hasnt "tracing switched on from outside does not print the password" "Pa55"
has "and the activation still runs" "Unity license activated"
newhome
OUT="$(env -i PATH="$PATH" HOME="$H" UNITY_INSTALL_DIR="$T/unity" FAKE_ARGV_LOG="$H/argv.log" "${CREDS[@]}" bash -x "$SCRIPT" activate 2>&1)"; RC=$?
hasnt "bash -x does not print the password either" "Pa55"
newhome
ul UNITY_USERNAME=dev@example.com UNITY_PASSWORD=-secret FAKE_MODE=fail -- activate
has "warns about a password Unity cannot read" "cannot read a password that starts with '-'"
hasnt "without printing it" "secret"
ul UNITY_USERNAME=dev@example.com UNITY_PASSWORD=-1abc -- activate
hasnt "a dash followed by a digit is fine" "cannot read a password"

echo "10. usage"
newhome
for args in "bogus" "activate --bogus" "status extra" "return now" "activate --force extra" "status x y"; do
    read -r -a words <<< "$args"
    ul "${CREDS[@]}" -- "${words[@]}"
    rc "'$args' is rejected" 2
done
has "prints usage" "usage: unity-license"
calls "Unity never started" 0
ul "${CREDS[@]}" SUDO_USER=vscode PATH="$T/stubid:$PATH" -- activate
rc "refuses to run under sudo, where the license files would become root's" 2
has "says how to run it" "without sudo"
calls "Unity not started" 0

echo "11. how Unity is started"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 PATH="$T/stubtimeout:$PATH" -- activate
yes_ "Unity is started as timeout 600 Unity, with no option before the limit: timeout then sends SIGTERM after 600 seconds, so a hung activation that ends on SIGTERM does not keep the post-start command of the container running for ever" '[ "$(sed -n 2p "$H/argv.log" 2> /dev/null)" = "  <600>" ] && [ "$(sed -n 3p "$H/argv.log")" = "  <$T/unity/Editor/Unity>" ]'
argv_has "in batch mode" "-batchmode"
argv_has "without graphics" "-nographics"
argv_has "and told to quit" "-quit"
for stream in stdout stderr; do
    newhome
    ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_ARGV_LOG="/dev/$stream" -- activate
    hasnt "what Unity prints on $stream is not shown" "CALL argc"
done

echo "12. forced activation in a home where unity-license has not run before"
newhome
mkdir -p "$(dirname "$(ULF)")" && echo "old license" > "$(ULF)"
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 -- activate --force
has "a forced activation works although no log directory exists yet" "Unity license activated"

echo "13. return: arguments, warning and a return of the serial license alone"
newhome
ul "${CREDS[@]}" -- return
argv_has "the password is one argument on return too" "Pa55 w*rd"
ul 'UNITY_USERNAME=a b@example.com' UNITY_PASSWORD=-secret FAKE_MODE=fail -- return
argv_has "a username with a space is one argument on return too" "a b@example.com"
has "return warns about a password Unity cannot read too" "cannot read a password that starts with '-'"
newhome
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=both -- activate
ul "${CREDS[@]}" FAKE_MODE=serial -- return
rc "a return that gives back only the serial license exits 1" 1
yes_ "the named-user license that was not returned is kept: 'Failed to return entitlement license' in the log is not a return" '[ -s "$(XML)" ]'

echo "14. a named-user license under XDG_CONFIG_HOME"
newhome
XDG=(XDG_DATA_HOME="$H/xdg-data" XDG_CONFIG_HOME="$H/xdg-config" XDG_CACHE_HOME="$H/xdg-cache")
XDGXML="$H/xdg-config/unity3d/Unity/licenses/UnityEntitlementLicense.xml"
ul "${CREDS[@]}" FAKE_MODE=named "${XDG[@]}" -- activate
has "a named-user activation is found in XDG_CONFIG_HOME" "Unity license activated"
yes_ "and nothing is created under the default paths" '[ ! -e "$H/.local/share/unity3d" ] && [ ! -e "$H/.config/unity3d" ] && [ ! -e "$H/.cache/unity-license" ]'
echo "old named-user license" > "$XDGXML"
ul "${CREDS[@]}" FAKE_MODE=fail "${XDG[@]}" -- activate --force
has "a failed forced activation puts the previous license file back" "previous license files were put back"
yes_ "into XDG_CONFIG_HOME, unchanged" '[ "$(cat "$XDGXML")" = "old named-user license" ]'
ul "${CREDS[@]}" FAKE_MODE=named "${XDG[@]}" -- return
rc "a return of the named-user license exits 0 there" 0
yes_ "and removes the license file from XDG_CONFIG_HOME" '[ ! -e "$XDGXML" ]'
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 "${XDG[@]}" -- activate
ul "${CREDS[@]}" UNITY_SERIAL=SC-1 FAKE_MODE=named-nogrant "${XDG[@]}" -- activate --force
has "a forced activation that leaves a useless new file fails there too" "activation failed; see"
yes_ "and that file is removed from XDG_CONFIG_HOME" '[ ! -e "$XDGXML" ]'

finish
