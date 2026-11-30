# Padel Intelligence BI — cimientos v1.0.0
Proyecto académico de Tecnologías de Inteligencia de Negocio. Base de trabajo para Jorge, Carlos y Sergio, derivada del Hito 1. Este paquete **no es el producto final**: contiene contrato ejecutable, SQL inicial, fixture reproducible, baseline ML, borrador OLAP, guías e integración continua.

## Arranque rápido (Windows PowerShell / Docker Desktop)
Desde la carpeta del proyecto (descomprimida):
```powershell
Copy-Item .env.example .env
# editar .env si cambiáis puerto o contraseña; comandos de abajo usan valores por defecto
 docker compose up -d --wait
 Get-Content data/samples/seed.sql -Raw | docker compose exec -T db psql -v ON_ERROR_STOP=1 -U padel -d padel_dev
 Get-Content database/04_quality.sql -Raw | docker compose exec -T db psql -v ON_ERROR_STOP=1 -U padel -d padel_dev
 docker compose exec -T db psql -U padel -d padel_dev -c "SELECT count(*) FROM dm.v_match;"
```
Resultado esperado: 180 partidos elegibles, 360 participaciones de pareja, 720 de jugador. 24 jugadores, 30 ediciones, 415 sets, 720 snapshots jugador/fecha, 120 registros de estadísticas de pareja. Todo ficticio. El fixture es determinista y volver a cargarlo no debería duplicar hechos. SQL no ejecutado en el entorno de generación: el primer paso del equipo es ejecutar estas comprobaciones (también se incluyen en CI).

Linux/macOS: sustituir `Copy-Item` por `cp`; `Get-Content fichero -Raw |` por `cat fichero |`. Si no hay Docker, crear una base vacía PostgreSQL 16 y ejecutar 01_schema.sql, 02_load.sql, 03_views.sql, data/samples/seed.sql, 04_quality.sql en ese orden con psql `-v ON_ERROR_STOP=1`. Docker ejecuta los 3 scripts base solo en el primer inicio de un volumen vacío. No usar `docker compose down -v` salvo que queráis borrar la base de desarrollo completa.

## Jorge — ML sin esperar al DW
```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pytest -q
python ml/train.py --allow-synthetic
```
El baseline utiliza el CSV sintético incluido, por lo que funciona sin PostgreSQL ni API. Guarda métricas de humo en ml/artifacts/metrics.json. No publicar esas métricas como resultados reales. Para datos reales, usar base separada, exportar `ml.v_match_history` filtrando `is_synthetic=false` (ver comando abajo) y ejecutar `python ml/train.py --csv data/private/match_history.csv`. Este starter no persiste el estimador ni implementa interfaz Streamlit todavía.

## Carlos — fuente real (requiere token propio)
```powershell
$env:PADEL_API_TOKEN = 'TOKEN_PERSONAL'
python etl/probe_api.py me
python etl/probe_api.py tournaments
python etl/probe_api.py matches
Remove-Item Env:PADEL_API_TOKEN
```
Para evitar guardar token en historial, preferible configurar una variable de entorno segura o introducirla mediante `Read-Host` sin escribir el valor en el comando. El probe descarga una página para inspección, no el histórico completo. Usar Pentaho según `etl/README.md`. **No cargar datos reales en padel_dev.** Crear otra base (p. ej. padel_real) y ejecutar los tres SQL iniciales, sin seed. En desarrollo usar `padel_dev`; en PDI producción apuntar expresamente a `padel_real`. No publicar datos de proveedor en Git.

## Sergio — BI sin esperar al ETL
Conectar a `localhost:5432` con la configuración de `.env`; utilizar `dm.v_*` y `bi/kpis.sql`. Abrir `olap/schema.xml` en Mondrian/Schema Workbench y validar versión y driver. Seguir `bi/README.md`. No se incluye aún un PBIX ni un KTR funcional; se entregan interfaces, borradores y scripts que permiten implementarlos.

## Exportación real para ML (PowerShell; base real ya cargada)
```powershell
New-Item -ItemType Directory -Force data/private | Out-Null
# Usar docker exec con COPY a STDOUT; PowerShell 7 escribe UTF-8
 docker compose exec -T db psql -v ON_ERROR_STOP=1 -U padel -d padel_real -c "COPY (SELECT * FROM ml.v_match_history WHERE is_synthetic=false ORDER BY played_date,match_key) TO STDOUT WITH CSV HEADER" | Set-Content -Encoding utf8 data/private/match_history.csv
```
## Leer primero
- [Contrato de datos](docs/CONTRATO_DATOS.md): granos, claves, unidades, códigos y KPIs.
- [Arranque del equipo](docs/ARRANQUE_EQUIPO.md): reparto de los primeros dos días y tareas pendientes.
- [Guía ETL](etl/README.md): mapeo de API y jobs a crear.
- [Guía BI](bi/README.md): cubos, consultas y medidas.
- [Guía simulador](app/README.md).

## Validación efectuada
Generación determinista de fixture, tests Python y entrenamiento de prueba con fixture ejecutados. No se dispone de token, PostgreSQL, Docker, Spoon, Mondrian ni Power BI en el entorno de generación; no se han probado esas integraciones. CI incluida para comprobar PostgreSQL y Python en GitHub. Revisar licencia, requisitos docentes y volumen real antes de congelar el contrato. La cobertura real de API se desconoce hasta probar una cuenta.
