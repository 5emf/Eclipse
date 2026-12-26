"""Run python tools/falcon/export.py [--embed] to rebuild the model and update Eclipse."""
import base64
import json
import math
from pathlib import Path
import struct
import sys
import numpy as np
from scipy.spatial.transform import Rotation
import model
from surfaces import tiles, surface

repo=Path(__file__).resolve().parents[2]
target=repo/'docs/space/Falcon.glb'

def pack(fmt,*fields):
    return struct.pack('<'+fmt,*fields)

def pad(blob,fill=b'\0'):
    return blob+fill*((-len(blob))%4)

def linear(hexcolor):
    return [round(((n/255+.055)/1.055)**2.4,5) if n>10 else round(n/3294.6,5) for n in bytes.fromhex(hexcolor)]

def shape(cylinder,repeat):
    # The cylinder's axis is local X in Roblox. Each face has its own UVs.
    vertices=[]
    normals=[]
    uv=[]
    triangles=[]
    def face(points,normal,tex):
        start=len(vertices)
        vertices.extend(points)
        normals.extend([normal]*len(points))
        uv.extend(tex)
        for i in range(1,len(points)-1):
            triangles.extend([start,start+i,start+i+1])
    square=[(0,1),(1,1),(1,0),(0,0)]
    if not cylinder:
        for i in range(3):
            for sign in (-1,1):
                n=np.eye(3)[i]*sign
                u=np.eye(3)[(i+1)%3]
                v=np.cross(n,u)
                face([n*.5+(x-.5)*u+(.5-y)*v for x,y in square],n,square)
    else:
        def unit(i):
            a=i*math.tau/48
            return math.cos(a),math.sin(a)
        for i in range(48):
            a,b=unit(i),unit(i+1)
            face([(-.5,*np.multiply(a,.5)),(-.5,*np.multiply(b,.5)),(.5,*np.multiply(b,.5)),(.5,*np.multiply(a,.5))],
                 (0,*unit(i+.5)),square)
        for sign in (-1,1):
            circle=[unit(sign*i) for i in range(48)]
            face([(sign*.5,y*.5,z*.5) for y,z in circle],(sign,0,0),[(.5+y*.5,.5-z*.5) for y,z in circle])
    return vertices,normals,np.multiply(uv,repeat),triangles

def export(parts):
    doc=dict(asset=dict(version='2.0',generator='Eclipse Falcon'),scene=0,scenes=[dict(nodes=[])],
             nodes=[],meshes=[],accessors=[],bufferViews=[],materials=[],textures=[],images=[])
    binary=bytearray()
    def view(blob):
        index=len(doc['bufferViews'])
        doc['bufferViews'].append(dict(buffer=0,byteOffset=len(binary),byteLength=len(blob)))
        binary.extend(pad(blob))
        return index
    def accessor(data,kind='VEC3',component=5126,bounds=False):
        data=np.asarray(data,dtype='<f4' if component==5126 else '<u2')
        index=len(doc['accessors'])
        entry=dict(bufferView=view(data.tobytes()),componentType=component,count=len(data),type=kind)
        if bounds:
            entry.update(min=np.atleast_1d(data.min(axis=0)).tolist(),max=np.atleast_1d(data.max(axis=0)).tolist())
        doc['accessors'].append(entry)
        return index
    # First BIN view is the Roblox assembly table. Readable with string.unpack,
    # including flags glTF lacks (walkable parts, lamp ranges, face placement).
    names=list(dict.fromkeys([s for p in parts for s in (p.group,p.name,p.mat,p.face)]))
    assert len(names)<256
    raw=bytearray(b'FLC2'+pack('B',len(names)))
    for name in names:
        raw.extend(pack('B',len(name))+name.encode())
    images={name:surface(name) for name in tiles}
    raw.extend(pack('B',len(images)))
    for name,png in images.items():
        raw.extend(pack('BI',tiles[name],len(png)))
    raw.extend(pack('H',len(parts)))
    for p in parts:
        flags=int(p.solid)+2*int(p.cylinder)
        tex=list(tiles).index(p.tex)+1 if p.tex else 0
        raw.extend(pack('10B15f',*(names.index(s)+1 for s in (p.group,p.name,p.mat,p.face)),flags,tex,p.light,
                        *bytes.fromhex(p.color),*p.size,*p.frame[:3,3],*p.frame[:3,:3].flatten()))
    doc['extras']=dict(eclipseAssembly=view(raw),unit='stud')
    for i,(name,png) in enumerate(images.items()):
        doc['images'].append(dict(name=name,bufferView=view(png),mimeType='image/png'))
        doc['textures'].append(dict(source=i))
    materials,geom,meshes,groups={},{},{},{}
    for part in parts:
        key=(part.mat,part.color,part.tex)
        if key not in materials:
            rgb=linear(part.color)
            pbr=dict(baseColorFactor=rgb+[.58 if part.mat=='Glass' else 1],metallicFactor=.26 if part.mat=='Metal' else 0,roughnessFactor=.56)
            if part.tex:
                pbr['baseColorTexture']=dict(index=list(tiles).index(part.tex))
            mat=dict(name='_'.join(key),pbrMetallicRoughness=pbr)
            if part.mat=='Glass':
                mat.update(alphaMode='BLEND',doubleSided=True)
            if part.mat=='Neon':
                mat['emissiveFactor']=rgb
                if part.tex: mat['emissiveTexture']=pbr['baseColorTexture']
            materials[key]=len(doc['materials'])
            doc['materials'].append(mat)
        tile=tiles.get(part.tex,0)
        repeat=max(1,round(max(part.size)/tile)) if tile else 1
        variant=part.cylinder,repeat
        if variant not in geom:
            pos,norm,uv,ix=shape(*variant)
            geom[variant]=dict(attributes=dict(POSITION=accessor(pos,bounds=True),NORMAL=accessor(norm),
                                               TEXCOORD_0=accessor(uv,'VEC2')),indices=accessor(ix,'SCALAR',5123))
        mk=variant,key
        if mk not in meshes:
            meshes[mk]=len(doc['meshes'])
            doc['meshes'].append(dict(primitives=[dict(material=materials[key],**geom[variant])]))
        if part.group not in groups:
            groups[part.group]=len(doc['nodes'])
            doc['scenes'][0]['nodes'].append(len(doc['nodes']))
            doc['nodes'].append(dict(name=part.group,children=[]))
        doc['nodes'][groups[part.group]]['children'].append(len(doc['nodes']))
        q=Rotation.from_matrix(part.frame[:3,:3]).as_quat()
        node=dict(name=part.name,mesh=meshes[mk],scale=part.size,translation=part.frame[:3,3].round(5).tolist())
        if abs(q[3])<.9999999: node['rotation']=q.round(7).tolist()
        doc['nodes'].append(node)
    times=accessor([0,.55,2.45,3],'SCALAR',bounds=True)
    anim=dict(name='Boarding hatch',samplers=[],channels=[])
    for i,group in enumerate(['Hatch port','Hatch starboard']):
        z=[0,0,0]
        moved=[0,0,(2*i-1)*8.4]
        anim['samplers'].append(dict(input=times,output=accessor([z,moved,moved,z]),interpolation='LINEAR'))
        anim['channels'].append(dict(sampler=i,target=dict(node=groups[group],path='translation')))
    doc['animations']=[anim]
    doc['buffers']=[dict(byteLength=len(binary))]
    header=pad(json.dumps(doc,separators=(',',':')).encode(),b' ')
    return b'glTF'+pack('III',2,28+len(header)+len(binary),len(header))+b'JSON'+header+pack('I',len(binary))+b'BIN\0'+binary

if __name__=='__main__':
    parts=model.build()
    glb=export(parts)
    target.write_bytes(glb)
    print(len(parts),'parts,',len(glb),'bytes')
    if '--embed' in sys.argv:
        p=repo/'Eclipse.lua'
        src=p.read_text()
        a=src.index('    local FALCON_BLOCKS = {')
        b=src.index('    } -- end Falcon blocks',a)
        size=struct.unpack_from('<I',glb,12)[0]
        doc=json.loads(glb[20:20+size])
        binary=glb[28+size:]
        def extract(index):
            view=doc['bufferViews'][index]
            start=view['byteOffset']
            return binary[start:start+view['byteLength']]
        assembly=extract(doc['extras']['eclipseAssembly'])
        header=len(assembly)-70*len(parts)
        blocks=[assembly[:header]]
        batch=70*140
        blocks.extend(assembly[i:i+batch] for i in range(header,len(assembly),batch))
        blocks.extend(extract(img['bufferView']) for img in doc['images'])
        lines=['    local FALCON_BLOCKS = {']
        for block in blocks:
            encoded=base64.b64encode(block).decode()
            assert len(encoded)<32768
            lines.append('        [=[')
            lines.extend(encoded[i:i+120] for i in range(0,len(encoded),120))
            lines.append(']=],')
        p.write_text(src[:a]+'\n'.join(lines)+'\n'+src[b:])
