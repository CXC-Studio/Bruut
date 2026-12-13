import csv,json,sys,runpy,hashlib,re,collections
from pathlib import Path
from urllib.parse import unquote
d=Path(sys.argv[1])
variant,config=sys.argv[2:]
a=runpy.run_path(str(d/'ios/Scripts/verify-results.py'))
expected={'/'.join(key):count for key,count in a['selected'](variant,config).items()}
summary=json.loads((d/'summary.json').read_text())
print('SUMMARY',json.dumps({k:summary.get(k) for k in ('result','totalTestCount','passedTests','failedTests','skippedTests','expectedFailures')}))
seen=collections.Counter()
for raw in (d/'discovered.txt').read_text().splitlines():
 m=re.fullmatch(r'(GymMaxx(?:UI)?Tests)(?:\.xctest)?/(\w+)[./](\w+)(?:\([\w:]*\))?',raw.strip())
 if m: seen['/'.join(m.groups())]+=1
delta={k for k in expected if seen[k]!=1}
print('DISCOVERY',len(seen),'missing or ambiguous',len(delta),sorted(delta)[:6],'extra',len(seen.keys()-expected.keys()))
results={}
errors=[]
tree=json.loads((d/'tests.json').read_text())
def walk(nodes,bundle=''):
 for node in nodes:
  kind=node.get('nodeType','')
  if kind.lower().endswith('test bundle'):
   walk(node.get('children',[]),node['name'].removesuffix('.xctest'))
  elif kind=='Test Case':
   raw=node.get('nodeIdentifier','')
   url=unquote(node.get('nodeIdentifierURL',''))
   if bundle=='GymMaxxUITests' and url:
    m=re.fullmatch(r'(?:GymMaxxUITests[./])?(\w+)[./](\w+)(?:\(\))?',raw)
    n=re.search(r'/GymMaxxUITests/(\w+)[./](\w+)(?:\(\))?$',url)
    if m and n and m.groups()==n.groups():node['nodeIdentifierURL']=''
   try:key='/'.join(a['identity'](bundle,node))
   except ValueError as e:
    errors.append(str(e)+' '+url)
    key=bundle+'/'+raw.removesuffix('()')
   if key in results:errors.append('duplicate '+key)
   results[key]=node.get('result','Unknown')
   if results[key]!='Passed':
    print('FAILEDCASE',key,results[key],json.dumps(node.get('children',[]))[:790])
   if key in expected and expected[key]>1:
    print('TABLE',key,[(c.get('nodeType'),c.get('name'),c.get('result')) for c in node.get('children',[])][:9])
  else:walk(node.get('children',[]),bundle)
walk(tree['testNodes'])
print('RESULTS',len(results),dict(collections.Counter(results.values())))
print('MISSING',sorted(expected.keys()-results.keys())[:30],'EXTRA',sorted(results.keys()-expected.keys())[:30])
print('ERRORS',len(errors),errors[:6])
with open(d/'results.csv','w') as f:
 w=csv.writer(f)
 w.writerow(['method','cases','discovered','result'])
 for key in sorted(expected.keys()|results.keys()):w.writerow([key,expected.get(key),seen[key],results.get(key,'missing')])
print('RESULT HASH',hashlib.sha256(''.join(k+'='+v+'\n' for k,v in sorted(results.items())).encode()).hexdigest())
assert not errors
total=a['check'](variant,summary,tree,config)
assert not delta and set(seen)==set(expected)
print('VERIFIED',variant,config,len(results),total,'all matched')
