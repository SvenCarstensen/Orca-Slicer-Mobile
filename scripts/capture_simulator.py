#!/usr/bin/env python3
"""Capture the real simulator compositor at explicit integration-test markers."""
import argparse
from pathlib import Path
import subprocess
import time
p=argparse.ArgumentParser();p.add_argument('--device',required=True);p.add_argument('--log',type=Path,required=True);p.add_argument('--label',default='ipad');p.add_argument('--screens',nargs='+',default=['prepare','preview','device']);a=p.parse_args()
root=Path(__file__).resolve().parents[1]/'Artifacts/screenshots';root.mkdir(parents=True,exist_ok=True)
seen=set();deadline=time.monotonic()+240
while time.monotonic()<deadline:
    text=a.log.read_text(errors='replace') if a.log.exists() else ''
    for name in a.screens:
        if name in seen or f'CAPTURE_NATIVE:{name}' not in text:continue
        file=root/f'{a.label}-{name}.png'
        file.unlink(missing_ok=True)
        subprocess.run(['xcrun','simctl','io',a.device,'screenshot',str(file)],check=True,capture_output=True)
        seen.add(name);print(f'Captured {name}',flush=True)
    if len(seen)==len(a.screens):break
    time.sleep(.15)
else:raise SystemExit(f'Missing captures: {set(a.screens)-seen}')
