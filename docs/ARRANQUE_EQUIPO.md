# Día 1 y Día 2 — arranque paralelo
Todos: aceptar contrato v1, crear repositorio privado a partir de este ZIP, usar ramas feature/etl, feature/bi, feature/ml; revisar PRs sobre el contrato. Confirmar fecha de entrega, software obligatorio y plan de API. Reunión 30 min; el fixture permite empezar inmediatamente.

| Persona | Primer bloque (2 h) | Segundo bloque (2 h) | Resultado del día 2 |
|---|---|---|---|
| Carlos | Arrancar PostgreSQL, ejecutar QA, probar token /me y muestras de torneos/partidos | Crear primer REST Client y raw; mapear JSON a staging | Primer torneo real en base separada y PDI inicial |
| Sergio | Abrir las vistas de consumo, validar 1:2:4, revisar DDL y KPIs | Configurar conexión OLAP/Power BI y crear primer visual | Cubo inicial comprobado y dashboard de circuito básico |
| Jorge | Ejecutar pytest y baseline sintético, comprobar corte temporal | Diseñar más variables y evaluar simetría, preparar contrato de predicción | Baseline y dataset reproducible; export real preparado |

## Propiedad de archivos
Carlos: `etl/`, `audit` y staging, scripts de carga y despliegue. Sergio: `database/03_views.sql`, `olap/`, `bi/`, informes. Jorge: `ml/`, `app/`, tests predictivos. `01_schema.sql`, `02_load.sql` y contrato: cambios revisados entre productor y consumidores. Cada uno mantiene documentación y pruebas de su componente. Nunca modificar el entorno de otro sin acuerdo.

## Hitos y gates
Día 1: fixture arrancado y contrato acordado. Día 3: una carga real vertical (sin mezclar bases). Día 5: histórico suficiente y métricas reconciliadas. Día 8: MVP con ETL, OLAP, informes, dashboards y modelo evaluado; si API/OLAP bloquean, recortar extras. Día 12: simulador, optimizador y contexto si viable. Días 13–15: pruebas cruzadas, instalación limpia, documentación y defensa. Los plazos son objetivos, no garantías.

## Tareas que quedan por hacer
Carlos: implementar PDI completo, probar API autenticada, ampliar auditoría, casos de corrección, seguridad, fuentes externas. Sergio: verificar Mondrian con JDBC PostgreSQL y el motor de clase, añadir cubos y MDX, crear informes y dashboards reales. Jorge: evaluar modelos con datos reales, separar validación/test, optimizar modelos, persistir artefactos, simulador y optimizador, evaluar nuevas parejas. Los tres: ejecutar CI, documentar evidencia y revisar alcance de rúbrica.
