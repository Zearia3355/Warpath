#!/usr/bin/env python3
"""The campaign page's bookmark ribbon (Art/book/bookmark.tga; ChronCampaigns.lua, MARK).

    python tools/art/bookmark.py

A 256 x 256 sheet at twice the canvas size: cells of 32 x 112 canvas px, each a ribbon 96 long
with a swallowtail foot and its shadow. Red silk with the gilt star, plain linen, red silk.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import random, math
random.seed(7)
K=8; CW,CH=32,112          # canvas px of a cell
def cell(col,length,mark):
    W,H=CW*K,CH*K
    m=Image.new('L',(W,H),0); d=ImageDraw.Draw(m)
    x0,x1=5*K,25*K; y1=length*K
    pts=[(x0,0),(x1,0)]
    for i in range(0,41): pts.append((x1+math.sin(i/40*3.0)*0.7*K, i/40*y1))
    pts.append(((x0+x1)/2+0.4*K,y1-9*K))
    for i in range(40,-1,-1): pts.append((x0+math.sin(i/40*3.0)*0.7*K, i/40*y1))
    d.polygon(pts,fill=255)
    out=Image.new('RGBA',(W,H),(0,0,0,0))
    sh=Image.new('L',(W,H),0); sh.paste(m,(int(1.6*K),int(2.2*K))); sh=sh.filter(ImageFilter.GaussianBlur(1.8*K)).point(lambda v:int(v*0.55))
    out=Image.merge('RGBA',[Image.new('L',(W,H),v) for v in (38,20,6)]+[sh])
    silk=Image.new('RGB',(W,H)); p=silk.load()
    warp=[random.gauss(0,1) for _ in range(W)]
    for x in range(W):
        t=(x-x0)/(x1-x0)
        fold=0.80+0.26*math.exp(-((t-0.36)/0.22)**2)-0.10*max(0,t-0.75)/0.25
        for y in range(H):
            s=fold+0.012*warp[x//4*4%W]+0.02*math.sin(y/(9.0*K)+t*2)
            if y<7*K: s*=0.45+0.55*y/(7*K)
            p[x,y]=tuple(max(0,min(255,int(c*s))) for c in col)
    out.paste(silk,(0,0),m)
    o=ImageDraw.Draw(out); edge=tuple(int(c*0.42) for c in col)+(255,)
    o.line(pts[2:]+[pts[0]],fill=edge,width=int(0.9*K),joint='curve')
    if mark:   # a gilt four-pointed star, the book's lozenge drawn out
        cx,cy=15.3*K,(length-25)*K
        def star(r,ri): return [(cx+(r if i%2==0 else ri)*K*math.sin(i*math.pi/4),cy-(r if i%2==0 else ri)*K*math.cos(i*math.pi/4)) for i in range(8)]
        o.polygon(star(8.2,2.9),fill=(70,30,6,255)); o.polygon(star(6.9,2.3),fill=(214,162,66,255)); o.polygon(star(4.0,1.4),fill=(240,200,104,255))
    return out.resize((CW*2,CH*2),Image.LANCZOS)
sheet=Image.new('RGBA',(256,256),(0,0,0,0))
sheet.paste(cell((158,30,20),96,True),(0,0)); sheet.paste(cell((172,132,78),96,False),(64,0)); sheet.paste(cell((158,30,20),96,False),(128,0))
sheet.save(Path(__file__).resolve().parents[2] / 'Art' / 'book' / 'bookmark.tga', compression='tga_rle')
