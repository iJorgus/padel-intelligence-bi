# Carlos — guía de implementación PDI
No se incluyen .ktr/.kjb ficticios: crear en Spoon con la versión docente y probarlos. El contrato de salida y carga SQL ya están escritos. La API exacta se ha contrastado con su documentación pública, no con respuestas autenticadas.

## Mapeo inicial documentado (confirmar con muestras)
Base https://padelapi.org/api, Authorization Bearer, páginas 1..n con `per_page` hasta 50, seguir metadatos/next y validar filtros; consulta `/me` para plan/cuota. Usar `/seasons`, `/tournaments`, `/players`, `/tournaments/{id}/matches`, `/rankings`, `/matches/{id}/stats` según plan. La lista por torneo da el ID de contexto aunque el objeto torneo no esté embebido en REST.

| Origen | Destino |
|---|---|
| player.id/name/category/nationality/birthdate/side/hand/updated_at | player_id/name/category/nationality/birth_date/playing_side/dominant_hand/updated_at |
| tournament.id/name/level/start_date/end_date/location/country/venue.name | tournament_id/name/level/start_date/end_date/city/country/venue (verificar que location sea ciudad) |
| contexto de temporada / torneo | season/circuit/tournament_id |
| match.id/category/draw/round/played_at/scheduled_at/status | match_id/category/draw/round_code/played_date/scheduled_at/status |
| players.team_1[].id y players.team_2[].id | a1,a2 y b1,b2, respectivamente |
| winner team_1/team_2 | A/B; si hidden_free_plan, no cargar FINISHED |
| score [{team_1,team_2}, ...] | match_set; strings de juegos y posible tie-break entre paréntesis |
| duration HH:MM | duration_seconds (HH×3600+MM×60) |
| tournament.court_type | court_type si es aplicable al partido, NULL en duda |
| ranking.id/date/type/ranking/points | player_id/snapshot_date/ranking_type/position/points |
| stats | pair_stats únicamente con valores y denominadores verificados |

Ronda 1=F,2=SF,4=QF,8=R16,16=R32,32=R64,64=R128. Estado ended no está confirmado; mapear ENDED. bye sin cuatro jugadores: raw/rechazo. `hidden_free_plan`: dato oculto, no es nulo ordinario ni cero. El parser Python de referencia cubre marcador y duración, no toda la normalización. Documentación: https://padelapi.org/docs ; https://padelapi.org/docs/guides/data-synchronization ; https://padelapi.org/docs/api-reference/match/show-match ; https://padelapi.org/docs/api-reference/ranking/list-rankings .

## Jobs a crear
1. `JOB_00_MASTER.kjb`: obtener batch_id → extraer → transformar → validar → carga → calidad → actualizar watermark → cerrar lote; rama de error y log. Configurar parámetros API_TOKEN, DB_HOST, DB_PORT, DB_NAME, DB_USER, DB_PASSWORD, DATE_FROM, DATE_TO y SOURCE_SYSTEM.
2. `EXT_*.ktr`: Generate Rows / Get Variables → REST Client (Bearer) → JSON Input (data y meta) → guardar raw (endpoint, params, timestamp, HTTP status, payload) → controlar página siguiente. Respetar Retry-After, no reintentar 401/402, reintentos limitados 5xx. Guardar errores sin credenciales.
3. `TRF_*.ktr`: JSON Input → Select Values → normalización → Filter Rows → validaciones → Insert/Update staging_clean; separar error a audit.reject. Match y sets como una unidad lógica. Para 1ª carga priorizar partidos/jugadores/torneos; rankings y stats después si la cuota lo permite.
4. `LOAD_DW.ktr`: publicar staging validada con `CALL dw.load_clean();` (SQL Script/Execute SQL). Un solo escritor. Las tablas de staging son acumulativas o instantánea autocontenida; si se recortan por lote, incluir todas las referencias necesarias. No dejar datos parciales de un partido: actualizar sus hijos en conjunto. Verificar resultado antes de marcar batch SUCCESS.
5. `QA.ktr`: ejecutar controles de `database/04_quality.sql`, ampliar logs y métricas de completitud, comparar conteos por temporada y fuente. Repetir la misma carga para verificar idempotencia. Controlar correcciones, fusiones y borrados de origen explícitamente; el SQL inicial no elimina entidades ausentes globalmente.

## Política incremental
Consultar updated_after solo en endpoints compatibles y con pequeño solapamiento. Capturar inicio de lote; persistir watermark únicamente tras carga + QA correcta. Reconsultar torneos recientes para correcciones. Para rankings guardar instantánea con la fecha publicada. Para respuestas ocultas o plan insuficiente, registrar cobertura y no sobrescribir históricos conocidos. Probar 429, 401, 402, caída de red y fallo de carga. Revisar licencia antes de compartir payloads. PDI y los scripts de probe no son alternativas: el probe es para descubrir y validar la fuente.
