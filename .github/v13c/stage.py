"""Verify and stage the development snapshot without other repository assets."""
# Pinned for build 30 (ios tree a45adf3).
import hashlib,csv,sys,shutil
from pathlib import Path
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest=base/'candidate.sha256'
assert digest(manifest)=='0ee49a66b5624cd3a9bcbba7f62824ca36f47541b757c30cc1bce4dc12c933bf'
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
assert len([p for p in (out/'ios').rglob('*') if p.is_file()])==744
shutil.copyfile(manifest,out/'inputs.sha256')
print('Build 17 source manifest verified.')
