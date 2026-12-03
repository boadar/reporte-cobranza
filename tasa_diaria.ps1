# Rutina diaria de tasa BCV (sin Claude). La ejecuta la Tarea Programada de Windows (9am).
# Llama a tasa_backfill.py, que baja el/los Excel del BCV, carga la tasa del dia Y rellena
# los dias habiles que falten (p. ej. tras vacaciones), y publica con add_tasa.py --push.
$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $dir
$log = Join-Path $dir 'tasa_diaria.log'
function Log($m) { $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'; Add-Content -Path $log -Value "[$ts] $m" -Encoding utf8 }

try {
    Log 'Inicio: tasa del dia + relleno de faltantes (Excel BCV).'
    $salida = & python tasa_backfill.py 2>&1 | Out-String
    Log ("tasa_backfill.py:`r`n" + $salida.Trim())
    Log 'OK fin de la rutina.'
}
catch {
    Log ('ERROR: ' + $_.Exception.Message)
    exit 1
}
