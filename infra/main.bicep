// ╔══════════════════════════════════════════════════════════════════════════════╗
// ║  Foundry Networking Test Infrastructure                                    ║
// ║  Deploys a VNet with Bastion, Foundry resource + project, Azure Storage,   ║
// ║  Cosmos DB, AI Search, Key Vault, Private Endpoints, Private DNS Zones,    ║
// ║  and full monitoring.                                                      ║
// ╚══════════════════════════════════════════════════════════════════════════════╝

targetScope = 'resourceGroup'

// ── Parameters ─────────────────────────────────────────────────────────────────

@description('Azure region for all resources')
param location string = 'eastus2'

@description('Resource name prefix')
param prefix string = 'fndnet'

@description('Password for the test VM local admin')
@secure()
param vmAdminPassword string

@description('Disable public network access on all PaaS services')
param disablePublicAccess bool = true

@description('Deploy Azure Bastion and a test VM for connectivity validation')
param deployBastion bool = true

// ── Variables ──────────────────────────────────────────────────────────────────

var uniqueSuffix = uniqueString(resourceGroup().id)
var storageName = take(toLower('${prefix}stg${uniqueSuffix}'), 24)
var cosmosName = toLower('${prefix}-cosmos-${uniqueSuffix}')
var searchName = toLower('${prefix}-search-${uniqueSuffix}')
var kvName = toLower('${prefix}-kv-${uniqueSuffix}')
var foundryName = toLower('${prefix}-foundry-${uniqueSuffix}')

// ── Monitoring ─────────────────────────────────────────────────────────────────

module logAnalytics 'modules/log-analytics.bicep' = {
  name: 'logAnalytics'
  params: {
    name: '${prefix}-log'
    location: location
  }
}

// ── Networking ─────────────────────────────────────────────────────────────────

module vnet 'modules/vnet.bicep' = {
  name: 'vnet'
  params: {
    name: '${prefix}-vnet'
    location: location
    addressPrefix: '10.0.0.0/16'
    agentSubnetPrefix: '10.0.1.0/27'
    peSubnetPrefix: '10.0.2.0/24'
    bastionSubnetPrefix: deployBastion ? '10.0.3.0/26' : ''
    deployNatGateway: true
  }
}

// ── Data Services ──────────────────────────────────────────────────────────────

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    name: storageName
    location: location
    disablePublicAccess: disablePublicAccess
    logAnalyticsWorkspaceId: logAnalytics.outputs.id
  }
}

module cosmosDb 'modules/cosmosdb.bicep' = {
  name: 'cosmosDb'
  params: {
    accountName: cosmosName
    location: location
    disablePublicAccess: disablePublicAccess
    logAnalyticsWorkspaceId: logAnalytics.outputs.id
  }
}

module aiSearch 'modules/ai-search.bicep' = {
  name: 'aiSearch'
  params: {
    name: searchName
    location: location
    disablePublicAccess: disablePublicAccess
    logAnalyticsWorkspaceId: logAnalytics.outputs.id
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyVault'
  params: {
    name: kvName
    location: location
    disablePublicAccess: disablePublicAccess
    logAnalyticsWorkspaceId: logAnalytics.outputs.id
  }
}

// ── Foundry Resource ───────────────────────────────────────────────────────────

module foundry 'modules/foundry.bicep' = {
  name: 'foundry'
  params: {
    accountName: foundryName
    location: location
    projectName: '${prefix}-project'
    publicNetworkAccess: disablePublicAccess ? 'Disabled' : 'Enabled'
    logAnalyticsWorkspaceId: logAnalytics.outputs.id
  }
}

// ── Private DNS Zones ──────────────────────────────────────────────────────────

module dnsFoundry 'modules/private-dns-zone.bicep' = {
  name: 'dnsFoundry'
  params: {
    zoneName: 'privatelink.cognitiveservices.azure.com'
    vnetIds: [vnet.outputs.id]
    linkPrefix: '${prefix}-foundry'
  }
}

module dnsBlob 'modules/private-dns-zone.bicep' = {
  name: 'dnsBlob'
  params: {
    zoneName: 'privatelink.blob.${environment().suffixes.storage}'
    vnetIds: [vnet.outputs.id]
    linkPrefix: '${prefix}-blob'
  }
}

module dnsCosmos 'modules/private-dns-zone.bicep' = {
  name: 'dnsCosmos'
  params: {
    zoneName: 'privatelink.documents.azure.com'
    vnetIds: [vnet.outputs.id]
    linkPrefix: '${prefix}-cosmos'
  }
}

module dnsSearch 'modules/private-dns-zone.bicep' = {
  name: 'dnsSearch'
  params: {
    zoneName: 'privatelink.search.windows.net'
    vnetIds: [vnet.outputs.id]
    linkPrefix: '${prefix}-search'
  }
}

module dnsKeyVault 'modules/private-dns-zone.bicep' = {
  name: 'dnsKeyVault'
  params: {
    zoneName: 'privatelink.vaultcore.azure.net'
    vnetIds: [vnet.outputs.id]
    linkPrefix: '${prefix}-kv'
  }
}

// ── Private Endpoints ──────────────────────────────────────────────────────────

module peFoundry 'modules/private-endpoint.bicep' = {
  name: 'peFoundry'
  params: {
    name: '${prefix}-pe-foundry'
    location: location
    subnetId: vnet.outputs.peSubnetId
    privateLinkServiceId: foundry.outputs.accountId
    groupIds: ['account']
    privateDnsZoneId: dnsFoundry.outputs.id
  }
}

module peStorage 'modules/private-endpoint.bicep' = {
  name: 'peStorage'
  params: {
    name: '${prefix}-pe-blob'
    location: location
    subnetId: vnet.outputs.peSubnetId
    privateLinkServiceId: storage.outputs.id
    groupIds: ['blob']
    privateDnsZoneId: dnsBlob.outputs.id
  }
}

module peCosmos 'modules/private-endpoint.bicep' = {
  name: 'peCosmos'
  params: {
    name: '${prefix}-pe-cosmos'
    location: location
    subnetId: vnet.outputs.peSubnetId
    privateLinkServiceId: cosmosDb.outputs.id
    groupIds: ['Sql']
    privateDnsZoneId: dnsCosmos.outputs.id
  }
}

module peSearch 'modules/private-endpoint.bicep' = {
  name: 'peSearch'
  params: {
    name: '${prefix}-pe-search'
    location: location
    subnetId: vnet.outputs.peSubnetId
    privateLinkServiceId: aiSearch.outputs.id
    groupIds: ['searchService']
    privateDnsZoneId: dnsSearch.outputs.id
  }
}

module peKeyVault 'modules/private-endpoint.bicep' = {
  name: 'peKeyVault'
  params: {
    name: '${prefix}-pe-kv'
    location: location
    subnetId: vnet.outputs.peSubnetId
    privateLinkServiceId: keyVault.outputs.id
    groupIds: ['vault']
    privateDnsZoneId: dnsKeyVault.outputs.id
  }
}

// ── Bastion + Test VM ──────────────────────────────────────────────────────────

module bastion 'modules/bastion.bicep' = if (deployBastion) {
  name: 'bastion'
  params: {
    bastionName: '${prefix}-bastion'
    vmName: '${prefix}-vm'
    location: location
    bastionSubnetId: vnet.outputs.bastionSubnetId
    vmSubnetId: vnet.outputs.peSubnetId
    adminPassword: vmAdminPassword
  }
}

// ── RBAC: Grant Foundry managed identity access to dependent services ────────

// Azure AI Enterprise Network Connection Approver on Storage
resource foundryStorageRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, foundryName, 'storage-nca')
  scope: resourceGroup()
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      'b556d68e-0be0-4f35-a333-ad7ee1ce17d4' // Azure AI Enterprise Network Connection Approver
    )
    principalId: foundry.outputs.principalId
    principalType: 'ServicePrincipal'
  }
}

// Storage Blob Data Contributor for Foundry managed identity
resource foundryBlobRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, foundryName, 'blob-contributor')
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      'ba92f5b4-2d11-453d-a403-e96b0029c9fe' // Storage Blob Data Contributor
    )
    principalId: foundry.outputs.principalId
    principalType: 'ServicePrincipal'
  }
}

// ── Outputs ────────────────────────────────────────────────────────────────────

output logAnalyticsWorkspaceId string = logAnalytics.outputs.id
output vnetId string = vnet.outputs.id
output agentSubnetId string = vnet.outputs.agentSubnetId
output peSubnetId string = vnet.outputs.peSubnetId
output foundryAccountName string = foundry.outputs.accountName
output foundryAccountEndpoint string = foundry.outputs.accountEndpoint
output foundryProjectName string = foundry.outputs.projectName
output storageAccountName string = storage.outputs.name
output cosmosDbName string = cosmosDb.outputs.name
output cosmosDbEndpoint string = cosmosDb.outputs.documentEndpoint
output aiSearchName string = aiSearch.outputs.name
output keyVaultName string = keyVault.outputs.name
output keyVaultUri string = keyVault.outputs.vaultUri
output vmName string = deployBastion ? bastion.outputs.vmName : 'N/A'
