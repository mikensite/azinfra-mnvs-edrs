

**ROLE:**
Act as a Senior Azure DevOps Engineer.

**OBJECTIVE:**
Create a complete Infrastructure-as-Code (IaC) solution using **Bicep** and **PowerShell** for a secure, low-cost Proof of Concept (POC) environment.

**CONTEXT:**
I need to deploy a "Zero Trust" architecture that relies on Identity (RBAC) rather than expensive VNet/VPN Gateways. The cost must be kept to a minimum (using Serverless/Consumption tiers).

**PARAMETERS:**

* **Region:** `westus2`
* **Resource Group Name:** `mnvs-edrs-rg`
* **Naming Convention:** Lowercase with hyphens (kebab-case). Use a suffix for resource types (e.g., `-kv`, `-sa`, `-sql`).

**RESOURCES TO DEPLOY (Bicep Modules):**

1. **User Assigned Managed Identity (UAMI):**
* Name: `id-mnvs-edrs-dev`
* Purpose: This identity will be used by future Azure Functions/Apps.


2. **Key Vault (Standard):**
* SKU: Standard
* **Access Policies:** DO NOT use Access Policies. Enable **"Azure Role-Based Access Control"** (RBAC authorization).
* **Network:** Default Action = Deny. Allow traffic from `allowAzureServices` and the `clientIp` (passed as parameter).


3. **Storage Account:**
* Kind: StorageV2 (General Purpose v2)
* SKU: Standard_LRS
* **Security:** `allowBlobPublicAccess` = false.
* **Network:** Default Action = Deny. Allow traffic from `allowAzureServices` and the `clientIp`.


4. **SQL Database (Serverless):**
* Server: Use Entra ID Authentication Only (Set the Admin to the user deploying the script). Disable SQL Authentication.
* Database SKU: **General Purpose Serverless** (Gen5).
* **Cost Control:**
* `minCapacity`: 0.5 vCores
* `autoPauseDelay`: 15 minutes (Important!)


* **Network:** Allow Azure Services = True. Create a firewall rule for the `clientIp`.



**RBAC ASSIGNMENTS (Crucial):**
The script must assign the following roles to **BOTH** the *User Assigned Managed Identity* AND the *Principal ID of the User deploying the script*:

* **Key Vault:** "Key Vault Secrets User"
* **Storage:** "Storage Blob Data Contributor"

**DELIVERABLES REQUIRED:**

1. `main.bicep`: The idempotent orchestration file containing all resources.
2. `deploy.ps1`: A PowerShell deployment script that:
* Automatically fetches the current machine's public IP address (using an external service like ipinfo.io or similar).
* Fetches the current user's Entra Object ID (for the RBAC assignment).
* Deploys the Bicep template to the resource group `mnvs-edrs-rg`, passing in the IP and User ID as parameters.


3. `destroy.ps1`: A script to delete the Resource Group for a full teardown.

**IMPORTANT NOTES:**

* Ensure the script handles the "Soft Delete" issue with Key Vault (if I delete and recreate the RG, Key Vault often conflicts if the old name is still in soft-delete state. Add `enableSoftDelete: false` or a random string to the KV name if possible to avoid this friction).
