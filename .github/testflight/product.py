import sys,json,plistlib,subprocess,os
from pathlib import Path
build,version=os.environ['BUILD_NUMBER'],os.environ['MARKETING_VERSION']
app='com.skyhuddle.bruut'
ids={'GymMaxx':app,'GymMaxxWidgets':app+'.widgets'}
keys=['NSHealthUpdateUsageDescription','NSAlarmKitUsageDescription','NSPhotoLibraryAddUsageDescription','NSSupportsLiveActivities']
load=lambda path:plistlib.loads(path.read_bytes())
def check(c,m):
 if not c:raise ValueError(m)
def entitlements(d,main):
 check(d.get('com.apple.security.application-groups')==['group.'+app], 'shared container')
 check(d.get('com.apple.developer.healthkit') is True, 'HealthKit')
 if main:
  for name in ('healthkit.background-delivery','usernotifications.time-sensitive'):
   check(d.get('com.apple.developer.'+name) is True,name)
def settings(path):
 values={r['target']:r['buildSettings'] for r in json.loads(path.read_text())}
 for name,k in ids.items():
  v=values[name]
  check(v['CONFIGURATION']=='Release' and v['PRODUCT_BUNDLE_IDENTIFIER']==k, name+' build settings')
  flags=v.get('SWIFT_ACTIVE_COMPILATION_CONDITIONS','').split()
  check(not {'BRUUT_LOG_ONLY','DEBUG','BRUUT_TEST_SPARSE'}.intersection(flags),name+' release flags')
  check(v['CURRENT_PROJECT_VERSION']==build and v['MARKETING_VERSION']==version,name+' version')
  check(float(v['IPHONEOS_DEPLOYMENT_TARGET'])==26.0,name+' minimum OS')
  entitlements(load(Path(v['CODE_SIGN_ENTITLEMENTS'])),name=='GymMaxx')
  print('PASS Release settings and requested entitlements',name)
def archive(path):
 root=path/'Products/Applications/GymMaxx.app'
 widget=root/'PlugIns/GymMaxxWidgets.appex'
 check(list((root/'PlugIns').glob('*.appex'))==[widget] and not (root/'Watch').exists(),'embedded targets')
 for name,p in [('GymMaxx',root),('GymMaxxWidgets',widget)]:
  i=load(p/'Info.plist')
  check(i['CFBundleIdentifier']==ids[name] and i['CFBundleVersion']==build and i['CFBundleShortVersionString']==version,name+' version or identity')
  check(i['CFBundleSupportedPlatforms']==['iPhoneOS'] and float(i['MinimumOSVersion'])==26.0,'device platform')
  check(i.get('NSHealthShareUsageDescription') and 'Unbounded-Bold.ttf' in i['UIAppFonts'],'usage description or font')
  for f in (i['CFBundleExecutable'],'Assets.car','PrivacyInfo.xcprivacy','Unbounded-Bold.ttf'):
   check((p/f).stat().st_size>0,name+' '+f)
  check(load(p/'PrivacyInfo.xcprivacy')==load(Path(name,'PrivacyInfo.xcprivacy')),'privacy manifest')
  check('arm64' in subprocess.check_output(['xcrun','lipo','-archs',str(p/i['CFBundleExecutable'])],text=True).split(),name+' architecture')
  if name=='GymMaxx':
   check(all(i.get(k) for k in keys) and 'NSPhotoLibraryUsageDescription' not in i,'app permissions')
   check(i['UILaunchScreen']['UIColorName'] and i['UILaunchScreen']['UIImageName'],'launch assets')
   expected={t.stem for t in Path('GymMaxx/Resources/AppIcons.xcassets').glob('AppIcon*.appiconset')}
   check(i['CFBundleIcons']['CFBundlePrimaryIcon'] and set(i['CFBundleIcons']['CFBundleAlternateIcons'])==expected-{'AppIcon'},'alternate icons')
  else:check(i['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension','WidgetKit extension')
  print('PASS arm64 device product',name,i['CFBundleShortVersionString'],i['CFBundleVersion'],i['MinimumOSVersion'])
if __name__=='__main__':{'settings':settings,'archive':archive}[sys.argv[1]](Path(sys.argv[2]))
