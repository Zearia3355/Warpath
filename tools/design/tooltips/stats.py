import json,sys,re,collections
strip=lambda s:re.sub(r'\|T.*?\|t ?','<icon>',re.sub(r'\|r','',re.sub(r'\|c\w{8}','',s)))
O=sys.argv[1]
tips={}; none=collections.Counter(); dead=collections.Counter(); tot=0; wt=0
for c in ("Lethality-Starunner","Derelect-Armstrong"):
    d=json.load(open(f"{O}/{c}.json",encoding='utf-8'))
    for page,hits in d.items():
        for h in hits:
            tot+=1
            if h['tip']:
                wt+=1
                k=(c,tuple(strip(l['l'])+'|'+strip(l['r'] or '') for l in h['tip']))
                tips.setdefault(k,(h,page))
            else:
                none[(page if c[0]=='L' else 'D '+page,h['kind'] or h['tpl'],h['w'],h['h'],h['why'])]+=1
print('targets',tot,'with tip',wt,'distinct',len(tips))
gold=sum(h['gold'] for h,_ in tips.values()); print('gold edge',gold,'plain',len(tips)-gold)
title=collections.Counter(tuple(h['tip'][0]['c']) for h,_ in tips.values()); print('title colours',title.most_common(12))
hint=collections.Counter(); 
for h,_ in tips.values():
    for l in h['tip']:
        if strip(l['l']).startswith('Click') : hint[tuple(l['c'])]+=1
print('hint colours',hint)
print('hint inside text', sum(1 for h,_ in tips.values() if any('lick' in l['l'] and not strip(l['l']).startswith('Click') for l in h['tip'])))
print('anchors',collections.Counter(h['anchor'] for h,_ in tips.values()))
ln=sorted(((len(h['tip']),p,strip(h['tip'][0]['l'])) for h,p in tips.values()),reverse=True); print('longest',ln[:14]); print('over 12 lines',sum(1 for x in ln if x[0]>12))
one=[(p,strip(h['tip'][0]['l'])) for h,p in tips.values() if len(h['tip'])==1]; print('one-liners',one[:40])
allc=collections.Counter(tuple(l['c']) for h,_ in tips.values() for l in h['tip']); print('text colours',len(allc),allc.most_common(25))
print(); 
for k,v in none.most_common(400):
    if k[1] not in('art',) : print(k,v)
