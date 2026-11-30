<a id="top"></a>

<div align="center">

# CyberArk Self-Hosted PAM: Greenfield Install with a Live DR Vault

**Six servers, one Azure host, zero shortcuts on hardening. The DR Vault copied every Safe from the primary within minutes of install.**

![CyberArk](https://img.shields.io/badge/CyberArk-15.0.1-0A3D62?style=for-the-badge)
![Windows Server](https://img.shields.io/badge/Windows_Server-2022-0078D4?style=for-the-badge&logo=windows&logoColor=white)
![Azure](https://img.shields.io/badge/Microsoft_Azure-Host-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white)
![Hyper-V](https://img.shields.io/badge/Hyper--V-Nested-5E5E5E?style=for-the-badge&logo=windows&logoColor=white)
![Active Directory](https://img.shields.io/badge/AD_DS_+_AD_CS-meridian.lab-003366?style=for-the-badge&logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-Direct-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

[![Components](https://img.shields.io/badge/Components_up-Vault_PVWA_CPM_PSM_DR-2DA44E?style=for-the-badge)](#results)
[![Hardened](https://img.shields.io/badge/Hardening-On_every_component-2DA44E?style=for-the-badge)](#results)
[![DR](https://img.shields.io/badge/DR_replication-Confirmed-2DA44E?style=for-the-badge)](#results)
[![What broke](https://img.shields.io/badge/Things_that_broke-9-CF222E?style=for-the-badge)](#what-broke-and-how-i-fixed-it)

*Part 1 of the Meridian PAM Program series. Next: [Safes, LDAP RBAC and REST onboarding](https://github.com/ZayLinux26/cyberark-safes-rbac-rest-onboarding)*

</div>

---

> [!TIP]
> **Part 2 is live.** [Safes, LDAP RBAC and REST onboarding](https://github.com/ZayLinux26/cyberark-safes-rbac-rest-onboarding) puts this platform to work: tiered Safes from CSV, CPM drift caught and reconciled, a compliance report, Jira tickets on CPM failure, and Entra SSO with MFA into PVWA.

I built a complete self-hosted CyberArk Privileged Access Manager stack from bare Windows Server installs: the Digital Vault, the Password Vault Web Access portal (PVWA), the Central Policy Manager (CPM), Privileged Session Manager (PSM), and a Disaster Recovery Vault that replicates from the primary. Every component runs with CyberArk's hardening turned on. The PVWA portal is served over HTTPS with a certificate issued by the lab's own enterprise CA, not a self-signed one. The DR Vault pulled every Safe from the primary and kept replicating metadata after the first cycle.

This is the install most companies pay a CyberArk partner to do. It's the foundation every PAM program sits on, and the part where a wrong network decision or a skipped hardening step costs you for years. I built it in live systems on a nested Hyper-V lab in Azure, and every claim below links to a screenshot taken during the build.

**Org scenario.** Meridian is a fictional organization standing up its first privileged access program. Its domain is `meridian.lab`. This repo is the platform. The parts that follow put Safes, accounts, sessions and identity governance on top of it.

**Builds on.** Nothing. This is the greenfield start of the series.

## Contents

- [What this gives a company](#what-this-gives-a-company)
- [What was asked for, and where it is](#what-was-asked-for-and-where-it-is)
- [Results](#results)
- [Architecture](#architecture)
- [Lab environment](#lab-environment)
- [Build walkthrough](#build-walkthrough)
- [What broke and how I fixed it](#what-broke-and-how-i-fixed-it)
- [Findings](#findings)
- [Design decisions](#design-decisions)
- [Configuration reference](#configuration-reference)
- [Honest wall](#honest-wall)
- [What I'd do next](#what-id-do-next)
- [Repo layout](#repo-layout)
- [Screenshot index](#screenshot-index)

---

## What this gives a company

| Enterprise problem | What this build does about it | Proof |
|---|---|---|
| Privileged passwords live in spreadsheets and nobody can say who has them | Stands up the Vault as the single encrypted store, with PVWA as the only front door | [07](screenshots/07-vault-server-running.png), [12](screenshots/12-pvwa-first-login.png) |
| Shared admin passwords never rotate | CPM is installed, connected and ready to rotate on policy | [14](screenshots/14-cpm-connected-system-health.png) |
| Admins RDP straight to servers with no record of what they did | PSM is installed and connected, so sessions can be brokered and recorded | [17](screenshots/17-psm-connected-system-health.png) |
| The credential store is a single point of failure | A DR Vault replicates every Safe from the primary | [20](screenshots/20-dr-primary-vault-connection.png), [21](screenshots/21-dr-replication-success.png) |
| Auditors flag self-signed certs and default server builds | PVWA uses a cert from the enterprise CA, and hardening is on for every component | [09](screenshots/09-pvwa-cert-from-meridian-ca.png), [06a](screenshots/06a-vault-hardening-enabled.png), [16](screenshots/16-psm-hardening-enabled.png), [18](screenshots/18-drvault-hardening-enabled.png) |
| The Vault gets joined to the domain and inherits every domain risk | The Vault and DR Vault stay in a workgroup, outside AD | [Lab environment](#lab-environment) |

### Compliance mapping

These are the controls an auditor would test against this layer. Account-level controls (rotation schedules, session recording review, access certification) belong to later parts of the series.

| Framework | Control | How this build meets it |
|---|---|---|
| NIST SP 800-53 r5 | CM-7 Least Functionality | CyberArk hardening on Vault, DR Vault, PVWA, CPM and PSM strips services and locks down each server |
| NIST SP 800-53 r5 | CP-9 System Backup / CP-10 Recovery | DR Vault holds a continuously replicated copy of every Safe |
| NIST SP 800-53 r5 | SC-8 Transmission Confidentiality | PVWA served over TLS with a CA-issued certificate. Vault protocol on 1858 is encrypted by design |
| NIST SP 800-53 r5 | SC-12 Key Establishment and Management | Master keys kept off the Vault server. Operator keys separated from the Safes folder |
| NIST SP 800-53 r5 | AC-6 Least Privilege | Platform for removing standing admin rights. The Vault itself is not domain-joined, so domain admins have no path in |
| PCI DSS v4.0 | 2.2 Secure configuration standards | Vendor hardening applied to every system component |
| PCI DSS v4.0 | 4.2.1 Strong cryptography in transit | PVWA HTTPS with enterprise CA cert |
| PCI DSS v4.0 | 12.10.1 Incident response plan (availability) | DR Vault provides the recovery target. Failover procedure is in the Vault Operations Runbook |
| SOX ITGC | Computer operations: backup and recovery | Replication confirmed in the DR log |
| SOX ITGC | Access to programs and data | Single controlled entry point (PVWA) to privileged credentials |
| ISO 27001:2022 | A.8.9 Configuration management | Build is scripted and documented to the setting |
| ISO 27001:2022 | A.8.14 Redundancy of information processing | Separate DR Vault server |
| ISO 27001:2022 | A.8.24 Use of cryptography | CA-issued TLS cert, encrypted Vault protocol, key separation |

---

## What was asked for, and where it is

| Requirement | Where it was delivered |
|---|---|
| Self-hosted CyberArk, not Privilege Cloud | Whole repo. Installers are CyberArk Self-Hosted 15.0.1 (build 15.0.1.89) |
| Vault, PVWA, CPM, PSM | [Phase 3](#phase-3-the-digital-vault) through [Phase 6](#phase-6-psm) |
| DR Vault | [Phase 7](#phase-7-the-dr-vault) |
| Whole install in one repo | This repo |
| Install order Vault, PVWA, CPM, PSM | Followed exactly |
| The planning notes listed the version as 15.2 | **Corrected.** The Vault log reports `Server 15.0.1 (15.0.1.89)`. The installer folder was named for a different release |
| The planning notes suggested D8s_v5 or E8s_v5 for the host | **Revised.** ESv5 quota in East US 2 was 0, so the host runs on E8s_v3 (same 8 vCPU, 64 GB, nested virtualization). See [D2](#design-decisions) |

---

## Results

| Test | Result | Evidence |
|---|---|---|
| Vault service starts after install | `ITADB313I Server 15.0.1 (15.0.1.89) is up` | [07](screenshots/07-vault-server-running.png) |
| PVWA serves a CA-issued certificate | Issuer `Meridian-Lab-Root-CA`, expires 2028-11-26 | [09](screenshots/09-pvwa-cert-from-meridian-ca.png), [11](screenshots/11-pvwa-login-page.png) |
| Administrator logs into PVWA | Logged in at `https://pvwa01.meridian.lab/PasswordVault` | [12](screenshots/12-pvwa-first-login.png) |
| CPM registers with the Vault | System Health: Vault up, 1 PVWA connected, 1 CPM connected | [14](screenshots/14-cpm-connected-system-health.png) |
| PSM registers with the Vault | System Health shows PSM connected | [17](screenshots/17-psm-connected-system-health.png) |
| Hardening applied | Vault, DR Vault and PSM wizards ran with hardening on. `PVWA_Hardening.ps1` returned `isSucceeded: 0` (CyberArk's success code). `CPM_In_Domain_Hardening.ps1` was run on CPM01 | [06a](screenshots/06a-vault-hardening-enabled.png), [16](screenshots/16-psm-hardening-enabled.png), [18](screenshots/18-drvault-hardening-enabled.png) |
| DR Vault replicates from primary | `PAREP0230I Data replication ended [Safes]`, `PADR0010I Replicate cycle ended`, then `PADR0099I Metadata Replication (Ongoing ...)` | [21](screenshots/21-dr-replication-success.png) |
| Time from DR install to first full replication | Config written 7:00 to 7:01 PM CT. Cycle ended 19:01:33 (measured) | [21](screenshots/21-dr-replication-success.png) |
| Total build time | About 19 hours wall clock across three sessions with breaks, host created 12:10 AM, DR replicating 7:04 PM CT (measured from build log) | [Build walkthrough](#build-walkthrough) |

![21: DR replication success](screenshots/21-dr-replication-success.png)
<sub>Screenshot 21: The DR Vault walks every Safe on the primary (Accounts feed, PSM sessions, notifications), logs "Data replication ended", and drops into ongoing metadata replication.</sub>

![14: CPM connected in System Health](screenshots/14-cpm-connected-system-health.png)
<sub>Screenshot 14: System Health reads the stack the way an operator would. The primary Vault is up and every component that registered shows connected.</sub>

---

## Architecture

The full record, with the complete decision log, is in [ARCHITECTURE.md](ARCHITECTURE.md).

### Component view

```mermaid
flowchart LR
    subgraph Azure["Azure: CALAB-HOST01 (E8s_v3, East US 2)"]
        direction LR
        subgraph LabNAT["Hyper-V internal switch LabNAT 192.168.50.0/24 (NAT via .1)"]
            subgraph Domain["meridian.lab (domain-joined)"]
                DC01["DC01 .10<br/>AD DS, DNS, AD CS<br/>Meridian-Lab-Root-CA"]
                PVWA["PVWA01 .30<br/>IIS + PVWA"]
                CPM["CPM01 .31<br/>Central Policy Manager"]
                PSM["PSM01 .32<br/>RDS + PSM"]
            end
            subgraph Workgroup["Workgroup (not domain-joined)"]
                VAULT["VAULT01 .20<br/>Digital Vault (primary)"]
                DR["DRVAULT01 .21<br/>Digital Vault + DR module"]
            end
        end
    end
    Admin["Admin browser"] -- "HTTPS 443" --> PVWA
    PVWA -- "1858" --> VAULT
    CPM -- "1858" --> VAULT
    PSM -- "1858" --> VAULT
    PSM -- "HTTPS API gateway" --> PVWA
    DR -- "1858 as user DR" --> VAULT
    DC01 -. "web server cert" .-> PVWA
```

### Sequence view: how the DR Vault stays in sync

```mermaid
sequenceDiagram
    participant DRSvc as DR service (DRVAULT01)
    participant Primary as Primary Vault (VAULT01)
    participant DRVault as Local Vault (DRVAULT01, stopped)
    DRSvc->>Primary: Log on as user DR (port 1858)
    loop Each replicate cycle
        DRSvc->>Primary: Request changes per Safe
        Primary-->>DRSvc: New objects (Accounts feed, PSM, Notifications...)
        DRSvc->>DRVault: Write replicated Safe data
    end
    DRSvc->>Primary: Ongoing metadata replication
    Note over DRSvc,DRVault: Local Vault service stays stopped until failover
```

### Lifecycle view: the order the stack came up

```mermaid
flowchart TD
    A[Azure host + nested Hyper-V] --> B[DC01: AD DS, DNS, Enterprise Root CA]
    B --> C[VAULT01: Vault install, hardening on]
    C --> D[PVWA01: IIS prereqs, CA cert, PVWA, hardening script]
    D --> E[CPM01: prereqs, CPM, in-domain hardening]
    E --> F[PSM01: RDS, prereqs, PSM, hardening on]
    F --> G[Enable DR user on primary]
    G --> H[DRVAULT01: Vault install, then DR module]
    H --> I[Replication confirmed in padr.log]
```

### Trust boundaries

| Boundary | Direction | Protocol | What crosses it |
|---|---|---|---|
| Internet to Azure host | Inbound | RDP 3389 | Admin RDP session, from one source IP only (NSG rule `Allow-RDP-MyIP-Only`) |
| Host to lab subnet | Both | Hyper-V internal switch + NAT | All lab traffic. VMs reach the internet through NAT only |
| Admin browser to PVWA | Inbound | HTTPS 443 | Vault credentials at logon, then session cookies |
| PVWA, CPM, PSM to Vault | Inbound to Vault | Vault protocol 1858 (encrypted) | Component credentials (from cred files), Safe data |
| PSM to PVWA | PSM to PVWA | HTTPS (API gateway `pvwa01.meridian.lab`) | PSM API calls |
| DR Vault to primary | DR to primary | 1858 | DR user logon, replicated Safe data and metadata |
| Domain to Vault | None | None | Nothing. The Vault is not domain-joined, so no GPO, no domain admin, no Kerberos trust reaches it |

### Who owns what

| Object | Single writer |
|---|---|
| Users, groups, DNS records in `meridian.lab` | DC01 (AD DS / DNS) |
| TLS certificates | Meridian-Lab-Root-CA on DC01 |
| Safes, accounts, Vault users | Primary Vault (VAULT01), through PVWA or PrivateArk Client |
| Replicated Safe data on DRVAULT01 | DR service only. Nobody writes to the DR Vault directly |
| Component credential files | Each component's installer (CreateCredFile) |
| VM lifecycle (start, stop, checkpoints) | Hyper-V on CALAB-HOST01 |

### Failure modes

| If this fails | What happens | Open or closed |
|---|---|---|
| VAULT01 | PVWA, CPM and PSM can't reach credentials. Nobody can retrieve a password or start a session until failover | Closed |
| DRVAULT01 | Primary keeps running. Recovery target is gone until the DR service is back | Closed (no effect on users) |
| DC01 | CyberArk-auth logons to PVWA still work. New certs can't be issued, and domain logons to PVWA01, CPM01 and PSM01 fail | Partial |
| PVWA01 | No portal. PSM loses its API gateway. CPM keeps rotating on schedule | Closed for users |
| CPM01 | Passwords stop rotating and verifying. Retrieval still works | Open (stale passwords) |
| CALAB-HOST01 | Everything is down. This is a single-host lab, see [Honest wall](#honest-wall) | Closed |

---

## Lab environment

| System | IP | Role | Domain | Size |
|---|---|---|---|---|
| CALAB-HOST01 | Azure | Hyper-V host, E8s_v3, 512 GB data disk V: | n/a | 8 vCPU, 64 GB |
| DC01 | 192.168.50.10 | AD DS, DNS, AD CS (Enterprise Root CA) | meridian.lab | 2 vCPU, 4 GB, 60 GB |
| VAULT01 | 192.168.50.20 | Primary Digital Vault | Workgroup | 2 vCPU, 8 GB, 80 GB |
| DRVAULT01 | 192.168.50.21 | DR Vault | Workgroup | 2 vCPU, 8 GB, 80 GB |
| PVWA01 | 192.168.50.30 | PVWA on IIS | meridian.lab | 2 vCPU, 8 GB, 80 GB |
| CPM01 | 192.168.50.31 | Central Policy Manager | meridian.lab | 2 vCPU, 8 GB, 80 GB |
| PSM01 | 192.168.50.32 | Privileged Session Manager on RDS | meridian.lab | 2 vCPU, 8 GB, 80 GB |

All guests are Windows Server 2022 Generation 2 VMs with static memory and automatic checkpoints off.

| Account | Where | Purpose |
|---|---|---|
| Vault `Administrator` | Vault | Built-in Vault admin, used for PVWA first logon and setup |
| Vault Master user | Vault | Emergency user. Password stored offline |
| `DR` | Vault (System location) | Built-in user the DR service logs on with. Enabled for this build |
| `MERIDIANLAB\Administrator` | Domain | Domain joins and component installs |
| Component users (PVWAAppUser, PasswordManager, PSMApp, PSMGw and so on) | Vault | Created by each installer, stored in cred files on the component server |

---

## Build walkthrough

### Phase 1: The Azure host

1. **Checked quota before building.** ESv5 in East US 2 showed 0 of 0, and the automatic increase was rejected. I filed a support ticket for 8 and built on E8s_v3 meanwhile, which has the same 8 vCPU and 64 GB and supports nested virtualization. Screenshot [01](screenshots/01-azure-host-vm-review.png).

   ![01: Azure host review](screenshots/01-azure-host-vm-review.png)
   <sub>Screenshot 01: E8s_v3 (8 vCPU, 64 GB) with Security type Standard, the setting I used so nested Hyper-V would run.</sub>

2. **Locked RDP to one IP.** The NSG rule `Allow-RDP-MyIP-Only` allows 3389 from my home IP only. Auto-shutdown is set for 2:00 AM Central so the host can't run up a bill overnight. Screenshot [02](screenshots/02-nsg-rdp-locked-to-my-ip.png).

   ![02: NSG locked to one IP](screenshots/02-nsg-rdp-locked-to-my-ip.png)
   <sub>Screenshot 02: Priority 300 allows RDP from a single address (redacted). Everything else hits DenyAllInBound.</sub>

3. **Added a 512 GB data disk as V:.** All VMs, VHDs, ISOs and installers live there. Azure's D: is a temp disk wiped on every deallocate, so nothing goes on D:.

### Phase 2: Lab network and domain

1. **Built an isolated lab network.** Hyper-V internal switch `LabNAT` with a NetNat on 192.168.50.0/24, host gateway .1. The lab can reach the internet for updates, and nothing on the internet can reach the lab. Screenshot [03](screenshots/03-hyperv-labnat-switch.png).
2. **Promoted DC01** to the first DC of `meridian.lab` (NetBIOS `MERIDIANLAB`) with DNS forwarders 8.8.8.8 and 1.1.1.1. Screenshot [04](screenshots/04-ad-domain-meridian-lab.png).
3. **Stood up an Enterprise Root CA,** `Meridian-Lab-Root-CA` (RSA 4096, SHA256, 5 years). Every web cert in the series comes from here, so nothing ends up on a self-signed cert. Screenshot [05](screenshots/05-adcs-enterprise-root-ca.png).

   ![05: Enterprise Root CA](screenshots/05-adcs-enterprise-root-ca.png)
   <sub>Screenshot 05: Meridian-Lab-Root-CA, the trust anchor for PVWA's HTTPS certificate.</sub>

4. **Configured every VM from the host with PowerShell Direct** (`Invoke-Command -VMName`). Pasting into the VM console didn't work over my Mac remote desktop client, and PowerShell Direct also needs no network path, so it works before a VM has an IP.

### Phase 3: The Digital Vault

1. **Created VAULT01 in a workgroup** with static IP 192.168.50.20. CyberArk's guidance is to keep the Vault off the domain, so a compromised domain admin has no path to it.
2. **Unzipped the Vault package** to `C:\CyberArk`, with the license in `C:\CyberArk` and the demo Operator keys in `C:\CyberArk\Keys\Operator`. The Master keys did not go on the Vault server.
3. **Ran the installer with hardening on.** Screenshots [06a](screenshots/06a-vault-hardening-enabled.png) and [06](screenshots/06-vault-install-complete.png).
4. **Set the Master and Administrator passwords** and stored them offline in a password manager.
5. **Confirmed the service was up** in Server Central Administration. Screenshot [07](screenshots/07-vault-server-running.png).

   ![07: Vault server running](screenshots/07-vault-server-running.png)
   <sub>Screenshot 07: "ITADB313I Server 15.0.1 (15.0.1.89) is up." This line also corrected the version in my planning notes.</sub>

### Phase 4: PVWA

1. **Created PVWA01,** renamed it, then joined `meridian.lab` (in that order, see [Broke #3](#3-the-domain-join-renamed-nothing)). Screenshot [08](screenshots/08-pvwa01-domain-joined.png).
2. **Ran `PVWA_Prerequisites.ps1`** to install IIS and the required features.
3. **Requested a web server cert from the Meridian CA** with `certreq`, including the SAN `pvwa01.meridian.lab`, and bound it to port 443. Screenshot [09](screenshots/09-pvwa-cert-from-meridian-ca.png).

   ![09: PVWA cert from Meridian CA](screenshots/09-pvwa-cert-from-meridian-ca.png)
   <sub>Screenshot 09: Issued by Meridian-Lab-Root-CA. Getting this right took two failures, see Broke #5 and #6.</sub>

4. **Ran `setup.exe`** with the Vault at 192.168.50.20 port 1858, CyberArk and LDAP authentication enabled, CyberArk as default. Screenshot [10](screenshots/10-pvwa-vault-connection.png).
5. **Added a DNS A record** for `pvwa01` on DC01, trusted the root CA on the host, and logged in. Screenshots [11](screenshots/11-pvwa-login-page.png) and [12](screenshots/12-pvwa-first-login.png).

   ![12: PVWA first login](screenshots/12-pvwa-first-login.png)
   <sub>Screenshot 12: First logon as the Vault Administrator. The portal is live.</sub>

6. **Ran `PVWA_Hardening.ps1`.** It returned `isSucceeded: 0`, which is CyberArk's code for success.

### Phase 5: CPM

1. **Created CPM01** at .31 and joined it to the domain. Screenshot [13](screenshots/13-cpm01-domain-joined.png).
2. **Ran `CPM_PreInstallation.ps1`,** then `setup.exe` with "No Policy Manager previously installed" and the Vault at 192.168.50.20:1858.
3. **Ran `CPM_In_Domain_Hardening.ps1`.**
4. **Checked System Health** in PVWA: Vault up, PVWA 1 connected, CPM 1 connected. Screenshot [14](screenshots/14-cpm-connected-system-health.png).

### Phase 6: PSM

1. **Created PSM01** at .32 and joined it to the domain. Screenshot [15](screenshots/15-psm01-domain-joined.png).
2. **Installed the RD Session Host role** with `Install-WindowsFeature RDS-RD-Server` and restarted.
3. **Ran CyberArk's prerequisite automation** (`Execute-Stage.ps1` with `PrerequisitesConfig.xml`): VerifyDotNet, InstallRDS, DisableNLA all succeeded.
4. **Ran `setup.exe`** with the API gateway at `pvwa01.meridian.lab`, PKI/SAML and ticketing off, hardening on. Screenshot [16](screenshots/16-psm-hardening-enabled.png). The install drops the console connection and reboots the server. That's expected.
5. **Checked System Health:** PSM connected. Screenshot [17](screenshots/17-psm-connected-system-health.png).

   ![17: PSM connected](screenshots/17-psm-connected-system-health.png)
   <sub>Screenshot 17: PSM joins the Vault, PVWA and CPM in System Health. The core stack is complete.</sub>

### Phase 7: The DR Vault

1. **Created DRVAULT01** at .21 in a workgroup, same spec as VAULT01, and installed the same Vault 15.0.1 with hardening on. The DR wizard defaulted the license and Operator key paths to `D:\`. I changed both to the `C:\CyberArk` paths to match the primary. Screenshot [18](screenshots/18-drvault-hardening-enabled.png).
2. **Enabled the built-in `DR` user on the primary** in PrivateArk Client (Users and Groups, under the System location) and set its password. Screenshot [19](screenshots/19-privateark-client-primary-safes.png).

   ![19: PrivateArk Client on the primary](screenshots/19-privateark-client-primary-safes.png)
   <sub>Screenshot 19: PrivateArk Client connected to the primary Vault. This is where the DR user lives, and it isn't visible from PVWA.</sub>

3. **Stopped the local Vault service** on DRVAULT01 (see [Broke #9](#9-the-dr-installer-wouldnt-start-while-its-own-vault-was-running)), then ran the DR module installer pointing at 192.168.50.20:1858 as user `DR`.
4. **Confirmed the primary address** in the DR config `Vault.ini`. Screenshot [20](screenshots/20-dr-primary-vault-connection.png).
5. **Read `padr.log`** and confirmed a full replicate cycle followed by ongoing metadata replication. Screenshot [21](screenshots/21-dr-replication-success.png).

---

## What broke and how I fixed it

### 1. RDP failed with 0x704 even though the firewall rule used "My IP"

- **Saw:** The Mac Windows App failed to connect with error 0x704.
- **Diagnosed:** The NSG source IP didn't match my real public IP.
- **Cause:** iCloud Private Relay was on. Azure's "My IP address" button and `curl ifconfig.me` both returned a relay address (an IPv6 address in Apple's relay range), not my home IP. The remote desktop client doesn't go through the relay.
- **Fix:** `curl -4 https://ifconfig.me` returned the real IPv4. I set the NSG rule source to that /32.
- **Lesson:** Check what address the firewall actually sees, not what a browser says. I now run that check at the start of every session.

### 2. The VM size I planned didn't exist in my subscription

- **Saw:** ESv5 quota in East US 2 was 0 of 0, and the automatic increase was rejected.
- **Cause:** New subscriptions start with low quotas for memory-optimized families.
- **Fix:** Filed a support ticket for 8 ESv5 vCPUs and built on E8s_v3 (ESv3 had 10 free).
- **Lesson:** Check quota before you plan a build around a size.

### 3. The domain join renamed nothing

- **Saw:** `Add-Computer -NewName PVWA01 -DomainName meridian.lab` joined the domain, but the rename failed with "The directory service is busy."
- **Cause:** Doing the rename and join in one call races the new computer object in AD.
- **Fix:** Restarted, then `Rename-Computer -DomainCredential`. For CPM01, PSM01 and DRVAULT01 I renamed first, restarted, then joined. No more errors.
- **Lesson:** Rename, restart, join. Two reboots beat one broken computer object.

### 4. The portal URL returned NXDOMAIN

- **Saw:** `DNS_PROBE_FINISHED_NXDOMAIN` for `pvwa01.meridian.lab`.
- **Cause:** Two problems. The rename-then-join fix in #3 left no A record for `pvwa01` in DNS. And the browser was running on the Azure host, which doesn't use the lab DNS at all.
- **Fix:** Added the A record on DC01, added a hosts entry on the host, and imported `Meridian-Lab-Root-CA` into the host's trusted roots. A stray trailing period in the URL also produced a 404 along the way.
- **Lesson:** Know which machine's resolver you're testing from.

### 5. The PVWA installer quietly swapped my certificate

- **Saw:** The portal sat on the CyberArk loading spinner forever, and the browser showed a trust error.
- **Diagnosed:** `netsh http show sslcert` showed port 443 bound to a self-signed `CN=PVWA01.meridian.lab`, not the Meridian cert I'd bound before install.
- **Cause:** The PVWA installer replaces the 443 binding with its own self-signed cert.
- **Fix:** Rebound the Meridian cert with `netsh http add sslcert ... appid={4dc3e181-e14b-4a21-b022-59fc669b0914}` and ran `iisreset`.
- **Lesson:** Bind the real cert after the installer, not before. Then check what the port is actually serving.

### 6. The CA refused the request with TEMPLATE_DENIED

- **Saw:** `Get-Certificate` from PowerShell Direct failed with `CERTSRV_E_TEMPLATE_DENIED`.
- **Cause:** A double hop. The remote session's credentials couldn't be passed on to the CA for the template permission check.
- **Fix:** Created the request locally on PVWA01 with `certreq -new` (with a SAN in the .inf), copied it through the host to DC01, submitted it there with `certreq -submit -attrib "CertificateTemplate:WebServer"`, copied the result back and ran `certreq -accept`. This flow is in [scripts/](scripts/).
- **Lesson:** When a remote session can't authenticate onward, move the file instead of the credentials.

### 7. My own filter grabbed the wrong certificate

- **Saw:** `netsh` returned "The parameter is incorrect."
- **Cause:** My mistake. The command I gave filtered certs by subject name, which matched the installer's self-signed cert too. That left the thumbprint variable empty.
- **Fix:** Filtered on `Issuer -like "*Meridian*"` instead.
- **Lesson:** Filter on the property that's actually unique.

### 8. PSM01's domain join hung for 20 minutes

- **Saw:** The join command sat with no output for 20 minutes.
- **Cause:** The VM rebooted into the Windows install DVD because the DVD was still first in the boot order, and the PowerShell Direct session waited on a VM that never came back.
- **Fix:** Ctrl+C, set the first boot device to the hard disk (`Set-VMFirmware -FirstBootDevice`), and joined again.
- **Lesson:** Fix the boot order right after installing Windows on a Gen 2 VM.

### 9. The DR installer wouldn't start while its own Vault was running

- **Saw:** "Setup has detected an active CyberArk Digital Vault on your computer. Please shut down CyberArk Digital Vault and click OK."
- **Diagnosed:** A remote `Stop-Service` broke the PowerShell Direct session. Task Manager then refused with "A stop control has been sent to a service that other running services are dependent on."
- **Cause:** The DR module needs the local Vault stopped, and PrivateArk Server has dependent services that Task Manager won't stop together.
- **Fix:** Left the setup prompt open, stopped PrivateArk Server from `services.msc` (which offers to stop the dependents too), then clicked OK.
- **Lesson:** On the DR Vault, stop the Vault service with services.msc before launching the DR installer. After install, the DR service keeps that Vault offline until failover.

---

## Findings

| ID | Finding | Risk | Status |
|---|---|---|---|
| F1 | The Vault presents a self-signed certificate (`ITATP044W`) | Components can't verify the Vault's identity by CA chain | Open. Replace with a Meridian CA cert in the Vault Operations Runbook |
| F2 | Operator keys sit on the Vault's C: drive | Anyone with disk access to the Vault server has the keys | Accepted lab exception. Production uses removable media or an HSM |
| F3 | Demo Operator keys from the kit are in use | Keys are not unique to this install | Accepted lab exception. Production generates its own keys |
| F4 | DR failover has not been tested | Recovery is proven for replication only, not for switchover | Open. Planned for the Vault Operations Runbook |
| F5 | PVWA LDAP auth is enabled but not configured | Only CyberArk-auth users can log in | Fixed in [Part 2](https://github.com/ZayLinux26/cyberark-safes-rbac-rest-onboarding) |
| F6 | The Azure host is reachable on RDP 3389 from the internet, from one IP | Exposure if that IP changes hands | Accepted for the lab. Production uses Bastion or a VPN |
| F7 | Everything runs on one host | One failure takes out primary and DR together | Accepted lab exception. DR shows the mechanism, not real site separation |
| F8 | PSMP (SSH proxy) and PTA are not in the kit | No SSH session brokering or threat analytics yet | Accepted. Tracked as stretch items |

---

## Design decisions

The full log is in [ARCHITECTURE.md](ARCHITECTURE.md).

| ID | Decision | Why | Rejected alternative |
|---|---|---|---|
| D1 | Nested Hyper-V on one Azure VM | Six servers for the cost of one, deallocated when idle | Six separate Azure VMs (cost, more NSG surface) |
| D2 (Revised) | E8s_v3 host | ESv5 quota was 0. Same vCPU and RAM, still supports nesting | Waiting on the quota ticket |
| D3 | Vault and DR Vault in a workgroup | Keeps domain compromise away from the Vault | Domain-joining the Vault |
| D4 | Internal switch with NAT | Lab reaches the internet, internet can't reach the lab | External switch (no public IPs per VM in Azure) |
| D5 | Enterprise Root CA for web certs | Real chain of trust, matches how enterprises issue certs | Self-signed certs |
| D6 (New) | Configure VMs with PowerShell Direct | Console paste failed over the Mac client. Works before networking is up | Typing in VMConnect |
| D7 (Revised) | Rename, restart, then join | One-step rename and join failed with "directory service busy" | `Add-Computer -NewName` |
| D8 (Revised) | Issue certs with certreq through DC01 | Remote `Get-Certificate` hit the double hop | CredSSP (widens credential exposure) |
| D9 (New) | Defer the failover test | It belongs with the break-glass and recovery procedures | Testing failover in Part 1 |

---

## Configuration reference

### Azure

| Setting | Value |
|---|---|
| VM | CALAB-HOST01, E8s_v3, Windows Server 2022 Datacenter Gen2 |
| Region / resource group | East US 2 / rg-cyberark-lab |
| Security type | Standard (chosen for nested virtualization) |
| Data disk | 512 GB Standard SSD, mounted V: ("LabVMs") |
| Auto-shutdown | 2:00 AM Central |
| NSG inbound | Priority 300 `Allow-RDP-MyIP-Only`, TCP 3389 from one /32 |

### Hyper-V and network

| Setting | Value |
|---|---|
| Switch | `LabNAT`, internal |
| NAT | NetNat `LabNAT`, 192.168.50.0/24 |
| Gateway | 192.168.50.1 (host vEthernet) |
| DNS for all guests | 192.168.50.10 |
| VM storage | V:\Hyper-V\VMs, V:\Hyper-V\VHDs |
| Guest settings | Gen 2, static memory, automatic checkpoints off, first boot device = hard disk |

### Active Directory and CA

| Setting | Value |
|---|---|
| Domain / NetBIOS | meridian.lab / MERIDIANLAB |
| DNS forwarders | 8.8.8.8, 1.1.1.1 |
| CA | Meridian-Lab-Root-CA, Enterprise Root, RSA 4096, SHA256, 5 years (expires 2031-11-27) |
| Template for web certs | WebServer |

### Vault (VAULT01) and DR Vault (DRVAULT01)

| Setting | Value |
|---|---|
| Version | 15.0.1 (build 15.0.1.89) |
| Install source | C:\CyberArk\Server |
| License folder | C:\CyberArk |
| Operator keys | C:\CyberArk\Keys\Operator (lab only, see F2) |
| Safes folder | C:\PrivateArk\Safes |
| Port | 1858 |
| Hardening | On |
| Remote Control Agent | Not installed on DRVAULT01 |
| Distributed Vaults | Off on DRVAULT01 |
| DR config | C:\Program Files (x86)\PrivateArk\PADR\Conf (Vault.ini `ADDRESS=192.168.50.20`) |
| DR log | C:\Program Files (x86)\PrivateArk\PADR\Logs\padr.log |
| DR user | Built-in `DR`, enabled on primary |

### PVWA (PVWA01)

| Setting | Value |
|---|---|
| URL | https://pvwa01.meridian.lab/PasswordVault |
| Certificate | Issued by Meridian-Lab-Root-CA, SAN pvwa01.meridian.lab, expires 2028-11-26 |
| SSL binding | 0.0.0.0:443, appid {4dc3e181-e14b-4a21-b022-59fc669b0914}, store MY |
| Authentication | CyberArk (default), LDAP enabled |
| Cred files | C:\CyberArk\Password Vault Web Access\CredFiles |
| Hardening | PVWA_Hardening.ps1, succeeded |

### CPM (CPM01)

| Setting | Value |
|---|---|
| Install type | No Policy Manager previously installed |
| Vault | 192.168.50.20:1858 |
| Hardening | CPM_In_Domain_Hardening.ps1 |

### PSM (PSM01)

| Setting | Value |
|---|---|
| Prereqs | RDS-RD-Server role, Execute-Stage.ps1 (VerifyDotNet, InstallRDS, DisableNLA) |
| API gateway | pvwa01.meridian.lab (HTTPS) |
| PKI / SAML | Off |
| Ticketing integration | Off (added in Part 3) |
| Hardening | On |

---

## Honest wall

**What this lab proves**

- I can install and register every core self-hosted CyberArk component in the documented order, with hardening on.
- I can issue and bind a CA certificate correctly, and catch it when an installer overrides it.
- DR replication works: the DR Vault logs on as `DR`, copies every Safe, and moves into ongoing metadata replication.

**What it doesn't prove**

- Failover. I haven't stopped the primary and watched the DR Vault take over, and I haven't failed back.
- Session recording. PSM is connected, but no target accounts or connection components are set up yet.
- Rotation. CPM is connected, but no platforms or accounts are onboarded yet.
- Site separation. Primary and DR share one host in one Azure region.

**What production would need**

- An HSM or removable media for keys, and keys generated for that install, not demo keys.
- Primary and DR in separate sites, with failover tested on a schedule.
- A CA-issued certificate on the Vault itself.
- Bastion or VPN access instead of a public RDP rule.
- Load-balanced PVWA and more than one CPM and PSM.
- SIEM forwarding of Vault audit logs.

---

## What I'd do next

1. **Done:** [Part 2](https://github.com/ZayLinux26/cyberark-safes-rbac-rest-onboarding): Safe design for Meridian, Vault RBAC, LDAP integration, bulk onboarding through the REST API, compliance reporting, Jira on CPM failure, and Entra SSO with MFA.
2. Vault Operations Runbook: health checks, backup and restore of a deleted Safe, break-glass, DR failover and failback, and the upgrade plan.
3. Replace the Vault's self-signed certificate (F1).
4. Resize the host to E8s_v5 once the quota ticket clears.

---

## Repo layout

```
.
├── README.md
├── ARCHITECTURE.md
├── LICENSE
├── .gitignore
├── docs/
│   └── lab-operations.md
├── scripts/
│   ├── 01-new-lab-vm.ps1
│   ├── 02-set-guest-network.ps1
│   ├── 03-rename-then-join.ps1
│   ├── 04-pvwa-cert-certreq.ps1
│   └── 05-check-dr-replication.ps1
└── screenshots/
    └── 22 PNG files, 01 to 21 plus 06a
```

Installers, `License.xml`, `Server.key`, `RecPrv.key`, cred files and passwords are never committed. The `.gitignore` blocks them.

---

## Screenshot index

| # | File | What it shows |
|---|---|---|
| 01 | [01-azure-host-vm-review.png](screenshots/01-azure-host-vm-review.png) | Azure host review: E8s_v3, Security type Standard |
| 02 | [02-nsg-rdp-locked-to-my-ip.png](screenshots/02-nsg-rdp-locked-to-my-ip.png) | NSG allows RDP from one IP only (IPs redacted) |
| 03 | [03-hyperv-labnat-switch.png](screenshots/03-hyperv-labnat-switch.png) | Hyper-V internal switch LabNAT |
| 04 | [04-ad-domain-meridian-lab.png](screenshots/04-ad-domain-meridian-lab.png) | meridian.lab domain on DC01 |
| 05 | [05-adcs-enterprise-root-ca.png](screenshots/05-adcs-enterprise-root-ca.png) | Meridian-Lab-Root-CA |
| 06 | [06-vault-install-complete.png](screenshots/06-vault-install-complete.png) | Vault install complete |
| 06a | [06a-vault-hardening-enabled.png](screenshots/06a-vault-hardening-enabled.png) | Vault hardening option on |
| 07 | [07-vault-server-running.png](screenshots/07-vault-server-running.png) | Server 15.0.1 (15.0.1.89) is up |
| 08 | [08-pvwa01-domain-joined.png](screenshots/08-pvwa01-domain-joined.png) | PVWA01 joined to meridian.lab |
| 09 | [09-pvwa-cert-from-meridian-ca.png](screenshots/09-pvwa-cert-from-meridian-ca.png) | PVWA cert issued by Meridian-Lab-Root-CA |
| 10 | [10-pvwa-vault-connection.png](screenshots/10-pvwa-vault-connection.png) | PVWA setup pointed at the Vault |
| 11 | [11-pvwa-login-page.png](screenshots/11-pvwa-login-page.png) | PVWA logon page over trusted HTTPS |
| 12 | [12-pvwa-first-login.png](screenshots/12-pvwa-first-login.png) | First logon as Administrator |
| 13 | [13-cpm01-domain-joined.png](screenshots/13-cpm01-domain-joined.png) | CPM01 joined to meridian.lab |
| 14 | [14-cpm-connected-system-health.png](screenshots/14-cpm-connected-system-health.png) | System Health: Vault, PVWA, CPM connected |
| 15 | [15-psm01-domain-joined.png](screenshots/15-psm01-domain-joined.png) | PSM01 joined to meridian.lab |
| 16 | [16-psm-hardening-enabled.png](screenshots/16-psm-hardening-enabled.png) | PSM hardening option on |
| 17 | [17-psm-connected-system-health.png](screenshots/17-psm-connected-system-health.png) | System Health: PSM connected |
| 18 | [18-drvault-hardening-enabled.png](screenshots/18-drvault-hardening-enabled.png) | DR Vault hardening option on |
| 19 | [19-privateark-client-primary-safes.png](screenshots/19-privateark-client-primary-safes.png) | PrivateArk Client on the primary Vault |
| 20 | [20-dr-primary-vault-connection.png](screenshots/20-dr-primary-vault-connection.png) | DR Vault.ini pointing at 192.168.50.20 |
| 21 | [21-dr-replication-success.png](screenshots/21-dr-replication-success.png) | padr.log: replication ended, ongoing metadata replication |

---

<div align="center">

## By the numbers

[![Servers](https://img.shields.io/badge/Servers_built-6-0A3D62?style=for-the-badge&logo=windows&logoColor=white)](#lab-environment)
[![Components](https://img.shields.io/badge/CyberArk_components-5-0A3D62?style=for-the-badge)](#results)
[![Hardened](https://img.shields.io/badge/Hardened-5_of_5-2DA44E?style=for-the-badge)](#results)
[![Broke](https://img.shields.io/badge/Things_that_broke-9-CF222E?style=for-the-badge)](#what-broke-and-how-i-fixed-it)
[![Screenshots](https://img.shields.io/badge/Screenshots-22-6E40C9?style=for-the-badge)](#screenshot-index)

## The Meridian PAM Program series

[![Part 1, you are here](https://img.shields.io/badge/Part_1-You_are_here-0078D4?style=for-the-badge)](#top)
 &#8594; 
[![Part 2](https://img.shields.io/badge/Part_2-Safes_RBAC_REST-30363D?style=for-the-badge)](https://github.com/ZayLinux26/cyberark-safes-rbac-rest-onboarding)
 &#8594; 
![Part 3](https://img.shields.io/badge/Part_3-CPM_PSM_Break--glass-30363D?style=for-the-badge)

<sub>Part 1 builds the platform. Part 2 puts Safes, accounts and controls on it. Part 3 extends rotation, sessions and break-glass.</sub>

## Let's talk identity

I'm Zay, and I build identity and privileged access systems end to end, then document them so someone else can run them. If you're working on PAM or IGA, I'd like to hear about it.

[![LinkedIn](https://img.shields.io/badge/Connect_on-LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/isaiah-herard)
[![GitHub](https://img.shields.io/badge/Follow_on-GitHub-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/ZayLinux26)
[![Email](https://img.shields.io/badge/Email-isaiahherard26%40gmail.com-EA4335?style=for-the-badge&logo=gmail&logoColor=white)](mailto:isaiahherard26@gmail.com)
[![Portfolio](https://img.shields.io/badge/Full-IAM_Portfolio-6E40C9?style=for-the-badge&logo=github&logoColor=white)](https://github.com/ZayLinux26/iam-analyst-portfolio)

[![Stars](https://img.shields.io/github/stars/ZayLinux26/cyberark-self-hosted-pam-install?style=for-the-badge&logo=github&label=Stars&color=F5C518)](https://github.com/ZayLinux26/cyberark-self-hosted-pam-install/stargazers)
[![Last commit](https://img.shields.io/github/last-commit/ZayLinux26/cyberark-self-hosted-pam-install?style=for-the-badge&logo=git&logoColor=white&label=Last_updated)](https://github.com/ZayLinux26/cyberark-self-hosted-pam-install/commits/main)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)](LICENSE)

<sub>Meridian is a fictional organization. All users and data in this lab are synthetic. CyberArk software was used under license and is not included in this repo.</sub>

[![Back to top](https://img.shields.io/badge/Back_to_top-555555?style=for-the-badge&logo=github&logoColor=white)](#top)

</div>
