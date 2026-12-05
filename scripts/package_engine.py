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
libraries = sorted((base / "orca-engine").rglob("*.a")) + sorted((base / "prefix/lib").rglob("*.a")) + sorted((base / "network").rglob("*.a"))
libraries = [p for p in libraries if "CMakeFiles" not in p.parts and ("_deps" not in p.parts or p.name in {"libmosquitto_static.a", "libcjson.a"})]
assert any(p.name == "libPlateBambuBridge.a" for p in libraries), "Build the engine first"
assert any(p.name == "libTabletBambooNetworking.a" for p in libraries), "Build Open Bamboo Networking first"
# Previous Bambu OCCT archives live directly in lib; Orca OCCT lives in lib/occt.
libraries = [p for p in libraries if not (p.parent == base / "prefix/lib" and p.name.startswith("libTK"))]
output = base / "libPlateBambu.a"
subprocess.run(["xcrun","libtool","-static","-o",str(output),*[str(p) for p in libraries]],check=True)
print(output)
