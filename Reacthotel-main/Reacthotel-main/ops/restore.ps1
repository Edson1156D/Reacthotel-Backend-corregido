[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Archivo,
    [switch]$Si,
    [string]$Raiz,
    [string]$DbFile,
    [string]$BackupDir,
    [string]$LogDir,
    [ValidateRange(0, 3650)]
    [int]$KeepDaily = 7,
    [ValidateRange(0, 3650)]
    [int]$KeepWeekly = 4
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Raiz)) {
    $Raiz = Split-Path -Parent $PSScriptRoot
}
. (Join-Path $PSScriptRoot '_comun.ps1')

$estado = 'ERROR'
$detalle = ''
$archivoRespaldo = ''

try {
    $conexiones = @(Get-NetTCPConnection -LocalPort 8083 -State Listen -ErrorAction SilentlyContinue)
    if ($conexiones.Count -gt 0) {
        throw 'La aplicacion esta encendida en el puerto 8083. Detenla antes de restaurar.'
    }

    $archivoRespaldo = [System.IO.Path]::GetFullPath($Archivo)
    if (-not (Test-Path -LiteralPath $archivoRespaldo -PathType Leaf)) {
        throw "No se encontro el backup: $archivoRespaldo"
    }

    $checksumFile = "$archivoRespaldo.sha256"
    if (Test-Path -LiteralPath $checksumFile -PathType Leaf) {
        $checksumText = Get-Content -LiteralPath $checksumFile -Raw
        $expectedHash = ($checksumText -split '\s+')[0]
        if ($expectedHash -notmatch '^[A-Fa-f0-9]{64}$') {
            throw "El archivo SHA256 no tiene un formato valido: $checksumFile"
        }
        $actualHash = (Get-FileHash -LiteralPath $archivoRespaldo -Algorithm SHA256).Hash
        if ($actualHash -ne $expectedHash) {
            throw "El checksum SHA256 no coincide para $archivoRespaldo"
        }
    }

    if (-not $Si) {
        $confirmacion = Read-Host 'Escribe RESTAURAR para continuar'
        if ($confirmacion -cne 'RESTAURAR') {
            throw 'Restauracion cancelada.'
        }
    }

    $jar = Get-H2Jar
    $archivoDb = '{0}.mv.db' -f $DbFile
    if (Test-Path -LiteralPath $archivoDb -PathType Leaf) {
        $preRestoreDir = Join-Path $BackupDir 'pre_restore'
        New-Item -ItemType Directory -Path $preRestoreDir -Force | Out-Null
        $preRestoreName = 'hotel_{0}.mv.db' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
        Move-Item -LiteralPath $archivoDb -Destination (Join-Path $preRestoreDir $preRestoreName)
    }

    $url = 'jdbc:h2:file:{0}' -f $DbFile
    Invoke-H2 'org.h2.tools.RunScript' -Argumentos @(
        '-url', $url,
        '-user', 'sa',
        '-script', $archivoRespaldo,
        '-options', 'compression', 'zip'
    )

    $estado = 'OK'
}
catch {
    $detalle = $_.Exception.Message
}
finally {
    $registro = "archivo=$archivoRespaldo estado=$estado"
    if ($detalle) {
        $registro = "$registro detalle=$detalle"
    }
    Write-Log (Join-Path $LogDir 'restore.log') $registro
}

if ($estado -ne 'OK') {
    exit 1
}

Write-Host 'Restauracion completada. Inicia la aplicacion para comprobar los datos.'
