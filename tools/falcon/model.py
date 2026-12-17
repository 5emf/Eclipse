"""Falcon master model. Studs, right-handed Y-up, bow along -Z.
All positions, including door leaves, are in the ship's local reference frame.
"""
from dataclasses import dataclass
from math import cos, sin, radians
import numpy as np

# Warm ceramic paint, oxidised metal, leather, indicator lights.
ivory, bone, stone, alloy = 'c8c2b3','dfdbca','a69f93','83817c'
steel, graphite, void = '56585a','36383b','151b21'
rust, brass, saddle, sand = '964638','bc9054','80503d','c0a27c'
sky, gold, mint, glass = '7edaff','ffc577','5ad4b0','193d50'
palette = [ivory,bone,ivory,stone,ivory,ivory,bone,ivory,stone,ivory,alloy,ivory,stone]

def T(x=0,y=0,z=0):
    a=np.eye(4)
    a[:3,3]=x,y,z
    return a

def spin(a,i,j):
    b=T()
    s,c=sin(radians(a)),cos(radians(a))
    b[i,i]=b[j,j]=c
    b[i,j],b[j,i]=-s,s
    return b

def X(a): return spin(a,1,2)
def Y(a): return spin(a,2,0)
def Z(a): return spin(a,0,1)

@dataclass
class Part:
    group: str
    name: str
    frame: np.ndarray
    size: tuple
    color: str
    solid: bool=False
    tex: str=''
    face: str='Top'
    mat: str='Metal'
    light: int=0
    cylinder: bool=False

parts=[]
group='Hull'
def box(name,at,size,color,*args,**kwargs):
    assert min(size)>0 and len(size)==3
    parts.append(Part(group,name,at,size,color,*args,**kwargs))

def disk(name,at,d,h,color,*args,**kwargs):
    box(name,at@Z(90),(h,d,d),color,*args,cylinder=True,**kwargs)

def glow(at,size,c,reach=0,name='Guide lamp'):
    box(name,at,size,c,mat='Neon',light=reach)

def paint(index):
    return palette[index%len(palette)]

def hull():
    global group
    group='Hull'
    disk('Pressure deck',T(0,-1.5),192,3,alloy,True,'deck','Right')
    disk('Keel',T(0,-4.3),168,3.2,steel,True)
    disk('Ventral well',T(0,-6),47,3,stone)
    group='Roof'
    disk('Headliner',T(0,14.5),192,2,alloy,True,'pad','Left')
    disk('Mantle',T(0,16.8),156,3.2,stone)
    disk('Mantle',T(0,19.2),105,3,stone)
    # Full side cutouts for the boarding ramp and the angled cockpit corridor.
    for i in range(64):
        at=Y(-5.625*i)
        gap=i in (7,8,9,15,16,17)
        group='Hull'
        if not gap:
            box('Pressure wall',at@T(0,6.75,-94.7),(9.45,13.7,2.4),graphite,True,'pad','Back')
            box('Waist',at@T(0,6.5,-96),(9.55,11,1.5),void)
            if 22<=i<=42:
                glow(at@T(0,6.6,-97),(9.6,6.6,1),sky,name='Ion exhaust')
                box('Baffle',at@T(4.5,6.6,-97.8),(.55,8,1.8),steel)
                for j in [-1,1]:
                    box('Drive trim',at@T(0,6.6+j*4,-97),(9.6,1,2.4),alloy)
            else:
                for j in [-1,0,1]:
                    box('Equipment rack',at@T(j*3,6.5,-97),(2.4,4+(i+2*j)%5,2.2),paint(i+j) if i%3 else steel,False,'mechanical','Front')
        for h in [-1.6,14.8]:
            group='Roof' if h>0 else 'Hull'
            box('Rim guard',at@T(0,h,-95.7),(9.65,3,5.6),paint(i),False,'armor','Front')
        # Tapered upper hull made of five rings of shallow sloped plates.
        for j in range(5):
            r=89-j*15
            panel=at@T(0,16.65+j*2.25,-r)@X(-8.53)
            w=(r+7.75)*.0984
            color=rust if (i,j) in {(5,1),(5,2),(12,0),(28,1),(45,0),(46,0),(49,3),(58,1),(61,2),(2,4)} else paint(3*i+7*j)
            box('Hull plating',panel,(w,1.95,15.35),color,False,'armor')
            group='Panel details'
            box('Scored joint',panel@T(0,1,7.21),(w*.89,.075,.22),steel)
            if (i+j)%3==0:
                box('Scab plate',panel@T(.08*w,1.15,(i*j)%6-3),(.61*w,.35,4+j%2),paint(i+j),False,'armor')
            if (i+3*j)%7==1:
                box('Vent bay',panel@T(0,1.27,-3),(w*.65,.54,5),void)
                for k in range(4):
                    box('Heat sink',panel@T(0,1.64,-4.8+k*1.2),(w*.62,.4,.49),alloy)
            group='Roof'
    # Side docking tube and the corresponding raised starboard boarding trunk.
    for s in (-1,1):
        axis=Y(-90*s)
        box('Access spine',axis@T(0,21,-59)@X(-7),(22,5,78),stone,False,'armor')
        for i in range(6):
            box('Spine cap',axis@T(0,22.7+1.26*i,-91+i*10)@X(-7),(20,1,9.8),paint(5+i),False,'armor')
        for x in (-1,1):
            box('Trench',axis@T(x*11.7,21.4,-57)@X(-7),(1.5,2.5,76),graphite)
    group='Hull'
    for x,d,c in [(-98,23,alloy),(-101,20,steel),(-103,15,ivory),(-105,12,graphite)]:
        disk('Port docking collar',T(x,6,0)@Z(90),d,3,c)
    for i in range(12):
        box('Docking clamp',T(-103,6,0)@X(i*30)@T(0,9,0),(2,3,2),stone)
    # Landing stabilizers on the underside.
    for x,z in [(-57,33),(57,33),(-45,-39),(45,-39),(0,64)]:
        at=T(x,-6,z)
        disk('Landing socket',at,17,2,graphite)
        for side in (-1,1):
            disk('Hydraulic leg',at@T(4*side,-3,0)@Z(side*18),2.8,7,alloy)
        box('Landing shoe',at@T(0,-6,0),(16,2,10),steel,False,'ribs')

def forks():
    global group
    group='Mandibles'
    for s in (-1,1):
        # Straight inner channel with sloping outer rails.
        for i in range(17):
            w,z=40-i*1.6,-79-6*i
            inset=[34,28,17][i] if i<3 else 0
            w-=inset
            at=T(s*(17+inset+w/2),6,z)
            box('Fork core',at,(w,12,6.1),steel)
            box('Chin',at@T(0,-6.6,0),(w+.6,1.8,6),stone)
            box('Fork cap',at@T(0,7,0),(w+.5,2.7,6),paint(7*i),False,'armor')
            box('Service strip',at@T(-s*w*.26,8.52,0),(w*.27,.4,5.76),rust if i in (6,7) else alloy,False,'mechanical')
            box('Gusset',at@T(-s*w/2,0,0),(1.5,8,3),alloy)
        rail=T(s*44.5,6.4,-127)@Y(s*14.93)
        box('Outboard brace',rail,(3.4,14.8,104),stone)
        box('Recess',rail@T(s*1.8,0,0),(.8,10,103),void)
        for i in range(-14,15):
            box('Outboard block',rail@T(s*2.6,0,3.5*i),(1.4,5+i%5,2.4),paint(i))
        for x,z,d in [(38,-97,15),(33,-121,13),(28,-154,11)]:
            at=T(x*s,15,z)
            disk('Maintenance collar',at,d,1.1,alloy)
            disk('Maintenance pit',at@T(0,.75),d-1.7,.6,void)
            for j in (-1,0,1):
                disk('Pipe',at@T(j*2.36,1.25,0)@X(90),1.3,d-3,steel if j else brass)
        glow(T(23.5*s,6,-178.32),(8,1.4,.85),gold,name='Headlamp')
    box('Forward bay',T(0,9,-105),(30,13,26),alloy,False,'mechanical','Front')
    box('Tow socket',T(0,9,-118),(21,6,1.5),void)
    for i in range(-3,4):
        box('Tow bar',T(i*2.9,9,-119),(1.7,4.4,1.8),steel)
    group='Roof'
    beam=T(0,21.1,-70)@X(-6.6)
    box('Axial fairing',beam,(30,7.4,98),stone,False,'armor')
    for i in range(-6,7):
        box('Hatch',beam@T(0,4,7.38*i),(16,1.1,7.2),paint(i),False,'armor')
    for s in [-1,1]:
        box('Raceway',beam@T(s*10,3.9,0),(4,.8,95),graphite)
        box('Power bus',beam@T(s*10,4.4,0),(1.7,1.2,95),alloy)
        for j in range(-6,7):
            box('Clamp',beam@T(s*10,5,j*7.2),(4.7,.6,1),ivory)
        box('Strake',beam@T(s*14,4,0),(3,2.8,98),ivory,False,'armor')

def fittings():
    global group
    group='Roof'
    for i in range(-3,4):
        box('Aft casing',T(i*11,22.6,51)@X(7),(10.9,6.2,72),paint(i),False,'armor')
    for j in [-1,1]:
        box('Rear trench',T(j*41,19.9,49)@X(7),(5,6,58),graphite,False,'mechanical')
        for k in range(12):
            box('Drive fin',T(j*41,26-k*.54,24+k*4.4)@X(7),(6.6,1.2,1.6),stone)
    for z in [39,63]:
        for i in [-1,0,1]:
            at=T(i*21,26.8-(z-39)*.123,z)@X(7)
            disk('Heat exchanger',at,18,1.6,alloy)
            disk('Exhaust port',at@T(0,.9),15.7,.5,void)
            for j in range(-4,5):
                box('Exhaust grille',at@T(j*1.6,1.35,0),(.65,.44,15-j*j*.38),steel)
            disk('Fan hub',at@T(0,1.6),4,.8,alloy)
    for d,y,h,c in [(47,26,5.5,ivory),(32,29.1,1.5,alloy),(26,30,2,graphite),(20,31.25,1.8,stone),(12,32.5,1,glass)]:
        disk('Gunner station',T(0,y),d,h,c)
    for j in range(12):
        box('Canopy rib',Y(j*30)@T(0,33.1,-3),(.5,.44,6.3),ivory)
        box('Turret slot',Y(j*30)@T(0,28.8,-19),(2.1,.32,5),alloy)
    gun=Y(12)@X(6)
    for x in [-3.2,3.2]:
        for h in [30.3,32.9]:
            disk('Barrel',gun@T(x,h,-22)@X(90),1.32,24,graphite)
            disk('Recoil sleeve',gun@T(x,h,-14)@X(90),2.5,9,steel)
            disk('Muzzle',gun@T(x,h,-34)@X(90),2.2,3,alloy)
    # Offset dish with a doubly inclined feed and radial ribs.
    disk('Antenna turntable',T(-54,23,-25),18,6,steel)
    for x in [-4,4]:
        box('Yoke',T(-54+x,30,-25)@X(-15),(3,13,3.5),alloy)
    dish=T(-54,36,-26)@Y(28)@X(-57)
    disk('Reflector',dish,27,1.4,alloy)
    for i in range(24):
        rib=dish@Y(i*15)
        box('Reflector panel',rib@T(0,1.8,-9.4)@X(12),(4.2,1,12.4),paint(i),False,'armor')
        box('Spoke',rib@T(0,2.45,-8.6)@X(12),(.34,.47,13.8),steel)
    disk('Feed mast',dish@T(0,5),1.3,10,graphite)
    disk('Receiver',dish@T(0,10),3.5,2,stone)

def console(at,w=12):
    box('Instrument base',at@T(0,1.45),(w,2.9,3),graphite,True,'mechanical','Back')
    panel=at@T(0,3.4)@X(27)
    box('Panel',panel,(w,.64,4),void)
    for i in [-1,0,1]:
        box('Telemetry',panel@T(i*w*.312,.34,-.66),(w*.28,.13,1.94),ivory,False,'screen',mat='Neon')
        for j in [-1,0,1]:
            glow(panel@T(i*w*.31+j*w*.081,.41,1.12),(w*.052,.13,.48),[gold,mint,sky][(i+j)%3])

def seat(at):
    disk('Seat rail',at@T(0,.4),3.5,.8,graphite,True)
    disk('Swivel',at@T(0,1),1.8,1.3,alloy,True)
    box('Seat',at@T(0,1.68),(4,.95,3.9),saddle,True,'pad')
    box('Chair back',at@T(0,3.6,1.85)@X(8),(4,4.7,1),saddle,True,'pad','Front')
    box('Headrest',at@T(0,5.9,2.1),(3.4,1.4,1.3),sand,True,'pad','Front')
    for s in [-1,1]:
        box('Armrest',at@T(2*s,2.82,.3),(.55,.64,3.7),steel,True)

def cockpit():
    global group
    group='Cockpit'
    neck=Y(-45)@T(0,0,-98)
    helm=T(86,0,-103)
    box('Passage deck',neck@T(0,-.74),(22,1.6,58),alloy,True,'deck')
    box('Flight deck',helm@T(0,-.7,-1.5),(23,1.6,52),alloy,True,'deck')
    box('Rear seal',helm@T(6,6.8,24),(12,14,1.4),alloy,True,'pad','Front')
    box('Port seal',helm@T(-11.5,6.8,-8),(1,14,36),steel,True,'pad','Right')
    box('Elbow',helm@T(-13,6.8,10)@Y(-45),(2,14,10),stone,True)
    box('Starboard lining',helm@T(11.5,6.8,-1),(1,14,50),steel,True,'pad','Left')
    for s in [-1,1]:
        cut=s<0
        length=40 if cut else 54
        center=6 if cut else 0
        box('Passage lining',neck@T(s*10.5,6.8,center),(1,14,length),alloy,True,'pad','Right' if cut else 'Left')
        box('Gasket',neck@T(s*12,6.8,3),(4,14,4),stone,True)
        glow(neck@T(s*9.84,.96,center),(.18,.23,length),gold)
        for i in range(5):
            at=neck@T(s*9.42,0,24-9*i)
            box('Tunnel rib',at@T(0,6.7),(1,13.4,1.1),graphite)
            box('Tunnel knee',at@T(-s*1.4,11.6)@Z(45*s),(1,5,1.2),graphite)
    group='Cabin roof'
    box('Passage roof',neck@T(0,14.3),(22,1.6,57),alloy,True,'pad','Bottom')
    box('Cockpit roof',helm@T(0,14.4),(23,1.6,52),graphite,True,'mechanical','Bottom')
    for i in range(24):
        at=neck@T(0,7)@Z(i*15)
        short=3<=i<=9
        box('Pressure tube',at@T(0,14,9 if short else 0),(3.9,1.8,40 if short else 58),paint(i),False,'armor')
        for z in ([5,20] if short else [-17,5,20]):
            box('Clamp',at@T(0,15.2,z),(4.2,.72,1.45),steel)
        ring=helm@T(0,7)@Z(i*15)
        box('Cockpit tube',ring@T(0,14,-8 if short else -1),(3.96,1.8,36 if short else 50),paint(i),False,'armor')
        for z in [-25,-22,-18]:
            box('Window frame',ring@T(0,15.1,z),(4.15,.78,1.7),steel if z==-22 else bone)
        group="Canopy"
        pane=ring@T(0,10,-35.5)@X(-23.7)
        # Three courses narrow the window as the canopy tapers toward the nose.
        for j in [-1,0,1]:
            box('Windscreen',pane@T(0,0,j*7.14),(2.78+j*.74,.42,7.22),glass,True,mat='Glass')
        if i%2==0:
            box('Mullion',pane@T(0,.16),(1,.92,22.4),bone)
        box('Window band',pane@T(0,.22,1.2),(2.95,1,.77),stone)
        group="Cabin roof"
    disk('Elbow joint',helm@T(0,21.1,18),24,2,stone,False,'armor','Right')
    disk('Service hatch',helm@T(0,22.4,18),16,1.1,alloy,False,'mechanical','Right')
    for z in [-6,14]:
        glow(helm@T(0,12.9,z),(9,.3,1.1),sky,23)
        glow(neck@T(0,12.9,z),(8,.3,1.1),gold,22)
    group='Cockpit'
    for i in range(16):
        box('Nose ring',helm@T(0,7,-45)@Z(i*22.5)@T(0,5.85),(2.6,1.35,2),graphite)
    disk('Forward glass',helm@T(0,7,-45)@X(90),11,.46,glass,True,mat='Glass')
    console(helm@T(0,0,-24),19)
    for s in [-1,1]:
        for z in [-18,-8]:
            seat(helm@T(4.45*s,0,z))
        console(helm@T(s*9.3,0,-14)@Y(-s*90),14)
        box('Side displays',helm@T(s*10.8,6.8,-11),(1,4.5,17),ivory,False,'screen','Left' if s>0 else 'Right','Neon')
    for j in [-1,1]:
        box('Overhead',helm@T(5*j,11.2,-21)@X(-29),(9,1.1,6),steel,False,'mechanical','Bottom')

def portal(at):
    # Chamfered, padded octagonal doors with 15 studs of clear width.
    for s in [-1,1]:
        box('Bulkhead',at@T(s*13.3,6.75),(11,13.5,2),stone,True,'pad','Back')
        box('Pressure jamb',at@T(s*8.2,6.5),(1.45,13,3.6),graphite,True)
        for h in [2,5.4,8.8]:
            box('Jamb cushion',at@T(s*7.4,h),(.72,3.05,3.5),sand,True,'pad','Back')
        box('Arch knee',at@T(s*6.08,10.8)@Z(s*45),(1.8,5.6,3.5),steel,True)
        for f in [-1,1]:
            glow(at@T(s*9.48,6,f*1.22),(.6,7,.43),gold)
    box('Arch',at@T(0,12.5),(16,2,3.5),graphite,True)
    glow(at@T(0,11.42),(7,.3,1.64),bone,18)
    box('Threshold',at@T(0,.09),(14,.15,3.1),ivory,False,'caution')

def interior():
    global group
    group='Ring corridor'
    disk('Gun well',T(0,6.7),25,13.5,graphite,True)
    for i in range(8):
        at=Y(45*i)
        portal(at@T(0,0,-43))
        box('Reactor panel',at@T(0,6.5,-12),(9.8,13,3.5),steel,True,'mechanical','Front')
        box('Terminal',at@T(0,6.8,-14),(6.8,3.9,.6),ivory,False,'screen','Front','Neon')
        for j in [-1,1]:
            disk('Reactor pipe',at@T(j*4.2,6.5,-13.8),1.17,13,brass)
        glow(at@T(0,10,-14),(7,.53,.44),sky)
        wall=at@Y(22.5)
        box('Divider',wall@T(0,6.7,-56),(2,13.4,34),alloy,True,'pad','Left')
        box('Liner',wall@T(1,6.7,-56),(.2,13.4,34),alloy,False,'pad','Right')
        for x in [-1.5,1.5]:
            for y in [1.6,11.7]:
                disk('Plumbing',wall@T(x,y,-56)@X(90),1,34,brass if y<2 else steel)
        group='Overhead'
        for r in [27,60,81]:
            glow(at@T(0,12.9,-r),(8,.45,1.2),gold if r<70 else sky,28)
        for z in [22,30,36]:
            box('Roof web',at@T(0,12.6,-z),(z*.81,1.45,1.52),graphite)
        group='Ring corridor'
        for s in [-1,1]:
            box('Track',at@T(5.4*s,.054,-51),(.42,.09,30),brass)
        for j in range(4):
            ray=at@Y(11.25*j)
            for r in [17,21,34,38]:
                box('Deck trim',ray@T(0,.061,-r),(r*.193,.1,.44),brass if r==34 else graphite)
            box('Floor recess',ray@T(0,.068,-27),(4.5,.12,9.8),steel,False,'ribs')
    for i in range(64):
        if i in (7,8,9,15,16,17): continue
        at=Y(-i*5.625)
        for h in [1.2,11.7]:
            box('Service run',at@T(0,h,-93.1),(9.27,.73,1.15),brass if h<2 else graphite)
        if i%3==0:
            box('Wall equipment',at@T(0,6,-92.4),(6,8,2.3),steel,True,'mechanical','Back')
            glow(at@T(0,9,-91.1),(3.8,.33,.22),mint)
    group='Lounge'
    lounge=T(-46,0,-46)
    disk('Holo pedestal',lounge@T(0,1.7),4,3.4,steel,True)
    disk('Game table',lounge@T(0,3.39),13,.66,brass,True)
    disk('Holo board',lounge@T(0,3.78),12,.28,void)
    for i in range(24):
        ray=lounge@Y(i*15)
        for j in range(2):
            r=1.9+1.89*j+.89*(i%2)
            box('Game tile',ray@T(0,3.94,-r),(r*.24,.1,.86),bone)
        if i%5==1:
            disk('Hologram',ray@T(0,4.55,-3.8),.86,1.4,sky if i%2 else gold,mat='Neon')
    for i in range(-4,5):
        at=lounge@Y(45+i*19)
        box('Banquette base',at@T(0,1,-12),(4.2,2,5.4),graphite,True)
        box('Cushion',at@T(0,2.1,-12),(4,1.24,5),saddle,True,'pad')
        box('Back pad',at@T(0,4.6,-14.5)@X(-8),(4.7,5.1,1.4),sand,True,'pad','Back')
        box('Head pad',at@T(0,7.4,-15),(4.8,1.2,1.5),saddle)
    for j in range(-5,6):
        at=lounge@Y(45+16*j)@T(0,0,-18)
        box('Lounge wall',at@T(0,6.7),(5.2,13.4,1.1),alloy,True,'pad','Back')
        box('Pipe chase',at@T(0,9.2,.7),(5.3,1.35,.6),graphite)
        glow(at@T(0,9.25,1.1),(4.4,.54,.23),gold)
        box('Liner duct',at@T(0,11.7,.72),(5.3,1.3,1.1),steel,False,'mechanical','Back')
    # Port galley, prep island, diagnostic screens and overhead cabinets.
    group='Galley'
    at=Y(90)@T(0,0,-78)
    box('Galley',at@T(0,1.85),(32,3.7,6),stone,True,'mechanical','Back')
    box('Countertop',at@T(0,3.94),(33,.46,6.6),bone,True)
    for j in range(-2,3):
        box('Cupboard',at@T(j*6.45,9.2,-2),(6.28,5,3),alloy,True,'pad','Back')
        box('Latch',at@T(j*6.45,8.6,-.34),(2.1,.3,.33),brass)
        disk('Canister',at@T(j*2+5,5.2),1.43,2,alloy if j%2 else brass)
    for j in [-1,1]:
        disk('Cooktop',at@T(-9+j*2,4.23),3.65,.17,graphite)
    group='Crew quarters'
    for s in [-1,1]:
        for h in [.85,5.15,9.45]:
            box('Bunk frame',T(s*13,h,-69),(9,1.07,21),steel,True)
            box('Mattress',T(s*13,h+.86,-69),(8.6,.76,20.5),sand,True,'pad',mat='Fabric')
            box('Pillow',T(s*13,h+1.48,-76),(6.2,.7,4),bone,True,mat='Fabric')
            glow(T(s*16.5,h+2.2,-72),(.44,.3,5),gold)
        for z in [-79,-59]:
            box('Bunk post',T(s*8.75,6,z),(.65,12,.65),alloy,True)
        for j in range(7):
            box('Ladder',T(s*11,1+j*1.48,-58),(5,.43,.43),alloy,True)
    group='Engineering'
    for s in [-1,1]:
        at=Y(-135*s)@T(0,0,-73)
        console(at,21)
        for i in [-1,0,1]:
            box('Power panel',at@T(i*7.3,8,-2.7),(7,6,1),ivory,True,'screen','Back','Neon')
        for x in [-15,15]:
            disk('Capacitor',at@T(x,6),6,12,steel,True)
            for y in [1,3,5,7,9,11]:
                disk('Coil',at@T(x,y),6.24,.65,sky if y in [3,9] else brass,mat='Neon' if y in [3,9] else 'Metal')
    group='Cargo bay'
    for s in [-1,1]:
        for i in range(3):
            for k in range(1+i%2):
                at=T(16*s,10 if k else 4,56+i*10)
                box('Freight',at,(10,7.8 if not k else 4,9),brass if i==1 else steel,True,'mechanical','Front')
                for x in [-3,3]:
                    box('Cargo strap',at@T(x,0,0),(.78,8 if not k else 4.2,9.27),graphite)
    box('Lift',T(0,.12,79),(17,.21,17),steel,True,'ribs')
    for i in range(4):
        box('Lift marking',T(0,.24,79)@Y(i*90)@T(0,0,8),(17,.14,1.4),bone,False,'caution')

def boarding():
    global group
    group='Boarding'
    box('Threshold',T(96,-.7),(10,1.6,20),alloy,True,'deck')
    # Walkable ramp with continuous support down to a flat platform at -8.
    ramp=T(116,-4.75)@Z(-14.03624)
    box('Boarding ramp',ramp,(33.4,1.55,20),alloy,True,'ribs')
    box('Dock',T(140,-8.75),(18,1.5,24),stone,True,'deck')
    for s in [-1,1]:
        box('Guide rail',ramp@T(0,1.55,s*9.8),(33.3,2,.65),stone,True)
        glow(ramp@T(0,2.64,s*9.8),(33.3,.22,.56),sky)
        box('Hazard stripe',ramp@T(0,.83,s*8.4),(33,.09,1.5),bone,False,'caution')
        box('Jamb',T(95,6.84,s*12),(8,13.7,8),steel,True,'mechanical','Right')
        for i in [-1,1]:
            glow(T(95+4.2*i,6.4,9*s),(.52,10,.74),gold)
        group='Hatch port' if s<0 else 'Hatch starboard'
        at=T(95,6.7,4*s)
        box('Blast door',at,(1.52,13.5,8),graphite,True)
        for f in [-1,1]:
            face='Left' if f<0 else 'Right'
            box('Door panel',at@T(f*.8),(.34,12.7,7.5),stone,False,'armor',face)
            box('Door stripe',at@T(f*1.01,1),(.18,1.2,7.5),rust)
            glow(at@T(f*1.14,0,-s*3.44),(.22,8,.29),sky)
        group='Boarding'
    box('Open switch',T(99.42,4.3,10.5),(.95,2.65,2.14),ivory,False,'screen','Right','Neon')
    glow(T(98,12.65,0),(2,.66,10),sky,22)

def build():
    parts.clear()
    hull()
    forks()
    fittings()
    cockpit()
    interior()
    boarding()
    return parts
