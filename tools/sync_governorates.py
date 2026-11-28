#!/usr/bin/env python3
"""Recopie la liste des villes (Dart) vers functions/src/governorates.ts.
À relancer après toute modification de lib/core/data/governorates.dart."""
import json, os, re
root = os.path.join(os.path.dirname(__file__), '..')
s = open(os.path.join(root, 'lib/core/data/governorates.dart'), encoding='utf-8').read()
m = {gid: re.findall(r"'([^']+)'", cities)
     for gid, cities in re.findall(r"Governorate\(\s*id: '([^']+)'.*?cities: \[(.*?)\]", s, re.S)}
assert len(m) == 24, len(m)
out = ("/**\n * Liste normalisée des villes par gouvernorat — miroir de\n"
       " * lib/core/data/governorates.dart (NFR-01). Généré par tools/sync_governorates.py.\n */\n"
       "export const GOVERNORATE_CITIES: Record<string, readonly string[]> = "
       + json.dumps(m, ensure_ascii=False, indent=2) + ";\n")
open(os.path.join(root, 'functions/src/governorates.ts'), 'w', encoding='utf-8').write(out)
print('ok', sum(len(v) for v in m.values()), 'villes')
