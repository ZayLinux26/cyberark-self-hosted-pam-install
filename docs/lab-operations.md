# Lab operations

How the lab is started, stopped and checked. Each item is marked **Tested** (done during the build) or **Documented** (written down, not yet run).

## Start the lab (Tested)

1. Start CALAB-HOST01 in the Azure portal.
2. Check your public IP with `curl -4 https://ifconfig.me`. If it changed, update the NSG rule `Allow-RDP-MyIP-Only`.
3. RDP to the host. In an admin PowerShell:

```powershell
Start-VM DC01
# wait about a minute for AD and DNS
Start-VM VAULT01, DRVAULT01, PVWA01, CPM01, PSM01
$dcred = Get-Credential -UserName "MERIDIANLAB\Administrator"
```

4. Browse to https://pvwa01.meridian.lab/PasswordVault from the host and check System Health.

## Stop the lab (Tested)

```powershell
Stop-VM DRVAULT01, PSM01, CPM01, PVWA01, VAULT01 -Force
Stop-VM DC01 -Force
```

Then stop the host in Azure and wait for **Stopped (deallocated)**. Stopped from inside Windows still bills for compute.

## Check DR replication (Tested)

On DRVAULT01, open `C:\Program Files (x86)\PrivateArk\PADR\Logs\padr.log` and look for `PADR0010I Replicate cycle ended` with a recent timestamp. Or run `scripts/05-check-dr-replication.ps1` from the host.

## Checkpoints (names as planned; confirm with `Get-VMSnapshot -VMName *`)

| VM | Checkpoints |
|---|---|
| DC01 | DC01-baseline-ADDS-ADCS |
| VAULT01 | VAULT01-pre-vault-install, VAULT01-vault-installed-15.0.1 |
| PVWA01 | PVWA01-domain-joined, PVWA01-prereqs-cert-done, PVWA01-hardened-meridian-cert |
| CPM01 | CPM01-domain-joined, CPM01-prereqs-done, CPM01-installed-hardened |
| PSM01 | PSM01-domain-joined, PSM01-prereqs-done, PSM01-installed-hardened |
| DRVAULT01 | DRVAULT01-pre-vault-install, DRVAULT01-dr-replicating |

Note: restoring a Vault checkpoint without restoring its DR partner to a matching point breaks replication state. Restore them together.

## DR failover (Documented, not tested)

Covered in the Vault Operations Runbook (a later project in this series).
