# Azure Subscription Management Guide

Quick reference for managing multiple Azure subscriptions (Personal + Work).

## 🚀 Quick Check - Which Subscription Am I Using?

```bash
# Show current active subscription
az account show --query name -o tsv
```

**Expected output:**
```
Visual Studio Enterprise Subscription
```
or
```
Pay-As-You-Go
```

---

## 📋 Understanding az login

When you run `az login`, it:
1. Opens your browser for authentication
2. Shows ALL subscriptions you have access to
3. Sets the **first subscription** as the default (if not already logged in)
4. Stores credentials until you log out

```bash
# Login to Azure
az login
```

**Important**: Just because you're logged in doesn't mean you're using the correct subscription!

---

## 📊 List All Your Subscriptions

### Option 1: Table View (Easiest)
```bash
az account list --output table
```

**Example output:**
```
Name                                  CloudName    SubscriptionId                        State    IsDefault
------------------------------------  -----------  ------------------------------------  -------  -----------
Visual Studio Enterprise              AzureCloud   12345678-1234-1234-1234-123456789abc  Enabled  True
Pay-As-You-Go                         AzureCloud   87654321-4321-4321-4321-cba987654321  Enabled  False
```

👆 **Look for**:
- `IsDefault: True` ← Currently active subscription
- Your work subscription contains **"Visual Studio"** in the name

### Option 2: JSON View (with jq)
```bash
# Pretty formatted JSON
az account list --output json | jq '.[] | {name, id, isDefault}'
```

**Example output:**
```json
{
  "name": "Visual Studio Enterprise",
  "id": "12345678-1234-1234-1234-123456789abc",
  "isDefault": true
}
{
  "name": "Pay-As-You-Go",
  "id": "87654321-4321-4321-4321-cba987654321",
  "isDefault": false
}
```

### Option 3: Quick Search for Work Subscription
```bash
# Find your work subscription (contains "visual studio")
az account list -o table | grep -i "visual studio"
```

---

## 🔍 Check Current Active Subscription

### Simple - Just the Name
```bash
az account show --query name -o tsv
```

### Detailed - Name, ID, and User
```bash
az account show --query '{Name:name, ID:id, User:user.name}' -o table
```

**Example output:**
```
Name                          ID                                    User
----------------------------  ------------------------------------  ---------------------
Visual Studio Enterprise      12345678-1234-1234-1234-123456789abc  michael.nourani@...
```

### Full Details
```bash
az account show
```

---

## 🔄 Switch Subscriptions

### Method 1: By Name (Recommended)
```bash
# Switch to work subscription
az account set --subscription "Visual Studio Enterprise"

# Switch to personal subscription
az account set --subscription "Pay-As-You-Go"
```

**Tip**: You can use partial names if they're unique:
```bash
az account set --subscription "Visual Studio"
```

### Method 2: By Subscription ID (Most Reliable)
```bash
# Use the subscription ID from az account list
az account set --subscription "12345678-1234-1234-1234-123456789abc"
```

### Verify the Switch
```bash
# Confirm you're now using the correct subscription
az account show --query name -o tsv
```

---

## 💼 Your Specific Setup

### Work Subscription
- **Name contains**: `visual studio`
- **Purpose**: Deploy MNVS-EDRS infrastructure (this project)
- **Cost**: Covered by work

### Personal Subscription
- **Name**: Usually something like "Pay-As-You-Go", "Free Trial", etc.
- **Purpose**: Personal projects
- **Cost**: Your personal billing

### ⚠️ Before Running deploy.sh

**Always verify you're using the correct subscription first!**

```bash
# 1. Check current subscription
az account show --query name -o tsv

# 2. If it's not your work subscription, switch:
az account set --subscription "Visual Studio"

# 3. Verify the switch
az account show --query name -o tsv

# 4. Now safe to deploy
./deploy.sh
```

---

## 🛠️ Troubleshooting

### Problem: "No subscriptions found"
**Solution**: You need to login first
```bash
az login
```

### Problem: "Subscription 'XYZ' not found"
**Solution 1**: Check your spelling
```bash
az account list -o table  # See exact names
```

**Solution 2**: Use the subscription ID instead
```bash
az account list --query "[].{Name:name, ID:id}" -o table
az account set --subscription "<copy-paste-the-id>"
```

### Problem: Multiple subscriptions with similar names
**Solution**: Always use the full subscription ID
```bash
# Get the ID
az account list --query "[?contains(name, 'Visual Studio')].{Name:name, ID:id}" -o table

# Use the ID to switch
az account set --subscription "<exact-id>"
```

### Problem: "Access denied" when deploying
**Cause**: You might be using the wrong subscription

**Solution**:
```bash
# Check permissions on current subscription
az role assignment list --assignee $(az account show --query user.name -o tsv) --output table

# Verify you're in the work subscription
az account show --query name -o tsv
```

---

## 📖 Quick Reference Card

| Task | Command |
|------|---------|
| **Login** | `az login` |
| **Show current subscription** | `az account show --query name -o tsv` |
| **List all subscriptions** | `az account list -o table` |
| **Find work subscription** | `az account list -o table \| grep -i "visual studio"` |
| **Switch by name** | `az account set --subscription "Visual Studio"` |
| **Switch by ID** | `az account set --subscription "<id>"` |
| **Verify switch** | `az account show --query name -o tsv` |
| **Get subscription ID** | `az account show --query id -o tsv` |
| **Check permissions** | `az role assignment list --assignee $(az account show --query user.name -o tsv) -o table` |

---

## 🎯 Recommended Workflow

**Daily startup routine:**

```bash
# 1. Login (if needed)
az login

# 2. Check current subscription
echo "Current subscription:"
az account show --query name -o tsv

# 3. Switch to work if needed
az account set --subscription "Visual Studio"

# 4. Verify
echo "Now using:"
az account show --query name -o tsv

# 5. Deploy
./deploy.sh
```

**Create an alias in ~/.zshrc or ~/.bashrc:**

```bash
# Add to your shell config file
alias azwork='az account set --subscription "Visual Studio" && az account show --query name -o tsv'
alias azpersonal='az account set --subscription "Pay-As-You-Go" && az account show --query name -o tsv'
alias azcheck='az account show --query "{Name:name, ID:id}" -o table'
```

Then reload your shell:
```bash
source ~/.zshrc  # or source ~/.bashrc
```

Now you can simply run:
```bash
azcheck      # See current subscription
azwork       # Switch to work
azpersonal   # Switch to personal
```

---

## 🔒 Security Note

The `az account set` command only affects the **current terminal session**. Each new terminal window/tab starts with the default subscription.

To permanently change your default subscription:
```bash
# This becomes the new default for all future sessions
az account set --subscription "Visual Studio"
```

Then verify in a **new terminal window**:
```bash
az account show --query name -o tsv
```

---

## 📚 Additional Resources

- [Azure CLI Documentation](https://docs.microsoft.com/cli/azure/)
- [Manage Azure subscriptions with Azure CLI](https://docs.microsoft.com/cli/azure/manage-azure-subscriptions-azure-cli)
- Project deployment scripts: `./deploy.sh`, `./destroy.sh`
