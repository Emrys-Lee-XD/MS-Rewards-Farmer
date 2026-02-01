#!/usr/bin/env pwsh
# randomrun.ps1
# -----------------------------------------------------------------------------
# MS Rewards Farmer Scheduler
# -----------------------------------------------------------------------------
# This script runs the MS-Rewards-Farmer project once daily at a random time
# between 02:30 AM and 04:30 AM. It includes logic for retries, logging, and
# notifications via Apprise.
#
# Usage:
#   pwsh ./randomrun.ps1
#
# Configuration:
#   - Place this script in the root of your MS-Rewards-Farmer directory.
#   - Or set MSRF_PROJECT_PATH environment variable to the project location.
#   - Set APPRISE_URL environment variable for notifications (e.g., Discord).
# -----------------------------------------------------------------------------

$ErrorActionPreference = "Stop"

# --- Configuration ---

# 1. Project Path
# Default: The directory where this script is located.
$currentScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectPath = $env:MSRF_PROJECT_PATH

if ([string]::IsNullOrWhiteSpace($projectPath)) {
    $projectPath = $currentScriptDir
}

# 2. Logging
# Default: A 'logs' folder in the script directory.
$logDir = $env:MSRF_LOG_DIR
if ([string]::IsNullOrWhiteSpace($logDir)) {
    $logDir = Join-Path $currentScriptDir "logs"
}
if (-not (Test-Path -LiteralPath $logDir)) {
    New-Item -ItemType Directory -Force -Path $logDir | Out-Null
}

# 3. Notifications (Apprise)
# Set APPRISE_URL in your environment (e.g., discord://webhook_id/token)
$appriseTarget = $env:APPRISE_URL
$appriseEnabled = -not [string]::IsNullOrWhiteSpace($appriseTarget)

# 4. Logic Settings
$maxFailRounds = 3

# --- Helper Functions ---

function Write-LogLine {
    param([string]$Message)
    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Write-Host $line
}

function Send-Notification {
    param(
        [string]$Title,
        [string]$Body
    )

    if (-not $appriseEnabled) { return }

    try {
        # Calls 'apprise' from the system PATH
        & apprise "-t" $Title "-b" $Body $appriseTarget | Out-Null
        Write-LogLine "Notification sent via Apprise: $Title"
    } catch {
        Write-LogLine "Failed to send notification: $_"
    }
}

function Get-RandomRunTime {
    param([datetime]$Now)

    # Define daily window: 02:30 AM to 04:30 AM
    $todayStart = Get-Date -Year $Now.Year -Month $Now.Month -Day $Now.Day -Hour 2 -Minute 30 -Second 0
    $todayEnd   = $todayStart.AddHours(2)

    if ($Now -lt $todayStart) {
        # Before window: Schedule for today
        $windowStart = $todayStart
        $windowEnd   = $todayEnd
    } elseif ($Now -le $todayEnd) {
        # Inside window: Schedule from Now until end of window
        $windowStart = $Now
        $windowEnd   = $todayEnd
    } else {
        # After window: Schedule for tomorrow
        $tomorrow    = $Now.AddDays(1)
        $windowStart = Get-Date -Year $tomorrow.Year -Month $tomorrow.Month -Day $tomorrow.Day -Hour 2 -Minute 30 -Second 0
        $windowEnd   = $windowStart.AddHours(2)
    }

    $totalSeconds = [int](($windowEnd - $windowStart).TotalSeconds)
    if ($totalSeconds -le 0) { return $Now }

    $offset = Get-Random -Minimum 0 -Maximum $totalSeconds
    return $windowStart.AddSeconds($offset)
}

function Invoke-FarmerOnce {
    param(
        [string]$ProjectPath,
        [string]$LogFile
    )

    if (-not (Test-Path -LiteralPath $ProjectPath)) {
        throw "Project path not found: $ProjectPath"
    }

    Write-LogLine "Starting main.py in: $ProjectPath"
    
    # Command to run in Bash:
    # 1. Change directory
    # 2. Activate virtual environment (using . for compatibility)
    # 3. Run python script
    # 4. Redirect output to log file AND stderr to stdout
    $bashCommand = "cd '$ProjectPath' && . venv/bin/activate && python main.py >> '$LogFile' 2>&1"

    # Execute via Bash
    try {
        & bash -lc $bashCommand
        return $LASTEXITCODE
    } catch {
        Write-LogLine "Execution error: $_"
        return 1
    }
}

# --- Main Loop ---

Write-LogLine "Script started. Monitoring schedule..."

$nextPlannedRun = $null

while ($true) {
    $now = Get-Date
    if ($null -eq $nextPlannedRun) {
        $nextPlannedRun = Get-RandomRunTime -Now $now
    }

    $waitSeconds = [int](($nextPlannedRun - $now).TotalSeconds)

    if ($waitSeconds -gt 0) {
        Write-LogLine ("Next run scheduled for: {0} (Waiting {1} seconds)" -f $nextPlannedRun, $waitSeconds)
        Start-Sleep -Seconds $waitSeconds
    } else {
        Write-LogLine "Scheduled time reached. Preparing to run."
    }

    # Execution Block
    $stopScript = $false
    $attempt = 0
    $failCount = 0

    while ($true) {
        $attempt++
        $dateStamp = Get-Date -Format "yyyyMMdd-HHmm"
        $runLog = Join-Path $logDir ("run-$dateStamp.log")

        Write-LogLine ("Attempt #{0} executing... (Log: {1})" -f $attempt, $runLog)

        $exitCode = Invoke-FarmerOnce -ProjectPath $projectPath -LogFile $runLog

        if ($exitCode -eq 0) {
            Write-LogLine "Run successful."
            
            # Reset schedule for tomorrow
            $nextPlannedRun = Get-RandomRunTime -Now (Get-Date)
            
            Send-Notification -Title "MS Rewards Farmer Success" -Body "Run finished successfully (Attempt #$attempt). Next run: $nextPlannedRun"
            break # Exit retry loop
        } else {
            $failCount++
            Write-LogLine ("Run failed with Exit Code: {0}. Failures: {1}/{2}" -f $exitCode, $failCount, $maxFailRounds)

            if ($failCount -ge $maxFailRounds) {
                Write-LogLine "Max consecutive failures reached. Terminating script."
                Send-Notification -Title "MS Rewards Farmer Terminated" -Body "Script terminated after $failCount failures. Check logs: $runLog"
                $stopScript = $true
                break
            } else {
                Send-Notification -Title "MS Rewards Farmer Failed" -Body "Run failed (Exit Code $exitCode). Retrying... Log: $runLog"
                
                # Random retry delay (0 to 20 minutes)
                $retrySeconds = Get-Random -Minimum 0 -Maximum 1200
                Write-LogLine ("Retrying in $retrySeconds seconds...")
                Start-Sleep -Seconds $retrySeconds
            }
        }
    }

    if ($stopScript) {
        break
    }
}