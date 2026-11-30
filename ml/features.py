"""Prematch features; all games on a date use only earlier dates (conservative cutoff)."""
import csv, math, collections, itertools
from pathlib import Path
FEATURES=['elo_diff','form_diff','experience_diff','pair_history_diff','elo_gap','court_indoor','court_unknown']
def probability(r_a,r_b):return 1/(1+10**((r_b-r_a)/400))
def build(rows):
    rows=sorted(rows,key=lambda r:(r['played_date'],str(r['match_id'])))
    elo=collections.defaultdict(lambda:1500.0); recent=collections.defaultdict(lambda:collections.deque(maxlen=10)); pair_games=collections.Counter(); counts=collections.Counter()
    result=[]
    for day,group in itertools.groupby(rows,key=lambda r:r['played_date']):
        updates=[]
        for r in group:
            a=[r['a1'],r['a2']];b=[r['b1'],r['b2']];pa=tuple(sorted(a));pb=tuple(sorted(b))
            ra=sum(elo[x] for x in a)/2;rb=sum(elo[x] for x in b)/2
            def form(team):return sum(sum(recent[x])/len(recent[x]) if recent[x] else .5 for x in team)/2
            def n(team):return sum(counts[x] for x in team)/2
            y=int(r['target_win_a']); z=int(r['target_third_set']); p=probability(ra,rb)
            result.append(dict(r,elo_diff=ra-rb,form_diff=form(a)-form(b),experience_diff=n(a)-n(b),pair_history_diff=pair_games[pa]-pair_games[pb],elo_gap=abs(ra-rb),court_indoor=int(r['court_type']=='INDOOR'),court_unknown=int(r['court_type']=='UNKNOWN'),elo_probability=p))
            updates.append((a,b,pa,pb,y,p))
        for a,b,pa,pb,y,p in updates:
            delta=24*(y-p)
            for team,outcome,change in [(a,y,delta),(b,1-y,-delta)]:
                for x in team:elo[x]+=change;recent[x].append(outcome);counts[x]+=1
            pair_games[pa]+=1;pair_games[pb]+=1
    return result

def read_csv(path):
    with open(path,newline='',encoding='utf-8-sig') as f:return list(csv.DictReader(f))
