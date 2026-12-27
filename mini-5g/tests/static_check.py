from pathlib import Path
import json, yaml, ast, subprocess, re
R=Path(__file__).resolve().parents[1]
checks=0
def check(condition,msg):
    global checks
    assert condition,msg
    checks+=1
def read(p):return yaml.safe_load((R/p).read_text())
for p in R.rglob('*.yaml'):
    yaml.safe_load(p.read_text());checks+=1
for p in R.rglob('*.yml'):
    yaml.safe_load(p.read_text());checks+=1
for p in R.rglob('*.json'):
    json.loads(p.read_text());checks+=1
for p in R.rglob('*.py'):
    ast.parse(p.read_text(),filename=str(p));checks+=1
for p in R.rglob('*.sh'):
    subprocess.run(['bash','-n',str(p)],check=True);checks+=1
gnb=read('fiveg/configs/ueransim/gnb.yaml')
amf=read('fiveg/configs/open5gs/amf.yaml')['amf']
smf=read('fiveg/configs/open5gs/smf.yaml')['smf'];upf=read('fiveg/configs/open5gs/upf.yaml')['upf']
nssf=read('fiveg/configs/open5gs/nssf.yaml')['nssf']
check(gnb['amfConfigs'][0]['address']==amf['ngap']['server'][0]['address'],'N2')
check(gnb['tac']==amf['tai'][0]['tac'],'TAC')
check(smf['pfcp']['client']['upf'][0]['address']==upf['pfcp']['server'][0]['address'],'N4')
check(smf['session'][0]['subnet']==upf['session'][0]['subnet'],'PDU prefix')
check('nsi' not in nssf and nssf['sbi']['client']['nsi'][0]['uri']=='http://172.30.10.10:7777' and nssf['sbi']['client']['nsi'][0]['s_nssai']['sst']==1,'NSSF NSI client')
ue_tf=(R/'fiveg/terraform/ue.tf').read_text()
check('add = ["CAP_NET_ADMIN"]' in ue_tf,'UE capability matches Docker canonical form')
check('memory_swap = 512' in ue_tf,'UE memory swap matches live limits')
core_tf=(R/'fiveg/terraform/core.tf').read_text()
check(core_tf.count('memory_swap = 768')==11,'core memory swap matches live limits')
monitoring_tf=(R/'fiveg/terraform/main.tf').read_text()
check('ghcr.io/google/cadvisor:0.54.1' in monitoring_tf,'cAdvisor Docker API and GetStats panic fixes')
observer=(R/'visualization/observer.py').read_text()
check('token.chmod(0o600)' in observer and 'token.read_text().strip(),flush=True' not in observer,'observer token remains private')
seen=set()
for i in range(1,6):
    ue=read(f'fiveg/configs/ueransim/ue{i}.yaml')
    check(ue['supi'] not in seen,'IMSI unique'); seen.add(ue['supi'])
    check(ue['supi']=='imsi-00101000000000'+str(i),'IMSI count')
    check(ue['mcc']==gnb['mcc']==amf['tai'][0]['plmn_id']['mcc'],'MCC')
    check(ue['mnc']==gnb['mnc']==amf['tai'][0]['plmn_id']['mnc'],'MNC')
    check(ue['gnbSearchList'][0]==gnb['linkIp'],'RLS')
    check(ue['sessions'][0]['slice']['sst']==gnb['slices'][0]['sst']==1,'SST')
    check(ue['sessions'][0]['apn']==smf['session'][0]['dnn']=='internet','DNN')
    seed=(R/'fiveg/subscribers/seed.js').read_text()
    check(ue['key'] in seed and ue['op'] in seed,'K/OPc')
# static observer allowlist & metrics parser
import sys
sys.path.insert(0,str(R/'visualization'))
import observer
check(observer.allowed('mini5g-ue-1','ping',['mini5g-ue-1']),'allowed ping')
check(not observer.allowed('mini5g-amf','ping',['mini5g-amf']),'deny NF ping')
check(not observer.allowed('host','stop',['host']),'deny host')
check(not observer.allowed('mini5g-mongo','stop',['mini5g-mongo']),'deny DB stop')
check(observer.parse_test('ping','4 packets transmitted, 3 received, 25% packet loss\nrtt min/avg/max/mdev = 1/2/3/0 ms')=={'loss':25.0,'rtt':2.0},'parse ping')
check(observer.parse_test('tcp','route\n{"end":{"sum_received":{"bits_per_second":1234}}}')['bps']==1234,'parse measured iperf')
print(f'PASS {checks} contrôles statiques / unitaires ciblés. Pas de déploiement réseau.')
