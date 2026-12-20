param([string]$Dmd = $env:DMD)
$ErrorActionPreference = 'Stop'
if (-not $Dmd) {
    $cmd = Get-Command dmd -ErrorAction SilentlyContinue
    if ($cmd) {
        $Dmd = $cmd.Source
    } else {
        Write-Host 'error: dmd not found on PATH; pass -Dmd <path> or set the DMD environment variable'
        exit 1
    }
}
$root = Split-Path $PSScriptRoot -Parent
$build = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force -Path $build | Out-Null
$srcFiles = @('geom', 'json', 'png', 'util') | ForEach-Object { Join-Path $root ("src\" + $_ + ".d") }
$srcFiles += Join-Path $PSScriptRoot 'harness.d'
$tests = @('geom_test', 'json_test', 'png_test', 'util_test')
$fail = 0
foreach ($t in $tests) {
    $exe = Join-Path $build "$t.exe"
    & $dmd -betterC -I"$root\src" -I"$PSScriptRoot" -of"$exe" "$PSScriptRoot\$t.d" $srcFiles
    if ($LASTEXITCODE -ne 0) {
        Write-Host "$t : COMPILE FAILED"
        $fail = 1
        continue
    }
    Push-Location $build
    & $exe
    if ($LASTEXITCODE -ne 0) {
        Write-Host "$t : TESTS FAILED"
        $fail = 1
    }
    Pop-Location
}
exit $fail