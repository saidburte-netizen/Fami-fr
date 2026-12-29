#!/usr/bin/env python3
"""Generate assets/seed/catalog.json and supabase/seed.sql from one source of truth.

Usage: python3 tool/generate_seed.py
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import seed_catalog as cat  # noqa: E402
import seed_diagnostics as diag  # noqa: E402
import seed_guides as guides  # noqa: E402
from seed_common import TS, CHECKPOINT, gate, basics_outcome  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


# ----------------------------------------------------------------------------- validation
def _walk_paths(nodes, node_id="start", seen_flags=frozenset(), path=()):
    node = nodes[node_id]
    flags = set(seen_flags)
    if node.get("checkpoint"):
        flags.add(node["checkpoint"])
    path = path + (node_id,)
    if node["type"] == "outcome":
        yield node, flags, path
        return
    opts = node.get("options") or []
    if not opts:
        raise ValueError(f"question node {node_id} has no options")
    for opt in opts:
        nxt = opt["next"]
        if nxt not in nodes:
            raise ValueError(f"node {node_id} points to missing node {nxt}")
        if nxt in path:
            raise ValueError(f"cycle detected at {nxt} in path {path}")
        yield from _walk_paths(nodes, nxt, flags, path)


def validate(procedures):
    for p in procedures:
        nodes = p["tree"]["nodes"]
        nodes["start"] = gate(p["initial_checks"])
        nodes["o_basics"] = basics_outcome(p["initial_checks"])
        flash_outcomes = 0
        outcomes = 0
        for outcome, flags, path in _walk_paths(nodes):
            outcomes += 1
            if outcome.get("requires_flash"):
                flash_outcomes += 1
                if CHECKPOINT not in flags:
                    raise ValueError(f"{p['slug']}: flash outcome reached before basic checks: {outcome['title']}")
        if not p["initial_checks"]:
            raise ValueError(f"{p['slug']}: missing initial checks")
        p["_stats"] = (outcomes, flash_outcomes)

    proc_ids = [p["id"] for p in diag.PROCEDURES]
    assert len(proc_ids) == len(set(proc_ids)), "duplicate procedure ids"
    slugs = {g["slug"] for g in guides.GUIDES}
    assert len(slugs) == len(guides.GUIDES), "duplicate guide slugs"
    aliases = {
        "stuck-on-logo-triage": "bootloop-triage",
        "no-usb-detection-triage": "adb-not-detected",
        "usb-c-port-replacement-decision": "usb-c-port-inspection",
        "bootloader-unlock-policy": "firmware-compatibility-check",
        "no-charging-triage": "usb-c-port-inspection",
        "battery-problems-triage": "battery-drain-adb",
        "black-screen-triage": "black-screen-screenshot-test",
        "display-problems-triage": "display-after-replacement",
        "completely-dead-triage": "liquid-damage-first-response",
    }
    for g in guides.GUIDES:
        normalized = []
        for rel in g["related_slugs"]:
            rel = aliases.get(rel, rel)
            if rel == g["slug"]:
                continue
            if rel not in slugs:
                raise ValueError(f"guide {g['slug']} has unknown related slug {rel}")
            if rel not in normalized:
                normalized.append(rel)
        g["related_slugs"] = normalized[:4]
    proc_names = {p["marketing_name"] for p in cat.PROCESSORS}
    for d in cat.DEVICES:
        for name in d["_processors"]:
            if name not in proc_names:
                raise ValueError(f"device {d['model_name']} references unknown processor {name}")
    cat_names = {c["slug"] for c in diag.DIAGNOSTIC_CATEGORIES}
    for p in diag.PROCEDURES:
        if p["category_slug"] not in cat_names:
            raise ValueError(f"procedure {p['slug']} references unknown category")


def build_catalog():
    device_processors = []
    devices = []
    for d in cat.DEVICES:
        processors = d["_processors"]
        devices.append({k: v for k, v in d.items() if k != "_processors"})
        for i, name in enumerate(processors):
            device_processors.append({
                "device_id": d["id"], "processor_id": cat.PROC_ID[name], "is_primary": i == 0,
                "processor_name": name, "device_name": d["model_name"],
            })

    procedures = []
    for p in diag.PROCEDURES:
        nodes = p["tree"]["nodes"]
        tree = {"start": "start", "nodes": nodes}
        procedures.append({
            "id": p["id"], "category_id": p["category_id"], "slug": p["slug"], "title": p["title"],
            "summary": p["summary"], "difficulty": p["difficulty"], "possible_causes": p["possible_causes"],
            "initial_checks": p["initial_checks"], "diagnostic_steps": p["diagnostic_steps"],
            "software_steps": p["software_steps"], "hardware_steps": p["hardware_steps"],
            "required_tools": p["required_tools"], "risks": p["risks"], "next_steps": p["next_steps"],
            "red_flags": p["red_flags"], "decision_tree": tree, "updated_at": p["updated_at"],
        })

    guide_steps = []
    repair_guides = []
    for g in guides.GUIDES:
        gg = {k: v for k, v in g.items() if k != "steps"}
        repair_guides.append(gg)
        guide_steps.extend(g["steps"])

    catalog = {
        "schema_version": 1,
        "catalog_version": "1.0.0",
        "generated_at": TS,
        "brands": cat.BRANDS,
        "processors": cat.PROCESSORS,
        "devices": devices,
        "device_processors": device_processors,
        "firmware": cat.FIRMWARE,
        "firmware_download_sources": cat.FIRMWARE_DOWNLOAD_SOURCES,
        "drivers": cat.DRIVERS,
        "servicing_tools": cat.SERVICING_TOOLS,
        "tool_compatibility": cat.TOOL_COMPATIBILITY,
        "diagnostic_categories": diag.DIAGNOSTIC_CATEGORIES,
        "diagnostic_procedures": procedures,
        "repair_guides": repair_guides,
        "repair_guide_steps": guide_steps,
        "fault_codes": diag.FAULT_CODES,
        "announcements": guides.ANNOUNCEMENTS,
        "application_settings": guides.APPLICATION_SETTINGS,
        "unlocking_workflows": cat.UNLOCKING_WORKFLOWS,
    }
    return catalog


# ----------------------------------------------------------------------------- SQL rendering
def sql_literal(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, (list, dict)):
        return "'" + json.dumps(v, ensure_ascii=False).replace("'", "''") + "'::jsonb"
    return "'" + str(v).replace("'", "''") + "'"


TABLES = [
    ("brands", ["id", "name", "country", "website", "updated_at"], "id"),
    ("processors", ["id", "vendor_group", "vendor", "family", "marketing_name", "model_number", "architecture", "process_nm", "gpu", "release_year", "summary", "identification_procedure", "usb_modes", "diagnostic_procedure", "recovery_procedure", "known_errors", "compatibility_warnings", "docs_url", "updated_at"], "id"),
    ("devices", ["id", "brand_id", "model_name", "model_numbers", "codename", "release_year", "launch_os", "notes", "verified", "updated_at"], "id"),
    ("device_processors", ["device_id", "processor_id", "is_primary"], None),
    ("firmware", ["id", "brand_id", "device_id", "brand_name", "model_name", "codename", "region", "android_version", "build_number", "firmware_version", "source_type", "source_name", "source_url", "file_size_bytes", "checksum", "checksum_algorithm", "compatibility_notes", "release_notes", "published_at", "verification_status", "verified", "updated_at"], "id"),
    ("firmware_download_sources", ["id", "brand_name", "title", "url", "source_type", "description", "verified", "updated_at"], "id"),
    ("drivers", ["id", "name", "category", "vendor", "supported_os", "description", "installation_steps", "official_url", "compatibility", "troubleshooting", "android_installable", "updated_at"], "id"),
    ("servicing_tools", ["id", "name", "vendor", "category", "description", "official_url", "license", "platforms", "authorized_channels_only", "notes", "updated_at"], "id"),
    ("tool_compatibility", ["id", "tool_id", "processor_id", "notes"], "id"),
    ("diagnostic_categories", ["id", "slug", "name", "description", "icon", "sort_order", "updated_at"], "id"),
    ("diagnostic_procedures", ["id", "category_id", "slug", "title", "summary", "possible_causes", "initial_checks", "diagnostic_steps", "software_steps", "hardware_steps", "required_tools", "difficulty", "risks", "next_steps", "red_flags", "decision_tree", "updated_at"], "id"),
    ("repair_guides", ["id", "slug", "title", "category", "brand_name", "model_name", "processor", "symptoms", "tools_required", "warnings", "difficulty", "overview", "related_slugs", "tags", "updated_at"], "id"),
    ("repair_guide_steps", ["id", "guide_id", "step_order", "title", "body", "warning"], "id"),
    ("fault_codes", ["id", "code", "brand_name", "category", "description", "causes", "resolution", "severity", "updated_at"], "id"),
    ("announcements", ["id", "title", "body", "severity", "active", "published_at", "expires_at"], "id"),
    ("application_settings", ["key", "value", "description", "is_public", "updated_at"], "key"),
]


def render_sql(catalog):
    lines = [
        "-- Phone Master Pro seed data (generated by tool/generate_seed.py - do not edit by hand).",
        "-- Reference data only: no user-owned rows are inserted here.",
        "-- Idempotent: safe to re-run; existing rows are left untouched.",
        "begin;",
        "",
    ]
    total = 0
    for table, cols, conflict in TABLES:
        rows = catalog[table]
        lines.append(f"-- {table} ({len(rows)} rows)")
        for row in rows:
            vals = ", ".join(sql_literal(row.get(c)) for c in cols)
            col_sql = ", ".join(cols)
            if conflict:
                lines.append(f"insert into public.{table} ({col_sql}) values ({vals}) on conflict ({conflict}) do nothing;")
            else:
                lines.append(f"insert into public.{table} ({col_sql}) values ({vals}) on conflict do nothing;")
            total += 1
        lines.append("")
    lines.append("commit;")
    lines.append("")
    return "\n".join(lines), total


def main():
    validate(diag.PROCEDURES)
    catalog = build_catalog()
    json_path = os.path.join(ROOT, "assets", "seed", "catalog.json")
    os.makedirs(os.path.dirname(json_path), exist_ok=True)
    # Strip internal fields that are not part of the public JSON schema.
    public = dict(catalog)
    public["processors"] = [{k: v for k, v in p.items() if not k.startswith("_")} for p in catalog["processors"]]
    public["device_processors"] = [{k: v for k, v in dp.items() if k in ("device_id", "processor_id", "is_primary")} for dp in catalog["device_processors"]]
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(public, f, ensure_ascii=False, indent=1, sort_keys=False)
        f.write("\n")
    sql, total = render_sql(catalog)
    sql_path = os.path.join(ROOT, "supabase", "seed.sql")
    with open(sql_path, "w", encoding="utf-8") as f:
        f.write(sql)

    print("Seed generated:")
    for table, cols, _ in TABLES:
        print(f"  {table:28s} {len(catalog[table]):3d} rows")
    print(f"  {'unlocking_workflows':28s} {len(catalog['unlocking_workflows']):3d} rows (bundled JSON only)")
    print(f"  total SQL rows: {total}")
    print("Diagnostic trees:")
    for p in diag.PROCEDURES:
        outcomes, flash = p["_stats"]
        print(f"  {p['slug']:30s} outcomes={outcomes:2d} flash_recommending={flash}")
    print(f"JSON: {json_path} ({os.path.getsize(json_path) // 1024} KB)")
    print(f"SQL:  {sql_path} ({os.path.getsize(sql_path) // 1024} KB)")


if __name__ == "__main__":
    main()
