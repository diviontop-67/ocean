"""Original ultra-low profile procedural benthic terrain decals.
Actual authored geometry on canonical flat floor, never colliders. Compact
regional chunk meshes and explicit far LOD. All local world tops <=.098.
"""
import bpy, math, random, json, hashlib, struct, collections, numpy as np
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];M=P/'models';R=P/'reports';plan=P/'source'/'BenthicFloorPlan.json';D=json.load(open(plan));zones=['SunlitShelf','Rootmaze','DeepGrotto','SaltglassReach']
# Distinct muted organic substrate, not checkerboard. Chosen broader
# pigment gradients are visible under water but leave neutral bed visible.
PAL={
 'SunlitShelf':[(.48,.55,.33),(.34,.53,.29),(.19,.45,.27),(.31,.63,.39),(.55,.68,.34),(.25,.61,.54),(.71,.46,.32),(.77,.63,.43),(.54,.37,.51),(.78,.68,.47)],
 'Rootmaze':[(.31,.37,.22),(.25,.44,.23),(.14,.39,.25),(.18,.55,.31),(.38,.53,.26),(.13,.49,.47),(.52,.39,.21),(.63,.48,.30),(.40,.28,.48),(.55,.55,.36)],
 'DeepGrotto':[(.14,.24,.31),(.18,.28,.35),(.13,.31,.37),(.17,.42,.48),(.27,.37,.51),(.16,.61,.65),(.65,.37,.19),(.48,.45,.26),(.38,.28,.56),(.38,.57,.63)],
 'SaltglassReach':[(.56,.57,.38),(.42,.62,.48),(.28,.56,.48),(.36,.69,.59),(.62,.59,.40),(.23,.66,.69),(.80,.40,.38),(.78,.55,.28),(.59,.35,.57),(.82,.71,.48)]}

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def reset():bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.preferences.filepaths.save_version=0

def mats(zone):
 out=[];td=P/'textures';td.mkdir(exist_ok=True);n=192
 X,Y=np.meshgrid(np.arange(n,dtype=np.float64)/n,np.arange(n,dtype=np.float64)/n)
 for j,c in enumerate(PAL[zone]):
  name=f'{zone}_BenthicPigment_{j:02d}';m=bpy.data.materials.new(name);factor=.47 if j<5 else .59 if j<9 else .65;cc=np.array(c)*factor;m.use_nodes=True;m.diffuse_color=(*cc.tolist(),1);b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*cc.tolist(),1);b.inputs['Roughness'].default_value=.95
  # Original seamless organic pigment: broad smooth microbial/algae mottling,
  # curved finer mineral veins, soft small shell/botanical flecks. Not a
  # solid neon paint swatch, no photo, no checkerboard. World-aligned UVs.
  k=(j+1)*.717+zones.index(zone)*1.3
  n1=np.sin(math.tau*(3*X+2*Y)+k)*np.cos(math.tau*(2*X-4*Y)+k*.71)
  n2=np.sin(math.tau*(8*X+6*Y)+k+n1*.72)*np.cos(math.tau*(5*X-9*Y)+k*.43)
  vein=(.5+.5*np.sin(math.tau*(12*X+9*Y)+2.4*n1+.9*n2+k))**5
  fine=np.sin(math.tau*(29*X+21*Y)+k+1.3*n2)*np.sin(math.tau*(18*X-31*Y)+k*.82)
  fac=np.clip(.82+.19*n1+.13*n2+.085*fine+.10*vein,.45,1.27)
  imgRGB=np.clip(cc[None,None,:]*fac[:,:,None],.015,.85)
  # Tiny mineral/shell/sea-flower micro-flecks, hue variation integrated
  # inside the irregular actual patch instead of large flat color islands.
  micro=((np.sin(math.tau*(51*X+43*Y)+k+2.2*n2)*np.cos(math.tau*(42*X-53*Y)+k*.8))>.83).astype(np.float64)
  accent=np.array(c)*(.72 if j>=5 else .60);imgRGB=np.clip(imgRGB*(1-.15*micro[:,:,None])+accent[None,None,:]*.15*micro[:,:,None],.005,.90)
  rgba=np.concatenate((imgRGB,np.ones((n,n,1))),axis=2).astype(np.float32);img=bpy.data.images.new(name+'_OriginalPigment',width=n,height=n,alpha=False,float_buffer=False);img.colorspace_settings.name='sRGB';img.pixels.foreach_set(rgba.ravel());img.filepath_raw=str(td/(name+'.png'));img.file_format='PNG';img.save();img.pack();tex=m.node_tree.nodes.new('ShaderNodeTexImage');tex.image=img;tex.interpolation='Linear';tex.extension='REPEAT';m.node_tree.links.new(tex.outputs['Color'],b.inputs['Base Color'])
  if zone=='DeepGrotto'and j==5:b.inputs['Emission Color'].default_value=(*cc.tolist(),1);b.inputs['Emission Strength'].default_value=.055
  out.append(m)
 return out

def patch(p,lod):
 rng=random.Random(p['Seed']);x,y,z=p['Position'];r=p['Radius'];axis=p['AxisRatio'];a=math.radians(p['YawWorldDeg']);ca,sa=math.cos(a),math.sin(a);kind=p['Kind'];v=[];f=[];ii=[];base=.079+(p['Seed']%251)/251*.010;maxY=.098
 def wr(u,w,h):
  X=x+u*ca-w*sa;Z=z+u*sa+w*ca;return (X,-Z,y+h)
 # Broad - irregular outer shape has varying long lobes and torn fringes.
 n=15 if lod else 30;phase=rng.uniform(0,math.tau);tone=rng.randrange(3);ratio=axis;ring=[0.24,.58,.87] if lod else [.23,.50,.73,.90]
 if kind=='MineralRibbon':ratio*=.58
 if kind=='ShellMineralBed':ratio=min(.91,ratio*.9)
 # Soft surface-interweave, stable exact low height. Edge of outer ring has
 # fractured minor angles; material changes coherent by broad sector.
 v.append(wr(0,0,base+.004))
 for j,rr in enumerate(ring):
  for i in range(n):
   th=i*math.tau/n;lob=.81+.13*math.sin(3*th+phase)+.075*math.cos(5*th-phase*.6)+.055*math.sin(8*th+phase*2);rad=r*rr*lob;u,vv=rad*math.cos(th)+r*.035*math.sin(j*.8+phase),rad*ratio*math.sin(th);v.append(wr(u,vv,base+.002*math.sin(i*.83+j)+.0005*(len(ring)-j)))
 for i in range(n):f.append((0,1+i,1+(i+1)%n));ii.append((3 if kind=='AlgaeVeil' else 1 if kind=='ShellMineralBed' else 2 if kind=='CreepingSeaFlower'else 4)+tone%2)
 for j in range(len(ring)-1):
  o=1+j*n;ne=o+n
  for i in range(n):
   # Winding edges: select material by coherent localized lobe sectors,
   # no regular tile or obvious checkerboard pattern.
   th=i*math.tau/n;k=int((math.sin(2*th+phase+j*.38)+1)*1.49)
   if j==len(ring)-2:co=(0 if k<2 else 1)
   elif kind=='MineralRibbon':co=(4,5,7)[k]
   elif kind=='ShellMineralBed':co=(0,7,1)[k]
   elif kind=='CreepingSeaFlower':co=(2,4,3)[k]
   else:co=(2,3,4)[k]
   # Last outer ring along occasional lobes breaks into fine pigment reeds.
   if j==len(ring)-2 and math.sin(i*1.73+phase)>.80 and i%3==0:continue
   a0=o+i;a1=o+(i+1)%n;b0=ne+i;b1=ne+(i+1)%n;f.extend([(a0,a1,b1),(a0,b1,b0)]);ii.extend([co,co if k!=2 else max(0,co-1)])
 # Small tessellated thin accent patches: shell shards, worn micro-mineral
 # vein ribbons, scattered sea-flower pigments. No upright plant/obstacle.
 if kind in ('ShellMineralBed','CreepingSeaFlower','AlgaeVeil'):
  count=(5 if lod else 13) if kind!='AlgaeVeil' else (3 if lod else 8)
  for j in range(count):
   th=rng.uniform(0,math.tau);rr=r*rng.uniform(.18,.71);u=rr*math.cos(th);w=rr*ratio*math.sin(th);s=r*rng.uniform(.045,.11);rot=rng.uniform(0,math.tau);h=.093+(j%4)*.00075
   if kind=='CreepingSeaFlower':
    cen=len(v);v.append(wr(u,w,min(.098,h+.002)));petal=4 if lod else 6
    for k in range(petal*2):
     ang=rot+k*math.pi/petal;R=s*(1 if k%2==0 else .48);v.append(wr(u+R*math.cos(ang),w+R*.77*math.sin(ang),h))
    for k in range(petal*2):f.append((cen,cen+1+k,cen+1+(k+1)%(petal*2)));ii.append((5,8,6)[(j+tone)%3])
   else:
    # Real very low shell fragments / mineral shards, deliberately asymmetric.
    k=5 if lod else 7;cen=len(v);v.append(wr(u,w,min(.098,h+.002)))
    for i in range(k):
     t=rot+i*math.tau/k;rad=s*(.6+.4*math.sin(i*.8+1));v.append(wr(u+rad*math.cos(t),w+rad*.48*math.sin(t),h-.001))
    for i in range(k):f.append((cen,cen+1+i,cen+1+(i+1)%k));ii.append((7,8,9,6,5)[(j+tone)%5]if kind=='ShellMineralBed' else (3,4,5)[(j+tone)%3])
 if kind=='MineralRibbon':
  for j in range(2 if lod else 3):
   idx=len(v);nn=6 if lod else 11;wide=r*(.042+.019*j);offset=(j-1)*r*.10;col=(5,6,7)[(j+tone)%3]
   for i in range(nn):
    t=i/(nn-1);u=(t-.5)*r*1.30;w=offset+r*.12*math.sin(t*math.tau+j*1.4);c=wide*max(.15,math.sin(t*math.pi));v.extend((wr(u,w-c,.092+j*.0015),wr(u,w+c,.092+j*.0015)))
   for i in range(nn-1):f.extend([(idx+i*2,idx+i*2+1,idx+i*2+3),(idx+i*2,idx+i*2+3,idx+i*2+2)]);ii.extend([col,col])
 assert len(f)==len(ii)
 # Blender coords reverse Roblox Z, triangle orientation needs +Z normals.
 for i,(a,b,c) in enumerate(f):
  va,vb,vc=Vector(v[a]),Vector(v[b]),Vector(v[c]);
  if (vb-va).cross(vc-va).z<0:f[i]=(a,c,b)
 assert all(y+.019<=q[2]<=y+.099 for q in v)
 return v,f,ii

records=[];forproof=[];chunksize=120
for zone in zones:
 for lod in (False,True):
  reset();ma=mats(zone);groups=collections.defaultdict(list)
  for q in D['Patches']:
   if q['Zone']==zone:groups[(math.floor(q['Position'][0]/chunksize),math.floor(q['Position'][2]/chunksize))].append(q)
  info=[]
  for (ix,iz),pp in sorted(groups.items()):
   xx=(ix+.5)*chunksize;zz=(iz+.5)*chunksize;vs=[];fs=[];ids=[]
   for p in pp:
    v,f,ii=patch(p,lod);off=len(vs);vs.extend((a-xx,b+zz,c)for a,b,c in v);fs.extend(tuple(off+j for j in x)for x in f);ids.extend(ii)
   key=f'Benthic_{zone}_Tile_{ix}_{iz}';me=bpy.data.meshes.new(key);me.from_pydata(vs,[],fs);me.update();o=bpy.data.objects.new(key,me);bpy.context.collection.objects.link(o);o.location=(xx,-zz,0);o['TT_NoncollidingVisualOnlyCandidate']=True;o['TT_Zone']=zone
   for m in ma:me.materials.append(m)
   for face,k in zip(me.polygons,ids):face.material_index=k
   uv=me.uv_layers.new(name='UVMap')
   for face in me.polygons:
    for li in face.loop_indices:
     x,y,z=vs[me.loops[li].vertex_index];uv.data[li].uv=((x+60)/120,(y+60)/120)
   me.calc_loop_triangles();ct=len(me.loop_triangles);assert ct<20000,(zone,ix,iz,ct)
   info.append({'Name':key,'TileOriginRobloxXZ':[xx,zz],'PatchCount':len(pp),'Triangles':ct,'Vertices':len(vs)})
  name='BenthicFloor_'+zone+('_LOD1' if lod else '');S=bpy.context.scene;S['TT_BenthicPlanSHA256']=sha(plan);S['TT_NoNativeCollisionOrGameplay']=True;S['TT_MaxVisualFloorOffset']=.098
  bpy.ops.wm.save_as_mainfile(filepath=str(M/(name+'.blend')));bpy.ops.export_scene.gltf(filepath=str(M/(name+'.glb')),export_format='GLB',export_yup=True,export_materials='EXPORT',export_texcoords=True,export_normals=True)
  path=M/(name+'.glb');raw=path.read_bytes();magic,ver,total=struct.unpack_from('<4sII',raw,0);assert magic==b'glTF'and ver==2 and total==len(raw);sz,tag=struct.unpack_from('<I4s',raw,12);g=json.loads(raw[20:20+sz]);counts=[]
  for m in g['meshes']:counts.append(sum(g['accessors'][p['indices']]['count']//3 for p in m['primitives']))
  assert sum(counts)==sum(q['Triangles']for q in info) and max(counts)<20000
  q={'Key':name,'Zone':zone,'LOD':int(lod),'Path':str(path.relative_to(P)),'SHA256':sha(path),'Triangles':sum(counts),'MaxIndividualMeshTriangles':max(counts),'Meshes':len(counts),'PatchCount':sum(p['PatchCount']for p in info),'TileRows':info};records.append(q);print('ACTUAL BENTHIC EXPORT',name,q['Triangles'],'max',q['MaxIndividualMeshTriangles'],'patches',q['PatchCount'],flush=True)
# Fresh import actual binaries and record world vertex and triangle centroid
# positions for independent canonical Lune FloorAt support checks. Sample
# all actual unique quantized vertices, all actual triangle centroids.
for q in records:
 reset();p=P/q['Path'];assert sha(p)==q['SHA256'];bpy.ops.import_scene.gltf(filepath=str(p));obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];samples=set();triangles=0;maxtri=0
 for o in obs:
  me=o.data;me.calc_loop_triangles();triangles+=len(me.loop_triangles);maxtri=max(maxtri,len(me.loop_triangles));world=[o.matrix_world@v.co for v in me.vertices]
  def sample(a):samples.add((round(a.x,5),round(a.z,5),round(-a.y,5)))
  for a in world:sample(a)
  for face in me.loop_triangles:
   aa,bb,cc=(world[i]for i in face.vertices);sample((aa+bb+cc)/3)
 assert triangles==q['Triangles'] and maxtri<20000 and len(obs)==q['Meshes'];q['FreshReimportActualMeshTriangles']=triangles;q['FreshReimportActualSamples']=len(samples);forproof.append({'Key':q['Key'],'Zone':q['Zone'],'SHA256':q['SHA256'],'SamplesRobloxXYZ':sorted(samples)});print('ACTUAL BENTHIC REIMPORT',q['Key'],triangles,len(samples),flush=True)
(R/'BenthicFloorAssetManifest.json').write_text(json.dumps({'SourcePlanSHA256':sha(plan),'Scope':'Original flat visual-only regional ground dressing. Actual raw near/LOD binary + fresh Blender reimport, not native deployment. Canonical source floor/route proof separate.','Assets':records},indent=2));(R/'BenthicActualFloorSamples.json').write_text(json.dumps(forproof,separators=(',',':')));print('BENTHIC DONE',len(records),sum(q['Triangles']for q in records),flush=True)
