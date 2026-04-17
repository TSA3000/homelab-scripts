#!/usr/bin/env bash
#
# prowlarr.sh
# One-click Prowlarr installer / uninstaller for Ubuntu Server (LTS).
#
# Usage:
#   sudo bash prowlarr.sh -i | --install       Install Prowlarr
#   sudo bash prowlarr.sh -u | --uninstall     Uninstall Prowlarr
#   bash     prowlarr.sh -h | --help           Show help
#
# Install paths:
#   Binary:  /opt/Prowlarr
#   Data:    /var/lib/prowlarr
#   Service: /etc/systemd/system/prowlarr.service
#   User:    prowlarr:prowlarr
#
# A timestamped log is written to the same folder as this script.
#

set -euo pipefail

# ---------- config ----------
APP_USER="prowlarr"
APP_GROUP="prowlarr"
INSTALL_DIR="/opt/Prowlarr"
DATA_DIR="/var/lib/prowlarr"
SERVICE_FILE="/etc/systemd/system/prowlarr.service"
PORT=9696
APT_DEPS=(curl sqlite3 ca-certificates tar)   # NOT removed on uninstall (commonly used)

# ---------- script dir (for log placement) ----------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

# ---------- pretty output ----------
RED='\033[0;31m'; GRN='\033[0;32m'; YLW='\033[1;33m'; BLU='\033[0;34m'; NC='\033[0m'
info()  { echo -e "${BLU}[INFO]${NC}  $*"; }
ok()    { echo -e "${GRN}[ OK ]${NC}  $*"; }
warn()  { echo -e "${YLW}[WARN]${NC}  $*"; }
fail()  { echo -e "${RED}[FAIL]${NC}  $*" >&2; exit 1; }

usage() {
    cat <<EOF
Prowlarr installer / uninstaller

USAGE:
    sudo bash $(basename "$0") [OPTION]

OPTIONS:
    -i, --install     Install Prowlarr and enable the systemd service
    -u, --uninstall   Stop, disable, and remove Prowlarr (keeps apt dependencies)
    -s, --status      Show current install status
    -h, --help        Show this help message

    (no option)       Show current install status, then this help

LOGGING:
    Each run writes a log to: ${SCRIPT_DIR}/prowlarr-<action>-<timestamp>.log

EXAMPLES:
    sudo bash $(basename "$0") --install
    sudo bash $(basename "$0") -u
EOF
}

require_root() {
    [[ $EUID -eq 0 ]] || fail "Please run as root:  sudo bash $0 $*"
}

# ---------- status (read-only, no root needed) ----------
show_status() {
    local service_exists=0 binary_exists=0 data_exists=0 user_exists=0
    local active="inactive" enabled="disabled" version="" listen_info=""

    [[ -f "$SERVICE_FILE" ]]                         && service_exists=1
    [[ -d "$INSTALL_DIR" && -x "$INSTALL_DIR/Prowlarr" ]] && binary_exists=1
    [[ -d "$DATA_DIR"    ]]                          && data_exists=1
    id -u "$APP_USER" >/dev/null 2>&1                && user_exists=1

    local total=$((service_exists + binary_exists + data_exists + user_exists))

    echo -e "${BLU}================= Prowlarr status =================${NC}"

    if [[ $total -eq 0 ]]; then
        echo -e "  State:        ${YLW}NOT INSTALLED${NC}"
        echo -e "===================================================${NC}"
        echo
        return
    fi

    if [[ $total -eq 4 ]]; then
        echo -e "  State:        ${GRN}INSTALLED${NC}"
    else
        echo -e "  State:        ${YLW}PARTIALLY INSTALLED${NC} (some components missing)"
    fi

    # service active / enabled (only if we can query systemd)
    if command -v systemctl >/dev/null && [[ $service_exists -eq 1 ]]; then
        active="$(systemctl is-active prowlarr 2>/dev/null || echo unknown)"
        enabled="$(systemctl is-enabled prowlarr 2>/dev/null || echo unknown)"
        local active_color="$RED"
        [[ "$active"  == "active"  ]] && active_color="$GRN"
        local enabled_color="$YLW"
        [[ "$enabled" == "enabled" ]] && enabled_color="$GRN"
        echo -e "  Service:      ${active_color}${active}${NC} / ${enabled_color}${enabled}${NC}"
    fi

    # binary version
    if [[ $binary_exists -eq 1 ]]; then
        version="$("$INSTALL_DIR/Prowlarr" --version 2>/dev/null || true)"
        [[ -z "$version" ]] && version="(unknown — binary may need to run once)"
        echo -e "  Binary:       $INSTALL_DIR/Prowlarr  ($version)"
    else
        echo -e "  Binary:       ${RED}missing${NC}  (expected $INSTALL_DIR/Prowlarr)"
    fi

    # data dir
    if [[ $data_exists -eq 1 ]]; then
        local size
        size="$(du -sh "$DATA_DIR" 2>/dev/null | awk '{print $1}')"
        echo -e "  Data dir:     $DATA_DIR  ($size)"
    else
        echo -e "  Data dir:     ${RED}missing${NC}  (expected $DATA_DIR)"
    fi

    # user
    if [[ $user_exists -eq 1 ]]; then
        echo -e "  User/Group:   $APP_USER:$APP_GROUP"
    else
        echo -e "  User/Group:   ${RED}missing${NC}"
    fi

    # listening port (best-effort)
    if command -v ss >/dev/null; then
        listen_info="$(ss -tlnp 2>/dev/null | awk -v p=":${PORT}" '$4 ~ p {print $4; exit}')"
        [[ -n "$listen_info" ]] && echo -e "  Listening on: $listen_info"
    fi

    # URL
    if [[ "$active" == "active" ]]; then
        local ip
        ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
        [[ -n "$ip" ]] && echo -e "  Web UI:       ${BLU}http://${ip}:${PORT}${NC}"
    fi

    echo -e "${BLU}===================================================${NC}"
    echo
}

start_logging() {
    local action="$1"
    LOG_FILE="${SCRIPT_DIR}/prowlarr-${action}-${TIMESTAMP}.log"
    # Redirect stdout + stderr to both console AND log file
    exec > >(tee -a "$LOG_FILE") 2>&1
    info "Logging to: $LOG_FILE"
    info "Started at: $(date)"
    echo "----------------------------------------------------------------"
}

# ================================================================
#  INSTALL
# ================================================================
do_install() {
    require_root
    start_logging "install"

    command -v systemctl >/dev/null || fail "systemd not found — this script targets Ubuntu/Debian with systemd."

    # arch detection
    local ARCH DL_ARCH DL_URL
    ARCH="$(dpkg --print-architecture)"
    case "$ARCH" in
        amd64) DL_ARCH="x64" ;;
        arm64) DL_ARCH="arm64" ;;
        armhf) DL_ARCH="arm" ;;
        *) fail "Unsupported architecture: $ARCH" ;;
    esac
    DL_URL="https://prowlarr.servarr.com/v1/update/master/updatefile?os=linux&runtime=netcore&arch=${DL_ARCH}"
    info "Detected architecture: $ARCH  (downloading: $DL_ARCH)"

    # existing install?
    if systemctl list-unit-files | grep -q '^prowlarr\.service'; then
        warn "Prowlarr service already exists."
        read -r -p "Reinstall? This overwrites $INSTALL_DIR (data in $DATA_DIR kept). [y/N] " reply
        [[ "${reply,,}" == "y" ]] || { info "Aborted."; exit 0; }
        systemctl stop prowlarr || true
    fi

    # prerequisites
    info "Installing prerequisites: ${APT_DEPS[*]}"
    apt-get update -qq
    apt-get install -y -qq "${APT_DEPS[@]}" >/dev/null
    ok "Prerequisites installed."

    # user/group
    if ! id -u "$APP_USER" >/dev/null 2>&1; then
        info "Creating system user '$APP_USER'..."
        useradd --system --user-group --no-create-home --shell /usr/sbin/nologin "$APP_USER"
        ok "User created."
    else
        ok "User '$APP_USER' already exists."
    fi

    # download & extract
    local TMPDIR
    TMPDIR="$(mktemp -d)"
    trap 'rm -rf "$TMPDIR"' RETURN

    info "Downloading latest Prowlarr..."
    curl -fsSL -o "$TMPDIR/Prowlarr.tar.gz" "$DL_URL" || fail "Download failed."
    ok "Download complete."

    info "Extracting to $INSTALL_DIR..."
    rm -rf "$INSTALL_DIR"
    tar -xzf "$TMPDIR/Prowlarr.tar.gz" -C /opt/
    [[ -x "$INSTALL_DIR/Prowlarr" ]] || fail "Extraction failed — binary not found at $INSTALL_DIR/Prowlarr"
    ok "Extracted."

    # data dir + perms
    mkdir -p "$DATA_DIR"
    chown -R "$APP_USER":"$APP_GROUP" "$DATA_DIR" "$INSTALL_DIR"
    ok "Permissions set on $INSTALL_DIR and $DATA_DIR."

    # systemd unit
    info "Writing systemd service..."
    cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Prowlarr Daemon
After=syslog.target network.target

[Service]
User=${APP_USER}
Group=${APP_GROUP}
Type=simple
ExecStart=${INSTALL_DIR}/Prowlarr -nobrowser -data=${DATA_DIR}/
TimeoutStopSec=20
KillMode=process
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    ok "Service file created."

    # firewall
    if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
        info "UFW is active — opening port ${PORT}/tcp..."
        ufw allow "${PORT}/tcp" >/dev/null
        ok "Port ${PORT} allowed through UFW."
    fi

    # start
    info "Enabling and starting prowlarr.service..."
    systemctl enable --now prowlarr >/dev/null 2>&1
    sleep 3

    if systemctl is-active --quiet prowlarr; then
        ok "Prowlarr is running."
    else
        fail "Prowlarr failed to start. Check: journalctl -u prowlarr -e"
    fi

    # final info
    local IP_ADDR
    IP_ADDR="$(hostname -I | awk '{print $1}')"
    echo
    echo -e "${GRN}============================================================${NC}"
    echo -e "${GRN}  Prowlarr installed successfully!${NC}"
    echo -e "${GRN}============================================================${NC}"
    echo -e "  Web UI:      ${BLU}http://${IP_ADDR}:${PORT}${NC}"
    echo -e "  Install dir: ${INSTALL_DIR}"
    echo -e "  Data dir:    ${DATA_DIR}"
    echo -e "  Service:     systemctl status prowlarr"
    echo -e "  Logs:        journalctl -u prowlarr -f"
    echo -e "  Install log: ${LOG_FILE}"
    echo
    echo -e "${YLW}Next steps:${NC}"
    echo -e "  1. Open the Web UI and set up authentication."
    echo -e "  2. Settings → Download Clients → + → Deluge"
    echo -e "     Host: localhost  |  Port: 8112  |  Password: <your Deluge WebUI pw>"
    echo -e "  3. Settings → Indexers → + to add trackers."
    echo
}

# ================================================================
#  UNINSTALL
# ================================================================
do_uninstall() {
    require_root
    start_logging "uninstall"

    # detect install
    local installed=0
    [[ -f "$SERVICE_FILE" ]]     && installed=1
    [[ -d "$INSTALL_DIR" ]]      && installed=1
    [[ -d "$DATA_DIR"    ]]      && installed=1
    id -u "$APP_USER" >/dev/null 2>&1 && installed=1

    if [[ $installed -eq 0 ]]; then
        warn "Prowlarr does not appear to be installed. Nothing to do."
        exit 0
    fi

    info "The following will be removed:"
    [[ -f "$SERVICE_FILE" ]] && echo "   - systemd service: $SERVICE_FILE"
    [[ -d "$INSTALL_DIR"  ]] && echo "   - binary dir:      $INSTALL_DIR"
    [[ -d "$DATA_DIR"     ]] && echo "   - data dir:        $DATA_DIR  (contains config & DB)"
    id -u "$APP_USER" >/dev/null 2>&1 && echo "   - user/group:      $APP_USER"
    echo "   - UFW rule for port ${PORT}/tcp (if present)"
    echo
    echo "APT packages will NOT be removed (commonly used by other services):"
    echo "   ${APT_DEPS[*]}"
    echo

    read -r -p "Continue uninstall? [y/N] " reply
    [[ "${reply,,}" == "y" ]] || { info "Aborted."; exit 0; }

    # keep or wipe data?
    local wipe_data=0
    if [[ -d "$DATA_DIR" ]]; then
        read -r -p "Also delete data dir $DATA_DIR (config, indexers, DB)? [y/N] " reply2
        [[ "${reply2,,}" == "y" ]] && wipe_data=1
    fi

    # stop + disable service
    if systemctl list-unit-files | grep -q '^prowlarr\.service'; then
        info "Stopping prowlarr service..."
        systemctl stop prowlarr 2>/dev/null || true
        systemctl disable prowlarr 2>/dev/null || true
        ok "Service stopped and disabled."
    fi

    # remove service file
    if [[ -f "$SERVICE_FILE" ]]; then
        rm -f "$SERVICE_FILE"
        systemctl daemon-reload
        systemctl reset-failed 2>/dev/null || true
        ok "Service file removed."
    fi

    # remove binary
    if [[ -d "$INSTALL_DIR" ]]; then
        rm -rf "$INSTALL_DIR"
        ok "Removed $INSTALL_DIR."
    fi

    # remove data
    if [[ -d "$DATA_DIR" ]]; then
        if [[ $wipe_data -eq 1 ]]; then
            rm -rf "$DATA_DIR"
            ok "Removed $DATA_DIR."
        else
            warn "Kept data dir $DATA_DIR (reinstall will reuse it)."
        fi
    fi

    # remove user/group
    if id -u "$APP_USER" >/dev/null 2>&1; then
        userdel "$APP_USER" 2>/dev/null || true
        ok "Removed user/group '$APP_USER'."
    fi

    # remove UFW rule
    if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
        if ufw status | grep -qE "^${PORT}/tcp"; then
            info "Removing UFW rule for ${PORT}/tcp..."
            ufw delete allow "${PORT}/tcp" >/dev/null || true
            ok "UFW rule removed."
        fi
    fi

    echo
    echo -e "${GRN}============================================================${NC}"
    echo -e "${GRN}  Prowlarr uninstalled.${NC}"
    echo -e "${GRN}============================================================${NC}"
    echo -e "  APT deps kept:   ${APT_DEPS[*]}"
    [[ $wipe_data -eq 0 && -d "$DATA_DIR" ]] && \
        echo -e "  Data retained:   $DATA_DIR"
    echo -e "  Uninstall log:   ${LOG_FILE}"
    echo
    echo "To also remove the apt dependencies (only if nothing else uses them):"
    echo "   sudo apt-get remove --purge ${APT_DEPS[*]}"
    echo "   sudo apt-get autoremove"
    echo
}

# ================================================================
#  ARG PARSING
# ================================================================
if [[ $# -eq 0 ]]; then
    show_status
    usage
    exit 0
fi

case "$1" in
    -i|--install)
        do_install
        ;;
    -u|--uninstall)
        do_uninstall
        ;;
    -s|--status)
        show_status
        ;;
    -h|--help)
        usage
        ;;
    *)
        echo "Unknown option: $1" >&2
        echo
        usage
        exit 1
        ;;
esac
