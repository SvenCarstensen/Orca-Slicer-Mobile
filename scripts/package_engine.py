#!/usr/bin/env python3
"""Combine the port and its static dependencies, without platform executables."""
import argparse
from pathlib import Path
import subprocess
ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--sdk", choices=["iphoneos","iphonesimulator"], required=True)
args = parser.parse_args()
base = ROOT / "Build" / args.sdk
libraries = sorted((base / "engine").rglob("*.a")) + sorted((base / "prefix/lib").rglob("*.a"))
libraries = [p for p in libraries if "CMakeFiles" not in p.parts]
assert any(p.name == "libPlateBambuBridge.a" for p in libraries), "Build the engine first"
output = base / "libPlateBambu.a"
subprocess.run(["xcrun","libtool","-static","-o",str(output),*[str(p) for p in libraries]],check=True)
print(output)
