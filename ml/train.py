"""Starter baseline + logistic regression. No synthetic scores are real evidence."""
import argparse, json, pathlib
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.metrics import accuracy_score,log_loss,brier_score_loss,roc_auc_score
from features import FEATURES,build,read_csv
p=argparse.ArgumentParser();p.add_argument('--csv',default='data/samples/match_history.csv');p.add_argument('--allow-synthetic',action='store_true');p.add_argument('--output',default='ml/artifacts/metrics.json');a=p.parse_args()
raw=read_csv(a.csv)

if any(str(r['is_synthetic']).lower() not in ('true','t','1','false','f','0') for r in raw): p.error('Flag is_synthetic inválido')
if len({r['match_id'] for r in raw})!=len(raw): p.error('IDs de partido duplicados; exportar una sola fuente')
flags={str(r['is_synthetic']).lower() in ('true','t','1') for r in raw}
if len(flags)!=1: p.error('No mezclar fuentes sintéticas y reales')
synthetic=True in flags
if synthetic and not a.allow_synthetic:p.error('Fixture sintético: usar --allow-synthetic solo para smoke test')
rows=build(raw);days=sorted(set(r['played_date'] for r in rows))
if len(days)<10:p.error('Al menos diez fechas distintas para prueba de pipeline; no implica suficiencia científica')
d1,d2=days[int(len(days)*.7)],days[int(len(days)*.85)]
train=[r for r in rows if r['played_date']<d1];val=[r for r in rows if d1<=r['played_date']<d2];test=[r for r in rows if r['played_date']>=d2]
def X(rs):return np.array([[r[k] for k in FEATURES] for r in rs])
def scores(y,prob):
    return {'accuracy':float(accuracy_score(y,prob>=.5)),'log_loss':float(log_loss(y,prob,labels=[0,1])),'brier':float(brier_score_loss(y,prob)),'roc_auc':float(roc_auc_score(y,prob)) if len(set(y))==2 else None}
metrics={'synthetic':synthetic,'warning':'SMOKE TEST ONLY' if synthetic else 'Review scientific validity and coverage','split_dates':[d1,d2],'counts':[len(train),len(val),len(test)],'targets':{}}
for target in ['target_win_a','target_third_set']:
    y=np.array([int(r[target]) for r in train]);yt=np.array([int(r[target]) for r in test]);yv=np.array([int(r[target]) for r in val])
    if len(set(y))!=2: p.error('Entrenamiento sin ambas clases: '+target)
    model=make_pipeline(StandardScaler(),LogisticRegression(max_iter=1000,random_state=42)).fit(X(train),y)
    base=np.array([r['elo_probability'] for r in test]) if target=='target_win_a' else np.full(len(test),y.mean())
    metrics['targets'][target]={'baseline_test':scores(yt,base),'logistic_validation':scores(yv,model.predict_proba(X(val))[:,1]),'logistic_test':scores(yt,model.predict_proba(X(test))[:,1])}
output=pathlib.Path(a.output);output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps(metrics,indent=2),encoding='utf-8');print(json.dumps(metrics,indent=2))
