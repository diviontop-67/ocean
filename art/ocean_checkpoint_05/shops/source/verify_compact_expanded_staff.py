"""Fresh binary GLB import; actual wall/roof, avatar-safe volumes and world plan.
Native R6 import and collision activation deliberately not asserted."""
from pathlib import Path
import bpy,json,math,hashlib
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];O=P.parent/'island_shop_exterior_revision'
def load(path):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update();vs=[];fs=[];meshes={}
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  m=o.data;m.calc_loop_triangles();n=len(vs);vs.extend(o.matrix_world@v.co for v in m.vertices);fs.extend(tuple(n+i for i in t.vertices)for t in m.loop_triangles);meshes[o.name]=len(m.loop_triangles)
 return [[min(v[i] for v in vs)for i in range(3)],[max(v[i] for v in vs)for i in range(3)]], BVHTree.FromPolygons(vs,fs,all_triangles=True),meshes,{o.name:list(o.matrix_world.translation)for o in bpy.context.scene.objects if o.type=='EMPTY'}
rows={};checks=0
for name,z0 in [('IslandResearchKiosk',-9),('IslandServiceKiosk',9)]:
 for suffix in ('','_LOD1'):
  k=name+suffix;f=P/'assets'/(k+'.glb');lohi,b,counts,markers=load(f);orig,_,oldcounts,oldmarkers=load(O/'assets'/(k+'.glb'))
  # load() changes scene but detached tree remains actual independent frozen mesh
  q=json.loads((P/'reports'/(k+'.json')).read_text());assert max(abs(a-c)for l in zip(lohi,[q['After']['BoundsMin'],q['After']['BoundsMax']])for a,c in zip(*l))<3e-5
  assert markers['KioskInteract']==oldmarkers['KioskInteract'] and markers[name]==[0.,0.,0.]
  assert sum(counts.values())==sum(oldcounts.values())+q['AddedIdentityTriangles']==q['Triangles'] and max(counts.values())<20000
  # Full-height staff space: 2.5x2.0x5.35, not half-scaled R6 avatar.
  # Test actual geometry at dense grid; no statue or avatar baked into art.
  hits=[];areas=[('StaffStanding',(-2.20,2.20),(-.67,1.33),.18,5.53),('CurrentInteractMarkerClearance',(-.88,.88),(.12,1.88),.18,5.53),('FrontVisitorStanding',(-2.7,2.7),(4.55,5.2),.18,5.53)]
  areaout={}
  for label,xr,yr,zl,zh in areas:
   c=0
   for i in range(19):
    for j in range(19):
     x=xr[0]+(xr[1]-xr[0])*i/18;y=yr[0]+(yr[1]-yr[0])*j/18
     hit=b.ray_cast(Vector((x,y,zl)),Vector((0,0,1)),zh-zl)
     if hit[0]is not None:hits.append((label,x,y,tuple(hit[0])))
     c+=1
   areaout[label]={'Samples':c,'Bounds':[list(xr),list(yr),[zl,zh]]}
  if hits:print('CLEARANCE_HITS',k,hits[:12],flush=True)
  assert not hits,(k,len(hits),hits[:3])
  # Roof actual geometry above staff: minimum cover of clear staffed bay.
  roof=[]
  for i in range(11):
   for j in range(11):
    x=-2.5+i*.5;y=-1.55+j*.32
    hit=b.ray_cast(Vector((x,y,12)),Vector((0,0,-1)),6.5)
    assert hit[0]is not None and hit[0].z>=5.5,(k,x,y,hit[0])
    roof.append(hit[0].z)
  # Root yaw−90 Roblox, GLB local−Z front=Blender+Y -> world +X.
  lo,hi=lohi;world=[[-120+lo[1],3+lo[2],z0+lo[0]],[-120+hi[1],3+hi[2],z0+hi[0]]]
  assert world[0][0]>=-125 and world[1][0]<=125 and world[0][2]>=-101 and world[1][2]<=101
  # Ground pedestal top 0, actual authoritative canonical center remains local y1 height3.5.
  core=q['GeometryContract']['ShopCounterCore']['NewBounds'];proxyCenter=[(core[0][0]+core[1][0])/2,(core[0][2]+core[1][2])/2,-(core[0][1]+core[1][1])/2];proxySize=[core[1][0]-core[0][0],core[1][2]-core[0][2],core[1][1]-core[0][1]]
  assert core[0][1]-1>=1.12
  # Real interaction is still current marker, player's external staff approach
  # measured 3.6 studs from it, well within existing 18stud NearForge radius.
  # Future actual R6 avatar binding separately required; no inserted test NPC.
  rows[k]={'Bounds':lohi,'WorldBounds':world,'ActualTriangleCount':sum(counts.values()),'MaxIndividualTriangles':max(counts.values()),'ExactRootMarker':markers,'ClearAvatarAndInteractionVolumes':areaout,'RoofCoverageSamples':len(roof),'LowestMeasuredRoofOverStaff':min(roof),'ProposedCounterCollision':{'Center':proxyCenter,'Size':proxySize,'RequiresExactVerifiedArtEdition':True},'ExistingMarkerWorld':[-119,6.5,z0],'ProposedStaffFeetWorld':[-119.67,3.15,z0],'ExternalVisitorCenterWorld':[-115.35,6.5,z0],'OriginalActiveColliderRequiresReviewedUpdate':True}
  checks+=len(roof)+sum(q['Samples']for q in areaout.values())+5
  print('COMPACT_REIMPORT_PASS',k,lohi,sum(counts.values()),checks,flush=True)
gap=rows['IslandServiceKiosk']['WorldBounds'][0][2]-rows['IslandResearchKiosk']['WorldBounds'][1][2];assert gap>5.5
out={'FreshActualGLBImports':rows,'TotalChecks':checks,'PairHorizontalGap':gap,'NativeStudioVerified':False,'NoRuntimeSourceChanged':True,'Important':'New art must not activate with old 13.5x2.2x1.7 proxy; match proposed exact bounds under signed edition and update fallback only with review. R6 native rig fit separate.'}
(P/'reports/COMPACT_SHOP_EXPANDED_R6_ENVELOPE_PROOF.json').write_text(json.dumps(out,indent=2)+'\n')
print('ALL_PASS',checks,'real pair gap',gap,flush=True)
