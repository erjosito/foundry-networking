<#
.SYNOPSIS
    Retrieves diagnostic logs from the Foundry Networking lab.

.DESCRIPTION
    Queries Log Analytics for recent diagnostic events from the Foundry
    resource, private endpoints, and dependent services.

.PARAMETER ResourceGroup
    Name of the Azure resource group. Default: foundrynetworking

.PARAMETER Prefix
    Naming prefix used when deploying resources. Default: fndnet

.PARAMETER Hours
    Number of hours to look back for log entries. Default: 24.

.EXAMPLE
    .\get_logs.ps1
    .\get_logs.ps1 -Hours 1
#>

param(
    [string]$ResourceGroup = 'foundrynetworking',
    [string]$Prefix = 'fndnet',
    [int]$Hours = 24
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Host ''
Write-Host '╔══════════════════════════════════════════════════════════════╗' -ForegroundColor Cyan
Write-Host '║  Foundry Networking Lab — LOGS                              ║' -ForegroundColor Cyan
Write-Host '╚══════════════════════════════════════════════════════════════╝' -ForegroundColor Cyan
Write-Host "   Resource Group : $ResourceGroup"
Write-Host "   Lookback       : $Hours hour(s)"
Write-Host ''

# ── Find Log Analytics workspace ────────────────────────────────────────────

$workspace = az monitor log-analytics workspace list `
    --resource-group $ResourceGroup `
    --query "[?starts_with(name, '$Prefix')].{name:name, customerId:customerId}" `
    -o json --only-show-errors 2>$null | ConvertFrom-Json

if (-not $workspace -or $workspace.Count -eq 0) {
    Write-Host "No Log Analytics workspace found in $ResourceGroup." -ForegroundColor Red
    exit 1
}

$wsName = $workspace[0].name
$wsId   = $workspace[0].customerId
Write-Host "   Workspace: $wsName ($wsId)" -ForegroundColor Green
Write-Host ''

# ── Query: Foundry audit events ─────────────────────────────────────────────

Write-Host "═══ Foundry Audit Events (last $Hours h) ═══" -ForegroundColor Cyan

$query = "AzureDiagnostics | where TimeGenerated > ago(${Hours}h) | where ResourceProvider == 'MICROSOFT.COGNITIVESERVICES' | project TimeGenerated, OperationName, ResultType, CallerIPAddress, Resource | order by TimeGenerated desc | take 20"

az monitor log-analytics query `
    --workspace $wsId `
    --analytics-query $query `
    --output table --only-show-errors 2>$null

Write-Host ''

# ── Query: Private endpoint connection events ───────────────────────────────

Write-Host "═══ Network/PE Events (last $Hours h) ═══" -ForegroundColor Cyan

$query2 = "AzureDiagnostics | where TimeGenerated > ago(${Hours}h) | where ResourceProvider == 'MICROSOFT.NETWORK' | project TimeGenerated, OperationName, ResultType, Resource | order by TimeGenerated desc | take 20"

az monitor log-analytics query `
    --workspace $wsId `
    --analytics-query $query2 `
    --output table --only-show-errors 2>$null

Write-Host ''

# ── Query: Storage access attempts ──────────────────────────────────────────

Write-Host "═══ Storage Access Attempts (last $Hours h) ═══" -ForegroundColor Cyan

$query3 = "StorageBlobLogs | where TimeGenerated > ago(${Hours}h) | project TimeGenerated, OperationName, StatusCode, CallerIpAddress, Uri | order by TimeGenerated desc | take 20"

az monitor log-analytics query `
    --workspace $wsId `
    --analytics-query $query3 `
    --output table --only-show-errors 2>$null

Write-Host ''
Write-Host '══════════════════════════════════════════════════════════════' -ForegroundColor Cyan
Write-Host ''
