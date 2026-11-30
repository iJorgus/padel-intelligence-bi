import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'ml'))
from features import build,read_csv,probability

def test_day_cutoff_and_future():
    p=Path(__file__).resolve().parents[1]/'data/samples/match_history.csv'
    rows=read_csv(p); out=build(rows)
    day=out[0]['played_date']; first=[r for r in out if r['played_date']==day]
    assert all(r['elo_diff']==0 and r['elo_probability']==.5 for r in first)
    cutoff=out[20]['played_date']; prefix=[r for r in rows if r['played_date']<cutoff]
    assert build(prefix)==[r for r in out if r['played_date']<cutoff]
    assert probability(1500,1500)==.5
    assert len(out)==180
