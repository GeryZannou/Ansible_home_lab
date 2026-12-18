# Requirements

Everything a fresh clone of this lab needs before the playbooks can run.
All commands below run on the **control node**, from the repository root,
unless a step says otherwise.

## 1. Control node software

- Python 3
- Ansible (`ansible-core` 2.14 or later — required by `pfsensible.core`)
- Git
- `pywinrm` (Python package) — Ansible uses it to talk to Windows Server
  over WinRM:

  ```bash
  pip install pywinrm
  ```

  - `pip` is Python's package installer.
  - `install` means download and install the named package.
  - `pywinrm` is the package that speaks the WinRM protocol to Windows.

Check what you have:

```bash
ansible --version
```

- `ansible` is the Ansible command.
- `--version` asks it to print its version and exit. Nothing is changed.

## 2. Ansible collections

A **collection** is a bundle of extra Ansible modules. The playbooks in
this repo use modules that do not ship with Ansible itself:

| Collection | What it provides | Used by |
| --- | --- | --- |
| `pfsensible.core` | `pfsense_rule`, `pfsense_nat_port_forward` | `playbooks/firewalls/` |
| `ansible.windows` | `win_regedit`, `win_command`, `win_service`, `win_updates` | Windows hardening/updates, Wazuh role |
| `community.windows` | `win_security_policy` | `harden_win_server.yml` |
| `community.docker` | `docker_container`, `docker_volume` | Docker and Floci playbooks |

Install them all in one command:

```bash
ansible-galaxy collection install -r requirements.yml
```

- `ansible-galaxy` is Ansible's installer for collections and roles.
- `collection install` means "install collections" (not roles).
- `-r requirements.yml` means "read the list from the file
  `requirements.yml`" instead of typing each collection name.

Verify:

```bash
ansible-galaxy collection list
```

- `collection list` prints every installed collection and its version.
- Check that all four collections above appear. Then pin those exact
  versions in `requirements.yml` so a future install gets the same,
  proven versions instead of whatever is newest that day.

## 3. Wazuh agent role (separate — read this before cloning)

The Wazuh agent playbooks use the upstream `ansible-wazuh-agent` role
from the `wazuh/wazuh-ansible` Git repository. It is **not** in this
repo and **not** installed by `requirements.yml`.

**Version warning:** each Wazuh version has its own branch and tag in
that repository, and the current `main` branch targets Wazuh 5.x, where
the role was renamed. This lab's manager is Wazuh 4.x and the playbooks
reference the 4.x role path
`roles/wazuh-ansible/roles/wazuh/ansible-wazuh-agent`.
Clone the tag that matches your manager version — do not clone `main`.

First, check the manager version on **ubserver**:

```bash
sudo /var/ossec/bin/wazuh-control info
```

- `sudo` runs the command as root (administrator).
- `/var/ossec/bin/wazuh-control` is Wazuh's own control program.
- `info` asks it to print the installed version.

Then, back on the **control node**, clone the matching tag into the
repository. Replace `v4.x.y` with your manager's version:

```bash
mkdir -p roles
git clone --branch v4.x.y https://github.com/wazuh/wazuh-ansible.git roles/wazuh-ansible
```

- `mkdir -p roles` creates the `roles` folder if it does not exist yet
  (`-p` means "no error if it already exists").
- `git clone` downloads a Git repository.
- `--branch v4.x.y` selects that version tag instead of the newest code.
- The last part, `roles/wazuh-ansible`, is the folder it downloads into.

Add these lines to `.gitignore` so the downloaded role and collections
are never committed into this repo:

```gitignore
roles/wazuh-ansible/
collections/
```

## 4. Cloud tools (only for the cloud playbooks)

Terraform, Checkov and the AWS CLI are installed by
`playbooks/cloud_management/setup_cloud_tools.yml` itself, so there is
nothing to install by hand before running it.

## 5. Secrets

All files under `hosts/group_vars/` are Ansible Vault-encrypted.
A fresh clone cannot read them without the vault password, which is
**not** in this repo. Playbooks that need secrets are run with
`--ask-vault-pass`, which asks for the password at run time.
