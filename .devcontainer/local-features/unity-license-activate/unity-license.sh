#!/bin/bash
set +x

set -uo pipefail
umask 077

UNITY="${UNITY_INSTALL_DIR:-/opt/unity}/Editor/Unity"
LOG_DIR="${XDG_CACHE_HOME:-${HOME}/.cache}/unity-license"
SERIAL_LICENSE="${XDG_DATA_HOME:-${HOME}/.local/share}/unity3d/Unity/Unity_lic.ulf"
NAMED_USER_LICENSES="${XDG_CONFIG_HOME:-${HOME}/.config}/unity3d/Unity/licenses"
VNC_PASSWD_FILE=/usr/local/etc/vscode-dev-containers/vnc-passwd

log() {
    echo "[unity-license] $*"
}

usage() {
    echo "usage: unity-license [activate [--force]|return|status]" >&2
    exit 2
}

if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    echo "unity-license: run this as ${SUDO_USER}, without sudo." >&2
    exit 2
fi

sudoIf() {
    if [ "$(id -u)" -ne 0 ]; then
        sudo "$@"
    else
        "$@"
    fi
}

has_license() {
    [ -s "${SERIAL_LICENSE}" ] && return 0
    local file
    for file in "${NAMED_USER_LICENSES}"/*.xml; do
        [ -s "${file}" ] && return 0
    done
    return 1
}

missing_credentials() {
    local name missing=()
    for name in UNITY_USERNAME UNITY_PASSWORD; do
        [ -n "${!name:-}" ] || missing+=("${name}")
    done
    echo "${missing[*]}"
}

explain_missing_credentials() {
    log "In Codespaces, add them at https://github.com/settings/codespaces with access to this repository, then restart the codespace. GitHub passes secrets only to people with write access, and not on pull requests from forks."
    log "Elsewhere (local Dev Containers, or a terminal inside the noVNC desktop), export them in the terminal and run this command again."
}

warn_about_password() {
    case "${UNITY_PASSWORD}" in
        -[!0-9]*) log "Warning: Unity cannot read a password that starts with '-' from its command line, so this will probably fail." ;;
    esac
}

logged() {
    grep -q -E "$2" "$1" 2> /dev/null
}

run_unity() {
    local log_file="$1"
    shift
    mkdir -p "${LOG_DIR}"
    : > "${log_file}"
    timeout 600 "${UNITY}" -quit -batchmode -nographics "$@" -logFile "${log_file}" > /dev/null 2>&1
}

set_vnc_password() {
    [ -n "${VNC_PASSWORD:-}" ] || return 0
    if ! command -v vncpasswd > /dev/null; then
        log "VNC_PASSWORD is set, but vncpasswd is not installed; keeping the image's VNC password."
        return 0
    fi
    local tmp
    tmp="$(mktemp)"
    if printf '%s\n' "${VNC_PASSWORD}" | vncpasswd -f > "${tmp}" \
        && sudoIf install -m 600 -o "$(id -u)" -g "$(id -g)" "${tmp}" "${VNC_PASSWD_FILE}"; then
        log "Desktop (VNC) password set from VNC_PASSWORD."
    else
        log "Could not set the desktop (VNC) password; keeping the image's VNC password."
    fi
    rm -f "${tmp}"
}

restore_licenses() {
    local file target restored=yes
    for file in "$1"/*; do
        [ -e "${file}" ] || continue
        case "${file}" in
            *.xml) target="${NAMED_USER_LICENSES}/" ;;
            *) target="${SERIAL_LICENSE}" ;;
        esac
        mv -f "${file}" "${target}" || restored=no
    done
    if [ "${restored}" = yes ]; then
        rmdir "$1"
        log "The previous license files were put back."
    else
        log "Could not put back all previous license files; they are kept in $1."
    fi
}

activate() {
    set_vnc_password
    if has_license && [ "${1:-}" != "--force" ]; then
        log "A Unity license file is already present; not activating again."
        log "If the Editor rejects it, run 'unity-license activate --force'."
        return 0
    fi
    local missing
    missing="$(missing_credentials)"
    if [ -n "${missing}" ]; then
        log "Unity license not activated: ${missing} not set."
        explain_missing_credentials
        return 0
    fi
    if [ ! -x "${UNITY}" ]; then
        log "Unity Editor not found at ${UNITY}."
        return 0
    fi
    warn_about_password
    mkdir -p "$(dirname "${SERIAL_LICENSE}")" "${NAMED_USER_LICENSES}" "${LOG_DIR}"
    local replaced="" file
    if has_license; then
        if ! replaced="$(mktemp -d "${LOG_DIR}/replaced.XXXXXX")"; then
            log "Could not set the current license files aside; nothing was changed."
            return 0
        fi
        for file in "${SERIAL_LICENSE}" "${NAMED_USER_LICENSES}"/*.xml; do
            [ -e "${file}" ] || continue
            if ! mv -f "${file}" "${replaced}/"; then
                log "Could not set ${file} aside; nothing was activated."
                restore_licenses "${replaced}"
                return 0
            fi
        done
    fi
    local args=(-serial)
    [ -n "${UNITY_SERIAL:-}" ] && args+=("${UNITY_SERIAL}")
    args+=(-username "${UNITY_USERNAME}" -password "${UNITY_PASSWORD}")
    log "Activating the Unity license (this can take a minute)..."
    if run_unity "${LOG_DIR}/activate.log" "${args[@]}" && has_license; then
        rm -f "${LOG_DIR}/activate.log"
        log "Unity license activated. Run 'unity-license return' before deleting this codespace to free the seat."
    else
        log "Unity license activation failed; see ${LOG_DIR}/activate.log (delete it when done, it may contain your account details)."
        if [ -n "${replaced}" ]; then
            rm -f "${SERIAL_LICENSE}" "${NAMED_USER_LICENSES}"/*.xml
            restore_licenses "${replaced}"
            replaced=""
        fi
    fi
    [ -n "${replaced}" ] && rm -rf "${replaced}"
    return 0
}

return_license() {
    local missing
    missing="$(missing_credentials)"
    if [ -n "${missing}" ]; then
        log "Cannot return the license: ${missing} not set."
        explain_missing_credentials
        return 1
    fi
    if [ ! -x "${UNITY}" ]; then
        log "Cannot return the license: Unity Editor not found at ${UNITY}."
        return 1
    fi
    warn_about_password
    local returned=""
    run_unity "${LOG_DIR}/return.log" -returnlicense -username "${UNITY_USERNAME}" -password "${UNITY_PASSWORD}"
    if logged "${LOG_DIR}/return.log" "Successfully returned the entitlement license"; then
        rm -f "${NAMED_USER_LICENSES}"/*.xml
        returned=yes
    fi
    if logged "${LOG_DIR}/return.log" "Successfully returned ULF license"; then
        rm -f "${SERIAL_LICENSE}"
        returned=yes
    fi
    if has_license; then
        log "Returning the license failed; see ${LOG_DIR}/return.log (delete it when done, it may contain your account details)."
        log "You can also remove the activation at https://id.unity.com (My Account > My Seats)."
        return 1
    fi
    if [ -n "${returned}" ]; then
        rm -f "${LOG_DIR}/return.log"
        log "Unity license returned."
    else
        log "Unity did not report a returned license, and no license file is present here; see ${LOG_DIR}/return.log (delete it when done, it may contain your account details)."
        log "If a seat is still listed at https://id.unity.com (My Account > My Seats), remove it there."
    fi
    return 0
}

status() {
    if has_license; then
        log "A Unity license file is present."
    else
        log "No Unity license file is present."
    fi
}

[ "$#" -le 2 ] || usage
case "${1:-activate} ${2:-}" in
    "activate " | "activate --force") activate "${2:-}" ;;
    "return ") return_license ;;
    "status ") status ;;
    *) usage ;;
esac
