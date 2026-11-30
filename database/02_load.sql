-- Staging_clean contiene una instantánea completa por partido afectado (incl. sets y stats).
-- Ejecutar en una transacción con staging validada y un único escritor.
CREATE OR REPLACE PROCEDURE dw.load_clean() LANGUAGE plpgsql AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(728100);
 IF EXISTS (SELECT 1 FROM staging_clean.match m LEFT JOIN staging_clean.tournament t ON (t.source_system,t.tournament_id)=(m.source_system,m.tournament_id) WHERE t.tournament_id IS NULL)
 OR EXISTS (SELECT 1 FROM staging_clean.match m CROSS JOIN LATERAL unnest(ARRAY[m.a1,m.a2,m.b1,m.b2]) p(id) LEFT JOIN staging_clean.player j ON (j.source_system,j.player_id)=(m.source_system,p.id) WHERE j.player_id IS NULL OR j.category<>m.category)
 OR EXISTS (SELECT 1 FROM staging_clean.match m LEFT JOIN dw.dim_round r USING(round_code) WHERE r.round_code IS NULL)
 OR EXISTS (SELECT 1 FROM staging_clean.match_set s LEFT JOIN staging_clean.match m USING(source_system,match_id) WHERE m.match_id IS NULL)
 OR EXISTS (SELECT 1 FROM staging_clean.pair_stats s LEFT JOIN staging_clean.match m USING(source_system,match_id) WHERE m.match_id IS NULL)
 OR EXISTS (SELECT 1 FROM staging_clean.ranking r LEFT JOIN staging_clean.player p USING(source_system,player_id) WHERE p.player_id IS NULL)
 THEN RAISE EXCEPTION 'Staging contiene referencias, categorías o rondas inválidas'; END IF;
 IF EXISTS (SELECT 1 FROM staging_clean.match m LEFT JOIN LATERAL (SELECT count(*) FILTER(WHERE is_complete AND games_a>games_b) a,count(*) FILTER(WHERE is_complete AND games_b>games_a) b,count(*) FILTER(WHERE NOT is_complete) incomplete,count(*) n,min(set_number) lo,max(set_number) hi FROM staging_clean.match_set s WHERE (s.source_system,s.match_id)=(m.source_system,m.match_id)) s ON true WHERE m.status='FINISHED' AND m.draw='MAIN' AND (s.n NOT BETWEEN 2 AND 3 OR s.incomplete<>0 OR s.lo<>1 OR s.hi<>s.n OR NOT ((m.winner_side='A' AND s.a=2 AND s.b<=1) OR (m.winner_side='B' AND s.b=2 AND s.a<=1))))
 THEN RAISE EXCEPTION 'Resultado final no concuerda con sets (alcance al mejor de 3)'; END IF;
 INSERT INTO dw.dim_player(source_system,source_id,name,category,nationality,birth_date,playing_side,dominant_hand)
 SELECT source_system,player_id,name,category,nationality,birth_date,playing_side,dominant_hand FROM staging_clean.player
 ON CONFLICT(source_system,source_id) DO UPDATE SET name=excluded.name,category=excluded.category,nationality=excluded.nationality,birth_date=excluded.birth_date,playing_side=excluded.playing_side,dominant_hand=excluded.dominant_hand;
 -- SCD2 de observación: solo versiona atributos cuando se conocen cambios en una ejecución.
 UPDATE dw.player_history h SET valid_to=transaction_timestamp() FROM dw.dim_player p WHERE h.player_key=p.player_key AND h.valid_to IS NULL AND (h.playing_side,h.dominant_hand) IS DISTINCT FROM (p.playing_side,p.dominant_hand) AND h.valid_from<transaction_timestamp();
 INSERT INTO dw.player_history(player_key,valid_from,playing_side,dominant_hand)
 SELECT p.player_key,transaction_timestamp(),p.playing_side,p.dominant_hand FROM dw.dim_player p WHERE NOT EXISTS(SELECT 1 FROM dw.player_history h WHERE h.player_key=p.player_key AND h.valid_to IS NULL);
 INSERT INTO dw.dim_location(location_code,city,country,continent,venue,latitude,longitude)
 SELECT jsonb_build_array(source_system,tournament_id)::text,city,country,continent,venue,latitude,longitude FROM staging_clean.tournament
 ON CONFLICT(location_code) DO UPDATE SET city=excluded.city,country=excluded.country,continent=excluded.continent,venue=excluded.venue,latitude=excluded.latitude,longitude=excluded.longitude;
 INSERT INTO dw.dim_tournament(source_system,source_id,name,season,circuit,level,start_date,end_date,location_key)
 SELECT t.source_system,t.tournament_id,t.name,t.season,t.circuit,t.level,t.start_date,t.end_date,l.location_key FROM staging_clean.tournament t JOIN dw.dim_location l ON l.location_code=jsonb_build_array(t.source_system,t.tournament_id)::text
 ON CONFLICT(source_system,source_id) DO UPDATE SET name=excluded.name,season=excluded.season,circuit=excluded.circuit,level=excluded.level,start_date=excluded.start_date,end_date=excluded.end_date,location_key=excluded.location_key;
 INSERT INTO dw.dim_pair(player_low,player_high)
 SELECT DISTINCT least(p.player_key,q.player_key),greatest(p.player_key,q.player_key) FROM staging_clean.match m CROSS JOIN LATERAL (VALUES(m.a1,m.a2),(m.b1,m.b2)) v(id1,id2) JOIN dw.dim_player p ON (p.source_system,p.source_id)=(m.source_system,v.id1) JOIN dw.dim_player q ON (q.source_system,q.source_id)=(m.source_system,v.id2)
 ON CONFLICT(player_low,player_high) DO NOTHING;
 INSERT INTO dw.fact_match(source_system,source_id,tournament_key,category,draw,round_code,played_date,scheduled_at,status,pair_a_key,pair_b_key,winner_side,duration_seconds,context_key,speed_source,source_updated_at)
 SELECT m.source_system,m.match_id,t.tournament_key,m.category,m.draw,m.round_code,m.played_date,m.scheduled_at,m.status,pa.pair_key,pb.pair_key,m.winner_side,m.duration_seconds,c.context_key,m.speed_source,m.updated_at
 FROM staging_clean.match m JOIN dw.dim_tournament t ON (t.source_system,t.source_id)=(m.source_system,m.tournament_id)
 JOIN dw.dim_player a1 ON (a1.source_system,a1.source_id)=(m.source_system,m.a1) JOIN dw.dim_player a2 ON (a2.source_system,a2.source_id)=(m.source_system,m.a2)
 JOIN dw.dim_player b1 ON (b1.source_system,b1.source_id)=(m.source_system,m.b1) JOIN dw.dim_player b2 ON (b2.source_system,b2.source_id)=(m.source_system,m.b2)
 JOIN dw.dim_pair pa ON (pa.player_low,pa.player_high)=(least(a1.player_key,a2.player_key),greatest(a1.player_key,a2.player_key))
 JOIN dw.dim_pair pb ON (pb.player_low,pb.player_high)=(least(b1.player_key,b2.player_key),greatest(b1.player_key,b2.player_key))
 JOIN dw.dim_context c ON (c.court_type,c.court_speed)=(coalesce(m.court_type,'UNKNOWN'),coalesce(m.court_speed,'UNKNOWN'))
 ON CONFLICT(source_system,source_id) DO UPDATE SET tournament_key=excluded.tournament_key,category=excluded.category,draw=excluded.draw,round_code=excluded.round_code,played_date=excluded.played_date,scheduled_at=excluded.scheduled_at,status=excluded.status,pair_a_key=excluded.pair_a_key,pair_b_key=excluded.pair_b_key,winner_side=excluded.winner_side,duration_seconds=excluded.duration_seconds,context_key=excluded.context_key,speed_source=excluded.speed_source,source_updated_at=excluded.source_updated_at;
 -- Reemplazo por partido, no borrado global. Staging debe contener todos sus hijos vigentes.
 DELETE FROM dw.fact_set s USING dw.fact_match m,staging_clean.match c WHERE s.match_key=m.match_key AND (m.source_system,m.source_id)=(c.source_system,c.match_id);
 INSERT INTO dw.fact_set SELECT m.match_key,s.set_number,s.games_a,s.games_b,s.is_complete,s.tiebreak_a,s.tiebreak_b FROM staging_clean.match_set s JOIN dw.fact_match m ON (m.source_system,m.source_id)=(s.source_system,s.match_id);
 DELETE FROM dw.fact_pair_stats s USING dw.fact_match m,staging_clean.match c WHERE s.match_key=m.match_key AND (m.source_system,m.source_id)=(c.source_system,c.match_id);
 INSERT INTO dw.fact_pair_stats SELECT m.match_key,s.side,s.aces,s.double_faults,s.winners,s.unforced_errors,s.serve_won,s.serve_total,s.break_converted,s.break_opportunities FROM staging_clean.pair_stats s JOIN dw.fact_match m ON (m.source_system,m.source_id)=(s.source_system,s.match_id);
 INSERT INTO dw.fact_ranking SELECT p.player_key,r.snapshot_date,r.ranking_type,r.position,r.points FROM staging_clean.ranking r JOIN dw.dim_player p ON (p.source_system,p.source_id)=(r.source_system,r.player_id)
 ON CONFLICT(player_key,snapshot_date,ranking_type) DO UPDATE SET position=excluded.position,points=excluded.points;
 INSERT INTO dw.map_identifier SELECT source_system,'PLAYER',source_id,player_key FROM dw.dim_player UNION ALL SELECT source_system,'TOURNAMENT',source_id,tournament_key FROM dw.dim_tournament UNION ALL SELECT source_system,'MATCH',source_id,match_key FROM dw.fact_match ON CONFLICT(source_system,entity_type,source_id) DO UPDATE SET dw_key=excluded.dw_key;
END $$;
