[CmdletBinding()]
param(
    [string]$Archivo,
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

$estado = 'FALLA'
$detalle = ''
$archivoVerificado = ''
$tempDir = ''
$tablas = 0
$usuarios = 0

try {
    if ([string]::IsNullOrWhiteSpace($Archivo)) {
        $dailyDir = Join-Path $BackupDir 'daily'
        $masReciente = @(
            Get-ChildItem -LiteralPath $dailyDir -Filter 'hotel_*.zip' -File |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
        )
        if ($masReciente.Count -eq 0) {
            throw "No hay backups en $dailyDir"
        }
        $archivoVerificado = $masReciente[0].FullName
    }
    else {
        $archivoVerificado = [System.IO.Path]::GetFullPath($Archivo)
    }

    if (-not (Test-Path -LiteralPath $archivoVerificado -PathType Leaf)) {
        throw "No se encontro el backup: $archivoVerificado"
    }

    $checksumFile = "$archivoVerificado.sha256"
    if (-not (Test-Path -LiteralPath $checksumFile -PathType Leaf)) {
        throw "No se encontro el checksum: $checksumFile"
    }
    $checksumText = Get-Content -LiteralPath $checksumFile -Raw
    $expectedHash = ($checksumText -split '\s+')[0]
    if ($expectedHash -notmatch '^[A-Fa-f0-9]{64}$') {
        throw "El archivo SHA256 no tiene un formato valido: $checksumFile"
    }
    $actualHash = (Get-FileHash -LiteralPath $archivoVerificado -Algorithm SHA256).Hash
    if ($actualHash -ne $expectedHash) {
        throw "El checksum SHA256 no coincide para $archivoVerificado"
    }

    $tempDir = Join-Path $env:TEMP ('hotel-verify-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    $tempDb = Join-Path $tempDir 'hotel-verify'
    $tempUrl = 'jdbc:h2:file:{0}' -f $tempDb

    Invoke-H2 'org.h2.tools.RunScript' -Argumentos @(
        '-url', $tempUrl,
        '-user', 'sa',
        '-script', $archivoVerificado,
        '-options', 'compression', 'zip'
    )

    $tableOutput = @(
        Invoke-H2 'org.h2.tools.Shell' -Argumentos @(
            '-url', $tempUrl,
            '-user', 'sa',
            '-sql', "SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'PUBLIC' AND TABLE_TYPE = 'BASE TABLE';"
        )
    )
    $tableLines = @($tableOutput | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^\s*\d+\s*$' })
    if ($tableLines.Count -ne 1) {
        throw 'No se pudo leer el numero de tablas desde la salida de H2 Shell.'
    }
    $tablas = [int]$tableLines[0].Trim()
    if ($tablas -ne 7) {
        throw "Se esperaban 7 tablas PUBLIC y se encontraron $tablas."
    }

    $userOutput = @(
        Invoke-H2 'org.h2.tools.Shell' -Argumentos @(
            '-url', $tempUrl,
            '-user', 'sa',
            '-sql', 'SELECT COUNT(*) FROM PUBLIC.USUARIOS;'
        )
    )
    $userLines = @($userOutput | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^\s*\d+\s*$' })
    if ($userLines.Count -ne 1) {
        throw 'No se pudo leer el numero de usuarios desde la salida de H2 Shell.'
    }
    $usuarios = [int]$userLines[0].Trim()
    if ($usuarios -lt 1) {
        throw 'La tabla USUARIOS no contiene filas.'
    }

    $estado = 'OK'
}
catch {
    $detalle = $_.Exception.Message
}
finally {
    if ($tempDir -and (Test-Path -LiteralPath $tempDir -PathType Container)) {
        try {
            Remove-Item -LiteralPath $tempDir -Recurse -Force
        }
        catch {
            $estado = 'FALLA'
            $detalle = "No se pudo eliminar la carpeta temporal: $($_.Exception.Message)"
        }
    }

    $registro = "archivo=$archivoVerificado tablas=$tablas usuarios=$usuarios estado=$estado"
    if ($detalle) {
        $registro = "$registro detalle=$detalle"
    }
    Write-Log (Join-Path $LogDir 'verify.log') $registro
}

if ($estado -ne 'OK') {
    exit 1
}
