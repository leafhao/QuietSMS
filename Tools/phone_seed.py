"""Rebuild private, label-only baseline from the pinned institutional sources."""
import csv, json, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

root = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(root / 'Docs/PhoneSources'))
import audit

m = audit.manifest
items = []
with open(audit.HERE / 'reference.csv', encoding='utf-8-sig') as f:
    for r in csv.DictReader(f):
        items.append(dict(id='hotline-' + r['号码'], name=r['机构或业务'], date=m['checked'],
                          category=r['分类'], source=r['原文链接'], numbers=[r['号码']]))

def fetch(key):
    r = m['banks'][key]
    values, _ = audit.bank_numbers(key, r)
    return dict(id=key, name=r['name'], date=r['date'], source=r['source'],
                category='分期业务' if key=='abcut' else '营销专线', numbers=sorted(values))

with ThreadPoolExecutor(max_workers=4) as pool:
    items.extend(pool.map(fetch, m['banks']))
for row in items[38:]:
    print(row['id'],len(row['numbers']),row['numbers'][:3])
audit.require(len(set(n for r in items for n in r['numbers']))==1511, 'Review new baseline')
(root/'Assets/PhoneSeed.json').write_text(json.dumps(dict(checked=m['checked'],sources=items),
    ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')
