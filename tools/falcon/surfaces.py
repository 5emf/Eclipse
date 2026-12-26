"""Seamless panel and equipment textures, generated at build time."""
import io
import random
from PIL import Image, ImageDraw

# Units per tile. Zero fits a single image to the face.
tiles={'armor':14,'mechanical':0,'pad':5,'ribs':6,'screen':0,'caution':0,'deck':14}

def surface(name):
    rng=random.Random(name)
    image=Image.new('RGB',(256,256),'#d8d6d1')
    ink=ImageDraw.Draw(image)
    def grey(g): return (g,g,g)
    def rivet(x,y):
        ink.ellipse((x-2,y-2,x+2,y+2),fill=grey(97))
        ink.point((x,y+1),fill=grey(242))
    def plate(x,y,w,h):
        ink.rectangle((x,y,x+w-1,y+h-1),fill=grey(77))
        ink.rectangle((x+1,y+1,x+w-2,y+h-2),fill=grey(181))
        ink.rectangle((x+2,y+2,x+w-2,y+h-2),fill=grey(rng.randint(208,249)))
        ink.line((x+2,y+2,x+w-2,y+2),fill=grey(255))
        for u in [x+6,x+w-7]:
            for v in [y+6,y+h-7]: rivet(u,v)
    if name=='armor':
        for cell in [(0,0,94,152),(94,0,162,78),(94,78,162,74),(0,152,169,104),(169,152,87,104)]:
            plate(*cell)
        for i in range(7):
            ink.rectangle((118,21+i*6,175,23+i*6),fill=grey(78))
        ink.rounded_rectangle((22,31,73,103),6,outline=grey(99),width=2)
        ink.rectangle((30,42,66,52),fill=grey(159))
        ink.rectangle((120,165,150,173),fill=(174,99,81))
        for x in [111,126,139,190,202,213]:
            ink.line((x,76,x,100+rng.randrange(30)),fill=grey(167),width=2)
        for i in range(380):
            x,y=rng.randrange(256),rng.randrange(256)
            ink.line((x,y,x+rng.randint(-3,6),y+rng.randint(0,3)),fill=grey(rng.choice([177,239,187,167])))
    if name=='mechanical':
        ink.rectangle((0,0,255,255),fill=grey(53))
        for x in [8,136]:
            for y in [8,128]:
                plate(x,y,111,114)
                ink.rectangle((x+12,y+13,x+95,y+98),fill=grey(60))
                for j in range(7):
                    a=y+18+j*11
                    ink.rectangle((x+17,a,x+90,a+7),fill=grey(rng.randrange(103,169)))
                    ink.line((x+17,a,x+90,a),fill=grey(246),width=2)
        for x in [121,249]:
            ink.line((x,0,x,255),fill=grey(224),width=5)
    if name=='pad':
        for i in range(2):
            for j in range(2):
                for v,c in enumerate([73,87,126,165,196,220,232,239]):
                    x,y=i*128+v,j*128+v
                    ink.rounded_rectangle((x,y,x+127-2*v,y+127-2*v),18-v,fill=grey(c))
                ink.rounded_rectangle((x+7,y+7,x+106,y+106),9,outline=grey(190))
                rivet(x+56,y+56)
    if name=='ribs':
        for i in range(16):
            y=i*16
            ink.rectangle((0,y,255,y+9),fill=grey(92))
            ink.line((0,y+9,255,y+9),fill=grey(255),width=2)
            for x in [13,128,243]: rivet(x,y+5)
    if name=='deck':
        for i in range(2):
            for j in range(2):
                x,y=i*128,j*128
                plate(x,y,128,128)
                ink.rounded_rectangle((x+10,y+10,x+118,y+118),8,outline=grey(125),width=3)
                for n in range(7):
                    for m in range(2):
                        u,v=x+20+m*48,y+18+n*14
                        ink.rounded_rectangle((u,v,u+39,v+7),3,fill=grey(101))
                        ink.line((u,v+8,u+39,v+8),fill=grey(245))
    if name=='screen':
        ink.rectangle((0,0,255,255),fill='#081724',outline='#799598',width=6)
        for n in range(10):
            ink.line((12,15+n*21,243,15+n*21),fill='#1a404c')
        for n in range(4):
            ink.ellipse((16+n*12,37+n*12,143-n*12,164-n*12),outline='#4fbdc7',width=2)
        ink.line((81,20,81,183),fill='#94ecff',width=2)
        ink.line((11,101,155,101),fill='#94ecff',width=2)
        for n in range(12):
            ink.rectangle((164,21+n*14,rng.randint(183,239),26+n*14),fill='#ffbd6c' if n%3==1 else '#5fecf9')
        for n in range(26):
            ink.rectangle((14+n*9,rng.randint(194,225),18+n*9,236),fill='#ffb655' if n>18 else '#77e4ea')
    if name=='caution':
        ink.rectangle((0,0,255,255),fill='#292925')
        for x in range(-32,256,32):
            ink.polygon([(x,255),(x+16,255),(x+48,0),(x+32,0)],fill='#e6ad53')
    if name not in ('screen','caution'):
        for i in range(12000):
            x,y=rng.randrange(256),rng.randrange(256)
            d=rng.randrange(-25,12)
            ink.point((x,y),fill=tuple(max(0,min(255,c+d)) for c in image.getpixel((x,y))))
    data=io.BytesIO()
    image.quantize(32,dither=Image.Dither.NONE).save(data,format='PNG',optimize=True)
    return data.getvalue()
