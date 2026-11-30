# Validación del paquete
- `python data/samples/generate.py`: completado; 24 jugadores, 30 torneos, 180 partidos, 415 sets, 720 rankings y 120 registros de estadísticas ficticios.
- `pytest -q`: 2 pruebas superadas (corte temporal y parsing de marcador/duración).
- `python ml/train.py --allow-synthetic`: completado (126 entrenamiento, 28 validación, 26 test); métricas sintéticas no se publican como evidencia deportiva.
- XML de Mondrian: parseo XML correcto; compatibilidad semántica y ejecución MDX no comprobadas.
- SQL y Docker Compose: escritos, pendientes de ejecución con PostgreSQL 16. CI incluida para verificar esquema, carga, cardinalidad e idempotencia básica. PDI, Mondrian y Power BI pendientes de validación local.
- API: documentación pública consultada, sin petición autenticada; no se descargaron registros reales. 
