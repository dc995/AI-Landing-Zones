[CmdletBinding()]
param(
    [Parameter()]
    [string]
    $SubscriptionName = "ME-MngEnv981556-davidcra-1",

    [Parameter()]
    [string]
    $TerraformDirectory = (Resolve-Path (Join-Path $PSScriptRoot "..\..\terraform")).Path,

    [Parameter()]
    [string]
    $DeploymentLabel = "sandbox01",

    [Parameter()]
    [string]
    $Location = "eastus2",

    [Parameter()]
    [string[]]
    $AllowedLocations = @(
        "centralus",
        "eastus",
        "eastus2",
        "northcentralus",
        "southcentralus",
        "westcentralus",
        "westus",
        "westus2"
    ),

    [Parameter()]
    [string]
    $VnetAddressSpace = "192.168.0.0/23",

    [Parameter()]
    [switch]
    $EnableCustomerManagedKeys,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]
    $CustomerManagedKeyName = "cmk",

    [switch]
    $AutoApprove
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function New-DeploymentRunDirectory {
    param(
        [Parameter(Mandatory)]
        [string]$DeploymentLabel,
        [Parameter(Mandatory)]
        [string]$Operation
    )

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $runRoot = Join-Path $PSScriptRoot "runs"
    $runDir = Join-Path $runRoot (Join-Path $DeploymentLabel "$timestamp-$Operation")
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    return $runDir
}

function Invoke-TimedStep {
    param(
        [Parameter(Mandatory)]
        [hashtable]$Summary,
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [scriptblock]$Action
    )

    $start = Get-Date
    try {
        & $Action
        $success = $true
    }
    catch {
        $success = $false
        $err = $_
    }
    finally {
        $end = Get-Date
        $duration = ($end - $start).TotalSeconds
        $step = [ordered]@{
            name            = $Name
            start           = $start.ToString("o")
            end             = $end.ToString("o")
            durationSeconds = [math]::Round($duration, 3)
            success         = $success
        }
        if ($LASTEXITCODE -ne $null) {
            $step["lastExitCode"] = $LASTEXITCODE
        }
        $Summary.steps += $step
    }

    if (-not $success) {
        throw $err
    }
}

$normalizedAllowedLocations = $AllowedLocations |
    ForEach-Object {
        if ($null -eq $_) {
            return
        }

        $trimmed = $_.ToString().Trim()
        if (-not $trimmed) {
            return
        }

        $trimmed.ToLower()
    } |
    Where-Object { $_ }

if (-not $normalizedAllowedLocations) {
    throw "AllowedLocations must include at least one region."
}

$normalizedLocation = if ($null -ne $Location) { $Location.Trim() } else { "" }
if (-not $normalizedLocation) {
    throw "Location cannot be empty."
}

$normalizedLocation = $normalizedLocation.ToLower()

if ($normalizedAllowedLocations -notcontains $normalizedLocation) {
    throw "Location '$Location' is not in the allowed list: $($AllowedLocations -join ', ')"
}

$Location = $normalizedLocation

function Ensure-AzureSubscription {
    param(
        [string]$DesiredSubscription
    )

    Write-Host "Checking Azure CLI login context..." -ForegroundColor Cyan

    $account = $null
    try {
        $account = az account show --output json | ConvertFrom-Json
    }
    catch {
        Write-Warning "Azure CLI session not found. Launching 'az login'."
        az login --use-device-code | Out-Null
        $account = az account show --output json | ConvertFrom-Json
    }

    if (-not $account) {
        throw "Unable to determine Azure CLI account context."
    }

    if ($DesiredSubscription -and $account.name -ne $DesiredSubscription) {
        Write-Host "Switching Azure CLI context to '$DesiredSubscription'." -ForegroundColor Yellow
        az account set --subscription $DesiredSubscription | Out-Null
        $account = az account show --output json | ConvertFrom-Json
    }

    Write-Host "Active subscription: $($account.name) ($($account.id))" -ForegroundColor Green
    return $account
}

function Set-TerraformAzureContext {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Account
    )

    Write-Host "Exporting Azure context to Terraform environment variables..." -ForegroundColor Cyan

    $script:OriginalArmEnvironment = @{
        ARM_SUBSCRIPTION_ID = $env:ARM_SUBSCRIPTION_ID
        ARM_TENANT_ID       = $env:ARM_TENANT_ID
    }

    $env:ARM_SUBSCRIPTION_ID = $Account.id
    if ($Account.tenantId) {
        $env:ARM_TENANT_ID = $Account.tenantId
    }
}

function Reset-TerraformAzureContext {
    if (-not $script:OriginalArmEnvironment) {
        return
    }

    Write-Host "Restoring prior ARM_* environment variables." -ForegroundColor DarkGray
    $env:ARM_SUBSCRIPTION_ID = $script:OriginalArmEnvironment.ARM_SUBSCRIPTION_ID
    $env:ARM_TENANT_ID       = $script:OriginalArmEnvironment.ARM_TENANT_ID
}

function Get-PublicIpCidr {
    try {
        $ip = (Invoke-RestMethod -Uri "https://api.ipify.org/" -TimeoutSec 5).Trim()
    }
    catch {
        Write-Warning "Unable to automatically detect public IP address: $($_.Exception.Message)"
        return $null
    }

    if ($ip -match '^(?:\d{1,3}\.){3}\d{1,3}$') {
        return "$ip/32"
    }

    Write-Warning "Received unexpected IP response '$ip' when detecting public IP."
    return $null
}

function Invoke-TerraformCommand {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    $tfExe = Get-Command terraform -ErrorAction Stop
    Write-Host "terraform $Command $($Arguments -join ' ')" -ForegroundColor DarkGray
    & $tfExe.Path $Command @Arguments
}

function Get-SanitizedLabel {
    param([string]$Label)

    if ([string]::IsNullOrWhiteSpace($Label)) {
        throw "Deployment label cannot be empty."
    }

    $safe = ($Label -replace "[^a-zA-Z0-9-]", "").ToLower()
    if ([string]::IsNullOrWhiteSpace($safe)) {
        throw "Deployment label '$Label' does not contain any supported characters."
    }

    return $safe
}

function Confirm-AutoApproveOperation {
    param(
        [Parameter(Mandatory)]
        [string]$DeploymentLabel,
        [Parameter(Mandatory)]
        [string]$Operation,
        [Parameter(Mandatory)]
        [string]$SubscriptionName,
        [Parameter(Mandatory)]
        [string]$SubscriptionId,
        [Parameter(Mandatory)]
        [string]$ResourceGroupName
    )

    if (-not $AutoApprove) {
        return
    }

    if ([Console]::IsInputRedirected) {
        Write-Warning "Auto-approve is enabled in non-interactive mode. Proceeding without an additional confirmation prompt."
        return
    }

    Write-Host "" 
    Write-Host "SAFETY CHECK (Auto-Approve)" -ForegroundColor Yellow
    Write-Host "Operation: $Operation" -ForegroundColor Yellow
    Write-Host "Deployment label: $DeploymentLabel" -ForegroundColor Yellow
    Write-Host "Resource group: $ResourceGroupName" -ForegroundColor Yellow
    Write-Host "Subscription: $SubscriptionName ($SubscriptionId)" -ForegroundColor Yellow
    Write-Host "" 
    $response = Read-Host "Type the deployment label ('$DeploymentLabel') to continue"
    if ($response -ne $DeploymentLabel) {
        throw "Confirmation failed. Expected '$DeploymentLabel'. Aborting to prevent accidental auto-approve."
    }
}

function Ensure-TerraformWorkspace {
    param([string]$WorkspaceName)

    $listOutput = Invoke-TerraformCommand -Command "workspace" -Arguments @("list")

    $listText = ($listOutput | Out-String)
    $workspaces = $listText -split "(`r`n|`n|`r)" |
        ForEach-Object { ($_ -replace '^\s*\*\s*', '').Trim() } |
        Where-Object { $_ }

    if ($workspaces -notcontains $WorkspaceName) {
        Write-Host "Creating Terraform workspace '$WorkspaceName'." -ForegroundColor Yellow
        Invoke-TerraformCommand -Command "workspace" -Arguments @("new", $WorkspaceName) | Out-Null
    }

    Write-Host "Selecting Terraform workspace '$WorkspaceName'." -ForegroundColor Cyan
    Invoke-TerraformCommand -Command "workspace" -Arguments @("select", $WorkspaceName) | Out-Null
}

$accountContext = Ensure-AzureSubscription -DesiredSubscription $SubscriptionName

Set-TerraformAzureContext -Account $accountContext

if (-not (Test-Path $TerraformDirectory)) {
    throw "Terraform directory '$TerraformDirectory' was not found."
}

$sanitizedLabel = Get-SanitizedLabel -Label $DeploymentLabel
$workspaceName   = "sandbox-$sanitizedLabel"
$resourceGroup   = "ai-lz-rg-$sanitizedLabel"
$vnetName        = "ai-lz-vnet-$sanitizedLabel"
$planFile        = "sandbox-$sanitizedLabel.tfplan"
$runnerIpCidr    = Get-PublicIpCidr

Write-Host "Using Terraform configuration in '$TerraformDirectory'." -ForegroundColor Cyan
Write-Host "Deployment label: $sanitizedLabel" -ForegroundColor Cyan
Write-Host "Deployment region (allowed set): $Location ($($AllowedLocations -join ', '))" -ForegroundColor Cyan
Write-Host "Resource group: $resourceGroup" -ForegroundColor Cyan
Write-Host "Virtual network: $vnetName ($VnetAddressSpace)" -ForegroundColor Cyan
if ($runnerIpCidr) {
    Write-Host "Allowing deployer public IP $runnerIpCidr for Key Vault bootstrap." -ForegroundColor Cyan
}

Push-Location -Path $TerraformDirectory
try {
    $runDir = New-DeploymentRunDirectory -DeploymentLabel $sanitizedLabel -Operation "deploy"
    $summary = [ordered]@{
        deploymentLabel = $sanitizedLabel
        operation       = "deploy"
        terraformDir    = $TerraformDirectory
        enableCustomerManagedKeys = [bool]$EnableCustomerManagedKeys
        customerManagedKeyName    = $CustomerManagedKeyName
        start           = (Get-Date).ToString("o")
        steps           = @()
    }

    $transcriptPath = Join-Path $runDir "deploy.transcript.txt"
    Start-Transcript -Path $transcriptPath -Force | Out-Null

    Invoke-TimedStep -Summary $summary -Name "terraform.init" -Action {
        Write-Host "Initializing Terraform backend/modules..." -ForegroundColor Cyan
        Invoke-TerraformCommand -Command "init" -Arguments @("-upgrade")
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.workspace.ensure" -Action {
        Ensure-TerraformWorkspace -WorkspaceName $workspaceName
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.fmt.check" -Action {
        Write-Host "Validating configuration..." -ForegroundColor Cyan
        Invoke-TerraformCommand -Command "fmt" -Arguments @("-check")
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.validate" -Action {
        Invoke-TerraformCommand -Command "validate" -Arguments @()
    }

    $varArguments = @(
        "-var", "resource_group_name=$resourceGroup",
        "-var", "location=$Location",
        "-var", "vnet_name=$vnetName",
        "-var", "vnet_address_space=$VnetAddressSpace"
    )

    if ($EnableCustomerManagedKeys) {
        $varArguments += @(
            "-var", "enable_customer_managed_keys=true",
            "-var", "customer_managed_key_name=$CustomerManagedKeyName"
        )
    }

    if ($runnerIpCidr) {
        $ipRuleLiteral = "[`"$runnerIpCidr`"]"
        $varArguments += @("-var", "key_vault_additional_ip_rules=$ipRuleLiteral")
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.plan" -Action {
        Write-Host "Generating sandbox plan ($planFile)..." -ForegroundColor Cyan
        Invoke-TerraformCommand -Command "plan" -Arguments ($varArguments + @("-out", $planFile))
    }

    $planPath = Join-Path $TerraformDirectory $planFile
    if (Test-Path $planPath) {
        Copy-Item -Path $planPath -Destination (Join-Path $runDir $planFile) -Force
    }

    if ($AutoApprove) {
        Invoke-TimedStep -Summary $summary -Name "safety.confirm.autoApprove" -Action {
            Confirm-AutoApproveOperation -DeploymentLabel $sanitizedLabel -Operation "deploy/apply" -SubscriptionName $SubscriptionName -SubscriptionId $accountContext.id -ResourceGroupName $resourceGroup
        }

        Invoke-TimedStep -Summary $summary -Name "terraform.apply" -Action {
            Write-Host "Auto-approve flag detected. Applying sandbox plan..." -ForegroundColor Yellow
            Invoke-TerraformCommand -Command "apply" -Arguments @("-auto-approve", $planFile)
        }
    }
    else {
        Write-Host "Review '$TerraformDirectory/$planFile' in workspace '$workspaceName' and run 'terraform apply $planFile' when ready." -ForegroundColor Green
    }
}
finally {
    if ($null -ne $summary) {
        $summary["end"] = (Get-Date).ToString("o")
        $summaryPath = Join-Path $runDir "deploy.summary.json"
        $summary | ConvertTo-Json -Depth 10 | Out-File -FilePath $summaryPath -Encoding utf8
    }

    try {
        Stop-Transcript | Out-Null
    }
    catch {
        # Ignore transcript cleanup failures.
    }

    Reset-TerraformAzureContext
    Pop-Location
}
