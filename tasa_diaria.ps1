# Rutina diaria de tasa BCV (sin Claude). La ejecuta la Tarea Programada de Windows.
# Entra a bcv.org.ve, saca USD y EUR con su "Fecha Valor", y publica con add_tasa.py --push.
# Guarda bajo la FECHA VALOR del BCV (si es lunes, rellena sabado y domingo previos).
$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $dir
$log = Join-Path $dir 'tasa_diaria.log'
function Log($m) { $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'; Add-Content -Path $log -Value "[$ts] $m" -Encoding utf8 }

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $html = (Invoke-WebRequest -Uri 'https://www.bcv.org.ve/' -UseBasicParsing -TimeoutSec 25).Content

    $mUsd = [regex]::Match($html, '(?s)id="dolar".*?<strong[^>]*>\s*([\d\.,]+)\s*</strong>')
    $mEur = [regex]::Match($html, '(?s)id="euro".*?<strong[^>]*>\s*([\d\.,]+)\s*</strong>')
    $mFec = [regex]::Match($html, 'Fecha Valor[^<]*<[^>]*>\s*([^<]+?)\s*<')
    if (-not $mUsd.Success) { Log 'NO se encontro el USD en bcv.org.ve; no se hace nada.'; exit 1 }
    if (-not $mFec.Success) { Log 'NO se encontro la Fecha Valor en bcv.org.ve; no se hace nada.'; exit 1 }

    # numeros formato VE (1.014,66) -> 1014.66
    $usd = ($mUsd.Groups[1].Value -replace '\.', '' -replace ',', '.')
    $eur = if ($mEur.Success) { ($mEur.Groups[1].Value -replace '\.', '' -replace ',', '.') } else { '' }

    # fecha valor en espanol -> ISO
    $meses = @{ 'enero' = 1; 'febrero' = 2; 'marzo' = 3; 'abril' = 4; 'mayo' = 5; 'junio' = 6; 'julio' = 7; 'agosto' = 8; 'septiembre' = 9; 'setiembre' = 9; 'octubre' = 10; 'noviembre' = 11; 'diciembre' = 12 }
    $mm = [regex]::Match($mFec.Groups[1].Value, '(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})')
    if (-not $mm.Success) { Log ("NO se pudo interpretar la fecha valor: '" + $mFec.Groups[1].Value + "'"); exit 1 }
    $dia = [int]$mm.Groups[1].Value
    $mesN = $mm.Groups[2].Value.ToLower()
    $anio = [int]$mm.Groups[3].Value
    if (-not $meses.ContainsKey($mesN)) { Log ("Mes no reconocido: '" + $mesN + "'"); exit 1 }
    $fecha = Get-Date -Year $anio -Month $meses[$mesN] -Day $dia -Hour 0 -Minute 0 -Second 0
    $iso = $fecha.ToString('yyyy-MM-dd')
    $esLunes = ($fecha.DayOfWeek -eq [DayOfWeek]::Monday)

    $argumentos = @('add_tasa.py', $iso, $usd, $eur, '--push')
    if ($esLunes) { $argumentos += '--fin-de-semana' }
    Log ("Fecha valor $iso  USD=$usd  EUR=$eur" + $(if ($esLunes) { '  (+ fin de semana)' } else { '' }))
    $salida = & python @argumentos 2>&1 | Out-String
    Log ("add_tasa.py:`r`n" + $salida.Trim())
    Log 'OK fin de la rutina.'
}
catch {
    Log ('ERROR: ' + $_.Exception.Message)
    exit 1
}
