$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'tools\horizon.py'
Push-Location -LiteralPath $PSScriptRoot
try {
    & python -B -X utf8 $runner @args
    if ($LASTEXITCODE -ne 0) { throw "Keep the Light exited with code $LASTEXITCODE" }
} finally {
    Pop-Location
}
