#requires -Version 5.1

$ErrorActionPreference = 'Stop'
$logDirectory = Join-Path $env:ProgramData 'AibTssSetupProbe'
$logPath = Join-Path $logDirectory 'probe.log'
$tssPath = 'C:\TSS'
$zipPath = Join-Path $tssPath 'TSS.zip'

function Write-ProbeLog {
    param([string]$Message)

    $line = '{0} [AIB-TSS-PROBE] {1}' -f [DateTime]::UtcNow.ToString('o'), $Message
    Write-Host $line
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
}

$step = 'Initialize log'
try {
    New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null

    $step = 'Record execution identity'
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $sessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId
    Write-ProbeLog "START: Account=$($identity.Name); SID=$($identity.User.Value); Administrator=$isAdmin; SessionId=$sessionId; PID=$PID; PSVersion=$($PSVersionTable.PSVersion)"

    $step = 'Create TSS directory'
    Write-ProbeLog $step
    New-Item -ItemType Directory -Path $tssPath -Force | Out-Null

    $step = 'Set process execution policy and TLS'
    Write-ProbeLog $step
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned -Force
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Write-ProbeLog "ExecutionPolicy: Process=$(Get-ExecutionPolicy -Scope Process); Effective=$(Get-ExecutionPolicy)"

    $step = 'Download TSS ZIP with BITS'
    Write-ProbeLog $step
    Start-BitsTransfer -Source 'https://aka.ms/getTSS' -Destination $zipPath -RetryInterval 60 -RetryTimeout 120
    Write-ProbeLog "DOWNLOAD_OK: $zipPath; Bytes=$((Get-Item -LiteralPath $zipPath).Length)"

    $step = 'Expand TSS ZIP'
    Write-ProbeLog $step
    Expand-Archive -LiteralPath $zipPath -DestinationPath $tssPath -Force
    Set-Location -LiteralPath $tssPath
    if (-not (Test-Path -LiteralPath '.\TSS.ps1' -PathType Leaf)) {
        throw "TSS.ps1 was not found in $tssPath after extraction."
    }

    $step = 'Record completion'
    Write-ProbeLog 'PROBE_COMPLETE: TSS was extracted but not run. Exiting with 42 intentionally to retain the build VM.'
} catch {
    $failure = "PROBE_FAILED: Step=$step; ErrorId=$($_.FullyQualifiedErrorId); Message=$($_.Exception.Message)"
    Write-Error -Message $failure -ErrorAction Continue
    if (Test-Path -LiteralPath $logDirectory -PathType Container) {
        Write-ProbeLog $failure
    }
    exit 1
}

exit 42
