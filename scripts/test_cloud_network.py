#!/usr/bin/env python3
"""Offline protocol/crypto tests. Generates disposable TEST keys; never uses Bambu credentials."""
import json
import subprocess
from pathlib import Path
from prepare_cloud_network import prepare, ROOT

build = ROOT / 'Build/cloud-tests'
build.mkdir(parents=True, exist_ok=True)

def run(*args, **kwargs):
    return subprocess.run([str(x) for x in args], check=True, **kwargs)

def openssl(*args):
    run('/opt/homebrew/bin/openssl', *args, cwd=build, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

prepare()
(build/'index').write_text('')
(build/'serial').write_text('1000\n')
(build/'ca.cnf').write_text('''[ca]
default_ca=issuer
[issuer]
database=index
serial=serial
new_certs_dir=.
certificate=ca.pem
private_key=ca-key.pem
default_md=sha256
default_days=3650
default_crl_days=30
policy=policy
[policy]
commonName=supplied
[leaf]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
''')
openssl('req','-x509','-newkey','rsa:2048','-nodes','-keyout','ca-key.pem','-out','ca.pem','-subj','/CN=Tablet TEST CA','-days','3650')
for name, start, end in [('leaf','20200101000000Z','20400101000000Z'),('expired','20200101000000Z','20210101000000Z')]:
    openssl('req','-newkey','rsa:2048','-nodes','-keyout',name+'-key.pem','-out',name+'.csr','-subj','/CN=Tablet TEST '+name)
    openssl('ca','-batch','-config','ca.cnf','-extensions','leaf','-in',name+'.csr','-out',name+'.pem','-notext','-startdate',start,'-enddate',end)
openssl('ca','-gencrl','-config','ca.cnf','-out','crl.pem')
openssl('ca','-config','ca.cnf','-revoke','leaf.pem')
openssl('ca','-gencrl','-config','ca.cnf','-out','revoked.pem')
fixture = {
    'certificate': (build/'leaf.pem').read_text() + (build/'ca.pem').read_text(),
    'privateKey': (build/'leaf-key.pem').read_text(),
    'crl': (build/'crl.pem').read_text(),
}
(build/'fixture.json').write_text(json.dumps(fixture))
# Integration test receives test-only strings at compile time, never release assets.
(build/'dart-defines.json').write_text(json.dumps({'CLOUD_TEST_SIGNING': json.dumps(fixture)}))
(build/'package.gcode.3mf').write_bytes(b'PK\x03\x04' + b'offline protocol fixture\0' * 128)
args = ['clang++','-std=c++17','-O1','-Wno-deprecated-literal-operator','-DABI_VERSION=0x020902','-DOBN_VERSION_STRING="02.09.02.99"']
for directory in ['Core/Networking','Vendor/OpenBambooNetworking/include','Build/network-source','Vendor/OrcaSlicer/deps_src','/opt/homebrew/opt/openssl@3/include']:
    args += ['-I', str(ROOT/directory)]
args += [str(ROOT/p) for p in ['Core/Networking/tests/cloud_print_test.cpp','Core/Networking/CloudPrint.cpp','Core/Networking/CloudCredentials.cpp','Vendor/OpenBambooNetworking/src/json_lite.cpp','Vendor/OpenBambooNetworking/tests/config_stub.cpp']]
args += ['-L/opt/homebrew/opt/openssl@3/lib','-lcrypto','-o',str(build/'cloud-tests')]
run(*args, cwd=ROOT)
run(build/'cloud-tests', build, cwd=ROOT)
