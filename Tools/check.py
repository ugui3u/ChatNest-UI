"""Portable preflight. Does not type-check Apple UI frameworks."""
from pathlib import Path
import os,subprocess,sys,yaml

def run(*args):
    subprocess.run(args,check=True)

root=Path(__file__).resolve().parents[1]
os.chdir(root)
spec=yaml.safe_load(Path('project.yml').read_text())
for name,target in spec['targets'].items():
    for src in target['sources']:
        if isinstance(src, dict):
            if src.get('buildPhase') == 'resources':
                if not Path(src['path']).exists(): raise FileNotFoundError(src['path'])
                continue
            src = src['path']
        if not list(Path(src).glob('*.swift')): raise ValueError(f'No source for {name}: {src}')
    for dep in target.get('dependencies',[]):
        assert dep['target'] in spec['targets']
files=[str(p) for folder in ['Core','App','Tests','UITests'] for p in Path(folder).glob('*.swift')]
run('swiftc','-frontend','-parse',*files)
test = ['swift', 'test']
if sys.platform == 'darwin':
    developer = Path(subprocess.check_output(['xcode-select', '-p'], text=True).strip())
    if developer.name == 'CommandLineTools':
        # Standalone CLT ships Swift Testing outside SwiftPM's default search paths.
        support = developer / 'Library/Developer'
        frameworks = support / 'Frameworks'
        test += ['--disable-xctest', '-Xswiftc', f'-F{frameworks}']
        for folder in (frameworks, support / 'usr/lib'):
            test += ['-Xlinker', '-rpath', '-Xlinker', str(folder)]
run(*test)
run(sys.executable,'Tools/test_compare.py')
run(sys.executable,'-m','compileall','-q','Tools')
print('Portable checks complete. Build ChatNest separately on macOS.')
