# ANSIBLE HOMELAB

A segmented multi-OS VirtualBox lab managed with Ansible: Ubuntu, Fedora,
Kali and Windows Server behind pfSense, with Docker monitoring
(Prometheus / Grafana / Portainer), a Wazuh SIEM, and a local AWS cloud
(Floci) feeding logs back into Wazuh. Built to practice systems
administration, firewall administration, automation and cloud security
hands-on.

## What this lab is

One Ansible control node manages the whole environment: firewall rules
and NAT on pfSense, users, updates, hardening, security scans, log
collection, Docker services, Wazuh agents, and a small emulated AWS
cloud on ubserver where I practice Terraform, Checkov, S3 and
CloudTrail against the same SIEM that watches the VMs.

## Architecture

Every VM is dual-homed: one network card on the pfSense LAN and one on
the host-only management network. Ansible, Wazuh and Floci live on the
management network; the VMs reach the internet through pfSense.

| Host | OS | LAN IP | Management IP | Role |
| --- | --- | --- | --- | --- |
| pfSense | pfSense 2.8.1 | 192.168.1.1 | 192.168.56.10 | Firewall, NAT, DHCP for the LAN |
| ubserver | Ubuntu 24.04 | 192.168.1.2 | 192.168.56.5 | Docker host, Wazuh manager, Floci local AWS |
| fedora | Fedora 43 | 192.168.1.3 | 192.168.56.4 | Workstation, Wazuh agent |
| kali | Kali Linux | 192.168.1.4 | 192.168.56.3 | Security scanning, Wazuh agent |
| win_server | Windows Server 2022 | 192.168.1.5 | 192.168.56.6 | Windows endpoint, Wazuh agent |
| control node | Ubuntu | — | 192.168.56.1 | Ansible control node, Wazuh agent |

![Lab Network Diagram](docs/lab-topology.svg)

### Network segmentation

pfSense has three interfaces:

- **WAN** (`em0`, 10.0.2.15/24) — VirtualBox NAT, gateway 10.0.2.2.
  No user rules; inbound traffic is blocked by default.
- **LAN** (`em1`, 192.168.1.1/24) — the VM network. pfSense is the
  gateway and DHCP server (pool .100–.199, static mappings for the VMs).
  Traffic between two VMs on this segment goes directly VM-to-VM and
  never crosses pfSense, so no LAN rule can see or block it.
- **OPT1 / management** (`em2`, 192.168.56.10/24) — host-only network
  for Ansible, Wazuh and Floci. DHCP is disabled; addresses are static.
  pfSense is administered here (SSH on port 1022).

Aliases defined in pfSense: `Lab_LAN` (192.168.1.0/24) and
`Management_Net` (192.168.56.0/24).

NAT: `192.168.56.10:8080` forwards to ubserver `192.168.1.2:8081`,
where the `lab-web-test` Docker container listens (container port 80).
Verified end to end with `curl` from the control node.

## Repository layout

```
.
├── .gitattributes
├── .gitignore
├── README.md
├── REQUIREMENTS.md
├── ansible.cfg.example
├── requirements.yml
├── cloud/
│   └── terraform/
│       ├── insecure_bucket/
│       │   ├── .terraform.lock.hcl
│       │   └── main.tf
│       └── secure_bucket/
│           ├── .terraform.lock.hcl
│           └── main.tf
├── docs/
│   └── lab-topology.svg
├── hosts/
│   ├── hosts_vm.ini
│   └── group_vars/
│       ├── fedora_vm.yml
│       ├── kali_vm.yml
│       ├── ubuntu_server.yml
│       ├── wazuh_api.yml
│       └── win_server.yml
├── playbooks/
│   ├── cloud_management/
│   │   ├── cloud_site.yml
│   │   ├── deploy_floci.yml
│   │   ├── secure_bucket.yml
│   │   └── setup_cloud_tools.yml
│   ├── docker_management/
│   │   ├── deploy_service.yml
│   │   ├── manage_docker.yml
│   │   └── node_exporter.yml
│   ├── firewalls/
│   │   ├── block_vminternet_access.yml
│   │   ├── firewalls_rules.yml
│   │   └── pfsense_nat.yml
│   ├── infra_management/
│   │   ├── audit_ubserver.yml
│   │   ├── lab_inventory.yml
│   │   └── setup_motd.yml
│   ├── logs_management/
│   │   └── ubuntu_server_logs_collections.yml
│   ├── security_management/
│   │   ├── deploy_wazuh_agents_linux.yml
│   │   ├── deploy_wazuh_agents_windows.yml
│   │   ├── harden_vms.yml
│   │   ├── harden_win_server.yml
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

- All files under `hosts/group_vars/` are Ansible Vault-encrypted.
  Secrets (including the Wazuh API password) are not in this repo in
  clear text, and the vault password is not in the repo either.
- Terraform state is local to the control node and gitignored
  (`*.tfstate`, `.terraform/`). Only the `.tf` files and lock files
  are committed.
- The Wazuh agent playbooks use the upstream **wazuh-ansible** role,
  which is not committed here. See [REQUIREMENTS.md](REQUIREMENTS.md)
  for how to clone the version that matches the manager.
- `playbooks/updates/update_site.yml` and
  `playbooks/cloud_management/cloud_site.yml` are orchestrators: they
  import other playbooks in order instead of running tasks themselves.

## Requirements

See [REQUIREMENTS.md](REQUIREMENTS.md). Short version, on the control
node from the repository root:

```bash
ansible-galaxy collection install -r requirements.yml
```

That installs the four collections the playbooks need:
`pfsensible.core` (pfSense), `ansible.windows` and `community.windows`
(Windows), and `community.docker` (Docker/Floci).

## Playbooks

### Firewalls

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/firewalls/firewalls_rules.yml` | Managed firewall policy: management access on OPT1, LAN monitor/logging rule, DNS/HTTP/HTTPS egress rules | `firewall` |
| `playbooks/firewalls/pfsense_nat.yml` | NAT port forward 8080 → ubserver 8081 (`lab-web-test`) | `firewall` |
| `playbooks/firewalls/block_vminternet_access.yml` | Test playbook: block one VM's internet access, then remove the rule with `state: absent` | `firewall` |

Firewall training status: topology mapping, playbook audit and GUI
fundamentals (aliases, block rule, log check, Ansible re-creation) are
done. Module 3 (Dec 18, 2026): `firewalls_rules.yml` confirmed live
in the GUI in order (Monitor, DNS, HTTP, HTTPS) and proven idempotent
(second run: rule tasks `ok`, no duplicates). The NAT forward
`192.168.56.10:8080` → ubserver `192.168.1.2:8081` returns HTTP 200
end to end; because ubserver is dual-homed, `pfsense_nat.yml` also
adds an outbound NAT (SNAT) rule rewriting the source to pfSense's
LAN address, otherwise the reply bypasses pfSense on the management
network and the client ignores it (asymmetric routing). Outbound NAT
mode is set to hybrid in the GUI. Until the "Default allow LAN to
any" rule is removed in a later training module, the narrow egress
rules log and pass DNS/HTTP/HTTPS but do not yet block other ports.

### Security management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/security_management/deploy_wazuh_agents_linux.yml` | Deploys the Wazuh agent via the wazuh-ansible role, enrolling over the manager REST API | `fedora_vm:kali_vm` |
| `playbooks/security_management/deploy_wazuh_agents_windows.yml` | Deploys the Wazuh agent via the wazuh-ansible role | `win_server` |
| `playbooks/security_management/harden_vms.yml` | Infrastructure hardening | `all_vms` |
| `playbooks/security_management/harden_win_server.yml` | CIS hardening for Windows Server: account policies, registry, audit policy, firewall profiles, Defender, RDP, SMB | `win_server` |
| `playbooks/security_management/security_scans/security_audit.yml` | Multi-node security audit | `all_vms` |
| `playbooks/security_management/security_scans/fedora_security_scan.yml` | Network security scan of Fedora, run from Kali | `kali_vm` |
| `playbooks/security_management/security_scans/ubuntu_server_security_scan.yml` | Network security scan of ubserver, run from Kali | `kali_vm` |

Windows hardening took the Wazuh CIS score from 26% to 92%.

### Cloud management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/cloud_management/cloud_site.yml` | Orchestrator: deploy_floci, setup_cloud_tools, secure_bucket, in order | orchestrator |
| `playbooks/cloud_management/deploy_floci.yml` | Deploys Floci (local AWS emulator) as a Docker container on ubserver, port 4566 | `ubuntu_server` |
| `playbooks/cloud_management/setup_cloud_tools.yml` | Installs AWS CLI v2, Terraform and Checkov on the control node | `localhost` |
| `playbooks/cloud_management/secure_bucket.yml` | Creates the `lab-security-logs` S3 bucket with Terraform and scans it with Checkov | `localhost` |

Cloud security training status: the Wazuh `aws-s3` wodle reads the
`lab-security-logs` bucket (custom bucket type) and events are verified
in Wazuh Discover. A deliberately insecure bucket (`lab-insecure-logs`)
and a CloudTrail trail (`lab-trail`, with data events on the insecure
bucket) exist for detection exercises; the trail delivers into
`lab-security-logs` and the wodle also watches it as a `cloudtrail`
bucket. Checkov comparison: secure bucket 23 passed / 3 failed /
2 skipped, insecure bucket 15 passed / 11 failed.

### Docker management

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/docker_management/manage_docker.yml` | Docker service plus `lab-web-test`, Prometheus and Grafana containers | `ubuntu_server` |
| `playbooks/docker_management/deploy_service.yml` | Deploys the `sys_monitor` health monitor as a systemd service with logrotate | `fedora_vm` |
| `playbooks/docker_management/node_exporter.yml` | Pushes and installs Node Exporter from the control node | `all` |

### Infrastructure, logs, users, updates

| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/infra_management/audit_ubserver.yml` | On-demand audit of ubserver: services, containers, ports, Floci, Wazuh, disk, updates; saves a dated report | `localhost`, then `ubuntu_server` |
| `playbooks/infra_management/lab_inventory.yml` | Gathers facts from all lab VMs and updates the centralized dashboard | `all`, then `ubuntu_server` |
| `playbooks/infra_management/setup_motd.yml` | Deploys a custom MOTD to all VMs | `all_vms` |
| `playbooks/logs_management/ubuntu_server_logs_collections.yml` | Centralized log collection | `ubuntu_server` |
| `playbooks/user_management/manage_users.yml` | Deploys an admin user with passwordless sudo | `all_vms` |
| `playbooks/updates/update_site.yml` | Master maintenance run: imports the Linux and Windows update playbooks | orchestrator |
| `playbooks/updates/update_linux_vms.yml` | Updates Linux VMs | `all_vms` |
| `playbooks/updates/update_windows_vms.yml` | Updates Windows devices | `win_server` |
| `playbooks/updates/update_ubserverdocker_conts.yml` | Updates Docker containers | `ubuntu_server` |
| `playbooks/updates/clean_ups/system_cleanup_after_updates.yml` | System housekeeping and cleanup after updates | `all_vms` |

### Scripts & templates

- `scripts/sys_monitor.sh` — health-monitoring script deployed by
  `deploy_service.yml`.
- `templates/motd.j2` — MOTD template used by `setup_motd.yml`.

## Services & monitoring

- **Prometheus / Grafana / Portainer** run as Docker containers on
  ubserver (`192.168.56.5`). Node Exporter is pushed to hosts by
  `playbooks/docker_management/node_exporter.yml`.
- **Wazuh** runs on ubserver as the manager (API on port 55000,
  agents on 1514). Agents are deployed to Fedora, Kali and Windows
  Server with the playbooks above, and to the control node from the
  Wazuh dashboard (Deploy new agent). ubserver itself needs no agent.
  Event archiving is enabled (`logall` / `logall_json`), so archived
  events are searchable in Discover under the `wazuh-archives-*`
  index pattern.
- **Floci** (free, open-source local AWS emulator) runs as a Docker
  container on ubserver (port 4566, state in the `floci_data` volume).
  Console at `http://192.168.56.5:4566/_floci/ui`. It is only reachable
  on the host-only management network, not from the internet.
  The `test` / `test` credentials in the Terraform files are Floci's
  fake local credentials, not real AWS secrets.
- **Wazuh ↔ Floci**: the manager's `aws-s3` wodle pulls logs from
  `lab-security-logs` (profile `floci`, endpoint
  `http://192.168.56.5:4566`), once as a `custom` bucket and once as a
  `cloudtrail` bucket for the trail files.
- **ubserver audit**: ubserver is not always on, so instead of a daily
  timer inside the VM, `audit_ubserver.yml` is run on demand from the
  control node whenever the lab starts.

## Running the playbooks

All playbooks follow the same pattern, from the repository root on the
control node:

```bash
ansible-playbook -i hosts/hosts_vm.ini <path-to-playbook>
```

Playbooks that need vault secrets:

```bash
ansible-playbook -i hosts/hosts_vm.ini <playbook> --ask-vault-pass
```

## Problems I hit

- **There is no `pfsense_apply` module.** `pfsensible.core` has
  `pfsense_rule` and `pfsense_nat_port_forward`, but no apply module.
  The working way to apply changes is the command
  `/usr/local/bin/php -f /etc/rc.filter_configure`, the same job as
  clicking "Apply Changes" in the GUI. Also: `pfsense_rule` parameters
  are `source` / `destination` / `destination_port` (not `src` / `dst`
  / `dstport`), it has no `descr` parameter (the rule `name` is the GUI
  description), and `name` is required.
- **A firewall only sees traffic that crosses it.** A LAN-to-LAN rule
  matches nothing, because same-segment VM traffic never reaches
  pfSense. Rules are checked as traffic enters an interface, so a LAN
  rule is how you control what leaves the LAN.
- **Wazuh agent deployment failed on the JWT token task.**
  The `ansible-wazuh-agent` role reads API credentials from the
  `wazuh_managers` dict (`api_user` / `api_password` inside the entry),
  not from flat variables. Fix: put the credentials inside the
  `wazuh_managers` entry and drop variables the role never reads.
- **Floci console couldn't reach Floci core.** UFW on
  ubserver dropped traffic from the Docker bridge network
  (172.17.0.0/16) to 192.168.56.5:4566. Fix: allow that source in UFW,
  plus a matching task in `deploy_floci.yml`.
- **Wazuh aws-s3 wodle vs Floci.** Before listing the bucket, the wodle
  calls STS `GetCallerIdentity`, and that call went to real AWS, which
  rejects the fake Floci credentials. Fix: a one-line local patch in
  the wodle's `aws_bucket.py` hardcoding the Floci account
  `000000000000` (backup kept; a Wazuh upgrade will overwrite it).
- **The wodle silently skips files.** It only processes files under a
  folder named with today's date (`YYYY/MM/DD`) and only counts
  subfolders, so a file at the bucket root is ignored. Custom-bucket
  events also need an EventBridge-style shape (a `detail` key) and no
  trailing newline, or the file is marked processed but no event is
  sent. A database row only proves the wodle saw the file — always
  verify in `archives.log` / Discover.
- **Windows Server WinRM setup was a pain.** WinRM needed explicit
  configuration before Ansible could connect.

## Known issues / roadmap

- The "Default allow LAN to any" and OPT1 allow-all rules are still
  live. Narrowing them is the firewall capstone module, after
  cross-segment rules (for example Wazuh agents to the manager) exist.
- CloudTrail detection exercise: a `PutObject` on the insecure bucket
  is archived in Wazuh, but a real `PutBucketAcl` event has not been
  seen in `archives.log` yet. Floci's `lookup-events` is incomplete and
  proves nothing either way.
- Log collection only covers ubserver; Kali and Windows logs are not
  collected yet.
- `update_site.yml` is not idempotent.
- Security scans exist but are not scheduled.
- Next: Grafana dashboards for Wazuh alerts, then the remaining
  cloud-security modules (storage hardening, IAM least privilege,
  network, secrets, capstone incident drill).
