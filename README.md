# MNVS-EDRS Azure Infrastructure

Zero-Trust serverless POC environment with Identity-based access control.

## Overview

This Infrastructure-as-Code solution deploys a secure, low-cost Azure environment using:
- **Bicep** for declarative infrastructure
- **PowerShell/Bash** for deployment automation (cross-platform support)
- **Zero Trust** architecture (RBAC, no VPN/VNet gateways)
- **Serverless/Consumption** tiers for minimal cost

## Architecture

### Resources Deployed

| Resource | SKU/Tier | Purpose |
|----------|----------|---------|
| **Managed Identity** | User Assigned | Service principal for Azure Functions/Apps |
| **Key Vault** | Standard | Secrets management with RBAC |
| **Storage Account** | Standard_LRS | Blob storage with private access |
| **SQL Server** | Serverless (Gen5) | Entra ID auth only, auto-pause enabled |
| **SQL Database** | GP_S_Gen5 (0.5-2 vCore) | Serverless database with 15min auto-pause |

### Security Features

- **Network Isolation**: Default deny with client IP whitelisting
- **Identity-Based Access**: RBAC for Key Vault and Storage
- **No SQL Auth**: Entra ID authentication only
- **TLS Enforcement**: Minimum TLS 1.2 on all services
- **Soft-Delete Mitigation**: Random suffix on Key Vault name

### RBAC Assignments

Both the **Managed Identity** and **Deployer User** receive:
- Key Vault: `Key Vault Secrets User`
- Storage: `Storage Blob Data Contributor`

## Prerequisites

1. **Azure CLI** installed and authenticated
   ```bash
   az login
   az account set --subscription <subscription-id>
   ```

2. **Shell Environment** (choose one):
   - **macOS/Linux**: Bash 4.0+ with `jq` for formatted output
     ```bash
     brew install jq  # macOS
     ```
   - **Windows**: PowerShell Core 7.0+ or PowerShell 5.1+
     ```powershell
     $PSVersionTable.PSVersion
     ```

3. **Permissions Required**:
   - Resource Group creation (Contributor on subscription)
   - Role assignment permissions (Owner or User Access Administrator)
   - Ability to query Entra ID users

## Quick Start

### 1. Deploy Infrastructure

**macOS/Linux (Bash):**
```bash
# Default deployment
./deploy.sh

# Custom resource group and location
./deploy.sh --resource-group my-rg --location eastus

# Custom SQL admin
./deploy.sh --sql-admin admin@company.com

# Environment variables
RESOURCE_GROUP=my-rg LOCATION=eastus ./deploy.sh
```

**Windows (PowerShell):**
```powershell
# Default deployment
./deploy.ps1

# Custom resource group and location
./deploy.ps1 -ResourceGroupName "my-rg" -Location "eastus"

# Custom SQL admin
./deploy.ps1 -SqlAdminUpn "admin@company.com"
```

The script will:
1. ✅ Verify Azure CLI and login status
2. 🌐 Auto-detect your public IP address
3. 👤 Retrieve your Entra Object ID
4. 👤 Retrieve SQL admin's Object ID
5. 📦 Create resource group if needed
6. 🚀 Deploy all infrastructure via Bicep
7. 📋 Display deployment outputs

### 2. Verify Deployment

```bash
# Check resource group
az group show --name mnvs-edrs-rg

# List all resources
az resource list --resource-group mnvs-edrs-rg --output table

# Test Key Vault access
az keyvault secret set --vault-name <kv-name> --name test-secret --value "hello"
az keyvault secret show --vault-name <kv-name> --name test-secret
```

### 3. Destroy Infrastructure

**macOS/Linux (Bash):**
```bash
# With confirmation prompt
./destroy.sh

# Force delete without confirmation
./destroy.sh --force

# Custom resource group
./destroy.sh -r my-rg --force
```

**Windows (PowerShell):**
```powershell
# With confirmation prompt
./destroy.ps1

# Force delete without confirmation
./destroy.ps1 -Force

# Custom resource group
./destroy.ps1 -ResourceGroupName "my-rg" -Force
```

## File Structure

```
azinfra-mnvs-edrs/
├── main.bicep          # Bicep template (all resources)
├── deploy.ps1          # PowerShell deployment script (Windows)
├── deploy.sh           # Bash deployment script (macOS/Linux)
├── destroy.ps1         # PowerShell teardown script (Windows)
├── destroy.sh          # Bash teardown script (macOS/Linux)
├── create_prompt.md    # Original requirements
└── README.md           # This file
```

## Configuration Parameters

### Deployment Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ResourceGroupName` | `mnvs-edrs-rg` | Target resource group |
| `Location` | `westus2` | Azure region |
| `SqlAdminUpn` | `michael.nourani@prosearch.us` | SQL admin UPN |

### SQL Database Configuration

- **Min Capacity**: 0.5 vCores (lowest cost)
- **Max Capacity**: 2 vCores (balanced performance)
- **Auto-Pause**: 15 minutes of inactivity
- **Max Size**: 2 GB

### Network Access

- **Client IP**: Auto-detected and whitelisted
- **Azure Services**: Allowed for internal communication
- **Default Action**: Deny all other traffic

## Cost Optimization

This POC is designed for minimal cost:

| Service | Pricing Model | Estimated Cost |
|---------|---------------|----------------|
| Managed Identity | Free | $0 |
| Key Vault | Pay-per-operation | ~$1-5/month |
| Storage Account | Pay-per-GB | ~$1-10/month |
| SQL Database | Serverless + auto-pause | ~$5-20/month |

**Total Estimated**: $7-35/month (varies by usage)

### Cost Reduction Tips

1. SQL Database auto-pauses after 15 minutes of inactivity
2. Storage uses locally-redundant (LRS) for lowest cost
3. Key Vault uses Standard tier (not Premium)
4. No VPN Gateway or other network infrastructure
5. Delete the resource group when not in use

## Troubleshooting

### Key Vault Soft-Delete Conflict

If you see: `A vault with the same name already exists in soft-deleted state`

**Solution**: The script automatically adds a random suffix to avoid this.

Alternatively, purge manually:
```powershell
az keyvault purge --name <vault-name>
```

### SQL Admin Not Found

If deployment fails with user not found error:

1. Verify the UPN exists in Entra ID:
   ```powershell
   az ad user show --id "michael.nourani@prosearch.us"
   ```

2. Update the SQL admin parameter:
   ```powershell
   ./deploy.ps1 -SqlAdminUpn "correct-upn@domain.com"
   ```

### Permission Errors

If RBAC assignments fail:

- Ensure you have `Owner` or `User Access Administrator` role
- Role assignments may take 5-10 minutes to propagate
- Try rerunning the deployment (Bicep is idempotent)

### IP Address Detection Fails

If public IP detection fails:

- Check internet connectivity
- Manually specify IP in Bicep:
  ```powershell
  # Edit main.bicep parameter default value
  param clientIp string = 'YOUR.IP.ADDRESS.HERE'
  ```

## Advanced Usage

### Update Network Rules

Add additional client IPs:
```powershell
# Key Vault
az keyvault network-rule add --name <kv-name> --ip-address <new-ip>

# Storage Account
az storage account network-rule add --account-name <sa-name> --ip-address <new-ip>

# SQL Server
az sql server firewall-rule create --server <server-name> --name "Office" --start-ip-address <ip> --end-ip-address <ip>
```

### Connect to SQL Database

Using Azure Data Studio or SSMS with **Entra ID authentication**:

```
Server: <server-name>.database.windows.net
Database: sqldb-mnvs-edrs-dev
Authentication: Azure Active Directory - Universal with MFA
Username: michael.nourani@prosearch.us
```

### Use Managed Identity in Azure Functions

```csharp
// Example: Using managed identity to access Key Vault
var credential = new DefaultAzureCredential();
var client = new SecretClient(new Uri("<keyvault-uri>"), credential);
var secret = await client.GetSecretAsync("test-secret");
```

## Security Best Practices

1. **Rotate Secrets Regularly**: Use Key Vault secret rotation
2. **Monitor Access**: Enable Azure Monitor and Log Analytics
3. **Principle of Least Privilege**: Only assign required roles
4. **Network Restrictions**: Keep IP whitelist minimal
5. **Regular Audits**: Review RBAC assignments periodically

## Maintenance

### Update SQL Admin

```powershell
az sql server ad-admin create \
  --resource-group mnvs-edrs-rg \
  --server-name <server-name> \
  --display-name "New Admin" \
  --object-id <object-id>
```

### Update Firewall Rules

```bash
# Update your IP if changed (both scripts auto-detect current IP)
./deploy.sh   # Bash
./deploy.ps1  # PowerShell
```

### Scale SQL Database

```powershell
# Increase max capacity to 4 vCores
az sql db update \
  --resource-group mnvs-edrs-rg \
  --server <server-name> \
  --name sqldb-mnvs-edrs-dev \
  --max-size 5GB \
  --capacity 4
```

## Support

For issues or questions:
1. Check the troubleshooting section above
2. Review Azure deployment logs: `az deployment group list --resource-group mnvs-edrs-rg`
3. Examine Bicep template validation: `az deployment group validate`

## License

Internal use only - ProSearch POC environment
