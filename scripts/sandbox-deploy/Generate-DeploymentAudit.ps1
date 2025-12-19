[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroupName,

    [string]$OutputPath = "docs/deployment-audit.md"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-AzCliJson {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $fullArguments = $Arguments + @('--output', 'json', '--only-show-errors')
    $result = az @fullArguments

    if ([string]::IsNullOrWhiteSpace($result)) {
        return @()
    }

    return $result | ConvertFrom-Json
}

function Test-AzCliContext {
    try {
        return Invoke-AzCliJson -Arguments @('account', 'show')
    }
    catch {
        throw "Azure CLI context unavailable. Run 'az login' and ensure you have access to the target subscription."
    }
}

function ConvertTo-MarkdownCell {
    param(
        [string]$Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return '-'
    }

    return ($Value -replace '\|', '\\|')
}

function Get-ItemCount {
    param(
        $InputObject
    )

    if ($null -eq $InputObject) {
        return 0
    }

    if ($InputObject -is [System.Collections.ICollection]) {
        return $InputObject.Count
    }

    if ($InputObject -is [System.Collections.IEnumerable]) {
        return ($InputObject | Measure-Object).Count
    }

    return 0
}

$account = Test-AzCliContext
$subscriptionId = $account.id
$tenantId = $account.tenantId

Write-Host "Collecting resources from '$ResourceGroupName'..." -ForegroundColor Cyan
$resources = @(Invoke-AzCliJson -Arguments @('resource', 'list', '--resource-group', $ResourceGroupName))

if ((Get-ItemCount $resources) -eq 0) {
    throw "No resources found in resource group '$ResourceGroupName'."
}

$sortedResources = @($resources | Sort-Object type, name)
$timestamp = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')

$resourceSections = @()
$groupedResources = $sortedResources | Group-Object type | Sort-Object Name

foreach ($group in $groupedResources) {
    $sectionLines = @()
    $sectionLines += "### $($group.Name)"
    $sectionLines += ''
    $sectionLines += '| Resource | Type | Location |'
    $sectionLines += '| --- | --- | --- |'

    foreach ($resource in ($group.Group | Sort-Object name)) {
        $sectionLines += "| $(ConvertTo-MarkdownCell($resource.name)) | $(ConvertTo-MarkdownCell($resource.type)) | $(ConvertTo-MarkdownCell($resource.location)) |"
    }

    $resourceSections += ($sectionLines -join "`n")
}

$summaryTable = @()
$summaryTable += '| Field | Value |'
$summaryTable += '| --- | --- |'
$summaryTable += "| Resource Group | $(ConvertTo-MarkdownCell($ResourceGroupName)) |"
$summaryTable += "| Subscription | $(ConvertTo-MarkdownCell($subscriptionId)) |"
$summaryTable += "| Tenant | $(ConvertTo-MarkdownCell($tenantId)) |"
$summaryTable += "| Resource Count | $(Get-ItemCount $sortedResources) |"
$summaryTable += "| Generated | $(ConvertTo-MarkdownCell($timestamp)) |"

$sb = New-Object System.Text.StringBuilder
$null = $sb.AppendLine("# Deployment Audit - $ResourceGroupName")
$null = $sb.AppendLine()
$null = $sb.AppendLine("## Summary")
$null = $sb.AppendLine()
$null = $sb.AppendLine(($summaryTable -join "`n"))
$null = $sb.AppendLine()
$null = $sb.AppendLine('## Resource Inventory')
$null = $sb.AppendLine()
$null = $sb.AppendLine(($resourceSections -join "`n`n"))

if ([System.IO.Path]::IsPathRooted($OutputPath)) {
    $fullOutputPath = [System.IO.Path]::GetFullPath($OutputPath)
}
else {
    $fullOutputPath = [System.IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputPath))
}

$targetDirectory = Split-Path -Parent $fullOutputPath
if ([string]::IsNullOrWhiteSpace($targetDirectory)) {
    $targetDirectory = (Get-Location).Path
}

if (-not (Test-Path -LiteralPath $targetDirectory)) {
    New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
}

Set-Content -LiteralPath $fullOutputPath -Value $sb.ToString() -Encoding utf8
Write-Host "Audit file written to $fullOutputPath" -ForegroundColor Green

return $fullOutputPath
