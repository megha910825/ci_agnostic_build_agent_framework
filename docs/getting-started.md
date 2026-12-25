# Getting Started

## Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| Ansible Core | 2.21.7 | Installed from `agents/requirements-dev.txt` |
| Docker | >= 24.0 | [docs.docker.com](https://docs.docker.com/engine/install/) |
| Python | 3.12 | [python.org](https://python.org) |
| Molecule | 26.12.0 | Installed from `agents/requirements-dev.txt` |

---

## 1. Clone the Repository

```bash
git clone https://github.com/megha910825/ci-agnostic-build-agent-framework.git
cd ci-agnostic-build-agent-framework
python3.12 -m venv venv && source venv/bin/activate
pip install -r requirements.txt -r agents/requirements-dev.txt
```

When upgrading an existing virtual environment, remove the legacy standalone
Docker driver before installing the maintained plugin:

```bash
pip uninstall -y molecule-docker
pip install -r agents/requirements-dev.txt
```

## 2.  Install Ansible Collections

```bash
   ansible-galaxy collection install -r ansible/requirements.yml
```
## 3. Register a GitHub Actions Runner

On the target Ubuntu 24.04 host, run the bootstrap from the repository root.
It prompts for the HTTPS URL of the GitHub repository or organization and a
short-lived runner registration token. Generate the token from that target's
**Settings → Actions → Runners → New self-hosted runner** page immediately
before running the script. Do not put the token in command-line arguments,
Terraform, user data, or a committed file.

```bash
sudo bash scripts/bootstrap.sh
```

The runner version is pinned in `scripts/bootstrap.sh` and
`ansible/roles/agent-setup/defaults/main.yml`; keep it on a currently supported
GitHub Actions runner release.
## 4. Build Docker Agent Images
```bash
   docker compose build
   docker images | grep build-agent

```
## 5. Run Molecule Tests
```bash
cd ansible/roles/agent-setup && molecule test
cd ../docker-install        && molecule test
cd ../agent-hardening       && molecule test
```
## 6. Provision a Real Agent Host
```bash
ansible-playbook ansible/playbook.yml \
  -i your-host-ip, \
  -e "ci_system=github-actions" \
  -e "runner_name=build-agent-01"
```

For direct Ansible provisioning, export `GITHUB_ACTIONS_URL` and `AGENT_TOKEN`
in the Ansible controller's environment; the playbook reads them from the
environment. The registration task suppresses task output because it handles
the token. For the private-subnet AWS instance in this repository, use the
Session Manager bootstrap flow in the AWS infra README instead of this
SSH-based example.

## 7. Verify Agent Health
```bash
python3 scripts/health-check.py --ci github-actions
```

