# -*- coding: utf-8 -*-
"""Rellena las tasas BCV que falten, bajando el/los Excel trimestrales del BCV.

Baja el Excel del trimestre actual y el anterior de https://www.bcv.org.ve
(2_1_2{a|b|c|d}{AA}_smc.xls), extrae por cada dia la Fecha Valor y la tasa
Venta (ASK) de USD/EUR, y rellena en el CSV maestro los dias habiles que falten
(+ fines de semana con la tasa del dia habil siguiente). Luego publica con
add_tasa.py (--push, union con lo remoto). Pensado para la Tarea Programada:
asi, al volver de vacaciones, los dias faltantes se completan solos.
"""
import os, sys, csv, re, datetime, subprocess, ssl, urllib.request
import xlrd

APP = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(os.path.dirname(APP), 'data', 'tasas_bcv.csv')
DIAS = ['Lunes', 'Martes', 'Miercoles', 'Jueves', 'Viernes', 'Sabado', 'Domingo']
URL = 'https://www.bcv.org.ve/sites/default/files/EstadisticasGeneral/2_1_2%s%02d_smc.xls'


def letra_trim(mes):
    return ['a', 'a', 'a', 'b', 'b', 'b', 'c', 'c', 'c', 'd', 'd', 'd'][mes - 1]


def trimestres_a_bajar(hoy):
    """Trimestre actual + anterior (cubre vacaciones de hasta ~3 meses)."""
    out = [(letra_trim(hoy.month), hoy.year % 100)]
    m = hoy.month - 3
    y = hoy.year
    if m < 1:
        m += 12; y -= 1
    out.append((letra_trim(m), y % 100))
    return out


def bajar_y_parsear(hoy):
    ctx = ssl.create_default_context(); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
    bcv = {}
    for (q, yy) in trimestres_a_bajar(hoy):
        url = URL % (q, yy)
        try:
            req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
            data = urllib.request.urlopen(req, timeout=40, context=ctx).read()
        except Exception as e:
            print('  aviso: no se pudo bajar', url, '->', e)
            continue
        try:
            wb = xlrd.open_workbook(file_contents=data)
        except Exception as e:
            print('  aviso: no se pudo leer', url, '->', e); continue
        for nm in wb.sheet_names():
            sh = wb.sheet_by_name(nm); fv = None; usd = None; eur = None
            for i in range(min(8, sh.nrows)):
                for j in range(sh.ncols):
                    m = re.search(r'Fecha Valor:\s*(\d{2})/(\d{2})/(\d{4})', str(sh.cell(i, j).value))
                    if m:
                        fv = '%s-%s-%s' % (m.group(3), m.group(2), m.group(1))
            for i in range(sh.nrows):
                et = str(sh.cell(i, 1).value).strip()
                if et == 'USD':
                    usd = round(float(sh.cell(i, 6).value), 4)
                elif et == 'EUR':
                    eur = round(float(sh.cell(i, 6).value), 4)
            if fv and usd:
                bcv[fv] = (usd, eur)
    return bcv


def main():
    hoy = datetime.date.today()
    bcv = bajar_y_parsear(hoy)
    if not bcv:
        print('No se pudo obtener ningun Excel del BCV; no se hace nada.')
        return 1
    print('Excel BCV leido: %d dias (%s -> %s)' % (len(bcv), min(bcv), max(bcv)))

    rows = {}
    if os.path.exists(BASE):
        with open(BASE, newline='', encoding='utf-8') as f:
            for r in csv.DictReader(f):
                rows[r['Fecha']] = r

    # 1) rellenar dias habiles que FALTEN (no se pisa lo ya cargado)
    nuevos = []
    for iso, (u, e) in bcv.items():
        if iso not in rows:
            d = datetime.date.fromisoformat(iso)
            rows[iso] = {'Fecha': iso, 'Dia': DIAS[d.weekday()], 'USD': repr(u), 'EUR': ('' if e is None else repr(e))}
            nuevos.append(iso)
    # 2) fines de semana faltantes -> tasa del dia habil siguiente (segun el BCV)
    isob = sorted(bcv)
    import bisect
    def sig(iso):
        i = bisect.bisect_right(isob, iso)
        return bcv[isob[i]] if i < len(isob) else None
    desde = datetime.date.fromisoformat(min(bcv))
    d = desde
    while d <= hoy:
        iso = d.isoformat()
        if d.weekday() >= 5 and iso not in rows:
            s = sig(iso)
            if s:
                rows[iso] = {'Fecha': iso, 'Dia': DIAS[d.weekday()], 'USD': repr(s[0]), 'EUR': ('' if s[1] is None else repr(s[1]))}
                nuevos.append(iso)
        d += datetime.timedelta(days=1)

    if not nuevos:
        print('No faltaba ninguna tasa en el rango del BCV. Nada que rellenar.')
    else:
        with open(BASE, 'w', newline='', encoding='utf-8') as f:
            w = csv.writer(f); w.writerow(['Fecha', 'Dia', 'USD', 'EUR'])
            for k in sorted(rows):
                r = rows[k]; w.writerow([k, r['Dia'], r['USD'], r['EUR']])
        print('Rellenados %d dias faltantes: %s' % (len(nuevos), ', '.join(sorted(nuevos))))

    # 3) publicar: add_tasa.py con la ultima fecha valor (idempotente) dispara el push robusto (union)
    fv = max(bcv); u, e = bcv[fv]
    arg = ['python', 'add_tasa.py', fv, repr(u), ('' if e is None else repr(e)), '--push']
    if datetime.date.fromisoformat(fv).weekday() == 0:
        arg.append('--fin-de-semana')
    r = subprocess.run(arg, cwd=APP)
    return r.returncode


if __name__ == '__main__':
    sys.exit(main())
