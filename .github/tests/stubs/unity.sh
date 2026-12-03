#!/bin/bash
{
    echo "CALL argc=$#"
    for a in "$@"; do echo "  <$a>"; done
} >> "$FAKE_ARGV_LOG"
logfile=""; mode=""; prev=""
for a in "$@"; do
    [ "$prev" = "-logFile" ] && logfile="$a"
    [ "$a" = "-serial" ] && mode=activate
    [ "$a" = "-returnlicense" ] && mode=return
    prev="$a"
done
say() { echo "$*" >> "$logfile"; }
ulf="${XDG_DATA_HOME:-$HOME/.local/share}/unity3d/Unity/Unity_lic.ulf"
xml="${XDG_CONFIG_HOME:-$HOME/.config}/unity3d/Unity/licenses/UnityEntitlementLicense.xml"
case "${FAKE_MODE:-serial}:$mode" in
    nolog:*) exit 0 ;;
esac
echo "fake unity log ($mode)" > "$logfile"
case "${FAKE_MODE:-serial}:$mode" in
    serial:activate | serial62:activate)
        mkdir -p "$(dirname "$ulf")" && echo "<License/>" > "$ulf"
        say '[Licensing::Module] Serial number assigned to (masked): "SC-AAAA-XXXX"'
        ;;
    named:activate)
        mkdir -p "$(dirname "$xml")" && echo "<xml/>" > "$xml"
        say "[Licensing::Module] Successfully activated the entitlement license"
        say "[Licensing::Module] Serial number empty for ULF activation; ignoring"
        ;;
    named-nogrant:activate)
        mkdir -p "$(dirname "$xml")" && echo "<xml/>" > "$xml"
        say "[Licensing::Module] Successfully activated the entitlement license"
        say "No valid Unity Editor license found. Please activate your license."
        exit 1
        ;;
    serial-refused:activate)
        mkdir -p "$(dirname "$xml")" && echo "<xml/>" > "$xml"
        say "[Licensing::Module] Successfully activated the entitlement license"
        say "License activation has failed. Aborting."
        exit 1
        ;;
    both:activate)
        mkdir -p "$(dirname "$ulf")" "$(dirname "$xml")" && echo "<License/>" > "$ulf" && echo "<xml/>" > "$xml"
        say "[Licensing::Module] Successfully activated the entitlement license"
        ;;
    serial:return)
        rm -f "$ulf"
        say "[Licensing::Module] Error: Failed to return entitlement license"
        say '[Licensing::Client] Successfully returned ULF license with serial number : "X"'
        ;;
    serial62:return)
        say "[Licensing::Module] Error: Failed to return entitlement license"
        say '[Licensing::Client] Successfully returned ULF license with serial number: "X"'
        exit 1
        ;;
    named:return)
        say "[Licensing::Module] Successfully returned the entitlement license"
        say "[Licensing::Module] Error: Serial number unavailable for ULF return; aborting operation"
        exit 1
        ;;
    both:return)
        rm -f "$xml"
        say "[Licensing::Module] Successfully returned the entitlement license"
        say "[Licensing::Client] An error occurred attempting to return the ULF license (status code: 1400)"
        exit 1
        ;;
    exit0:return) ;;
    fail:*)
        say "[Licensing::Module] Error: Access token is unavailable; failed to update"
        exit 1
        ;;
    nolicense:*) ;;
esac
exit 0
