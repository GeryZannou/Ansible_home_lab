# Ansible_home_lab

My home lab, managed with Ansible. Segmented multi-OS VirtualBox lab: Ubuntu, Fedora, Kali, and Windows Server behind pfSense, with Docker monitoring (Prometheus / Grafana / Portainer) and a Wazuh SIEM deployment on top.

This README reflects the repo as it stands on the `main` branch (checked Dec 3, 2026: 32 files, 22 playbooks). Files that used to be listed here but are **not** in the repo — `ansible.cfg`, `.gitignore`, `sys_monitor.service`, `sys_monitor_logrotate`, `running_command.txt` — live on the control node or are generated inline by playbooks. `security_audits/` is a generated output folder for scan results, also not committed.

## What this lab is

I built this to learn Ansible by doing real sysadmin work on my own network instead of reading about it. The lab is a full environment: multiple OSes, a firewall, a monitoring stack, a SIEM, users, updates, hardening, and logs, all managed from one control node with Ansible.

## Architecture

| Host | OS | IP | Role |
| --- | --- | --- | --- |
| pfSense | pfSense | 192.168.56.10 | Firewall, NAT, 3-zone segmentation |
| ubserver | Ubuntu 24.04 | 192.168.56.5 | Docker host (Prometheus, Grafana, Portainer), Wazuh manager, log collection |
| fedora | Fedora 43 | 192.168.56.4 | Workstation, Wazuh agent |
| kali | Kali Linux | 192.168.56.3 | Security scanning, Wazuh agent |
| win_server | Windows Server | 192.168.56.6 | Windows endpoint, Wazuh agent |

Network: `192.168.56.0/24` host-only for the lab, `10.0.2.0/24` NAT for internet access.

### Network segmentation

pfSense splits the lab into three zones:

- **LAN** — management network: ubserver, fedora, kali, win_server
- **DMZ** — for services exposed to the outside (future)
- **WAN** — internet-facing interface

Rules are managed by `playbooks/firewalls/firewalls_rules.yml` (see below).

## Repository layout

```
.
├── .gitattributes
├── README.md
├── hosts/
│   ├── hosts_vm.ini
│   └── group_vars/
│       ├── fedora_vm.yml
│       ├── kali_vm.yml
│       ├── ubuntu_server.yml
│       ├── wazuh_api.yml
│       └── win_server.yml
├── playbooks/
│   ├── docker_management/
│   │   ├── deploy_service.yml
│   │   ├── manage_docker.yml
│   │   └── node_exporter.yml
│   ├── firewalls/
│   │   ├── firewall_nat_verification.yml
│   │   ├── firewalls_rules.yml
│   │   ├── pfsense.yml
│   │   └── pfsense_nat.yml
│   ├── infra_management/
│   │   ├── lab_inventory.yml
│   │   └── setup_motd.yml
│   ├── logs_management/
│   │   └── ubuntu_server_logs_collections.yml
│   ├── security_management/
│   │   ├── deploy_wazuh_agents_linux.yml
│   │   ├── deploy_wazuh_agents_windows.yml
│   │   ├── harden_vms.yml
│   │   └── security_scans/
│   │       ├── fedora_security_scan.yml
│   │       ├── security_audit.yml
│   │       └── ubuntu_server_security_scan.yml
│   ├── updates/
│   │   ├── update_linux_vms.yml
│   │   ├── update_site.yml
│   │   ├── update_ubserverdocker_conts.yml
│   │   ├── update_windows_vms.yml
│   │   └── clean_ups/
│   │       └── system_cleanup_after_updates.yml
│   └── user_management/
│       └── manage_users.yml
├── scripts/
│   └── sys_monitor.sh
└── templates/
    └── motd.j2
```

Notes:

- All files under `hosts/group_vars/` are Ansible Vault-encrypted. Contents (including the Wazuh API password) are not in the repo in clear text.
- The Wazuh playbooks use the upstream **wazuh-ansible** agent role. That role is **not** committed to this repo — it lives on the control node. A fresh clone will not run the Wazuh playbooks until the role is present.
- `playbooks/updates/update_site.yml` is an orchestrator: it imports `update_linux_vms.yml` and `update_windows_vms.yml` rather than running update tasks itself.

## Playbooks

### User management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/user_management/manage_users.yml` | Deploys an admin user with passwordless sudo | `all_vms` |

### Updates

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/updates/update_site.yml` | Master maintenance run: imports the Linux and Windows update playbooks | `localhost` (orchestrator) |
| `playbooks/updates/update_linux_vms.yml` | Updates Linux VMs | `all_vms` |
| `playbooks/updates/update_windows_vms.yml` | Updates Windows devices | `win_server` |
| `playbooks/updates/update_ubserverdocker_conts.yml` | Updates Docker containers | `ubuntu_server` |
| `playbooks/updates/clean_ups/system_cleanup_after_updates.yml` | System housekeeping and cleanup after updates | `all_vms` |

### Security management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/security_management/deploy_wazuh_agents_linux.yml` | Deploys the Wazuh agent via the wazuh-ansible role, enrolling with the manager over the REST API | `fedora_vm:kali_vm` |
| `playbooks/security_management/deploy_wazuh_agents_windows.yml` | Deploys the Wazuh agent via the wazuh-ansible role | `win_server` |
| `playbooks/security_management/harden_vms.yml` | Infrastructure hardening | `all_vms` |
| `playbooks/security_management/security_scans/security_audit.yml` | Multi-node security audit | `all_vms` |
| `playbooks/security_management/security_scans/fedora_security_scan.yml` | Network security scan for Fedora, run from Kali | `kali_vm` |
| `playbooks/security_management/security_scans/ubuntu_server_security_scan.yml` | Network security scan for the Ubuntu server, run from Kali | `kali_vm` |

### Firewalls

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/firewalls/firewalls_rules.yml` | Managed 3-zone security policy (firewall rules) | `firewall` |
| `playbooks/firewalls/pfsense_nat.yml` | Configures pfSense NAT | `firewall` |
| `playbooks/firewalls/firewall_nat_verification.yml` | Verifies web connectivity via NAT | `firewall` |
| `playbooks/firewalls/pfsense.yml` | Sets the pfSense hostname | `pfsense` |

### Docker management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/docker_management/manage_docker.yml` | Manages Docker services and containers | `ubuntu_server` |
| `playbooks/docker_management/deploy_service.yml` | Deploys and debugs the health monitor (writes the `sys_monitor` systemd unit and logrotate config inline) | `fedora_vm` |
| `playbooks/docker_management/node_exporter.yml` | Pushes and installs Node Exporter from the control node | `all` |

### Infrastructure & logs

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/infra_management/lab_inventory.yml` | Gathers facts from all lab VMs and updates the centralized dashboard | `all`, then `ubuntu_server` |
| `playbooks/infra_management/setup_motd.yml` | Deploys a custom MOTD to all VMs | `all_vms` |
| `playbooks/logs_management/ubuntu_server_logs_collections.yml` | Centralized log collection | `ubuntu_server` |

### Scripts & templates

- `scripts/sys_monitor.sh` — health-monitoring script deployed by `deploy_service.yml`.
- `templates/motd.j2` — MOTD template used by `setup_motd.yml`.

## Services & monitoring

- **Prometheus / Grafana / Portainer** run as Docker containers on ubserver (`192.168.56.5`). Node Exporter is pushed to hosts by `playbooks/docker_management/node_exporter.yml`.
- **Wazuh** runs on ubserver as the manager (API on port 55000). Agents are deployed to Fedora, Kali, and Windows Server with the playbooks above. Agents connect to the manager on port 1514 and enroll over the REST API (port 55000); ubserver itself needs no agent.
- **Log collection** runs on ubserver via `playbooks/logs_management/ubuntu_server_logs_collections.yml`.
- **Health monitoring**: `scripts/sys_monitor.sh` is deployed as a systemd service with logrotate by `playbooks/docker_management/deploy_service.yml`.

## Secrets & vault

All files under `hosts/group_vars/` are Ansible Vault-encrypted, including `wazuh_api.yml`, which holds the Wazuh API password used by the agent playbooks.

Run any playbook that needs vault secrets with:

```bash
ansible-playbook -i hosts/hosts_vm.ini <playbook> --ask-vault-pass
```

## Running the playbooks

Wazuh agents (Linux):

```bash
ansible-playbook -i hosts/hosts_vm.ini playbooks/security_management/deploy_wazuh_agents_linux.yml --ask-vault-pass
```

Wazuh agent (Windows Server):

```bash
ansible-playbook -i hosts/hosts_vm.ini playbooks/security_management/deploy_wazuh_agents_windows.yml --ask-vault-pass
```

Full maintenance run (Linux + Windows updates):

```bash
ansible-playbook -i hosts/hosts_vm.ini playbooks/updates/update_site.yml --ask-vault-pass
```

Any other playbook follows the same pattern: `ansible-playbook -i hosts/hosts_vm.ini <path-to-playbook> --ask-vault-pass`.

## Problems I hit

- **Wazuh agent deployment failed on the JWT token task (Dec 3, 2026).** The `ansible-wazuh-agent` role reads the API credentials from the `wazuh_managers` dict (`target_manager.api_user` / `api_password`), but the playbook only set the flat variable `wazuh_api_user`. Fix: put `api_user` and `api_password` inside the `wazuh_managers` entry (with `api_port: 55000`, `api_proto: https`, `validate_certs: false`), and drop the dead variables the role never reads (`wazuh_api_allow_insecure`, `wazuh_agent_enrollment`). The playbook was then split into separate Linux and Windows files. Working as of Dec 3, 2026.
- **Windows Server WinRM setup was a pain.** WinRM needed explicit configuration before Ansible could connect. Once it worked, the Windows playbooks ran fine.
- **pfSense API access took a while to figure out.** The pfSense API module needed the right permissions and the right API key format. Took a few tries.
- **Ansible Vault is slow with many encrypted files.** Encrypting every group_vars file makes playbook runs noticeably slower. Acceptable trade-off for now.

## Known issues / roadmap

- The firewall rules playbook (`firewalls_rules.yml`) is not fully idempotent yet — a fix is ready.
- Log collection only covers the Ubuntu server; Kali and Windows logs are not collected yet — a fix is ready.
- `update_site.yml` is not idempotent — a fix is ready.
- Security scans exist but are not scheduled — a fix is ready.
- Wazuh agents are deployed (Dec 3, 2026). Next: build Grafana dashboards for Wazuh alerts and tune the agent configuration.
