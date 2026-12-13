// Asistente IA de V.H. Capital (Supabase Edge Function).
// Cerebro: Google Gemini (plan gratuito; la clave vive en los secretos de Supabase, nunca en la app).
// Memoria compartida: tabla ia_knowledge con embeddings gte-small (incluidos en Supabase, gratis).
// Acciones: preguntar · feedback · ingestar (esta última solo con el token de subida, desde GitHub).
import { createClient } from "npm:@supabase/supabase-js@2";

// Modelo de embeddings incluido en Supabase (384 dimensiones, igual que ia_knowledge).
const emb = new Supabase.ai.Session("gte-small");

// Cliente con privilegios de servidor (salta RLS; solo vive dentro de la función).
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

// Cabeceras para la app (y la vista web).
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

// ── Utilidades ──
const n2 = (x: unknown, d = 2) => (typeof x === "number" && isFinite(x) ? x.toFixed(d) : "s/d");
const pc = (x: unknown, d = 1) => (typeof x === "number" && isFinite(x) ? `${x >= 0 ? "+" : ""}${(x * 100).toFixed(d)}%` : "s/d");
const p0 = (x: unknown) => (typeof x === "number" && isFinite(x) ? `${Math.round(x * 100)}%` : "s/d");
const hoyChile = () => new Intl.DateTimeFormat("es-CL", { timeZone: "America/Santiago", dateStyle: "full", timeStyle: "short" }).format(new Date());

// Embedding de un texto (normalizado, para similitud coseno).
async function vector(texto: string): Promise<number[]> {
  return (await emb.run(texto.slice(0, 2000), { mean_pool: true, normalize: true })) as number[];
}

// Huella simple para saber si un documento cambió (no re-calcular su embedding).
async function huella(t: string) {
  const b = await crypto.subtle.digest("SHA-1", new TextEncoder().encode(t));
  return Array.from(new Uint8Array(b)).map((x) => x.toString(16).padStart(2, "0")).join("");
}

// ── Datos de mercado (Yahoo Finance, gratis) ──
async function yahoo(sym: string, rango = "2y") {
  const r = await fetch(`https://query1.finance.yahoo.com/v8/finance/chart/${encodeURIComponent(sym)}?range=${rango}&interval=1d`, {
    headers: { "User-Agent": "Mozilla/5.0" },
  });
  if (!r.ok) return null;
  const j = await r.json();
  const res = j?.chart?.result?.[0];
  if (!res) return null;
  const q = res.indicators.quote[0];
  const t: number[] = [], c: number[] = [], h: number[] = [], l: number[] = [], v: number[] = [];
  (res.timestamp ?? []).forEach((ts: number, i: number) => {
    if (q.close[i] == null) return;
    t.push(ts); c.push(q.close[i]); h.push(q.high[i] ?? q.close[i]); l.push(q.low[i] ?? q.close[i]); v.push(q.volume[i] ?? 0);
  });
  const m = res.meta;
  const px = m.regularMarketPrice ?? c[c.length - 1];
  // La vela de hoy usa el precio de este momento.
  const dia = (s: number) => new Date((s + (m.gmtoffset ?? 0)) * 1000).toISOString().slice(0, 10);
  if (c.length && m.regularMarketTime) {
    if (dia(m.regularMarketTime) > dia(t[t.length - 1])) { t.push(m.regularMarketTime); c.push(px); h.push(px); l.push(px); v.push(m.regularMarketVolume ?? 0); }
    else c[c.length - 1] = px;
  }
  return { sym: sym.toUpperCase(), nombre: m.longName ?? m.shortName ?? sym, moneda: m.currency ?? "USD", tipo: m.instrumentType ?? "", t, c, h, l, v, px, fecha: dia(m.regularMarketTime ?? t[t.length - 1]) };
}

// Indicadores (mismas fórmulas que la app): RSI 14 de Wilder, medias simples, ATR 14, volumen relativo, 52 semanas y rendimientos por calendario.
function indicadores(s: NonNullable<Awaited<ReturnType<typeof yahoo>>>) {
  const { c, h, l, v, t } = s, n = c.length;
  const o: Record<string, number | null> = {};
  if (n > 15) {
    let ag = 0, ap = 0;
    for (let i = 1; i <= 14; i++) { const d = c[i] - c[i - 1]; d > 0 ? (ag += d) : (ap -= d); }
    ag /= 14; ap /= 14;
    for (let i = 15; i < n; i++) { const d = c[i] - c[i - 1]; ag = (ag * 13 + Math.max(d, 0)) / 14; ap = (ap * 13 + Math.max(-d, 0)) / 14; }
    o.rsi = ap === 0 ? 100 : 100 - 100 / (1 + ag / ap);
  }
  const sma = (k: number) => (n >= k ? c.slice(n - k).reduce((a, b) => a + b, 0) / k : null);
  o.sma50 = sma(50); o.sma200 = sma(200);
  const desde = (dias: number) => { const lim = t[n - 1] - dias * 86400; let k = -1; for (let i = 0; i < n; i++) if (t[i] <= lim) k = i; return k; };
  const k52 = desde(365), i52 = k52 < 0 ? 0 : k52 + 1;
  o.h52 = Math.max(...h.slice(i52)); o.l52 = Math.min(...l.slice(i52));
  if (n > 15) { let s2 = 0; for (let i = n - 14; i < n; i++) s2 += Math.max(h[i] - l[i], Math.abs(h[i] - c[i - 1]), Math.abs(l[i] - c[i - 1])); o.atr = s2 / 14; }
  if (n > 51) { const b = v.slice(n - 51, n - 1); const p = b.reduce((a, x) => a + x, 0) / b.length; o.vrel = p ? v[n - 1] / p : null; }
  const ret = (d: number) => { const k = desde(d); return k < 0 ? null : c[n - 1] / c[k] - 1; };
  o.r1m = ret(30); o.r6m = ret(182); o.r1a = ret(365);
  o.dia = n > 1 ? c[n - 1] / c[n - 2] - 1 : null;
  return o;
}

// Ficha de texto de un activo para el modelo.
function fichaActivo(s: NonNullable<Awaited<ReturnType<typeof yahoo>>>, rk?: Record<string, unknown>) {
  const i = indicadores(s);
  const px = s.px;
  let txt = `### ${s.sym} · ${s.nombre} (${s.tipo}, ${s.moneda}) — Yahoo Finance, cierre/precio del ${s.fecha}
Precio ${n2(px)} (${pc(i.dia, 2)} en el día) · RSI(14) ${n2(i.rsi, 1)} · volumen ${n2(i.vrel)}× su promedio de 50 sesiones · ATR(14) ${n2(i.atr)}
Media 50 días ${n2(i.sma50)} (precio ${i.sma50 ? pc(px / i.sma50 - 1) : "s/d"}) · media 200 días ${n2(i.sma200)} (precio ${i.sma200 ? pc(px / i.sma200 - 1) : "s/d"})
Rango 52 semanas ${n2(i.l52)}–${n2(i.h52)} (${i.h52 ? pc(px / i.h52 - 1) : "s/d"} desde el máximo) · rendimientos: 1 mes ${pc(i.r1m)}, 6 meses ${pc(i.r6m)}, 1 año ${pc(i.r1a)}`;
  if (rk) {
    const ve = rk.ve as number | undefined;
    txt += `\nRanking V.H. Capital: puesto ${rk.n}, veredicto ${rk.ver ?? "s/d"}, aprueba ${p0(rk.ap)} del filtro, valor esperado DCF ${n2(ve)} → descuento hoy ${ve ? pc(1 - px / ve) : "s/d"}${rk.filtro ? `, filtro: ${rk.filtro}` : ""}${rk.tec ? `, técnico: ${rk.tec}` : ""}`;
  } else txt += `\nNo está en el ranking V.H. Capital (sin DCF del método: no se puede dar valor esperado ni descuento).`;
  return txt;
}

// Tickers mencionados en la pregunta (en mayúsculas, o nombres comunes).
const NO_TICKER = new Set("A,O,Y,E,U,EL,LA,LO,LOS,LAS,UN,UNA,DE,DEL,EN,ES,SI,NO,MI,MIS,TU,YO,QUE,QUÉ,CON,POR,PARA,RSI,DCF,PEG,ETF,ETN,BDC,ROE,ROIC,WACC,EBITDA,FCF,IA,AI,EE,UU,USA,USD,CLP,PE,PER,EPS,VE,SMA,EMA,ATR,OBV,MACD,ADX,VIX,DXY,FED,IPC,PCE,IGC,DCA,SEC,CEO,CFO,OK,VS,S,P,TOP,GICS,EV,PIB,IPO,M,B,K,Q1,Q2,Q3,Q4".split(","));
const NOMBRES: Record<string, string> = {
  bitcoin: "BTC-USD", ethereum: "ETH-USD", solana: "SOL-USD", nvidia: "NVDA", apple: "AAPL", microsoft: "MSFT", google: "GOOGL", alphabet: "GOOGL",
  amazon: "AMZN", meta: "META", tesla: "TSLA", netflix: "NFLX", taiwan: "TSM", tsmc: "TSM", broadcom: "AVGO", amd: "AMD", intel: "INTC", oro: "GC=F",
  "s&p": "^GSPC", "s&p 500": "^GSPC", nasdaq: "^IXIC", petróleo: "CL=F", petroleo: "CL=F", berkshire: "BRK-B", visa: "V", mastercard: "MA", coca: "KO",
};
function tickersDe(texto: string, extra: string[]) {
  const out = new Set(extra.map((x) => x.toUpperCase()));
  for (const m of texto.matchAll(/\b([A-Z]{1,5}(?:[.-][A-Z]{1,3})?|\^[A-Z]{2,6})\b/g)) if (!NO_TICKER.has(m[1])) out.add(m[1]);
  const bajo = texto.toLowerCase();
  for (const [k, v] of Object.entries(NOMBRES)) if (new RegExp(`(^|[^a-záéíóúñ])${k.replace(/[.*+?^${}()|[\]\\&]/g, "\\$&")}([^a-záéíóúñ]|$)`).test(bajo)) out.add(v);
  return [...out].slice(0, 4);
}

// ¿La pregunta es sobre la cartera propia? (esas respuestas no se comparten con otros usuarios)
const esPersonal = (t: string) => /\b(mi|mis|tengo|tenemos|mía|mio|mío|aporte|efectivo|posici[oó]n(es)?|cartera|portafolio|compr[eé]|vend[ií])\b/i.test(t);

// ── Gemini ──
async function gemini(sistema: string, turnos: { role: string; parts: { text: string }[] }[]) {
  const clave = Deno.env.get("GEMINI_API_KEY");
  if (!clave) throw new Error("Falta la clave GEMINI_API_KEY en los secretos de Supabase.");
  // Modelos con plan gratuito, del más capaz al más liviano (si uno se agota o no existe, prueba el siguiente).
  const modelos = (Deno.env.get("GEMINI_MODELOS") ?? "gemini-3.8-flash,gemini-3.6-flash,gemini-3.5-flash-lite,gemini-3.1-flash-lite,gemini-2.5-flash").split(",");
  let ultimo = "";
  for (const mod of modelos) {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${mod.trim()}:generateContent`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": clave },
      body: JSON.stringify({ systemInstruction: { parts: [{ text: sistema }] }, contents: turnos, generationConfig: { temperature: 0.3, maxOutputTokens: 2048 } }),
    });
    if (r.ok) {
      const j = await r.json();
      const txt = (j.candidates?.[0]?.content?.parts ?? []).map((p: { text?: string }) => p.text ?? "").join("").trim();
      if (txt) return { texto: txt, modelo: mod.trim() };
      ultimo = "respuesta vacía";
      continue;
    }
    ultimo = `${mod}: ${r.status} ${(await r.text()).slice(0, 200)}`;
    if (![404, 429, 500, 503].includes(r.status)) break;
  }
  throw new Error(`Gemini no respondió (${ultimo}).`);
}

const SISTEMA = `Eres el asistente de inversiones de V.H. Capital, dentro de una app de Víctor Henríquez (Chile). Respondes en español de Chile, con tildes y ñ, directo y sin relleno ni disclaimers legales.
Reglas:
1. Usa SOLO los números del bloque DATOS (precios, indicadores, ranking, cartera, macro) y cita su fuente y fecha. Si un dato no está, dilo ("no lo tengo verificado") y no lo inventes ni lo estimes.
2. Separa hechos de estimaciones: marca [H] hecho, [E] estimación.
3. Todo análisis de un activo o de la cartera incluye RSI, volumen, contexto macro (Fed, inflación, dólar, VIX) y factores geopolíticos, con fecha.
4. Aplica el método V.H. Capital (bloque MÉTODO y MEMORIA): filtro de 4 puertas, pares de acciones, máximo 10 posiciones, gatillos de tesis, nada de alertas de precio, ante pánico esperar 48 horas.
5. Si das un veredicto usa una sola escala: COMPRAR · ACUMULAR · MANTENER · VIGILAR · EVITAR · VENDER, con confianza de 1 a 10. Sin DCF del método (activo fuera del ranking) no puedes dar COMPRAR ni ACUMULAR: como máximo VIGILAR, y dilo.
6. Para comparar activos usa una lista por activo con las mismas métricas en el mismo orden.
7. Formato: párrafos cortos, viñetas con "- ", títulos con "## ", negritas con **. Nada de tablas. Máximo ~350 palabras salvo que pidan detalle.
8. La MEMORIA son respuestas útiles de otros usuarios y análisis previos: úsala como referencia, pero los números del día mandan.
9. Montos de la cartera de un usuario solo se le muestran a él; nunca menciones datos de otros usuarios.`;

// ── Acción: preguntar ──
async function preguntar(uid: string, b: Record<string, unknown>) {
  const pregunta = String(b.pregunta ?? "").trim().slice(0, 1500);
  if (!pregunta) return json({ error: "Escribe una pregunta." }, 400);
  const historial = (Array.isArray(b.historial) ? b.historial : []).slice(-6) as { rol: string; texto: string }[];

  // Perfil, consentimiento, ranking compartido.
  const [{ data: perfil }, { data: consent }, { data: pub }] = await Promise.all([
    admin.from("profiles").select("rol, usuario").eq("id", uid).maybeSingle(),
    admin.from("ia_consent").select("consentido").eq("user_id", uid).maybeSingle(),
    admin.from("vh_publico").select("data, actualizado").eq("id", 1).maybeSingle(),
  ]);
  const esAdmin = perfil?.rol === "admin";
  const d = (pub?.data ?? {}) as Record<string, any>;
  const ranking: Record<string, any>[] = d.ranking ?? [];
  const top10: Record<string, any>[] = d.top10 ?? [];
  const rk = (tk: string) => top10.find((x) => x.tk === tk) ? { ...ranking.find((x) => x.tk === tk), ...top10.find((x) => x.tk === tk) } : ranking.find((x) => x.tk === tk);

  // Cartera del usuario.
  let cartera: { tk: string; acc: number; costo: number; ve?: number }[] = [];
  let efectivo: number | null = null;
  if (esAdmin) {
    const { data: s } = await admin.from("vh_snapshot").select("data").eq("id", 1).maybeSingle();
    cartera = ((s?.data as any)?.posiciones ?? []).map((p: any) => ({ tk: p.tk, acc: p.acc, costo: p.costo, ve: p.ve }));
    efectivo = (s?.data as any)?.efectivo ?? null;
    const { data: ops } = await admin.from("vh_ops_app").select("ticker,tipo,acciones,precio").eq("user_id", uid).eq("registrada", false);
    for (const o of ops ?? []) {
      const p = cartera.find((x) => x.tk === o.ticker);
      if (o.tipo === "COMPRA") { if (p) { p.costo = (p.acc * p.costo + o.acciones * o.precio) / (p.acc + o.acciones); p.acc += o.acciones; } else cartera.push({ tk: o.ticker, acc: o.acciones, costo: o.precio }); }
      else if (p) p.acc -= o.acciones;
    }
    cartera = cartera.filter((p) => p.acc > 0);
  } else {
    const { data: h } = await admin.from("holdings").select("ticker,cantidad,precio_compra").eq("user_id", uid).gt("cantidad", 0);
    cartera = (h ?? []).map((x: any) => ({ tk: x.ticker, acc: Number(x.cantidad), costo: Number(x.precio_compra), ve: d.ve?.[x.ticker]?.ve }));
  }
  const { data: tesis } = await admin.from("vh_tesis").select("ticker,tesis,gatillos").eq("user_id", uid);

  // Activos a consultar: los nombrados + (si pregunta por su cartera) sus posiciones.
  const personal = esPersonal(pregunta) || cartera.some((p) => new RegExp(`\\b${p.tk}\\b`).test(pregunta));
  const nombrados = tickersDe(pregunta, Array.isArray(b.tickers) ? (b.tickers as string[]) : []);
  const consultar = [...new Set([...nombrados, ...(personal ? cartera.map((p) => p.tk) : [])])].slice(0, 10);
  const series = (await Promise.all(consultar.map((s) => yahoo(s).catch(() => null)))).filter(Boolean) as NonNullable<Awaited<ReturnType<typeof yahoo>>>[];
  const px: Record<string, number> = Object.fromEntries(series.map((s) => [s.sym, s.px]));

  // Memoria compartida (búsqueda por significado) y tendencias de todos.
  // deno-lint-ignore no-explicit-any
  const [mem, tend]: [any[], any[]] = await Promise.all([
    vector(pregunta).then((e) => admin.rpc("match_knowledge", { query_embedding: e, match_count: 6 })).then((r) => (r.data ?? []) as any[]).catch(() => []),
    Promise.resolve(admin.rpc("ia_trending", { limite: 8 })).then((r) => (r.data ?? []) as any[]).catch(() => []),
  ]);
  const memoria = mem.filter((m) => m.similitud > 0.72);

  // Bloque de datos.
  const partes: string[] = [`Fecha y hora en Chile: ${hoyChile()}. Usuario: @${perfil?.usuario ?? "inversor"}${esAdmin ? " (Victor, dueño del método)" : ""}.`];
  for (const s of series) partes.push(fichaActivo(s, rk(s.sym)));
  for (const t of nombrados) if (!series.find((s) => s.sym === t)) partes.push(`### ${t}\nYahoo Finance no tiene datos para este símbolo (puede no ser un ticker válido).`);
  if (cartera.length) {
    const filas = cartera.map((p) => {
      const pr = px[p.tk];
      const ve = p.ve ?? d.ve?.[p.tk]?.ve;
      return `- ${p.tk}: ${p.acc} acciones a costo ${n2(p.costo)}${pr ? `, precio ${n2(pr)} (${pc(pr / p.costo - 1)}), valor ${n2(p.acc * pr, 0)}` : ""}${ve ? `, valor esperado DCF ${n2(ve)}${pr ? ` (descuento ${pc(1 - pr / ve)})` : ""}` : ""}${p.acc % 2 ? ", par a medias" : ""}`;
    });
    const tot = cartera.reduce((a, p) => a + (px[p.tk] ? p.acc * px[p.tk] : 0), 0);
    partes.push(`## CARTERA DEL USUARIO (${cartera.length} de 10 posiciones; solo para él)\n${filas.join("\n")}${tot ? `\nValor en acciones con precios de hoy: US$${n2(tot, 0)}` : ""}${efectivo != null ? ` · efectivo declarado US$${n2(efectivo, 0)}` : ""}`);
  } else partes.push("## CARTERA DEL USUARIO\nSin posiciones registradas.");
  if (tesis?.length) partes.push(`## TESIS Y GATILLOS DEL USUARIO\n${tesis.map((t: any) => `- ${t.ticker}: ${t.tesis ?? ""} | gatillos: ${JSON.stringify(t.gatillos)}`).join("\n")}`);
  if (d.ctx) partes.push(`## MACRO Y GEOPOLÍTICA (contexto V.H. Capital al ${d.ctx.fecha})\nFed y tasas: ${d.ctx.fed}\nInflación: ${d.ctx.inflacion}\nCrédito: ${d.ctx.spread}\nGeopolítica: ${d.ctx.geopolitica}`);
  if (d.macro) partes.push(`## MERCADO (Yahoo)\n${Object.entries(d.macro as Record<string, any>).map(([k, x]) => `- ${k}: ${n2(x.px)} (${pc(x.ch, 2)}, ${x.fecha})`).join("\n")}`);
  if (top10.length) partes.push(`## TOP 10 V.H. CAPITAL (ranking del ${d.corte_rk ?? "s/d"})\n${top10.map((t) => `- #${t.n} ${t.tk} ${t.e ?? ""}: ${t.ver ?? ""}, descuento ${pc(t.desc)}, ${t.filtro ?? ""}, técnico ${t.tec ?? ""}`).join("\n")}`);
  if (tend.length) partes.push(`## TENDENCIAS DE TODOS LOS USUARIOS (búsquedas, 30 días, anónimo)\n${tend.map((x) => `${x.ticker} (${x.busquedas})`).join(", ")}`);
  if (memoria.length) partes.push(`## MEMORIA (método y respuestas útiles anteriores)\n${memoria.map((m) => `- [${m.fuente}${m.ticker ? " " + m.ticker : ""}] ${m.titulo ?? ""}: ${String(m.contenido).slice(0, 900)}`).join("\n")}`);

  const turnos = [
    ...historial.map((h) => ({ role: h.rol === "ia" ? "model" : "user", parts: [{ text: String(h.texto).slice(0, 2000) }] })),
    { role: "user", parts: [{ text: `DATOS:\n${partes.join("\n\n")}\n\nPREGUNTA: ${pregunta}` }] },
  ];
  const { texto, modelo } = await gemini(SISTEMA, turnos);

  // Registro (el usuario ve el suyo; el aprendizaje colectivo depende del consentimiento).
  const { data: q } = await admin.from("ia_queries").insert({
    user_id: uid, tipo: "chat", ticker: nombrados[0] ?? null, consulta: pregunta, respuesta: texto,
    personal, meta: { modelo, tickers: series.map((s) => s.sym), memoria: memoria.length },
  }).select("id").single();
  if (consent?.consentido) {
    const filas = nombrados.map((t) => ({ user_id: uid, evento: "busqueda", ticker: t, meta: { origen: "asistente" } }));
    if (filas.length) await admin.from("ia_events").insert(filas);
  }
  const fuentes = [
    ...series.map((s) => `Yahoo Finance · ${s.sym} · ${s.fecha}`),
    ...(pub ? [`Ranking V.H. Capital · ${d.corte_rk ?? ""}`] : []),
    ...(d.ctx ? [`Contexto macro V.H. Capital · ${d.ctx.fecha}`] : []),
    ...(memoria.length ? [`Memoria compartida · ${memoria.length} referencias`] : []),
    `Gemini · ${modelo}`,
  ];
  return json({ answer: texto, sources: fuentes, query_id: q?.id ?? null, tickers: series.map((s) => s.sym) });
}

// ── Acción: feedback (👍 enseña a la memoria compartida) ──
async function feedback(uid: string, b: Record<string, unknown>) {
  const qid = String(b.query_id ?? "");
  const util = b.util === true;
  const { data: q } = await admin.from("ia_queries").select("id,user_id,consulta,respuesta,ticker,personal").eq("id", qid).maybeSingle();
  if (!q || q.user_id !== uid) return json({ error: "Consulta no encontrada." }, 404);
  await admin.from("ia_feedback").insert({ query_id: qid, user_id: uid, util });
  const { data: c } = await admin.from("ia_consent").select("consentido").eq("user_id", uid).maybeSingle();
  // Solo se comparte lo útil, con consentimiento y que no sea sobre la cartera propia.
  if (util && c?.consentido && !q.personal) {
    const contenido = `Pregunta: ${q.consulta}\nRespuesta útil: ${q.respuesta}`;
    await admin.from("ia_knowledge").upsert({
      clave: `qa:${qid}`, fuente: "qa", ticker: q.ticker, titulo: q.consulta.slice(0, 120), contenido, hash: await huella(contenido), embedding: await vector(contenido),
    }, { onConflict: "clave" });
    return json({ ok: true, aprendido: true });
  }
  if (!util) await admin.from("ia_knowledge").delete().eq("clave", `qa:${qid}`);
  return json({ ok: true, aprendido: false });
}

// ── Acción: ingestar (desde GitHub tras subir los datos; con el token de subida) ──
async function ingestar(b: Record<string, unknown>) {
  const { data: t } = await admin.from("vh_config").select("valor").eq("clave", "token_subida").maybeSingle();
  if (!t?.valor || b.token !== t.valor) return json({ error: "token inválido" }, 401);
  const { data: pub } = await admin.from("vh_publico").select("data").eq("id", 1).maybeSingle();
  const d = (pub?.data ?? {}) as Record<string, any>;
  // Documentos: reglas del método (vienen en la llamada), contexto macro y una ficha por activo del ranking.
  const docs: { clave: string; fuente: string; ticker?: string; titulo: string; contenido: string }[] = [];
  for (const r of (b.reglas as { titulo: string; contenido: string }[] | undefined) ?? [])
    docs.push({ clave: `reglas:${r.titulo}`, fuente: "reglas", titulo: r.titulo, contenido: `${r.titulo}. ${r.contenido}` });
  if (d.ctx) docs.push({ clave: "contexto", fuente: "contexto", titulo: `Macro y geopolítica al ${d.ctx.fecha}`, contenido: `Fed: ${d.ctx.fed} Inflación: ${d.ctx.inflacion} Crédito: ${d.ctx.spread} Geopolítica: ${d.ctx.geopolitica}` });
  const top = Object.fromEntries(((d.top10 ?? []) as any[]).map((x) => [x.tk, x]));
  for (const r of (d.ranking ?? []) as any[]) {
    const x = { ...r, ...(top[r.tk] ?? {}) };
    docs.push({ clave: `ranking:${r.tk}`, fuente: "analisis", ticker: r.tk, titulo: `${r.tk} ${r.e ?? ""} en el ranking V.H. Capital (${d.corte_rk ?? ""})`,
      contenido: `${r.tk} (${r.e ?? ""}), tipo ${r.tipo ?? ""}: puesto ${r.n} del ranking V.H. Capital del ${d.corte_rk ?? ""}, veredicto ${x.ver ?? "s/d"}, aprueba ${p0(r.ap)} del filtro (${(r.q ?? []).join(" · ")}), valor esperado DCF ${n2(r.ve)} con precio ${n2(r.px)} al corte (descuento ${pc(r.desc)})${x.filtro ? `, ${x.filtro}` : ""}${x.tec ? `, técnico ${x.tec}` : ""}${x.sec ? `, sector ${x.sec}` : ""}.` });
  }
  // Procesa por tandas (límite de CPU de la función): solo lo nuevo o cambiado.
  const desde = Number(b.desde ?? 0), tanda = 12;
  const lote = docs.slice(desde, desde + tanda);
  const { data: previos } = await admin.from("ia_knowledge").select("clave,hash").in("clave", lote.map((x) => x.clave));
  const hp = Object.fromEntries((previos ?? []).map((x: any) => [x.clave, x.hash]));
  let nuevos = 0;
  for (const doc of lote) {
    const h = await huella(doc.contenido);
    if (hp[doc.clave] === h) continue;
    await admin.from("ia_knowledge").upsert({ ...doc, hash: h, embedding: await vector(doc.contenido) }, { onConflict: "clave" });
    nuevos++;
  }
  const siguiente = desde + tanda < docs.length ? desde + tanda : null;
  // Al terminar, borra fichas de activos que salieron del ranking.
  if (siguiente === null) {
    const vigentes = new Set(docs.map((x) => x.clave));
    const { data: viejos } = await admin.from("ia_knowledge").select("clave").in("fuente", ["analisis", "reglas"]);
    const borrar = (viejos ?? []).map((x: any) => x.clave).filter((k: string) => k && !vigentes.has(k));
    if (borrar.length) await admin.from("ia_knowledge").delete().in("clave", borrar);
  }
  return json({ ok: true, total: docs.length, procesados: lote.length, nuevos, siguiente });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const b = (await req.json().catch(() => ({}))) as Record<string, unknown>;
    if (b.accion === "ingestar") return await ingestar(b);
    // El resto exige sesión iniciada en la app.
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: u } = await admin.auth.getUser(jwt);
    if (!u?.user) return json({ error: "Inicia sesión para usar el asistente." }, 401);
    if (b.accion === "feedback") return await feedback(u.user.id, b);
    return await preguntar(u.user.id, b);
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : String(e) }, 500);
  }
});
