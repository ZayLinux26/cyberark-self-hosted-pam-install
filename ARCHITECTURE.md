# Architecture: CyberArk Self-Hosted PAM Greenfield Install

This is the architecture record for Part 1 of the Meridian PAM Program series. The README has the story and the evidence. This file has the views, boundaries and the full decision log.

## Component view

```mermaid
flowchart LR
    subgraph Host["CALAB-HOST01 (Azure E8s_v3, nested Hyper-V)"]
        subgraph Net["LabNAT 192.168.50.0/24"]
            DC01["DC01 .10: AD DS, DNS, AD CS"]
            VAULT["VAULT01 .20: Primary Vault (workgroup)"]
            DR["DRVAULT01 .21: DR Vault (workgroup)"]
            PVWA["PVWA01 .30: PVWA"]
            CPM["CPM01 .31: CPM"]
            PSM["PSM01 .32: PSM"]
        end
    end
    PVWA -->|1858| VAULT
    CPM -->|1858| VAULT
    PSM -->|1858| VAULT
    PSM -->|HTTPS API| PVWA
    DR -->|1858 as DR| VAULT
```

## Sequence view: component registration

Each component installer follows the same pattern. It logs on to the Vault as Administrator once, creates its own Vault user, writes that user's credential file locally, and from then on connects with the credential file only.

```mermaid
sequenceDiagram
    participant Inst as Component installer
    participant Vault as Primary Vault
    Inst->>Vault: Logon as Administrator (one time, port 1858)
    Inst->>Vault: Create component user and Safes
    Vault-->>Inst: OK
    Inst->>Inst: Write cred file (CreateCredFile)
    Inst->>Vault: Reconnect as component user
    Note over Inst,Vault: Administrator password is not stored on the component
```

## Data flow: DR replication

```mermaid
flowchart LR
    P[(Primary Safes)] -->|DR user, 1858| S[DR service PADR]
    S -->|write| D[(DR Safes)]
    S -.->|metadata, ongoing| D
    D -.->|on failover only| V[DR Vault service starts]
```

## Trust boundaries

| Boundary | Direction | Protocol | What crosses |
|---|---|---|---|
| Internet to host | In | RDP 3389 | Admin session, one source IP |
| Host to lab | Both | Hyper-V internal + NAT | All lab traffic |
| Browser to PVWA | In | HTTPS 443 | Vault logon, session cookies |
| Components to Vault | In | 1858 | Component cred file logon, Safe data |
| PSM to PVWA | Out | HTTPS | API gateway calls |
| DR to primary | Out | 1858 | DR user logon, replicated data |
| Domain to Vault | None | None | Nothing (Vault is not domain-joined) |

## Ownership

| Object | Single writer |
|---|---|
| AD objects and DNS | DC01 |
| Certificates | Meridian-Lab-Root-CA |
| Safes, accounts, Vault users | Primary Vault |
| DR copy | DR service |
| Cred files | Each component installer |

## Failure modes

| Dependency down | Effect | Fails |
|---|---|---|
| Primary Vault | No retrieval, no sessions, no rotation | Closed |
| DR Vault | No recovery target, no user impact | Closed |
| DC01 | No new certs, no domain logon to component servers, CyberArk auth still works | Partial |
| PVWA | No portal, PSM API gateway down | Closed for users |
| CPM | Rotation and verification stop | Open (stale passwords) |
| Host | Everything | Closed |

Failover from primary to DR has not been tested (Finding F4).

## Decision log

| ID | Status | Decision | Why | Rejected |
|---|---|---|---|---|
| D1 | Original | Nested Hyper-V on one Azure VM, deallocated when idle | Cost. Six servers for one VM's price | Six Azure VMs |
| D2 | Revised | E8s_v3 instead of E8s_v5 | ESv5 quota was 0 in East US 2. Ticket filed for 8 | Waiting on quota |
| D3 | Original | Vault and DR Vault in a workgroup | CyberArk guidance. No domain path to the Vault | Domain-joined Vault |
| D4 | Original | Internal switch with NAT, 192.168.50.0/24 | Outbound only. Azure gives no public IP per nested VM | External switch |
| D5 | Original | Enterprise Root CA on DC01 for web certs | Real chain of trust | Self-signed |
| D6 | New | PowerShell Direct from the host for all guest config | Console paste failed. Works before guest networking | VMConnect typing |
| D7 | Revised | Rename, restart, then join | One-step rename and join failed: "directory service is busy" | Add-Computer -NewName |
| D8 | Revised | certreq on the guest, submit on DC01, accept on the guest | Remote Get-Certificate hit the double hop (TEMPLATE_DENIED) | CredSSP |
| D9 | New | Bind the PVWA cert after setup.exe, not before | The installer replaces the 443 binding with a self-signed cert | Binding before install |
| D10 | New | Set first boot device to the hard disk after Windows install | VM rebooted into the DVD and a join hung 20 minutes | Leaving default boot order |
| D11 | Original | Demo Operator keys on C: | Lab shortcut | HSM or removable media (production) |
| D12 | New | Defer the failover test to the Vault Operations Runbook | Belongs with break-glass and recovery procedures | Test in Part 1 |
