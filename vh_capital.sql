-- V.H. Capital: base de datos completa. Copiar TODO (Ctrl+A, Ctrl+C) y pegar en Supabase > SQL Editor > New query > Run.
--  Terminal: perfiles, cartera, transacciones, watchlist y notas  (de esquema.sql)
--  V.H. Capital — Esquema de base de datos
--  Plataforma: Supabase (PostgreSQL)
--  Uso: Supabase  ->  SQL Editor  ->  New query  ->  pegar TODO  ->  Run
--  Es idempotente: puedes volver a correrlo sin romper nada.

-- 1) PERFILES  (extiende la tabla auth.users que crea Supabase)
create table if not exists public.profiles (
  id              uuid primary key references auth.users(id) on delete cascade,
  email           text,
  nombre          text,
  avatar_url      text,
  rol             text not null default 'user' check (rol in ('user','admin')),
  moneda          text not null default 'USD',
  dca_mensual     numeric default 400,
  max_posiciones  int     default 6,
  pct_consolidar  numeric default 15,
  creado_en       timestamptz default now()
);

-- 2) CARTERA (posiciones)
create table if not exists public.holdings (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users(id) on delete cascade,
  ticker         text not null,
  nombre         text,
  sector         text,
  cantidad       numeric not null default 0,
  precio_compra  numeric not null default 0,
  creado_en      timestamptz default now()
);
create index if not exists idx_holdings_user on public.holdings(user_id);

-- 3) TRANSACCIONES (Journal DCA: cada compra)
create table if not exists public.transactions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  ticker     text not null,
  fecha      date not null default current_date,
  pares      numeric not null,
  precio     numeric not null,
  nota       text,
  creado_en  timestamptz default now()
);
create index if not exists idx_tx_user on public.transactions(user_id);

-- 4) WATCHLIST (candidatas + alertas)
create table if not exists public.watchlist (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users(id) on delete cascade,
  ticker           text not null,
  precio_objetivo  numeric,
  alerta_rsi       numeric,
  creado_en        timestamptz default now(),
  unique (user_id, ticker)
);
create index if not exists idx_watch_user on public.watchlist(user_id);

-- 5) NOTAS por activo
create table if not exists public.notes (
  user_id         uuid not null references auth.users(id) on delete cascade,
  ticker          text not null,
  texto           text,
  actualizado_en  timestamptz default now(),
  primary key (user_id, ticker)
);

--  SEGURIDAD A NIVEL DE FILA (RLS)
--  Cada usuario solo puede ver y modificar SUS propias filas.
--  Supabase lo garantiza a nivel de base de datos.
alter table public.profiles      enable row level security;
alter table public.holdings      enable row level security;
alter table public.transactions  enable row level security;
alter table public.watchlist     enable row level security;
alter table public.notes         enable row level security;

-- PERFILES: el usuario gestiona su propio perfil
drop policy if exists perfil_select on public.profiles;
drop policy if exists perfil_insert on public.profiles;
drop policy if exists perfil_update on public.profiles;
drop policy if exists perfil_select on public.profiles;
create policy perfil_select on public.profiles for select using (auth.uid() = id);
drop policy if exists perfil_insert on public.profiles;
create policy perfil_insert on public.profiles for insert with check (auth.uid() = id);
drop policy if exists perfil_update on public.profiles;
create policy perfil_update on public.profiles for update using (auth.uid() = id) with check (auth.uid() = id);

-- CARTERA
drop policy if exists holdings_todo on public.holdings;
drop policy if exists holdings_todo on public.holdings;
create policy holdings_todo on public.holdings
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- TRANSACCIONES
drop policy if exists tx_todo on public.transactions;
drop policy if exists tx_todo on public.transactions;
create policy tx_todo on public.transactions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- WATCHLIST
drop policy if exists watch_todo on public.watchlist;
drop policy if exists watch_todo on public.watchlist;
create policy watch_todo on public.watchlist
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- NOTAS
drop policy if exists notes_todo on public.notes;
drop policy if exists notes_todo on public.notes;
create policy notes_todo on public.notes
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

--  CREACIÓN AUTOMÁTICA DEL PERFIL AL REGISTRARSE
--  Cuando alguien se registra (auth.users), se crea su fila en profiles.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, nombre)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'nombre', split_part(new.email, '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

--  HACERTE ADMINISTRADOR (cuenta maestra)
--  1) Primero regístrate en la app con TU correo.
--  2) Luego descomenta y ejecuta esta línea UNA sola vez:
-- update public.profiles set rol = 'admin' where email = 'victor.ahr.94@gmail.com';

--  FIN DEL ESQUEMA

--  Perfil: campos personalizables  (de migracion_perfil.sql)
--  Migración: campos de perfil personalizables
--  Pegar en Supabase → SQL Editor → Run (es idempotente)
alter table public.profiles add column if not exists descripcion text;
alter table public.profiles add column if not exists enfoque     text;
alter table public.profiles add column if not exists pais        text;
alter table public.profiles add column if not exists horizonte   text;
-- avatar_url y nombre ya existen en el esquema base.
-- La foto se guarda como imagen comprimida (data URL) en avatar_url.

--  Perfil: más campos  (de migracion_perfil2.sql)
--  Migración 2: más campos de perfil
--  Pegar en Supabase → SQL Editor → Run (idempotente)
alter table public.profiles add column if not exists cumple      date;
alter table public.profiles add column if not exists ciudad      text;
alter table public.profiles add column if not exists experiencia text;  -- principiante / intermedio / avanzado
alter table public.profiles add column if not exists riesgo      text;  -- tolerancia: baja / media / alta
-- (nombre, descripcion, enfoque, pais, horizonte, avatar_url ya existen)

--  IA fase 0: consentimiento, consultas y conocimiento  (de ia_fase0.sql)
--  IA · FASE 0 — Cimientos de datos para el aprendizaje propio
--  Plataforma: Supabase (PostgreSQL + pgvector)
--  Uso: Supabase -> SQL Editor -> New query -> pegar TODO -> Run
--  Idempotente: se puede correr varias veces sin romper nada.
--
--  Qué crea:
--   - Consentimiento por usuario (obligatorio para usar sus datos).
--   - Registro de consultas, feedback (👍/👎) y eventos de uso.
--   - Resultados reales de señales (para medir aciertos).
--   - Base de conocimiento con embeddings (RAG) + búsqueda vectorial.
--   - RLS: cada usuario solo ve lo suyo; la agregación es server-side.
--   - Vistas agregadas ANÓNIMAS (inteligencia colectiva).

-- Extensión de vectores (embeddings) para el RAG.
create extension if not exists vector;

-- 1) CONSENTIMIENTO  (sin esto NO se usan los datos del usuario)
create table if not exists public.ia_consent (
  user_id        uuid primary key references auth.users(id) on delete cascade,
  consentido     boolean not null default false,
  -- 'agregado_anonimo' = solo estadísticas anónimas; 'completo' = también fine-tuning.
  alcance        text not null default 'agregado_anonimo'
                 check (alcance in ('agregado_anonimo','completo')),
  actualizado_en timestamptz default now()
);

-- 2) CONSULTAS  (cada pregunta/análisis que hace el usuario)
create table if not exists public.ia_queries (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid references auth.users(id) on delete set null,
  tipo       text,                 -- 'accion' | 'cripto' | 'chat'
  ticker     text,
  consulta   text not null,        -- lo que preguntó / analizó
  respuesta  text,                 -- respuesta generada (opcional)
  creado_en  timestamptz default now()
);
create index if not exists idx_iaq_user   on public.ia_queries(user_id);
create index if not exists idx_iaq_ticker on public.ia_queries(ticker);
create index if not exists idx_iaq_fecha  on public.ia_queries(creado_en);

-- 3) FEEDBACK  (¿fue útil la respuesta? ¿el usuario actuó?)
create table if not exists public.ia_feedback (
  id        uuid primary key default gen_random_uuid(),
  query_id  uuid references public.ia_queries(id) on delete cascade,
  user_id   uuid references auth.users(id) on delete set null,
  util      boolean,               -- 👍 true / 👎 false
  actuo     boolean default false, -- ¿tomó una acción a partir de la respuesta?
  creado_en timestamptz default now()
);
create index if not exists idx_iaf_query on public.ia_feedback(query_id);

-- 4) RESULTADOS DE SEÑALES  (la "verdad" para que la IA aprenda)
--    Se rellena por un job: compara el precio al dar la señal vs
--    el precio N días después, y marca si acertó.
create table if not exists public.ia_outcomes (
  id             uuid primary key default gen_random_uuid(),
  ticker         text not null,
  senal          text,             -- 'alcista' | 'bajista' | 'neutral'
  precio_senal   numeric,          -- precio cuando se emitió la señal
  precio_post    numeric,          -- precio al cabo del horizonte
  horizonte_dias int,              -- p.ej. 30
  acierto        boolean,          -- true si la señal se cumplió
  evaluado_en    timestamptz default now()
);
create index if not exists idx_iao_ticker on public.ia_outcomes(ticker);

-- 5) BASE DE CONOCIMIENTO  (RAG · memoria que crece)
--    Guarda análisis, noticias, literatura y buenas respuestas como
--    embeddings. Dimensión 384 = modelo abierto MiniLM (barato y propio).
--    Si usas otro modelo, cambia la dimensión del vector.
create table if not exists public.ia_knowledge (
  id         uuid primary key default gen_random_uuid(),
  fuente     text,                 -- 'analisis'|'noticia'|'literatura'|'qa'
  ticker     text,
  titulo     text,
  contenido  text not null,
  embedding  vector(384),
  creado_en  timestamptz default now()
);
-- Índice de similitud coseno (HNSW = rápido para buscar vecinos).
create index if not exists idx_iak_embedding
  on public.ia_knowledge using hnsw (embedding vector_cosine_ops);
create index if not exists idx_iak_ticker on public.ia_knowledge(ticker);

-- 6) EVENTOS  (inteligencia colectiva: qué hace la gente)
create table if not exists public.ia_events (
  id        bigserial primary key,
  user_id   uuid references auth.users(id) on delete set null,
  evento    text not null,         -- 'busqueda'|'watch_add'|'compra'|'apertura'
  ticker    text,
  meta      jsonb,
  creado_en timestamptz default now()
);
create index if not exists idx_iae_evento on public.ia_events(evento);
create index if not exists idx_iae_ticker on public.ia_events(ticker);

--  SEGURIDAD (RLS)  ·  cada usuario solo ve/inserta lo suyo
alter table public.ia_consent   enable row level security;
alter table public.ia_queries   enable row level security;
alter table public.ia_feedback  enable row level security;
alter table public.ia_events    enable row level security;
alter table public.ia_knowledge enable row level security;
alter table public.ia_outcomes  enable row level security;

-- Consentimiento: el usuario gestiona el suyo.
drop policy if exists ia_consent_rw on public.ia_consent;
drop policy if exists ia_consent_rw on public.ia_consent;
create policy ia_consent_rw on public.ia_consent
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Consultas: el usuario inserta y ve solo las suyas.
drop policy if exists ia_queries_ins on public.ia_queries;
drop policy if exists ia_queries_ins on public.ia_queries;
create policy ia_queries_ins on public.ia_queries
  for insert with check (auth.uid() = user_id);
drop policy if exists ia_queries_sel on public.ia_queries;
drop policy if exists ia_queries_sel on public.ia_queries;
create policy ia_queries_sel on public.ia_queries
  for select using (auth.uid() = user_id);

-- Feedback: idem.
drop policy if exists ia_feedback_ins on public.ia_feedback;
drop policy if exists ia_feedback_ins on public.ia_feedback;
create policy ia_feedback_ins on public.ia_feedback
  for insert with check (auth.uid() = user_id);
drop policy if exists ia_feedback_sel on public.ia_feedback;
drop policy if exists ia_feedback_sel on public.ia_feedback;
create policy ia_feedback_sel on public.ia_feedback
  for select using (auth.uid() = user_id);

-- Eventos: idem.
drop policy if exists ia_events_ins on public.ia_events;
drop policy if exists ia_events_ins on public.ia_events;
create policy ia_events_ins on public.ia_events
  for insert with check (auth.uid() = user_id);
drop policy if exists ia_events_sel on public.ia_events;
drop policy if exists ia_events_sel on public.ia_events;
create policy ia_events_sel on public.ia_events
  for select using (auth.uid() = user_id);

-- Conocimiento: lectura para usuarios autenticados; la ESCRITURA la hace
-- el servidor (service_role) que salta RLS. No creamos policy de insert.
drop policy if exists ia_knowledge_sel on public.ia_knowledge;
drop policy if exists ia_knowledge_sel on public.ia_knowledge;
create policy ia_knowledge_sel on public.ia_knowledge
  for select using (auth.role() = 'authenticated');

-- Resultados: lectura para autenticados; escritura por el servidor.
drop policy if exists ia_outcomes_sel on public.ia_outcomes;
drop policy if exists ia_outcomes_sel on public.ia_outcomes;
create policy ia_outcomes_sel on public.ia_outcomes
  for select using (auth.role() = 'authenticated');

--  BÚSQUEDA VECTORIAL (RAG)  ·  el "recuerda lo parecido"
--  Devuelve los N fragmentos más similares a un embedding de consulta.
create or replace function public.match_knowledge(
  query_embedding vector(384),
  match_count int default 6,
  filtro_ticker text default null
)
returns table (
  id uuid, fuente text, ticker text, titulo text, contenido text, similitud float
)
language sql stable as $$
  select k.id, k.fuente, k.ticker, k.titulo, k.contenido,
         1 - (k.embedding <=> query_embedding) as similitud
  from public.ia_knowledge k
  where filtro_ticker is null or k.ticker = filtro_ticker
  order by k.embedding <=> query_embedding
  limit match_count;
$$;

--  INTELIGENCIA COLECTIVA (vistas AGREGADAS y ANÓNIMAS)
--  Nota: consúltalas desde el SERVIDOR (service_role) para agregar a
--  través de todos los usuarios respetando el consentimiento. No
--  exponen user_id: solo totales.

-- Tickers más buscados (ranking de interés colectivo).
create or replace view public.v_ia_tickers_populares as
  select ticker, count(*) as busquedas
  from public.ia_events
  where evento = 'busqueda' and ticker is not null
  group by ticker
  order by busquedas desc;

-- Precisión de las señales (tasa de acierto por tipo de señal).
create or replace view public.v_ia_precision_senales as
  select senal,
         count(*) filter (where acierto) as aciertos,
         count(*) as total,
         round(100.0 * count(*) filter (where acierto) / nullif(count(*),0), 1) as pct_acierto
  from public.ia_outcomes
  group by senal;

-- Utilidad de las respuestas (qué % fue marcado como útil).
create or replace view public.v_ia_utilidad as
  select date_trunc('week', creado_en) as semana,
         count(*) filter (where util) as utiles,
         count(*) as total
  from public.ia_feedback
  group by 1
  order by 1;

--  LISTO. Fase 0 = combustible de datos para el modelo propio.
--  Próximo: sembrar ia_knowledge con tu literatura financiera y
--  empezar a registrar consultas/feedback desde la app (ai_service).

--  IA fase 2: señales  (de ia_fase2.sql)
--  IA · FASE 2 — Señales propias (registro para el aprendizaje)
--  Plataforma: Supabase (PostgreSQL)
--  Requiere haber corrido antes ia_fase0.sql (tabla ia_outcomes).
--  Idempotente: se puede correr varias veces.
--
--  Idea: cada vez que la app emite una señal (tendencia de un activo), se
--  guarda aquí con su precio del momento. Un job posterior (outcomes_job.py)
--  mide el precio N días después y marca el acierto en ia_outcomes.
--  Con esos aciertos/errores se entrena el modelo propio.

--  SEÑALES emitidas (pendientes de evaluar)
create table if not exists public.ia_signals (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid references auth.users(id) on delete set null,
  ticker         text not null,
  senal          text not null,          -- 'alcista' | 'bajista' | 'neutral'
  precio_senal   numeric,                -- precio en el momento de la señal
  rsi            numeric,                -- RSI en ese momento (feature)
  horizonte_dias int not null default 30,-- a cuántos días se evalúa
  evaluado       boolean not null default false, -- ¿ya la midió el job?
  precio_post    numeric,                -- precio al vencer el horizonte (lo llena el job)
  acierto        boolean,                -- ¿la señal se cumplió? (etiqueta para entrenar)
  creado_en      timestamptz default now()
);
-- Índices para el job y las consultas por activo.
create index if not exists idx_ias_evaluado on public.ia_signals(evaluado);
create index if not exists idx_ias_ticker   on public.ia_signals(ticker);
create index if not exists idx_ias_fecha    on public.ia_signals(creado_en);

--  SEGURIDAD (RLS): el usuario inserta/ve las suyas; el job usa
--  service_role (salta RLS) para leer todas y evaluarlas.
alter table public.ia_signals enable row level security;

-- Inserta solo señales propias.
drop policy if exists ia_signals_ins on public.ia_signals;
drop policy if exists ia_signals_ins on public.ia_signals;
create policy ia_signals_ins on public.ia_signals
  for insert with check (auth.uid() = user_id);

-- Ve solo señales propias.
drop policy if exists ia_signals_sel on public.ia_signals;
drop policy if exists ia_signals_sel on public.ia_signals;
create policy ia_signals_sel on public.ia_signals
  for select using (auth.uid() = user_id);

--  LISTO. La app registra señales aquí; el job las evalúa y llena
--  ia_outcomes; luego train_signals.py entrena el modelo propio.

--  IA fase 3: tendencias y recomendaciones  (de ia_fase3.sql)
--  IA · FASE 3 — Recomendación colectiva (funciones agregadas)
--  Requiere ia_fase0.sql (tabla ia_events).
--  Idempotente.
--
--  Seguridad: son funciones SECURITY DEFINER que agregan a través de TODOS
--  los usuarios pero devuelven SOLO totales por ticker (nunca datos personales).
--  El usuario autenticado puede ejecutarlas; no puede leer eventos ajenos.

--  1) TENDENCIAS: tickers más buscados por todos (últimos 30 días)
create or replace function public.ia_trending(limite int default 8)
-- Devuelve pares (ticker, nº de búsquedas).
returns table(ticker text, busquedas bigint)
-- SQL puro, no modifica datos, corre como el dueño (agrega entre usuarios).
language sql stable security definer set search_path = public as $$
  -- Cuenta búsquedas por ticker en la ventana reciente.
  select e.ticker, count(*)::bigint as busquedas
  -- Sobre la tabla de eventos.
  from public.ia_events e
  -- Solo búsquedas con ticker de los últimos 30 días.
  where e.evento = 'busqueda' and e.ticker is not null
    and e.creado_en > now() - interval '30 days'
  -- Agrupa por ticker.
  group by e.ticker
  -- Los más buscados primero.
  order by busquedas desc
  -- Limita la cantidad.
  limit limite;
$$;

--  2) PARA TI: tendencias que el usuario actual AÚN no ha tocado
create or replace function public.ia_recomendar(limite int default 6)
-- Devuelve (ticker, interés) recomendados para quien llama.
returns table(ticker text, interes bigint)
-- Corre como dueño para poder agregar; auth.uid() sigue siendo el que llama.
language sql stable security definer set search_path = public as $$
  -- Cuenta interés (búsqueda/watch/compra) por ticker entre todos.
  select e.ticker, count(*)::bigint as interes
  -- Tabla de eventos.
  from public.ia_events e
  -- Eventos relevantes con ticker en los últimos 60 días.
  where e.evento in ('busqueda','watch_add','compra') and e.ticker is not null
    and e.creado_en > now() - interval '60 days'
    -- Excluye lo que el usuario actual ya tocó (no recomendar lo conocido).
    and e.ticker not in (
      -- Tickers con los que ya interactuó el usuario que llama.
      select ie.ticker from public.ia_events ie
      where ie.user_id = auth.uid() and ie.ticker is not null
    )
  -- Agrupa por ticker.
  group by e.ticker
  -- Mayor interés primero.
  order by interes desc
  -- Limita.
  limit limite;
$$;

--  3) CO-VISITA: "quienes vieron X también vieron Y" (item-item)
create or replace function public.ia_covisita(p_ticker text, limite int default 6)
-- Devuelve (ticker relacionado, veces).
returns table(ticker text, veces bigint)
-- Corre como dueño para cruzar entre usuarios; solo devuelve totales.
language sql stable security definer set search_path = public as $$
  -- Cuenta co-ocurrencias de otros tickers para los mismos usuarios.
  select b.ticker, count(*)::bigint as veces
  -- Eventos del ticker consultado (a) …
  from public.ia_events a
  -- … unidos con otros eventos del mismo usuario (b).
  join public.ia_events b
    on a.user_id = b.user_id and a.ticker <> b.ticker
  -- Filtra por el ticker pedido y búsquedas con ticker.
  where a.ticker = upper(p_ticker) and a.evento = 'busqueda'
    and b.evento = 'busqueda' and b.ticker is not null
  -- Agrupa por el ticker relacionado.
  group by b.ticker
  -- Los más co-visitados primero.
  order by veces desc
  -- Limita.
  limit limite;
$$;

--  Permisos: los usuarios autenticados pueden ejecutar estas funciones
--  (devuelven solo agregados anónimos).
grant execute on function public.ia_trending(int)          to authenticated;
grant execute on function public.ia_recomendar(int)         to authenticated;
grant execute on function public.ia_covisita(text, int)     to authenticated;

--  LISTO. La app llama a estas funciones (RPC) para mostrar
--  "Tendencias" y "Para ti" sin exponer datos de ningún usuario.

--  IA fase 4: registro de modelos  (de ia_fase4.sql)
--  IA · FASE 4 — MLOps (registro de modelos + monitoreo)
--  Requiere ia_fase0.sql (para el patrón de RLS y tipos).
--  Idempotente.
--
--  Objetivo: dar al "modelo propio" una vida de producción segura:
--    - versionar cada modelo entrenado con sus métricas,
--    - marcar UNA sola versión como ACTIVA (feature flag),
--    - registrar métricas de monitoreo en el tiempo (drift/performance),
--    - exponer al cliente solo lo mínimo y de forma segura.

-- Extensión para generar UUIDs (por si el proyecto aún no la tiene).
create extension if not exists "pgcrypto";

--  1) REGISTRO DE MODELOS: una fila por versión entrenada
create table if not exists public.ia_model_registry (
  -- Identificador único de la versión del modelo.
  id uuid primary key default gen_random_uuid(),
  -- Nombre del modelo (p.ej. 'senales').
  modelo text not null default 'senales',
  -- Versión legible (timestamp o semver); única por modelo.
  version text not null,
  -- Algoritmo usado (p.ej. 'gradient_boosting').
  algoritmo text,
  -- Nº de ejemplos con los que se entrenó.
  n_ejemplos int,
  -- AUC medio en el backtesting walk-forward (capacidad de discriminar).
  auc numeric,
  -- Exactitud media en el backtesting.
  exactitud numeric,
  -- ¿Superó la barra de calidad? (guardrail).
  aprobado boolean not null default false,
  -- ¿Es la versión ACTIVA que sirve la app? (solo una por modelo).
  activo boolean not null default false,
  -- Ruta/URI del artefacto del modelo (p.ej. storage o disco del servidor).
  artefacto_uri text,
  -- Notas del entrenamiento (features, ventanas, umbral, etc.).
  notas text,
  -- Fecha de creación.
  creado_en timestamptz not null default now()
);

-- No permitir dos versiones con el mismo nombre para el mismo modelo.
create unique index if not exists ia_model_registry_modelo_version
  on public.ia_model_registry(modelo, version);

-- Índice para encontrar rápido la versión activa de cada modelo.
create index if not exists ia_model_registry_activo
  on public.ia_model_registry(modelo, activo);

--  2) GARANTÍA: como máximo UN modelo activo por nombre
--     (trigger que apaga las demás versiones al activar una)
-- Función que, al marcar una fila como activa, desactiva las hermanas.
create or replace function public.ia_solo_un_activo()
-- Devuelve el registro nuevo (trigger de fila).
returns trigger
-- Corre con privilegios del dueño para poder actualizar hermanas.
language plpgsql security definer set search_path = public as $$
begin
  -- Solo actuar si esta fila queda activa.
  if new.activo then
    -- Apagar cualquier otra versión activa del mismo modelo.
    update public.ia_model_registry
      set activo = false
      where modelo = new.modelo and id <> new.id and activo = true;
  end if;
  -- Continuar con la inserción/actualización.
  return new;
end;
$$;

-- Elimina el trigger previo si existía (idempotencia).
drop trigger if exists trg_ia_solo_un_activo on public.ia_model_registry;
-- Crea el trigger que se dispara antes de insertar o actualizar.
create trigger trg_ia_solo_un_activo
  before insert or update on public.ia_model_registry
  for each row execute function public.ia_solo_un_activo();

--  3) MONITOREO: métricas en el tiempo (drift + performance en vivo)
create table if not exists public.ia_metrics_log (
  -- Identificador de la medición.
  id uuid primary key default gen_random_uuid(),
  -- A qué modelo/versión pertenece la métrica.
  modelo text not null default 'senales',
  -- Versión evaluada (puede ser la activa).
  version text,
  -- Nombre de la métrica (p.ej. 'auc_vivo', 'psi_rsi', 'tasa_acierto').
  metrica text not null,
  -- Valor numérico de la métrica.
  valor numeric,
  -- Ventana temporal evaluada (p.ej. '30d').
  ventana text,
  -- ¿Encendió una alerta? (guardrail de monitoreo).
  alerta boolean not null default false,
  -- Detalle libre (contexto de la alerta).
  detalle text,
  -- Momento de la medición.
  creado_en timestamptz not null default now()
);

-- Índice para consultar la evolución de una métrica.
create index if not exists ia_metrics_log_modelo_metrica
  on public.ia_metrics_log(modelo, metrica, creado_en desc);

--  4) RLS: escritura solo desde el servidor (service_role);
--     el cliente solo LEE lo mínimo del modelo activo.
-- Activa RLS en el registro de modelos.
alter table public.ia_model_registry enable row level security;
-- Activa RLS en el log de métricas.
alter table public.ia_metrics_log enable row level security;

-- Limpia políticas previas (idempotencia).
drop policy if exists ia_model_lectura_activo on public.ia_model_registry;
-- Los usuarios autenticados pueden LEER solo la versión activa y aprobada.
drop policy if exists ia_model_lectura_activo on public.ia_model_registry;
create policy ia_model_lectura_activo on public.ia_model_registry
  for select to authenticated
  using (activo = true and aprobado = true);

-- (No se crean políticas de INSERT/UPDATE: solo el service_role, que
--  bypassa RLS, escribe en estas tablas desde el servidor. El cliente
--  nunca puede insertar ni modificar versiones ni métricas.)

--  5) RPC: el cliente pregunta "¿hay modelo activo y aprobado?"
--     Devuelve solo metadatos seguros (nunca el artefacto).
create or replace function public.ia_modelo_activo(p_modelo text default 'senales')
-- Devuelve version + métricas del modelo activo (o nada si no hay).
returns table(version text, algoritmo text, auc numeric, exactitud numeric)
-- SQL puro, no modifica datos.
language sql stable security definer set search_path = public as $$
  -- Toma la versión activa y aprobada del modelo pedido.
  select r.version, r.algoritmo, r.auc, r.exactitud
  from public.ia_model_registry r
  where r.modelo = p_modelo and r.activo = true and r.aprobado = true
  -- Como mucho una fila.
  limit 1;
$$;

-- El cliente autenticado puede consultar si hay modelo activo.
grant execute on function public.ia_modelo_activo(text) to authenticated;

--  LISTO. El servidor (service_role) registra versiones y métricas;
--  la app solo ve la versión ACTIVA y APROBADA (feature flag + guardrail).

--  VH CAPITAL: datos de tu cartera (solo los lee el admin)
-- 1) Paquete de datos (una sola fila, id = 1) que sube «_build app vh.py».
create table if not exists public.vh_snapshot (
  id          int primary key default 1 check (id = 1),
  data        jsonb not null,
  actualizado timestamptz not null default now()
);
alter table public.vh_snapshot enable row level security;

-- Solo lo puede LEER un usuario con rol admin en profiles (Victor). Nadie lo escribe por la API.
drop policy if exists vh_leer_solo_admin on public.vh_snapshot;
create policy vh_leer_solo_admin on public.vh_snapshot for select
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.rol = 'admin'));

-- 2) Configuración privada (sin políticas: invisible para la API).
create table if not exists public.vh_config (
  clave text primary key,
  valor text not null
);
alter table public.vh_config enable row level security;

-- Token de subida (el mismo que guarda «Generadores/_supabase vh.json» en tu OneDrive).
insert into public.vh_config (clave, valor) values ('token_subida', '14c9c81d12f3eb6a47864ed40099bd1d3aea899cc2c6bf9b')
  on conflict (clave) do update set valor = excluded.valor;

-- 3) Única forma de escribir: esta función, que exige el token. Solo puede reemplazar el paquete.
create or replace function public.vh_subir(p_token text, p_data jsonb)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare t text;
begin
  select valor into t from public.vh_config where clave = 'token_subida';
  if t is null or p_token is distinct from t then
    raise exception 'token inválido';
  end if;
  insert into public.vh_snapshot (id, data, actualizado) values (1, p_data, now())
    on conflict (id) do update set data = excluded.data, actualizado = now();
  return now();
end;
$$;
revoke all on function public.vh_subir(text, jsonb) from public;
grant execute on function public.vh_subir(text, jsonb) to anon, authenticated;

alter table public.profiles add column if not exists usuario text;
alter table public.profiles add column if not exists cartera_publica boolean not null default false;

--  ADMINISTRADOR: tu cuenta (victor.ahr.94@gmail.com) queda como admin
--  ahora si ya existe, o en el momento en que te registres en la app.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, nombre, rol, cartera_publica)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'nombre', split_part(new.email, '@', 1)),
    case when lower(new.email) = 'victor.ahr.94@gmail.com' then 'admin' else 'user' end,
    lower(new.email) = 'victor.ahr.94@gmail.com'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Crea el perfil de quienes ya se habían registrado antes de este script.
insert into public.profiles (id, email, nombre)
  select u.id, u.email, split_part(u.email, '@', 1) from auth.users u
  on conflict (id) do nothing;
update public.profiles set rol = 'admin' where lower(email) = 'victor.ahr.94@gmail.com';

-- Nadie puede cambiarse el rol a sí mismo desde la app (solo desde este editor).
create or replace function public.proteger_rol()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.rol is distinct from old.rol and auth.uid() is not null then
    new.rol := old.rol;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_proteger_rol on public.profiles;
create trigger trg_proteger_rol before update on public.profiles
  for each row execute function public.proteger_rol();

--  V.H. CAPITAL PARA TODOS: usuario, cartera pública en %, tesis propias y ranking compartido
-- Compras y ventas que Victor registra en la app: se ven al instante como «pendientes» hasta anotarlas en operaciones.csv.
create table if not exists public.vh_ops_app (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  ticker text not null,
  tipo text not null check (tipo in ('COMPRA', 'VENTA')),
  acciones numeric not null check (acciones > 0),
  precio numeric not null check (precio > 0),
  fecha date not null default (now() at time zone 'America/Santiago')::date,
  registrada boolean not null default false,
  creado timestamptz not null default now()
);
alter table public.vh_ops_app enable row level security;
drop policy if exists vh_ops_propias on public.vh_ops_app;
create policy vh_ops_propias on public.vh_ops_app for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
grant select, insert, update, delete on public.vh_ops_app to authenticated;

-- Lectura de las pendientes desde GitHub (con el token de subida), para anotarlas en operaciones.csv.
create or replace function public.vh_pendientes(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare t text;
begin
  select valor into t from public.vh_config where clave = 'token_subida';
  if t is null or p_token is distinct from t then raise exception 'token inválido'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('fecha', to_char(o.fecha, 'DD-MM-YYYY'), 'tipo', o.tipo, 'ticker', o.ticker,
            'acciones', o.acciones, 'precio', o.precio, 'creado', o.creado) order by o.creado)
     from public.vh_ops_app o join public.profiles p on p.id = o.user_id
    where p.rol = 'admin' and not o.registrada), '[]'::jsonb);
end; $$;
revoke all on function public.vh_pendientes(text) from public;
grant execute on function public.vh_pendientes(text) to anon, authenticated;

alter table public.profiles add column if not exists usuario text;
alter table public.profiles add column if not exists cartera_publica boolean not null default false;
create unique index if not exists idx_profiles_usuario on public.profiles (lower(usuario));

-- Usuario automático (parte del correo antes de @; si se repite, se agrega un número).
create or replace function public.vh_usuario_libre(base text, yo uuid)
returns text language plpgsql security definer set search_path = public as $$
declare u text := regexp_replace(lower(coalesce(base, 'inversor')), '[^a-z0-9_.]', '', 'g'); n int := 1; cand text;
begin
  if length(u) < 3 then u := 'inversor'; end if;
  cand := u;
  while exists (select 1 from public.profiles where lower(usuario) = cand and id <> yo) loop
    n := n + 1; cand := u || n;
  end loop;
  return cand;
end; $$;

create or replace function public.vh_poner_usuario()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.usuario is null or btrim(new.usuario) = '' then
    -- Nunca sale del correo (sería público en el buscador): admin = voltrex; resto = inversor + número.
    new.usuario := public.vh_usuario_libre(case when new.rol = 'admin' then 'voltrex' else 'inversor' || (1000 + floor(random() * 9000))::int end, new.id);
  else
    new.usuario := regexp_replace(lower(btrim(new.usuario)), '[^a-z0-9_.]', '', 'g');
  end if;
  return new;
end; $$;
drop trigger if exists trg_vh_usuario on public.profiles;
create trigger trg_vh_usuario before insert or update of usuario on public.profiles
  for each row execute function public.vh_poner_usuario();
-- El disparador asigna un usuario a quien todavía no tenga.
update public.profiles set usuario = '' where usuario is null;
-- Tu cartera (admin) aparece en el buscador desde el inicio.
update public.profiles set cartera_publica = true where rol = 'admin';

-- Ranking compartido (solo lectura para cualquier cuenta con sesión iniciada).
create table if not exists public.vh_publico (
  id int primary key default 1 check (id = 1),
  data jsonb not null,
  actualizado timestamptz not null default now()
);
alter table public.vh_publico enable row level security;
drop policy if exists vh_publico_leer on public.vh_publico;
create policy vh_publico_leer on public.vh_publico for select using (auth.uid() is not null);

-- La subida de tus datos también actualiza el ranking compartido (sin tu cartera).
create or replace function public.vh_subir(p_token text, p_data jsonb)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare t text;
begin
  select valor into t from public.vh_config where clave = 'token_subida';
  if t is null or p_token is distinct from t then raise exception 'token inválido'; end if;
  insert into public.vh_snapshot (id, data, actualizado) values (1, p_data, now())
    on conflict (id) do update set data = excluded.data, actualizado = now();
  insert into public.vh_publico (id, data, actualizado) values (1, jsonb_build_object(
      'ranking', p_data->'ranking', 'top10', p_data->'top10', 'tit_top', p_data->'tit_top', 'corte_rk', p_data->'corte_rk',
      'ctx', p_data->'ctx', 'macro', p_data->'macro', 'comision', p_data->'comision', 'max_pos', p_data->'max_pos',
      've', (select coalesce(jsonb_object_agg(x->>'tk', jsonb_build_object('ve', x->'ve', 'fecha', x->'ve_fecha')), '{}'::jsonb)
             from jsonb_array_elements(coalesce(p_data->'posiciones', '[]'::jsonb)) x where x->'ve' is not null and x->>'ve' <> 'null')
    ), now())
    on conflict (id) do update set data = excluded.data, actualizado = now();
  -- Operaciones hechas en la app por el admin que ya aparecen en su registro oficial: quedan anotadas.
  update public.vh_ops_app o set registrada = true
   where not o.registrada
     and exists (select 1 from jsonb_array_elements(coalesce(p_data->'historial', '[]'::jsonb)) h
                  where upper(h->>'tk') = upper(o.ticker) and h->>'t' = o.tipo
                    and abs((h->>'n')::numeric - o.acciones) < 0.0001 and h->>'f' = to_char(o.fecha, 'DD-MM-YYYY')
                    and coalesce((h->>'pendiente')::boolean, false) = false);
  return now();
end; $$;
revoke all on function public.vh_subir(text, jsonb) from public;
grant execute on function public.vh_subir(text, jsonb) to anon, authenticated;

-- Tesis y gatillos de cada usuario (cada uno ve y edita solo los suyos).
create table if not exists public.vh_tesis (
  user_id uuid not null references auth.users(id) on delete cascade,
  ticker text not null,
  tesis text,
  gatillos jsonb not null default '[]'::jsonb,
  no_invalida text,
  actualizado timestamptz not null default now(),
  primary key (user_id, ticker)
);
alter table public.vh_tesis enable row level security;
drop policy if exists vh_tesis_propias on public.vh_tesis;
create policy vh_tesis_propias on public.vh_tesis for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Buscador de inversores: solo usuarios que muestran su cartera; devuelve usuario y nombre, nada más.
drop function if exists public.vh_buscar(text);
create or replace function public.vh_buscar(p_texto text)
returns table (usuario text)
language sql stable security definer set search_path = public as $$
  select p.usuario from public.profiles p
  where auth.uid() is not null and p.cartera_publica and p.usuario is not null
    and p.usuario ilike '%' || btrim(p_texto) || '%'
  order by p.usuario limit 20;
$$;
revoke all on function public.vh_buscar(text) from public;
grant execute on function public.vh_buscar(text) to authenticated;

-- Cartera pública en %: por acción, costo promedio y una «proporción» sin montos
-- (acciones ÷ costo total). Con el precio de hoy la app calcula pesos y rentabilidades en %.
create or replace function public.vh_cartera_publica(p_usuario text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p record; pos jsonb; tot numeric;
begin
  if auth.uid() is null then raise exception 'inicia sesión'; end if;
  select id, usuario, nombre, rol, cartera_publica into p from public.profiles where lower(usuario) = lower(btrim(p_usuario));
  if p.id is null or not p.cartera_publica then return null; end if;
  if p.rol = 'admin' then
    select jsonb_agg(jsonb_build_object('tk', x->>'tk', 'acc', (x->>'acc')::numeric, 'costo', (x->>'costo')::numeric))
      into pos from public.vh_snapshot s, jsonb_array_elements(s.data->'posiciones') x where s.id = 1;
  else
    select jsonb_agg(jsonb_build_object('tk', h.ticker, 'acc', h.cantidad, 'costo', h.precio_compra))
      into pos from public.holdings h where h.user_id = p.id and h.cantidad > 0;
  end if;
  select sum((x->>'acc')::numeric * (x->>'costo')::numeric) into tot from jsonb_array_elements(coalesce(pos, '[]'::jsonb)) x;
  return jsonb_build_object('usuario', p.usuario,
    'posiciones', coalesce((select jsonb_agg(jsonb_build_object('tk', x->>'tk', 'costo', (x->>'costo')::numeric,
        'q', case when coalesce(tot, 0) = 0 then 0 else (x->>'acc')::numeric / tot end))
      from jsonb_array_elements(coalesce(pos, '[]'::jsonb)) x), '[]'::jsonb));
end; $$;
revoke all on function public.vh_cartera_publica(text) from public;
grant execute on function public.vh_cartera_publica(text) to authenticated;

-- Asistente IA: memoria compartida con clave única (para actualizar sin duplicar) y marca de preguntas personales.
alter table public.ia_knowledge add column if not exists clave text;
alter table public.ia_knowledge add column if not exists hash text;
create unique index if not exists idx_iak_clave on public.ia_knowledge(clave);
alter table public.ia_queries add column if not exists personal boolean not null default false;
alter table public.ia_queries add column if not exists meta jsonb;
-- Tendencias: cuentan búsquedas, seguimientos y compras de quienes dieron su consentimiento.
create or replace function public.ia_trending(limite int default 8)
returns table(ticker text, busquedas bigint)
language sql stable security definer set search_path = public as $$
  select e.ticker, count(*)::bigint
  from public.ia_events e join public.ia_consent c on c.user_id = e.user_id and c.consentido
  where e.evento in ('busqueda', 'watch_add', 'compra') and e.ticker is not null and e.creado_en > now() - interval '30 days'
  group by e.ticker order by 2 desc limit limite;
$$;

-- ════════ MOTOR V.H. (IA propia, sin modelos externos) ════════
-- Señales: cada situación de un activo (ranking diario, análisis del motor, compras y ventas reales, e historia de mercado)
-- con sus rasgos y su resultado posterior a 30, 90 y 180 días. Es la base de lo que el motor «aprende». Anónimo: sin user_id.
create table if not exists public.motor_senales (
  id bigserial primary key,
  ticker text not null,
  fecha date not null,
  origen text not null,            -- ranking | motor | compra | venta | compra_vh | venta_vh | historico
  precio numeric not null,
  veredicto text,
  feats jsonb not null default '{}'::jsonb,   -- rsi, caida52, dist200, vrel, desc, ap
  r30 numeric, r90 numeric, r180 numeric,
  creado timestamptz not null default now(),
  unique (ticker, fecha, origen)
);
create index if not exists idx_ms_pend on public.motor_senales(fecha) where r180 is null;
alter table public.motor_senales enable row level security;
-- Nadie lee ni escribe directo: todo pasa por las funciones de abajo.

-- Memoria de texto (búsqueda en español, sin embeddings).
create index if not exists idx_iak_texto on public.ia_knowledge using gin (to_tsvector('spanish', coalesce(titulo, '') || ' ' || contenido));
alter table public.ia_knowledge add column if not exists votos int not null default 0;

-- Token de subida (GitHub).
create or replace function public._motor_token_ok(p_token text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.vh_config where clave = 'token_subida' and valor = p_token);
$$;

-- GitHub: registra señales en lote (upsert).
create or replace function public.motor_registrar(p_token text, p_filas jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  insert into public.motor_senales (ticker, fecha, origen, precio, veredicto, feats, r30, r90, r180)
  select upper(x->>'ticker'), (x->>'fecha')::date, x->>'origen', (x->>'precio')::numeric, x->>'veredicto', coalesce(x->'feats', '{}'::jsonb),
         (x->>'r30')::numeric, (x->>'r90')::numeric, (x->>'r180')::numeric
  from jsonb_array_elements(p_filas) x
  where (x->>'precio')::numeric > 0
  on conflict (ticker, fecha, origen) do update
    set precio = excluded.precio, veredicto = excluded.veredicto, feats = excluded.feats,
        r30 = coalesce(excluded.r30, motor_senales.r30), r90 = coalesce(excluded.r90, motor_senales.r90), r180 = coalesce(excluded.r180, motor_senales.r180);
  get diagnostics n = row_count;
  return n;
end; $$;

-- GitHub: señales que ya cumplieron 30/90/180 días y no tienen resultado.
create or replace function public.motor_pendientes(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'ticker', ticker, 'fecha', fecha, 'precio', precio))
    from public.motor_senales
    where (r30 is null and fecha <= current_date - 30) or (r90 is null and fecha <= current_date - 90) or (r180 is null and fecha <= current_date - 180)), '[]'::jsonb);
end; $$;

-- GitHub: guarda resultados.
create or replace function public.motor_resultados(p_token text, p_filas jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  update public.motor_senales s set
    r30 = coalesce((x->>'r30')::numeric, s.r30), r90 = coalesce((x->>'r90')::numeric, s.r90), r180 = coalesce((x->>'r180')::numeric, s.r180)
  from jsonb_array_elements(p_filas) x where s.id = (x->>'id')::bigint;
  get diagnostics n = row_count;
  return n;
end; $$;

-- GitHub: memoria de texto (reglas, contexto, fichas del ranking).
create or replace function public.motor_conocimiento(p_token text, p_docs jsonb, p_fuentes text[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  insert into public.ia_knowledge (clave, fuente, ticker, titulo, contenido)
  select x->>'clave', x->>'fuente', x->>'ticker', x->>'titulo', x->>'contenido' from jsonb_array_elements(p_docs) x
  on conflict (clave) do update set fuente = excluded.fuente, ticker = excluded.ticker, titulo = excluded.titulo, contenido = excluded.contenido, creado_en = now();
  get diagnostics n = row_count;
  -- Borra lo que ya no viene (solo de las fuentes renovadas).
  if p_fuentes is not null then
    delete from public.ia_knowledge k where k.fuente = any(p_fuentes)
      and not exists (select 1 from jsonb_array_elements(p_docs) x where x->>'clave' = k.clave);
  end if;
  return n;
end; $$;

-- App: registra una señal anónima (análisis del motor, compra o venta). Una por activo, día y origen.
create or replace function public.motor_senal(p_ticker text, p_precio numeric, p_origen text, p_veredicto text, p_feats jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_origen not in ('motor', 'compra', 'venta') or p_precio is null or p_precio <= 0 then return; end if;
  insert into public.motor_senales (ticker, fecha, origen, precio, veredicto, feats)
  values (upper(p_ticker), (now() at time zone 'America/Santiago')::date, p_origen, p_precio, p_veredicto, coalesce(p_feats, '{}'::jsonb))
  on conflict (ticker, fecha, origen) do nothing;
end; $$;

create or replace function public._clip(x numeric, lo numeric, hi numeric) returns numeric
language sql immutable as $$ select case when x is null then null else least(greatest(x, lo), hi) end $$;

-- App: «situaciones parecidas» — vecinos más cercanos por rasgos y su resultado real.
create or replace function public.motor_similares(p_feats jsonb, p_k int default 150, p_ticker text default null)
returns jsonb language sql stable security definer set search_path = public as $$
  with base as (
    select s.ticker, s.origen, s.r30, s.r90, s.r180,
      -- Distancia media sobre los rasgos que ambos tienen (escalas 0–1).
      (  coalesce(power(((s.feats->>'rsi')::numeric - (p_feats->>'rsi')::numeric) / 100, 2), 0) * 1.0
       + coalesce(power(public._clip((s.feats->>'caida52')::numeric, 0, 0.8) - public._clip((p_feats->>'caida52')::numeric, 0, 0.8), 2), 0) * 1.5
       + coalesce(power(public._clip((s.feats->>'dist200')::numeric, -0.5, 0.5) - public._clip((p_feats->>'dist200')::numeric, -0.5, 0.5), 2), 0) * 1.0
       + coalesce(power(public._clip((s.feats->>'desc')::numeric, -1, 1) - public._clip((p_feats->>'desc')::numeric, -1, 1), 2), 0) * 2.0
       + coalesce(power((s.feats->>'ap')::numeric - (p_feats->>'ap')::numeric, 2), 0) * 1.0
      ) / nullif(
         (case when s.feats ? 'rsi' and p_feats ? 'rsi' then 1.0 else 0 end)
       + (case when s.feats ? 'caida52' and p_feats ? 'caida52' then 1.5 else 0 end)
       + (case when s.feats ? 'dist200' and p_feats ? 'dist200' then 1.0 else 0 end)
       + (case when s.feats ? 'desc' and p_feats ? 'desc' then 2.0 else 0 end)
       + (case when s.feats ? 'ap' and p_feats ? 'ap' then 1.0 else 0 end), 0) as d,
      (case when s.feats ? 'rsi' and p_feats ? 'rsi' then 1 else 0 end) + (case when s.feats ? 'caida52' and p_feats ? 'caida52' then 1 else 0 end)
       + (case when s.feats ? 'dist200' and p_feats ? 'dist200' then 1 else 0 end) + (case when s.feats ? 'desc' and p_feats ? 'desc' then 1 else 0 end)
       + (case when s.feats ? 'ap' and p_feats ? 'ap' then 1 else 0 end) as comunes
    from public.motor_senales s
    where s.r90 is not null
  ), vec as (
    select * from base where comunes >= 2 and d is not null order by d limit greatest(least(p_k, 500), 20)
  )
  select jsonb_build_object(
    'n', count(*), 'dist', round(avg(d)::numeric, 4), 'rasgos', max(comunes),
    'r30', round(avg(r30)::numeric, 4), 'r90', round(avg(r90)::numeric, 4), 'r180', round(avg(r180)::numeric, 4), 'n180', count(r180),
    'mediana90', round((percentile_cont(0.5) within group (order by r90))::numeric, 4),
    'gana90', round(avg(case when r90 > 0 then 1.0 else 0 end)::numeric, 4),
    'peor90', round(min(r90)::numeric, 4), 'mejor90', round(max(r90)::numeric, 4),
    'reales', count(*) filter (where origen <> 'historico'),
    'mismo', (select jsonb_build_object('n', count(*), 'r90', round(avg(r90)::numeric, 4)) from public.motor_senales where p_ticker is not null and ticker = upper(p_ticker) and r90 is not null)
  ) from vec;
$$;

-- App: qué ha aprendido el motor (resultados a 90 días por veredicto, RSI, caída, descuento y origen).
create or replace function public.motor_aprendizaje()
returns jsonb language sql stable security definer set search_path = public as $$
  with s as (select * from public.motor_senales where r90 is not null),
  g as (
    select 'veredicto' as grupo, coalesce(veredicto, 'sin veredicto') as tramo, count(*) n, avg(r90) r90, avg(case when r90 > 0 then 1.0 else 0 end) gana from s where veredicto is not null group by 2
    union all
    select 'rsi', case when (feats->>'rsi')::numeric < 30 then '1 · menos de 30' when (feats->>'rsi')::numeric < 50 then '2 · 30 a 50' when (feats->>'rsi')::numeric < 70 then '3 · 50 a 70' else '4 · 70 o más' end,
           count(*), avg(r90), avg(case when r90 > 0 then 1.0 else 0 end) from s where feats ? 'rsi' group by 2
    union all
    select 'caida', case when (feats->>'caida52')::numeric < 0.1 then '1 · menos de 10%' when (feats->>'caida52')::numeric < 0.2 then '2 · 10% a 20%' when (feats->>'caida52')::numeric < 0.35 then '3 · 20% a 35%' else '4 · 35% o más' end,
           count(*), avg(r90), avg(case when r90 > 0 then 1.0 else 0 end) from s where feats ? 'caida52' group by 2
    union all
    select 'descuento', case when (feats->>'desc')::numeric < 0 then '1 · con prima' when (feats->>'desc')::numeric < 0.1 then '2 · 0% a 10%' when (feats->>'desc')::numeric < 0.2 then '3 · 10% a 20%' else '4 · 20% o más' end,
           count(*), avg(r90), avg(case when r90 > 0 then 1.0 else 0 end) from s where feats ? 'desc' group by 2
    union all
    select 'origen', origen, count(*), avg(r90), avg(case when r90 > 0 then 1.0 else 0 end) from s group by 2
  )
  select jsonb_build_object(
    'total', (select count(*) from public.motor_senales),
    'evaluadas', (select count(*) from s),
    'reales', (select count(*) from s where origen <> 'historico'),
    'desde', (select min(fecha) from public.motor_senales),
    'grupos', coalesce((select jsonb_agg(jsonb_build_object('grupo', grupo, 'tramo', tramo, 'n', n, 'r90', round(r90::numeric, 4), 'gana', round(gana::numeric, 4)) order by grupo, tramo) from g), '[]'::jsonb),
    'utilidad', coalesce((select jsonb_agg(jsonb_build_object('tipo', z.tipo, 'n', z.n, 'utiles', z.u)) from
       (select q.tipo, count(*) n, count(*) filter (where f.util) u from public.ia_feedback f join public.ia_queries q on q.id = f.query_id group by q.tipo) z), '[]'::jsonb)
  );
$$;

-- App: búsqueda en la memoria (texto en español, ordenada por relevancia y votos).
create or replace function public.motor_memoria(p_texto text, p_k int default 4)
returns table(fuente text, ticker text, titulo text, contenido text, rango real)
language sql stable security definer set search_path = public as $$
  select k.fuente, k.ticker, k.titulo, k.contenido,
         ts_rank(to_tsvector('spanish', coalesce(k.titulo, '') || ' ' || k.contenido), websearch_to_tsquery('spanish', p_texto)) * (1 + greatest(k.votos, 0) * 0.1)
  from public.ia_knowledge k
  where to_tsvector('spanish', coalesce(k.titulo, '') || ' ' || k.contenido) @@ websearch_to_tsquery('spanish', p_texto)
  order by 5 desc limit least(p_k, 10);
$$;

-- App: 👍 de una respuesta. Si el usuario consiente y no es sobre su cartera, la memoria la aprende para todos.
create or replace function public.motor_valorar(p_query uuid, p_util boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare q record; ok boolean;
begin
  select * into q from public.ia_queries where id = p_query and user_id = auth.uid();
  if q is null then return false; end if;
  insert into public.ia_feedback (query_id, user_id, util) values (p_query, auth.uid(), p_util);
  select coalesce(consentido, false) into ok from public.ia_consent where user_id = auth.uid();
  if p_util and coalesce(ok, false) and not q.personal then
    insert into public.ia_knowledge (clave, fuente, ticker, titulo, contenido, votos)
    values ('qa:' || md5(lower(q.consulta)), 'qa', q.ticker, left(q.consulta, 120), 'Pregunta: ' || q.consulta || E'\nRespuesta útil: ' || q.respuesta, 1)
    on conflict (clave) do update set votos = ia_knowledge.votos + 1, contenido = excluded.contenido;
    return true;
  elsif not p_util then
    update public.ia_knowledge set votos = votos - 1 where clave = 'qa:' || md5(lower(q.consulta));
    delete from public.ia_knowledge where clave = 'qa:' || md5(lower(q.consulta)) and votos < -1;
  end if;
  return false;
end; $$;

revoke all on function public.motor_registrar(text, jsonb) from public;
revoke all on function public.motor_pendientes(text) from public;
revoke all on function public.motor_resultados(text, jsonb) from public;
revoke all on function public.motor_conocimiento(text, jsonb, text[]) from public;
grant execute on function public.motor_registrar(text, jsonb), public.motor_pendientes(text), public.motor_resultados(text, jsonb),
  public.motor_conocimiento(text, jsonb, text[]) to anon, authenticated;
revoke all on function public.motor_senal(text, numeric, text, text, jsonb) from public;
revoke all on function public.motor_similares(jsonb, int, text) from public;
revoke all on function public.motor_aprendizaje() from public;
revoke all on function public.motor_memoria(text, int) from public;
revoke all on function public.motor_valorar(uuid, boolean) from public;
grant execute on function public.motor_senal(text, numeric, text, text, jsonb), public.motor_similares(jsonb, int, text), public.motor_aprendizaje(),
  public.motor_memoria(text, int), public.motor_valorar(uuid, boolean), public.ia_trending(int) to authenticated;
revoke all on function public._motor_token_ok(text) from public;

-- ════════ PERFIL, INVERSORES, FUNDAMENTOS Y TOP 10 DEL MERCADO ════════
-- Perfil personalizable (lo editable por el usuario; rol y correo no).
alter table public.profiles add column if not exists bio text;
alter table public.profiles add column if not exists desde date;
alter table public.profiles add column if not exists ocultar_montos boolean not null default false;
alter table public.profiles add column if not exists aporte_clp numeric;
alter table public.profiles add column if not exists actualizado timestamptz;

-- Fotos de perfil: carpeta pública «avatars»; cada usuario solo escribe en su propia subcarpeta (su id).
insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
  on conflict (id) do update set public = true;
drop policy if exists avatars_leer on storage.objects;
create policy avatars_leer on storage.objects for select using (bucket_id = 'avatars');
drop policy if exists avatars_subir on storage.objects;
create policy avatars_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists avatars_cambiar on storage.objects;
create policy avatars_cambiar on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists avatars_borrar on storage.objects;
create policy avatars_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- Buscador de inversores con perfil público (foto, nombre, bio, desde cuándo invierte).
drop function if exists public.vh_buscar(text);
create or replace function public.vh_buscar(p_texto text)
returns table (usuario text, nombre text, avatar_url text, bio text, desde date, posiciones int)
language sql stable security definer set search_path = public as $$
  select p.usuario, p.nombre, p.avatar_url, p.bio, p.desde,
    (case when p.rol = 'admin' then (select jsonb_array_length(coalesce(s.data->'posiciones', '[]'::jsonb)) from public.vh_snapshot s where s.id = 1)
          else (select count(*) from public.holdings h where h.user_id = p.id and h.cantidad > 0) end)::int
  from public.profiles p
  where auth.uid() is not null and p.cartera_publica and p.usuario is not null
    and (btrim(coalesce(p_texto, '')) = '' or p.usuario ilike '%' || btrim(p_texto) || '%' or p.nombre ilike '%' || btrim(p_texto) || '%')
  order by (p.rol = 'admin') desc, p.usuario limit 30;
$$;
revoke all on function public.vh_buscar(text) from public;
grant execute on function public.vh_buscar(text) to authenticated;

-- Cartera pública: además del %, el perfil (sin montos).
create or replace function public.vh_cartera_publica(p_usuario text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p record; pos jsonb; tot numeric;
begin
  if auth.uid() is null then raise exception 'inicia sesión'; end if;
  select id, usuario, nombre, avatar_url, bio, desde, rol, cartera_publica into p from public.profiles where lower(usuario) = lower(btrim(p_usuario));
  if p.id is null or not p.cartera_publica then return null; end if;
  if p.rol = 'admin' then
    select jsonb_agg(jsonb_build_object('tk', x->>'tk', 'acc', (x->>'acc')::numeric, 'costo', (x->>'costo')::numeric))
      into pos from public.vh_snapshot s, jsonb_array_elements(s.data->'posiciones') x where s.id = 1;
  else
    select jsonb_agg(jsonb_build_object('tk', h.ticker, 'acc', h.cantidad, 'costo', h.precio_compra))
      into pos from public.holdings h where h.user_id = p.id and h.cantidad > 0;
  end if;
  select sum((x->>'acc')::numeric * (x->>'costo')::numeric) into tot from jsonb_array_elements(coalesce(pos, '[]'::jsonb)) x;
  return jsonb_build_object('usuario', p.usuario, 'nombre', p.nombre, 'avatar_url', p.avatar_url, 'bio', p.bio, 'desde', p.desde,
    'posiciones', coalesce((select jsonb_agg(jsonb_build_object('tk', x->>'tk', 'costo', (x->>'costo')::numeric,
        'q', case when coalesce(tot, 0) = 0 then 0 else (x->>'acc')::numeric / tot end))
      from jsonb_array_elements(coalesce(pos, '[]'::jsonb)) x), '[]'::jsonb));
end; $$;
revoke all on function public.vh_cartera_publica(text) from public;
grant execute on function public.vh_cartera_publica(text) to authenticated;

-- Fundamentos por activo (Finnhub, desde GitHub): perfil (logo, país, industria, capitalización), métricas,
-- recomendación de analistas y próximos resultados. Lectura para usuarios con sesión.
create table if not exists public.vh_fundamentos (
  ticker text primary key,
  perfil jsonb, metricas jsonb, analistas jsonb, resultados jsonb,
  actualizado timestamptz not null default now()
);
alter table public.vh_fundamentos enable row level security;
drop policy if exists vh_fund_leer on public.vh_fundamentos;
create policy vh_fund_leer on public.vh_fundamentos for select to authenticated using (true);
grant select on public.vh_fundamentos to authenticated;

create or replace function public.vh_fund_subir(p_token text, p_filas jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  insert into public.vh_fundamentos (ticker, perfil, metricas, analistas, resultados, actualizado)
  select upper(x->>'ticker'), x->'perfil', x->'metricas', x->'analistas', x->'resultados', now() from jsonb_array_elements(p_filas) x
  on conflict (ticker) do update set
    perfil = coalesce(excluded.perfil, vh_fundamentos.perfil), metricas = coalesce(excluded.metricas, vh_fundamentos.metricas),
    analistas = coalesce(excluded.analistas, vh_fundamentos.analistas),
    resultados = case when excluded.resultados is null then vh_fundamentos.resultados else excluded.resultados end, actualizado = now();
  get diagnostics n = row_count;
  return n;
end; $$;

-- Para GitHub: activos que sigue alguien (cartera, ☆ y operaciones de la app), sin decir quién; y lo ya guardado.
create or replace function public.vh_tickers_seguidos(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  return jsonb_build_object(
    'seguidos', coalesce((select jsonb_agg(distinct t) from (
        select upper(ticker) t from public.holdings where cantidad > 0
        union select upper(ticker) from public.watchlist
        union select upper(ticker) from public.vh_ops_app where not registrada
        union select upper(x->>'tk') from public.vh_snapshot s, jsonb_array_elements(s.data->'posiciones') x where s.id = 1
        -- Activos que alguien abrió o buscó en los últimos 30 días: así su análisis queda completo al día siguiente.
        union select upper(ticker) from public.ia_events where evento in ('analisis', 'busqueda') and ticker is not null and creado_en > now() - interval '30 days') z where t is not null), '[]'::jsonb),
    'guardados', coalesce((select jsonb_object_agg(ticker, jsonb_build_object('perfil', perfil is not null, 'metricas', metricas is not null, 'fecha', actualizado)) from public.vh_fundamentos), '{}'::jsonb));
end; $$;

-- Mayores subidas y bajadas del mercado de EE.UU. a 1 semana y 1 mes (las de hoy salen en vivo en la app).
create table if not exists public.vh_movers (id int primary key, data jsonb, actualizado timestamptz default now());
alter table public.vh_movers enable row level security;
drop policy if exists vh_movers_leer on public.vh_movers;
create policy vh_movers_leer on public.vh_movers for select to authenticated using (true);
grant select on public.vh_movers to authenticated;
create or replace function public.vh_movers_subir(p_token text, p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public._motor_token_ok(p_token) then raise exception 'token inválido'; end if;
  insert into public.vh_movers (id, data, actualizado) values (1, p_data, now())
    on conflict (id) do update set data = excluded.data, actualizado = now();
end; $$;
revoke all on function public.vh_fund_subir(text, jsonb) from public;
revoke all on function public.vh_tickers_seguidos(text) from public;
revoke all on function public.vh_movers_subir(text, jsonb) from public;
grant execute on function public.vh_fund_subir(text, jsonb), public.vh_tickers_seguidos(text), public.vh_movers_subir(text, jsonb) to anon, authenticated;

-- Verificación final.
select case when exists (select 1 from public.profiles where rol = 'admin')
            then 'listo: tu usuario es @' || (select usuario from public.profiles where rol = 'admin' limit 1)
            else 'listo: regístrate con victor.ahr.94@gmail.com y quedarás como admin (@voltrex) con la cartera visible en %' end as resultado;

-- ═════════════ IMPORTACIÓN DESDE EL BRÓKER (14-12-2026) ═════════════
-- Cada usuario sube en la app su historial de USD de Racional y sus FinTrans. Los archivos se leen en su equipo:
-- aquí solo se guardan los números (depósitos, dividendos netos, caja y qué archivos se leyeron). Fila propia (RLS).
create table if not exists public.vh_importacion (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  depositos   jsonb not null default '[]'::jsonb,
  dividendos  jsonb not null default '[]'::jsonb,
  caja        numeric,
  caja_fecha  date,
  archivos    jsonb not null default '[]'::jsonb,
  actualizado timestamptz not null default now()
);
alter table public.vh_importacion enable row level security;
drop policy if exists vh_imp_propia on public.vh_importacion;
create policy vh_imp_propia on public.vh_importacion
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
grant select, insert, update, delete on public.vh_importacion to authenticated;
