#!/usr/bin/python3
"""Private Mac mini LaunchAgent. One configured device, no uninstalls or certificate changes."""
import datetime as dt, fcntl, hashlib, json, os, pathlib, plistlib, shutil, subprocess, sys, time
P=pathlib.Path
root=P(__file__).resolve().parent.parent
os.umask(0o077)
home=P.home()
support=home/'Library/Application Support/QuietSMSSigner'
support.mkdir(parents=True,exist_ok=True)
label='com.longfeihao.quietsms.renew'
agent=home/'Library/LaunchAgents'/(label+'.plist')
config=support/'device.json'
appid='com.longfeihao.quietsms'
group=appid+'.rules'
ids=[appid,appid+'.Filter',appid+'.Calls']
target=support/'DerivedData/Build/Products/Release-iphoneos/QuietSMS.app'
state=support/'status.json'
domain='gui/'+str(os.getuid())
def command(*args,**kw):
    return subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,check=True,timeout=kw.get('timeout',90)).stdout
def update(p,d):
    tmp=p.with_suffix('.tmp')
    tmp.write_text(json.dumps(d,ensure_ascii=False,indent=2))
    tmp.replace(p)
def setup():
    if not os.environ.get("IOS_DEVICE_ID") or not os.environ.get("DEVELOPMENT_TEAM"):
        raise SystemExit('请指定 IOS_DEVICE_ID 和 DEVELOPMENT_TEAM')
    update(config,dict(device=os.environ["IOS_DEVICE_ID"],team=os.environ["DEVELOPMENT_TEAM"]))
    agent.parent.mkdir(exist_ok=True)
    agent.write_bytes(plistlib.dumps(dict(Label=label,ProgramArguments=['/usr/bin/python3',str(P(__file__).resolve())],WorkingDirectory=str(root),RunAtLoad=True,StartInterval=1800,ProcessType="Background",StandardOutPath=str(support/'renew.log'),StandardErrorPath=str(support/'renew.log'))))
    subprocess.run(['launchctl','bootout',domain+'/'+label],capture_output=True)
    command('launchctl','bootstrap',domain,agent)
def profile(file):
    return plistlib.loads(command('security','cms','-D','-i',file))
def expiry(info):
    return int(info["ExpirationDate"].replace(tzinfo=dt.timezone.utc).timestamp())
def prepare_profiles():
    path=home/'Library/Developer/Xcode/UserData/Provisioning Profiles'
    archive=support/'OldProfiles'
    archive.mkdir(exist_ok=True)
    for file in path.glob("*.mobileprovision"):
        try: item=profile(file)
        except Exception: continue
        if item.get('Entitlements',{}).get('application-identifier') in [team+'.'+v for v in ids] and expiry(item)<time.time()+3*86400:
            shutil.move(str(file),str(archive/(str(int(time.time()))+'-'+file.name)))
def verify():
    command('codesign','--verify','--deep','--strict',target)
    dates=[]
    for path,bundle in zip([target,target/'PlugIns/QuietFilter.appex',target/'PlugIns/QuietCalls.appex'],ids):
        info=plistlib.loads((path/'Info.plist').read_bytes())
        ent=plistlib.loads(command('codesign','-d','--entitlements',':-',path))
        prov=profile(path/'embedded.mobileprovision')
        if info['CFBundleIdentifier']!=bundle or ent['application-identifier']!=team+'.'+bundle or device not in prov['ProvisionedDevices']:
            raise RuntimeError('identity')
        sms=team+'.'+group
        calls=team+'.'+appid+'.calls'
        groups=set(ent['keychain-access-groups'])
        if bundle!=ids[2]:
            if info.get('RulesGroup')!=sms or sms not in groups:
                raise RuntimeError('keychain')
            if (path/'Classifier.json').read_bytes() != (root/'Assets/Classifier.json').read_bytes():
                raise RuntimeError('model')
        if bundle!=ids[1]:
            if info.get('CallsGroup')!=calls or calls not in groups:
                raise RuntimeError('calls-keychain')
            if (path/'PhoneSeed.json').read_bytes() != (root/'Assets/PhoneSeed.json').read_bytes():
                raise RuntimeError('phone-seed')
        if (bundle==ids[1] and calls in groups) or (bundle==ids[2] and sms in groups):
            raise RuntimeError('isolation')
        points={ids[1]:'com.apple.identitylookup.message-filter',ids[2]:'com.apple.callkit.call-directory'}
        if bundle!=appid and info['NSExtension'].get('NSExtensionPointIdentifier')!=points[bundle]:
            raise RuntimeError('extension')
        dates.append(expiry(prov))
    return min(dates)
def fingerprint():
    h=hashlib.sha256()
    for folder in ['App','Filter','CallDirectory','PhoneCore','Shared','Config','Assets','QuietSMS.xcodeproj']:
        for file in sorted((root/folder).rglob('*')):
            if not file.is_file() or 'xcuserdata' in file.parts or file.name.startswith('.'):continue
            h.update(str(file.relative_to(root)).encode());h.update(file.read_bytes())
    return h.hexdigest()
def status(mode,**kwargs):
    data.update(kwargs)
    data.update(state=mode,updated_at=dt.datetime.now().astimezone().isoformat(timespec='seconds'))
    if data.get('installed_until'):
        data['expiration']=dt.datetime.fromtimestamp(data['installed_until']).astimezone().isoformat(timespec='seconds')
    update(state,data)
    print(data['updated_at'],mode,flush=True)
def renew():
    current = fingerprint()
    now = int(time.time())
    old=data.get('installed_until',0)
    if old>now+3*86400 and data.get('installed')==current:
        status("healthy",failures=0);return
    if data.get('pending')!=current or data.get('pending_until',0)<now+86400 or not target.exists():
        status('building',pending=None)
        prepare_profiles()
        with (support/'build.log').open('w') as f:
            result=subprocess.run(['xcodebuild','-project','QuietSMS.xcodeproj','-scheme','QuietSMS','-configuration','Release','-destination','generic/platform=iOS','-derivedDataPath',str(support/'DerivedData'),'-allowProvisioningUpdates','DEVELOPMENT_TEAM='+team,'CODE_SIGN_STYLE=Automatic','build'],cwd=root,stdout=f,stderr=subprocess.STDOUT,timeout=600)
        if result.returncode: raise RuntimeError("build")
        expiry_new=verify()
        if expiry_new < now+86400 or (data.get("installed")==current and expiry_new<=old):
            status('waiting_for_profile');return
        status('signed',pending=current,pending_until=expiry_new)
    due=verify()
    status('installing')
    receipt=support/'install.json'
    with (support/'install.log').open('w') as f:
        result=subprocess.run(['xcrun','devicectl','device','install','app','--device',device,'--timeout','110','--json-output',str(receipt),str(target)],stdout=f,stderr=subprocess.STDOUT,timeout=140)
    if result.returncode:
        raise RuntimeError('waiting_for_device')
    installed=json.loads(receipt.read_text())['result']['installedApplications']
    if not any(i['bundleID']==appid for i in installed): raise RuntimeError('receipt')
    status('installed',installed=current,installed_until=due,pending=None,pending_until=0,failures=0)
if __name__=='__main__':
    if 'setup' in sys.argv: setup();sys.exit()
    if 'status' in sys.argv: print(state.read_text());sys.exit()
    lock=(support/'run.lock').open('a')
    try: fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError: sys.exit()
    os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
    cfg=json.loads(config.read_text())
    team=cfg['team'];device=cfg['device']
    data=json.loads(state.read_text()) if state.exists() else {}
    try: renew()
    except Exception as exc:
        err=str(exc) if isinstance(exc,RuntimeError) else type(exc).__name__
        status(err,failures=data.get("failures",0)+1)
        if data["failures"] in (3,24,48):
            subprocess.run(["osascript","-e",'display notification "请检查 iPhone 连接与 Xcode 登录状态" with title "静笺续签暂未完成"'])
        sys.exit(1)
