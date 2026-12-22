import json,sys,re
d=json.load(open(sys.argv[1],encoding='utf-8'))
strip=lambda s:re.sub(r'\|T.*?\|t ?','<icon>',re.sub(r'\|r','',re.sub(r'\|c\w{8}','',s)))
last=None
for page,hits in d.items():
    if len(sys.argv)>2 and not re.search(sys.argv[2],page): continue
    sig=json.dumps(hits)
    if sig==last: print('##',page,'(same as above)'); continue
    last=sig
    print('##',page)
    seen={}
    for h in hits:
        t=[ (strip(l['l'])+(' || '+strip(l['r']) if l['r'] else '')) for l in h['tip']]
        shape=(h['kind'],h['tpl'],h['w'] if h['kind']=='' else round(h['w']/30),h['h'], len(t)>0, h['anchor'])
        seen.setdefault(shape,[]).append((h,t))
    for k,v in seen.items():
        h,_=v[0]
        ex=max(v,key=lambda e:len(e[1]))
        print(f"  [{k[0] or '-'}|{k[1]}] n={len(v)} {h['w']}x{h['h']}@{ex[0]['x']},{ex[0]['y']} click={ex[0]['click']} {ex[0]['anchor']} text={strip(ex[0]['text'])[:50]!r}{' ERR '+h['err'][:90] if h['err'] else ''}")
        for l in ex[1]: print('        ',l[:170])
