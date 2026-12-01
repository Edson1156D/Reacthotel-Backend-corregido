[CmdletBinding()]
param(
    [string]$Url = 'http://localhost:8083/v3/api-docs'
)

$ErrorActionPreference = 'Stop'
$Raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot '_comun.ps1')

$estado = 'FALLA'
$motivo = ''

try {
    $respuesta = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 10
    if ([int]$respuesta.StatusCode -ne 200) {
        throw "HTTP $([int]$respuesta.StatusCode)"
    }

    $estado = 'OK'
}
catch {
    $motivo = $_.Exception.Message -replace '[\r\n]+', ' '
    if ([string]::IsNullOrWhiteSpace($motivo)) {
        $motivo = 'Error de solicitud'
    }
}

$registro = "estado=$estado"
if ($estado -ne 'OK') {
    $registro = "$registro motivo=$motivo"
}

$archivoLog = Join-Path $LogDir 'health.log'
Write-Log $archivoLog $registro

$lineas = @(Get-Content -LiteralPath $archivoLog)
if ($lineas.Count -gt 2000) {
    $lineas | Select-Object -Last 2000 |
        Set-Content -LiteralPath $archivoLog -Encoding UTF8
}

if ($estado -ne 'OK') {
    exit 1
}
