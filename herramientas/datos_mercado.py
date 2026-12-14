# V.H. Capital — datos de mercado para la app (corre en GitHub Actions después de subir los datos).
# 1) Top 10 subidas y bajadas de EE.UU. a 1 semana y 1 mes (S&P 500 + Nasdaq-100, Yahoo Finance). Las de hoy van en vivo en la app.
# 2) Fundamentos por activo con Finnhub (solo si existe el secreto FINNHUB_KEY): logo, país, industria, capitalización,
#    métricas clave, recomendación de analistas y próxima fecha de resultados.
import csv
import datetime as dt
import io
import json
import os
import re
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

CFG = json.load(open("config/supabase_vh.json", encoding="utf-8"))
DATOS = json.load(open("datos/app vh datos.json", encoding="utf-8"))
UA = {"User-Agent": "Mozilla/5.0"}


def rpc(nombre, cuerpo):
    req = urllib.request.Request(f"{CFG['url']}/rest/v1/rpc/{nombre}", data=json.dumps({"p_token": CFG["token"], **cuerpo}).encode(),
                                 method="POST", headers={"apikey": CFG["anon"], "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req, timeout=120).read().decode() or "null")


def leer(url, timeout=20):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout).read().decode("utf-8", "replace")


# ── 1) Universo y movimientos ──
def universo():
    nombres = {}
    try:
        for r in csv.DictReader(io.StringIO(leer("https://raw.githubusercontent.com/datasets/s-and-p-500-companies/main/data/constituents.csv"))):
            nombres[r["Symbol"].replace(".", "-")] = r.get("Security") or r["Symbol"]
    except Exception as e:
        print("S&P 500 no disponible:", e)
    try:
        html = leer("https://en.wikipedia.org/wiki/Nasdaq-100")
        tabla = html[html.find('id="constituents"'):]
        tabla = tabla[:tabla.find("</table>")]
        for fila in re.findall(r"<tr>(.*?)</tr>", tabla, flags=re.S):
            celdas = [re.sub(r"<[^>]+>", "", c).strip() for c in re.findall(r"<td[^>]*>(.*?)</td>", fila, flags=re.S)]
            if len(celdas) >= 2 and re.fullmatch(r"[A-Z.]{1,6}", celdas[0]):
                nombres.setdefault(celdas[0].replace(".", "-"), celdas[1])
    except Exception as e:
        print("Nasdaq-100 no disponible:", e)
    for r in DATOS.get("ranking", []):
        nombres.setdefault(r["tk"], r.get("e") or r["tk"])
    return nombres


def cambios(sym):
    try:
        j = json.loads(leer(f"https://query1.finance.yahoo.com/v8/finance/chart/{urllib.request.quote(sym)}?range=2mo&interval=1d"))
        r = j["chart"]["result"][0]
        c = [x for x in r["indicators"]["quote"][0]["close"] if x is not None]
        if len(c) < 23 or c[-1] < 5:
            return None
        px = r["meta"].get("regularMarketPrice") or c[-1]
        return {"tk": sym, "px": round(px, 2), "1D": round(px / c[-2] - 1, 4), "1S": round(px / c[-6] - 1, 4), "1M": round(px / c[-22] - 1, 4)}
    except Exception:
        return None


def movers():
    nombres = universo()
    with ThreadPoolExecutor(10) as ex:
        res = [x for x in ex.map(cambios, sorted(nombres)) if x]
    out = {"universo": len(res), "fecha": dt.date.today().isoformat()}
    for k in ("1D", "1S", "1M"):
        orden = sorted(res, key=lambda x: x[k])
        fila = lambda x: {"tk": x["tk"], "e": nombres.get(x["tk"], x["tk"]), "px": x["px"], "ch": x[k]}
        out[k] = {"suben": [fila(x) for x in orden[::-1][:10]], "bajan": [fila(x) for x in orden[:10]]}
    rpc("vh_movers_subir", {"p_data": out})
    print("movimientos:", len(res), "acciones")


# ── 2) Finnhub ──
KEY = os.environ.get("FINNHUB_KEY", "").strip()


def fh(ruta, **q):
    q["token"] = KEY
    url = f"https://finnhub.io/api/v1/{ruta}?" + urllib.parse.urlencode(q)
    for intento in range(3):
        try:
            time.sleep(1.05)  # plan gratis: 60 consultas por minuto
            return json.loads(leer(url))
        except urllib.error.HTTPError as e:
            if e.code == 429:
                time.sleep(20)
                continue
            return None
        except Exception:
            time.sleep(2)
    return None


def fundamentos():
    if not KEY:
        print("FINNHUB_KEY no configurada: se omiten analistas, métricas y resultados.")
        return
    info = rpc("vh_tickers_seguidos", {}) or {}
    seguidos = [t for t in info.get("seguidos", []) if re.fullmatch(r"[A-Z.\-]{1,6}", t)][:150]
    guardados = info.get("guardados", {})
    ranking = [r["tk"] for r in DATOS.get("ranking", [])]
    top = [t["tk"] for t in DATOS.get("top10", [])]
    todos = list(dict.fromkeys(seguidos + top + ranking))
    filas = {}
    # Próximos resultados (90 días) en una sola consulta.
    hoy = dt.date.today()
    cal = fh("calendar/earnings", **{"from": hoy.isoformat(), "to": (hoy + dt.timedelta(days=90)).isoformat()}) or {}
    for e in cal.get("earningsCalendar", []) or []:
        s = e.get("symbol")
        if s in todos and s not in filas:
            filas[s] = {"ticker": s, "resultados": {"fecha": e.get("date"), "hora": e.get("hour"), "trimestre": e.get("quarter"), "anio": e.get("year"),
                                                     "eps_est": e.get("epsEstimate"), "ingresos_est": e.get("revenueEstimate")}}
    # Seguidos y Top 10: analistas y métricas todos los días.
    for s in list(dict.fromkeys(seguidos + top)):
        f = filas.setdefault(s, {"ticker": s})
        rec = fh("stock/recommendation", symbol=s) or []
        if rec:
            a = rec[0]
            f["analistas"] = {"periodo": a.get("period"), "fuerte_compra": a.get("strongBuy"), "compra": a.get("buy"), "mantener": a.get("hold"),
                              "venta": a.get("sell"), "fuerte_venta": a.get("strongSell"),
                              "historia": [{"periodo": x.get("period"), "compra": (x.get("strongBuy") or 0) + (x.get("buy") or 0), "mantener": x.get("hold"),
                                            "venta": (x.get("sell") or 0) + (x.get("strongSell") or 0)} for x in rec[:4]]}
        m = (fh("stock/metric", symbol=s, metric="all") or {}).get("metric") or {}
        if m:
            f["metricas"] = {k: m.get(v) for k, v in {"pe": "peTTM", "pe_adelantado": "forwardPE", "ps": "psTTM", "pb": "pbQuarterly", "eps": "epsTTM",
                                                      "div_yield": "currentDividendYieldTTM", "beta": "beta", "margen_neto": "netProfitMarginTTM",
                                                      "roe": "roeTTM", "crec_ingresos": "revenueGrowthTTMYoy", "max52": "52WeekHigh", "min52": "52WeekLow"}.items()}
    # Perfiles (logo, país, industria, capitalización): los que faltan o tienen más de 7 días, hasta 120 por día.
    faltan = [s for s in todos if not (guardados.get(s) or {}).get("perfil")]
    viejos = [s for s in todos if (guardados.get(s) or {}).get("perfil") and (guardados[s].get("fecha") or "") < (hoy - dt.timedelta(days=7)).isoformat()]
    for s in (faltan + viejos)[:120]:
        p = fh("stock/profile2", symbol=s) or {}
        if p:
            filas.setdefault(s, {"ticker": s})["perfil"] = {"nombre": p.get("name"), "logo": p.get("logo"), "pais": p.get("country"), "industria": p.get("finnhubIndustry"),
                                                             "cap_musd": p.get("marketCapitalization"), "web": p.get("weburl"), "ipo": p.get("ipo"), "bolsa": p.get("exchange")}
    lista = list(filas.values())
    for i in range(0, len(lista), 200):
        rpc("vh_fund_subir", {"p_filas": lista[i:i + 200]})
    print("fundamentos:", len(lista), "activos (", len(seguidos), "seguidos )")


if __name__ == "__main__":
    import urllib.parse  # noqa: E402
    for paso in (movers, fundamentos):
        try:
            paso()
        except Exception as e:
            print("ERROR", paso.__name__, e)
