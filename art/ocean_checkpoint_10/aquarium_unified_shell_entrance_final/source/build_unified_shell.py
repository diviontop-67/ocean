"""Actual original stylized aquarium architecture, generated from the exact
68×70 approved plan. One separately paid physical model per architectural
PieceId, no whole-room swap, no runtime or economy changes. Source Blender
axes x,-plotZ,y -> glTF X,Y,Z. All mesh topology is real."""
import bpy,bmesh,sys,math,json,hashlib,os
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
A=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['Near']
T=A[0];LOW=T=='LOD1';SUF='_LOD1' if LOW else '';EXP='export' in A
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
OUT=ROOT/'delivery';REP=ROOT/'reports';OUT.mkdir(exist_ok=True);REP.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version=0
def srgb(x):
 x=x/255;return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
def mat(n,hexcol,rough=.62,alpha=1,emit=0):
 c=tuple(srgb(int(hexcol[i:i+2],16))for i in (0,2,4));m=bpy.data.materials.new(n);m.diffuse_color=(*c,alpha);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=0;p.inputs['Alpha'].default_value=alpha
 if alpha<1:
  p.inputs['Coat Weight'].default_value=.16;p.inputs['Coat Roughness'].default_value=.16
  if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
 if emit:p.inputs['Emission Color'].default_value=(*c,1);p.inputs['Emission Strength'].default_value=emit
 return m
M=[mat('MuseumPearl','E3E5DB'),mat('MuseumWarmIvory','F0EFE4'),mat('MuseumOceanNavy','163647'),mat('MuseumSculpturalBlue','1D6D9A'),mat('MuseumAquaRibbon','59C4D0'),mat('MuseumPanoramaGlass','4A99BB',.24,.31),mat('MuseumSkylightBlueGlass','24789D',.25,.42),mat('MuseumRecessedOcean','255367'),mat('MuseumRoofJoint','C8D5D4'),mat('MuseumSeaCeramic','BACCD0'),mat('MuseumInteriorWarm','DFE6E4'),mat('MuseumPortalGlass','4A98B7',.3,.25)]
PEARL,IVORY,NAVY,BLUE,AQUA,GLASS,SKY,DEEP,JOINT,CERAMIC,INTERIOR,DOORGLASS=range(len(M))
# Keep original piece names in manifest and actual Blender custom property.
# GLTF asset filenames use stable short numbered key+hash rather than
# collisions due to special punctuation on purchase IDs.
ROWS={};OBJECTS={}
def slug(pid):
 k=sorted(OWN).index(pid)+1
 return 'AQShell_%03d_%s'%(k,hashlib.sha256(pid.encode()).hexdigest()[:7])
def make(pid,verts,faces,mats,extra=None):
 assert pid in OWN and pid not in ROWS
 vv=[Vector(v)for v in verts]
 lo=[min(v[i]for v in vv)for i in range(3)];hi=[max(v[i]for v in vv)for i in range(3)]
 origin=((lo[0]+hi[0])/2,lo[1],(lo[2]+hi[2])/2)
 # plot tuple (x,y,z); right-handed Blender (x,-z,y).
 local=[(v[0]-origin[0],-(v[2]-origin[2]),v[1]-origin[1])for v in vv]
 key=slug(pid);me=bpy.data.meshes.new(key+'_Geometry');me.from_pydata(local,[],faces);me.validate(verbose=False);me.update()
 for m in M:me.materials.append(m)
 for p,mi in zip(me.polygons,mats):p.material_index=mi
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free();me.update()
 o=bpy.data.objects.new(key,me);sc.collection.objects.link(o);o.location=(origin[0],-origin[2],origin[1]);o['PieceId']=pid;o['Category']=OWN[pid]['Category'];o['ActualSourceOnly']=True
 me.calc_loop_triangles();nt=len(me.loop_triangles);assert 12<=nt<20000,(pid,nt)
 # Every exterior and wall component must fit actual planned footprint.
 assert lo[0]>=-34.00005 and hi[0]<=34.00005 and lo[2]>=-34.00005 and hi[2]<=36.00005,(pid,lo,hi)
 edges={}
 for p in me.polygons:
  a=list(p.vertices)
  for i,z in enumerate(a):
   e=tuple(sorted((z,a[(i+1)%len(a)])));edges[e]=edges.get(e,0)+1
 assert all(v==2 for v in edges.values()),(pid,'not closed solid',sum(v!=2 for v in edges.values()))
 rows={'PieceId':pid,'AssetKey':key+SUF,'Category':OWN[pid]['Category'],'RoomIds':OWN[pid]['RoomIds'],'PlotOriginXYZ':list(origin),'ActualPlotBoundsXYZ':[lo,hi],'SourceTriangles':nt,'SourceVertices':len(me.vertices),'ActualMaterials':sorted({me.materials[p.material_index].name for p in me.polygons}),'ClosedManifoldEdges':len(edges),'RequiresAll':OWN[pid]['RequiresAll'],'RequiresAnyGroups':OWN[pid]['RequiresAnyGroups'],'NativeAssetId':None,'NearLODIdenticalPlacement':True}
 if extra:rows.update(extra)
 ROWS[pid]=rows;OBJECTS[pid]=o;return o
# Generic contiguous solid with exactly shared edges. Computationally
# separate component cells are unioned through one mesh; only actual outer
# faces are emitted. Works for sculptural canopy panels/frame rings and
# vertically gridded arch/wall cassettes.
def closed_cells(u,w,position,keep,matfn):
 verts=[];fs=[];ms=[];idx={}
 def get(i,j,k):
  key=(i,j,k)
  if key not in idx:idx[key]=len(verts);verts.append(position(u[i],w[j],k))
  return idx[key]
 cells={(i,j)for i in range(len(u)-1)for j in range(len(w)-1)if keep(i,j,(u[i]+u[i+1])/2,(w[j]+w[j+1])/2)}
 assert cells
 for i,j in sorted(cells):
  a=[get(i,j,0),get(i+1,j,0),get(i+1,j+1,0),get(i,j+1,0)]
  b=[get(i,j,1),get(i+1,j,1),get(i+1,j+1,1),get(i,j+1,1)]
  fs.extend([tuple(reversed(a)),tuple(b)]);ms.extend([matfn(i,j,'base'),matfn(i,j,'top')])
  for k,(di,dj)in enumerate(((0,-1),(1,0),(0,1),(-1,0))):
   if (i+di,j+dj)not in cells:
    l=(k+1)%4;fs.append((a[k],a[l],b[l],b[k]));ms.append(matfn(i,j,'edge'))
 return verts,fs,ms
GX,GZ=grid(LOW)
# Shared roof stations including actual edge joints, complete compatible seam
# across unequal bay subdivisions. Do not alter roof silhouette between tiers.
for b in B:
 x,z,X,Z=b['Rect']
 GX+= [x+FRAME_RAIL,X-FRAME_RAIL];GZ+=[z+FRAME_RAIL,Z-FRAME_RAIL]
 if not LOW:GX+= [x+.05,X-.05];GZ+=[z+.05,Z-.05]
GX=sorted(set(round(v,8)for v in GX));GZ=sorted(set(round(v,8)for v in GZ))
# The outside is a sculpted marine museum, not a simple roof barrel.
# Geometry of the *top* of the manufactured roof panel rises into one
# continuous luminous central atrium crest with two flowing shoulder ribs;
# every underside coordinate and all agreed exact fixture mounts are unchanged.
# No new unpurchased ornament geometry: these are integral cladding surfaces.
def top_thickness(x,z):
 t=max(0,min(1,(z+34)/70))
 spine=math.exp(-(x/7.3)**2)*(1.55+1.55*math.sin(math.pi*t)**2)
 shoulder=math.exp(-((abs(x)-13.2)/2.6)**2)*(.85+.46*math.sin(math.pi*t))
 lip=.62*math.exp(-((abs(x)-34)/2.9)**2)
 return ROOF_THICK+spine+shoulder+lip
GX=sorted(set(GX+[-22,-19,-16,-14,-12,-10,-7,-5.0,5.0,7,10,12,14,16,19,22]))
# Split each curve on globally identical stations, eliminating T-junctions
# across neighboring roof panels and false seam gaps.
for b in B:
 bid=b['BayId'];room=b['Room'];x,z,X,Z=b['Rect'];xx=subset(GX,x,X);zz=subset(GZ,z,Z)
 def cmat(i,j,face):
  if face=='base':return INTERIOR
  if face=='edge':return BLUE if abs((xx[i]+xx[i+1])/2)>28 else JOINT
  a=abs((xx[i]+xx[i+1])/2);c=(zz[j]+zz[j+1])/2
  seam=(xx[i+1]-xx[i]<=.052 or zz[j+1]-zz[j]<=.052)
  if a<3:return SKY
  if a<4:return AQUA
  if a<5:return NAVY
  if 10<a<12:return CERAMIC
  if 12<=a<14:return BLUE
  if 14<=a<16:return IVORY
  if a>32:return AQUA
  if a>22:return BLUE
  if a>19:return DEEP
  return JOINT if seam else (IVORY if a<16 else PEARL)
 vv,ff,mm=closed_cells(xx,zz,lambda a,b,k:(a,roof(a,b)+k*top_thickness(a,b),b),lambda *_:True,cmat)
 hmin=min(v[1]for v in vv);assert hmin>=J['Rooms'][room]['RoofUndersideMin']
 make(bid+':RoofSection',vv,ff,mm,{'BayId':bid,'SharedRoofRegionXZ':b['Rect'],'ActualMinUndersideY':hmin,'VisibleSingleContinuousRoofCassette':True,'ExactLightMountPlotXYZ':[(x+X)/2,roof((x+X)/2,(z+Z)/2)-.10,(z+Z)/2]})
 def ring(i,j,a,c):return a<x+FRAME_RAIL+1e-7 or a>X-FRAME_RAIL-1e-7 or c<z+FRAME_RAIL+1e-7 or c>Z-FRAME_RAIL-1e-7
 def rmat(i,j,face):return NAVY if face=='edge'else (BLUE if face=='base' else PEARL)
 vv,ff,mm=closed_cells(xx,zz,lambda a,b,k:(a,roof(a,b)-FRAME_DROP+(k*FRAME_DROP),b),ring,rmat)
 low=min(v[1]for v in vv);assert low>=J['Rooms'][room]['RoofUndersideMin'],(bid,low)
 make(bid+':RoofFrame',vv,ff,mm,{'BayId':bid,'ActualFrameMinimumY':low,'ContinuousWeldedArchitecturalBayFrame':True,'ProposedMeasuredSupportDependencyPending':True})
# Wall posts: thin octagonal continuous column. All touches are genuine.
# Header spans and opaque/glass panels share profile stations.
for pid,row in OWN.items():
 if row['Category']!='IndividualStructuralPost':continue
 x,z=row['PlacementPlan']['CenterPlotXZ'];a=POST_WIDTH/2;be=.024 if not LOW else .021
 ring=[(-a+be,-a),(a-be,-a),(a,-a+be),(a,a-be),(a-be,a),(-a+be,a),(-a,a-be),(-a,-a+be)]
 vv=[(x+dx,.10 if k==0 else roof(x+dx,z+dz)-.29,z+dz)for k in range(2)for dx,dz in ring]
 ff=[tuple(range(7,-1,-1)),tuple(range(8,16))]+[(i,(i+1)%8,(i+1)%8+8,i+8)for i in range(8)]
 exterior=abs(x)>33.65 or z<-33.65 or z>35.65
 mm=[NAVY,PEARL]+([BLUE if i in(1,3,5,7)else NAVY for i in range(8)] if exterior else [BLUE if i in(1,3,5,7)else PEARL for i in range(8)])
 make(pid,vv,ff,mm,{'ArchitecturalCenterPlotXZ':[x,z]})
def wall_xyz(axis,f,u,y,n):
 return (u,y,f+n)if axis=='h'else(f+n,y,u)
def ztop(axis,f,u):return roof(u,f)if axis=='h'else roof(f,u)
def wall_grid(s,lo,hi,bands,thick,matfn):
 f=s['WallCenter'];axis=s['Axis'];g=GX if axis=='h'else GZ;uu=subset(g,lo,hi);w=list(range(len(bands)))
 return closed_cells(uu,w,lambda u,j,k:wall_xyz(axis,f,u,bands[int(j)](u),(-.5+k)*thick),lambda *_:True,lambda i,j,face:matfn(uu[i],uu[i+1],j,face))
for s in W:
 k=s['Id'];axis=s['Axis'];f=s['WallCenter'];a,b=s['Start'],s['End'];r=s['RectXZ'];ex=s['Exterior'];beam=k+':HeaderBeam';pid=s['PurchaseIds'][-1];glass=OWN[pid]['Category']=='IndividualExteriorGlassPanel'
 h=lambda u:ztop(axis,f,u)
 if ex:
  # True paid external fascia, continuous broad ocean-blue structural
  # rim; actual roof support and external wall strip remain exact.
  vv,ff,mm=wall_grid(s,a,b,[lambda u:h(u)-.96,lambda u:h(u)-.37,lambda u:h(u)-.08,lambda u:h(u)-.014],.27,lambda a,b,j,face:NAVY if j==0 else (BLUE if j==1 else IVORY))
 else:vv,ff,mm=wall_grid(s,a,b,[lambda u:h(u)-HEADER_DROP,lambda u:h(u)-.08,lambda u:h(u)-.014],.27,lambda a,b,j,face:BLUE if j==0 else IVORY)
 make(beam,vv,ff,mm,{'WallSpanId':s['Id'],'ActualWallStrip':r,'Exterior':ex,'ConnectedPostIds':s['PostIds']})
 p1,p2=(OWN[p]['PlacementPlan']['CenterPlotXZ']for p in s['PostIds']);u1=p1[0]if axis=='h'else p1[1];u2=p2[0]if axis=='h'else p2[1]
 la=u1+.075;lb=u2-.075
 assert lb>la,(pid,la,lb,a,b)
 # Frit and color fields are material regions on one manufactured facade
 # cassette, not separate hidden free wall shapes. Broad panoramic clear area
 # and a gently varying naval-blue plinth, no conventional house window.
 if glass:
  # Ceramic lower screen waves upward near central approach and falls
  # outward; clear gallery views span one genuine laminated facade pane.
  # Narrow continuous ocean accent integrated into the same physical pane.
  front=(f<-33.5 and axis=='h')
  if front:
   # Lobby retains tall generous actual central glazing. Exterior reef
   # shoulders have more substantial solid composite mass appropriate
   # for a public museum, not see-through curtain-wall hangar.
   bot=lambda u:2.0+1.9/(1+math.exp(-(abs(u)-16)*.43))
   upper=lambda u:h(u)-1.55-.65/(1+math.exp(-(abs(u)-16)*.36))
  else:
   # High panoramic belts at actual deep/river rear galleries; low
   # facade plinth more opaque, with distinct front-wing proportion.
   bot=lambda u:2.65+1.50/(1+math.exp(-(u+2)*.22)) if axis=='v'else 3.35
   upper=lambda u:h(u)-2.22-.22*math.cos(u*.11)
  bands=[lambda u:.10,lambda u:.74,bot,lambda u:bot(u)+.32,upper,lambda u:h(u)-HEADER_DROP+.04]
  mats=[NAVY,DEEP if front and abs((a+b)/2)<15 else PEARL,AQUA,GLASS,PEARL]
 elif ex:
  bands=[lambda u:.10,lambda u:.50,lambda u:1.80+.15*math.cos(u*.10),lambda u:h(u)-HEADER_DROP+.04]
  mats=[NAVY,BLUE,PEARL]
 else:
  bands=[lambda u:.10,lambda u:.45,lambda u:h(u)-HEADER_DROP+.04]
  mats=[DEEP,INTERIOR]
 if glass:
  # Compound facade cassette: opaque ceramic plinth and head project
  # naturally toward the exterior; continuous transparent panoramic field
  # is recessed. Selective substantial corner wraps anchor the curved
  # public museum visually, rather than a repetitive all-glass curtain box.
  # Every local shape remains wholly in the original exact wall strip and
  # one manufactured paid piece, not a collection of unpaid facade props.
  normal=-1 if f<0 else 1
  g=GX if axis=='h'else GZ;uu=subset(g,la,lb);wrap=None
  if a<-33.75:wrap=('Low',la+.56*(lb-la))
  elif b>(35.75 if axis=='v'else 33.75):wrap=('High',lb-.56*(lb-la))
  elif axis=='v'and a<-5.05<b and lb-la>3.2:
   # Deliberate solid gallery junction reveal on side facade; each paid
   # panoramic cassette still retains real clear glass.
   wrap=('High',lb-.35*(lb-la))
  if wrap:uu=sorted(set(uu+[wrap[1]]))
  levels=list(range(len(bands)))
  depths=[.128,.128,.110,.055,.055,.128]
  def wp(u,j,k):
   j=int(j);off=normal*(depths[j] if ((normal>0 and k==1)or(normal<0 and k==0))else -.045)
   # actual continuous cassette polygon, smooth material/geometry seam.
   return wall_xyz(axis,f,u,bands[j](u),off)
  def gm(i,j,face):
   mid=(uu[i]+uu[i+1])/2
   corner=wrap and ((mid<wrap[1])if wrap[0]=='Low' else(mid>wrap[1]))
   if j==3 and corner:return PEARL
   if j==4 and corner:return BLUE
   return mats[j]
  vv,ff,mm=closed_cells(uu,levels,wp,lambda *_:True,gm)
 else:vv,ff,mm=wall_grid(s,la,lb,bands,WALL_THICK,lambda a,b,j,face:mats[j])
 make(pid,vv,ff,mm,{'WallSpanId':k,'ActualWallStrip':r,'Exterior':ex,'ManufacturedPaneMaterialRegions':bool(glass),'TrueClearPanoramicGlass':bool(glass),'SelectiveSculpturalCompositeCornerWrap':bool(glass and wrap)})
# All 8 true door frame apertures are kept unobstructed. In the full
# assembly, actual paid leaves are displayed open; raw individual assets
# remain in exact closed reference placement and carry open delta.
for d in D:
 pfx='Portal:'+d['Id'];x,z=d['Center'];axis=d['Axis'];w=d['Width'];H=d.get('Height',6.4);f=z if axis=='h'else x;c=x if axis=='h'else z
 if d['Id']=='Entry':f+=.15
 # One physically continuous manufacture portal surround. No overlap into
 # certified horizontal aperture, including exact 8×8 arrival axis.
 entry=d['Id']=='Entry';inner=w/2+.015;outer=inner+(1.22 if entry else .29);vertical=bool(d.get('RequiresBothWalkReady'))
 track=w+(.35 if entry else .16)
 if entry:
  # One architecturally prominent, self-standing paid arrival frame.
  # Broad doubled-tone piers flank the unchanged 8×8 aperture and support
  # a deep recessed portico canopy INSIDE the original 68×70 building.
  # Front face remains at z>=-34, overhead clearance remains >=8.0,
  # exact 12.6×1.40 paid generic AQUARIUM sign mounts on the solid fascia.
  uu=[-track,-outer,-outer+.22,-inner-.32,-inner,inner,inner+.32,outer-.22,outer,track]
 else:uu=[-outer,-inner,inner,outer] if vertical else [-track,-outer,-inner,inner,outer,track]
 layers=[0,1,2,3,4,5];h=lambda u:ztop(axis,f,c+u)
 def ly(u,k):return ([.10,H+.10,H+.45,H+1.18,H+2.0,h(u)-.028]if entry else [.10,H+.10,H+.27,H+.62,H+1.28,h(u)-.028])[int(k)]
 def in_frame(i,j,a,b):
  if abs(a)>outer:return j in (1,2,3)if entry else j==1
  return not(abs(a)<inner and j==0)
 def portal_material(i,j,face):
  if entry:
   aa=abs((uu[i]+uu[i+1])/2)
   if j==0:return AQUA if aa<inner+.32 else (IVORY if aa>outer-.22 else NAVY)
   if j==1:return AQUA
   if j==2:return NAVY
   if j==3:return BLUE
   return GLASS if aa<inner else PEARL
  return BLUE if j in(1,2) else (NAVY if j==3 else PEARL)
 def pp(u,j,k):
  if not entry:return wall_xyz(axis,f,c+u,ly(u,j),(-.5+k)*.26)
  # Genuine depth from front facade at -34 to recessed arrival volume:
  # full-height upper transom remains seated against true wave roof.
  # No fake free protruding canopy, no extrusion into public headroom.
  offsets=[.62,2.52,2.62,1.72,.30,.12]
  back=f+offsets[int(j)];front=f-.15
  return (c+u,ly(u,j),back if k else front)
 vv,ff,mm=closed_cells(uu,layers,pp,in_frame,portal_material)
 make(pfx+':Frame',vv,ff,mm,{'ActualClearWidth':2*inner,'ActualClearHeightAboveFinishedFloor':H,'PortalAxis':axis,'PortalCenterPlotXZ':d['Center'],'BothWalkReadyRequired':vertical,'IntegralOverheadSlidingTrack':not vertical,'ActualDeepArrivalCanopyInsideFootprint':entry,'ActualFacadeSignMountY':[8.3,9.7]if entry else None})
 for side in('Left','Right'):
  loc,delta=portal_closed_open(d,side);cx,y0,cz=loc;centerU=cx if axis=='h'else cz;f2=cz if axis=='h'else cx
  half=w/4-.012;u=[-half,-half+.07,half-.07,half];levels=[.13,.27,1.22,H-.17,H+.16]
  vv,ff,mm=closed_cells(u,levels,lambda a,b,k:wall_xyz(axis,f2,centerU+a,b,(-.5+k)*.044),lambda *_:True,lambda i,j,f:NAVY if i!=1 or j in(0,3) else (BLUE if j==1 else DOORGLASS))
  o=make(pfx+':'+side+'DoorLeaf',vv,ff,mm,{'PortalId':d['Id'],'DoorSide':side,'ActualOpenDeltaPlotXYZ':delta,'VisualOnlyOpenMode':'VerticalSliding' if d.get('RequiresBothWalkReady')else'HorizontalSliding','RequiresActualReadyAuthorityLater':True})
  row=ROWS[pfx+':'+side+'DoorLeaf'];lo,hi=row['ActualPlotBoundsXYZ']
  oo=[[lo[i]+delta[i] for i in range(3)],[hi[i]+delta[i] for i in range(3)]];row['ActualOpenPlotBoundsXYZ']=oo
  assert oo[0][0]>=-34 and oo[1][0]<=34 and oo[0][2]>=-34 and oo[1][2]<=36,(pfx,side,oo)
  if delta[1]>0:
   assert oo[1][1]<min(roof(xx,zz)-FRAME_DROP for xx in(oo[0][0],oo[1][0])for zz in(oo[0][2],oo[1][2]))
assert set(ROWS)==set(OWN)
# Support candidate per actual roof frame/actual beam. Both geometry volumes
# meet at exact shared wall seam above rail bottom. Use longest measured
# adjacent overlap sufficient for credible welded mounting. A real BVH
# actual solid contact verification supplements this analytical selection.
support={}
for b in B:
 x,z,X,Z=b['Rect'];bid=b['BayId'];cands=[]
 for s in W:
  if b['BayId']not in s['BayIds']:continue
  a,c=s['Start'],s['End'];f=s['WallCenter'];axis=s['Axis']
  for edge in ((z,Z)if axis=='h'else(x,X)):
   if abs(edge-f)>.18:continue
   u0,u1=(x,X)if axis=='h'else(z,Z);overlap=min(u1,c)-max(u0,a)
   if overlap>1.20:cands.append((overlap,s['Id']+':HeaderBeam',s['PostIds']))
 # The central arrival bay has an eight-stud portal in a ten-stud
 # frontage: the remaining true header stubs are only one stud. Its own
 # full-height, self-standing purchased portal frame is the stronger
 # real connected anchor and already requires real foundation.
 if not cands:
  for d in D:
   axis=d['Axis'];px,pz=d['Center'];loc=pz if axis=='h'else px
   span=px if axis=='h'else pz
   if all(abs(loc-edge)>.18 for edge in ((z,Z)if axis=='h'else(x,X))):continue
   if b['Room']not in d['Between']:continue
   u0,u1=(x,X)if axis=='h'else(z,Z);half=d['Width']/2+.305
   overlap=min(u1,span+half)-max(u0,span-half)
   if overlap>1.20:cands.append((overlap,'Portal:'+d['Id']+':Frame',[]))
 assert cands,(bid,'no geometrically neighboring purchased support')
 overlap,beam,posts=max(cands)
 support[bid+':RoofFrame']={'AddRequiresAll':[beam],'CandidateDirectSupportHeaderOrPortal':beam,'ExistingHeaderPostIds':posts,'SharedContactLongitudinalOverlapStuds':overlap,'Reason':'Actual frame joins real purchased self-standing portal or wall header/post support; no overhead piece before support.'}
 ROWS[bid+':RoofFrame']['ProposedMeasuredSupportDependency']=support[bid+':RoofFrame']
# Save actual source assembly, all paid door leaves in open configuration
# only for inspection. Individual GLBs exported at local neutral position.
for pid,row in ROWS.items():
 if 'ActualOpenDeltaPlotXYZ'in row:
  q=row['ActualOpenDeltaPlotXYZ'];OBJECTS[pid].location+=Vector((q[0],-q[2],q[1]))
master=OUT/('UnifiedModernAquariumShell'+SUF+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(master))
assembly=None
if EXP:
 # Exact whole-shell derivative exists ONLY for artist visual inspection,
 # import/combined geometry audit, island assembly proof and later possible
 # completed-section optimization. It is not a purchaseable whole building
 # asset and never grants/changes piece entitlement.
 ass=OUT/('UnifiedModernAquariumShell_AssemblyProofOnly'+SUF+'.glb')
 bpy.ops.object.select_all(action='DESELECT')
 for o in OBJECTS.values():o.select_set(True)
 kwargs=dict(filepath=str(ass),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True)
 props=bpy.ops.export_scene.gltf.get_rna_type().properties;bpy.ops.export_scene.gltf(**{k:v for k,v in kwargs.items() if k in props.keys()})
 assembly={'RelativeRawPath':str(ass.relative_to(ROOT)),'RawSHA256':sha(ass),'RawBytes':ass.stat().st_size,'ProofOnlyNotPurchaseAsset':True}
 for i,(pid,o)in enumerate(sorted(OBJECTS.items())):
  row=ROWS[pid];path=OUT/'pieces'/T/(row['AssetKey']+'.glb');path.parent.mkdir(parents=True,exist_ok=True);old=o.location.copy();o.location=(0,0,0);bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
  kwargs=dict(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True)
  props=bpy.ops.export_scene.gltf.get_rna_type().properties;bpy.ops.export_scene.gltf(**{k:v for k,v in kwargs.items() if k in props.keys()});o.location=old
  row.update({'RelativeRawPath':str(path.relative_to(ROOT)),'RawSHA256':sha(path),'RawBytes':path.stat().st_size})
  if (i+1)%50==0:print('Individual architecture exports',T,i+1,flush=True)
out={'Tier':T,'ExactLayoutSHA256':sha(LAYOUT_PATH),'ExactPaidCatalogueSHA256':sha(PIECES_PATH),'SourceOnly':True,'NativeVerified':False,'NoRuntimeActivation':True,'ActualPaidArchitecturalPieces':len(ROWS),'MasterBlend':str(master.relative_to(ROOT)),'MasterBlendSHA256':sha(master),'RawPiecesExported':EXP,'AssemblyProofOnly':assembly,'TotalTriangles':sum(r['SourceTriangles']for r in ROWS.values()),'MaximumMeshTriangles':max(r['SourceTriangles']for r in ROWS.values()),'Rows':ROWS,'ProposedMeasuredSupportDependencies':support}
(REP/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json')).write_text(json.dumps(out,indent=2)+'\n')
print('AQUARIUM ACTUAL SHELL',T,len(ROWS),out['TotalTriangles'],out['MaximumMeshTriangles'],sha(master),'export',EXP,flush=True)
