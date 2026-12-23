#!/usr/bin/python3
import os,sys,re,time,subprocess,hashlib,json
from pathlib import Path
root=Path('/usr/local/libexec/mindfunga-mb-3.2.9')
def plan(c,g,dev):
    if (c,g)==(8,0):return 'CPU8','usebeagle=no',''
    ids=dev.split(',')
    if (c,g)==(2,2) and len(set(ids))==len(ids)==2 and all(re.fullmatch(r'GPU-[a-fA-F0-9-]+|[0-9]+',i) and i!='10000' for i in ids):
        return 'DUAL2','usebeagle=yes beagledevice=gpu beagleprecision=double',dev
    raise ValueError(f'Reserva inesperada: cpus={c}, gpus={g}, CUDA_VISIBLE_DEVICES={dev}')
def prepare(s,opt):
    # Replace comments with whitespace for matching while preserving indices.
    clean=s
    while re.search(r'\[[^\[\]]*\]',clean):
        clean=re.sub(r'\[[^\[\]]*\]',lambda m:' '*len(m[0]),clean)
    if len(re.findall(r'(?i)\bbegin\s+mrbayes\s*;',clean))!=1 or len(re.findall(r'(?i)\bmcmc\b',clean))!=1:
        raise ValueError('Esperado um bloco MrBayes e um comando mcmc')
    if re.search(r'(?i)\b(?:execute\b|append\s*=\s*(?:y|t|1)|(?:usebeagle|beagle\w*)\s*=)',clean):
        raise ValueError('Use um NEXUS autocontido, novo, sem append=yes ou opcoes BEAGLE')
    m=re.search(r'(?i)\bmcmcp?\b',clean)
    return s[:m.start()]+'set '+opt+';\n'+s[m.start():]
def main():
    c,g=map(int,sys.argv[1:3])
    mode,opt,ids=plan(c,g,os.getenv('CUDA_VISIBLE_DEVICES',''))
    raw=Path('infile.nex').read_bytes()
    data=prepare(raw.decode('utf-8-sig'),opt)
    d=Path('mb_'+sys.argv[3])
    d.mkdir()
    os.chdir(d)
    Path('infile.nex').write_text(data)
    env=dict(os.environ,PLACAS=ids,NG=str(g),MB=str(root/'mb'),OMP_NUM_THREADS='1',PATH='/usr/local/bin:/usr/bin:/bin',LD_LIBRARY_PATH='/usr/local/lib:/usr/local/cuda/lib64:/usr/lib')
    env.pop('DISPLAY',None)
    record=dict(mode=mode,cpus=c,gpus=g,devices=ids,start=time.time(),source=hashlib.sha256(raw).hexdigest())
    print(record,flush=True)
    Path('start.json').write_text(json.dumps(record))
    rc=subprocess.call(['/usr/bin/mpirun','--mca','plm','isolated','--oversubscribe','-np',str(c),'/bin/bash',str(root/'rank.sh'),'infile.nex'],env=env)
    record.update(end=time.time(),rc=rc)
    Path('end.json').write_text(json.dumps(record))
    return rc
if __name__=='__main__':sys.exit(main())
