#!/usr/bin/env python3
"""Fails if a translation key used in lib/ is missing, or en/sw maps differ."""
import re, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
src = (root / 'lib/core/strings.dart').read_text(encoding='utf8')
def block(name):
    m = re.search(r'const Map<String, String> %s = \{(.*?)\n\};' % name, src, re.S)
    return dict(re.findall(r"^  '((?:[^'\\]|\\.)*)': '((?:[^'\\]|\\.)*)',$", m.group(1), re.M))
en, sw = block('_en'), block('_sw')
bad = 0
for k in set(en) ^ set(sw):
    print('only in one language:', k); bad += 1
for k in en:
    a = set(re.findall(r'\{(\w+)\}', en[k])); b = set(re.findall(r'\{(\w+)\}', sw[k]))
    if a != b: print('placeholder mismatch:', k); bad += 1
used = set()
for f in (root / 'lib').rglob('*.dart'):
    if f.name == 'strings.dart': continue
    used |= set(re.findall(r"\bt\(\s*'([a-z0-9_]+)'", f.read_text(encoding='utf8')))
for k in sorted(used - set(en)):
    print('missing key:', k); bad += 1
print('keys:', len(en), 'used(static):', len(used))
sys.exit(1 if bad else 0)
