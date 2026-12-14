# Motor V.H. — aprendizaje diario (corre en GitHub Actions después de subir los datos).
# 1) Memoria de texto: reglas del método, contexto macro y una ficha por activo del ranking.
# 2) Señales del día: cada activo del ranking con sus rasgos (descuento, filtro y técnico) y las operaciones reales de Victor.
# 3) Historia de mercado: situaciones técnicas de los últimos 5 años de cada activo del ranking, con su resultado real.
# 4) Resultados: completa a 30, 90 y 180 días las señales que ya cumplieron el plazo.
# Sin modelos externos ni claves: Yahoo Finance (gratis) + Supabase (token de subida).
import bisect
import datetime as dt
import json
import re
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

CFG = json.load(open("config/supabase_vh.json", encoding="utf-8"))
DATOS = json.load(open("datos/app vh datos.json", encoding="utf-8"))
HOY = dt.date.today()


def rpc(nombre, cuerpo):
    """Llama una función de Supabase con el token de subida."""
    req = urllib.request.Request(f"{CFG['url']}/rest/v1/rpc/{nombre}", data=json.dumps({"p_token": CFG["token"], **cuerpo}).encode(),
                                 method="POST", headers={"apikey": CFG["anon"], "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req, timeout=120).read().decode() or "null")


def yahoo(sym):
    """Serie diaria de 5 años: fechas, cierre, máximo, mínimo, volumen."""
    for intento in range(3):
        try:
            url = f"https://query1.finance.yahoo.com/v8/finance/chart/{urllib.request.quote(sym)}?range=5y&interval=1d"
            j = json.loads(urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=20).read())
            r = j["chart"]["result"][0]
            q = r["indicators"]["quote"][0]
            off = r["meta"].get("gmtoffset", 0)
            s = {"f": [], "c": [], "h": [], "l": [], "v": []}
            for i, ts in enumerate(r.get("timestamp") or []):
                c = q["close"][i]
                if c is None:
                    continue
                s["f"].append(dt.datetime.fromtimestamp(ts + off, dt.timezone.utc).date())
                s["c"].append(c); s["h"].append(q["high"][i] or c); s["l"].append(q["low"][i] or c); s["v"].append(q["volume"][i] or 0)
            return s if len(s["c"]) > 30 else None
        except Exception:
            time.sleep(1 + intento)
    return None


def rsi_serie(c):
    """RSI(14) de Wilder para cada día (None los primeros 14)."""
    out = [None] * len(c)
    if len(c) < 16:
        return out
    g = p = 0.0
    for i in range(1, 15):
        d = c[i] - c[i - 1]
        g += max(d, 0); p += max(-d, 0)
    g /= 14; p /= 14
    out[14] = 100 if p == 0 else 100 - 100 / (1 + g / p)
    for i in range(15, len(c)):
        d = c[i] - c[i - 1]
        g = (g * 13 + max(d, 0)) / 14; p = (p * 13 + max(-d, 0)) / 14
        out[i] = 100 if p == 0 else 100 - 100 / (1 + g / p)
    return out


def rasgos(s, i, rsi):
    """Rasgos técnicos del día i usando solo datos hasta ese día (sin mirar el futuro)."""
    f = {}
    if rsi[i] is not None:
        f["rsi"] = round(rsi[i], 2)
    ini = bisect.bisect_left(s["f"], s["f"][i] - dt.timedelta(days=365))
    if i - ini >= 120:
        f["caida52"] = round(1 - s["c"][i] / max(s["h"][ini:i + 1]), 4)
    if i >= 199:
        sma = sum(s["c"][i - 199:i + 1]) / 200
        f["dist200"] = round(s["c"][i] / sma - 1, 4)
    if i >= 51:
        prom = sum(s["v"][i - 50:i]) / 50
        if prom > 0:
            f["vrel"] = round(s["v"][i] / prom, 3)
    return f


def precio_en(s, fecha):
    """Primer cierre en o después de la fecha (None si aún no llega)."""
    k = bisect.bisect_left(s["f"], fecha)
    return s["c"][k] if k < len(s["c"]) else None


def resultado(s, fecha, precio, dias):
    """Retorno real a N días calendario."""
    meta = fecha + dt.timedelta(days=dias)
    if meta > s["f"][-1]:
        return None
    p = precio_en(s, meta)
    return None if p is None else round(p / precio - 1, 4)


def dmy(t):
    return dt.datetime.strptime(t, "%d-%m-%Y").date()


def principal():
    # ── 1) Memoria de texto ──
    docs = []
    texto = open("datos/reglas_metodo.md", encoding="utf-8").read()
    for tit, cont in re.findall(r"^## ([^\n]+)\n(.*?)(?=^## |\Z)", texto, flags=re.S | re.M):
        docs.append({"clave": f"reglas:{tit.strip()}", "fuente": "reglas", "titulo": tit.strip(), "contenido": cont.strip()})
    ctx = DATOS.get("ctx") or {}
    if ctx:
        docs.append({"clave": "contexto", "fuente": "contexto", "titulo": f"Macro y geopolítica al {ctx.get('fecha')}",
                     "contenido": f"Fed y tasas: {ctx.get('fed')} Inflación: {ctx.get('inflacion')} Crédito: {ctx.get('spread')} Geopolítica: {ctx.get('geopolitica')}"})
    top = {t["tk"]: t for t in DATOS.get("top10", [])}
    corte = DATOS.get("corte_rk") or ""
    for r in DATOS.get("ranking", []):
        x = {**r, **top.get(r["tk"], {})}
        desc = r.get("desc")
        docs.append({"clave": f"ranking:{r['tk']}", "fuente": "analisis", "ticker": r["tk"], "titulo": f"{r['tk']} {r.get('e', '')} en el ranking V.H. Capital",
                     "contenido": f"{r['tk']} ({r.get('e', '')}): puesto {r['n']} del ranking V.H. Capital del {corte}, veredicto {x.get('ver') or 's/d'}, "
                                  f"aprueba {round((r.get('ap') or 0) * 100)}% del filtro ({' · '.join(r.get('q') or [])}), valor esperado del DCF US${r.get('ve')} "
                                  f"con precio US${r.get('px')} al corte ({'descuento' if (desc or 0) >= 0 else 'prima'} {abs(round((desc or 0) * 100, 1))}%)"
                                  f"{', ' + x['filtro'] if x.get('filtro') else ''}{', técnico ' + x['tec'] if x.get('tec') else ''}."})
    print("memoria:", rpc("motor_conocimiento", {"p_docs": docs, "p_fuentes": ["reglas", "contexto", "analisis"]}), "documentos")

    # ── Series de Yahoo para el ranking, la cartera y el historial ──
    hist = DATOS.get("historial", [])
    tickers = sorted({r["tk"] for r in DATOS.get("ranking", [])} | {p["tk"] for p in DATOS.get("posiciones", [])} | {h["tk"] for h in hist if h.get("tk")})
    pend = rpc("motor_pendientes", {}) or []
    tickers = sorted(set(tickers) | {p["ticker"] for p in pend})
    with ThreadPoolExecutor(8) as ex:
        series = dict(zip(tickers, ex.map(yahoo, tickers)))
    print("series:", sum(1 for s in series.values() if s), "de", len(tickers))
    rsis = {t: rsi_serie(s["c"]) for t, s in series.items() if s}

    filas = []
    # ── 2) Señales del ranking (fecha de corte) ──
    # El corte puede venir como «dd-mm» (sin año): se toma el año del paquete y, si queda en el futuro, el anterior.
    try:
        ref = dmy(DATOS.get("hoy") or HOY.strftime("%d-%m-%Y"))
        f_corte = dmy(corte) if corte.count("-") == 2 else dmy(f"{corte}-{ref.year}")
        if f_corte > ref:
            f_corte = f_corte.replace(year=f_corte.year - 1)
    except Exception:
        f_corte = None
    if f_corte:
        for r in DATOS.get("ranking", []):
            s = series.get(r["tk"])
            if not s or not r.get("px"):
                continue
            k = bisect.bisect_right(s["f"], f_corte) - 1
            feats = rasgos(s, k, rsis[r["tk"]]) if k >= 0 else {}
            if r.get("desc") is not None:
                feats["desc"] = r["desc"]
            if r.get("ap") is not None:
                feats["ap"] = r["ap"]
            filas.append({"ticker": r["tk"], "fecha": f_corte.isoformat(), "origen": "ranking", "precio": r["px"],
                          "veredicto": top.get(r["tk"], {}).get("ver") or r.get("ver"), "feats": feats})
    # Operaciones reales de Victor.
    for h in hist:
        s = series.get(h.get("tk"))
        if not s or h.get("t") not in ("COMPRA", "VENTA") or not h.get("p"):
            continue
        try:
            f = dmy(h["f"])
        except Exception:
            continue
        k = bisect.bisect_right(s["f"], f) - 1
        if k < 0:
            continue
        p = float(h["p"])
        filas.append({"ticker": h["tk"], "fecha": f.isoformat(), "origen": "compra_vh" if h["t"] == "COMPRA" else "venta_vh", "precio": p,
                      "veredicto": h["t"], "feats": rasgos(s, k, rsis[h["tk"]]),
                      "r30": resultado(s, f, p, 30), "r90": resultado(s, f, p, 90), "r180": resultado(s, f, p, 180)})

    # ── 3) Historia de mercado: una situación cada ~21 sesiones por activo del ranking ──
    for r in DATOS.get("ranking", []):
        s = series.get(r["tk"])
        if not s:
            continue
        for i in range(220, len(s["c"]), 21):
            f = s["f"][i]
            r30 = resultado(s, f, s["c"][i], 30)
            if r30 is None:
                continue
            filas.append({"ticker": r["tk"], "fecha": f.isoformat(), "origen": "historico", "precio": round(s["c"][i], 4), "veredicto": None,
                          "feats": rasgos(s, i, rsis[r["tk"]]), "r30": r30, "r90": resultado(s, f, s["c"][i], 90), "r180": resultado(s, f, s["c"][i], 180)})
    # Una señal por activo, día y origen (varias órdenes del mismo día se juntan con su precio promedio).
    unicas = {}
    for f in filas:
        k = (f["ticker"], f["fecha"], f["origen"])
        if k in unicas and f["origen"] in ("compra_vh", "venta_vh"):
            u = unicas[k]
            n0, n1 = u.get("_n", 1), 1
            u["precio"] = round((u["precio"] * n0 + f["precio"] * n1) / (n0 + n1), 4)
            u["_n"] = n0 + n1
        else:
            unicas[k] = f
    filas = [{k: v for k, v in f.items() if k != "_n"} for f in unicas.values()]
    n = 0
    for i in range(0, len(filas), 1500):
        n += rpc("motor_registrar", {"p_filas": filas[i:i + 1500]}) or 0
    print("señales registradas:", n)

    # ── 4) Resultados de las señales que cumplieron plazo ──
    pend = rpc("motor_pendientes", {}) or []
    res = []
    for p in pend:
        s = series.get(p["ticker"])
        if not s:
            continue
        f = dt.date.fromisoformat(p["fecha"]); px = float(p["precio"])
        res.append({"id": p["id"], "r30": resultado(s, f, px, 30), "r90": resultado(s, f, px, 90), "r180": resultado(s, f, px, 180)})
    res = [x for x in res if any(x[k] is not None for k in ("r30", "r90", "r180"))]
    m = 0
    for i in range(0, len(res), 1500):
        m += rpc("motor_resultados", {"p_filas": res[i:i + 1500]}) or 0
    print("resultados completados:", m, "de", len(pend), "pendientes")


if __name__ == "__main__":
    try:
        principal()
    except Exception as e:
        print("ERROR motor:", e)
        sys.exit(1)
