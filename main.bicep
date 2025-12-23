// ============================================================================
// Azure Infrastructure-as-Code for MNVS-EDRS POC Environment
// Deployment: Bicep template for serverless, zero-trust architecture
// ============================================================================

@description('The Azure region for all resources')
param location string = 'westus2'

@description('Client IP address for firewall rules')
param clientIp string

@description('Object ID of the user deploying the script (for RBAC)')
param deployerObjectId string

@description('Random suffix for Key Vault name to avoid soft-delete conflicts')
param kvRandomSuffix string = uniqueString(resourceGroup().id, deployment().name)

@description('SQL Server admin UPN (Entra ID)')
param sqlAdminUpn string = 'michael.nourani@prosearch.us'

@description('SQL Server admin Object ID (Entra ID)')
param sqlAdminObjectId string

@description('SQL Database min capacity (vCores)')
param sqlMinCapacity string = '0.5'

@description('SQL Database max capacity (vCores)')
param sqlMaxCapacity string = '2'

// ============================================================================
// 1. USER ASSIGNED MANAGED IDENTITY
// ============================================================================
resource managedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-mnvs-edrs-dev'
  location: location
}

// ============================================================================
// 2. KEY VAULT (Standard, RBAC-enabled)
// ============================================================================
resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'kv-mnvs-edrs-${kvRandomSuffix}'
  location: location
  properties: {
    sku: {
      family: 'A'
      name: 'standard'
    }
    tenantId: subscription().tenantId
    enableRbacAuthorization: true
    enableSoftDelete: false
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
      ipRules: [
        {
          value: clientIp
        }
      ]
    }
    publicNetworkAccess: 'Enabled'
  }
}

// ============================================================================
// 3. STORAGE ACCOUNT (StorageV2, Standard_LRS)
// ============================================================================
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'sa${uniqueString(resourceGroup().id)}'
  location: location
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
      ipRules: [
        {
          value: clientIp
          action: 'Allow'
        }
      ]
    }
  }
}

// ============================================================================
// 4. SQL SERVER (Entra ID Auth Only)
// ============================================================================
resource sqlServer 'Microsoft.Sql/servers@2023-05-01-preview' = {
  name: 'sql-mnvs-edrs-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    administrators: {
      administratorType: 'ActiveDirectory'
      principalType: 'User'
      login: sqlAdminUpn
      sid: sqlAdminObjectId
      tenantId: subscription().tenantId
      azureADOnlyAuthentication: true
    }
    publicNetworkAccess: 'Enabled'
  }
}

// SQL Server Firewall Rule - Allow Azure Services
resource sqlFirewallAzure 'Microsoft.Sql/servers/firewallRules@2023-05-01-preview' = {
  parent: sqlServer
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

// SQL Server Firewall Rule - Client IP
resource sqlFirewallClient 'Microsoft.Sql/servers/firewallRules@2023-05-01-preview' = {
  parent: sqlServer
  name: 'ClientIP'
  properties: {
    startIpAddress: clientIp
    endIpAddress: clientIp
  }
}

// ============================================================================
// 5. SQL DATABASE (Serverless, General Purpose)
// ============================================================================
resource sqlDatabase 'Microsoft.Sql/servers/databases@2023-05-01-preview' = {
  parent: sqlServer
  name: 'sqldb-mnvs-edrs-dev'
  location: location
  sku: {
    name: 'GP_S_Gen5'
    tier: 'GeneralPurpose'
    family: 'Gen5'
    capacity: int(sqlMaxCapacity)
  }
  properties: {
    collation: 'SQL_Latin1_General_CP1_CI_AS'
    maxSizeBytes: 2147483648 // 2GB
    catalogCollation: 'SQL_Latin1_General_CP1_CI_AS'
    zoneRedundant: false
    readScale: 'Disabled'
    autoPauseDelay: 15 // 15 minutes
    minCapacity: json(sqlMinCapacity)
  }
}

// ============================================================================
// 6. RBAC ROLE ASSIGNMENTS
// ============================================================================

// Key Vault Secrets User - Managed Identity
resource kvRoleAssignmentMI 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, managedIdentity.id, 'Key Vault Secrets User')
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6') // Key Vault Secrets User
    principalId: managedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Key Vault Secrets User - Deployer
resource kvRoleAssignmentDeployer 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(keyVault.id, deployerObjectId, 'Key Vault Secrets User')
  scope: keyVault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6') // Key Vault Secrets User
    principalId: deployerObjectId
    principalType: 'User'
  }
}

// Storage Blob Data Contributor - Managed Identity
resource storageRoleAssignmentMI 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, managedIdentity.id, 'Storage Blob Data Contributor')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe') // Storage Blob Data Contributor
    principalId: managedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Storage Blob Data Contributor - Deployer
resource storageRoleAssignmentDeployer 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, deployerObjectId, 'Storage Blob Data Contributor')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe') // Storage Blob Data Contributor
    principalId: deployerObjectId
    principalType: 'User'
  }
}

// ============================================================================
// OUTPUTS
// ============================================================================
output managedIdentityId string = managedIdentity.id
output managedIdentityClientId string = managedIdentity.properties.clientId
output managedIdentityPrincipalId string = managedIdentity.properties.principalId

output keyVaultName string = keyVault.name
output keyVaultUri string = keyVault.properties.vaultUri

output storageAccountName string = storageAccount.name
output storageAccountId string = storageAccount.id

output sqlServerName string = sqlServer.name
output sqlServerFqdn string = sqlServer.properties.fullyQualifiedDomainName
output sqlDatabaseName string = sqlDatabase.name
