"""Reference parser for documented score shape. Carlos ports this logic to PDI.
Not a complete source adapter; inspect real payloads before enabling production.
"""
import re
ROUND={1:'F',2:'SF',4:'QF',8:'R16',16:'R32',32:'R64',64:'R128'}
STATUS={'scheduled':'SCHEDULED','live':'LIVE','ended':'ENDED','finished':'FINISHED','retired':'RETIRED','walkover':'WALKOVER','not_played':'CANCELLED'}
def parse_score(score, status):
    if score is None:return []
    if score=='hidden_free_plan':raise ValueError('Resultado oculto por plan; no cargar como cero')
    if not isinstance(score,list):raise ValueError('Formato score desconocido')
    def parse(value):
        m=re.fullmatch(r'(\d+)(?:\((\d+)\))?',str(value))
        if not m:raise ValueError('Juego/tiebreak inválido')
        return int(m[1]),int(m[2]) if m[2] is not None else None
    result=[]
    for i,entry in enumerate(score,1):
        a,ta=parse(entry['team_1']);b,tb=parse(entry['team_2'])
        hi,lo=max(a,b),min(a,b);complete=(hi==6 and lo<=4) or (hi==7 and lo in (5,6))
        if status=='FINISHED' and not complete:raise ValueError('Set final no estándar; revisar')
        result.append(dict(set_number=i,games_a=a,games_b=b,is_complete=complete,tiebreak_a=ta,tiebreak_b=tb))
    return result

def duration_seconds(value):
    if value in (None,'hidden_free_plan'):return None
    m=re.fullmatch(r'(\d+):([0-5]\d)',str(value))
    if not m:raise ValueError('Duración no HH:MM')
    seconds=int(m[1])*3600+int(m[2])*60
    return seconds or None
