import asyncio,json,time,secrets,re
from pathlib import Path
from fastapi import FastAPI, WebSocket, WebSocketDisconnect, HTTPException
from fastapi.responses import HTMLResponse, PlainTextResponse
from pydantic import BaseModel
app=FastAPI(docs_url=None,redoc_url=None,openapi_url=None)
EX=Path('/exchange')
def state():
    try:
        obj=json.loads((EX/'state.json').read_text())
        obj['age']=max(0,time.time()-obj['timestamp'])
        return obj
    except (OSError,ValueError,KeyError):return {'nodes':[],'error':'Collecteur non démarré','age':None}
@app.get("/",response_class=HTMLResponse)
def index():return Path('/app/index.html').read_text()
@app.get('/health')
def health():return {'ok':True}
@app.get('/api/state')
def snapshot():return state()
@app.websocket('/ws')
async def ws(sock:WebSocket):
    await sock.accept()
    try:
        while True:
            await sock.send_json(state())
            await asyncio.sleep(2)
    except (WebSocketDisconnect,RuntimeError):pass
class Job(BaseModel):
    target:str
    action:str
    token:str
@app.post('/api/action',status_code=202)
def action(j:Job):
    s=state()
    try: token=(EX/'token').read_text().strip()
    except OSError:raise HTTPException(503,'Collecteur absent')
    if not secrets.compare_digest(j.token,token):raise HTTPException(403,'Jeton incorrect')
    if s.get('age') is None or s['age']>30:raise HTTPException(503,'Observations périmées')
    if not re.fullmatch(r'mini5g-(ue-[1-5]|gnb|amf|smf|upf|nrf|scp|ausf|udm|udr|nssf|pcf|bsf)',j.target) or j.target not in [n['name'] for n in s['nodes']]:raise HTTPException(400,'Cible inconnue')
    if j.action not in ['start','stop','restart','ping','tcp','udp','logs'] or j.action in ['ping','tcp','udp'] and not j.target.startswith('mini5g-ue-'):raise HTTPException(400,'Action non autorisée')
    q=EX/'requests';q.mkdir(exist_ok=True)
    if len(list(q.glob('*.json')))>=2:raise HTTPException(429,'File occupée')
    uid=secrets.token_hex(16);p=q/(uid+'.tmp')
    p.write_text(json.dumps({'target':j.target,'action':j.action}))
    p.replace(q/(uid+'.json'))
    return {'id':uid,'message':'Demande en attente'}
@app.get('/metrics',response_class=PlainTextResponse)
def metrics():
    s=state();rows=[]
    if s['age'] is None:return '# Collecteur absent\n'
    rows.append(f'mini5g_observer_age_seconds {s["age"]:.2f}')
    if s['age']>30:return '\n'.join(rows)+'\n'
    for n in s['nodes']:
        if not re.fullmatch(r'mini5g-ue-[1-5]',n['name']):continue
        label='{ue="'+n['name']+'"}'
        rows.append('mini5g_ue_tun_up'+label+' '+str(int(bool(n.get('ip')))))
        for key,metric in [('rx','mini5g_ue_tun_rx_bytes_total'),('tx','mini5g_ue_tun_tx_bytes_total')]:
            if n.get(key) is not None:rows.append(metric+label+' '+str(n[key]))
        t=n.get('test',{})
        for key,metric in [('loss','mini5g_ue_ping_loss_percent'),('rtt','mini5g_ue_ping_rtt_ms'),('bps','mini5g_ue_iperf_bits_per_second')]:
            if key in t:rows.append(metric+label+' '+str(t[key]))
    return '\n'.join(rows)+'\n'
