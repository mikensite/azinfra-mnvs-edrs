#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Deploys the MNVS-EDRS Azure infrastructure using Bicep.

.DESCRIPTION
    This script automates the deployment of a serverless, zero-trust POC environment
    including managed identity, Key Vault, Storage Account, and SQL Database.

    The script:
    - Automatically fetches the current machine's public IP address
    - Retrieves the current user's Entra Object ID
    - Retrieves the SQL admin's Entra Object ID
    - Creates the resource group if it doesn't exist
    - Deploys the Bicep template with all required parameters

.PARAMETER ResourceGroupName
    The name of the resource group to deploy to (default: mnvs-edrs-rg)

.PARAMETER Location
    The Azure region for deployment (default: westus2)

.PARAMETER SqlAdminUpn
    The UPN (email) of the SQL Server admin (default: michael.nourani@prosearch.us)

.EXAMPLE
    .\deploy.ps1
    Deploys with default parameters

.EXAMPLE
    .\deploy.ps1 -ResourceGroupName "my-rg" -Location "eastus"
    Deploys to a custom resource group and location
#>

[CmdletBinding()]
param(
    [string]$ResourceGroupName = "mnvs-edrs-rg",
    [string]$Location = "westus2",
    [string]$SqlAdminUpn = "michael.nourani@prosearch.us"
)

# ============================================================================
# CONFIGURATION
# ============================================================================
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# ============================================================================
# FUNCTIONS
# ============================================================================

function Write-Status {
    param([string]$Message, [string]$Type = "Info")

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    switch ($Type) {
        "Success" { Write-Host "[$timestamp] ✓ $Message" -ForegroundColor Green }
        "Error"   { Write-Host "[$timestamp] ✗ $Message" -ForegroundColor Red }
        "Warning" { Write-Host "[$timestamp] ⚠ $Message" -ForegroundColor Yellow }
        default   { Write-Host "[$timestamp] ℹ $Message" -ForegroundColor Cyan }
    }
}

function Get-PublicIpAddress {
    Write-Status "Fetching public IP address..."

    try {
        # Try multiple services for reliability
        $services = @(
            "https://api.ipify.org?format=text",
            "https://ifconfig.me/ip",
            "https://icanhazip.com"
        )

        foreach ($service in $services) {
            try {
                $ip = (Invoke-RestMethod -Uri $service -TimeoutSec 10).Trim()
                if ($ip -match '^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$') {
                    Write-Status "Public IP address: $ip" -Type Success
                    return $ip
                }
            }
            catch {
                continue
            }
        }

        throw "Unable to fetch IP from any service"
    }
    catch {
        Write-Status "Failed to fetch public IP address: $_" -Type Error
        throw
    }
}

function Get-CurrentUserObjectId {
    Write-Status "Fetching current user's Object ID..."

    try {
        $account = az account show --query user.name -o tsv
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to get current account"
        }

        $objectId = az ad signed-in-user show --query id -o tsv
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to get user Object ID"
        }

        Write-Status "Current user: $account" -Type Success
        Write-Status "Object ID: $objectId" -Type Success
        return $objectId
    }
    catch {
        Write-Status "Failed to fetch user Object ID: $_" -Type Error
        throw
    }
}

function Get-UserObjectIdByUpn {
    param([string]$Upn)

    Write-Status "Fetching Object ID for SQL admin: $Upn..."

    try {
        $objectId = az ad user show --id $Upn --query id -o tsv
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to get Object ID for user: $Upn"
        }

        Write-Status "SQL Admin Object ID: $objectId" -Type Success
        return $objectId
    }
    catch {
        Write-Status "Failed to fetch SQL admin Object ID: $_" -Type Error
        Write-Status "Please verify that the user '$Upn' exists in your Entra ID tenant" -Type Warning
        throw
    }
}

function Test-AzureCli {
    Write-Status "Checking Azure CLI installation..."

    try {
        $version = az version --query '\"azure-cli\"' -o tsv
        if ($LASTEXITCODE -ne 0) {
            throw "Azure CLI not found"
        }
        Write-Status "Azure CLI version: $version" -Type Success
    }
    catch {
        Write-Status "Azure CLI is not installed or not in PATH" -Type Error
        Write-Status "Please install from: https://docs.microsoft.com/cli/azure/install-azure-cli" -Type Error
        throw
    }
}

function Test-AzureLogin {
    Write-Status "Checking Azure login status..."

    try {
        $account = az account show --query name -o tsv
        if ($LASTEXITCODE -ne 0) {
            throw "Not logged in"
        }
        Write-Status "Logged in to subscription: $account" -Type Success
    }
    catch {
        Write-Status "Not logged in to Azure" -Type Error
        Write-Status "Please run: az login" -Type Error
        throw
    }
}

function New-ResourceGroupIfNotExists {
    param([string]$Name, [string]$Location)

    Write-Status "Checking if resource group '$Name' exists..."

    $exists = az group exists --name $Name
    if ($exists -eq "true") {
        Write-Status "Resource group '$Name' already exists" -Type Success
    }
    else {
        Write-Status "Creating resource group '$Name' in '$Location'..."
        az group create --name $Name --location $Location --output none
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to create resource group"
        }
        Write-Status "Resource group created successfully" -Type Success
    }
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

try {
    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "║  MNVS-EDRS Azure Infrastructure Deployment                   ║" -ForegroundColor Cyan
    Write-Host "║  Zero-Trust Serverless POC Environment                       ║" -ForegroundColor Cyan
    Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
    Write-Host ""

    # Prerequisite checks
    Test-AzureCli
    Test-AzureLogin

    # Gather deployment parameters
    $clientIp = Get-PublicIpAddress
    $deployerObjectId = Get-CurrentUserObjectId
    $sqlAdminObjectId = Get-UserObjectIdByUpn -Upn $SqlAdminUpn

    # Ensure resource group exists
    New-ResourceGroupIfNotExists -Name $ResourceGroupName -Location $Location

    # Generate random suffix for Key Vault
    $kvRandomSuffix = -join ((48..57) + (97..122) | Get-Random -Count 6 | ForEach-Object {[char]$_})

    Write-Host ""
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Info
    Write-Status "Deployment Parameters:" -Type Info
    Write-Status "  Resource Group: $ResourceGroupName" -Type Info
    Write-Status "  Location: $Location" -Type Info
    Write-Status "  Client IP: $clientIp" -Type Info
    Write-Status "  SQL Admin: $SqlAdminUpn" -Type Info
    Write-Status "  KV Suffix: $kvRandomSuffix" -Type Info
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Info
    Write-Host ""

    # Deploy Bicep template
    Write-Status "Starting Bicep deployment..."
    Write-Host ""

    $deploymentName = "mnvs-edrs-deployment-$(Get-Date -Format 'yyyyMMddHHmmss')"

    az deployment group create `
        --name $deploymentName `
        --resource-group $ResourceGroupName `
        --template-file main.bicep `
        --parameters `
            location=$Location `
            clientIp=$clientIp `
            deployerObjectId=$deployerObjectId `
            kvRandomSuffix=$kvRandomSuffix `
            sqlAdminUpn=$SqlAdminUpn `
            sqlAdminObjectId=$sqlAdminObjectId `
        --output json

    if ($LASTEXITCODE -ne 0) {
        throw "Bicep deployment failed"
    }

    Write-Host ""
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Success
    Write-Status "Deployment completed successfully!" -Type Success
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Success
    Write-Host ""

    # Retrieve and display outputs
    Write-Status "Retrieving deployment outputs..." -Type Info
    $outputs = az deployment group show `
        --name $deploymentName `
        --resource-group $ResourceGroupName `
        --query properties.outputs `
        --output json | ConvertFrom-Json

    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Green
    Write-Host "║  Deployment Outputs                                          ║" -ForegroundColor Green
    Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Green
    Write-Host ""
    Write-Host "Managed Identity:" -ForegroundColor Yellow
    Write-Host "  Client ID:    $($outputs.managedIdentityClientId.value)" -ForegroundColor White
    Write-Host "  Principal ID: $($outputs.managedIdentityPrincipalId.value)" -ForegroundColor White
    Write-Host ""
    Write-Host "Key Vault:" -ForegroundColor Yellow
    Write-Host "  Name: $($outputs.keyVaultName.value)" -ForegroundColor White
    Write-Host "  URI:  $($outputs.keyVaultUri.value)" -ForegroundColor White
    Write-Host ""
    Write-Host "Storage Account:" -ForegroundColor Yellow
    Write-Host "  Name: $($outputs.storageAccountName.value)" -ForegroundColor White
    Write-Host ""
    Write-Host "SQL Server:" -ForegroundColor Yellow
    Write-Host "  Server:   $($outputs.sqlServerFqdn.value)" -ForegroundColor White
    Write-Host "  Database: $($outputs.sqlDatabaseName.value)" -ForegroundColor White
    Write-Host ""

    Write-Status "All resources deployed and configured successfully!" -Type Success
    Write-Host ""
}
catch {
    Write-Host ""
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Error
    Write-Status "Deployment failed: $_" -Type Error
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Error
    Write-Host ""
    exit 1
}
