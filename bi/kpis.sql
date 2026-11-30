-- DEMO: usar is_synthetic=true solo en padel_dev; false en datos reales.
SELECT season,category,count(*) AS matches,sum(third_set) AS three_set_matches,100.0*sum(third_set)/nullif(count(*),0) AS third_set_pct FROM dm.v_match WHERE eligible=1 AND is_synthetic=true GROUP BY season,category ORDER BY season,category;
SELECT * FROM dm.v_player_kpi WHERE is_synthetic=true ORDER BY wins DESC;
SELECT p.pair_name,k.* FROM dm.v_pair_kpi k JOIN dm.v_pair p USING(pair_key) WHERE k.is_synthetic=true ORDER BY wins DESC;
-- Ranking: seleccionar una fecha concreta, no sumar posiciones ni puntos de semanas distintas.
SELECT * FROM dm.v_ranking WHERE ranking_type='OFFICIAL' AND snapshot_date=(SELECT max(snapshot_date) FROM dm.v_ranking WHERE is_synthetic=true) AND is_synthetic=true ORDER BY category,position;
