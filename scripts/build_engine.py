#!/usr/bin/env python3
"""Reproducible, isolated iPadOS builds of Bambu Studio's real C++ engine."""
import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "Vendor/BambuStudio"
CACHE = ROOT / "Build/downloads"
SOURCES = ROOT / "Build/dependency-sources"
TOOLS = ROOT / ".tools/bin"

def run(args, *, cwd=None, env=None, log=None):
    args = [str(x) for x in args]
    subprocess.run(args, cwd=cwd, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)

def recipe(name):
    source = (UPSTREAM / "deps" / name / (name + ".cmake")).read_text()
    if name == "MPFR":
        return ("https://www.mpfr.org/mpfr-3.1.6/mpfr-3.1.6.tar.bz2", "cf4f4b2d80abb79e820e78c8077b6725bbbb4e8f41896783c899087be0e94068")
    if name == "Assimp":
        return ("https://github.com/assimp/assimp/archive/refs/tags/v5.4.3.tar.gz",
                "66dfbaee288f2bc43172440a55d0235dfc7bf885dda6435c038e8000e79582cb")
    url = re.search(r'\bURL\s+"?(https?://[^\s"\)]+)', source).group(1)
    digest = re.search(r'SHA256[= ]([0-9a-fA-F]{64})', source).group(1).lower()
    return url, digest

PACKAGES = ["Boost", "TBB", "Cereal", "GMP", "MPFR", "CGAL", "NLopt", "libnoise", "FREETYPE", "OCCT", "OpenCV", "Assimp", "PNG"]
PATCHES = {
    "GMP": ["0001-GMP_GCC15.patch", "0002-GMP_arm64_avoid_x18_reserved_on_darwin.patch"],
    "CGAL": ["0001-clang19.patch"],
    "OCCT": ["0001-OCCT-fix.patch"],
    "OpenCV": ["0001-OpenCV-fix.patch", "0002-clang19-macos.patch"],
    "Assimp": ["0001-FBX-fix-negative-TypedIndex-OOB.patch", "0002-glTF1-fix-index-accessor-type-confusion-OOB.patch"],
    "PNG": ["0002-clang19-macos.patch"],
}

def fetch(name):
    url, digest = recipe(name)
    CACHE.mkdir(parents=True, exist_ok=True)
    archive = CACHE / (name + (".zip" if url.endswith(".zip") else ".tar.gz"))
    if not archive.exists() or hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
        print(f"Downloading {name}", flush=True)
        partial = archive.with_suffix(archive.suffix + ".partial")
        with urllib.request.urlopen(url, timeout=120) as response, partial.open("wb") as out:
            shutil.copyfileobj(response, out)
        if hashlib.sha256(partial.read_bytes()).hexdigest() != digest:
            raise RuntimeError(f"SHA256 mismatch: {name}")
        partial.replace(archive)
    destination = SOURCES / name
    if not (destination / ".ipad-prepared").exists():
        temporary = SOURCES / (name + ".extract")
        if temporary.exists(): shutil.rmtree(temporary)
        temporary.mkdir(parents=True)
        if archive.suffix == ".zip":
            with zipfile.ZipFile(archive) as z: z.extractall(temporary)
        else:
            with tarfile.open(archive) as t: t.extractall(temporary, filter="data")
        entries = list(temporary.iterdir())
        if len(entries) != 1: raise RuntimeError(f"Unexpected source archive: {name}")
        if destination.exists(): shutil.rmtree(destination)
        entries[0].rename(destination)
        temporary.rmdir()
        for patch in PATCHES.get(name, []):
            run(["patch", "-p1", "--forward", "-i", UPSTREAM / "deps" / name / patch], cwd=destination)
        (destination / ".ipad-prepared").write_text(digest)
    return name

OPTIONS = {
    "Boost": ["BOOST_INCLUDE_LIBRARIES=system;filesystem;thread;locale;regex;date_time;iostreams;nowide", "BOOST_CONTEXT_ARCHITECTURE=arm64", "BOOST_CONTEXT_ABI=aapcs", "BOOST_LOCALE_ENABLE_ICU=OFF", "BOOST_LOCALE_ENABLE_ICONV=OFF", "BOOST_IOSTREAMS_ENABLE_ZSTD=OFF", "BOOST_IOSTREAMS_ENABLE_LZMA=OFF", "BOOST_IOSTREAMS_ENABLE_BZIP2=OFF"],
    "TBB": ["TBB_TEST=OFF", "TBB_STRICT=OFF", "TBBMALLOC_BUILD=ON", "TBB_BUILD_SHARED=OFF"],
    "Cereal": ["JUST_INSTALL_CEREAL=ON", "SKIP_PERFORMANCE_COMPARISON=ON"],
    "GMP": ["--enable-cxx", "--disable-assembly"],
    "MPFR": [],
    "CGAL": ["WITH_GMP=ON", "WITH_MPFR=ON", "CGAL_HEADER_ONLY=ON"],
    "NLopt": ["NLOPT_PYTHON=OFF", "NLOPT_OCTAVE=OFF", "NLOPT_MATLAB=OFF", "NLOPT_GUILE=OFF", "NLOPT_SWIG=OFF", "NLOPT_TESTS=OFF"],
    "libnoise": [],
    "FREETYPE": ["FT_DISABLE_ZLIB=FALSE", "FT_DISABLE_BZIP2=TRUE", "FT_DISABLE_PNG=TRUE", "FT_DISABLE_HARFBUZZ=TRUE", "FT_DISABLE_BROTLI=TRUE"],
    "OCCT": ["BUILD_LIBRARY_TYPE=Static", "USE_TK=OFF", "USE_TBB=OFF", "USE_FFMPEG=OFF", "USE_VTK=OFF", "BUILD_DOC_Overview=OFF", "BUILD_MODULE_Draw=OFF", "BUILD_MODULE_Visualization=OFF", "BUILD_MODULE_ApplicationFramework=OFF", "BUILD_MODULE_FoundationClasses=OFF", "BUILD_MODULE_ModelingAlgorithms=OFF", "BUILD_MODULE_ModelingData=OFF", "INSTALL_DIR_LAYOUT=Unix", "USE_FREETYPE=ON"],
    "OpenCV": ["BUILD_LIST=core,imgcodecs,imgproc,world", "BUILD_opencv_world=ON", "BUILD_opencv_apps=OFF", "BUILD_opencv_objc=OFF", "BUILD_opencv_objc_bindings_generator=OFF", "BUILD_opencv_python2=OFF", "BUILD_opencv_python3=OFF", "BUILD_JAVA=OFF", "BUILD_TESTS=OFF", "BUILD_PERF_TESTS=OFF", "BUILD_EXAMPLES=OFF", "WITH_IPP=OFF", "WITH_ITT=OFF", "WITH_OPENCL=OFF", "WITH_FFMPEG=OFF", "WITH_AVFOUNDATION=OFF", "WITH_LAPACK=OFF", "WITH_EIGEN=OFF", "WITH_OPENEXR=OFF", "WITH_OPENJPEG=OFF", "WITH_JASPER=OFF", "WITH_WEBP=OFF", "WITH_JPEG=OFF", "WITH_TIFF=OFF", "WITH_PROTOBUF=OFF", "BUILD_PNG=OFF", "BUILD_ZLIB=OFF", "BUILD_JPEG=OFF", "ENABLE_PRECOMPILED_HEADERS=OFF", "OPENCV_SKIP_PYTHON_LOADER=ON"],
    "Assimp": ["ASSIMP_BUILD_TESTS=OFF", "ASSIMP_BUILD_SAMPLES=OFF", "ASSIMP_BUILD_ASSIMP_TOOLS=OFF", "ASSIMP_INSTALL_PDB=OFF", "ASSIMP_NO_EXPORT=ON", "ASSIMP_BUILD_ALL_IMPORTERS_BY_DEFAULT=OFF", "ASSIMP_BUILD_GLTF_IMPORTER=ON", "ASSIMP_BUILD_OBJ_IMPORTER=ON", "ASSIMP_BUILD_FBX_IMPORTER=ON", "ASSIMP_BUILD_ZLIB=OFF", "ASSIMP_WARNINGS_AS_ERRORS=OFF"],
    "PNG": ["PNG_SHARED=OFF", "PNG_TESTS=OFF", "PNG_TOOLS=OFF", "PNG_ARM_NEON=off", "CMAKE_C_FLAGS=-DPNG_ARM_NEON_OPT=0"],
}
OPTIONS["OpenCV"] += ["BUILD_opencv_highgui=OFF", "WITH_QUIRC=OFF", "WITH_ADE=OFF", "BUILD_APPS_LIST="]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sdk", choices=["iphoneos", "iphonesimulator"], default="iphonesimulator")
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--deps-only", action="store_true")
    parser.add_argument("--only", nargs="*")
    args = parser.parse_args()
    env = os.environ.copy()
    env["PATH"] = str(TOOLS) + os.pathsep + env["PATH"]
    env["ZERO_AR_DATE"] = "1"
    base = ROOT / "Build" / args.sdk
    prefix = base / "prefix"
    logs = base / "logs"
    logs.mkdir(parents=True, exist_ok=True)
    sdk = subprocess.check_output(["xcrun", "--sdk", args.sdk, "--show-sdk-path"], text=True).strip()
    common = ["-G", "Ninja", "-DCMAKE_SYSTEM_NAME=iOS", f"-DCMAKE_OSX_SYSROOT={sdk}", "-DCMAKE_OSX_ARCHITECTURES=arm64", "-DCMAKE_OSX_DEPLOYMENT_TARGET=18.0", "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_POLICY_VERSION_MINIMUM=3.5", "-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY", "-DCMAKE_POSITION_INDEPENDENT_CODE=ON", "-DCMAKE_CXX_STANDARD=17", "-DCMAKE_CXX_FLAGS=-Wno-deprecated-declarations", "-DBUILD_SHARED_LIBS=OFF", "-DBUILD_TESTING=OFF", f"-DCMAKE_INSTALL_PREFIX={prefix}", f"-DCMAKE_PREFIX_PATH={prefix}", "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH"]
    packages = args.only or PACKAGES
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        list(pool.map(fetch, packages))
    # CMake 4 validates source_group TREE containment; Boost 1.84 also lists locale.hpp.
    locale_cmake = SOURCES / "Boost/libs/locale/CMakeLists.txt"
    if locale_cmake.exists():
        text = locale_cmake.read_text()
        text = text.replace('TREE "${CMAKE_CURRENT_SOURCE_DIR}/include/boost/locale"', 'TREE "${CMAKE_CURRENT_SOURCE_DIR}/include"')
        locale_cmake.write_text(text)
    world_cmake = SOURCES / "OpenCV/modules/world/CMakeLists.txt"
    if world_cmake.exists():
        text = world_cmake.read_text().replace('if(APPLE)', 'if(APPLE AND COMMAND ocv_highgui_configure_target)')
        world_cmake.write_text(text)
    # PNG precedes OpenCV; FreeType precedes OpenCASCADE.
    ordered = ["Boost", "TBB", "Cereal", "GMP", "MPFR", "CGAL", "NLopt", "libnoise", "FREETYPE", "PNG", "OCCT", "OpenCV", "Assimp"]
    for name in ordered:
        if name not in packages: continue
        build = base / name
        marker = build / ".installed"
        fingerprint = hashlib.sha256(json.dumps([recipe(name), common, OPTIONS[name]], sort_keys=True).encode()).hexdigest()
        if marker.exists() and marker.read_text() == fingerprint: continue
        logfile = logs / (name + ".log")
        print(f"Building {name} for {args.sdk}; log: {logfile}", flush=True)
        with logfile.open("w") as log:
            if name in ["GMP", "MPFR"]:
                build.mkdir(parents=True, exist_ok=True)
                target = "arm64-apple-ios18.0" + ("-simulator" if args.sdk == "iphonesimulator" else "")
                flags = f"-target {target} -isysroot {sdk} -O2 -fPIC"
                native_env = dict(env, CC="clang", CXX="clang++", CFLAGS=flags, CXXFLAGS=flags, LDFLAGS=flags)
                extra = [f"--with-gmp={prefix}"] if name == "MPFR" else []
                run([SOURCES / name / "configure", "--host=aarch64-apple-darwin", "--build=aarch64-apple-darwin24", f"--prefix={prefix}", "--disable-shared", "--enable-static", *OPTIONS[name], *extra], cwd=build, env=native_env, log=log)
                run(["make", f"-j{args.jobs}"], cwd=build, env=native_env, log=log)
                run(["make", "install"], cwd=build, env=native_env, log=log)
            else:
                run([TOOLS / "cmake", "-S", SOURCES / name, "-B", build, *common, *["-D" + x for x in OPTIONS[name]]], env=env, log=log)
                run([TOOLS / "cmake", "--build", build, "--parallel", args.jobs], env=env, log=log)
                run([TOOLS / "cmake", "--install", build], env=env, log=log)
        marker.write_text(fingerprint)
        print(f"Installed {name}", flush=True)
    if args.deps_only: return
    # Boost's component install omits unrelated header-only libraries (geometry,
    # pool, polygon, spirit) used directly by the slicing sources.
    for include_dir in (SOURCES / "Boost/libs").glob("*/include"):
        shutil.copytree(include_dir, prefix / "include", dirs_exist_ok=True)
    run([TOOLS / "python3", ROOT / "scripts/prepare_sources.py"], env=env)
    with (logs / "engine.log").open("w") as log:
        run([TOOLS / "cmake", "-S", ROOT / "Core", "-B", base / "engine", *common], env=env, log=log)
        run([TOOLS / "cmake", "--build", base / "engine", "--parallel", args.jobs], env=env, log=log)
    print(f"Engine built for {args.sdk}", flush=True)

if __name__ == "__main__":
    main()
