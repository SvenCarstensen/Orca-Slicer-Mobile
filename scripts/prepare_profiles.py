#!/usr/bin/env python3
"""Resolve upstream inheritance/includes, keeping actual machine start/end G-code."""
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
PROFILES = ROOT / "Vendor/BambuStudio/resources/profiles/BBL"
OUT = ROOT / "app/assets/profiles"
OUT.mkdir(parents=True, exist_ok=True)
index = {}
for path in PROFILES.rglob("*.json"):
    try:
        value = json.loads(path.read_text())
        index[path.stem] = value
        if "name" in value: index[value["name"]] = value
    except (ValueError, KeyError): pass

def resolve(name, visited=()):
    if name in visited: raise ValueError(f"Cyclic preset inheritance: {name}")
    source = index[name]
    result = resolve(source["inherits"], (*visited, name)) if source.get("inherits") else {}
    for include in source.get("include", []): result.update(resolve(include, (*visited,name)))
    result.update({k:v for k,v in source.items() if k not in ["inherits", "include"]})
    return result

metadata = {}
for identifier, machine_name in [("p1s","Bambu Lab P1S"), ("x1c","Bambu Lab X1 Carbon"), ("a1","Bambu Lab A1"), ("a1mini","Bambu Lab A1 mini")]:
    machine = resolve(machine_name + " 0.4 nozzle")
    process_name = machine["default_print_profile"]
    filament_name = machine["default_filament_profile"][0]
    merged = {}
    for preset in [resolve(process_name), machine, resolve(filament_name)]: merged.update(preset)
    for key in ["type", "from", "instantiation", "setting_id", "filament_id", "compatible_printers", "compatible_printers_condition", "compatible_prints", "compatible_prints_condition", "description"]:
        merged.pop(key, None)
    merged.update({"name":"project_settings", "version":"02.09.02.62", "print_settings_id":process_name,
                   "printer_settings_id":machine_name + " 0.4 nozzle", "filament_settings_id":[filament_name]})
    assert merged.get("machine_start_gcode"), f"Missing start sequence: {identifier}"
    assert merged.get("machine_end_gcode"), f"Missing end sequence: {identifier}"
    (OUT / (identifier + ".json")).write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n")
    metadata[identifier] = {"machine":machine_name, "process":process_name, "filament":filament_name}
(OUT / "sources.json").write_text(json.dumps({"commit":"cf1945fdbcd4b12545b6c32d6d1bc220a032834e", "presets":metadata}, indent=2)+"\n")
print("Resolved four upstream print/filament/machine profiles")
