[CmdletBinding()]
param(
    [Parameter()]
    [string]
    $SubscriptionName = "ME-MngEnv981556-davidcra-1",

    [Parameter()]
    [string]
    $TerraformDirectory = (Resolve-Path (Join-Path $PSScriptRoot "..\..\terraform")).Path,

    [Parameter(Mandatory = $true)]
    [string]
    $DeploymentLabel,

    [Parameter()]
    [string]
    $VnetAddressSpace = "192.168.0.0/23",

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

function Ensure-AzureSubscription {
    param([string]$DesiredSubscription)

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

    if ($DesiredSubscription -and $account.name -ne $DesiredSubscription) {
        Write-Host "Switching Azure CLI context to '$DesiredSubscription'." -ForegroundColor Yellow
        az account set --subscription $DesiredSubscription | Out-Null
    }

    Write-Host "Active subscription: $($account.name) ($($account.id))" -ForegroundColor Green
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

function Select-ExistingWorkspace {
    param([string]$WorkspaceName)

    $listOutput = Invoke-TerraformCommand -Command "workspace" -Arguments @("list")

    $listText = ($listOutput | Out-String)
    $workspaces = $listText -split "(`r`n|`n|`r)" |
        ForEach-Object { ($_ -replace '^\s*\*\s*', '').Trim() } |
        Where-Object { $_ }

    if ($workspaces -notcontains $WorkspaceName) {
        throw "Terraform workspace '$WorkspaceName' does not exist. Use the deploy script with the same label before attempting undeploy."
    }

    Write-Host "Selecting Terraform workspace '$WorkspaceName'." -ForegroundColor Cyan
    Invoke-TerraformCommand -Command "workspace" -Arguments @("select", $WorkspaceName) | Out-Null
}

$accountContext = Ensure-AzureSubscription -DesiredSubscription $SubscriptionName

if (-not (Test-Path $TerraformDirectory)) {
    throw "Terraform directory '$TerraformDirectory' was not found."
}

$sanitizedLabel = Get-SanitizedLabel -Label $DeploymentLabel
$workspaceName   = "sandbox-$sanitizedLabel"
$resourceGroup   = "ai-lz-rg-$sanitizedLabel"
$vnetName        = "ai-lz-vnet-$sanitizedLabel"

Write-Host "Tearing down deployment label '$sanitizedLabel'." -ForegroundColor Cyan
Write-Host "Resource group: $resourceGroup" -ForegroundColor Cyan
Write-Host "Virtual network: $vnetName ($VnetAddressSpace)" -ForegroundColor Cyan

Push-Location -Path $TerraformDirectory
try {
    $runDir = New-DeploymentRunDirectory -DeploymentLabel $sanitizedLabel -Operation "undeploy"
    $summary = [ordered]@{
        deploymentLabel = $sanitizedLabel
        operation       = "undeploy"
        terraformDir    = $TerraformDirectory
        start           = (Get-Date).ToString("o")
        steps           = @()
    }

    $transcriptPath = Join-Path $runDir "undeploy.transcript.txt"
    Start-Transcript -Path $transcriptPath -Force | Out-Null

    Invoke-TimedStep -Summary $summary -Name "terraform.init" -Action {
        Write-Host "Initializing Terraform backend/modules..." -ForegroundColor Cyan
        Invoke-TerraformCommand -Command "init" -Arguments @("-upgrade")
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.workspace.select" -Action {
        Select-ExistingWorkspace -WorkspaceName $workspaceName
    }

    $varArguments = @(
        "-var", "resource_group_name=$resourceGroup",
        "-var", "vnet_name=$vnetName",
        "-var", "vnet_address_space=$VnetAddressSpace"
    )

    $destroyArgs = $varArguments
    if ($AutoApprove) {
        $destroyArgs += "-auto-approve"
    }

    if ($AutoApprove) {
        Invoke-TimedStep -Summary $summary -Name "safety.confirm.autoApprove" -Action {
            Confirm-AutoApproveOperation -DeploymentLabel $sanitizedLabel -Operation "undeploy/destroy" -SubscriptionName $SubscriptionName -SubscriptionId $accountContext.id -ResourceGroupName $resourceGroup
        }
    }

    Invoke-TimedStep -Summary $summary -Name "terraform.destroy" -Action {
        Write-Host "Destroying sandbox deployment in workspace '$workspaceName'..." -ForegroundColor Yellow
        Invoke-TerraformCommand -Command "destroy" -Arguments $destroyArgs
    }
}
finally {
    if ($null -ne $summary) {
        $summary["end"] = (Get-Date).ToString("o")
        $summaryPath = Join-Path $runDir "undeploy.summary.json"
        $summary | ConvertTo-Json -Depth 10 | Out-File -FilePath $summaryPath -Encoding utf8
    }

    try {
        Stop-Transcript | Out-Null
    }
    catch {
        # Ignore transcript cleanup failures.
    }

    Pop-Location
}
