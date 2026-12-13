"""Verify and stage the development snapshot without other repository assets."""
import hashlib,csv,sys,shutil
from pathlib import Path
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest=base/'candidate.sha256'
assert digest(manifest)=='c7e37f6ea40ff178049d64136468bfa7247c7023645c8150c804a3bb8fe4f37b'
assert digest(base/'selectors.csv')=='a1bf7f45526bd9937ebde7fb8e1bd54d0a2bf6e7f57585969fb00192381bd34a'
assert not (out/'ios').exists()
rows=list(csv.DictReader(open(base/'selectors.csv')))
ids=[r['source_key'] for r in rows if r['cohort']!='other']
assert len(rows)==1195 and len(ids)==len(set(ids))==96
assert sum(k.startswith('GymMaxxUITests/') for k in ids)==2
assert sum('/UndoActivityTests/' in k for k in ids)==19
for line in manifest.read_text().splitlines():
 h,k=line.split('  ',1)
 assert k.startswith('ios/') and '..' not in Path(k).parts
 f=source/k
 assert f.resolve()==f and f.is_file() and digest(f)==h,k
 dest=out/k
 dest.parent.mkdir(parents=True,exist_ok=True)
 shutil.copyfile(f,dest)
 assert digest(dest)==h
assert len([p for p in (out/'ios').rglob('*') if p.is_file()])==546
shutil.copyfile(base/'selectors.csv',out/'selection.csv')
shutil.copyfile(manifest,out/'inputs.sha256')
print('546 files, 1195 source declarations. Baseline verified.')
