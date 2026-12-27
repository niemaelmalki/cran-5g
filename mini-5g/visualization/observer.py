#!/usr/bin/env python3
"""Host-only trusted lab agent. No shell evaluation, no arbitrary command."""
import json, time, subprocess, re, os, secrets, sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
EX=ROOT/'runtime'
LAB=re.compile(r'^mini5g-(?:ue-[1-5]|gnb|nrf|scp|amf|smf|upf|ausf|udm|udr|pcf|nssf|bsf|dn|mongo|webui)$')
OBSERVED_MINI5G=re.compile(r'^mini5g-(?:ue-[1-5]|gnb|nrf|scp|amf|smf|upf|ausf|udm|udr|pcf|nssf|bsf|dn|mongo|webui|dashboard|cadvisor|prometheus|grafana)$')
CRAN=re.compile(r'^cran-(?:cu|du|ru-[1-5]|cadvisor|prometheus|grafana)$')
ACTIONS={'start','stop','restart','ping','tcp','udp','logs'}
def run(*args, timeout=12):
    try:
        p=subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        return p.returncode,p.stdout[-16000:]
    except (subprocess.TimeoutExpired,OSError) as e:
        return 124,str(e)
def write(path,obj):
    tmp=path.with_suffix('.tmp')
    tmp.write_text(json.dumps(obj,ensure_ascii=False))
    tmp.replace(path)
def containers():
    rc,out=run('docker','ps','-a','--format','{{.Names}}')
    if rc: raise RuntimeError(out)
    return [n for n in out.splitlines() if OBSERVED_MINI5G.fullmatch(n) or CRAN.fullmatch(n)]
def inspect(name):
    rc,out=run('docker','inspect','--format','{{json .State}}',name)
    if rc:return {'name':name,'running':False,'error':out}
    st=json.loads(out)
    rc,logs=run('docker','logs','--timestamps','--since',st.get('StartedAt','0'),'--tail','12',name)
    obj={'name':name,'running':st.get('Running',False),'started':st.get('StartedAt'),'health':st.get('Health',{}).get('Status'),'logs':logs if not rc else '', 'observed':time.time()}
    if name.startswith('mini5g-ue-'):
        i=int(name[-1]);obj.update(imsi='00101000000000'+str(i),ip=None,tun=None,rx=None,tx=None,registration='Non vérifié',authentication='Non vérifié',session='Non vérifiée')
        if obj['running']:
            rc,out=run('docker','exec',name,'ip','-j','-s','addr')
            if not rc:
                for it in json.loads(out):
                    if it['ifname'].startswith('uesimtun'):
                        ips=[x['local'] for x in it.get('addr_info',[]) if x.get('family')=='inet']
                        if ips:
                            stats=it.get('stats64',it.get('stats',{}));obj.update(ip=ips[0],tun=it['ifname'],rx=stats.get('rx',{}).get('bytes'),tx=stats.get('tx',{}).get('bytes'),session='Interface PDU observée')
                            break
            rc,status=run('docker','exec',name,'nr-cli','imsi-'+obj['imsi'],'--exec','status',timeout=4)
            obj['cli']=status
            if not rc and re.search(r'MM-REGISTERED|MM_REGISTERED|REGISTERED-NORMAL-SERVICE',status,re.I):
                obj['registration']='MM-REGISTERED observé'
            # An observed message in the current process logs is evidence of an event, not proof of continued authentication.
            auth=[line for line in logs.splitlines() if re.search(r'authentication (request|response|reject|failure|successful|success)',line,re.I)]
            if auth:obj['authentication']=auth[-1][-220:]
            if obj['ip']:obj['session']='TUN '+obj['ip']+' observé (tester N6)'
    return obj
def allowed(name,action,known):
    return name in known and bool(LAB.fullmatch(name)) and action in ACTIONS and (action not in ('ping','tcp','udp') or name.startswith('mini5g-ue-')) and (action=='logs' or name not in ('mini5g-mongo','mini5g-webui','mini5g-dn'))
def perform(job,known):
    n,a=job.get('target'),job.get('action')
    if not isinstance(n,str) or not isinstance(a,str) or not allowed(n,a,known):
        return 2,'Action refusée'
    # Recheck independently of the UI. Only Terraform-labelled lab containers.
    code, label=run('docker','inspect','-f','{{index .Config.Labels "lab.mini5g"}}',n)
    if code or label.strip()!='true':return 2,'Cible non autorisée'
    if a in ('ping','tcp','udp'):
        return run('bash',str(ROOT/'fiveg/scripts/data-test.sh'),n[-1],a,timeout=30)
    if a=='logs':return run('docker','logs','--timestamps','--tail','80',n)
    return run('docker',a,n,timeout=35)
def parse_test(action, output):
    results={}
    if action=='ping':
        m=re.search(r'([0-9.]+)% packet loss',output)
        if m:results['loss']=float(m[1])
        m=re.search(r'(?:rtt|round-trip).*?=\s*[0-9.]+/([0-9.]+)/',output)
        if m:results['rtt']=float(m[1])
    if action in ('tcp','udp'):
        pos=output.find('{')
        if pos>=0:
            try:
                data=json.loads(output[pos:])
                end=data['end']; s=end.get('sum_received') or end.get('sum') or {}
                if 'bits_per_second' in s:results['bps']=s['bits_per_second']
                if 'lost_percent' in s:results['udp_loss']=s['lost_percent']
            except (ValueError, KeyError, TypeError):pass
    return results
def main():
    EX.mkdir(exist_ok=True)
    queue=EX/'requests';queue.mkdir(exist_ok=True)
    token=EX/'token'
    if not token.exists():
        token.write_text(secrets.token_urlsafe(24))
    token.chmod(0o600)
    print('Jeton local conservé dans runtime/token (ne pas partager).',flush=True)
    print('Interface : http://localhost:8088 ; Ctrl+C pour arrêter le collecteur',flush=True)
    tests={}
    last={}
    while True:
        try:
            known=containers()
            # max one queued action per cycle; files with arbitrary names ignored.
            requests=sorted(queue.glob('*.json'))[:1]
            for p in requests:
                if not re.fullmatch(r'[a-f0-9]{32}\.json',p.name):continue
                try:
                    if p.is_symlink() or p.stat().st_size>4096:raise ValueError('Invalid file')
                    j=json.loads(p.read_text()); code,output=perform(j,known)
                    last={'id':p.stem,'target':j.get('target'),'action':j.get('action'),'code':code,'output':output,'time':time.time()}
                    if j.get('target') in known and j.get('action') in ('ping','tcp','udp'):
                        key=j['target']; parsed=parse_test(j['action'],output)
                        old=tests.get(key,{})
                        if j['action']=='ping':
                            for k in ('loss','rtt'):old.pop(k,None)
                        else:
                            for k in ('bps','udp_loss'):old.pop(k,None)
                        tests[key]={**old,**parsed,'time':time.time(),'exit_code':code}
                except (ValueError, OSError, TypeError) as e:last={'code':2,'output':str(e),'time':time.time()}
                finally:p.unlink(missing_ok=True)
            # Container startup and PDU evidence must never be inferred from synthetic events.
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=8) as pool:
                items=list(pool.map(inspect,known))
            for it in items:
                if it['name'] in tests:
                    it['test']=tests[it['name']]
            write(EX/'state.json',{'timestamp':time.time(),'nodes':items,'last_action':last})
        except Exception as e:
            write(EX/'state.json',{'timestamp':time.time(),'nodes':[],'error':str(e),'last_action':last})
        time.sleep(2)
if __name__=='__main__':main()
