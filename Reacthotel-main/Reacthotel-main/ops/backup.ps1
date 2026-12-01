[CmdletBinding()]
param(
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

$mutex = $null
$mutexTomado = $false
$nombre = 'hotel_{0}.zip' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
$dailyDir = Join-Path $BackupDir 'daily'
$weeklyDir = Join-Path $BackupDir 'weekly'
$archivoFinal = Join-Path $dailyDir $nombre
$archivoParcial = "$archivoFinal.partial"
$tamano = 0
$estado = 'ERROR'
$detalle = ''

try {
    New-Item -ItemType Directory -Path $dailyDir -Force | Out-Null
    New-Item -ItemType Directory -Path $weeklyDir -Force | Out-Null

    $mutex = [System.Threading.Mutex]::new($false, 'HotelH2Backup')
    $mutexTomado = $mutex.WaitOne(0)
    if (-not $mutexTomado) {
        throw 'Ya hay otro backup en ejecucion.'
    }

    $archivoDb = '{0}.mv.db' -f $DbFile
    if (-not (Test-Path -LiteralPath $archivoDb -PathType Leaf)) {
        throw "No se encontro la base de datos: $archivoDb"
    }

    if (Test-Path -LiteralPath $archivoParcial) {
        Remove-Item -LiteralPath $archivoParcial -Force
    }

    $url = 'jdbc:h2:file:{0};AUTO_SERVER=TRUE' -f $DbFile
    Invoke-H2 'org.h2.tools.Script' -Argumentos @(
        '-url', $url,
        '-user', 'sa',
        '-script', $archivoParcial,
        '-options', 'compression', 'zip'
    )

    if (-not (Test-Path -LiteralPath $archivoParcial -PathType Leaf)) {
        throw 'H2 no genero el archivo de backup.'
    }
    if ((Get-Item -LiteralPath $archivoParcial).Length -le 0) {
        throw 'El archivo de backup esta vacio.'
    }

    Move-Item -LiteralPath $archivoParcial -Destination $archivoFinal
    $hash = Get-FileHash -LiteralPath $archivoFinal -Algorithm SHA256
    '{0}  {1}' -f $hash.Hash, $nombre |
        Set-Content -LiteralPath "$archivoFinal.sha256" -Encoding ASCII
    $tamano = (Get-Item -LiteralPath $archivoFinal).Length

    if ((Get-Date).DayOfWeek -eq [System.DayOfWeek]::Sunday) {
        $weeklyArchive = Join-Path $weeklyDir $nombre
        Copy-Item -LiteralPath $archivoFinal -Destination $weeklyArchive -Force
        Copy-Item -LiteralPath "$archivoFinal.sha256" -Destination "$weeklyArchive.sha256" -Force
    }

    foreach ($rotacion in @(
        @{ Directory = $dailyDir; Keep = $KeepDaily },
        @{ Directory = $weeklyDir; Keep = $KeepWeekly }
    )) {
        $archivos = @(
            Get-ChildItem -LiteralPath $rotacion.Directory -Filter 'hotel_*.zip' -File |
                Sort-Object LastWriteTime -Descending
        )
        if ($archivos.Count -gt $rotacion.Keep) {
            $archivos | Select-Object -Skip $rotacion.Keep | ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Force
                $checksum = "$($_.FullName).sha256"
                if (Test-Path -LiteralPath $checksum) {
                    Remove-Item -LiteralPath $checksum -Force
                }
            }
        }
    }

    $estado = 'OK'
}
catch {
    $detalle = $_.Exception.Message
    if (Test-Path -LiteralPath $archivoFinal -PathType Leaf) {
        $tamano = (Get-Item -LiteralPath $archivoFinal).Length
    }
    elseif (Test-Path -LiteralPath $archivoParcial -PathType Leaf) {
        $tamano = (Get-Item -LiteralPath $archivoParcial).Length
    }
}
finally {
    if ($mutexTomado -and $null -ne $mutex) {
        $mutex.ReleaseMutex()
    }
    if ($null -ne $mutex) {
        $mutex.Dispose()
    }

    $registro = "archivo=$nombre tamano=$tamano estado=$estado"
    if ($detalle) {
        $registro = "$registro detalle=$detalle"
    }
    Write-Log (Join-Path $LogDir 'backup.log') $registro
}

if ($estado -ne 'OK') {
    exit 1
}
