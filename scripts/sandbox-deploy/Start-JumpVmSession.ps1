[CmdletBinding()]
param(
    [string]$DeploymentLabel,
    [string]$ResourceGroup,
    [string]$BastionName,
    [string]$VmName,
    [int]$ResourcePort = 3389,
    [int]$LocalPort = 53389,
    [string]$KeyVaultName,
    [string]$SecretName = "jumpvm-local-admin",
    [string]$Username = ".\\jumpadmin",
    [switch]$UseCredentialCache
)

<#!
.SYNOPSIS
Automates Bastion tunneling, retrieves credentials from Key Vault, and launches MSTSC for jump VM access.
.DESCRIPTION
Creates a Bastion tunnel to the specified VM, pulls the password from Azure Key Vault, exports a temporary
credential file for mstsc, and cleans everything up after the RDP session ends. When no resource identifiers
are supplied the script enumerates sandbox deployments (resource groups prefixed with ai-lz-rg-) and lets you
pick the desired jump box by deployment label.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertFrom-JsonArray {
    param([string]$Json)

    if ([string]::IsNullOrWhiteSpace($Json)) {
        return @()
    }

    $parsed = $Json | ConvertFrom-Json -Depth 10
    if ($null -eq $parsed) {
        return @()
    }

    if ($parsed -is [array]) {
        return $parsed
    }

    return @($parsed)
}

function Get-SanitizedLabel {
    param([string]$Label)

    if ([string]::IsNullOrWhiteSpace($Label)) {
        return $null
    }

    $safe = ($Label -replace "[^a-zA-Z0-9-]", "").ToLower()
    if ([string]::IsNullOrWhiteSpace($safe)) {
        throw "Deployment label '$Label' does not contain any supported characters."
    }

    return $safe
}

function Get-SecretValue {
    param(
        [string]$Vault,
        [string]$Secret
    )

    $value = az keyvault secret show `
        --vault-name $Vault `
        --name $Secret `
        --query value `
        -o tsv

    if (-not $value) {
        throw "Secret '$Secret' not found in Key Vault '$Vault'."
    }

    return $value
}

function New-RandomPassword {
    param(
        [int]$Length = 24
    )

    $upper   = 'ABCDEFGHJKLMNPQRSTUVWXYZ'.ToCharArray()
    $lower   = 'abcdefghijkmnpqrstuvwxyz'.ToCharArray()
    $digits  = '23456789'.ToCharArray()
    $special = '!@#$%^&*-_=+?'.ToCharArray()
    $all     = $upper + $lower + $digits + $special

    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $bytes = New-Object byte[] ($Length)
    $rng.GetBytes($bytes)
    $chars = New-Object char[] ($Length)

    for ($i = 0; $i -lt $Length; $i++) {
        $chars[$i] = $all[$bytes[$i] % $all.Length]
    }

    # Enforce presence of each character class
    $chars[0] = $upper[$bytes[0] % $upper.Length]
    $chars[1] = $lower[$bytes[1] % $lower.Length]
    $chars[2] = $digits[$bytes[2] % $digits.Length]
    $chars[3] = $special[$bytes[3] % $special.Length]

    return -join $chars
}

function Get-SandboxDeploymentCandidates {
    param(
        [string]$LabelFilter,
        [string]$SecretName
    )

    $rgPrefix = "ai-lz-rg-"
    $sanitizedLabel = Get-SanitizedLabel -Label $LabelFilter
    $query = if ($sanitizedLabel) {
        "[?name=='${rgPrefix}${sanitizedLabel}']"
    }
    else {
        "[?starts_with(name, '${rgPrefix}')]"
    }

    $rgJson = az group list --query $query -o json 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw "Azure CLI failed to list resource groups. Run 'az login' and ensure you have access to the target subscription."
    }

    $resourceGroups = ConvertFrom-JsonArray -Json $rgJson
    if ($resourceGroups.Count -eq 0) {
        return @()
    }

    $candidates = @()
    foreach ($rg in $resourceGroups) {
        Write-Verbose "Inspecting resource group $($rg.name) for jump resources..."

        if ($rg.PSObject.Properties.Name -contains 'properties') {
            $state = $rg.properties.provisioningState
            if ($state -and $state -ne 'Succeeded') {
                Write-Verbose "Skipping $($rg.name); provisioning state is '$state'."
                continue
            }
        }

        $vmJson = az vm list -g $rg.name --query "[?contains(name, 'jump')]|[0]" -o json 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Verbose "Skipping $($rg.name); unable to enumerate virtual machines."
            continue
        }

        if ([string]::IsNullOrWhiteSpace($vmJson)) {
            Write-Verbose "Skipping $($rg.name); no VM containing 'jump' found."
            continue
        }

        $vmInfo = $vmJson | ConvertFrom-Json -Depth 10
        if (-not $vmInfo -or -not $vmInfo.name -or -not $vmInfo.id) {
            Write-Verbose "Skipping $($rg.name); unable to parse VM metadata."
            continue
        }

        $vmName = $vmInfo.name
        $vmId = $vmInfo.id
        $deployedOn = $null
        if ($vmInfo.PSObject.Properties.Name -contains 'timeCreated' -and $vmInfo.timeCreated) {
            try {
                $deployedOn = [datetime]::Parse($vmInfo.timeCreated)
            }
            catch {
                Write-Verbose "Unable to parse timeCreated for VM $vmName in $($rg.name)."
            }
        }

        $bastionResult = az network bastion list --resource-group $rg.name --query "[0].name" -o tsv 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($bastionResult)) {
            Write-Verbose "Skipping $($rg.name); bastion host not found."
            continue
        }

        $kvResult = az keyvault list --resource-group $rg.name --query "[].name" -o tsv 2>$null
        if ($LASTEXITCODE -ne 0) {
            Write-Verbose "Skipping $($rg.name); unable to enumerate Key Vaults."
            continue
        }
        $kvCandidates = $kvResult -split "`r?`n" | Where-Object { $_ -and $_.Trim() }
        if (-not $kvCandidates -or $kvCandidates.Count -eq 0) {
            Write-Verbose "Skipping $($rg.name); no Key Vaults found."
            continue
        }

        $kvWithSecret = $null
        foreach ($kvName in $kvCandidates) {
            $null = az keyvault secret show --vault-name $kvName --name $SecretName --query id -o tsv 2>$null
            if ($LASTEXITCODE -eq 0) {
                $kvWithSecret = $kvName
                break
            }
        }
        if (-not $kvWithSecret) {
            $kvWithSecret = $kvCandidates | Select-Object -First 1
        }

        if ($rg.name.StartsWith($rgPrefix)) {
            $label = $rg.name.Substring($rgPrefix.Length)
        }
        else {
            $label = $rg.name
        }
        $candidates += [pscustomobject]@{
            Label         = $label
            ResourceGroup = $rg.name
            Location      = $rg.location
            VmName        = $vmName
            VmId          = $vmId
            DeployedOn    = $deployedOn
            BastionName   = $bastionResult.Trim()
            KeyVaultName  = $kvWithSecret
        }
    }

    return $candidates
}

function Select-DeploymentContext {
    param(
        [array]$Candidates
    )

    if (-not $Candidates -or $Candidates.Count -eq 0) {
        return $null
    }

    if ($Candidates.Count -eq 1) {
        $single = $Candidates[0]
        Write-Host "Selected sandbox deployment '$($single.Label)' (resource group $($single.ResourceGroup))." -ForegroundColor Cyan
        return $single
    }

    $sortedCandidates = $Candidates | Sort-Object `
        @{ Expression = { if ($_.DeployedOn) { $_.DeployedOn } else { [datetime]::MinValue } }; Descending = $true },
        @{ Expression = { $_.Label }; Descending = $false }

    Write-Host "Multiple sandbox deployments detected (newest first):" -ForegroundColor Yellow
    $index = 1
    foreach ($candidate in $sortedCandidates) {
        $timestamp = if ($candidate.DeployedOn) { $candidate.DeployedOn.ToString('s') } else { 'unknown' }
        Write-Host ("[{0}] Label={1}, ResourceGroup={2}, DeployedOn={3}, Location={4}" -f $index, $candidate.Label, $candidate.ResourceGroup, $timestamp, $candidate.Location) -ForegroundColor DarkGray
        $index++
    }

    $defaultCandidate = $sortedCandidates | Select-Object -First 1
    if ($defaultCandidate) {
        $defaultStamp = if ($defaultCandidate.DeployedOn) { $defaultCandidate.DeployedOn.ToString('s') } else { 'unknown' }
        Write-Host ("Press Enter to connect to the most recent deployment '{0}' (deployed {1})." -f $defaultCandidate.Label, $defaultStamp) -ForegroundColor Cyan
    }

    while ($true) {
        $selection = Read-Host "Enter the label or number to select a deployment (default = newest)"
        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $sortedCandidates | Select-Object -First 1
        }

        $parsed = 0
        if ([int]::TryParse($selection, [ref]$parsed)) {
            if ($parsed -ge 1 -and $parsed -le $sortedCandidates.Count) {
                return $sortedCandidates[$parsed - 1]
            }
            Write-Warning "Selection '$selection' is outside the valid range."
            continue
        }

        $match = $Candidates | Where-Object { $_.Label -ieq $selection }
        if ($match) {
            return $match | Select-Object -First 1
        }

        Write-Warning "Deployment '$selection' was not found in the detected list."
    }
}

function Resolve-DeploymentContext {
    param(
        [string]$DeploymentLabel,
        [string]$SecretName
    )

    $candidates = Get-SandboxDeploymentCandidates -LabelFilter $DeploymentLabel -SecretName $SecretName
    if (-not $candidates -or $candidates.Count -eq 0) {
        if ($DeploymentLabel) {
            throw "No sandbox deployment matching label '$DeploymentLabel' was found. Specify explicit resource names if this sandbox uses a custom naming pattern."
        }
        return $null
    }

    return Select-DeploymentContext -Candidates $candidates
}

$tunnelJob = $null
$mstscProcess = $null
$credentialTarget = "TERMSRV/127.0.0.1:$LocalPort"
$cachedCredential = $false
$resolvedContext = $null
$vmIdFromContext = $null
$tunnelLogPath = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("alz-bastion-tunnel-{0}.log" -f ([guid]::NewGuid().ToString('N')))

if (-not $ResourceGroup -or -not $BastionName -or -not $VmName -or -not $KeyVaultName) {
    Write-Host "Attempting to resolve sandbox resources automatically..." -ForegroundColor Cyan
    $resolvedContext = Resolve-DeploymentContext -DeploymentLabel $DeploymentLabel -SecretName $SecretName
    if ($resolvedContext) {
        if (-not $ResourceGroup) { $ResourceGroup = $resolvedContext.ResourceGroup }
        if (-not $BastionName) { $BastionName = $resolvedContext.BastionName }
        if (-not $VmName) { $VmName = $resolvedContext.VmName }
        if (-not $KeyVaultName) { $KeyVaultName = $resolvedContext.KeyVaultName }
        if (-not $DeploymentLabel) { $DeploymentLabel = $resolvedContext.Label }
        if ($resolvedContext.PSObject.Properties.Name -contains 'VmId' -and $resolvedContext.VmId) {
            $vmIdFromContext = $resolvedContext.VmId
        }
    }
}

$missingFields = @()
if (-not $ResourceGroup) { $missingFields += 'ResourceGroup' }
if (-not $BastionName) { $missingFields += 'BastionName' }
if (-not $VmName) { $missingFields += 'VmName' }
if (-not $KeyVaultName) { $missingFields += 'KeyVaultName' }

if ($missingFields.Count -gt 0) {
    throw "Unable to resolve required parameters: $($missingFields -join ', '). Provide -DeploymentLabel or explicit resource names."
}

Write-Host "Resource group: $ResourceGroup" -ForegroundColor Cyan
Write-Host "Bastion host: $BastionName" -ForegroundColor Cyan
Write-Host "Jump VM: $VmName" -ForegroundColor Cyan
Write-Host "Key Vault: $KeyVaultName" -ForegroundColor Cyan

try {
    Write-Host "Retrieving password from Key Vault..." -ForegroundColor Cyan
    $secretFound = $true
    try {
        $passwordValue = Get-SecretValue -Vault $KeyVaultName -Secret $SecretName
    }
    catch {
        $secretFound = $false
    }

    if (-not $secretFound) {
        Write-Host "Secret '$SecretName' not found. Generating a new password..." -ForegroundColor Yellow
        $passwordValue = New-RandomPassword
        az keyvault secret set `
            --vault-name $KeyVaultName `
            --name $SecretName `
            --value $passwordValue `
            | Out-Null
        Write-Host "Stored new secret '$SecretName' in Key Vault '$KeyVaultName'." -ForegroundColor Green
    }

    Write-Warning "Password will be displayed in plain text for manual entry. Clear history afterward."
    Write-Host ("[{0}] Username: {1}; Password: {2}" -f (Get-Date -Format s), $Username, $passwordValue) -ForegroundColor Yellow

    $securePassword = ConvertTo-SecureString $passwordValue -AsPlainText -Force
    $credential = New-Object System.Management.Automation.PSCredential ($Username, $securePassword)

    if ($UseCredentialCache) {
        Write-Host "Caching credentials locally for this session..." -ForegroundColor Cyan
        $plainPassword = [System.Net.NetworkCredential]::new('', $credential.Password).Password
        $cmd = Start-Process -FilePath "cmdkey.exe" -ArgumentList "/generic:$credentialTarget", "/user:$($credential.UserName)", "/pass:$plainPassword" -NoNewWindow -PassThru
        $cmd.WaitForExit()
        if ($cmd.ExitCode -ne 0) {
            throw "Failed to cache credentials for $credentialTarget (exit code $($cmd.ExitCode))."
        }
        $cachedCredential = $true
    }
    else {
        Write-Host "Credential cache disabled; supply the username and password manually in the RDP prompt." -ForegroundColor Cyan
    }

    if (-not $vmIdFromContext) {
        Write-Host "Resolving VM resource ID..." -ForegroundColor Cyan
        $vmIdFromContext = az vm show -n $VmName -g $ResourceGroup --query id -o tsv 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $vmIdFromContext) {
            throw "Unable to resolve VM '$VmName' in resource group '$ResourceGroup'."
        }
    }

    Write-Host "Starting Bastion tunnel on localhost:$LocalPort ..." -ForegroundColor Cyan
    $tunnelJob = Start-Job -ScriptBlock {
        param($BastionName, $ResourceGroup, $VmId, $ResourcePort, $LocalPort, $LogPath)
        az network bastion tunnel `
            --name $BastionName `
            --resource-group $ResourceGroup `
            --target-resource-id $VmId `
            --resource-port $ResourcePort `
            --port $LocalPort 2>&1 | Tee-Object -FilePath $LogPath
    } -ArgumentList $BastionName, $ResourceGroup, $vmIdFromContext, $ResourcePort, $LocalPort, $tunnelLogPath

    $maxAttempts = 30
    $attempt = 0
    do {
        Start-Sleep -Seconds 1
        $attempt++
        $conn = Test-NetConnection -ComputerName 127.0.0.1 -Port $LocalPort -WarningAction SilentlyContinue

        if ($tunnelJob.State -in 'Failed','Stopped','Completed') {
            break
        }
    } until ($conn.TcpTestSucceeded -or $attempt -ge $maxAttempts)

    if (-not $conn.TcpTestSucceeded) {
        $jobState = if ($tunnelJob) { $tunnelJob.State } else { 'Unknown' }
        $logSnippet = $null
        if ($tunnelLogPath -and (Test-Path -Path $tunnelLogPath)) {
            $logSnippet = Get-Content -Path $tunnelLogPath -Tail 40
        }
        $detailMessage = "Bastion CLI job state: $jobState."
        if ($logSnippet) {
            $detailMessage += "`nCLI output:`n$($logSnippet -join [Environment]::NewLine)"
        }
        throw "Tunnel did not become ready on port $LocalPort. $detailMessage"
    }

    Write-Host "Launching mstsc (close the RDP window to end the session)..." -ForegroundColor Green
    $mstscProcess = Start-Process -FilePath "mstsc.exe" -ArgumentList "/v:127.0.0.1:$LocalPort" -PassThru
    $mstscProcess.WaitForExit()
}
finally {
    if ($mstscProcess -and -not $mstscProcess.HasExited) {
        $mstscProcess.CloseMainWindow() | Out-Null
        $mstscProcess.WaitForExit(2000) | Out-Null
        if (-not $mstscProcess.HasExited) {
            $mstscProcess.Kill()
        }
    }

    if ($tunnelJob) {
        if ($tunnelJob.State -eq 'Running') {
            Stop-Job $tunnelJob
        }
        Remove-Job $tunnelJob
    }

    if ($cachedCredential) {
        Start-Process -FilePath "cmdkey.exe" -ArgumentList "/delete:$credentialTarget" -NoNewWindow -Wait | Out-Null
    }

    if ($tunnelLogPath -and (Test-Path -Path $tunnelLogPath)) {
        Remove-Item -Path $tunnelLogPath -ErrorAction SilentlyContinue
    }
}
