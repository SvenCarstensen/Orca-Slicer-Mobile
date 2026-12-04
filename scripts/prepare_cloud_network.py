#!/usr/bin/env python3
"""Reuse OBN cloud protocol helpers without its desktop Agent or global key cache."""
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]

def prepare():
    code = (ROOT / 'Vendor/OpenBambooNetworking/src/cloud_print.cpp').read_text()
    code = code[:code.index('\nint create_task(')]
    code = code.replace('#include "obn/agent.hpp"', '#include "CloudPrint.hpp"')
    code = code.replace('using obn::cloud::bbl_headers;', 'using tablet::cloud::headers;')
    code = code.replace('bbl_headers(', 'headers(')
    code = code.replace('obn::http::perform(', 'tablet::cloud::perform(')
    code = code.replace('obn::http::get_json(', 'tablet::cloud::getJson(')
    # Upstream diagnostics include presigned URLs and HTTP response bodies.
    # Keep only sanitized stage/code diagnostics on the tablet.
    silent = '\n'.join(f'#undef OBN_{level}\n#define OBN_{level}(...) ((void)0)' for level in ('DEBUG','INFO','WARN','ERROR'))
    code = code.replace('namespace obn {', silent + '\nnamespace obn {', 1)
    code += '\n} // anonymous namespace\n} // namespace obn\n'
    target = ROOT / 'Build/network-source/cloud_helpers.inc'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(code)

if __name__ == '__main__':
    prepare()
