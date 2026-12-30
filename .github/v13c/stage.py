"""Verify and stage the development snapshot without other repository assets."""
# Pinned for build 32 (ios tree 8bfad20).
import hashlib,csv,sys,shutil
from pathlib import Path
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest=base/'candidate.sha256'
assert digest(manifest)=='3176b0ce90a6aa1b396386933de60ed0825dc98ece03c0929ad281e001daa615'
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
assert len([p for p in (out/'ios').rglob('*') if p.is_file()])==770
shutil.copyfile(manifest,out/'inputs.sha256')
print('Build 32 source manifest verified.')
