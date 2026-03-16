@description('Cosmos DB account name (globally unique)')
param accountName string

@description('Azure region')
param location string

@description('Database name')
param databaseName string = 'foundry-db'

@description('Disable public network access')
param disablePublicAccess bool = true

@description('Log Analytics workspace resource ID for diagnostics (empty to skip)')
param logAnalyticsWorkspaceId string = ''

resource cosmosAccount 'Microsoft.DocumentDB/databaseAccounts@2024-05-15' = {
  name: accountName
  location: location
  kind: 'GlobalDocumentDB'
  properties: {
    databaseAccountOfferType: 'Standard'
    locations: [
      {
        locationName: location
        failoverPriority: 0
        isZoneRedundant: false
      }
    ]
    consistencyPolicy: {
      defaultConsistencyLevel: 'Session'
    }
    publicNetworkAccess: disablePublicAccess ? 'Disabled' : 'Enabled'
    minimalTlsVersion: 'Tls12'
    disableLocalAuth: false
  }
}

resource database 'Microsoft.DocumentDB/databaseAccounts/sqlDatabases@2024-05-15' = {
  parent: cosmosAccount
  name: databaseName
  properties: {
    resource: {
      id: databaseName
    }
  }
}

resource cosmosDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' =
  if (!empty(logAnalyticsWorkspaceId)) {
    name: '${accountName}-diagnostics'
    scope: cosmosAccount
    properties: {
      workspaceId: logAnalyticsWorkspaceId
      logs: [
        { category: 'DataPlaneRequests', enabled: true }
        { category: 'QueryRuntimeStatistics', enabled: true }
      ]
      metrics: [
        { category: 'Requests', enabled: true }
      ]
    }
  }

output id string = cosmosAccount.id
output name string = cosmosAccount.name
output documentEndpoint string = cosmosAccount.properties.documentEndpoint
