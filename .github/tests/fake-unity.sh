#!/bin/bash
# Simulate the files and log messages the helper reads, without a Unity seat.
set -eu

printf '%s\n' "$@" >> "$HOME/args"
while (( $# )); do
    case "$1" in
        -logFile) log=$2; shift ;;
    esac
    shift
done

case "$SCENARIO" in
    serial)
        echo "serial license" > "$HOME/.local/share/unity3d/Unity/Unity_lic.ulf"
        ;;
    named|refused)
        echo "entitlement" > "$HOME/.config/unity3d/Unity/licenses/UnityEntitlementLicense.xml"
        echo "Successfully activated the entitlement license" > "$log"
        # Unity can process the request but still refuse the seat.
        if [[ $SCENARIO == refused ]]; then
            echo "No valid Unity Editor license found." >> "$log"
            exit 1
        fi
        ;;
    return-serial)
        echo "Successfully returned ULF license with serial number: X" > "$log"
        ;;
    return-named)
        # A confirmed return can still have a nonzero Editor exit code.
        echo "Successfully returned the entitlement license" > "$log"
        exit 1
        ;;
    no-result) exit 0 ;;
    *) exit 2 ;;
esac
