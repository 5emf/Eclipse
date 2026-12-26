"""Bake transparent 4x4 flipbooks from the preview's procedural fields."""
from math import sin,cos,pi
from pathlib import Path
import random
import numpy as np
from PIL import Image,ImageDraw,ImageFilter

root=Path(__file__).resolve().parents[1]/'assets/exclusive'
rng=np.random.default_rng(9)
noise=sum(np.array(Image.fromarray(rng.normal(0,1,(n,n)).astype('f')).resize((512,512),Image.Resampling.BICUBIC))*0.76**i
          for i,n in enumerate((5,11,22,60,135,360)))

def sphere(n,t,side):
    y,x=np.mgrid[-n//2:n//2,-n//2:n//2].astype('f')/(n*.315)
    phase=t*2*pi*(side or 1)
    u=x*cos(phase)+y*sin(phase)
    v=y*cos(phase)-x*sin(phase)
    field=noise[((v*104+256+35*np.sin(4*u+phase))%512).astype(int),
                ((u*104+256+45*np.cos(3*v-phase))%512).astype(int)]
    d=np.hypot(x,y)
    b=d+.035*field
    edge=np.exp(-((b-.93)*9)**2)
    band=y+.29*np.sin(x*2+phase+.8*y)+.075*field
    cloud=np.exp(-((band+.48)*4)**2)+np.exp(-((band-.53)*5)**2)
    f=(.18+.13*field+.97*cloud+.33*edge)*np.clip(1.04-b,0,1)**.24+.37*edge+.13*np.exp(-d*d*.7)
    if not side:
        f+=1.51*np.exp(-d*d*3)
    col,hot,base={
        -1:([302,6,68],[140,83,201],[62,1,31]),
        1:([1,144,332],[62,176,205],[0,19,90]),
        0:([117,24,241],[175,178,201],[57,2,83])}[side]
    color=base+np.maximum(0,f[...,None])*col+np.maximum(0,f[...,None]-.65)*hot
    alpha=np.clip((1.07-b)*8,0,1)
    glow=np.exp(-((d-.93)*4)**2)*.63
    color+=((1-alpha)*glow)[...,None]*col
    alpha=np.maximum(alpha,glow)*np.clip((1.55-d)*8,0,1)
    im=Image.fromarray(np.dstack([color,alpha*255]).clip(0,255).astype('uint8'))
    pen=ImageDraw.Draw(im)
    for i in range(142):
        a=i*2.399+phase*(1+i%3)
        r=n*.315*(.66+.75*((i*.618+t)%1))
        pen.point((n/2+r*cos(a),n/2+r*sin(a)),(254,207,255,205))
    return im

for name,side,size in [('red',-1,192),('blue',1,192),('violet',0,128)]:
    sheet=Image.new('RGBA',(size*4,size*4))
    for k in range(16):
        f=sphere(size,k/16,side)
        sheet.paste(f,(k%4*size,k//4*size))
    sheet.quantize(256,method=Image.Quantize.FASTOCTREE).save(root/(name+'.png'),optimize=True)
