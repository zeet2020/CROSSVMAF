#Requires -Version 7.0
<#
Replays an explicitly selected GPU experiment in a child process. The calling
shell's environment is unchanged. "baseline" means this build with experiments
disabled; historical comparisons require a separately frozen executable.
#>
[CmdletBinding()]
param(
    [ValidateSet('baseline', 'core', 'expanded')]
    [string] $Profile = 'core',
    [Parameter(Mandatory)] [string] $Reference,
    [Parameter(Mandatory)] [string] $Distorted,
    [Parameter(Mandatory)] [string] $Output,
    [string] $Model,
    [ValidateSet('software', 'auto', 'hardware')]
    [string] $Decode = 'software',
    [ValidateRange(0, 64)] [int] $DecoderThreads = 8,
    [ValidateRange(1, 64)] [int] $DecodedFrameQueue = 4,
    [switch] $VerifyCpu,
    [string] $Executable = (Join-Path $PSScriptRoot '../build/windows-release/apps/crossvmaf/Release/crossvmaf.exe')
)

$ErrorActionPreference = 'Stop'
$executablePath = (Resolve-Path -LiteralPath $Executable).Path
$referencePath = (Resolve-Path -LiteralPath $Reference).Path
$distortedPath = (Resolve-Path -LiteralPath $Distorted).Path
$outputPath = [IO.Path]::GetFullPath($Output, (Get-Location).Path)
$profilesPath = Join-Path $PSScriptRoot 'performance/gpu_optimization_profiles.json'
$profiles = Get-Content -LiteralPath $profilesPath -Raw | ConvertFrom-Json -AsHashtable

$startInfo = [Diagnostics.ProcessStartInfo]::new()
$startInfo.FileName = $executablePath
$startInfo.UseShellExecute = $false
$startInfo.CreateNoWindow = $true
foreach ($name in @($startInfo.Environment.Keys)) {
    if ($name.StartsWith('CROSSVMAF_', [StringComparison]::OrdinalIgnoreCase)) {
        [void] $startInfo.Environment.Remove($name)
    }
}
foreach ($entry in $profiles.profiles[$Profile].GetEnumerator()) {
    $startInfo.Environment[$entry.Key] = [string] $entry.Value
}
foreach ($argument in @(
    '--reference', $referencePath, '--distorted', $distortedPath,
    '--decode', $Decode, '--decoder-threads', [string] $DecoderThreads,
    '--decoded-frame-queue', [string] $DecodedFrameQueue,
    '--diagnostic-speed-chroma', '--output', $outputPath
)) {
    $startInfo.ArgumentList.Add($argument)
}
if ($Model) {
    $startInfo.ArgumentList.Add('--model')
    $startInfo.ArgumentList.Add($Model)
}
if ($VerifyCpu) { $startInfo.ArgumentList.Add('--verify-cpu') }

$process = [Diagnostics.Process]::Start($startInfo)
try {
    $process.WaitForExit()
    $resultCode = $process.ExitCode
} finally {
    $process.Dispose()
}
exit $resultCode
