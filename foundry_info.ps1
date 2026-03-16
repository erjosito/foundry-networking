<#
.SYNOPSIS
    Displays status information about the Foundry Networking lab resources.

.DESCRIPTION
    Queries the Foundry resource, networking configuration, private endpoints,
    and dependent services to display current status and connectivity details.

.PARAMETER ResourceGroup
    Name of the Azure resource group. Default: foundrynetworking

.PARAMETER Prefix
    Naming prefix used when deploying resources. Default: fndnet

.EXAMPLE
    .\foundry_info.ps1
    .\foundry_info.ps1 -ResourceGroup "my-rg"
#>

param(
    [string]$ResourceGroup = 'foundrynetworking',
    [string]$Prefix = 'fndnet'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Section { param([string]$Title) Write-Host "`n═══ $Title ═══" -ForegroundColor Cyan }

Write-Host ''
Write-Host '╔══════════════════════════════════════════════════════════════╗' -ForegroundColor Cyan
Write-Host '║  Foundry Networking Lab — STATUS                            ║' -ForegroundColor Cyan
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Cyan
Write-Host "   Resource Group : $ResourceGroup"
Write-Host "   Prefix         : $Prefix"

# ── Foundry Resource ─────────────────────────────────────────────────────────

Write-Section "Foundry Resource"

$foundryAccounts = az cognitiveservices account list `
    --resource-group $ResourceGroup `
    --query "[?starts_with(name, '$Prefix')]" `
    -o json --only-show-errors 2>$null | ConvertFrom-Json

if ($foundryAccounts -and $foundryAccounts.Count -gt 0) {
    foreach ($acct in $foundryAccounts) {
        Write-Host "   Name     : $($acct.name)" -ForegroundColor Green
        Write-Host "   Endpoint : $($acct.properties.endpoint)" -ForegroundColor Green
        Write-Host "   PNA      : $($acct.properties.publicNetworkAccess)" -ForegroundColor Green
        Write-Host "   State    : $($acct.properties.provisioningState)" -ForegroundColor Green
    }
} else {
    Write-Host "   No Foundry resources found." -ForegroundColor Yellow
}

# ── Private Endpoints ────────────────────────────────────────────────────────

Write-Section "Private Endpoints"

$privateEndpoints = az network private-endpoint list `
    --resource-group $ResourceGroup `
    --query "[?starts_with(name, '$Prefix')].[name, properties.privateLinkServiceConnections[0].properties.privateLinkServiceConnectionState.status, properties.privateLinkServiceConnections[0].properties.groupIds[0]]" `
    -o table --only-show-errors 2>$null

if ($privateEndpoints) {
    Write-Host $privateEndpoints
} else {
    Write-Host "   No private endpoints found." -ForegroundColor Yellow
}

# ── Private DNS Zones ────────────────────────────────────────────────────────

Write-Section "Private DNS Zones"

$dnsZones = az network private-dns zone list `
    --resource-group $ResourceGroup `
    --query "[].{Name:name, Records:numberOfRecordSets}" `
    -o table --only-show-errors 2>$null

if ($dnsZones) {
    Write-Host $dnsZones
} else {
    Write-Host "   No private DNS zones found." -ForegroundColor Yellow
}

# ── VMs ──────────────────────────────────────────────────────────────────────

Write-Section "Virtual Machines"

$vms = az vm list --resource-group $ResourceGroup `
    --query "[?starts_with(name, '$Prefix')]" -o json --only-show-errors 2>$null | ConvertFrom-Json

if ($vms -and $vms.Count -gt 0) {
    foreach ($vm in $vms) {
        $vmName = $vm.name
        $status = az vm get-instance-view --resource-group $ResourceGroup --name $vmName `
            --query "instanceView.statuses[?starts_with(code, 'PowerState/')].displayStatus" -o tsv --only-show-errors 2>$null
        Write-Host "   $vmName : $status" -ForegroundColor $(if ($status -match 'running') { 'Green' } else { 'Yellow' })
    }
} else {
    Write-Host "   No VMs found." -ForegroundColor Yellow
}

# ── Summary ──────────────────────────────────────────────────────────────────

Write-Host ''
Write-Host '══════════════════════════════════════════════════════════════' -ForegroundColor Cyan
Write-Host ''
