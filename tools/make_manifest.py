#!/usr/bin/env python3
"""Builds version.json (printed to stdout) and the GitHub release notes (--notes-out)."""
import argparse
import datetime
import json

p = argparse.ArgumentParser()
for a in ('name', 'code', 'apk', 'repo', 'tag', 'sha', 'size', 'package', 'release', 'notes-out'):
    p.add_argument('--' + a, required=True)
x = p.parse_args()

rel = json.load(open(x.release, encoding='utf-8'))
notes = [str(n) for n in rel.get('notes', []) if str(n).strip()]
out = {
    'package': x.package,
    'versionCode': int(x.code),
    'versionName': x.name,
    'minVersionCode': int(rel.get('minVersionCode', 0)),
    'mandatory': bool(rel.get('mandatory', False)),
    'apkUrl': 'https://github.com/%s/releases/download/%s/%s' % (x.repo, x.tag, x.apk),
    'sha256': x.sha,
    'size': int(x.size),
    'publishedAt': datetime.date.today().isoformat(),
    'releaseNotes': notes,
}
with open(getattr(x, 'notes_out'), 'w', encoding='utf-8') as f:
    f.write('## Fawri %s\n\n' % x.name + '\n'.join('- ' + n for n in notes) + '\n')
print(json.dumps(out, ensure_ascii=False, indent=2))
