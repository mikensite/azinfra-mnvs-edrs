#!/usr/bin/env bash
#
# MNVS-EDRS Azure Infrastructure Destruction
# Complete Resource Group Teardown - Bash Version
#
# Usage:
#   ./destroy.sh                    # With confirmation prompt
#   ./destroy.sh --force            # Skip confirmation
#   ./destroy.sh -r my-rg --force   # Custom resource group

set -euo pipefail

# ============================================================================
# CONFIGURATION
# ============================================================================
RESOURCE_GROUP="${RESOURCE_GROUP:-mnvs-edrs-rg}"
FORCE=false

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
GRAY='\033[0;90m'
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
    echo -e "${RED}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║  MNVS-EDRS Azure Infrastructure Destruction                  ║${NC}"
    echo -e "${RED}║  Complete Resource Group Teardown                            ║${NC}"
    echo -e "${RED}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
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

check_resource_group_exists() {
    local name="$1"
    log_info "Checking if resource group '$name' exists..."

    local exists
    exists=$(az group exists --name "$name")

    if [[ "$exists" == "true" ]]; then
        log_success "Resource group '$name' found"
        return 0
    else
        log_warning "Resource group '$name' does not exist"
        return 1
    fi
}

get_resource_group_resources() {
    local name="$1"
    log_info "Retrieving resources in resource group '$name'..."

    local resources
    resources=$(az resource list --resource-group "$name" --output json 2>/dev/null)

    local count
    count=$(echo "$resources" | jq 'length' 2>/dev/null || echo "0")

    if [[ "$count" -eq 0 ]]; then
        log_warning "No resources found in resource group"
    else
        log_success "Found $count resource(s)"
    fi

    echo "$resources"
}

show_resource_group_details() {
    local name="$1"
    local resources="$2"

    echo ""
    echo -e "${RED}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║  Resources to be DELETED                                     ║${NC}"
    echo -e "${RED}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${YELLOW}Resource Group: $name${NC}"
    echo ""

    if ! command -v jq &> /dev/null; then
        echo -e "${GRAY}  (Install jq for better resource listing: brew install jq)${NC}"
        return
    fi

    local count
    count=$(echo "$resources" | jq 'length')

    if [[ "$count" -eq 0 ]]; then
        echo -e "${GRAY}  (No resources)${NC}"
    else
        echo "$resources" | jq -r '.[] | "  • \(.type | split("/")[-1]) - \(.name)"' | while read -r line; do
            echo -e "${RED}${line%% - *}${NC} - ${CYAN}${line#*- }${NC}"
        done
    fi

    echo ""
}

confirm_deletion() {
    local rg_name="$1"

    echo ""
    echo -e "${RED}⚠️  WARNING: This action cannot be undone!${NC}"
    echo ""
    echo -e "Type the resource group name '${YELLOW}$rg_name${NC}' to confirm deletion:"
    read -r confirmation

    if [[ "$confirmation" == "$rg_name" ]]; then
        return 0
    else
        log_warning "Confirmation failed. Resource group name did not match."
        return 1
    fi
}

delete_resource_group() {
    local name="$1"

    log_info "Deleting resource group '$name'..."
    echo ""

    az group delete --name "$name" --yes --no-wait || {
        log_error "Failed to initiate resource group deletion"
        exit 1
    }

    log_success "Deletion initiated (running in background)"
    log_info "This may take several minutes to complete"
    echo ""
    log_info "To check deletion status, run:"
    echo -e "${GRAY}  az group show --name $name${NC}"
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
        --force|-f)
            FORCE=true
            shift
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --resource-group, -r  Resource group name (default: mnvs-edrs-rg)"
            echo "  --force, -f           Skip confirmation prompt"
            echo "  --help, -h            Show this help message"
            echo ""
            echo "Environment Variables:"
            echo "  RESOURCE_GROUP        Override default resource group"
            echo ""
            echo "Examples:"
            echo "  $0                    # Delete with confirmation"
            echo "  $0 --force            # Delete without confirmation"
            echo "  $0 -r my-rg --force   # Delete custom RG without confirmation"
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

    # Check if resource group exists
    if ! check_resource_group_exists "$RESOURCE_GROUP"; then
        log_success "Nothing to delete. Exiting."
        exit 0
    fi

    # Get and display resources
    RESOURCES=$(get_resource_group_resources "$RESOURCE_GROUP")
    show_resource_group_details "$RESOURCE_GROUP" "$RESOURCES"

    # Confirm deletion unless --force is specified
    if [[ "$FORCE" == false ]]; then
        if ! confirm_deletion "$RESOURCE_GROUP"; then
            log_warning "Deletion cancelled by user"
            exit 0
        fi
    else
        log_warning "Force flag specified - skipping confirmation"
    fi

    # Delete the resource group
    delete_resource_group "$RESOURCE_GROUP"

    echo ""
    log_success "═══════════════════════════════════════════════════════════════"
    log_success "Resource group deletion initiated successfully!"
    log_success "═══════════════════════════════════════════════════════════════"
    echo ""
}

# Run main function
main "$@"
