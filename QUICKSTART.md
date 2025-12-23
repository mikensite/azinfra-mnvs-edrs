# Quick Start Guide - macOS

Perfect for your macOS work machine!

## Prerequisites Check

```bash
# 1. Check Azure CLI
az --version

# 2. Login to Azure
az login

# 3. Select subscription (if you have multiple)
az account list --output table
az account set --subscription <subscription-id>

# 4. Install jq for better output formatting (optional but recommended)
brew install jq
```

## Deploy Infrastructure

```bash
# Make sure you're in the project directory
cd /Users/michaeln/dev/ps-lab/azinfra-mnvs-edrs

# Deploy with defaults
./deploy.sh

# OR customize parameters
./deploy.sh --resource-group my-custom-rg --location eastus

# OR use environment variables
RESOURCE_GROUP=my-rg LOCATION=westus2 ./deploy.sh
```

## What Gets Deployed

After running the script, you'll get:

- ✅ **Managed Identity**: `id-mnvs-edrs-dev`
- ✅ **Key Vault**: `kv-mnvs-edrs-<random>` (RBAC enabled)
- ✅ **Storage Account**: `sa<uniquehash>` (private access)
- ✅ **SQL Server**: `sql-mnvs-edrs-<uniquehash>` (Entra ID only)
- ✅ **SQL Database**: `sqldb-mnvs-edrs-dev` (Serverless, auto-pause)

## Quick Tests

```bash
# Get Key Vault name from deployment outputs (save it!)
KV_NAME="<your-kv-name-from-output>"

# Test Key Vault access
az keyvault secret set --vault-name $KV_NAME --name test-secret --value "hello from macOS"
az keyvault secret show --vault-name $KV_NAME --name test-secret --query value -o tsv

# List all deployed resources
az resource list --resource-group mnvs-edrs-rg --output table
```

## Destroy When Done

```bash
# With confirmation (safer)
./destroy.sh

# Skip confirmation (faster)
./destroy.sh --force

# Custom resource group
./destroy.sh -r my-custom-rg --force
```

## Troubleshooting

### Script Won't Run
```bash
# Make executable
chmod +x deploy.sh destroy.sh
```

### Can't Detect IP
```bash
# Manually check your IP
curl -s https://api.ipify.org
```

### SQL Admin Issues
```bash
# Verify the user exists
az ad user show --id "michael.nourani@prosearch.us"

# Use different admin
./deploy.sh --sql-admin "your-email@prosearch.us"
```

## Command Reference

### deploy.sh Options
```bash
--resource-group, -r   # Resource group name
--location, -l         # Azure region
--sql-admin, -s        # SQL admin email
--help, -h             # Show help
```

### destroy.sh Options
```bash
--resource-group, -r   # Resource group to delete
--force, -f            # Skip confirmation
--help, -h             # Show help
```

## Daily Workflow

**Morning - Start Working:**
```bash
./deploy.sh
# Takes 3-5 minutes
# Save the output for Key Vault and SQL connection strings
```

**Evening - Save Costs:**
```bash
./destroy.sh --force
# SQL auto-pauses after 15min anyway, but this removes everything
```

**Need to Redeploy:**
```bash
# Scripts are idempotent - safe to run multiple times
./deploy.sh  # Updates existing resources or creates new ones
```

## Cost Monitoring

```bash
# Check current costs
az consumption usage list --start-date $(date -v-30d +%Y-%m-%d) --end-date $(date +%Y-%m-%d)

# Quick resource count
az resource list --resource-group mnvs-edrs-rg --query "length(@)"
```

## Next Steps

1. Connect to SQL Database using Azure Data Studio
   - Server: `<from-output>.database.windows.net`
   - Auth: Azure Active Directory - Universal with MFA
   - User: `michael.nourani@prosearch.us`

2. Access Key Vault from code
   ```bash
   # Example: Get connection string
   az keyvault secret show --vault-name $KV_NAME --name ConnectionString
   ```

3. Deploy Azure Functions with the Managed Identity
   - Use `id-mnvs-edrs-dev` for Key Vault/Storage access

Happy building! 🚀
