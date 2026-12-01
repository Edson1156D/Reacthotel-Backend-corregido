$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Raiz)) {
    $Raiz = Split-Path -Parent $PSScriptRoot
}
if ([string]::IsNullOrWhiteSpace($DbFile)) {
    $DbFile = Join-Path $Raiz 'hotel-backend\data\hotel'
}
if ([string]::IsNullOrWhiteSpace($BackupDir)) {
    $BackupDir = Join-Path $Raiz 'backups'
}
if ([string]::IsNullOrWhiteSpace($LogDir)) {
    $LogDir = Join-Path $BackupDir 'logs'
}

function Get-H2Jar {
    $repository = Join-Path $env:USERPROFILE '.m2\repository\com\h2database\h2'
    if (Test-Path -LiteralPath $repository -PathType Container) {
        $jar = Get-ChildItem -LiteralPath $repository -Filter 'h2-*.jar' -File -Recurse |
            Where-Object { $_.Name -match '^h2-\d+(\.\d+){1,3}\.jar$' } |
            Sort-Object { [version]($_.BaseName.Substring(3)) } -Descending |
            Select-Object -First 1
        if ($null -ne $jar) {
            return $jar.FullName
        }
    }

    throw "No se encontro el JAR de H2 en $repository. Ejecuta 'mvn dependency:resolve' dentro de hotel-backend."
}

function Invoke-H2 {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Clase,
        [Parameter(Position = 1)]
        [string[]]$Argumentos = @()
    )

    $jar = Get-H2Jar
    & java -cp $jar $Clase @Argumentos
    $codigo = $LASTEXITCODE
    if ($codigo -ne 0) {
        throw "La herramienta H2 $Clase termino con codigo $codigo."
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Archivo,
        [Parameter(Mandatory = $true, Position = 1)]
        [string]$Mensaje
    )

    $directorio = Split-Path -Parent $Archivo
    if (-not (Test-Path -LiteralPath $directorio -PathType Container)) {
        New-Item -ItemType Directory -Path $directorio -Force | Out-Null
    }

    $linea = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Mensaje
    Write-Host $linea
    Add-Content -LiteralPath $Archivo -Value $linea -Encoding UTF8

    $lineas = @(Get-Content -LiteralPath $Archivo)
    if ($lineas.Count -gt 5000) {
        $lineas | Select-Object -Last 5000 |
            Set-Content -LiteralPath $Archivo -Encoding UTF8
    }
}
