$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'tools\play.py'
# Windows ships a placeholder that also answers to the name python. Ask for the version.
$found = $false
if (Get-Command python -ErrorAction SilentlyContinue) {
    $ErrorActionPreference = 'Continue'
    & python -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>$null | Out-Null
    $found = $LASTEXITCODE -eq 0
    $ErrorActionPreference = 'Stop'
}
if (-not $found) {
    Write-Host 'Python 3.11 or later is needed: https://www.python.org/downloads/'
    exit 1
}
Push-Location -LiteralPath $PSScriptRoot
try {
    & python -B -X utf8 $runner @args
    if ($LASTEXITCODE -ne 0) {
        Write-Host "The game ended with code $LASTEXITCODE. The reason is above."
        exit $LASTEXITCODE
    }
} finally {
    Pop-Location
}
