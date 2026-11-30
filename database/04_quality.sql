-- Fallar explícitamente si hay violaciones de cardinalidad o reconciliación.
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM dm.v_match m LEFT JOIN LATERAL (SELECT count(*) n,sum(win) w FROM dm.v_pair_match p WHERE p.match_key=m.match_key) p ON true LEFT JOIN LATERAL (SELECT count(*) n,sum(win) w,count(DISTINCT player_key) u FROM dm.v_player_match j WHERE j.match_key=m.match_key) j ON true WHERE p.n<>2 OR j.n<>4 OR j.u<>4 OR (m.eligible=1 AND (p.w<>1 OR j.w<>2))) THEN RAISE EXCEPTION 'Cardinalidad/victorias incorrectas'; END IF;
 IF EXISTS(SELECT 1 FROM dm.v_match WHERE eligible=1 AND (complete_sets NOT BETWEEN 2 AND 3 OR (winner_side='A' AND sets_a<>2) OR (winner_side='B' AND sets_b<>2))) THEN RAISE EXCEPTION 'Marcador incompatible'; END IF;
 IF EXISTS(SELECT 1 FROM dw.map_identifier x LEFT JOIN dw.dim_player p ON x.entity_type='PLAYER' AND x.dw_key=p.player_key LEFT JOIN dw.dim_tournament t ON x.entity_type='TOURNAMENT' AND x.dw_key=t.tournament_key LEFT JOIN dw.fact_match m ON x.entity_type='MATCH' AND x.dw_key=m.match_key WHERE coalesce(p.source_id,t.source_id,m.source_id) IS DISTINCT FROM x.source_id OR coalesce(p.source_system,t.source_system,m.source_system) IS DISTINCT FROM x.source_system) THEN RAISE EXCEPTION 'Mapa inconsistente'; END IF;
END $$;
SELECT source_system,count(*) AS matches,sum(eligible) AS eligible FROM dm.v_match GROUP BY source_system;
