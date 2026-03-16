<#
.SYNOPSIS
    Stops and deallocates the Foundry Networking lab to save costs.

.DESCRIPTION
    Deallocates the test VM to stop compute billing. Resources that are
    already stopped are skipped.

.PARAMETER ResourceGroup
    Name of the Azure resource group. Default: foundrynetworking

.PARAMETER Prefix
    Naming prefix used when deploying resources. Default: fndnet

.PARAMETER SkipVMs
    Skip deallocating the test VM.

.EXAMPLE
    .\lab_stop.ps1
#>

param(
    [string]$ResourceGroup = 'foundrynetworking',
    [string]$Prefix = 'fndnet',
    [switch]$SkipVMs
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step { param([string]$Msg) Write-Host "`n🔹 $Msg" -ForegroundColor Cyan }
function Write-Ok   { param([string]$Msg) Write-Host "   ✅ $Msg" -ForegroundColor Green }
function Write-Skip { param([string]$Msg) Write-Host "   ⏭️  $Msg" -ForegroundColor Yellow }

Write-Host ''
Write-Host '╔══════════════════════════════════════════════════════════════╗' -ForegroundColor Magenta
Write-Host '║  Foundry Networking Lab — STOP                              ║' -ForegroundColor Magenta
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Magenta
Write-Host "   Resource Group : $ResourceGroup"
Write-Host "   Prefix         : $Prefix"

# ── Step 1: Deallocate Test VM ───────────────────────────────────────────────

if (-not $SkipVMs) {
    Write-Step 'Deallocating test VMs...'

    $vms = az vm list --resource-group $ResourceGroup --query "[?starts_with(name, '$Prefix-vm')]" -o json 2>$null | ConvertFrom-Json
    if (-not $vms -or $vms.Count -eq 0) {
        Write-Skip 'No VMs found matching prefix.'
    } else {
        foreach ($vm in $vms) {
            $vmName = $vm.name
            $status = az vm get-instance-view --resource-group $ResourceGroup --name $vmName `
                --query "instanceView.statuses[?starts_with(code, 'PowerState/')].displayStatus" -o tsv 2>$null
            if ($status -match 'deallocated') {
                Write-Skip "$vmName is already deallocated."
            } else {
                Write-Host "   ⏳ Deallocating $vmName (was: $status)..." -ForegroundColor Gray
                az vm deallocate --resource-group $ResourceGroup --name $vmName --no-wait 2>$null
                Write-Ok "$vmName deallocate command sent (--no-wait)."
            }
        }
    }
} else {
    Write-Step 'Skipping VM deallocation (--SkipVMs).'
}

# ── Done ─────────────────────────────────────────────────────────────────────

Write-Host ''
Write-Host '╔══════════════════════════════════════════════════════════════╗' -ForegroundColor Green
Write-Host '║  Lab stopped. Re-start with .\lab_start.ps1                ║' -ForegroundColor Green
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Green
Write-Host ''
