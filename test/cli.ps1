$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$exe = Join-Path $root 'release/meshtool.exe'
$work = Join-Path $PSScriptRoot 'build/cli cases'
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Invoke-MeshCheck {
    param([int]$Expected = 0, [Parameter(ValueFromRemainingArguments)][string[]]$Arguments)
    $response = & $exe @Arguments --json
    $code = $LASTEXITCODE
    $data = $response | ConvertFrom-Json
    if ($code -ne $Expected -or $null -eq $data -or $data.ok -ne ($Expected -eq 0)) {
        throw "Unexpected result from $Arguments ($code) $response"
    }
    return $data
}

Push-Location $work
try {
    Invoke-MeshCheck 2 preview | Out-Null
    Invoke-MeshCheck 0 new crate.mesh --force | Out-Null
    Invoke-MeshCheck 4 new crate.mesh | Out-Null
    Invoke-MeshCheck 0 add crate.mesh box --size '2,2,2' | Out-Null
    Invoke-MeshCheck 0 move crate.mesh --faces 1 --by '0,0.5,0' | Out-Null
    $info = Invoke-MeshCheck 0 inspect crate.mesh --vertices --faces
    if ($info.bounds.max[1] -ne 1.5 -or $info.faces[0].normal[1] -ne 1) { throw 'Wrong top' }
    Invoke-MeshCheck 0 uv unwrap crate.mesh --size 256 --padding 4 | Out-Null
    foreach ($name in 'first','second') {
        Invoke-MeshCheck 0 uv template crate.mesh --out "$name.png" --force | Out-Null
    }
    if ((Get-FileHash first.json).Hash -ne (Get-FileHash second.json).Hash) { throw 'Unstable guide' }
    Invoke-MeshCheck 0 texture set crate.mesh --image first.png --layout first.json | Out-Null
    Invoke-MeshCheck 0 validate crate.mesh --textured | Out-Null
    Invoke-MeshCheck 0 uv preview crate.mesh --out review.png --force | Out-Null
    $hash = (Get-FileHash crate.mesh).Hash
    foreach ($ext in 'glb','obj','stl') {
        $export = Invoke-MeshCheck 0 export crate.mesh --out "crate.$ext" --force
        if ($export.triangleCount -ne 12) { throw 'Wrong triangle count' }
    }
    if ((Get-Item crate.stl).Length -ne 684) { throw 'Wrong STL size' }
    if ((Get-FileHash first.png).Hash -ne (Get-FileHash crate.png).Hash) { throw 'Wrong OBJ texture' }
    Invoke-MeshCheck 2 export crate.mesh --out blocked.stl --textured | Out-Null
    if (Test-Path blocked.stl) { throw 'Wrote invalid STL' }
    Invoke-MeshCheck 3 move crate.mesh --vertices 1 --by '0,1,0' | Out-Null
    Invoke-MeshCheck 2 move crate.mesh --all --faces 1 --by '0,1,0' | Out-Null
    if ($hash -ne (Get-FileHash crate.mesh).Hash) { throw 'Unexpected mutation' }
    $before = Invoke-MeshCheck 0 inspect crate.mesh --faces
    Invoke-MeshCheck 0 move crate.mesh --faces 1 --by '0,1,0' | Out-Null
    $after = Invoke-MeshCheck 0 inspect crate.mesh --faces
    if (($before.faces[0].uv | ConvertTo-Json) -ne ($after.faces[0].uv | ConvertTo-Json)) { throw 'UV drift' }
    $edit = Invoke-MeshCheck 0 extrude crate.mesh --face 1 --distance 0.25
    if ($edit.faceCount -ne 10 -or $edit.uvStatus -ne 'missing') { throw 'Extrusion failed' }
    Invoke-MeshCheck 0 uv unwrap crate.mesh --size 256 --padding 4 | Out-Null
    Invoke-MeshCheck 3 texture set crate.mesh --image first.png --layout first.json | Out-Null
    Invoke-MeshCheck 0 new tri.mesh --force | Out-Null
    foreach ($point in '0,0,0','1,0,0','0,1,0') {
        Invoke-MeshCheck 0 vertex add tri.mesh --at $point | Out-Null
    }
    Invoke-MeshCheck 0 face add tri.mesh --vertices '1,2,3' | Out-Null
    $hash = (Get-FileHash tri.mesh).Hash
    Invoke-MeshCheck 3 delete tri.mesh --vertices 1 | Out-Null
    if ($hash -ne (Get-FileHash tri.mesh).Hash) { throw 'Invalid delete saved' }
    Invoke-MeshCheck 0 delete tri.mesh --faces 1 | Out-Null
    Invoke-MeshCheck 0 delete tri.mesh --vertices '1,2,3' | Out-Null
    $body = Invoke-MeshCheck 0 add tri.mesh cylinder --radius 1 --height 2 --segments 8
    if ($body.created.vertices[0] -ne 4 -or $body.created.faces[0] -ne 2) { throw 'Reused IDs' }
    Invoke-MeshCheck 0 rotate tri.mesh --all --axis z --degrees 90 | Out-Null
    Invoke-MeshCheck 0 scale tri.mesh --all --factor '1,2,1' | Out-Null
    Write-Output 'CLI checks passed'
}
finally {
    Pop-Location
}
