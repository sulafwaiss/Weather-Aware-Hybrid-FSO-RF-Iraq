#!/usr/bin/env python3
"""Check archived bytes without editing them or running the MATLAB analyses."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parent
manifest = json.loads((root/'FILE_MANIFEST_SHA256.json').read_text())
failures = []
for row in manifest['files']:
    path = root/row['path']
    if not path.is_file():
        failures.append({'path':row['path'],'error':'missing'})
        continue
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != row['sha256'] or path.stat().st_size != row['bytes']:
        failures.append({'path':row['path'],'error':'checksum/size mismatch'})
print(json.dumps({'files_checked':len(manifest['files']),
                  'passed':not failures,'failures':failures},indent=2))
raise SystemExit(1 if failures else 0)
