from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from fastapi.testclient import TestClient
import importlib.util, time, json, sys
p=Path(__file__).resolve().parents[1]/'fiveg/docker/dashboard/app.py'
spec=importlib.util.spec_from_file_location('labapi',p)
a=importlib.util.module_from_spec(spec);spec.loader.exec_module(a)
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'visualization'))
import observer
docker_names='''
cran-cu
cran-du
cran-ru-1
cran-cadvisor
cran-prometheus
cran-grafana
mini5g-ue-1
mini5g-gnb
mini5g-dashboard
mini5g-cadvisor
mini5g-prometheus
mini5g-grafana
mini5g-negative-unknown
unrelated
'''.strip()
with patch.object(observer,'run',return_value=(0,docker_names)):
    assert set(observer.containers())=={
        'cran-cu','cran-du','cran-ru-1','cran-cadvisor','cran-prometheus','cran-grafana',
        'mini5g-ue-1','mini5g-gnb','mini5g-dashboard','mini5g-cadvisor','mini5g-prometheus','mini5g-grafana'
    }
with patch.object(observer,'run',return_value=(0,'cran-cu\ncran-ru-1')):
    assert set(observer.containers())=={'cran-cu','cran-ru-1'}
with patch.object(observer,'run',return_value=(0,'mini5g-gnb\nmini5g-ue-1')):
    assert set(observer.containers())=={'mini5g-gnb','mini5g-ue-1'}
with TemporaryDirectory() as d:
    a.EX=Path(d)
    c=TestClient(a.app)
    assert c.get('/api/state').json()['nodes']==[]
    assert c.get('/health').status_code==200
    (a.EX/'token').write_text('qa-token')
    cran=[{'name':'cran-cu','running':True},{'name':'cran-du','running':True}]
    mini5g=[{'name':'mini5g-gnb','running':True},{'name':'mini5g-ue-1','ip':'10.45.0.2','rx':12,'tx':20,'test':{'rtt':1.2}}]
    (a.EX/'state.json').write_text(json.dumps({'timestamp':time.time(),'nodes':mini5g+cran}))
    mixed=c.get('/api/state').json()
    assert {n['name'].split('-',1)[0] for n in mixed['nodes']}=={'mini5g','cran'}
    (a.EX/'state.json').write_text(json.dumps({'timestamp':time.time(),'nodes':cran}))
    assert {n['name'] for n in c.get('/api/state').json()['nodes']}=={'cran-cu','cran-du'}
    (a.EX/'state.json').write_text(json.dumps({'timestamp':time.time(),'nodes':mini5g}))
    assert {n['name'] for n in c.get('/api/state').json()['nodes']}=={'mini5g-gnb','mini5g-ue-1'}
    dashboard_html=(Path(__file__).resolve().parents[1]/'fiveg/docker/dashboard/index.html').read_text()
    assert 'HTTP · RU → DU' in dashboard_html and 'HTTP · DU → CU' in dashboard_html
    assert 'mini5g_ue_tun_up{ue="mini5g-ue-1"} 1' in c.get('/metrics').text
    assert c.post('/api/action',json={'target':'mini5g-ue-1','action':'ping','token':'bad'}).status_code==403
    assert c.post('/api/action',json={'target':'unrelated','action':'stop','token':'qa-token'}).status_code==400
    assert c.post('/api/action',json={'target':'mini5g-ue-1','action':'ping','token':'qa-token'}).status_code==202
    assert len(list((a.EX/'requests').glob('*.json')))==1
    with c.websocket_connect('/ws') as ws:
        assert ws.receive_json()['nodes'][0]['name']=='mini5g-gnb'
print('PASS API / WebSocket, découverte des deux préfixes et fixtures mono-/multi-environnement (sans déploiement réseau).')
