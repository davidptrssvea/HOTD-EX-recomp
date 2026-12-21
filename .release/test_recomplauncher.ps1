# Windows PowerShell 5.1. No arcade files or downloads required.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$profileJson=Get-Content -LiteralPath "$root/recomplauncher.json" -Raw | ConvertFrom-Json
$package=Get-Content -LiteralPath "$root/package-manifest.json" -Raw | ConvertFrom-Json
foreach($file in @('recomplauncher.json',$profileJson.start.program[0],$profileJson.prepare.program[0])){
    $entry=@($package.files | Where-Object path -eq $file)
    if($entry.Count -ne 1 -or $entry[0].sha256 -ne (Get-FileHash -LiteralPath (Join-Path $root $file)).Hash){throw "Missing or stale package entry for $file"}
}
if(!$profileJson.prepare.keeps_copy -or $profileJson.inputs[0].role -ne 'game'){throw 'Missing game input or retained copy support'}
$base=Join-Path ([IO.Path]::GetTempPath()) ('RL test '+[Guid]::NewGuid().ToString('N'))
$game=$profileJson.folders.game[0].path.Replace('{data}',$base)
$dump=Split-Path (Split-Path ($profileJson.prepare.done[2].Replace('{data}',$base)) -Parent) -Parent
$tools=Join-Path $base 'tools/msys64'
[void][IO.Directory]::CreateDirectory((Join-Path $dump 'fs'))
. "$root/tools/setup_support.ps1"
function Assert-Rejected([string]$Source,[switch]$ReuseCopy){
    try{Test-BuilderPreflight $root $Source $game $tools -ReuseCopy:$ReuseCopy}
    catch{if($_.Exception.Message -like '*outside your original dump*'){return};throw}
    throw 'Unsafe overlapping paths were accepted.'
}
Assert-Rejected $dump
Assert-Rejected (Join-Path $game 'other') -ReuseCopy
Test-BuilderPreflight $root $dump $game $tools -ReuseCopy
Write-Host 'PASS: packaged manifest, entry points and retained dump isolation.'
