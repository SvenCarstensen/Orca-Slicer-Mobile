#!/usr/bin/env python3
"""Prepare an isolated upstream copy; the pinned submodule stays unmodified."""
from pathlib import Path
import re
import shutil

root = Path(__file__).resolve().parents[1]
upstream = root / "Vendor/BambuStudio"
destination = root / "Build/engine-source"
destination.mkdir(parents=True, exist_ok=True)
if not (destination / ".copied").exists():
    for folder in ["src", "cmake"]:
        shutil.copytree(upstream / folder, destination / folder, dirs_exist_ok=True)
    shutil.copy(upstream / "version.inc", destination / "version.inc")
    (destination / ".copied").touch()

# Keep the actual upstream source list; platform services are the only replacements.
original = (upstream / "src/libslic3r/CMakeLists.txt").read_text()
source_list = re.search(r"set\(lisbslic3r_sources\n(.*?)\n\)", original, re.S).group(1)
paths = [p.strip() for p in source_list.splitlines() if p.strip() and not p.lstrip().startswith("#")]
paths = [p for p in paths if p not in ["Log.cpp", "LogSink.cpp", "GCode/PostProcessor.cpp"]]
# This FFF app does not expose resin printing; avoid its OpenVDB dependency.
paths = [p for p in paths if not p.startswith("SLAPrint") and p not in ["SLA/Hollowing.cpp", "Format/SL1.cpp"]]
paths += ["CutSurface.cpp", "IntersectionPoints.cpp", "MeshBoolean.cpp", "TryCatchSignal.cpp", "Triangulation.cpp", "MacUtils.mm", "Format/ModelIO.mm"]
(destination / "sources.cmake").write_text("set(ENGINE_SOURCES\n" + "\n".join('  "${LIBDIR}/libslic3r/' + p + '"' for p in dict.fromkeys(paths)) + "\n)\n")

# Preserve line-number export, while excluding desktop child-process execution.
post = (upstream / "src/libslic3r/GCode/PostProcessor.cpp").read_text()
start = post.index("void gcode_add_line_number(")
end = post.index("// Returns true if a post-processing script", start)
(destination / "PostProcessorIOS.cpp").write_text('''#include "libslic3r/GCode/PostProcessor.hpp"
#include "libslic3r/Utils.hpp"
#include <boost/nowide/fstream.hpp>
#include <fstream>
#include <stdexcept>
namespace Slic3r {
''' + post[start:end] + '''
bool run_post_process_scripts(std::string &, bool, const std::string &, std::string &, const DynamicPrintConfig &config) {
    auto scripts = config.opt<ConfigOptionStrings>("post_process");
    if (scripts && !scripts->values.empty())
        throw std::runtime_error("External post-processing scripts are not supported on iPadOS.");
    return false;
}
}
''')
print("Prepared pinned Bambu engine sources for iPadOS")

# iPadOS exposes the current executable through dyld, not macOS libproc.
utils = (upstream / "src/libslic3r/utils.cpp").read_text()
utils = utils.replace('#include <libproc.h>', '#include <mach-o/dyld.h>')
old = '''\tchar pathbuf[PROC_PIDPATHINFO_MAXSIZE] = { 0 };
\tif (pid == 0) pid = ::getpid();
\tint ret = proc_pidpath(pid, pathbuf, sizeof(pathbuf));
\tif (ret <= 0) return {};
\tchar* p = pathbuf;'''
new = '''    if (pid != 0 && pid != ::getpid()) return {};
    uint32_t size = 0;
    _NSGetExecutablePath(nullptr, &size);
    std::vector<char> pathbuf(size);
    if (_NSGetExecutablePath(pathbuf.data(), &size) != 0) return {};
    char* p = pathbuf.data();'''
assert old in utils
utils = utils.replace(old, new)
(destination / "src/libslic3r/utils.cpp").write_text(utils)

# FFF ray casting shares drain-hole intersection geometry with the SLA code.
# Retain those exact upstream methods without OpenVDB's resin hollowing engine.
hollowing = (upstream / "src/libslic3r/SLA/Hollowing.cpp").read_text()
drain = hollowing[hollowing.index("indexed_triangle_set DrainHole::to_mesh()"):hollowing.index("void hollow_mesh(")]
(destination / "DrainHoles.cpp").write_text('''#include "libslic3r/SLA/Hollowing.hpp"
#include "libslic3r/SLA/IndexedMesh.hpp"
#include "libslic3r/SLA/SupportTreeMesher.hpp"
#include "libslic3r/TriangleMeshSlicer.hpp"
#include "libslic3r/ClipperUtils.hpp"
#include "libslic3r/Log.hpp"
namespace Slic3r { namespace sla {
''' + drain + '\n}}\n')
