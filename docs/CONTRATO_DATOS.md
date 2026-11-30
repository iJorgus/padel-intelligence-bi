# Contrato de datos · Padel Intelligence BI
**Versión 1.0.0 (propuesta congelable)** · 30/11/2026 · Carlos: productor; Sergio y Jorge: consumidores. El DDL de `database/01_schema.sql` y las vistas `03_views.sql` son la especificación ejecutable. Cambios incompatibles requieren acuerdo de los tres y migración versionada; no renombrar columnas unilateralmente.

## 1. Alcance y arquitectura
Premier Padel, cuadro principal, dobles masculino/femenino separados, desde 2023 hasta última fecha disponible. Partidos al mejor de tres sets. Extensiones dependen de cobertura y autorización. No se presupone que la API original use una base relacional. No se usarán predicciones, Elo ni agregados del proveedor para sustituir los modelos propios.

`Padel API / fuentes complementarias → staging_raw → staging_clean → dw → dm / ml → OLAP, informes, Power BI y Streamlit`. Pentaho PDI será la herramienta principal para extracción y transformación; SQL centraliza la carga consistente; Python se reserva a pruebas de referencia y ML. PostgreSQL 16, Docker Compose, Git. Mondrian y Power BI sujetos a exigencias del docente y disponibilidad del entorno.

## 2. Interfaces y garantías
| Productor | Interfaz | Consumidor | Grano |
|---|---|---|---|
| Carlos | `staging_raw.response` | ETL | Una respuesta HTTP |
| Carlos | `staging_clean.player` | Carga SQL | Origen + jugador |
| Carlos | `staging_clean.tournament` | Carga SQL | Origen + edición torneo |
| Carlos | `staging_clean.match` | Carga SQL | Origen + partido |
| Carlos | `staging_clean.match_set` | Carga SQL | Origen + partido + set |
| Carlos | `staging_clean.ranking` | Carga SQL | Origen + jugador + fecha + tipo |
| Carlos | `staging_clean.pair_stats` | Carga SQL | Origen + partido + lado A/B |
| Carlos/Sergio | `dw.load_clean()` | BI/ML | Carga transaccional |
| Sergio | `dm.v_match` | BI | Una fila por partido |
| Sergio | `dm.v_pair_match` | BI/OLAP | Dos filas por partido |
| Sergio | `dm.v_player_match` | BI/OLAP | Cuatro filas por partido |
| Sergio | `dm.v_pair_set` | BI | Dos filas por set |
| Sergio | `dm.v_ranking` | BI/ML | Una fila por jugador/fecha/tipo |
| Sergio | `dm.v_pair`, `v_player_kpi`, `v_pair_kpi` | BI | Catálogo / agregados por temporada |
| Sergio/Jorge | `ml.v_match_history` | ML | Una fila por partido elegible |
| Jorge | `ml.prediction` | BI/app | Una inferencia por modelo/objetivo/instante |

## 3. Tipos, códigos y unidades
- IDs externos: TEXT opaco, sin truncar ni usar nombres. Origen `padelapi`, fixture `synthetic`. Claves DW BIGINT generadas por PostgreSQL; no se presupone igualdad con IDs externos. Pareja no ordenada: menor y mayor `player_key`. A/B siempre conserva `team_1`/`team_2`; no ordenar los equipos por ganador. No confundir A/B con drive/revés.
- Categoría: `MEN`, `WOMEN`. Cuadro: `MAIN` (ampliaciones `QUALY`, `GROUP`, `PLACEMENT` fuera del MVP). Circuito `PREMIER_PADEL`; nivel `MAJOR`, `P1`, `P2`, `FINALS`. Rondas `R128`, `R64`, `R32`, `R16`, `QF`, `SF`, `F`, `OTHER`. Ronda no conocida no se deduce del marcador.
- Estados: `SCHEDULED`, `LIVE`, `ENDED` (sin confirmar), `FINISHED`, `RETIRED`, `WALKOVER`, `CANCELLED`, `UNKNOWN`. Bye o equipos incompletos no entran al hecho de dobles: conservar en raw/rechazo con motivo. Los retirados y walkovers se almacenan si identificables pero se excluyen del KPI competitivo principal y de ML. `eligible=1` solo para FINISHED/MAIN con marcador validado; una definición distinta debe recibir otro nombre.
- Fechas `DATE` son fechas locales del torneo, timestamps `TIMESTAMPTZ` con offset (comparar en UTC). No deducir fecha real a partir de una estimación de programación. Duración en segundos. Coordenadas WGS84 (grados), distancias en km. Probabilidades 0–1, KPIs con sufijo `_pct` 0–100. NULL significa ausente/no disponible; cero es un dato observado. `UNKNOWN` se utiliza en la dimensión de contexto. Nunca inferir velocidad a partir de Indoor/Outdoor.
- Nombres de columnas en inglés snake_case; documentación y etiquetas de usuario en español. Fuente y lote deben ser trazables; no copiar tokens a raw, logs ni Git.

## 4. Especificación de staging limpia
Campos obligatorios: los marcados NOT NULL en DDL; las claves primarias son obligatorias. Todo lo demás nullable salvo restricciones condicionales. Una entidad aparece como máximo una vez por clave. Un lote para un partido contiene todos sus hijos vigentes (sets y estadísticas), no una respuesta parcial. Si no se sabe si un hijo existe, no reemplazar el partido completo hasta reconciliarlo.

| Tabla | Campos (además de source_system) |
|---|---|
| player | player_id, name, category, nationality, birth_date, playing_side, dominant_hand, updated_at |
| tournament | tournament_id, name, season, circuit, level, start_date, end_date, city, country, continent, venue, latitude, longitude |
| match | match_id, tournament_id, category, draw, round_code, played_date, scheduled_at, status, a1,a2,b1,b2, winner_side, duration_seconds, court_type, court_speed, speed_source, updated_at |
| match_set | match_id, set_number (desde 1), games_a, games_b, is_complete, tiebreak_a, tiebreak_b |
| ranking | player_id, snapshot_date, ranking_type (MVP OFFICIAL), position, points |
| pair_stats | match_id, side, aces, double_faults, winners, unforced_errors, serve_won, serve_total, break_converted, break_opportunities |

`playing_side`: DRIVE/BACKHAND/BOTH o NULL; `dominant_hand`: LEFT/RIGHT o NULL. `court_type`: INDOOR/OUTDOOR o NULL; `court_speed`: FAST/MEDIUM/SLOW o NULL, siempre con evidencia y speed_source. Nacionalidad y país: ISO 3166-1 alfa-3 cuando pueda normalizarse (si no, NULL y conservar original en raw). `ranking_type`: OFFICIAL inicialmente; otros tipos requieren catálogo y métrica independiente. No almacenar porcentaje como numerador o denominador. Si la fuente solo da un porcentaje y no su base, conservar en raw, no inventar conteos.

## 5. Modelo dimensional y decisiones
- `dim_date` (año/trimestre/mes/día), `dim_player`, `dim_pair`, `dim_tournament`, `dim_location` (continente/país/ciudad/sede), `dim_round`, `dim_context` (junk: combinación tipo/velocidad). Categoría/circuito/nivel son atributos de hechos o dimensiones, no tablas innecesarias. ID externo de partido es un identificador degenerado.
- `fact_match` contiene resultado único; `fact_set` contiene marcador A/B por set; `fact_pair_stats` estadísticas técnicas por lado; `fact_ranking` instantánea temporal. `v_pair_match` y `v_player_match` materializan lógicamente las participaciones; se evita duplicar físicamente hechos y tener que sincronizarlos. `v_pair_set` deriva el grano pareja/set. No unir hechos entre sí sin agregar previamente a la granularidad común.
- `map_identifier` mapea por sistema, entidad e ID. La versión inicial no resuelve fusiones entre múltiples proveedores; añadir alias explícitos y reconciliación antes de combinar jugadores de diferentes fuentes. `dim_player` identidad estable SCD1; `player_history` conserva versiones SCD2 de lado/mano desde el momento observado, no reconstruye cambios anteriores. Para hechos históricos no se usa el lado actual como característica predictiva. Las políticas SCD0/SCD3 se documentarán si hay necesidad real; no inventar casos para cubrir una rúbrica.
- Coordenadas se guardan por edición/sede en dim_location (código derivado de edición); no inferir viaje real a partir de ello. Para meteorología diaria, crear hecho adicional por partido/fecha y conservar fuente, localización y unidad; no introducir datos postpartido como predictores.

## 6. Catálogo de KPIs y agregación
| KPI | Vista/grano | Definición |
|---|---|---|
| Partidos únicos | v_match | SUM(eligible) |
| Participaciones jugador | v_player_match | SUM(eligible) |
| Participaciones pareja | v_pair_match | SUM(eligible) |
| Victorias / derrotas | v_player_match o v_pair_match | SUM(win) / SUM(loss), nunca sumar ambas vistas |
| Win Rate | mismas | SUM(win)/NULLIF(SUM(eligible),0) |
| Ratio de sets | mismas | SUM(sets_won)/NULLIF(SUM(sets_lost),0), filtrando eligible |
| Títulos | v_pair_match o v_player_match | SUM(win) WHERE round_code=F y eligible=1 |
| % terceros sets | v_match | SUM(third_set)/NULLIF(SUM(eligible),0) |
| Conversión break | v_pair_match | SUM(convertidos)/SUM(oportunidades) con ambos disponibles y eligible |
| Cobertura stats | v_pair_match | pares con registro stats / participaciones elegibles; para cada atributo medir cobertura propia |
| Ranking | v_ranking | última instantánea disponible por jugador/tipo, no sumar posiciones |
| Winners/error | v_pair_match | ratio con ambos disponibles, no individual; no dividir por 0 |
| Sinergia | ML futuro | promedio(real−esperado) con predicciones anteriores al partido y suficiente n |

## 7. Contrato ML
`ml.v_match_history` expone match_key, match_id, played_date, category, round_code, court_type, pair_a_key, pair_b_key, a1,a2,b1,b2, target_win_a, target_third_set,is_synthetic. Las columnas a1..b2 son claves internas de jugadores. CSV de fixture usa IDs ficticios equivalentes a efectos de algoritmo. Las etiquetas solo sirven como objetivos o para actualizar histórico después del corte. Entrenar por fecha, sin partir partidos de un mismo día entre splits. Para cada fecha se calculan variables usando únicamente días previos; no utilizar perfil actual, resultado ni estadística final del encuentro. Si se usa ranking histórico, fecha estrictamente anterior al partido a menos que se acredite su hora de publicación. Para contexto usar únicamente información conocida antes del partido; si no se acredita, excluir la variable del modelo final. Separar categorías en análisis y evaluar por separado; baseline inicial combina registros de ambas categorías sin compartir IDs de jugadores, para comprobar el pipeline.

Variables iniciales: diferencias de Elo medio, forma últimos 10, experiencia individual, experiencia conjunta, valor absoluto de diferencia Elo, flags de contexto. `ml/features.py` es implementación inicial. `train.py` incluye baseline y logística para dos objetivos, no optimiza hiperparámetros ni persiste modelos todavía. Datos reales y sintéticos nunca se mezclan; resultados del fixture no son evidencia científica. Congelar el conjunto test hasta elegir el modelo con validación. Validar simetría A/B (p(A,B)≈1−p(B,A)) antes del simulador final; nuevas parejas requieren evaluación y cautela.

## 8. Calidad y aceptación
Un lote se considera publicado cuando: sin referencias inválidas; cuatro jugadores distintos y dos parejas; dos/tres sets completos coherentes con ganador en partidos elegibles; no duplicados; cardinalidad 1:2:4; una victoria de pareja y dos de jugador por partido elegible; reejecución conserva resultados y claves; fuente sintética aislada; registro de ejecuciones/rechazos. Los scripts de calidad son mínimos, ampliar con cobertura y reglas de puntuación específicas. No actualizar watermark hasta éxito del lote. No sustituir registros reales por valores ocultos o respuestas incompletas.

## 9. Control de cambios
El contrato se acepta en la primera reunión (commit tag `contract-v1.0.0`). Cambios aditivos nullable son menores, cambios de tipo/semántica/nombre son mayores. Pull request con DDL/migración, vistas, fixtures, tests y actualización de este documento. Mantener ramas pequeñas. Todo componente debe probarse con la misma versión del fixture y luego con datos reales autorizados.
