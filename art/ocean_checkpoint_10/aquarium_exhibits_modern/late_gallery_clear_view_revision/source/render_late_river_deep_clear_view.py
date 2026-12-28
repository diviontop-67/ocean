"""Actual fresh exported tank GLBs and approved separately imported weighted
fish-pose context. Render-only lights/floor not part of purchased component,
no fake game stock or Roblox Studio claim.
"""
import bpy,math,json,numpy as np,sys,hashlib
from pathlib import Path
from mathutils import Vector,Matrix,Quaternion
ROOT=Path(__file__).resolve().parents[1];WORK=ROOT.parents[1];P=ROOT/'preview';P.mkdir(exist_ok=True)
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
srcdata=json.load(open(WORK/'aquarium_planning/EXHIBIT_CURRENT_SOURCE_SAMPLES.json'))
CASES={
'TankStarterB':('Fish_Dartfin_A','TankStarterA','Large'),
'TankStarterC':('Fish_Pebblefin_A','TankStarterA','Standard'),
'TankReefA':('Fish_Anchorjaw_A','TankReefA','Large'),
'TankReefB':('Fish_Bristleback_A','TankReefA','Standard'),
'TankBrineA':('Fish_Needlefin_A','TankBrineA','Standard'),
'TankBrineB':('Fish_Glowgill_A','TankBrineA','Standard'),
'TankRiverA':('Fish_Pebblefin_A','TankRiverA','Standard'),
'TankDeepA':('Fish_Glowgill_A','TankDeepA','Large')}
def load(path):
    before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));return [x for x in bpy.context.scene.objects if x not in before]
def points(objs):
    dg=bpy.context.evaluated_depsgraph_get();q=[]
    for ob in objs:
        if ob.type!='MESH':continue
        ev=ob.evaluated_get(dg);me=ev.to_mesh();a=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get('co',a);cf=np.array(ev.matrix_world,np.float64);q.append(a.reshape(-1,3).astype(np.float64)@cf[:3,:3].T+cf[:3,3]);ev.to_mesh_clear()
    return np.concatenate(q)
def fish(tank,m,index=1,schoolCount=1):
    key,sourceTank,cl=CASES[tank];p=WORK/'creatures/models'/key/(key+'.glb');v=srcdata['Variants'][key];assert sha(p)==v['SHA']
    obs=load(p);arm=next(x for x in obs if x.type=='ARMATURE');mesh=[x for x in obs if x.type=='MESH'and any(k.type=='ARMATURE'for k in x.modifiers)]
    for x in list(obs):
        if x.type=='MESH' and x not in mesh:obs.remove(x);bpy.data.objects.remove(x,do_unlink=True)
    if arm.animation_data:
        arm.animation_data.action=None
        for tr in arm.animation_data.nla_tracks:tr.mute=True
    for b in arm.pose.bones:b.matrix_basis.identity()
    bpy.context.view_layer.update();rest=points(mesh);center=(rest.min(axis=0)+rest.max(axis=0))*.5
    fit=next(x['Fit']for x in v['Cases']if x['Tank']==sourceTank and x['SizeClass']==cl)
    idx=96+(index-1)*7;pose=v['Poses'][idx];axes={'Fin':Vector((1,0,0)),'Up':Vector((0,0,1))}
    for name,d in pose['Angles'].items():
        b=arm.pose.bones[name];axis=(b.bone.matrix_local.to_3x3().inverted_safe()@axes[d['Axis']]).normalized();b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion(axis,d['Angle'])
    a=math.pi*1.5-.18+(index-1)*2.094;rx,rz,ry=fit['RadiusX'],fit['RadiusZ'],fit['RadiusY'];x=rx*math.cos(a);z=rz*math.sin(a);y=ry*math.sin(a*.63);hx=-rx*math.sin(a);hz=rz*math.cos(a);ang=math.atan2(-hz,hx)
    mid=(m['WetBoundsBlenderLo'][2]+m['WetBoundsBlenderHi'][2])*.5;target=Vector((x,-z,mid+y))
    transform=Matrix.Translation(target)@Matrix.Rotation(ang,4,'Z')@Matrix.Scale(fit['Scale'],4)@Matrix.Translation(-Vector(center))
    for ob in obs:
        if ob.parent not in obs:ob.matrix_world=transform@ob.matrix_world
    bpy.context.view_layer.update();q=points(mesh);lo=q.min(axis=0);hi=q.max(axis=0)
    assert np.all(lo>=np.array(m['WetBoundsBlenderLo'])-1.e-5)and np.all(hi<=np.array(m['WetBoundsBlenderHi'])+1.e-5),(tank,lo,hi)
    return {'ActualApprovedSourceFishKey':key,'SourceSHA256':sha(p),'ActualFitReferenceTank':sourceTank,'SizeClass':cl,'ActualWeightedSourceSampleIndex':idx,'ActualOrbitPhase':a,'Scale':fit['Scale'],'BoundsBlender':[lo.tolist(),hi.tolist()],'SeparateActualFishPreviewNoBakedStock':True,'ActualSchoolDisplayIndex':index,'IllustrativeLegalSchoolCount':schoolCount}
def light(s,n,loc,target,c,power,size,shadow):
    d=bpy.data.lights.new(n,'AREA');d.energy=power;d.color=c;d.shape='DISK';d.size=size;d.use_shadow=shadow;o=bpy.data.objects.new(n,d);s.collection.objects.link(o);o.location=Vector(loc);o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def render(tank):
    base=ROOT/'models'/tank;m=json.load(open(base/(tank+'_ARTIST_MANIFEST.json')));source=ROOT/m['Near']['AssembledProofOnly']['File'];assert sha(source)==m['Near']['AssembledProofOnly']['SHA256']
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;group=load(source);actual=[x for x in group if x.type=='MESH'];assert len(actual)==len(m['IndependentPieceIds'])
    schoolCount=3 if tank in ('TankStarterC','TankRiverA') else 1
    f=[fish(tank,m,j,schoolCount)for j in range(1,schoolCount+1)]
    H=m['Height'];hx,hy=m['OuterHalfBlenderXY'];scale=max(2*hx,2*hy);q=max(1,scale/9.2)
    # Actual low alpha glass / colored translucent surface from raw GLB.
    for ma in bpy.data.materials:
        if ma.use_nodes:
            n=next((x for x in ma.node_tree.nodes if x.type=='BSDF_PRINCIPLED'),None)
            if n and not ma.name.startswith('InvisibleClosedGlassJointCap') and n.inputs['Alpha'].default_value<.95:ma.surface_render_method='BLENDED'
    world=bpy.data.worlds.new('ActualTankReviewBackdrop');world.use_nodes=True;s.world=world;bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.035,.08,.116,1);bg.inputs['Strength'].default_value=.36
    floor=bpy.data.materials.new('ReviewFloorOnly');floor.use_nodes=True;n=floor.node_tree.nodes['Principled BSDF'];n.inputs['Base Color'].default_value=(.045,.090,.115,1);n.inputs['Roughness'].default_value=.76
    bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,-.025));bpy.context.object.name='ReviewFloor_NotPartOfPurchasedTank';bpy.context.object.data.materials.append(floor)
    c=(0,0,H*.49);light(s,'SoftTop',(0,6*q,H+9*q),c,(.86,.94,1),1550*q*q,8*q,True);light(s,'WarmSide',(-9*q,2*q,H+2*q),c,(1,.88,.74),980*q*q,8*q,False);light(s,'DeepBlueRim',(5*q,-8*q,H+3*q),c,(.56,.80,1),1420*q*q,7*q,False);light(s,'Front',(3*q,12*q,H*.85),c,(.95,1,1),900*q*q,9*q,False)
    camd=bpy.data.cameras.new('ActualRawTankCamera');cam=bpy.data.objects.new('ActualRawTankCamera',camd);s.collection.objects.link(cam);s.camera=cam;camd.type='ORTHO'
    cam.location=(12.5*q,21.5*q,H*1.15+3.2*q);target=Vector((0,0,H*.50));cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    bpy.context.view_layer.update();mx=cam.matrix_world.inverted();vv=[mx@(ob.matrix_world@v.co)for ob in actual for v in ob.data.vertices]
    width=max(v.x for v in vv)-min(v.x for v in vv);height=max(v.y for v in vv)-min(v.y for v in vv);camd.ortho_scale=max(width,height*1.30)*1.24
    s.render.engine='CYCLES';s.cycles.samples=16;s.cycles.use_denoising=False;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.07;s.cycles.max_bounces=4;s.cycles.transparent_max_bounces=18;s.cycles.diffuse_bounces=2;s.cycles.glossy_bounces=2;s.render.threads_mode='FIXED';s.render.threads=2;s.render.resolution_x=936;s.render.resolution_y=720;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=-.10
    out=P/(tank+'_Actual_Hero.png');s.render.filepath=str(out);bpy.ops.render.render(write_still=True)
    data={'SourceOnly':True,'ActualFreshAssembledRawGLB':True,'NativeStudioVerified':False,'TankId':tank,'ActualSourceGLBSHA256':sha(source),'ActualRenderSHA256':sha(out),'ActualIndependentPieceCount':len(actual),'SeparateWeightedActualFish':f,'IllustrativeSchoolUsesActualRulesSampleIndexPhases':schoolCount>1,'ActualClearGlassAlpha':m['ClearGlassAlpha'],'ActualWaterVolumeAlpha':m['ClearWaterVolumeAlpha'],'ActualWaterSurfaceAlpha':m['WaterSurfaceAlpha'],'RenderOnlyLightingAndBackdrop':True,'ActualRenderEngine':'Blender Cycles CPU exact raw source, no Eevee fallback fake','ActualPreviewRevision':'Seamless actual individual pane caps, upper/lower clamps and dense distinct habitat; no opaque tall mullions'}
    out.with_suffix('.json').write_text(json.dumps(data,indent=2)+'\n');print('ACTUAL MODULAR TANK HERO',tank,sha(out),flush=True)
if __name__=='__main__':
    for tank in sys.argv[sys.argv.index('--')+1:]:
        assert tank in ('TankRiverA','TankDeepA')
        render(tank)
