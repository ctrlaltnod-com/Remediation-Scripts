#Requires -Version 5.1
<#
.SYNOPSIS
    Detection script for low disk space on system drive - Intune Proactive Remediations
    
.DESCRIPTION
    Checks if the system drive (C:) has less than 10GB free space
    Returns exit code 1 if remediation is needed, 0 if system is healthy
    
.NOTES
    Author: ctrlaltnod.com
    Version: 2.0
    Created: 2025-11-18
    
.EXAMPLE
    .\Detect_LowDiskSpace.ps1
#>

#region Configuration
$MinimumFreeSpaceGB = 10
$SystemDrive = $env:SystemDrive
#endregion

#region Functions
function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('Info', 'Warning', 'Error')]
        [string]$Level = 'Info'
    )
    
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Output $logMessage
}

function Get-DiskSpaceInfo {
    param([string]$DriveLetter)
    
    try {
        $drive = Get-PSDrive -Name $DriveLetter.Replace(':', '') -PSProvider FileSystem -ErrorAction Stop
        
        $freeSpaceGB = [math]::Round($drive.Free / 1GB, 2)
        $totalSpaceGB = [math]::Round(($drive.Used + $drive.Free) / 1GB, 2)
        $usedSpaceGB = [math]::Round($drive.Used / 1GB, 2)
        $freeSpacePercent = [math]::Round(($drive.Free / ($drive.Used + $drive.Free)) * 100, 2)
        
        return @{
            Drive = $DriveLetter
            FreeSpaceGB = $freeSpaceGB
            TotalSpaceGB = $totalSpaceGB
            UsedSpaceGB = $usedSpaceGB
            FreeSpacePercent = $freeSpacePercent
        }
    }
    catch {
        Write-Log "Error retrieving disk space information: $_" -Level Error
        return $null
    }
}
#endregion

#region Main Script
try {
    Write-Log "=== Low Disk Space Detection Started ===" -Level Info
    Write-Log "Minimum free space threshold: $MinimumFreeSpaceGB GB" -Level Info
    
    # Get disk space information
    $diskInfo = Get-DiskSpaceInfo -DriveLetter $SystemDrive
    
    if ($null -eq $diskInfo) {
        Write-Log "Failed to retrieve disk information" -Level Error
        exit 1
    }
    
    # Log current state
    Write-Log "Drive: $($diskInfo.Drive)" -Level Info
    Write-Log "Total Space: $($diskInfo.TotalSpaceGB) GB" -Level Info
    Write-Log "Used Space: $($diskInfo.UsedSpaceGB) GB" -Level Info
    Write-Log "Free Space: $($diskInfo.FreeSpaceGB) GB ($($diskInfo.FreeSpacePercent)%)" -Level Info
    
    # Check if remediation is needed
    if ($diskInfo.FreeSpaceGB -lt $MinimumFreeSpaceGB) {
        Write-Log "LOW DISK SPACE DETECTED! Free space ($($diskInfo.FreeSpaceGB) GB) is below threshold ($MinimumFreeSpaceGB GB)" -Level Warning
        Write-Log "Remediation required" -Level Warning
        exit 1  # Remediation needed
    }
    else {
        Write-Log "Disk space is healthy. Free space: $($diskInfo.FreeSpaceGB) GB" -Level Info
        exit 0  # No remediation needed
    }
}
catch {
    Write-Log "Unexpected error: $_" -Level Error
    Write-Log $_.ScriptStackTrace -Level Error
    exit 1
}
finally {
    Write-Log "=== Low Disk Space Detection Completed ===" -Level Info
}
#endregion
