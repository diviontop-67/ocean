"""Actual neutral exterior safety ground for new unified aquarium candidate.
Only exact canonical existing plot foundation footprint; no paid walls,
interior floors, decorations, old arches, labels or gameplay changes.
Local artist Roblox X,Y,Z origin stays the admitted plot datum."""
import bpy,sys,math,json,hashlib
from pathlib import Path
P=Path(__file__).resolve().parents[1];ART=P.parent;repo=ART.parent/'ocean_v12_ambient_integrated';base=ART/'island_village_refit';sys.path.insert(0,str(base/'source'));import village_mesh_lib as lib
B=lib.B;sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();conf=repo/'src/overhaul_world/WorldConfig.luau';world=repo/'src/overhaul_world/WorldBuilder.luau';U=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';u=json.loads(U.read_text());V=base/'VILLAGE_LAYOUT_SOURCE_PLAN.json';v=json.loads(V.read_text());assert sha(conf)==v['SourceWorldConfigSHA256'] and sha(world)==v['SourceWorldBuilderSHA256'];assert 'proxy(p,"PlotFloorCollision",cf*CFrame.new(0,-.13,0),v(72,.34,82))' in world.read_text();assert u['PlotSize']==[72,82] and u['BuildingRectXZ']==[-34,-34,34,36];assert len(v['Plots'])==6
PAL={'NeutralFoundation':'#C4B79B','NeutralUnbuiltGround':'#CDBF9F','NeutralFrontApron':'#E0D1B0','NeutralFrontApproach':'#E8D8B8','NeutralSideGrass':'#90AE72','NeutralEdgeSand':'#D7CAA8','NeutralApproachSeam':'#DDCBA8'}
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);lib.M={}
 for k,s in PAL.items():
  col=[int(s[j:j+2],16)/255 for j in(1,3,5)];c=tuple(x/12.92 if x<=.04045 else((x+.055)/1.055)**2.4 for x in col);m=bpy.data.materials.new(k);m.use_nodes=True;m.diffuse_color=(*c,1);bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(*c,1);bs.inputs['Metallic'].default_value=0;bs.inputs['Roughness'].default_value=.83;lib.M[k]=m

def build(low):
 reset();q=lib.Batch()
 # Exact physical native 72×82 proxy remains separate at top .04. The
 # visible unbuilt central substrate is intentionally lower, so a paid
 # actual foundation at y=.04 visibly appears instead of z-fighting.
 q.box('ActualLoweredCentralUnbuiltSafetySubstrate','NeutralFoundation',(0,-.1425,1),(68,.315,70),0)
 for cx,cz,w,d in ((0,-37.5,72,7),(0,38.5,72,5),(-35,1,2,70),(35,1,2,70)):
  q.box('ActualNeutralExteriorSafetyFoundation','NeutralFoundation',(cx,-.13,cz),(w,.34,d),0)
 # Source plot datum is 0.34 above adjacent native grade; exact physical
 # foundation bottom -0.30 is 0.04 above grade. Add ONLY a shallow visual
 # footing skirt to intersect actual artist ground (no collision change).
 q.box('ActualGroundSeatedVisualFootingOnly','NeutralFoundation',(0,-.3175,0),(72,.055,82),0)
 # Whole unbuilt safety substrate is neutral, not a paid aquarium floor.
 q.prism('ActualLoweredNeutralUnbuiltInteriorSubstrate','NeutralUnbuiltGround',[(-34,-34),(34,-34),(34,36),(-34,36)],.015,.017)
 for xl,xh,zl,zh in ((-36,36,-41,-34),(-36,36,36,41),(-36,-34,-34,36),(34,36,-34,36)):
  q.prism('ActualNeutralExteriorGrade','NeutralUnbuiltGround',[(xl,zl),(xh,zl),(xh,zh),(xl,zh)],.04,.043)
 # Exact outer common-safe forecourt. Ground inlays only, no arches/props.
 q.prism('ActualNeutralFrontApron','NeutralFrontApron',[(-36,-41),(36,-41),(36,-34),(-36,-34)],.043,.046)
 for sx in(-1,1):
  x0,x1=sorted((sx*34,sx*35.72));q.prism('NeutralFlatSideVerge','NeutralSideGrass',[(x0,-34),(x1,-34),(x1,36),(x0,36)],.043,.046)
 q.prism('NeutralFlatRearVerge','NeutralSideGrass',[(-35.72,36),(35.72,36),(35.72,40.72),(-35.72,40.72)],.043,.046)
 # A real, flat, eight-wide entry approach aligned to exact new facade
 # portal and existing canonical spawn/visit exit; no invented ramp or
 # changed physics. The visible low edge matches existing raised native pad.
 if low:q.prism('ActualNeutralPortalApproach','NeutralFrontApproach',[(-4,-41),(4,-41),(4,-34),(-4,-34)],.046,.049)
 else:
  for j in range(5):
   a=-41+7*j/5;b=-41+7*(j+1)/5;q.prism('ActualNeutralPortalApproach','NeutralApproachSeam' if j==0 else'NeutralFrontApproach',[(-4,a),(4,a),(4,b-.012),(-4,b-.012)],.046,.049)
 for sx in(-1,1):
  x0,x1=sorted((sx*35.72,sx*36));q.prism('NeutralFlatOuterPerimeter','NeutralEdgeSand',[(x0,-41),(x1,-41),(x1,41),(x0,41)],.046,.049)
 q.prism('NeutralFlatRearPerimeter','NeutralEdgeSand',[(-35.72,40.72),(35.72,40.72),(35.72,41),(-35.72,41)],.046,.049)
 root=q.finish('AquariumNeutralSafetyApron');bpy.context.view_layer.update();return root

def export(low):
 root=build(low);name='AquariumNeutralSafetyApron'+('_LOD1'if low else'');rows=[];points=[]
 for o in root.children_recursive:
  if o.type=='MESH':o.data.calc_loop_triangles();tc=len(o.data.loop_triangles);assert 0<tc<20000;rows.append({'Name':o.name,'Triangles':tc});points.extend(o.matrix_world@x.co for x in o.data.vertices)
 bpy.context.preferences.filepaths.save_version=0;blend=P/'models'/(name+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(blend),compress=True);glb=P/'models'/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',export_yup=True,export_apply=True,export_animations=False,export_materials='EXPORT');out={'ExactNativeSourceWorldConfigSHA256':sha(conf),'ExactNativeSourceWorldBuilderSHA256':sha(world),'ExactUnifiedBuildingPlanSHA256':sha(U),'PlotSafetyFoundationNativeLocalCenter':[0,-.13,0],'PlotSafetyFoundationExactNativeSize':[72,.34,82],'ActualNewNeutralUnpaidArtOnly':True,'VisualGroundFootingOnlyLocalY':[-.345,-.29],'NativePhysicalProxyExactDimensionsUnchanged':True,'VisualUnbuiltInteriorSubstrateTopLocalY':.017,'ActualPaidFoundationTopSourceY':.04,'ActualPaidFoundationVisibleYMargin':.023,'ExteriorNeutralSafetyApronTopUnchangedLocalY':.049,'NativeStudioVerified':False,'NoNewGameplayOrCollisionAuthority':True,'NoFreePaidInteriorOrDecor':True,'SourceArtistRootLocalDatum':[0,0,0],'ActualSourceArtBoundsBlender':[[min(p[i]for p in points)for i in range(3)],[max(p[i]for p in points)for i in range(3)]],'ExactBlendSHA256':sha(blend),'ExactGLBSHA256':sha(glb),'TotalTriangles':sum(x['Triangles']for x in rows),'MaxIndividualMeshTriangles':max(x['Triangles']for x in rows),'Meshes':rows};(P/'reports'/(name+'_authored.json')).write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_NEUTRAL_APRON',name,out['TotalTriangles'],out['ExactGLBSHA256'],flush=True)
if __name__=='__main__':export(False);export(True)
