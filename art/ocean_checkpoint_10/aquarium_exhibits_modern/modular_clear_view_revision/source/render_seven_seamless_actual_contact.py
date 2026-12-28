"""One efficient actual-render review contact for seven currently verified
higher-gallery model families. Fresh exact source GLBs and separately posed
source fish in seven optical cells, each uniformly framed for review. This is
not a gameplay layout, and no visual fish is baked into any tank."""
from pathlib import Path
import bpy,sys,json,math,hashlib,numpy as np
from mathutils import Vector,Matrix
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent))
import render_actual_verified_fish_context as source
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
P=ROOT/'preview';TANKS=('TankStarterA','TankStarterB','TankStarterC','TankReefA','TankReefB','TankBrineA','TankBrineB')
def run():
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene
    # Fixed display camera and seven mutually exclusive screen cells. Actual
    # source models stay unmodified; only their preview root transforms
    # are translated/uniformly framed (same as independent photo cropping).
    d=bpy.data.cameras.new('ActualGalleryContactCamera');c=bpy.data.objects.new('ActualGalleryContactCamera',d);s.collection.objects.link(c);s.camera=c;d.type='ORTHO'
    back=Vector((12.5,21.5,6.20)).normalized();c.location=back*115;c.rotation_euler=(-back).to_track_quat('-Z','Y').to_euler();d.ortho_scale=56;d.clip_start=.05;d.clip_end=200
    bpy.context.view_layer.update();q=c.rotation_euler.to_quaternion();right=q@Vector((1,0,0));up=q@Vector((0,1,0))
    records=[];H=30;W=56
    for i,tid in enumerate(TANKS):
        if tid=='TankStarterA':
            A=ROOT.parent/'starter_a_clear_view_revision';md=A/'STARTERA_ARTIST_MANIFEST.json';m=json.load(open(md));proof=A/'STARTERA_FRESH_REIMPORT_GEOMETRY_PROOF.json';p=json.load(open(proof));assert p['VerifiedManifestSHA256']==sha(md)
            path=A/m['Near']['AssembledProofOnly']['File'];assert sha(path)==m['Near']['AssembledProofOnly']['SHA256']
            # Exact older source manifest normalized for one read-only
            # source camera function; all original geometry remains exact.
            m=dict(m,IndependentPieceIds=m['PaidCompletionPieceIds'],WetBoundsBlenderLo=[-3.6,-2.1,1.45],WetBoundsBlenderHi=[3.6,2.1,5.45],OuterHalfBlenderXY=[4.6,4.6],ClearWaterVolumeAlpha=m['BlueWaterAlpha'])
        else:
            md=ROOT/'models'/tid/(tid+'_ARTIST_MANIFEST.json');m=json.load(open(md));proof=md.with_name(tid+'_FRESH_REIMPORT_GEOMETRY_PROOF.json');p=json.load(open(proof));assert p['ManifestSHA256']==sha(md)
            path=ROOT/m['Near']['AssembledProofOnly']['File'];assert sha(path)==m['Near']['AssembledProofOnly']['SHA256']
        assert m['NoOpaqueMiddleViewingFaceSupports'] and m['InvisibleFlushPaneCapAlpha']==0
        before=set(s.objects);group=source.load(path);actual=[x for x in group if x.type=='MESH'];assert len(actual)==len(m['IndependentPieceIds'])
        n=3 if tid in ('TankStarterA','TankStarterC')else 1
        fs=[source.fish(tid,m,j,n)for j in range(1,n+1)]
        new=[x for x in s.objects if x not in before];parts=source.points(actual)
        projected=np.stack([parts@np.array(right),parts@np.array(up)],axis=1);a=projected.min(axis=0);b=projected.max(axis=0);center=(a+b)*.5;size=b-a
        scl=min(11.92/size[0],10.8/size[1]);assert scl>0
        col=i%4;row=i//4;target=np.array([(col-1.5)*14,7.40 if row==0 else -7.40])
        disp=right*(target[0]-scl*center[0])+up*(target[1]-scl*center[1])
        tf=Matrix.Translation(disp)@Matrix.Scale(scl,4)
        for x in new:
            if x.parent not in new:x.matrix_world=tf@x.matrix_world
        bpy.context.view_layer.update();a2=source.points(actual);pp=np.stack([a2@np.array(right),a2@np.array(up)],axis=1)
        lo=pp.min(axis=0);hi=pp.max(axis=0)
        assert lo[0]>target[0]-6.4 and hi[0]<target[0]+6.4 and lo[1]>target[1]-5.6 and hi[1]<target[1]+5.6,(tid,lo,hi,target)
        records.append({'TankId':tid,'ActualSourceGLBSHA256':sha(path),'ActualManifestSHA256':sha(md),'ActualGeometryProofSHA256':sha(proof),'ActualIndependentPieceCount':len(actual),'ActualOuterDimensions':[2*m['OuterHalfBlenderXY'][0],2*m['OuterHalfBlenderXY'][1],m['Height']],'IndependentUniformReviewFramingScale':float(scl),'ActualScreenCenter':[float(z)for z in target],'ActualProjectedBounds':[lo.tolist(),hi.tolist()],'SeparateWeightedActualFish':fs,'IllustrativeSchoolUsesActualRulesSampleIndexPhases':n>1,'ActualClearGlassAlpha':m['ClearGlassAlpha'],'ActualWaterVolumeAlpha':m['ClearWaterVolumeAlpha'],'ActualWaterSurfaceAlpha':m['WaterSurfaceAlpha']})
    for ma in bpy.data.materials:
        if ma.use_nodes:
            n=next((x for x in ma.node_tree.nodes if x.type=='BSDF_PRINCIPLED'),None)
            if n and n.inputs['Alpha'].default_value<.95:
                ma.surface_render_method='BLENDED'
    world=bpy.data.worlds.new('ActualGalleryReviewDarkOceanBackdrop');world.use_nodes=True;s.world=world;bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.025,.045,.065,1);bg.inputs['Strength'].default_value=.40
    def sun(name,xyz,color,energy,shadow):
        d=bpy.data.lights.new(name,'SUN');d.color=color;d.energy=energy;d.angle=.28;d.use_shadow=shadow;o=bpy.data.objects.new(name,d);s.collection.objects.link(o);o.rotation_euler=(-Vector(xyz)).to_track_quat('-Z','Y').to_euler()
    # One shared coherent studio lighting rig, no baked artwork or
    # shadow-producing artificial box around the actual transparent tanks.
    sun('LargeSoftKey',(4,7,9),(.92,.98,1),2.3,True)
    sun('WarmFaintFill',(-5,7,3),(1,.88,.74),1.22,False)
    sun('CoolRim',(4,-5,7),(.60,.82,1),1.08,False)
    s.render.engine='BLENDER_EEVEE_NEXT';s.eevee.taa_render_samples=12;s.render.threads_mode='FIXED';s.render.threads=1;s.render.resolution_x=2240;s.render.resolution_y=1200;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.16
    assert abs(d.ortho_scale*s.render.resolution_y/s.render.resolution_x-H)<1e-7
    out=P/'Seven_Seamless_Aquarium_Tanks_Actual_Contact_Raw.png';s.render.filepath=str(out);bpy.ops.render.render(write_still=True)
    for r in records:
        lo,hi=r['ActualProjectedBounds'];r['ActualPixelBounds']=[int((lo[0]/W+.5)*2240),int((.5-hi[1]/H)*1200),int((hi[0]/W+.5)*2240),int((.5-lo[1]/H)*1200)]
    proof={'SourceOnly':True,'ActualFreshRawGLBImports':True,'NativeStudioVerified':False,'NoGameplayLayoutClaim':True,'ActualContactRawRenderSHA256':sha(out),'ActualResolution':[2240,1200],'ActualRenderEngine':'Blender EEVEE exact imported source glass/water materials and real source fish; one optical contact scene with per-cell framing','Rows':records}
    out.with_suffix('.json').write_text(json.dumps(proof,indent=2)+'\n');print('ACTUAL SEVEN SEAMLESS CONTACT',proof['ActualContactRawRenderSHA256'],flush=True)
if __name__=='__main__':run()
