"""Verify and stage the development snapshot without other repository assets."""
import hashlib,csv,sys,shutil
from pathlib import Path
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest=base/'candidate.sha256'
assert digest(manifest)=='be69e9e32d1983ec2a748a53c3565028decae576540a68b1ed711389fde2706b'
assert not (out/'ios').exists()
for line in manifest.read_text().splitlines():
 h,k=line.split('  ',1)
 assert k.startswith('ios/') and '..' not in Path(k).parts
 f=source/k
 assert f.resolve()==f and f.is_file() and digest(f)==h,k
 dest=out/k
 dest.parent.mkdir(parents=True,exist_ok=True)
 shutil.copyfile(f,dest)
 assert digest(dest)==h
assert len([p for p in (out/'ios').rglob('*') if p.is_file()])==615
shutil.copyfile(manifest,out/'inputs.sha256')
print('Build 17 source manifest verified.')
