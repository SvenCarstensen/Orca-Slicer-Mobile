#!/usr/bin/env python3
"""Build the LAN components of Open Bamboo Networking for iPad (no desktop plugin)."""
import argparse
import os
from pathlib import Path
import subprocess
ROOT = Path(__file__).resolve().parents[1]
SSL_COMMIT = '938b2b47eb2a7c2d12fd0f23aa14b560249883ca' # OpenSSL 3.5.10

def run(args, **kw):
    subprocess.run([str(x) for x in args], check=True, **kw)

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--sdk', choices=['iphoneos','iphonesimulator'], required=True)
    p.add_argument('--jobs', type=int, default=8)
    a = p.parse_args()
    src = ROOT/'Build/dependency-sources/OpenSSL'
    if not src.exists():
        run(['git','clone','--depth','1','--branch','openssl-3.5.10','https://github.com/openssl/openssl.git',src])
    actual = subprocess.check_output(['git','-C',str(src),'rev-parse','HEAD'],text=True).strip()
    if actual != SSL_COMMIT: raise RuntimeError('Unexpected OpenSSL source commit')
    base = ROOT/'Build'/a.sdk
    prefix = base/'prefix'
    build = base/'OpenSSL'
    build.mkdir(parents=True,exist_ok=True)
    if not (build/'.installed').exists():
        target = 'iossimulator-arm64-xcrun' if a.sdk=='iphonesimulator' else 'ios64-xcrun'
        arch = 'arm64-apple-ios18.0' + ('-simulator' if a.sdk=='iphonesimulator' else '')
        run(['perl',src/'Configure',target,'no-shared','no-tests','no-apps','no-module','no-legacy',f'--prefix={prefix}','--libdir=lib',f'-target {arch}'],cwd=build)
        run(['make',f'-j{a.jobs}'],cwd=build)
        run(['make','install_sw'],cwd=build)
        (build/'.installed').write_text(SSL_COMMIT)
    # Reuse the upstream LAN print helpers; omit Agent's desktop/cloud dispatch.
    code=(ROOT/'Vendor/OpenBambooNetworking/src/print_job.cpp').read_text()
    cut=code.index('\nnamespace obn {\n', code.index('} // namespace obn::print_job'))
    generated=ROOT/'Build/network-source'
    generated.mkdir(parents=True,exist_ok=True)
    # Configurable port keeps loopback tests unprivileged; production defaults to 990.
    code=code[:cut].replace('cfg.port     = p.use_ssl_for_ftp ? 990 : 21;', 'cfg.port     = bs_ftp_port;')
    (generated/'print_job_lan.cpp').write_text('extern thread_local int bs_ftp_port;\n'+code)
    cmake=ROOT/'.tools/bin/cmake'
    sdk=subprocess.check_output(['xcrun','--sdk',a.sdk,'--show-sdk-path'],text=True).strip()
    env=dict(os.environ,PATH=str(ROOT/'.tools/bin')+os.pathsep+os.environ['PATH'])
    run([cmake,'-S',ROOT/'Core/Networking','-B',base/'network','-G','Ninja','-DCMAKE_SYSTEM_NAME=iOS',f'-DCMAKE_OSX_SYSROOT={sdk}','-DCMAKE_OSX_ARCHITECTURES=arm64','-DCMAKE_OSX_DEPLOYMENT_TARGET=18.0','-DCMAKE_BUILD_TYPE=Release',f'-DCMAKE_PREFIX_PATH={prefix}',f'-DOPENSSL_ROOT_DIR={prefix}','-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY'],env=env)
    run([cmake,'--build',base/'network','--parallel',a.jobs],env=env)
if __name__=='__main__': main()
