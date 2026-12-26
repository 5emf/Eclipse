"""blender -b -t 2 -P tools/preview_falcon.py -- docs/space/Falcon.glb /workspace/Falcon
Optional last argument sets sample count.
"""
import sys
import math
import bpy
from mathutils import Vector

args=sys.argv[sys.argv.index('--')+1:]
source,out=args[:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=source)
meshes=[ob for ob in scene.objects if ob.type=='MESH']
print('Imported',len(meshes),'parts and',len(bpy.data.images),'images')
assert len(meshes)>3000 and len(bpy.data.images)==7
scene.render.engine='CYCLES'
scene.cycles.samples=int(args[2]) if len(args)>2 else 20
scene.cycles.use_denoising=False
scene.cycles.max_bounces=3
scene.render.resolution_x,scene.render.resolution_y=1320,940
scene.render.resolution_percentage=100
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.world=bpy.data.worlds.new("Studio")
scene.world.use_nodes=True
nodes=scene.world.node_tree.nodes
links=scene.world.node_tree.links
mix=nodes.new('ShaderNodeMixRGB')
links.new(nodes.new('ShaderNodeLightPath').outputs['Is Camera Ray'],mix.inputs[0])
mix.inputs[1].default_value=(.44,.50,.65,1)
mix.inputs[2].default_value=(.009,.016,.034,1)
links.new(mix.outputs[0],nodes.get('Background').inputs['Color'])
for direction,energy,color in [((-.35,.68,1),3.6,(1,.9,.78)),((.7,-1,.35),2.8,(.56,.78,1))]:
    light=bpy.data.lights.new('Key','SUN')
    sun=bpy.data.objects.new('Key',light)
    scene.collection.objects.link(sun)
    light.energy,light.color,light.angle=energy,color,.17
    sun.rotation_euler=Vector(direction).to_track_quat('Z','Y').to_euler()
scene.frame_start=0
scene.frame_end=round(scene.render.fps*3)
scene.frame_set(scene.frame_end//2)
for ob in meshes:
    if ob.name.startswith('Guide lamp') and ob.dimensions.z<1 and max(ob.dimensions)>6:
        lamp=bpy.data.lights.new('Practical','POINT')
        lamp.color=(1,.76,.48)
        lamp.energy=1550
        lamp.shadow_soft_size=2
        pt=bpy.data.objects.new('Practical',lamp)
        scene.collection.objects.link(pt)
        pt.location=ob.matrix_world.translation+Vector((0,0,-1))
# Fill light for the interior cameras and bounce off the cockpit windows.
for pos,energy,c in [((86,99,8),2300,(.78,.89,1)),((86,120,9),3700,(.8,.86,1)),
                     ((-38,40,9.7),4600,(1,.92,.78)),((-52,50,9),2400,(1,.85,.66))]:
    light=bpy.data.lights.new('Fill','POINT')
    light.color,light.energy,light.shadow_soft_size=c,energy,2.6
    obj=bpy.data.objects.new('Fill',light)
    scene.collection.objects.link(obj)
    obj.location=pos
def camera(name):
    obj=bpy.data.objects.new(name,bpy.data.cameras.new(name))
    scene.collection.objects.link(obj)
    obj.data.clip_end=1800
    return obj

def overview(name,direction):
    cam=camera(name)
    cam.data.type='ORTHO'
    cam.rotation_euler=Vector(direction).to_track_quat('Z','Y').to_euler()
    rot=cam.rotation_euler.to_matrix()
    coords=[rot.transposed()@(ob.matrix_world@Vector(c)) for ob in meshes for c in ob.bound_box]
    lo,hi=[Vector([func(p[i] for p in coords) for i in range(3)]) for func in (min,max)]
    cam.location=rot@((lo+hi)*.5+Vector((0,0,610)))
    cam.data.ortho_scale=max(hi.x-lo.x,(hi.y-lo.y)*1320/940)*1.1
    return cam

def inside(name,pos,target):
    cam=camera(name)
    cam.location=Vector(pos)
    cam.rotation_euler=(Vector(target)-Vector(pos)).to_track_quat('-Z','Y').to_euler()
    cam.data.lens=21
    return cam

outer=overview('Exterior',(-.84,1,.81))
deck=overview('Deck plan',(0,-.09,1))
cockpit=inside('Flight deck',(86,92,8.4),(86,124,5.2))
lounge=inside('Lounge',(-33,34,8.8),(-49,50,4))
def render(cam,suffix):
    scene.camera=cam
    scene.render.filepath=out+suffix+'.png'
    bpy.ops.render.render(write_still=True)

scene.camera=outer
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=out+'.blend',compress=True)
render(outer,'')
for ob in meshes:
    if ob.parent and ob.parent.name in ('Roof','Cabin roof','Panel details','Overhead'):
        ob.hide_render=True
render(deck,'-deck')
for ob in meshes:
    ob.hide_render=False
scene.view_settings.exposure=0.75
scene.render.resolution_percentage=85
render(cockpit,'-cockpit')
render(lounge,'-lounge')
