import sys
from pathlib import Path
import pytest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'etl'))
from normalize import parse_score,duration_seconds

def test_score_and_hidden():
    s=parse_score([{'team_1':'7','team_2':'6(5)'},{'team_1':'6','team_2':'2'}],'FINISHED')
    assert s[0]['tiebreak_b']==5 and s[0]['is_complete']
    assert not parse_score([{'team_1':'3','team_2':'2'}],'RETIRED')[0]['is_complete']
    with pytest.raises(ValueError):parse_score('hidden_free_plan','FINISHED')
    assert duration_seconds('01:25')==5100
