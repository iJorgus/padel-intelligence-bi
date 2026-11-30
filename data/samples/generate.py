"""Deterministic synthetic fixture. Never use as real evidence."""
import csv, random, datetime as dt
from pathlib import Path
R=Path(__file__).parent
rng=random.Random(44)
def sql(v):
    if v is None:return 'NULL'
    if isinstance(v,bool):return 'TRUE' if v else 'FALSE'
    if isinstance(v,(int,float)):return str(v)
    return "'"+str(v).replace("'","''")+"'"
def insert(table,cols,rows):
    return 'INSERT INTO staging_clean.'+table+' ('+','.join(cols)+') VALUES\n'+',\n'.join('('+','.join(map(sql,r))+')' for r in rows)+';\n'
players=[]; tournaments=[]; matches=[]; sets=[]; rankings=[]; stats=[]; histories=[]
for cat in ['MEN','WOMEN']:
    for i in range(12):
        players.append(('synthetic',cat[0]+str(i),f'Ficticio {cat} {i+1:02}',cat,'ESP',None,'DRIVE' if i%2==0 else 'BACKHAND','RIGHT'))
for t in range(30):
    day=dt.date(2023,1,2)+dt.timedelta(days=t*35)
    tid=f'T{t:03}'; typ='INDOOR' if t%2 else 'OUTDOOR'
    tournaments.append(('synthetic',tid,'Torneo ficticio '+str(t+1),day.year,'PREMIER_PADEL',['P1','P2','MAJOR'][t%3],day,day+dt.timedelta(days=6),'Ciudad ficticia '+str(t%4),'ESP','Europe',None,None))
    for cat in ['MEN','WOMEN']:
        pool=list(range(12))
        for i in pool:rankings.append(('synthetic',cat[0]+str(i),day-dt.timedelta(days=1),'OFFICIAL',i+1,1000-i*65))
        # Four pairs, real bracket structure for a small synthetic tournament.
        drives=rng.sample(pool[::2],4); backs=rng.sample(pool[1::2],4)
        pairs=list(zip(drives,backs))
        winners=[]
        def make_match(a,b,offset,round_code,num):
            mid=f'{tid}_{cat[0]}_{num}'; date=day+dt.timedelta(days=offset)
            ids=[cat[0]+str(x) for x in (*a,*b)]
            win_a=rng.random()<1/(1+10**((sum(a)-sum(b))/18))
            ws='A' if win_a else 'B'; three=rng.random()<.35
            scores=[(6,3),(4,6),(6,4)] if three else [(6,4),(6,2)]
            if not win_a:scores=[(y,x) for x,y in scores]
            matches.append(('synthetic',mid,tid,cat,'MAIN',round_code,date,'FINISHED',*ids,ws,5400 if three else 3600,typ))
            for k,(x,y) in enumerate(scores,1):sets.append(('synthetic',mid,k,x,y,True))
            if t%3==0:
                for side in ['A','B']:stats.append(('synthetic',mid,side,1,2,None,None,30,50,3,7))
            histories.append([mid,date.isoformat(),cat,round_code,typ,*ids,int(win_a),int(three),True])
            return a if win_a else b
        winners.append(make_match(pairs[0],pairs[1],1,'SF',1)); winners.append(make_match(pairs[2],pairs[3],1,'SF',2));make_match(*winners,2,'F',3)
chunks=[('player','source_system player_id name category nationality birth_date playing_side dominant_hand',players),('tournament','source_system tournament_id name season circuit level start_date end_date city country continent latitude longitude',tournaments),('match','source_system match_id tournament_id category draw round_code played_date status a1 a2 b1 b2 winner_side duration_seconds court_type',matches),('match_set','source_system match_id set_number games_a games_b is_complete',sets),('ranking','source_system player_id snapshot_date ranking_type position points',rankings),('pair_stats','source_system match_id side aces double_faults winners unforced_errors serve_won serve_total break_converted break_opportunities',stats)]
with (R/'seed.sql').open('w',encoding='utf-8') as f:
    f.write("BEGIN;\nDO $$ BEGIN IF EXISTS(SELECT 1 FROM dw.fact_match WHERE source_system<>'synthetic') OR EXISTS(SELECT 1 FROM staging_clean.match WHERE source_system<>'synthetic') OR EXISTS(SELECT 1 FROM dw.dim_player WHERE source_system<>'synthetic') THEN RAISE EXCEPTION 'No mezclar fixture con datos reales'; END IF; END $$;\n")
    for table,cols,rows in reversed(chunks):f.write(f"DELETE FROM staging_clean.{table} WHERE source_system='synthetic';\n")
    for table,cols,rows in chunks:f.write(insert(table,cols.split(),rows))
    f.write('CALL dw.load_clean();\nCOMMIT;\n')
with (R/'match_history.csv').open('w',newline='',encoding='utf-8') as f:
    w=csv.writer(f);w.writerow('match_id played_date category round_code court_type a1 a2 b1 b2 target_win_a target_third_set is_synthetic'.split());w.writerows(histories)
print(f'{len(players)} jugadores, {len(tournaments)} torneos, {len(matches)} partidos, {len(sets)} sets, {len(rankings)} rankings, {len(stats)} stats (sintéticos)')
