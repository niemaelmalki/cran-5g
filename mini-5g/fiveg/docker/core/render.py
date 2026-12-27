import sys, yaml
from pathlib import Path
nf=sys.argv[1]
base=Path('/opt/open5gs/etc/open5gs')/(nf+'.yaml')
out=Path('/tmp')/(nf+'.yaml')
cfg=yaml.safe_load(base.read_text())
overlay=yaml.safe_load((Path('/lab-config')/(nf+'.yaml')).read_text())
# Replace entire top-level sections except NF: retain release-specific options
# such as UDM home-network keys and SMF freeDiameter configuration.
for k,v in overlay.items():
    if k==nf:
        cfg[k].update(v)
    else:
        cfg[k]=v
cfg.pop('logger',None)  # daemon logs to stderr, collected by Docker
# v2.7.x samples may encode gateway in subnet; adapt to actual installed sample.
if nf in ('smf','upf'):
    orig=yaml.safe_load(base.read_text())[nf]['session'][0]
    if 'gateway' not in orig:
        for s in cfg[nf]['session']:
            if 'gateway' in s:
                s['subnet']=s.pop('gateway')+'/'+s['subnet'].split('/')[1]
class Dumper(yaml.SafeDumper):
    def ignore_aliases(self, data): return True
out.write_text(yaml.dump(cfg, Dumper=Dumper, sort_keys=False))
print('effective configuration:',out,flush=True)
