<#
.SYNOPSIS
    Deploys the Foundry Networking test infrastructure to Azure.

.DESCRIPTION
    Creates a resource group and deploys all Bicep templates: VNet, Foundry
    resource + project, Azure Storage, Cosmos DB, AI Search, Key Vault,
    Private Endpoints, Private DNS Zones, Log Analytics, Azure Bastion, and
    a test VM. Optionally grants the current user VM login access.

.PARAMETER ResourceGroup
    Name of the Azure resource group. Default: foundrynetworking

.PARAMETER Location
    Azure region. Default: eastus2

.PARAMETER Prefix
    Naming prefix for all resources. Default: fndnet

.PARAMETER VmAdminPassword
    Password for the test VM local admin. Will prompt if not provided.

.PARAMETER DisablePublicAccess
    Disable public network access on all PaaS services. Default: true.

.PARAMETER SkipBastion
    Skip deploying Azure Bastion and the test VM.

.EXAMPLE
    .\infra_deploy.ps1
    .\infra_deploy.ps1 -ResourceGroup "my-rg" -Location "eastus" -SkipBastion
#>

[CmdletBinding()]
param(
    [string]$ResourceGroup = "foundrynetworking",
    [string]$Location = "eastus2",
    [string]$Prefix = "fndnet",
    [securestring]$VmAdminPassword,
    [bool]$DisablePublicAccess = $true,
    [switch]$SkipBastion
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ── Prompt for VM password only when deploying Bastion ──────────────────────────

$deployBastion = -not $SkipBastion
$vmPwd = ""

if ($deployBastion) {
    if ($null -eq $VmAdminPassword -or $VmAdminPassword.Length -eq 0) {
        $VmAdminPassword = Read-Host -Prompt "Enter VM admin password" -AsSecureString
    }
    $vmPwd = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto(
                 [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($VmAdminPassword))
}

# ── Discover current signed-in user ─────────────────────────────────────────────

Write-Host "Discovering current user from Azure CLI session..." -ForegroundColor Yellow
$userObjectId    = az ad signed-in-user show --query id -o tsv --only-show-errors
$userDisplayName = az ad signed-in-user show --query displayName -o tsv --only-show-errors
$userUpn         = az ad signed-in-user show --query userPrincipalName -o tsv --only-show-errors
Write-Host "      Signed-in user: $userDisplayName ($userUpn)" -ForegroundColor Green

# ── Banner ──────────────────────────────────────────────────────────────────────

Write-Host ""
Write-Host "╔══════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║  Foundry Networking Infrastructure Deployment    ║" -ForegroundColor Cyan
Write-Host "╠══════════════════════════════════════════════════╣" -ForegroundColor Cyan
Write-Host "║  Resource Group : $ResourceGroup" -ForegroundColor Cyan
Write-Host "║  Location       : $Location" -ForegroundColor Cyan
Write-Host "║  Prefix         : $Prefix" -ForegroundColor Cyan
Write-Host "║  Public Access  : $(if ($DisablePublicAccess) { 'Disabled' } else { 'Enabled' })" -ForegroundColor Cyan
Write-Host "║  Bastion + VM   : $(if ($deployBastion) { 'Yes' } else { 'Skipped' })" -ForegroundColor Cyan
Write-Host "╚══════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

# ── Resolve template path relative to this script ──────────────────────────────

$scriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Definition
$templateFile = Join-Path $scriptDir "infra" "main.bicep"

if (-not (Test-Path $templateFile)) {
    Write-Error "Bicep template not found at $templateFile"
    exit 1
}

# ── Register resource providers ─────────────────────────────────────────────────

$providers = @(
    "Microsoft.CognitiveServices",
    "Microsoft.Network",
    "Microsoft.Storage",
    "Microsoft.DocumentDB",
    "Microsoft.Search",
    "Microsoft.KeyVault",
    "Microsoft.OperationalInsights",
    "Microsoft.Insights",
    "Microsoft.Compute"
)

Write-Host "[1/5] Registering resource providers..." -ForegroundColor Yellow
foreach ($p in $providers) {
    az provider register --namespace $p --only-show-errors | Out-Null
}
Write-Host "      Providers registered (propagation may take a few minutes)." -ForegroundColor Green

# ── Create resource group ───────────────────────────────────────────────────────

Write-Host "[2/5] Creating resource group '$ResourceGroup'..." -ForegroundColor Yellow
az group create --name $ResourceGroup --location $Location --output none --only-show-errors
Write-Host "      Resource group ready." -ForegroundColor Green

# ── Deploy Bicep template ──────────────────────────────────────────────────────

Write-Host "[3/5] Deploying infrastructure (this will take several minutes)..." -ForegroundColor Yellow
Write-Host "      ⏳ Deploying VNet, Foundry, Storage, Cosmos DB, AI Search," -ForegroundColor DarkYellow
Write-Host "         Key Vault, Private Endpoints, DNS Zones, Bastion..." -ForegroundColor DarkYellow

$deployParams = @(
    "location=$Location",
    "prefix=$Prefix",
    "disablePublicAccess=$($DisablePublicAccess.ToString().ToLower())",
    "deployBastion=$($deployBastion.ToString().ToLower())"
)

if ($deployBastion) {
    $deployParams += "vmAdminPassword=$vmPwd"
} else {
    # Bicep requires the param even if Bastion is skipped; supply a dummy value
    $deployParams += "vmAdminPassword=NotUsed123!"
}

$deployResult = az deployment group create `
    --resource-group $ResourceGroup `
    --template-file $templateFile `
    --parameters @deployParams `
    --output json --only-show-errors

if ($LASTEXITCODE -ne 0) {
    Write-Error "Deployment failed. Check the Azure portal for details."
    exit 1
}

# ── Display outputs ─────────────────────────────────────────────────────────────

$outputs = ($deployResult | ConvertFrom-Json).properties.outputs

Write-Host ""
Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "║  Deployment Complete                                        ║" -ForegroundColor Green
Write-Host "╠══════════════════════════════════════════════════════════════╣" -ForegroundColor Green
Write-Host "║  Foundry Account  : $($outputs.foundryAccountName.value)" -ForegroundColor Green
Write-Host "║  Foundry Endpoint : $($outputs.foundryAccountEndpoint.value)" -ForegroundColor Green
Write-Host "║  Foundry Project  : $($outputs.foundryProjectName.value)" -ForegroundColor Green
Write-Host "║  Storage Account  : $($outputs.storageAccountName.value)" -ForegroundColor Green
Write-Host "║  Cosmos DB        : $($outputs.cosmosDbName.value)" -ForegroundColor Green
Write-Host "║  AI Search        : $($outputs.aiSearchName.value)" -ForegroundColor Green
Write-Host "║  Key Vault        : $($outputs.keyVaultName.value)" -ForegroundColor Green
Write-Host "║  VNet             : $($outputs.vnetId.value)" -ForegroundColor Green
Write-Host "║  Log Analytics    : $($outputs.logAnalyticsWorkspaceId.value)" -ForegroundColor Green
if ($deployBastion) {
    Write-Host "║  Test VM          : $($outputs.vmName.value)" -ForegroundColor Green
}
Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Green
Write-Host ""

# ── Configure VM access for current user ─────────────────────────────────────

if ($deployBastion) {
    Write-Host "[4/5] Configuring VM access for $userDisplayName..." -ForegroundColor Yellow

    $rgScope = "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$ResourceGroup"

    az role assignment create `
        --assignee $userObjectId `
        --role "Virtual Machine User Login" `
        --scope $rgScope `
        --output none --only-show-errors 2>$null

    Write-Host "      VM login access configured." -ForegroundColor Green
} else {
    Write-Host "[4/5] Skipping VM access configuration (Bastion not deployed)." -ForegroundColor Yellow
}

# ── Connection instructions ─────────────────────────────────────────────────────

Write-Host "[5/5] Done!" -ForegroundColor Yellow
Write-Host ""

if ($deployBastion) {
    Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Magenta
    Write-Host "║  How to connect to the Test VM                              ║" -ForegroundColor Magenta
    Write-Host "╠══════════════════════════════════════════════════════════════╣" -ForegroundColor Magenta
    Write-Host "║                                                              ║" -ForegroundColor Magenta
    Write-Host "║  1. Go to the Azure portal → Virtual Machines               ║" -ForegroundColor Magenta
    Write-Host "║  2. Select '$($outputs.vmName.value)'" -ForegroundColor Magenta
    Write-Host "║  3. Click 'Connect' → 'Bastion'                             ║" -ForegroundColor Magenta
    Write-Host "║  4. Sign in with your Entra ID credentials                  ║" -ForegroundColor Magenta
    Write-Host "║                                                              ║" -ForegroundColor Magenta
    Write-Host "║  From the VM, test DNS resolution and connectivity:          ║" -ForegroundColor Magenta
    Write-Host "║    Resolve-DnsName <foundry-endpoint>                        ║" -ForegroundColor Magenta
    Write-Host "║    Test-NetConnection <private-ip> -Port 443                 ║" -ForegroundColor Magenta
    Write-Host "║                                                              ║" -ForegroundColor Magenta
    Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Magenta
}

Write-Host ""

# Clean up plain-text password from memory
$vmPwd = $null
[System.GC]::Collect()
