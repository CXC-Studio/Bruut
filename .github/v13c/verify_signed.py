"""Check actual device signatures and profiles locally. Never print signing material."""
from datetime import datetime, timezone
import os, plistlib, subprocess, sys, re, tempfile
from pathlib import Path
from product import check, entitlements, ids, load

def validate(info, signed, profile, target, team, now, distribution=False):
    bid=ids[target]
    check(re.fullmatch(r'[0-9A-Z]{10}',team),'team format')
    check(info.get('CFBundleIdentifier')==bid, 'bundle ID')
    check(info.get('CFBundleShortVersionString')=='0.2.0' and info.get('CFBundleVersion')=='17','version or build')
    check(info.get('CFBundleSupportedPlatforms')==['iPhoneOS'],'device platform')
    check(float(info.get('MinimumOSVersion','0'))==26.0,'minimum OS')
    check(profile.get('TeamIdentifier')==[team], 'wrong profile team')
    expiry=profile.get('ExpirationDate')
    check(isinstance(expiry,datetime) and expiry.replace(tzinfo=timezone.utc)>now,'profile expired')
    allowed=profile['Entitlements']
    for source in (signed,allowed):
        check(source.get('com.apple.developer.team-identifier')==team,'wrong team entitlement')
        check(source.get('application-identifier') in [prefix+'.'+bid for prefix in profile.get('ApplicationIdentifierPrefix',[])], 'explicit application identifier')
        check(source.get('com.apple.developer.healthkit') is True,'HealthKit permission')
        if target=='GymMaxx':
            check(source.get('com.apple.developer.healthkit.background-delivery') is True,'HealthKit background delivery')
            check(source.get('com.apple.developer.usernotifications.time-sensitive') is True,'time-sensitive notifications')
    check(signed['application-identifier']==allowed['application-identifier'],'profile app mismatch')
    entitlements(signed,target=='GymMaxx')
    groups=allowed.get('com.apple.security.application-groups',[])
    check('group.com.skyhuddle.bruut' in groups,'profile group')
    if distribution:
        check(not profile.get('ProvisionedDevices') and not profile.get('ProvisionsAllDevices'),'not App Store distribution')
        check(signed.get('get-task-allow',False) is False and allowed.get('get-task-allow',False) is False,'debuggable product')
        check(allowed.get('beta-reports-active') is True,'missing beta distribution flag')

def check_leaf(profile,der):
    check(bool(der) and der in profile.get('DeveloperCertificates',[]),'signer not authorized by profile')

def read_entitlements(data):
    # Some codesign versions emit a big-endian CS_EntitlementsBlob header.
    # Require its declared length to agree before reading the plist.
    if data.startswith(bytes.fromhex('fade7171')):
        check(len(data)>=8 and int.from_bytes(data[4:8],'big')==len(data),'invalid signature blob length')
        data=data[8:]
    if not data.startswith(b'bplist00'):
        data=data.strip()
    value=plistlib.loads(data)
    check(isinstance(value,dict) and bool(value),'missing signed entitlements')
    return value

def signed_entitlements(bundle):
    # Request machine-readable data. Never interpret the pretty-printed
    # display, or substitute the profile or requested app permissions.
    for args in (['--entitlements','-','--xml'],['--entitlements',':-'],['--entitlements','-']):
        output=subprocess.run(['codesign','--display',*args,str(bundle)],capture_output=True)
        if output.returncode!=0:
            continue
        try:
            return read_entitlements(output.stdout)
        except (plistlib.InvalidFileException,ValueError):
            continue
    raise ValueError('No machine-readable entitlements in the device signature')

def verify(root,distribution):
    def capture(cmd):
        return subprocess.run(cmd,check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE).stdout
    team=os.environ['APPLE_TEAM_ID']
    for name,bundle in [('GymMaxx',root),('GymMaxxWidgets',root/'PlugIns/GymMaxxWidgets.appex')]:
        capture(['codesign','--verify','--strict',str(bundle)])
        signed=signed_entitlements(bundle)
        profile=plistlib.loads(capture(['security','cms','-D','-i',str(bundle/'embedded.mobileprovision')]))
        with tempfile.TemporaryDirectory() as folder:
            prefix=str(Path(folder)/'cert')
            capture(['codesign','--display','--extract-certificates='+prefix,str(bundle)])
            leaf=Path(prefix+'0')
            check_leaf(profile,leaf.read_bytes())
            capture(['openssl','x509','-inform','DER','-in',str(leaf),'-checkend','0','-noout'])
        validate(load(bundle/'Info.plist'),signed,profile,name,team,datetime.now(timezone.utc),distribution)
    capture(['codesign','--verify','--deep','--strict',str(root)])

if __name__=='__main__':
    check(sys.argv[2] in ('archive','distribution'),'stage')
    verify(Path(sys.argv[1]),sys.argv[2]=='distribution')
