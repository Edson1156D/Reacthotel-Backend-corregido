[CmdletBinding()]
param(
    [switch]$Quitar
)

$ErrorActionPreference = 'Stop'

$tareas = @(
    @{ Nombre = 'ReactHotel-Backup'; Script = 'backup.ps1' },
    @{ Nombre = 'ReactHotel-Verify'; Script = 'verify-backup.ps1' },
    @{ Nombre = 'ReactHotel-Health'; Script = 'healthcheck.ps1' }
)

if ($Quitar) {
    foreach ($tarea in $tareas) {
        $existente = Get-ScheduledTask -TaskName $tarea.Nombre -ErrorAction SilentlyContinue
        if ($null -ne $existente) {
            Unregister-ScheduledTask -TaskName $tarea.Nombre -Confirm:$false
        }
    }
}
else {
    $usuario = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $usuario -LogonType Interactive -RunLevel Limited
    $configuracion = New-ScheduledTaskSettingsSet `
        -StartWhenAvailable `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit (New-TimeSpan -Hours 1)

    $raiz = Split-Path -Parent $PSScriptRoot
    $acciones = @{}
    foreach ($tarea in $tareas) {
        $rutaScript = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot $tarea.Script)).Path
        $argumentos = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $rutaScript
        $acciones[$tarea.Nombre] = New-ScheduledTaskAction `
            -Execute 'powershell.exe' `
            -Argument $argumentos `
            -WorkingDirectory $raiz
    }

    $triggerBackup = New-ScheduledTaskTrigger -Daily -At '2:00AM'
    $triggerVerify = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At '3:30AM'
    $triggerHealth = New-ScheduledTaskTrigger `
        -Once `
        -At (Get-Date).AddMinutes(1) `
        -RepetitionInterval (New-TimeSpan -Minutes 5) `
        -RepetitionDuration (New-TimeSpan -Days 3650)

    $triggers = @{
        'ReactHotel-Backup' = $triggerBackup
        'ReactHotel-Verify' = $triggerVerify
        'ReactHotel-Health' = $triggerHealth
    }

    foreach ($tarea in $tareas) {
        Register-ScheduledTask `
            -TaskName $tarea.Nombre `
            -Action $acciones[$tarea.Nombre] `
            -Trigger $triggers[$tarea.Nombre] `
            -Principal $principal `
            -Settings $configuracion `
            -Force | Out-Null
    }
}

$resultado = foreach ($tarea in $tareas) {
    $proxima = 'No registrada'
    $existente = Get-ScheduledTask -TaskName $tarea.Nombre -ErrorAction SilentlyContinue
    if ($null -ne $existente) {
        $informacion = Get-ScheduledTaskInfo -TaskName $tarea.Nombre
        if ($informacion.NextRunTime -gt [datetime]::MinValue) {
            $proxima = $informacion.NextRunTime.ToString('yyyy-MM-dd HH:mm:ss')
        }
        else {
            $proxima = 'No programada'
        }
    }

    [pscustomobject]@{
        Nombre = $tarea.Nombre
        ProximaEjecucion = $proxima
    }
}

$resultado | Format-Table -AutoSize
