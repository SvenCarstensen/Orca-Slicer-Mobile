#!/usr/bin/env python3
"""Validate emitted Bambu archives, including the firmware's G-code checksum."""
import argparse
import hashlib
import json
from pathlib import Path
import xml.etree.ElementTree as ET
import zipfile
p=argparse.ArgumentParser()
p.add_argument('directory',type=Path,nargs='?',default=Path(__file__).resolve().parents[1]/'Artifacts/print-packages')
a=p.parse_args()
results={}
for path in sorted(a.directory.glob('*.gcode.3mf')):
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None, path.name
        gcode=archive.read('Metadata/plate_1.gcode')
        digest=archive.read('Metadata/plate_1.gcode.md5').decode().strip()
        assert hashlib.md5(gcode).hexdigest()==digest.lower(), f'{path.name}: G-code checksum'
        ET.fromstring(archive.read('Metadata/slice_info.config'))
        settings=json.loads(archive.read('Metadata/project_settings.config'))
        assert b'G1 ' in gcode and b' E' in gcode, path.name
        results[path.name]={'bytes':path.stat().st_size,'gcodeBytes':len(gcode),'printer':settings['printer_model'],'md5Verified':True}
assert results,'No print packages found'
(a.directory.parent/'package-validation.json').write_text(json.dumps(results,indent=2)+'\n')
print(f'{len(results)} archives: ZIP integrity, slice metadata and G-code checksums valid.')
