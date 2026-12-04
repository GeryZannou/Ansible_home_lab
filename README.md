# Ansible_home_lab


This homelab is  managed with Ansible. Segmented multi-OS VirtualBox lab: Ubuntu, Fedora, Kali, and Windows Server behind pfSense, with Docker monitoring 
(Prometheus / Grafana / Portainer) and a Wazuh SIEM deployment on top. ubserver also runs Floci, a local AWS emulator, with an S3 bucket feeding logs back into Wazuh.



## What this lab is


I built this to learn Ansible by doing real sysadmin work on my own network instead of reading about it. The lab is a full environment: multiple OSes, a 
firewall, a monitoring stack, a SIEM, users, updates, hardening, and logs, all managed from one control node with Ansible. It now also emulates a small AWS cloud on ubserver with Floci, so I can practice cloud security (Terraform, Checkov, S3, CloudTrail) against the same SIEM.


## Architecture


| Host | OS | IP | Role |
| --- | --- | --- | --- |
| pfSense | pfSense | 192.168.56.10 | Firewall, NAT, 3-zone segmentation |
| ubserver | Ubuntu 24.04 | 192.168.56.5 | Docker host (Prometheus, Grafana, Portainer), Wazuh manager, log collection, Floci local AWS emulation |
| fedora | Fedora 43 | 192.168.56.4 | Workstation, Wazuh agent |
| kali | Kali Linux | 192.168.56.3 | Security scanning, Wazuh agent |
| win_server | Windows Server | 192.168.56.6 | Windows endpoint, Wazuh agent |
| ElBuntu | Ubuntu | 192.168.56.1 | Ansible control node, Wazuh agent |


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
├── cloud/
│   └── terraform/
│       └── secure_bucket/
│           ├── .terraform.lock.hcl
│           └── main.tf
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


- All files under `hosts/group_vars/` are Ansible Vault-encrypted. Contents (including the Wazuh API password) are not in the repo in clear text.
- The Wazuh playbooks use the upstream **wazuh-ansible** agent role. That role is **not** committed to this repo — it lives on the control node. A fresh clone 
will not run the Wazuh playbooks until the role is present.
- `playbooks/updates/update_site.yml` is an orchestrator: it imports `update_linux_vms.yml` and `update_windows_vms.yml` rather than running update tasks 
itself.
- `playbooks/cloud_management/cloud_site.yml` is an orchestrator: it imports `deploy_floci.yml`, `setup_cloud_tools.yml` and `secure_bucket.yml` in that order.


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
| `playbooks/security_management/harden_win_server.yml` | CIS hardening for Windows Server: account policies, registry settings, audit policy, firewall profiles, Defender, RDP, SMB | `win_server` |
| `playbooks/security_management/security_scans/security_audit.yml` | Multi-node security audit | `all_vms` |
| `playbooks/security_management/security_scans/fedora_security_scan.yml` | Network security scan for Fedora, run from Kali | `kali_vm` |
| `playbooks/security_management/security_scans/ubuntu_server_security_scan.yml` | Network security scan for the Ubuntu server, run from Kali | `kali_vm` |


### Cloud management


| Playbook | What it does | Targets |
| --- | --- | --- |
| `playbooks/cloud_management/cloud_site.yml` | Orchestrator: runs deploy_floci, setup_cloud_tools and secure_bucket in order | orchestrator |
| `playbooks/cloud_management/deploy_floci.yml` | Deploys Floci (local AWS emulator) as a Docker container on ubserver, port 4566 | `ubuntu_server` |
| `playbooks/cloud_management/setup_cloud_tools.yml` | Installs AWS CLI v2, Terraform and Checkov on the control node | `localhost` |
| `playbooks/cloud_management/secure_bucket.yml` | Creates the lab-security-logs S3 bucket with Terraform and scans it with Checkov | `localhost` |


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
| `playbooks/docker_management/deploy_service.yml` | Deploys and debugs the health monitor (writes the `sys_monitor` systemd unit and logrotate config inline) |
 `fedora_vm` |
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


- **Prometheus / Grafana / Portainer** run as Docker containers on ubserver (`192.168.56.5`). Node Exporter is pushed to hosts by 
`playbooks/docker_management/node_exporter.yml`.
- **Wazuh** runs on ubserver as the manager (API on port 55000). Agents are deployed to Fedora, Kali, and Windows Server with the playbooks above, and to the control node (ElBuntu) from the Wazuh dashboard (Deploy new agent). Agents 
connect to the manager on port 1514 and enroll over the REST API (port 55000); ubserver itself needs no agent.
- **Floci** (free, open-source local AWS emulator) runs as a Docker container on ubserver (port 4566, state in the `floci_data` volume). The `lab-security-logs` S3 bucket is managed with Terraform (`cloud/terraform/secure_bucket/`) and scanned with Checkov. Console at `http://192.168.56.5:4566/_floci/ui`.
- **Wazuh ↔ Floci**: the manager's `aws-s3` wodle pulls logs from `lab-security-logs` (profile `floci`, endpoint `http://192.168.56.5:4566`, bucket type `custom`). Two things the wodle insists on: log files must sit in subfolders (it only counts `CommonPrefixes`), and under a folder named with today's date (`YYYY/MM/DD`). A file at the bucket root is silently skipped.
- **Log collection** runs on ubserver via `playbooks/logs_management/ubuntu_server_logs_collections.yml`.
- **Health monitoring**: `scripts/sys_monitor.sh` is deployed as a systemd service with logrotate by `playbooks/docker_management/deploy_service.yml`.


## Secrets & vault


All files under `hosts/group_vars/` are Ansible Vault-encrypted, including `wazuh_api.yml`, which holds the Wazuh API password used by the agent playbooks.


Run any playbook that needs vault secrets with:


```bash
ansible-playbook -i hosts/hosts_vm.ini <playbook> --ask-vault-pass
```


## Running the playbooks


All playbooks follows the same pattern: `ansible-playbook -i hosts/hosts_vm.ini <path-to-playbook> --ask-vault-pass`.


## Problems I hit


- **Wazuh agent deployment failed on the JWT token task (Dec 3, 2026).** The `ansible-wazuh-agent` role reads the API credentials from the `wazuh_managers` dict
 (`target_manager.api_user` / `api_password`), but the playbook only set the flat variable `wazuh_api_user`. Fix: put `api_user` and `api_password` inside the 
`wazuh_managers` entry (with `api_port: 55000`, `api_proto: https`, `validate_certs: false`), and drop the dead variables the role never reads 
(`wazuh_api_allow_insecure`, `wazuh_agent_enrollment`). The playbook was then split into separate Linux and Windows files. Working as of Dec 3, 2026.
- **Windows Server WinRM setup was a pain.** WinRM needed explicit configuration before Ansible could connect. Once it worked, the Windows playbooks ran fine.
- **pfSense API access took a while to figure out.** The pfSense API module needed the right permissions and the right API key format. Took a few tries.
- **Ansible Vault is slow with many encrypted files.** Encrypting every group_vars file makes playbook runs noticeably slower. Acceptable trade-off for now.
- **Floci console couldn't reach Floci core (Dec 3, 2026).** UFW on ubserver (default-deny, only OpenSSH allowed) dropped traffic from the Docker bridge network (172.17.0.0/16) to 192.168.56.5:4566, so the console sidecar couldn't reach the core. Fix: `sudo ufw allow from 172.17.0.0/16 to 192.168.56.5 port 4566 proto tcp`, plus a matching task in `deploy_floci.yml`.
- **Windows Server CIS benchmark (Dec 3–4, 2026).** Wazuh Configuration Assessment was at 26% (96/359 checks passed). `harden_win_server.yml` (260 tasks, generated from the Wazuh export) addresses 239 of the failed checks. Re-scan Dec 4, 2026: **92% (331 passed, 27 failed, 1 not applicable)** — up from 26%.
- **Wazuh aws-s3 wodle vs Floci (Dec 4, 2026).** Before listing the bucket, the wodle calls STS `GetCallerIdentity`, and that call goes to real AWS (`service_endpoint` only redirects S3), which rejects the fake `test` credentials. `<sts_endpoint>` doesn't help — it's only used for the IAM-role path. Fix: one-line local patch in `/var/ossec/wodles/aws/buckets_s3/aws_bucket.py` (line 992) hardcoding the Floci account `000000000000`; backup kept; a Wazuh upgrade will overwrite it.
- **Wazuh wodle ignores bucket files at the root or without a date folder (Dec 4, 2026).** `check_bucket` only counts subfolders (`CommonPrefixes`), and the wodle only processes files under a folder named with today's date (`YYYY/MM/DD`). A file at the bucket root is silently skipped and the fetch log looks clean. Fix: upload logs to `s3://lab-security-logs/2026/12/04/...`.
- **Whole system crash and reboot (Dec 4, 2026).** After the host reboot, only the Floci console sidecar (`floci-ui`) didn't come back — it was created without a restart policy. Fix: `sudo docker update --restart unless-stopped floci-ui`.
- **Rootcheck false positives on the control node (Dec 4, 2026).** The first scan flagged 32 system binaries (e.g. `/usr/bin/md5sum`) as "Trojaned version of file detected". Verified clean against the packages with `dpkg -V coreutils` (no output = no changes). The rootcheck reference database doesn't match current Ubuntu binaries.


## Known issues / roadmap


- The firewall rules playbook (`firewalls_rules.yml`) is not fully idempotent yet
- Log collection only covers the Ubuntu server; Kali and Windows logs are not collected yet.
- `update_site.yml` is not idempotent.
- Security scans exist but are not scheduled.
- Wazuh agents are deployed, including the control node (Dec 4, 2026). Next: build Grafana dashboards for Wazuh alerts and tune the agent configuration.
- Cloud track: re-run `secure_bucket.yml` (rescan, expected Checkov 23 passed / 2 failed / 2 skipped), then build the insecure bucket (`lab-insecure-logs`) and compare both with Checkov.
- Wazuh ↔ Floci demo: create a CloudTrail trail delivering to `lab-security-logs`, do something bad to the insecure bucket, and watch it appear in Wazuh (needs a `cloudtrail` bucket entry in the wodle config). The bucket ingestion test is still pending.
- Windows Server: Configuration Assessment re-run Dec 4, 2026 — 92% (331/359 passed, 27 failed, 1 not applicable). 27 checks still failing; review them to see which are fixable (the DC-only, LAPS and user-decision checks were deliberately left out).
