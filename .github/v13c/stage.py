"""Verify and stage the development snapshot without other repository assets."""
# Pinned for build 30 (ios tree 5032a83).
import hashlib,csv,sys,shutil
from pathlib import Path
base=Path(__file__).resolve().parent
source=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
manifest=base/'candidate.sha256'
assert digest(manifest)=='a004e3a273e0b628be82e9c09a54bcf3d6ee315dfc079daa6c618966fae8b91b'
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
assert len([p for p in (out/'ios').rglob('*') if p.is_file()])==742
shutil.copyfile(manifest,out/'inputs.sha256')
print('Build 17 source manifest verified.')
