"""Recheck public phone-source snapshots without publishing raw number lists.
Usage: python3 audit.py [--output another-dir]  (requires requests and PyYAML)
Always writes to a new directory. No iPhone or personal inputs.
"""
import argparse, csv, hashlib, html, io, json, re, sqlite3, tarfile, tempfile
from collections import Counter
from contextlib import closing
from pathlib import Path

import requests
import yaml

HERE = Path(__file__).resolve().parent
manifest = json.loads((HERE / "sources.json").read_text(encoding="utf8"))


def require(ok, why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def get(url):
    with requests.get(url, stream=True, timeout=(10, 40)) as r:
        r.raise_for_status()
        data = bytearray()
        for chunk in r.iter_content(65536):
            data.extend(chunk)
            require(len(data) <= 20_000_000, 'Unexpected file size')
    return bytes(data)


def git_inputs():
    results = {}
    for key, rec in manifest["git"].items():
        print("Checking", key, flush=True)
        raw = get(rec['download'])
        if key == 'vc':
            # Hash the uncompressed data files in path order, not the tarball container.
            blobs = {}
            with tarfile.open(fileobj=io.BytesIO(raw),mode='r:gz') as tar:
                for item in tar:
                    if not item.name.endswith('.yaml') or '/data/' not in item.name:
                        continue
                    require(item.isfile() and item.size < 65536 and len(blobs)<500, 'Unexpected archive entry')
                    blobs['/'.join(item.name.split('/')[1:])] = tar.extractfile(item).read()
            digest = sha(''.join(k+':'+sha(blobs[k])+'\n' for k in sorted(blobs)).encode())
            results[key] = blobs
        else:
            results[key] = raw
            digest = sha(raw)
        require(digest == rec["sha256"], "Git input changed: " + key)
    return results


def bank_numbers(key, rec):
    raw = get(rec['source'])
    try:
        s = raw.decode('utf8')
    except UnicodeDecodeError:
        s = raw.decode('gb18030')
    s = re.sub(r'<(style|script)[^>]*>.*?</\1>', ' ', s, flags=re.I+re.S)
    text = html.unescape(re.sub(r'<[^>]+>', '\n', s))
    text = '\n'.join(' '.join(l.split()) for l in text.splitlines() if l.strip())
    if key == 'citi':
        left, right = '营销专线：','发电子邮件'
    elif key == 'psbc':
        left, right = '计划新增如下外呼电话号码：','如有上述电话'
    else:
        left, right = ('来电显示' if key=='abcut' else '服务号码'), '分行简介'
    require(left in text and right in text.split(left,1)[1], key+' page format changed')
    table = text.split(left,1)[1].split(right,1)[0]
    found = re.findall(r'(?<![0-9])[0-9]{5,12}(?![0-9])',table)
    require(len(found) == rec['rows'], key+' table changed; review manually')
    if key.startswith('ah') or key=='banksout3':
        require(all(re.fullmatch(r'05[56][0-9]{8,9}', n) for n in found),key)
    if key=='abcut':
        require(all(re.fullmatch(r'0755[0-9]{8}',n) for n in found),key)
    digest = sha('\n'.join(sorted(found)).encode())
    if rec.get("table_sha256"):
        require(rec["table_sha256"] == digest,key+' content changed; review manually')
    return set(found), digest


def norm(n):
    # Matching heuristic only. Do not treat this as an iOS dial-plan implementation.
    n = re.sub(r'[- ()]', '', str(n))
    if n.startswith('+') and not n.startswith('+86'):
        return None
    n = n.removeprefix('+86')
    if n.startswith('106') or not n.isdigit():
        return None
    return n.removeprefix('0')


def compare(data, banks, digests, out):
    cards = [yaml.safe_load(blob)['basic'] for blob in data['vc'].values()]
    fields = [v for c in cards for v in c.get('cellPhone',[])]
    nums = [v['number'] if isinstance(v,dict) else v for v in fields]
    vc = {norm(n) for n in nums} - {None}
    with tempfile.TemporaryDirectory() as folder:
        def load(key,sql):
            file=Path(folder)/(key+'.db')
            file.write_bytes(data[key])
            with closing(sqlite3.connect(file.as_uri()+'?mode=ro&immutable=1',uri=True)) as db:
                db.execute('PRAGMA trusted_schema=OFF')
                db.execute('PRAGMA query_only=ON')
                return db.execute(sql).fetchall()
        yellow = load('yp','select numeric_phone,call_category from numbers_directory where is_deleted=0')
        rows = load('marked','select number,type from phone_number')
        common_rows = load('common','select number from phone_number')
    mainland=[str(v)[2:] for v,c in yellow if str(v).startswith('86')]
    yp={norm(n) for n in mainland}-{None}
    raw_yp={n for n in mainland if not n.startswith('106')}
    common={norm(v) for (v,) in common_rows}-{None}
    marked={norm(n) for n,c in rows}-{None}
    rules=json.loads(data['ban'])['data']
    prefixes=[x['prefix'] for x in rules if x['role']=='ban' and x['prefix']]
    require(all(len(v)==3 and v.isdigit() for v in prefixes),'Prefix rules changed')
    def matches(n, length=False):
        return n[:3] in prefixes and (not length or
            ((not n.startswith('95') or len(n)==8) and (not n.startswith('400') or len(n)==10)))
    csv_rows=list(csv.DictReader(io.StringIO(data['lsan'].decode('utf-8-sig'))))
    catalogs={'vCards':vc, 'YellowPages':yp, 'common':common,'marked':marked}
    union=set.union(*catalogs.values())
    def counts(values):
        ns={norm(n) for n in values}
        return dict(total=len(values), **{k:len(ns & cat) for k,cat in catalogs.items()},
                    any_of_four=len(ns & union), prefix_only=sum(matches(n) for n in values),
                    length_aware=sum(matches(n,True) for n in values))
    with (HERE/'reference.csv').open(encoding='utf-8-sig') as f:
        probes=list(csv.DictReader(f))
    panel={r['号码'] for r in probes}
    require(len(panel)==len(probes)==38, 'Unexpected reference panel')
    with (out/'matches.csv').open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f)
        w.writerow(['分类','号码','机构或业务',*catalogs,'仅前三位','加长度条件','原文链接'])
        for r in probes:
            n=r['号码']
            w.writerow([r['分类'], n, r['机构或业务'],*[int(norm(n) in cat) for cat in catalogs.values()],
                        int(matches(n)),int(matches(n,True)),r['原文链接']])
    all_banks=set.union(*banks.values())
    marketing=set.union(*(v for k,v in banks.items() if k!='abcut'))
    stats={
        'snapshot_date': manifest['checked'],
        'vc':dict(cards=len(cards),phone_fields=len(nums),no_phone=sum(not c.get('cellPhone') for c in cards),
                  non_mainland_plus=sum(str(v).startswith('+') and not str(v).startswith('+86') for v in nums),
                  prefix106=sum(str(n).startswith('106') for n in nums),candidates=len(vc)),
        'yp':dict(active=len(yellow),categories=dict(Counter(c for n,c in yellow)),
                  starts86=len(mainland),candidates=len(yp),trunk0=sum(n.startswith('0') for n in mainland),
                  vc_raw_overlap=len(raw_yp & vc),vc_normalized_overlap=len(yp & vc)),
        'common':dict(rows=len(common_rows),candidates=len(common)),
        'marked':dict(rows=len(rows),unique_raw=len({v for v,c in rows}),
                      delivery_rows=sum(c in (6,8,10) for n,c in rows),
                      types=dict(Counter(c for n,c in rows)),candidate_keys=len(marked),
                      vc_overlap=len(vc & marked)),
        'lsan':dict(rows=len(csv_rows),examples=sum(r['reportedAt']=='0' and '示例' in r['note'] for r in csv_rows)),
        'prefix':dict(rules=len(rules),ban=len(prefixes),unique=len(set(prefixes))),
        'service_panel':counts(panel),
        'service_groups':{category:counts({r['号码'] for r in probes if r['分类']==category})
                          for category in dict.fromkeys(r['分类'] for r in probes)},
        'bank_table_digests':digests,
        'outbound_announcements':{k:counts(ns) for k,ns in banks.items()},
        'outbound_total':counts(all_banks),
        'outbound_explicit_marketing':counts(marketing),
        'outbound_overlaps':{a+' & '+b:len(banks[a]&banks[b]) for a in banks for b in banks if a<b and banks[a]&banks[b]},
        'vc_citi_labels':dict(Counter(x.get('label','') for x in fields if isinstance(x,dict)
                                      and norm(x['number']) in {norm(n) for n in banks['citi']})),
    }
    (out/'metrics.json').write_text(json.dumps(stats,ensure_ascii=False,indent=2,sort_keys=True)+'\n',encoding='utf8')
    for k in ('service_panel','outbound_total','outbound_explicit_marketing'):
        print(k,stats[k])


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=Path('recheck'))
    args=parser.parse_args()
    require(not args.output.exists(), 'Select a new output directory')
    data=git_inputs()
    banks, digests={}, {}
    for key,rec in manifest['banks'].items():
        print("Checking",rec['name'],flush=True)
        banks[key],digests[key]=bank_numbers(key,rec)
    args.output.mkdir(parents=True)
    compare(data,banks,digests,args.output)


if __name__=='__main__':
    main()
