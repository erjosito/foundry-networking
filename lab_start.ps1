<#
.SYNOPSIS
    Starts the Foundry Networking lab resources.

.DESCRIPTION
    Starts the test VM and resumes any Microsoft Foundry capacities found in
    the resource group. Resources that are already running are skipped.

.PARAMETER ResourceGroup
    Name of the Azure resource group. Default: foundrynetworking

.PARAMETER Prefix
    Naming prefix used when deploying resources. Default: fndnet

.PARAMETER SkipVMs
    Skip starting the test VM.

.EXAMPLE
    .\lab_start.ps1
    .\lab_start.ps1 -SkipVMs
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
Write-Host '║  Foundry Networking Lab — START                             ║' -ForegroundColor Magenta
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Magenta
Write-Host "   Resource Group : $ResourceGroup"
Write-Host "   Prefix         : $Prefix"

# ── Step 1: Start Test VM ────────────────────────────────────────────────────

if (-not $SkipVMs) {
    Write-Step 'Starting test VMs...'

    $vms = az vm list --resource-group $ResourceGroup --query "[?starts_with(name, '$Prefix-vm')]" -o json 2>$null | ConvertFrom-Json
    if (-not $vms -or $vms.Count -eq 0) {
        Write-Skip 'No VMs found matching prefix.'
    } else {
        foreach ($vm in $vms) {
            $vmName = $vm.name
            $status = az vm get-instance-view --resource-group $ResourceGroup --name $vmName `
                --query "instanceView.statuses[?starts_with(code, 'PowerState/')].displayStatus" -o tsv 2>$null
            if ($status -match 'running') {
                Write-Skip "$vmName is already running."
            } else {
                Write-Host "   ⏳ Starting $vmName (was: $status)..." -ForegroundColor Gray
                az vm start --resource-group $ResourceGroup --name $vmName --no-wait 2>$null
                Write-Ok "$vmName start command sent (--no-wait)."
            }
        }
    }
} else {
    Write-Step 'Skipping VM start (--SkipVMs).'
}

# ── Done ─────────────────────────────────────────────────────────────────────

Write-Host ''
Write-Host '╔══════════════════════════════════════════════════════════════╗' -ForegroundColor Green
Write-Host '║  Lab started. Stop with .\lab_stop.ps1 to save costs.      ║' -ForegroundColor Green
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Green
Write-Host ''
