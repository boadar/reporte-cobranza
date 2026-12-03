# ============================================================
#  INSTALADOR de la rutina de tasa BCV (correr UNA vez por PC).
#  Registra la Tarea Programada "Tasa BCV diaria" a las 9:00 am
#  que corre tasa_diaria.ps1 (tasa del dia + relleno de faltantes
#  desde el Excel del BCV). Sirve para esta PC y para la de la oficina.
#
#  COMO USARLO:
#    1) Abrir PowerShell (no hace falta administrador).
#    2) Arrastrar este archivo a la ventana y presionar Enter,
#       o correr:  powershell -ExecutionPolicy Bypass -File "<ruta>\instalar_tarea_tasa.ps1"
# ============================================================
$ErrorActionPreference = 'Stop'

# Carpeta donde esta este script (= donde estan tasa_diaria.ps1 y los .py).
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = Join-Path $dir 'tasa_diaria.ps1'
$backfill = Join-Path $dir 'tasa_backfill.py'

Write-Host "Carpeta de la rutina: $dir"

if (-not (Test-Path $script))   { Write-Host "ERROR: no se encuentra tasa_diaria.ps1 en esta carpeta." -ForegroundColor Red; exit 1 }
if (-not (Test-Path $backfill)) { Write-Host "ERROR: no se encuentra tasa_backfill.py en esta carpeta." -ForegroundColor Red; exit 1 }

# ---- 1) Verificar Python y la libreria xlrd (lee el Excel viejo del BCV) ----
$py = (Get-Command python -ErrorAction SilentlyContinue)
if (-not $py) {
    Write-Host "ERROR: no hay 'python' en el PATH. Instala Python 3 (marca 'Add to PATH') y vuelve a correr." -ForegroundColor Red
    exit 1
}
Write-Host ("Python encontrado: " + $py.Source)

Write-Host "Verificando/instalando xlrd..."
& python -c "import xlrd" 2>$null
if ($LASTEXITCODE -ne 0) {
    & python -m pip install --user xlrd
    if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: no se pudo instalar xlrd." -ForegroundColor Red; exit 1 }
}
Write-Host "xlrd OK."

# ---- 2) Registrar la Tarea Programada ----
$nombre = 'Tasa BCV diaria'
$accion  = New-ScheduledTaskAction -Execute 'powershell.exe' `
            -Argument ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $script) `
            -WorkingDirectory $dir
$disparo = New-ScheduledTaskTrigger -Daily -At 9:00am
# Si la PC estaba apagada a las 9, corre al encenderla:
$ajustes = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$quien   = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited

# Si ya existe, se reemplaza (idempotente).
try { Unregister-ScheduledTask -TaskName $nombre -Confirm:$false -ErrorAction SilentlyContinue } catch {}

Register-ScheduledTask -TaskName $nombre -Action $accion -Trigger $disparo `
    -Settings $ajustes -Principal $quien `
    -Description 'Carga la tasa BCV del dia y rellena los dias habiles que falten (Excel del BCV). Publica con add_tasa.py.' | Out-Null

Write-Host ""
Write-Host "LISTO. Tarea '$nombre' registrada a las 9:00 am (corre al encender si la PC estaba apagada)." -ForegroundColor Green
Write-Host "Puedes probarla ya mismo con:"
Write-Host "    Start-ScheduledTask -TaskName '$nombre'"
Write-Host "y revisar el resultado en el log:  $dir\tasa_diaria.log"
