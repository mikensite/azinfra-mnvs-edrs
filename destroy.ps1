#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Destroys the MNVS-EDRS Azure infrastructure by deleting the resource group.

.DESCRIPTION
    This script performs a complete teardown of the POC environment by deleting
    the entire resource group and all contained resources.

    Safety features:
    - Requires confirmation before deletion (unless -Force is used)
    - Displays all resources that will be deleted
    - Verifies Azure CLI installation and login status

.PARAMETER ResourceGroupName
    The name of the resource group to delete (default: mnvs-edrs-rg)

.PARAMETER Force
    Skip confirmation prompt and delete immediately

.EXAMPLE
    .\destroy.ps1
    Deletes the resource group with confirmation prompt

.EXAMPLE
    .\destroy.ps1 -Force
    Deletes the resource group without confirmation

.EXAMPLE
    .\destroy.ps1 -ResourceGroupName "my-rg" -Force
    Deletes a custom resource group without confirmation
#>

[CmdletBinding()]
param(
    [string]$ResourceGroupName = "mnvs-edrs-rg",
    [switch]$Force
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

function Test-ResourceGroupExists {
    param([string]$Name)

    Write-Status "Checking if resource group '$Name' exists..."

    $exists = az group exists --name $Name
    if ($exists -eq "true") {
        Write-Status "Resource group '$Name' found" -Type Success
        return $true
    }
    else {
        Write-Status "Resource group '$Name' does not exist" -Type Warning
        return $false
    }
}

function Get-ResourceGroupResources {
    param([string]$Name)

    Write-Status "Retrieving resources in resource group '$Name'..."

    try {
        $resources = az resource list --resource-group $Name --output json | ConvertFrom-Json

        if ($resources.Count -eq 0) {
            Write-Status "No resources found in resource group" -Type Warning
            return @()
        }

        Write-Status "Found $($resources.Count) resource(s)" -Type Success
        return $resources
    }
    catch {
        Write-Status "Failed to retrieve resources: $_" -Type Error
        throw
    }
}

function Show-ResourceGroupDetails {
    param([string]$Name, [array]$Resources)

    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "║  Resources to be DELETED                                     ║" -ForegroundColor Red
    Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Red
    Write-Host ""
    Write-Host "Resource Group: $Name" -ForegroundColor Yellow
    Write-Host ""

    if ($Resources.Count -eq 0) {
        Write-Host "  (No resources)" -ForegroundColor Gray
    }
    else {
        foreach ($resource in $Resources) {
            $type = $resource.type.Split('/')[-1]
            Write-Host "  • " -NoNewline -ForegroundColor Red
            Write-Host "$type" -NoNewline -ForegroundColor White
            Write-Host " - " -NoNewline -ForegroundColor Gray
            Write-Host "$($resource.name)" -ForegroundColor Cyan
        }
    }

    Write-Host ""
}

function Confirm-Deletion {
    param([string]$ResourceGroupName)

    Write-Host ""
    Write-Host "⚠️  WARNING: This action cannot be undone!" -ForegroundColor Red
    Write-Host ""

    $confirmation = Read-Host "Type the resource group name '$ResourceGroupName' to confirm deletion"

    if ($confirmation -eq $ResourceGroupName) {
        return $true
    }
    else {
        Write-Status "Confirmation failed. Resource group name did not match." -Type Warning
        return $false
    }
}

function Remove-AzureResourceGroup {
    param([string]$Name)

    Write-Status "Deleting resource group '$Name'..."
    Write-Host ""

    az group delete --name $Name --yes --no-wait

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to initiate resource group deletion"
    }

    Write-Status "Deletion initiated (running in background)" -Type Success
    Write-Status "This may take several minutes to complete" -Type Info
    Write-Host ""
    Write-Status "To check deletion status, run:" -Type Info
    Write-Host "  az group show --name $Name" -ForegroundColor Gray
    Write-Host ""
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

try {
    Write-Host ""
    Write-Host "╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "║  MNVS-EDRS Azure Infrastructure Destruction                  ║" -ForegroundColor Red
    Write-Host "║  Complete Resource Group Teardown                            ║" -ForegroundColor Red
    Write-Host "╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Red
    Write-Host ""

    # Prerequisite checks
    Test-AzureCli
    Test-AzureLogin

    # Check if resource group exists
    if (-not (Test-ResourceGroupExists -Name $ResourceGroupName)) {
        Write-Status "Nothing to delete. Exiting." -Type Success
        exit 0
    }

    # Get and display resources
    $resources = Get-ResourceGroupResources -Name $ResourceGroupName
    Show-ResourceGroupDetails -Name $ResourceGroupName -Resources $resources

    # Confirm deletion unless -Force is specified
    if (-not $Force) {
        if (-not (Confirm-Deletion -ResourceGroupName $ResourceGroupName)) {
            Write-Status "Deletion cancelled by user" -Type Warning
            exit 0
        }
    }
    else {
        Write-Status "Force flag specified - skipping confirmation" -Type Warning
    }

    # Delete the resource group
    Remove-AzureResourceGroup -Name $ResourceGroupName

    Write-Host ""
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Success
    Write-Status "Resource group deletion initiated successfully!" -Type Success
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Success
    Write-Host ""
}
catch {
    Write-Host ""
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Error
    Write-Status "Deletion failed: $_" -Type Error
    Write-Status "═══════════════════════════════════════════════════════════════" -Type Error
    Write-Host ""
    exit 1
}
