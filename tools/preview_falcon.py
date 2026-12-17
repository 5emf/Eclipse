"""Render the part list from test_station.lua using Blender 4.3 in background mode.
blender -b -t 2 -P tools/preview_falcon.py -- /tmp/falcon.csv /tmp/Falcon
"""
import csv
import math
import sys
from collections import defaultdict
import bpy
from mathutils import Matrix, Vector

source, out = sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 48
scene.view_settings.exposure = -0.65
scene.cycles.use_denoising = False
scene.render.resolution_x, scene.render.resolution_y = 1280, 920
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'
scene.world = bpy.data.worlds.new("Studio")
scene.world.use_nodes = True
nodes = scene.world.node_tree.nodes
links = scene.world.node_tree.links
mix = nodes.new('ShaderNodeMixRGB')
links.new(nodes.new('ShaderNodeLightPath').outputs['Is Camera Ray'], mix.inputs[0])
mix.inputs[1].default_value = (.49,.57,.75,1)
mix.inputs[2].default_value = (.011,.017,.036,1)
links.new(mix.outputs[0],nodes.get('Background').inputs['Color'])
for vec,energy,tint in [((-.45, .55,1),5,(1,.87,.72)),((.8,-1,.45),3,(.6,.78,1))]:
    bpy.ops.object.light_add(type='SUN')
    sun=bpy.context.object
    sun.data.energy,sun.data.color,sun.data.angle = energy,tint,.14
    sun.rotation_euler = Vector(vec).to_track_quat('Z','Y').to_euler()
bpy.ops.object.camera_add()
cam = scene.camera = bpy.context.object
cam.data.type = 'ORTHO'
cam.data.clip_end = 1500
bpy.ops.mesh.primitive_cube_add(size=1)
bpy.ops.mesh.primitive_cylinder_add(vertices=56, radius=.5, depth=1)
primitives = {}
for obj in list(scene.objects):
    if obj.type!='MESH':
        continue
    cyl = obj.name.startswith('Cylinder')
    primitives[cyl] = ([Vector((v.co.z,v.co.x,v.co.y)) if cyl else v.co.copy() for v in obj.data.vertices],
                       [list(p.vertices) for p in obj.data.polygons])
    bpy.data.objects.remove(obj,do_unlink=True)
groups = defaultdict(lambda: ([],[],[]))
mats = {}
with open(source) as data:
    for row in csv.reader(data):
        group, name, shape, mat = row[:4]
        r,g,b,alpha,w,h,d,x,y,z,*rot = map(float,row[4:])
        col = tuple(v**2.2 for v in (r,g,b))+(1-alpha,)
        key = (mat,col)
        if key not in mats:
            m = bpy.data.materials.new(mat)
            m.diffuse_color = col
            m.use_nodes = True
            p = m.node_tree.nodes.get('Principled BSDF').inputs
            p['Base Color'].default_value = col
            p['Metallic'].default_value = .29 if mat=='Metal' else 0
            p['Roughness'].default_value = .47
            if mat=='Neon':
                p['Emission Color'].default_value = col
                p['Emission Strength'].default_value = 2
            if alpha:
                p['Alpha'].default_value = col[3]
            mats[key]=m
        roof = (group in ('Armor','Panel details') or name=='Ceiling' or
                (group=='Cockpit' and y>5.6) or name in ('Lintel','Strip light'))
        vertices, faces, materials = groups[group+(' • upper' if roof else '')]
        verts, polys = primitives[shape=='Cylinder']
        n = len(vertices)
        basis = Matrix((rot[:3],rot[3:6],rot[6:])) @ Matrix.Diagonal((w,h,d))
        for point in verts:
            a,c,e = basis @ point + Vector((x,y,z))
            vertices.append((a,-e,c))
        faces.extend([[i+n for i in face] for face in polys])
        materials.extend([list(mats).index(key)]*len(polys))
for name,(verts,faces,materials) in groups.items():
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    for m in mats.values():
        mesh.materials.append(m)
    mesh.polygons.foreach_set('material_index',materials)
    obj=bpy.data.objects.new(name,mesh)
    scene.collection.objects.link(obj)
    bevel=obj.modifiers.new('Edge highlights','BEVEL')
    bevel.width,bevel.segments = .063,2
    bevel.use_clamp_overlap=False
bpy.ops.export_scene.gltf(filepath=out+'.glb',export_format='GLB',export_apply=False)
def render(suffix, direction):
    cam.rotation_euler=Vector(direction).to_track_quat('Z','Y').to_euler()
    rot=cam.rotation_euler.to_matrix()
    coords=[rot.transposed() @ v.co for o in scene.objects if o.type=='MESH' and not o.hide_render for v in o.data.vertices]
    lo,hi=[Vector([func(p[i] for p in coords) for i in range(3)]) for func in (min,max)]
    cam.location=rot @ ((lo+hi)*.5+Vector((0,0,450)))
    cam.data.ortho_scale=max(hi.x-lo.x,(hi.y-lo.y)*1280/920)*1.12
    scene.render.filepath=out+suffix+'.png'
    bpy.ops.render.render(write_still=True)
render('',(-.77,1,.79))
for obj in scene.objects:
    if obj.name.endswith('upper'):
        obj.hide_render=True
render('-deck',(0,-.09,1))
