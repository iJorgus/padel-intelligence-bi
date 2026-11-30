CREATE VIEW dm.v_match AS
SELECT m.match_key,m.source_system,m.source_id AS match_id,m.played_date,m.scheduled_at,m.status,m.category,m.draw,m.round_code,r.label AS round_name,
 t.tournament_key,t.name AS tournament_name,t.season,t.level,t.circuit,l.city,l.country,l.continent,l.latitude,l.longitude,c.court_type,c.court_speed,
 m.pair_a_key,m.pair_b_key,pa.player_low AS a1,pa.player_high AS a2,pb.player_low AS b1,pb.player_high AS b2,m.winner_side,m.duration_seconds,
 s.sets_a,s.sets_b,s.games_a,s.games_b,s.complete_sets,
 CASE WHEN m.status='FINISHED' AND m.draw='MAIN' THEN 1 ELSE 0 END AS eligible,
 CASE WHEN m.status='FINISHED' AND m.draw='MAIN' THEN (s.complete_sets=3)::int END AS third_set,
 (m.source_system='synthetic') AS is_synthetic
FROM dw.fact_match m JOIN dw.dim_tournament t USING(tournament_key) LEFT JOIN dw.dim_location l USING(location_key)
 JOIN dw.dim_round r USING(round_code) JOIN dw.dim_context c USING(context_key) JOIN dw.dim_pair pa ON pa.pair_key=m.pair_a_key JOIN dw.dim_pair pb ON pb.pair_key=m.pair_b_key
 LEFT JOIN LATERAL (SELECT count(*) FILTER(WHERE is_complete AND games_a>games_b)::int sets_a,count(*) FILTER(WHERE is_complete AND games_b>games_a)::int sets_b,sum(games_a)::int games_a,sum(games_b)::int games_b,count(*) FILTER(WHERE is_complete)::int complete_sets FROM dw.fact_set s WHERE s.match_key=m.match_key) s ON true;
CREATE VIEW dm.v_pair_match AS
SELECT m.*,v.side,v.pair_key,v.opponent_key,v.sets_won,v.sets_lost,v.games_won,v.games_lost,
 CASE WHEN eligible=1 THEN (m.winner_side=v.side)::int END AS win,
 CASE WHEN eligible=1 THEN (m.winner_side<>v.side)::int END AS loss,
 st.aces,st.double_faults,st.winners,st.unforced_errors,st.serve_won,st.serve_total,st.break_converted,st.break_opportunities,
 (st.match_key IS NOT NULL)::int AS has_stats
FROM dm.v_match m CROSS JOIN LATERAL (VALUES('A',pair_a_key,pair_b_key,sets_a,sets_b,games_a,games_b),('B',pair_b_key,pair_a_key,sets_b,sets_a,games_b,games_a)) v(side,pair_key,opponent_key,sets_won,sets_lost,games_won,games_lost)
 LEFT JOIN dw.fact_pair_stats st ON st.match_key=m.match_key AND st.side=v.side;
CREATE VIEW dm.v_player_match AS
SELECT pm.match_key,pm.match_id,pm.played_date,pm.tournament_key,pm.tournament_name,pm.season,pm.category,pm.draw,pm.round_code,pm.round_name,pm.court_type,pm.country,pm.continent,pm.city,pm.circuit,pm.level,pm.status,pm.is_synthetic,
 pm.pair_key,pm.opponent_key,j.player_key,j.name AS player_name,j.nationality,pm.eligible,pm.win,pm.loss,pm.sets_won,pm.sets_lost,pm.games_won,pm.games_lost
FROM dm.v_pair_match pm JOIN dw.dim_pair p USING(pair_key) JOIN dw.dim_player j ON j.player_key IN (p.player_low,p.player_high);
-- NO se replican estadísticas técnicas de pareja a jugadores.
CREATE VIEW dm.v_pair_set AS
SELECT m.match_key,m.played_date,m.season,m.category,m.tournament_key,m.round_code,m.eligible,m.is_synthetic,s.set_number,s.is_complete,v.side,v.pair_key,v.games_won,v.games_lost,CASE WHEN s.is_complete THEN (v.games_won>v.games_lost)::int END AS set_won
FROM dm.v_match m JOIN dw.fact_set s USING(match_key) CROSS JOIN LATERAL (VALUES('A',m.pair_a_key,s.games_a,s.games_b),('B',m.pair_b_key,s.games_b,s.games_a)) v(side,pair_key,games_won,games_lost);
CREATE VIEW dm.v_ranking AS SELECT r.*,p.name AS player_name,p.category,p.nationality,(p.source_system='synthetic') AS is_synthetic FROM dw.fact_ranking r JOIN dw.dim_player p USING(player_key);
CREATE VIEW dm.v_player_kpi AS SELECT player_key,player_name,category,season,is_synthetic,sum(eligible) AS matches,sum(win) AS wins,sum(loss) AS losses,100.0*sum(win)/nullif(sum(eligible),0) AS win_rate_pct FROM dm.v_player_match WHERE eligible=1 GROUP BY player_key,player_name,category,season,is_synthetic;
CREATE VIEW dm.v_pair_kpi AS SELECT pair_key,category,season,is_synthetic,sum(eligible) AS matches,sum(win) AS wins,sum(loss) AS losses,100.0*sum(win)/nullif(sum(eligible),0) AS win_rate_pct, sum(has_stats) AS stats_coverage_count,100.0*sum(break_converted) FILTER(WHERE break_converted IS NOT NULL AND break_opportunities IS NOT NULL)/nullif(sum(break_opportunities) FILTER(WHERE break_converted IS NOT NULL AND break_opportunities IS NOT NULL),0) AS break_conversion_pct FROM dm.v_pair_match WHERE eligible=1 GROUP BY pair_key,category,season,is_synthetic;
CREATE VIEW dm.v_pair AS SELECT p.pair_key,p.player_low,p.player_high,a.name||' / '||b.name AS pair_name,a.category,(a.source_system='synthetic') AS is_synthetic FROM dw.dim_pair p JOIN dw.dim_player a ON a.player_key=p.player_low JOIN dw.dim_player b ON b.player_key=p.player_high;
-- Una fila por partido; A/B conserva el orden del origen, miembros ordenados por clave estable.
CREATE VIEW ml.v_match_history AS SELECT match_key,match_id,played_date,category,round_code,court_type,pair_a_key,pair_b_key,a1,a2,b1,b2,(winner_side='A')::int AS target_win_a,third_set AS target_third_set,is_synthetic FROM dm.v_match WHERE eligible=1;
