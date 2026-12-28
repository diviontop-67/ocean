"""Original low-poly, modern cylindrical Starter A exhibit. 31 individually
purchasable physical components, exact shared tank-local coordinate system.
No actor, specimen, room render geometry, prices, asset ID or runtime activation.
Blender X/Y/Z -> Roblox X/-Z/Y (glTF export Y-up)."""
from pathlib import Path
import bpy,bmesh,math,json,hashlib,random,sys
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
TAU=2*math.pi
PREFIX='Exhibit:TankStarterA:'
PIECES={}
MATS={}
PROPOSED=['BasePlate','Pedestal','ServicePanel','LifeSupport','LowerFrame','LowerAccent']+[f'Glass:{i:02}' for i in range(1,9)]+[f'Support:{i:02}' for i in range(1,5)]+['UpperFrame','UpperLip']+[f'Light:{i:02}' for i in range(1,5)]+['WaterFill','Substrate','HabitatStone:01','HabitatStone:02','HabitatPlant:01','HabitatPlant:02','Nameplate']
assert len(PROPOSED)==31
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def mat(name,c,rough=.56,metal=.02,alpha=1.0,emit=None):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*c,alpha)
 n=m.node_tree.nodes['Principled BSDF'];n.inputs['Base Color'].default_value=(*c,1);n.inputs['Roughness'].default_value=rough;n.inputs['Metallic'].default_value=metal;n.inputs['Alpha'].default_value=alpha
 if alpha<1:
  if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
  if hasattr(m,'blend_method'):m.blend_method='BLEND'
 if emit:
  n.inputs['Emission Color'].default_value=(*emit[0],1);n.inputs['Emission Strength'].default_value=emit[1]
 MATS[name]=m;return m

def palette():
 return {
 'stonebase':mat('FrostedIvory_ArchitecturalStone',(.64,.72,.67),.76),
 'pedestal':mat('DeepOceanBlue_Satin',(.040,.125,.176),.5,.08),
 'slate':mat('DuskyTeal_ArchitecturalTrim',(.075,.23,.28),.52,.04),
 'frame':mat('LightPearl_EnamelFrame',(.66,.77,.72),.38,.06),
 'navy':mat('GraphiteOcean_ThinSupport',(.035,.092,.13),.43,.13),
 'accent':mat('SeaGlassAqua_Accent',(.045,.43,.51),.42,.06,emit=((.06,.6,.68),.18)),
 'glass':mat('ClearAqua_GlassPanel',(.60,.89,.96),.13,.02,alpha=.022),
 'seam':mat('InvisibleFlushPaneCaps',(.60,.89,.96),.13,.02,alpha=0.0),
 'water':mat('ClearBlueWaterVolume',(.025,.27,.57),.17,.02,alpha=.048),
 'surface':mat('VisibleClearTintedWaterSurface',(.035,.34,.63),.17,.02,alpha=.112),
 'light':mat('SoftAquaWhite_TankLamp',(.55,.89,.84),.35,.02,emit=((.55,.96,.93),1.3)),
 'sand':mat('PaleRiverSand',(.64,.59,.43),.9),
 'darkrock':mat('WeatheredRiverSlate',(.19,.30,.24),.85),
 'ochrerock':mat('WarmRiverStone',(.46,.37,.22),.9),
 'plant1':mat('FreshRiverGreen',(.10,.40,.16),.72),
 'plant2':mat('FreshOliveLeaf',(.28,.49,.105),.8),
 'plaque':mat('MatteWarmPearl_DisplayPlaque',(.78,.86,.78),.47,.03),
 }

def basename(s):return 'Exhibit_TankStarterA_'+s.replace(':','_')
def add_mesh(s,verts,faces,m,role,inds=None):
 assert s in PROPOSED and s not in PIECES
 me=bpy.data.meshes.new(basename(s)+'_Mesh');me.from_pydata(verts,[],faces);me.update()
 ob=bpy.data.objects.new(basename(s),me);bpy.context.scene.collection.objects.link(ob);materials=m if isinstance(m,list)else [m]
 for mat0 in materials:me.materials.append(mat0)
 if inds is not None:
  assert len(inds)==len(me.polygons)
  for poly,idx in zip(me.polygons,inds):poly.material_index=idx
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
 me.validate();me.update();ob['TT_ConstructionPieceId']=PREFIX+s;ob['TT_ArtistRole']=role
 PIECES[s]=(ob,role);return ob

def lathe(s,profile,n,m,role,scallop=0):
 # One continuous molded body (each physical body one independently owned ID).
 v=[];f=[]
 for j,(z,r) in enumerate(profile):
  for i in range(n):
   a=TAU*i/n; rr=r + scallop*math.sin(math.pi*j/(len(profile)-1))*math.cos(8*a)
   v.append((rr*math.cos(a),rr*math.sin(a),z))
 for j in range(len(profile)-1):
  for i in range(n):
   k=(i+1)%n;a=j*n+i;b=j*n+k;f.append((a,b,b+n,a+n))
 f.extend([tuple(range(n-1,-1,-1)),tuple((len(profile)-1)*n+i for i in range(n))])
 return add_mesh(s,v,f,m,role)

def ring(s,inner,outer,z0,z1,a0,a1,n,m,role,closed=False,seam=None):
 # Thick watertight section. Individual glass panels meet exactly at common
 # angle boundaries. The full ring uses a shared periodic seam.
 N=n if closed else n+1
 v=[]
 for z,r in ((z0,inner),(z0,outer),(z1,inner),(z1,outer)):
  v.extend((r*math.cos(a0+(a1-a0)*j/n),r*math.sin(a0+(a1-a0)*j/n),z)for j in range(N))
 f=[]
 for j in range(n):
  k=(j+1)%N
  f.extend([(j,k,N+k,N+j),(2*N+j,3*N+j,3*N+k,2*N+k),
            (j,2*N+j,2*N+k,k),(N+j,N+k,3*N+k,3*N+j)])
 if not closed:f.extend([(0,N,3*N,2*N),(N-1,3*N-1,4*N-1,2*N-1)])
 if s.startswith('Glass:'):
  assert not closed and seam is not None
  mi=[idx for _ in range(n)for idx in (1,1,0,0)]+[1,1]
  return add_mesh(s,v,f,[m,seam],'IndependentFlushSeamlessClearGlazing',mi)
 return add_mesh(s,v,f,m,role)

def rectangular_piece(s,theta,r,z,w,d,h,m,role,bevel=.035):
 # Beveled single manufactured housing. Tangential width w and radial depth d.
 x,y=r*math.cos(theta),r*math.sin(theta)
 bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z))
 ob=bpy.context.object;ob.name=basename(s);ob.data.name=basename(s)+'_Mesh'
 ob.dimensions=(w,d,h);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 ob.rotation_euler.z=theta-math.pi/2
 if bevel>0:
  modifier=ob.modifiers.new('Rounded cast edges','BEVEL');modifier.width=bevel;modifier.segments=2
  bpy.context.view_layer.objects.active=ob;bpy.ops.object.modifier_apply(modifier=modifier.name)
 ob.data.materials.append(m);ob['TT_ConstructionPieceId']=PREFIX+s;ob['TT_ArtistRole']=role
 PIECES[s]=(ob,role);return ob

def support(s,a,m,lod,upper):
 # Genuine separately paid short seated perimeter clamp. Preserve support
 # identity and contact with matching rim, no visible middle vertical bar.
 v=[];f=[];H=5.7
 levels=[(5.27,4.526,.047,.048),(5.36,4.526,.052,.067),(5.44,4.525,.061,.118),(5.53,4.525,.061,.135),(5.60,4.525,.054,.115)]if upper else[(1.26,4.525,.061,.125),(1.36,4.525,.066,.135),(1.45,4.53,.056,.107),(1.54,4.53,.047,.060),(1.61,4.53,.042,.039)]
 for z,r,rad,tan in levels:
  for dr,dt in ((-rad,-tan),(rad,-tan),(rad,tan),(-rad,tan)):
   v.append(((r+dr)*math.cos(a)-dt*math.sin(a),(r+dr)*math.sin(a)+dt*math.cos(a),z))
 for j in range(len(levels)-1):
  for i in range(4):k=(i+1)%4;f.append((j*4+i,j*4+k,(j+1)*4+k,(j+1)*4+i))
 q=(len(levels)-1)*4;f.extend([(3,2,1,0),tuple(q+j for j in range(4))]);return add_mesh(s,v,f,m,'IndependentSeatedPerimeterClamp')

def rock(s,loc,scale,m,lod,seed):
 rng=random.Random(seed)
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if lod else 2,radius=1,location=loc)
 o=bpy.context.object;o.name=basename(s);o.data.name=basename(s)+'_Mesh'
 for v in o.data.vertices:
  x,y,z=v.co;variation=1+.065*math.sin(7.3*x+3.2*y+seed)+.035*math.cos(5.2*z-4.1*y);v.co.x=x*scale[0]*variation;v.co.y=y*scale[1]*variation;v.co.z=max(1.39-loc[2],z*scale[2]*variation)
 o.data.materials.append(m);o['TT_ConstructionPieceId']=PREFIX+s;o['TT_ArtistRole']='HabitatStone'
 PIECES[s]=(o,'HabitatStone')

def leaf_poly(verts,faces,base,az,length,spread,width,n):
 # A closed stylized tapered leaf, curved along its own original vein.
 # Keep all rear foliage outside the actual usable swim prism.
 B=Vector(base);offset=len(verts);ax=Vector((math.cos(az),math.sin(az),0));ac=Vector((-math.sin(az),math.cos(az),0))
 centers=[B+ax*(spread*t*t)+Vector((0,0,length*t-.12*length*t*t)) for t in [j/n for j in range(n+1)]]
 for j,C in enumerate(centers):
  t=j/n;w=max(.013,width*(.15+.85*math.sin(math.pi*t))*(1-.72*t));th=max(.012,.036*(1-.55*t))
  for dw,dh in ((-w,-th),(w,-th),(w,th),(-w,th)):
   # leaf's subtle blade thickness radial, width transverse
   P=C+ac*dw+ax*dh;verts.append(tuple(P))
 for j in range(n):
  for i in range(4):k=(i+1)%4;faces.append((offset+j*4+i,offset+j*4+k,offset+(j+1)*4+k,offset+(j+1)*4+i))
 faces.extend([tuple(offset+i for i in (3,2,1,0)),tuple(offset+n*4+i for i in range(4))])

def plant(s,base,m,lod,seed):
 rng=random.Random(seed);v=[];f=[]
 # Individual river plant has connected root tuft and its own blade leaves;
 # the individual GLB owns this manufactured botanical decoration only.
 for i in range(6):
  az=TAU*i/6+rng.uniform(-.25,.25)
  leaf_poly(v,f,base,az,rng.uniform(1.08,1.80),rng.uniform(.22,.50),rng.uniform(.14,.22),3 if lod else 7)
 return add_mesh(s,v,f,m,'HabitatPlant')

def construct(lod):
 p=palette();n=32 if lod else 64;a=.125*TAU/2 # 22.5deg; central pane faces main aisle
 lathe('BasePlate',[(-.02,4.38),(.045,4.60),(.17,4.60),(.205,4.50)],n,p['stonebase'],'TankBasePlate')
 lathe('Pedestal',[(.205,4.46),(.29,4.51),(.38,4.43),(.95,4.32),(1.12,4.45),(1.15,4.50)],n,p['pedestal'],'Pedestal',.035)
 rectangular_piece('ServicePanel',-math.pi/2,4.36,.70,1.42,.30,.68,p['slate'],'ServicePanel',.055)
 rectangular_piece('LifeSupport',-math.pi/4,4.31,.73,1.18,.42,.72,p['navy'],'LifeSupportUnit',.07)
 ring('LowerFrame',4.27,4.55,1.15,1.44,0,TAU,n,p['frame'],'LowerRim',True)
 ring('LowerAccent',4.55,4.595,1.245,1.335,0,TAU,n,p['accent'],'LowerAccent',True)
 for i in range(8):
  a0=a+TAU*i/8;a1=a+TAU*(i+1)/8
  ring(f'Glass:{i+1:02}',4.44,4.545,1.395,5.48,a0,a1,4 if lod else 8,p['glass'],'GlassPanel',seam=p['seam'])
 for i in range(4):support(f'Support:{i+1:02}',a+TAU*i/4,p['frame'],lod,i%2==1)
 ring('UpperFrame',4.43,4.58,5.43,5.64,0,TAU,n,p['frame'],'UpperRim',True)
 ring('UpperLip',4.42,4.60,5.64,5.70,0,TAU,n,p['slate'],'UpperLip',True)
 for i in range(4):
  a0=a+TAU*i/4+.025;a1=a+TAU*(i+1)/4-.025
  ring(f'Light:{i+1:02}',4.39,4.43,5.50,5.59,a0,a1,7 if lod else 15,p['light'],'IndividualTankLight')
 water=lathe('WaterFill',[(1.151,4.255),(1.435,4.255),(1.445,4.425),(5.475,4.425),(5.492,4.425)],n,p['water'],'SealedTranslucentWaterVolumeVisual');water.data.materials.append(p['surface'])
 for face in water.data.polygons:face.material_index=1 if all(water.data.vertices[j].co.z>5.485 for j in face.vertices)else 0
 lathe('Substrate',[(1.14,4.26),(1.26,4.36),(1.385,4.36),(1.405,4.28)],n,p['sand'],'ShallowSubstrate')
 rock('HabitatStone:01',(-1.83,-3.03,1.61),(.49,.40,.35),p['darkrock'],lod,57)
 rock('HabitatStone:02',(1.80,-3.03,1.57),(.43,.39,.29),p['ochrerock'],lod,71)
 plant('HabitatPlant:01',(-1.03,-3.22,1.39),p['plant1'],lod,829)
 plant('HabitatPlant:02',(1.05,-3.19,1.39),p['plant2'],lod,613)
 rectangular_piece('Nameplate',math.pi/2,4.38,.76,1.62,.23,.55,p['plaque'],'BlankDynamicPlaque',.045)
 assert set(PIECES)==set(PROPOSED)

def bounds_stats(s,o,role):
 o.data.calc_loop_triangles();P=[tuple(o.matrix_world@v.co) for v in o.data.vertices]
 lo=[min(v[i] for v in P)for i in range(3)];hi=[max(v[i]for v in P)for i in range(3)]
 r=max(math.hypot(v[0],v[1])for v in P);T=len(o.data.loop_triangles)
 assert 0<T<20000 and r<=4.6001 and lo[2]>=-.0201 and hi[2]<=5.7001,(s,r,lo,hi,T)
 return {'PieceId':PREFIX+s,'Object':o.name,'Role':role,'Triangles':T,'VertexCount':len(P),'BoundsBlender':[lo,hi],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'MaxHorizontalRadius':r,'Material':o.data.materials[0].name,'Materials':[m.name for m in o.data.materials]}

def export(selection,path):
 bpy.ops.object.select_all(action='DESELECT')
 for ob in selection:ob.select_set(True)
 bpy.context.view_layer.objects.active=selection[0]
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False,export_extras=True)
 return {'File':str(path.relative_to(ROOT)),'SHA256':SHA(path),'Bytes':path.stat().st_size}

def build(lod):
 global PIECES,MATS
 bpy.ops.wm.read_factory_settings(use_empty=True);PIECES={};MATS={};construct(lod);bpy.context.view_layer.update()
 key='LOD1' if lod else 'Near'
 folder=ROOT/'models'/key;folder.mkdir(parents=True,exist_ok=True)
 if not lod:bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'models'/'StarterA_EditableMaster.blend'))
 rows={}
 for s in PROPOSED:
  o,r=PIECES[s];data=bounds_stats(s,o,r)
  p=folder/(basename(s)+('_LOD1' if lod else '')+'.glb');data.update(export([o],p));rows[PREFIX+s]=data
 p=folder/('StarterA_Assembled_ProofOnly'+('_LOD1' if lod else '')+'.glb')
 assembled=export([PIECES[s][0]for s in PROPOSED],p)
 print('BUILT',key,len(rows),'pieces',sum(v['Triangles']for v in rows.values()),'triangles',assembled['SHA256'],flush=True)
 return {'Pieces':rows,'AssembledProofOnly':assembled,'Triangles':sum(v['Triangles']for v in rows.values()),'MaxLeafTriangles':max(v['Triangles']for v in rows.values())}

if __name__=='__main__':
 a=build(False);b=build(True)
 result={'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'NativeAssetIds':None,'SourceGeneratorSHA256':SHA(Path(__file__)),
 'ExactArchitectLayoutSHA256':'76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879',
 'PreviousEquivalentTankGeometryLayoutSHA256':'6593b9203ce6febdfa9fde10ef9404c05f63c8b66bbe869b2585c94faae45aef',
 'TankId':'TankStarterA','PiecePrefix':PREFIX,'Near':a,'LOD1':b,'PieceCount':len(PROPOSED),
 'TankOriginPlotXYZ':[-8.8,.12,-12.8],'TankYaw':-90,'OuterRadius':4.6,'Height':5.7,
 'CertifiedWetBoxRoblox':{'Center':[0,3.45,0],'Size':[7.2,4.0,4.2]},
 'PrivateFunctionalWetRequiredPieceIds':[PREFIX+s for s in PROPOSED if s in {'BasePlate','Pedestal','LowerFrame','UpperFrame','LifeSupport','WaterFill'} or s.startswith('Glass:') or s.startswith('Support:')],
 'PaidCompletionPieceIds':[PREFIX+s for s in PROPOSED],
 'DecorativeLaterPieceIds':[PREFIX+s for s in PROPOSED if s not in {'BasePlate','Pedestal','LowerFrame','UpperFrame','LifeSupport','WaterFill'} and not s.startswith('Glass:') and not s.startswith('Support:')],
 'NoPrebakedSpecimensOrPrices':True,'WaterVisualIsSingleDistinctPurchasedNonCollidingVolume':True,'ClearGlassAlpha':.022,'InvisibleFlushPaneCapAlpha':0.0,'NoOpaqueMiddleViewingFaceSupports':True,'BlueWaterAlpha':.048,'WaterSurfaceAlpha':.112,'SeparateAssembledProofNotPurchaseAsset':True,'BlenderVersion':bpy.app.version_string}
 (ROOT/'STARTERA_ARTIST_MANIFEST.json').write_text(json.dumps(result,indent=2)+'\n')
 print('MANIFEST',SHA(ROOT/'STARTERA_ARTIST_MANIFEST.json'),flush=True)
