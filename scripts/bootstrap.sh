#!/usr/bin/env bash
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log()   { printf '%b[INFO]%b %s\n' "$GREEN" "$NC" "$1"; }
warn()  { printf '%b[WARN]%b %s\n' "$YELLOW" "$NC" "$1"; }
error() { printf '%b[ERROR]%b %s\n' "$RED" "$NC" "$1" >&2; exit 1; }

CI_SYSTEM="${CI_SYSTEM:-github-actions}"
AGENT_VERSION="${AGENT_VERSION:-2.339.1}"
WORK_DIR="${WORK_DIR:-/opt/build-agent}"
ANSIBLE_VENV="${ANSIBLE_VENV:-/opt/build-agent-ansible}"
GITHUB_ACTIONS_URL="${GITHUB_ACTIONS_URL:-}"
AGENT_TOKEN="${AGENT_TOKEN:-}"

if [[ "${EUID}" -ne 0 ]]; then
    error "Run this script as root, for example with sudo."
fi

if [[ ! -f /etc/os-release ]]; then
    error "Cannot detect OS."
fi

# shellcheck disable=SC1091
source /etc/os-release
log "Detected OS: ${PRETTY_NAME:-${NAME} ${VERSION_ID}}"

if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "24.04" ]]; then
    error "This script supports Ubuntu 24.04; detected ${PRETTY_NAME:-unknown OS}."
fi

if [[ ! -f ansible/playbook.yml ]]; then
    error "Run this script from the bootstrap repository root; ansible/playbook.yml was not found."
fi

if [[ ! -f ansible/inventory/hosts.yml ]]; then
    error "Ansible inventory not found: ansible/inventory/hosts.yml"
fi

log "Starting build agent bootstrap..."
log "CI System  : ${CI_SYSTEM}"
log "Version    : ${AGENT_VERSION}"
log "Work Dir   : ${WORK_DIR}"

if [[ "${CI_SYSTEM}" == "github-actions" && ! -f "${WORK_DIR}/.runner" ]]; then
    if [[ -z "${GITHUB_ACTIONS_URL}" ]]; then
        read -r -p "GitHub repository or organization URL: " GITHUB_ACTIONS_URL
    fi
    if [[ -z "${AGENT_TOKEN}" ]]; then
        read -r -s -p "Short-lived GitHub runner registration token: " AGENT_TOKEN
        printf '\n'
    fi
    if [[ -z "${GITHUB_ACTIONS_URL}" || -z "${AGENT_TOKEN}" ]]; then
        error "A GitHub runner scope URL and registration token are required."
    fi
    export GITHUB_ACTIONS_URL AGENT_TOKEN
elif [[ "${CI_SYSTEM}" == "github-actions" ]]; then
    log "GitHub runner is already configured; no registration token is needed."
fi

DOCKER_LIST="/etc/apt/sources.list.d/docker.list"
DOCKER_SOURCES="/etc/apt/sources.list.d/docker.sources"

if [[ -f "${DOCKER_LIST}" && -f "${DOCKER_SOURCES}" ]] \
    && grep -qF 'signed-by=/etc/apt/keyrings/docker.asc' "${DOCKER_LIST}" \
    && grep -qF 'Signed-By: /usr/share/keyrings/docker-archive-keyring.gpg' "${DOCKER_SOURCES}"; then
    backup="${DOCKER_LIST}.bootstrap-backup"
    if [[ -e "${backup}" ]]; then
        backup="${backup}.$(date +%s)"
    fi
    warn "Backing up the duplicate Docker APT source to ${backup}"
    mv "${DOCKER_LIST}" "${backup}"
fi

log "Installing required system packages..."
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates \
    python3 \
    python3-venv

if ! command -v systemctl >/dev/null 2>&1; then
    error "systemctl not found; this host cannot manage system services."
fi

if [[ ! -x "${ANSIBLE_VENV}/bin/ansible-playbook" ]]; then
    log "Creating Ansible virtual environment..."
    python3 -m venv "${ANSIBLE_VENV}"

    log "Installing Ansible..."
    "${ANSIBLE_VENV}/bin/python" -m pip install --upgrade pip
    "${ANSIBLE_VENV}/bin/python" -m pip install ansible
else
    log "Ansible already installed in ${ANSIBLE_VENV}."
fi

export PATH="${ANSIBLE_VENV}/bin:${PATH}"

log "Installing required Ansible collections..."
ansible-galaxy collection install -r ansible/requirements.yml

log "Running Ansible provisioner..."
ansible-playbook ansible/playbook.yml \
    -i ansible/inventory/hosts.yml \
    -e "ci_system=${CI_SYSTEM}" \
    -e "agent_version=${AGENT_VERSION}" \
    -e "agent_work_dir=${WORK_DIR}" \
    --connection=local \
    -v

log "Build agent bootstrap complete."
log "Run: sudo python3 scripts/health-check.py --ci ${CI_SYSTEM}"
