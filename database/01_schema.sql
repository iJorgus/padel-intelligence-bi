BEGIN;
CREATE SCHEMA staging_raw;
CREATE SCHEMA staging_clean;
CREATE SCHEMA dw;
CREATE SCHEMA dm;
CREATE SCHEMA ml;
CREATE SCHEMA audit;
CREATE TABLE audit.batch (
 batch_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 source_system text NOT NULL, started_at timestamptz NOT NULL DEFAULT now(),
 finished_at timestamptz, status text NOT NULL DEFAULT 'RUNNING' CHECK(status IN ('RUNNING','SUCCESS','FAILED')),
 rows_read bigint DEFAULT 0, rows_loaded bigint DEFAULT 0, rows_rejected bigint DEFAULT 0,
 message text
);
CREATE TABLE audit.reject (
 reject_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 batch_id bigint REFERENCES audit.batch, entity text NOT NULL, source_id text,
 reason text NOT NULL, payload jsonb, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE audit.watermark (
 source_system text NOT NULL, resource text NOT NULL, last_success_at timestamptz NOT NULL,
 PRIMARY KEY(source_system,resource)
);
CREATE TABLE staging_raw.response (
 response_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, batch_id bigint REFERENCES audit.batch,
 endpoint text NOT NULL, request_params jsonb NOT NULL DEFAULT '{}', fetched_at timestamptz NOT NULL DEFAULT now(),
 http_status integer NOT NULL CHECK(http_status BETWEEN 100 AND 599), payload jsonb, content_hash text
);
-- Los IDs del origen son texto, opacos y estables; source_system es parte de cada clave.
CREATE TABLE staging_clean.player (
 source_system text NOT NULL, player_id text NOT NULL, name text NOT NULL,
 category text NOT NULL CHECK(category IN ('MEN','WOMEN')), nationality text, birth_date date,
 playing_side text CHECK(playing_side IN ('DRIVE','BACKHAND','BOTH')), dominant_hand text CHECK(dominant_hand IN ('LEFT','RIGHT')),
 updated_at timestamptz, PRIMARY KEY(source_system,player_id)
);
CREATE TABLE staging_clean.tournament (
 source_system text NOT NULL, tournament_id text NOT NULL, name text NOT NULL,
 season smallint NOT NULL CHECK(season BETWEEN 2000 AND 2100), circuit text NOT NULL,
 level text NOT NULL, start_date date, end_date date, city text, country text, continent text, venue text,
 latitude numeric CHECK(latitude BETWEEN -90 AND 90), longitude numeric CHECK(longitude BETWEEN -180 AND 180),
 CHECK(end_date IS NULL OR start_date IS NULL OR end_date>=start_date), PRIMARY KEY(source_system,tournament_id)
);
CREATE TABLE staging_clean.match (
 source_system text NOT NULL, match_id text NOT NULL, tournament_id text NOT NULL,
 category text NOT NULL CHECK(category IN ('MEN','WOMEN')), draw text NOT NULL DEFAULT 'MAIN',
 round_code text NOT NULL, played_date date, scheduled_at timestamptz, status text NOT NULL CHECK(status IN ('SCHEDULED','LIVE','ENDED','FINISHED','RETIRED','WALKOVER','CANCELLED','UNKNOWN')),
 a1 text NOT NULL, a2 text NOT NULL, b1 text NOT NULL, b2 text NOT NULL,
 winner_side char(1) CHECK(winner_side IN ('A','B')), duration_seconds integer CHECK(duration_seconds>0),
 court_type text CHECK(court_type IN ('INDOOR','OUTDOOR')), court_speed text CHECK(court_speed IN ('FAST','SLOW','MEDIUM')),
 speed_source text, updated_at timestamptz,
 CHECK(a1<>a2 AND a1<>b1 AND a1<>b2 AND a2<>b1 AND a2<>b2 AND b1<>b2),
 CHECK(status NOT IN ('FINISHED','RETIRED') OR (played_date IS NOT NULL AND winner_side IS NOT NULL)),
 CHECK(court_speed IS NULL OR speed_source IS NOT NULL), PRIMARY KEY(source_system,match_id)
);
CREATE TABLE staging_clean.match_set (
 source_system text NOT NULL, match_id text NOT NULL, set_number smallint NOT NULL CHECK(set_number BETWEEN 1 AND 5),
 games_a smallint NOT NULL CHECK(games_a>=0), games_b smallint NOT NULL CHECK(games_b>=0),
 is_complete boolean NOT NULL, tiebreak_a smallint CHECK(tiebreak_a>=0), tiebreak_b smallint CHECK(tiebreak_b>=0),
 CHECK(NOT is_complete OR games_a<>games_b), PRIMARY KEY(source_system,match_id,set_number)
);
CREATE TABLE staging_clean.ranking (
 source_system text NOT NULL, player_id text NOT NULL, snapshot_date date NOT NULL,
 ranking_type text NOT NULL, position integer CHECK(position>0), points numeric CHECK(points>=0),
 PRIMARY KEY(source_system,player_id,snapshot_date,ranking_type)
);
CREATE TABLE staging_clean.pair_stats (
 source_system text NOT NULL, match_id text NOT NULL, side char(1) NOT NULL CHECK(side IN ('A','B')),
 aces integer CHECK(aces>=0), double_faults integer CHECK(double_faults>=0),
 winners integer CHECK(winners>=0), unforced_errors integer CHECK(unforced_errors>=0),
 serve_won integer CHECK(serve_won>=0), serve_total integer CHECK(serve_total>=serve_won AND serve_total>=0),
 break_converted integer CHECK(break_converted>=0), break_opportunities integer CHECK(break_opportunities>=break_converted AND break_opportunities>=0),
 PRIMARY KEY(source_system,match_id,side)
);
CREATE TABLE dw.dim_date (
 date_key date PRIMARY KEY, year smallint NOT NULL, quarter smallint NOT NULL, month smallint NOT NULL, day smallint NOT NULL, iso_week smallint NOT NULL
);
CREATE TABLE dw.dim_player (
 player_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system text NOT NULL, source_id text NOT NULL,
 name text NOT NULL, category text NOT NULL CHECK(category IN ('MEN','WOMEN')), nationality text, birth_date date,
 playing_side text, dominant_hand text, UNIQUE(source_system,source_id)
);
-- Historial SCD2 opcional por fecha de observación; no inventar vigencia retroactiva.
CREATE TABLE dw.player_history (
 version_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, player_key bigint NOT NULL REFERENCES dw.dim_player,
 valid_from timestamptz NOT NULL, valid_to timestamptz, playing_side text, dominant_hand text,
 CHECK(valid_to IS NULL OR valid_to>valid_from), UNIQUE(player_key,valid_from)
);
CREATE UNIQUE INDEX player_history_current ON dw.player_history(player_key) WHERE valid_to IS NULL;
CREATE TABLE dw.dim_pair (
 pair_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, player_low bigint NOT NULL REFERENCES dw.dim_player,
 player_high bigint NOT NULL REFERENCES dw.dim_player, CHECK(player_low<player_high), UNIQUE(player_low,player_high)
);
CREATE TABLE dw.dim_location (
 location_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, location_code text NOT NULL UNIQUE,
 city text, country text, continent text, venue text, latitude numeric, longitude numeric
);
CREATE TABLE dw.dim_tournament (
 tournament_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system text NOT NULL, source_id text NOT NULL,
 name text NOT NULL, season smallint NOT NULL, circuit text NOT NULL, level text NOT NULL,
 start_date date, end_date date, location_key bigint REFERENCES dw.dim_location, UNIQUE(source_system,source_id)
);
CREATE TABLE dw.dim_round (round_code text PRIMARY KEY, label text NOT NULL, sort_order integer NOT NULL);
INSERT INTO dw.dim_round VALUES ('R128','Ronda de 128',10),('R64','Ronda de 64',20),('R32','Ronda de 32',30),('R16','Octavos',40),('QF','Cuartos',50),('SF','Semifinal',60),('F','Final',70),('OTHER','Otra/desconocida',0);
CREATE TABLE dw.dim_context (
 context_key integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY, court_type text NOT NULL, court_speed text NOT NULL, UNIQUE(court_type,court_speed)
);
INSERT INTO dw.dim_context(court_type,court_speed) SELECT a,b FROM unnest(ARRAY['INDOOR','OUTDOOR','UNKNOWN']) a CROSS JOIN unnest(ARRAY['FAST','SLOW','MEDIUM','UNKNOWN']) b;
CREATE TABLE dw.fact_match (
 match_key bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_system text NOT NULL, source_id text NOT NULL,
 tournament_key bigint NOT NULL REFERENCES dw.dim_tournament, category text NOT NULL CHECK(category IN ('MEN','WOMEN')),
 draw text NOT NULL, round_code text NOT NULL REFERENCES dw.dim_round, played_date date REFERENCES dw.dim_date,
 scheduled_at timestamptz, status text NOT NULL CHECK(status IN ('SCHEDULED','LIVE','ENDED','FINISHED','RETIRED','WALKOVER','CANCELLED','UNKNOWN')),
 pair_a_key bigint NOT NULL REFERENCES dw.dim_pair, pair_b_key bigint NOT NULL REFERENCES dw.dim_pair,
 winner_side char(1) CHECK(winner_side IN ('A','B')), duration_seconds integer CHECK(duration_seconds>0),
 context_key integer NOT NULL REFERENCES dw.dim_context, speed_source text, source_updated_at timestamptz,
 CHECK(pair_a_key<>pair_b_key), CHECK(status NOT IN ('FINISHED','RETIRED') OR (played_date IS NOT NULL AND winner_side IS NOT NULL)), UNIQUE(source_system,source_id)
);
CREATE TABLE dw.fact_set (
 match_key bigint NOT NULL REFERENCES dw.fact_match, set_number smallint NOT NULL CHECK(set_number BETWEEN 1 AND 5),
 games_a smallint NOT NULL CHECK(games_a>=0), games_b smallint NOT NULL CHECK(games_b>=0), is_complete boolean NOT NULL,
 tiebreak_a smallint CHECK(tiebreak_a>=0), tiebreak_b smallint CHECK(tiebreak_b>=0),
 CHECK(NOT is_complete OR games_a<>games_b), PRIMARY KEY(match_key,set_number)
);
CREATE TABLE dw.fact_ranking (
 player_key bigint NOT NULL REFERENCES dw.dim_player, snapshot_date date NOT NULL REFERENCES dw.dim_date,
 ranking_type text NOT NULL, position integer CHECK(position>0), points numeric CHECK(points>=0),
 PRIMARY KEY(player_key,snapshot_date,ranking_type)
);
CREATE TABLE dw.fact_pair_stats (
 match_key bigint NOT NULL REFERENCES dw.fact_match, side char(1) NOT NULL CHECK(side IN ('A','B')),
 aces integer CHECK(aces>=0), double_faults integer CHECK(double_faults>=0), winners integer CHECK(winners>=0), unforced_errors integer CHECK(unforced_errors>=0),
 serve_won integer CHECK(serve_won>=0), serve_total integer CHECK(serve_total>=serve_won AND serve_total>=0),
 break_converted integer CHECK(break_converted>=0), break_opportunities integer CHECK(break_opportunities>=break_converted AND break_opportunities>=0), PRIMARY KEY(match_key,side)
);
CREATE TABLE dw.map_identifier (
 source_system text NOT NULL, entity_type text NOT NULL CHECK(entity_type IN ('PLAYER','TOURNAMENT','MATCH')),
 source_id text NOT NULL, dw_key bigint NOT NULL, PRIMARY KEY(source_system,entity_type,source_id)
);
CREATE INDEX fact_match_date ON dw.fact_match(played_date,category);
CREATE INDEX fact_match_tournament ON dw.fact_match(tournament_key);
CREATE TABLE ml.prediction (
 prediction_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, match_key bigint REFERENCES dw.fact_match,
 as_of timestamptz NOT NULL, model_version text NOT NULL, target text NOT NULL CHECK(target IN ('WIN_A','THIRD_SET')),
 probability double precision NOT NULL CHECK(probability BETWEEN 0 AND 1), input_features jsonb NOT NULL,
 is_synthetic boolean NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO dw.dim_date SELECT d::date,extract(year from d),extract(quarter from d),extract(month from d),extract(day from d),extract(week from d) FROM generate_series('2000-01-01'::timestamp,'2100-12-31'::timestamp,'1 day') d;
COMMIT;
