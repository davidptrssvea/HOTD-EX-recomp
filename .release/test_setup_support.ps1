$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/setup_support.ps1"
function Get-Sha256([string]$Path){
    $sha=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Path))).Replace('-','')}finally{$sha.Dispose()}
}
function Assert-Throws([scriptblock]$Action,[string]$Pattern){
    $caught=$false
    try{& $Action}catch{if($_.Exception.Message -notmatch $Pattern){throw};$caught=$true}
    if(!$caught){throw "Expected error: $Pattern"}
}
$test=Join-Path ([IO.Path]::GetTempPath()) ('HOTD EX [2009] [Arcade] setup tests '+[char]0xe5+' '+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($test)
$source=Join-Path $test 'expected.dat';[IO.File]::WriteAllBytes($source,[byte[]](1,2,3,4,5))
$hash=Get-Sha256 $source;$script:downloads=0;$script:alwaysBad=$false
function Invoke-WebRequest {
    param([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec,$Headers)
    if ([IO.Path]::GetFileName($OutFile) -ne $OutFile) {throw 'Expected filename only for PowerShell 5.1'}
    $OutFile=Join-Path $PWD.Path $OutFile
    $script:downloads++
    if($script:alwaysBad -or $script:downloads -eq 1){[IO.File]::WriteAllText($OutFile,'truncated archive')}
    else{[IO.File]::WriteAllBytes($OutFile,[IO.File]::ReadAllBytes($source))}
}
# Use the real validation and atomic replacement, with deterministic HTTP payloads.
$before=$PWD.Path
$archive=Join-Path $test 'cache.exe';[IO.File]::WriteAllText($archive,'old bad cache')
Get-VerifiedBuilderArchive $archive @('https://primary.test/a','https://fallback.test/a') $hash 5 -DelaySeconds 0
if($script:downloads -ne 2 -or (Get-Sha256 $archive) -ne $hash){throw 'Fallback download failed'}
Get-VerifiedBuilderArchive $archive @('https://offline.test/a') $hash 5 -DelaySeconds 0
if($script:downloads -ne 2){throw 'Valid archive cache was not reused'}
$script:alwaysBad=$true
Assert-Throws {Get-VerifiedBuilderArchive $archive @('https://bad.test/a') ('F'*64) 5 -DelaySeconds 0} 'after 3 attempts'
if((Get-Sha256 $archive) -ne $hash){throw 'Failed download damaged the old cache'}
if($PWD.Path -ne $before){throw 'Download did not restore working directory'}
Write-Host 'PASS: bracketed paths, download fallback, cache preservation and working directory restoration.'
