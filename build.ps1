param([string]$Dmd = 'dmd')
$ErrorActionPreference = 'Stop'
$release = Join-Path $PSScriptRoot 'release'
New-Item -ItemType Directory -Force -Path $release | Out-Null
$exe = Join-Path $release 'meshtool.exe'
$sources = (Get-ChildItem -LiteralPath "$PSScriptRoot/src" -Filter '*.d').FullName
& $Dmd -betterC -O -release -inline -boundscheck=on "-J$PSScriptRoot/src" "-of$exe" $sources
if ($LASTEXITCODE) { throw "MeshTool build failed ($LASTEXITCODE)" }
Remove-Item -LiteralPath (Join-Path $release 'meshtool.obj') -ErrorAction SilentlyContinue
Write-Output $exe
