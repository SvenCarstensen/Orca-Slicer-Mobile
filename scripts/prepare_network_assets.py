#!/usr/bin/env python3
"""Bundle public printer trust anchors and exact dependency license texts."""
from pathlib import Path
import subprocess
import shutil
ROOT=Path(__file__).resolve().parents[1]
assets=ROOT/'app/assets'
(assets/'cert').mkdir(exist_ok=True)
(assets/'cert/printer.cer').write_bytes(subprocess.check_output(['git','-C',str(ROOT/'Vendor/BambuStudio'),'show','HEAD:resources/cert/printer.cer']))
(assets/'licenses/OpenBambooNetworking-AGPL-3.0.txt').write_bytes((ROOT/'Vendor/OpenBambooNetworking/LICENSE').read_bytes())
sdk=next(s for s in ['iphonesimulator','iphoneos'] if (ROOT/f'Build/{s}/network/_deps/cjson-src/LICENSE').exists())
licenses=[('OpenSSL 3.5.10',ROOT/'Build/dependency-sources/OpenSSL/LICENSE.txt'),('Eclipse Mosquitto 2.1.2',ROOT/f'Build/{sdk}/network/_deps/eclipse_mosquitto-src/LICENSE.txt'),('cJSON 1.7.18',ROOT/f'Build/{sdk}/network/_deps/cjson-src/LICENSE')]
(assets/'licenses/Networking-Dependencies.txt').write_text('\n\n'.join(name+'\n'+'='*70+'\n'+path.read_text() for name,path in licenses))

shutil.copyfile(ROOT / "Vendor/OpenBambooNetworking/resources/cacert.pem", ROOT / "app/assets/cert/cloud-ca.pem")
