# Ansible Home Lab

**A segmented, multi-OS lab where everything is configured, secured, patched and monitored from one Ansible control node.**

I built this lab to practise how I'd run a small company network as its only administrator. That means building the systems, putting a firewall between them, hardening them, keeping them patched, scanning them, monitoring them and writing it all down. Nothing gets configured by hand if a playbook can do it. When something broke, I fixed the playbook and wrote down what went wrong.

---

## What this project shows

| Skill | Where it lives in the lab |
|---|---|
| Configuration management | 18 Ansible playbooks covering users, hardening, patching, Docker, monitoring and the firewall |
| Network segmentation | pfSense gateway with a separate management network and an internal routed network |
| Firewall as code | pfSense NAT and firewall rules applied with Ansible (3-zone policy: MGMT, LAN, WAN egress) |
| Security hardening | SSH root login disabled, UFW default deny, unused services removed, passwordless sudo for a dedicated admin account using key-based SSH only |
| Vulnerability scanning | Kali runs nmap service scans against the servers, and the reports are saved back to the controller |
| Patch management | Cross-platform updates for apt (Ubuntu, Kali) and dnf (Fedora), with a reboot-required check and cleanup afterwards |
| Containers | Docker on Ubuntu Server, managed with Portainer and updated by a playbook |
| Monitoring | Prometheus scraping node_exporter on 3 nodes, with Grafana dashboards |
| Linux services | A custom Bash health monitor running as a systemd service, with log rotation |
| Secrets handling | Ansible Vault-encrypted group_vars. No plain-text passwords in the repo |

---

## Architecture

```
                         Internet
                            │
                    [ VirtualBox NAT ]
                            │ WAN  em0  10.0.2.15/24
                     ┌──────┴───────┐
                     │   pfSense    │  FreeBSD, firewall + router
                     └──┬────────┬──┘
   OPT1 em2 192.168.56.10/24   LAN em1 192.168.1.1/24
                        │        │
  Management network ───┘        └─── Internal network
  192.168.56.0/24                     192.168.1.0/24
  (Ansible ⇄ every VM)                (routed through pfSense)
        │                                  │
  ┌─────┴──────────────────────────────────┴─────┐
  │  ubserver  Ubuntu 24.04  .56.5  /  .1.2       │
  │  Fedora 43               .56.4  /  .1.3       │
  │  kalitu    Kali 2026.1   .56.3  /  .1.4       │
  └───────────────────────────────────────────────┘
          ▲
  Ansible control node (Ubuntu host running VirtualBox)
```

Every VM is **dual-homed**. The Ansible controller manages each machine directly over the **management network**. Lab traffic between servers travels on the **internal network**, which pfSense routes and filters.

**pfSense has three adapters:**

| pfSense interface | VirtualBox adapter | Address | Purpose |
|---|---|---|---|
| WAN (em0) | NAT | 10.0.2.15/24 | Internet access for the lab |
| LAN (em1) | Internal network | 192.168.1.1/24 | Gateway for the internal server network |
| OPT1 (em2) | Host-only | 192.168.56.10/24 | Management side, reachable from the Ansible controller |

| Host | OS | Management (56.0/24) | Internal (1.0/24) | Role |
|---|---|---|---|---|
| pfSense | FreeBSD | OPT1 (em2) 192.168.56.10 | LAN (em1) 192.168.1.1 | Gateway, firewall, NAT (managed by Ansible over SSH on a non-standard port) |
| ubserver | Ubuntu 24.04 | enp0s8 192.168.56.5 | enp0s3 192.168.1.2 | Nginx, Docker, Portainer, Prometheus, Grafana |
| Fedora | Fedora 43 | enp0s8 192.168.56.4 | enp0s3 192.168.1.3 | systemd health monitor, node_exporter |
| kalitu | Kali 2026.1 | eth1 192.168.56.3 | eth0 192.168.1.4 | Security scanning (nmap) |

---

## Services

| Service | Host | Port |
|---|---|---|
| Nginx (native) | ubserver | 80 |
| Test web app (Docker) | ubserver | 8081 → 80 |
| Prometheus | ubserver | 9090 |
| Grafana | ubserver | 3000 |
| Portainer | ubserver | 9443 (UI), 8000 (agent) |
| node_exporter | Kali, Fedora, Ubuntu | 9100 |
| sys_monitor (Bash + systemd) | Fedora | logs to /var/log/sys_monitor.log |

**Monitoring status:** Prometheus shows **3 of 3 node_exporter targets UP** (192.168.56.3, .4 and .5 on port 9100), and the Grafana *Node Exporter Full* dashboard is live.

---

## Repository layout

```
Ansible_home_lab/
├── ansible.cfg              # Global settings
├── playbooks/               # The playbooks listed below
├── scripts/sys_monitor.sh   # Bash health monitor run by systemd
├── sys_monitor.service      # systemd unit for the health monitor
├── sys_monitor_logrotate    # Log rotation for the health monitor
├── security_audits/         # Reports from security_audit.yml and collect_logs.yml
├── templates/motd.j2        # Login banner template
└── running_command.txt      # Command notes
```

---

## Playbooks

**Access and hardening**
| Playbook | What it does |
|---|---|
| `manage_users.yml` | Creates `ansible_admin`, deploys the controller's SSH public key, sets up passwordless sudo, and locks password login |
| `harden_vms.yml` | Disables SSH root login, removes CUPS on Fedora, and installs and enables UFW (allowing SSH) on Debian-based hosts |
| `setup_motd.yml` | Puts a standard login banner on every VM |

**Patching and housekeeping**
| Playbook | What it does |
|---|---|
| `update_vms.yml` | Updates every package with dnf (Fedora) or apt (Ubuntu, Kali) and flags when a reboot is needed |
| `system_cleanup_after_updates.yml` | Cleans the apt and dnf caches, trims journald logs to 2 days and clears /tmp files older than 7 days |

**Firewall (pfSense)**
| Playbook | What it does |
|---|---|
| `pfsense.yml` | Sets the pfSense hostname (my first test that Ansible could manage the firewall) |
| `firewalls_rules.yml` | Applies a 3-zone policy: management access for the controller, logged LAN traffic between VMs, and egress filtering for updates |
| `pfsense_nat.yml` | Forwards port 8080 to the Docker web app on Ubuntu (192.168.1.2:8081) |
| `firewall_nat_verification.yml` | Forwards port 8080 to native Nginx (192.168.1.2:80) to test NAT end to end |

**Containers and monitoring**
| Playbook | What it does |
|---|---|
| `manage_docker.yml` | Makes sure Docker is running and deploys the test web app, Prometheus and Grafana |
| `update_ubserverdocker_conts.yml` | Pulls the latest images, recreates Portainer and the web app, and prunes old images |
| `node_exporter.yml` | Downloads node_exporter once on the controller, pushes the binary to every node and runs it as a systemd service |
| `deploy_service.yml` | Deploys `sys_monitor.sh` on Fedora as a systemd unit with self-cleaning log rotation |

**Security and inventory**
| Playbook | What it does |
|---|---|
| `security_audit.yml` | Checks every VM for failed SSH logins, listening ports, root SSH config and disk usage, and writes a local report |
| `ubuntuserver_security_scan.yml` | Kali runs `nmap -sV` against Ubuntu Server and saves the report on the controller |
| `fedora_security_scan.yml` | The same scan, against Fedora |
| `collect_logs.yml` | Pulls the last 20 Nginx access log lines and the last 20 lines of the Docker web app's logs from Ubuntu Server, then writes a dated report on the controller in `security_audits/` |
| `lab_inventory.yml` | Gathers facts from every VM and builds a central inventory page on Ubuntu Server |

---

## How to run

```bash
# Check that the controller can reach every node
ansible all -m ping

# Run a playbook (Vault password asked at run time)
ansible-playbook playbooks/update_vms.yml --ask-vault-pass

# Dry run first for anything that changes config
ansible-playbook playbooks/harden_vms.yml --check --diff
```

---

## Problems I hit and how I fixed them

- **The Fedora service wouldn't start because of SELinux.** A unit file copied by Ansible kept the wrong SELinux label, so systemd refused to run the script. Fixed it with `restorecon` on the script and the unit.
- **Port conflict on Ubuntu.** Native Nginx already held port 80, so the Docker web app is published on 8081 instead.
- **Grafana time-series panels showed "No data" while the gauges worked.** The cause was that the Grafana data source scrape interval didn't match Prometheus's `scrape_interval`, and there wasn't much history yet. The fix is to set the data source interval to match `scrape_interval` (15s).
- **Interactive prompts hanging the patch runs.** Updates run non-interactively, so a package prompt can't block a playbook.
- **pfSense isn't a normal Linux target.** Changes go through pfSense's PHP shell or its modules, then get applied explicitly.

---

## Known issues and roadmap

This is an honest working lab, not a finished product.

- [ ] **NAT conflict:** `pfsense_nat.yml` and `firewall_nat_verification.yml` both claim port 8080. One of them needs a different port.
- [ ] **Prometheus config drift:** `manage_docker.yml` still writes a baseline `prometheus.yml` with no node_exporter job. A fix that adds the job is ready.
- [ ] **Image pruning too aggressive:** the container update playbook removes every unused image, not just dangling ones. A fix is ready.
- [ ] **SELinux step missing from the playbook:** add `restorecon` to `deploy_service.yml` so a fresh Fedora deploy works first time. A fix is ready.
- [ ] **Firewall boundary:** dual-homed VMs can talk over the management network without going through pfSense. Next step is to restrict server-to-server traffic to the internal network.
- [ ] One Prometheus alert that actually fires (node down).
- [ ] ansible-lint on every push (GitHub Actions).
- [ ] Terraform for provisioning the VMs.

---

## Security note

Vault-encrypted files are safe in a public repo. **Never** commit the Vault password file, private SSH keys or a pfSense config export. All of these are in `.gitignore`.

---

## About me

**Gery Zannou**, Systems Administrator with 5+ years of experience, including 4+ years in US workplaces. BS in Computer Security from SUNY Plattsburgh and a Google Cloud Cybersecurity Certificate. I work with Windows Server, Active Directory, Entra ID and Microsoft 365, Linux, VMware, Docker and Ansible, and with networks (VLANs, VPNs, firewalls).

French native, English fluent (C2), German B1 and improving. Based in Cotonou, Benin, and open to relocation.

[LinkedIn](https://www.linkedin.com/in/gery-zannou)
