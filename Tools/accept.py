"""macOS, Xcode 16+. Run from repository root."""
from pathlib import Path
import argparse, subprocess, json, shutil, re, time
from compare import compare

def run(*args):
    subprocess.run([str(x) for x in args],check=True)

def query(*args):
    return json.loads(subprocess.check_output(args))

def simulator(device):
    devices=query('xcrun','simctl','list','devices','available','-j')['devices']
    choices=[(tuple(map(int,key.split('iOS-')[1].split('-'))),d)
             for key,rows in devices.items() if 'iOS-' in key for d in rows
             if d['name']==device or d['udid']==device]
    if not choices: raise SystemExit('Install a simulator matching --device or pass its UDID')
    d=max(choices,key=lambda x:x[0])[1]
    if d['state']!='Booted': run('xcrun','simctl','bootstatus',d['udid'],'-b')
    return d['udid']

def export(bundle,out):
    path=out/'attachments'
    run('xcrun','xcresulttool','export','attachments','--path',bundle,'--output-path',path)
    for test in json.loads((path/'manifest.json').read_text()):
        for item in test['attachments']:
            m=re.search(r'NestShot-([A-Za-z]+)',item['suggestedHumanReadableName'])
            if m: shutil.copyfile(path/item['exportedFileName'],out/(m[1]+'.png'))

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--device',default='iPhone 16 Pro')
    ap.add_argument('--refs',type=Path,default=Path('Private'))
    ap.add_argument('--no-compare',action='store_true',help='Run interaction tests and collect PNGs at other sizes')
    args=ap.parse_args()
    out=Path('Artifacts')/time.strftime('%Y%m%d-%H%M%S')
    out.mkdir(parents=True)
    run('xcodegen','generate')
    udid=simulator(args.device)
    base=['xcodebuild','-project','ChatNest.xcodeproj','-scheme','ChatNest',
          '-destination','platform=iOS Simulator,id='+udid,'-derivedDataPath','DerivedData',
          '-parallel-testing-enabled','NO']
    run(*base,'build-for-testing')
    bundle=out/'Run.xcresult'
    failed=False
    try: run(*base,'test-without-building','-resultBundlePath',bundle)
    except subprocess.CalledProcessError: failed=True
    finally:
        if bundle.exists(): export(bundle,out)
    refs=dict(history='IMG_8803.PNG',quote='IMG_8805.PNG',drawer='IMG_8804.PNG',
              effort='IMG_8806.PNG',emptyDark='ref1.png',focusDark='ref2.png')
    missing=[]
    skipped=[]
    for layout,file in refs.items():
        actual=out/(layout+'.png')
        if not actual.exists():
            print('Missing attachment:',layout)
            failed=True
            continue
        if args.no_compare: continue
        if not (args.refs/file).exists():
            missing.append(file)
            continue
        if layout in ('focusDark','effort') and (out/(layout+'Mismatch.png')).exists():
            skipped.append(layout)
            print('Skipped keyboard-dependent measurement. Match reference keyboard height.')
            continue
        r=compare(args.refs/file,actual,layout,out/layout)
        print(layout,r['mae'],*r['suggestions'],sep='\n')
    print('Artifacts:',out,'Missing references:',missing,'Keyboard mismatch:',skipped)
    if failed: raise SystemExit('Functional tests failed or screenshots missing. Review Run.xcresult.')
    if missing: raise SystemExit('Visual references incomplete. Supply --refs or run --no-compare.')

if __name__=='__main__': main()
