#!/usr/bin/env bash
#
# MNVS-EDRS Azure Infrastructure Deployment
# Zero-Trust Serverless POC Environment - Bash Version
#
# Usage:
#   ./deploy.sh
#   ./deploy.sh --resource-group my-rg --location eastus
#   ./deploy.sh --sql-admin admin@company.com

set -euo pipefail

# ============================================================================
# CONFIGURATION
# ============================================================================
RESOURCE_GROUP="${RESOURCE_GROUP:-mnvs-edrs-rg}"
LOCATION="${LOCATION:-westus2}"
SQL_ADMIN_UPN="${SQL_ADMIN_UPN:-michael.nourani@prosearch.us}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# ============================================================================
# FUNCTIONS
# ============================================================================

log_info() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${CYAN}[$timestamp] ℹ $1${NC}"
}

log_success() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${GREEN}[$timestamp] ✓ $1${NC}"
}

log_error() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${RED}[$timestamp] ✗ $1${NC}" >&2
}

log_warning() {
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${YELLOW}[$timestamp] ⚠ $1${NC}"
}

print_header() {
    echo ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║  MNVS-EDRS Azure Infrastructure Deployment                   ║${NC}"
    echo -e "${CYAN}║  Zero-Trust Serverless POC Environment                       ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

get_public_ip() {
    log_info "Fetching public IP address..."

    local services=(
        "https://api.ipify.org?format=text"
        "https://ifconfig.me/ip"
        "https://icanhazip.com"
    )

    for service in "${services[@]}"; do
        if ip=$(curl -s --max-time 10 "$service" 2>/dev/null | tr -d '[:space:]'); then
            if [[ $ip =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
                log_success "Public IP address: $ip"
                echo "$ip"
                return 0
            fi
        fi
    done

    log_error "Failed to fetch public IP address from any service"
    exit 1
}

get_current_user_object_id() {
    log_info "Fetching current user's Object ID..."

    local account
    account=$(az account show --query user.name -o tsv 2>/dev/null) || {
        log_error "Failed to get current account"
        exit 1
    }

    local object_id
    object_id=$(az ad signed-in-user show --query id -o tsv 2>/dev/null) || {
        log_error "Failed to get user Object ID"
        exit 1
    }

    log_success "Current user: $account"
    log_success "Object ID: $object_id"
    echo "$object_id"
}

get_user_object_id_by_upn() {
    local upn="$1"
    log_info "Fetching Object ID for SQL admin: $upn..."

    local object_id
    object_id=$(az ad user show --id "$upn" --query id -o tsv 2>/dev/null) || {
        log_error "Failed to get Object ID for user: $upn"
        log_warning "Please verify that the user '$upn' exists in your Entra ID tenant"
        exit 1
    }

    log_success "SQL Admin Object ID: $object_id"
    echo "$object_id"
}

check_azure_cli() {
    log_info "Checking Azure CLI installation..."

    if ! command -v az &> /dev/null; then
        log_error "Azure CLI is not installed or not in PATH"
        log_error "Please install from: https://docs.microsoft.com/cli/azure/install-azure-cli"
        exit 1
    fi

    local version
    version=$(az version --query '"azure-cli"' -o tsv 2>/dev/null)
    log_success "Azure CLI version: $version"
}

check_azure_login() {
    log_info "Checking Azure login status..."

    local account
    account=$(az account show --query name -o tsv 2>/dev/null) || {
        log_error "Not logged in to Azure"
        log_error "Please run: az login"
        exit 1
    }

    log_success "Logged in to subscription: $account"
}

create_resource_group_if_not_exists() {
    local name="$1"
    local location="$2"

    log_info "Checking if resource group '$name' exists..."

    local exists
    exists=$(az group exists --name "$name")

    if [[ "$exists" == "true" ]]; then
        log_success "Resource group '$name' already exists"
    else
        log_info "Creating resource group '$name' in '$location'..."
        az group create --name "$name" --location "$location" --output none || {
            log_error "Failed to create resource group"
            exit 1
        }
        log_success "Resource group created successfully"
    fi
}

generate_random_suffix() {
    # Generate 6-character random suffix (lowercase alphanumeric)
    local suffix
    suffix=$(LC_ALL=C tr -dc 'a-z0-9' < /dev/urandom | head -c 6)
    echo "$suffix"
}

deploy_bicep() {
    local rg="$1"
    local location="$2"
    local client_ip="$3"
    local deployer_id="$4"
    local kv_suffix="$5"
    local sql_upn="$6"
    local sql_id="$7"

    log_info "Starting Bicep deployment..."
    echo ""

    local deployment_name="mnvs-edrs-deployment-$(date +%Y%m%d%H%M%S)"

    az deployment group create \
        --name "$deployment_name" \
        --resource-group "$rg" \
        --template-file main.bicep \
        --parameters \
            location="$location" \
            clientIp="$client_ip" \
            deployerObjectId="$deployer_id" \
            kvRandomSuffix="$kv_suffix" \
            sqlAdminUpn="$sql_upn" \
            sqlAdminObjectId="$sql_id" \
        --output json || {
        log_error "Bicep deployment failed"
        exit 1
    }

    echo "$deployment_name"
}

show_outputs() {
    local rg="$1"
    local deployment_name="$2"

    log_info "Retrieving deployment outputs..."

    local outputs
    outputs=$(az deployment group show \
        --name "$deployment_name" \
        --resource-group "$rg" \
        --query properties.outputs \
        --output json)

    echo ""
    echo -e "${GREEN}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║  Deployment Outputs                                          ║${NC}"
    echo -e "${GREEN}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    echo -e "${YELLOW}Managed Identity:${NC}"
    echo "  Client ID:    $(echo "$outputs" | jq -r '.managedIdentityClientId.value')"
    echo "  Principal ID: $(echo "$outputs" | jq -r '.managedIdentityPrincipalId.value')"
    echo ""

    echo -e "${YELLOW}Key Vault:${NC}"
    echo "  Name: $(echo "$outputs" | jq -r '.keyVaultName.value')"
    echo "  URI:  $(echo "$outputs" | jq -r '.keyVaultUri.value')"
    echo ""

    echo -e "${YELLOW}Storage Account:${NC}"
    echo "  Name: $(echo "$outputs" | jq -r '.storageAccountName.value')"
    echo ""

    echo -e "${YELLOW}SQL Server:${NC}"
    echo "  Server:   $(echo "$outputs" | jq -r '.sqlServerFqdn.value')"
    echo "  Database: $(echo "$outputs" | jq -r '.sqlDatabaseName.value')"
    echo ""
}

# ============================================================================
# ARGUMENT PARSING
# ============================================================================

while [[ $# -gt 0 ]]; do
    case $1 in
        --resource-group|-r)
            RESOURCE_GROUP="$2"
            shift 2
            ;;
        --location|-l)
            LOCATION="$2"
            shift 2
            ;;
        --sql-admin|-s)
            SQL_ADMIN_UPN="$2"
            shift 2
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --resource-group, -r  Resource group name (default: mnvs-edrs-rg)"
            echo "  --location, -l        Azure region (default: westus2)"
            echo "  --sql-admin, -s       SQL admin UPN (default: michael.nourani@prosearch.us)"
            echo "  --help, -h            Show this help message"
            echo ""
            echo "Environment Variables:"
            echo "  RESOURCE_GROUP        Override default resource group"
            echo "  LOCATION              Override default location"
            echo "  SQL_ADMIN_UPN         Override default SQL admin"
            echo ""
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            echo "Use --help for usage information"
            exit 1
            ;;
    esac
done

# ============================================================================
# MAIN EXECUTION
# ============================================================================

main() {
    print_header

    # Prerequisite checks
    check_azure_cli
    check_azure_login

    # Check for jq (required for JSON parsing)
    if ! command -v jq &> /dev/null; then
        log_warning "jq is not installed - outputs will be raw JSON"
        log_info "Install jq for better output formatting: brew install jq"
    fi

    # Gather deployment parameters
    CLIENT_IP=$(get_public_ip)
    DEPLOYER_OBJECT_ID=$(get_current_user_object_id)
    SQL_ADMIN_OBJECT_ID=$(get_user_object_id_by_upn "$SQL_ADMIN_UPN")

    # Ensure resource group exists
    create_resource_group_if_not_exists "$RESOURCE_GROUP" "$LOCATION"

    # Generate random suffix for Key Vault
    KV_RANDOM_SUFFIX=$(generate_random_suffix)

    echo ""
    log_info "═══════════════════════════════════════════════════════════════"
    log_info "Deployment Parameters:"
    log_info "  Resource Group: $RESOURCE_GROUP"
    log_info "  Location: $LOCATION"
    log_info "  Client IP: $CLIENT_IP"
    log_info "  SQL Admin: $SQL_ADMIN_UPN"
    log_info "  KV Suffix: $KV_RANDOM_SUFFIX"
    log_info "═══════════════════════════════════════════════════════════════"
    echo ""

    # Deploy Bicep template
    DEPLOYMENT_NAME=$(deploy_bicep \
        "$RESOURCE_GROUP" \
        "$LOCATION" \
        "$CLIENT_IP" \
        "$DEPLOYER_OBJECT_ID" \
        "$KV_RANDOM_SUFFIX" \
        "$SQL_ADMIN_UPN" \
        "$SQL_ADMIN_OBJECT_ID")

    echo ""
    log_success "═══════════════════════════════════════════════════════════════"
    log_success "Deployment completed successfully!"
    log_success "═══════════════════════════════════════════════════════════════"

    # Show outputs if jq is available
    if command -v jq &> /dev/null; then
        show_outputs "$RESOURCE_GROUP" "$DEPLOYMENT_NAME"
    fi

    log_success "All resources deployed and configured successfully!"
    echo ""
}

# Run main function
main "$@"
