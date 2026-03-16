@description('Key Vault name (globally unique)')
param name string

@description('Azure region')
param location string

@description('Tenant ID for the Key Vault')
param tenantId string = tenant().tenantId

@description('Disable public network access')
param disablePublicAccess bool = true

@description('Log Analytics workspace resource ID for diagnostics (empty to skip)')
param logAnalyticsWorkspaceId string = ''

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: name
  location: location
  properties: {
    tenantId: tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 7
    publicNetworkAccess: disablePublicAccess ? 'Disabled' : 'Enabled'
    networkAcls: disablePublicAccess ? {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
    } : null
  }
}

resource kvDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' =
  if (!empty(logAnalyticsWorkspaceId)) {
    name: '${name}-diagnostics'
    scope: keyVault
    properties: {
      workspaceId: logAnalyticsWorkspaceId
      logs: [
        { category: 'AuditEvent', enabled: true }
      ]
      metrics: [
        { category: 'AllMetrics', enabled: true }
      ]
    }
  }

output id string = keyVault.id
output name string = keyVault.name
output vaultUri string = keyVault.properties.vaultUri
