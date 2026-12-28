"""Original stylized ocean habitat backdrop models. Genuine mesh apertures,
physical hollow mouths, curved feathered plumes and distinct palettes.
No runtime, creature, reward, placement or Roblox asset-ID changes."""
import bpy,math,random,sys,json,hashlib,bmesh
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];TAU=2*math.pi
KEYS=('Habitat_GlassSpongeBasketColony','Habitat_DeepTubewormField')
roles={};mats={};metadata={}

def material(name,c,rough=.66,metal=0,emit=None):
 if name in mats:return mats[name]
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*c,1);p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
 if emit:p.inputs['Emission Color'].default_value=(*emit[0],1);p.inputs['Emission Strength'].default_value=emit[1]
 mats[name]=m;return m

def msh(name,verts,faces,mat,role,weld=False):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);me.materials.append(mat)
 if weld:
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
 me.validate();me.update();roles.setdefault(role,[]).append(o);return o

def tube(name,points,radii,segments,mat,role,caps=True):
 pts=[Vector(p)for p in points];vv=[];ff=[]
 for j,(p,r) in enumerate(zip(pts,radii)):
  d=(pts[min(j+1,len(pts)-1)]-pts[max(j-1,0)]).normalized();ref=Vector((0,0,1))
  if abs(d.dot(ref))>.90:ref=Vector((0,1,0))
  u=d.cross(ref).normalized();v=d.cross(u).normalized()
  vv.extend([tuple(p+r*(u*math.cos(TAU*i/segments)+v*math.sin(TAU*i/segments)))for i in range(segments)])
 for j in range(len(pts)-1):
  for i in range(segments):
   a=j*segments+i;b=j*segments+(i+1)%segments;ff.append((a,b,b+segments,a+segments))
 if caps:ff.extend((tuple(range(segments-1,-1,-1)),tuple((len(pts)-1)*segments+i for i in range(segments))))
 return msh(name,vv,ff,mat,role)

def rock(name,c,scale,mat,role,seed,lod):
 rng=random.Random(seed);bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if lod else 2,radius=1,location=c);o=bpy.context.object;o.name=name
 for v in o.data.vertices:
  # Low irregular mineral foundation, intentionally coherent broad facets.
  v.co.x*=scale[0]*(.91+.18*rng.random());v.co.y*=scale[1]*(.91+.18*rng.random());v.co.z*=scale[2]*(.93+.14*rng.random());v.co.z=max(v.co.z,-c[2]-.06)
 o.data.materials.append(mat);roles.setdefault(role,[]).append(o);return o

def palette():
 return {
 'slate':material('Deep_Manganese_Slate',(0.045,.065,.082),.82),
 'blueStone':material('Deep_BlueGrey_Mineral',(.075,.137,.155),.79),
 'chalk':material('GlassSponge_PaleIvory',(.68,.76,.66),.49),
 'pearl':material('GlassSponge_Pearl_Celadon',(.45,.70,.61),.48),
 'aqua':material('GlassSponge_ColdAqua_Helix',(.40,.64,.56),.53),
 'bone':material('Tubeworm_Ivory_Calcium',(.74,.69,.53),.72),
 'sand':material('Tubeworm_WarmSand_Tube',(.43,.39,.26),.76),
 'rim':material('Tubeworm_PaleRim',(.83,.83,.67),.56),
 'open':material('Tubeworm_InnerMaroon',(.11,.026,.032),.77),
 'blood':material('Tubeworm_Carmine_Gills',(.48,.025,.037),.58),
 'scarlet':material('Tubeworm_CoralRed_Gills',(.80,.105,.059),.60),
 'darkred':material('Tubeworm_Wine_Ridge',(.38,.037,.058),.62),
 'sulfur':material('Vent_Ochre_Mineral_Fleck',(.38,.22,.083),.84),
 }

def smoothprofile(t,controls):
 for i in range(1,len(controls)):
  a,ra=controls[i-1];b,rb=controls[i]
  if t<=b:
   u=(t-a)/(b-a);u=u*u*(3-2*u);return ra+(rb-ra)*u
 return controls[-1][1]

# ORIGINAL Euplectella-like lattice. Real wall openings, inward walls and
# inner wall; contiguous shell surfaces share exact coordinates along edges.
# Irregular growth, not replicated industrial pipe mesh or opacity texture.
def sponge_vase(name,xy,zbase,height,radius,bend,seed,matkey,lod,m):
 rng=random.Random(seed);phase=rng.uniform(0,TAU);twist=rng.uniform(-.58,.58);n=10 if lod else 12;nr=6 if lod else 9
 # Varied ring spacing and angular sectors, preserving actual base/end.
 tt=[0.0]+[i/nr+rng.uniform(-.018,.018)for i in range(1,nr)]+[1.0]
 aa=[0.0]+[TAU*i/n+rng.uniform(-.045,.045)for i in range(1,n)]+[TAU]
 def at(t,a,inside):
  ang=a+phase+twist*t+.075*math.sin(2*math.pi*t+phase)+.035*math.sin(3*a+phase)*math.sin(math.pi*t)
  ring=smoothprofile(t,[(0,.25),(.12,.43),(.33,.78),(.57,1.02),(.78,1.03),(1,.78)])
  radial=radius*ring*(1+.047*math.sin(3*a+phase)+.028*math.cos(5*a+twist+1.8*t))
  radial=max(.16,radial-(.125 if not lod else .12)*inside)
  # Bent narrow root with broad organic shoulder and ruffled opening.
  cx=xy[0]+bend[0]*(t*t)+.13*math.sin(math.pi*t)*math.sin(phase)
  cy=xy[1]+bend[1]*(t*t)+.13*math.sin(math.pi*t)*math.cos(phase)
  z=zbase+height*t+.13*math.sin(3*a+phase)*t**5+.07*math.cos(5*a-phase)*t**6
  return (cx+math.cos(ang)*radial,cy+math.sin(ang)*radial,z)
 vv=[];ff=[];holes=0
 def face(p):
  a=len(vv);vv.extend(p);ff.append(tuple(range(a,a+len(p))))
 for j in range(nr):
  t0,t1=tt[j:j+2];dt=t1-t0
  for k in range(n):
   a0,a1=aa[k:k+2];da=a1-a0
   # Slightly elongated diamond apertures: actual coarse biological lace.
   o=[(t0,a0),(t0,a1),(t1,a1),(t1,a0)]
   # Alternate individual aperture shape, no identical checkerboard.
   g=.082+.018*math.sin(k*1.71+j*.73+phase);sx=.027*math.sin(k+j+phase);sy=.032*math.cos(k*.82+j+phase)
   q=[(t0+dt*(g+sy),a0+da*(.40+sx)),(t0+dt*(.43+sy),a0+da*(1-g+sx)),(t0+dt*(1-g+sy),a0+da*(.60+sx)),(t0+dt*(.57+sy),a0+da*(g+sx))]
   # At stem base keep lower tiny cells solid, no zero-width holes.
   outer=[at(t,a,0)for t,a in o];inner=[at(t,a,1)for t,a in o]
   if j==0 and k%2==0:face(outer);face(inner[::-1]);continue
   Q=[at(t,a,0)for t,a in q];I=[at(t,a,1)for t,a in q]
   for i in range(4):
    l=(i+1)%4;face([outer[i],outer[l],Q[l],Q[i]]);face([inner[i],I[i],I[l],inner[l]]);face([Q[i],Q[l],I[l],I[i]])
   holes+=1
 # Actual hollow open top and closed bottom annuli, no fake shader cutout.
 for i in range(n):
  a,b=aa[i],aa[i+1]
  for t in (0.,1.):face([at(t,a,0),at(t,b,0),at(t,b,1),at(t,a,1)])
 msh(name+'_PerforateShell',vv,ff,m[matkey],matkey,weld=True)
 # Helical silica growth ribs follow the actual outside of the shell and
 # physically contact the shell. Thin enough to retain actual holes.
 for i in range(3 if lod else 4):
  a0=TAU*i/(3 if lod else 4);steps=9 if lod else 15
  pts=[at(.08+.88*s/steps,a0+.88*math.pi*s/steps,0)for s in range(steps+1)]
  rad=[.054+(.025*math.sin(math.pi*s/steps))for s in range(steps+1)]
  tube(name+'_SilicaRidge'+str(i),pts,rad,5 if lod else 7,m['aqua']if i%3==0 else m['chalk'],'RidgesAqua'if i%3==0 else 'RidgesIvory')
 # White ruffled rim grows around the actual aperture.
 rim=[at(1,TAU*i/n,0)for i in range(n+1)]
 tube(name+'_RuffledMouth',rim,[.105]*(n+1),5 if lod else 8,m['chalk'],'Rim',caps=False)
 # Actual root touches mineral mound; braided basal spicules anchor.
 for i in range(4 if lod else 7):
  a=TAU*i/(4 if lod else 7)+phase;base=at(.045,a,0);end=(xy[0]+math.cos(a)*(.66*radius),xy[1]+math.sin(a)*(.66*radius),max(.13,zbase-.34));mid=((base[0]+end[0])*.5,(base[1]+end[1])*.5,zbase-.06)
  tube(name+'_RootSpicule'+str(i),[base,mid,end],[.105,.087,.045],5 if lod else 7,m['pearl'],'Roots')
 return holes

def build_sponge(lod,m):
 # Hard substrate, not a rectangular pedestal. Overlapping irregular low
 # mineral stones remain inside permitted backdrop envelope.
 stones=[((-.4,.0,.55),(3.7,2.8,.61),'slate'),((-3.35,.55,.43),(1.8,1.8,.49),'blueStone'),((3.1,.55,.5),(2.0,1.75,.55),'slate'),((1.45,-2.2,.36),(1.9,1.45,.42),'blueStone'),((-1.5,2.3,.34),(1.65,1.45,.39),'slate'),((4.3,-.65,.25),(1.0,.88,.29),'blueStone'),((-4.5,-.4,.22),(1.12,.78,.26),'blueStone')]
 for i,(p,s,k) in enumerate(stones):rock('Substrate_'+str(i),p,s,m[k],k,400+i,lod)
 # Asymmetric massive central vase and four smaller clearly different
 # vessels at genuine grouped habitat scale. Y origin is seabed.
 bodies=[((-.55,-.10),.98,9.40,1.72,(.68,.12),110,'chalk'),((-3.20,.64),.71,6.68,1.23,(-.56,.38),111,'pearl'),((3.04,.77),.77,7.25,1.42,(.51,-.45),112,'chalk'),((1.48,-2.25),.63,4.54,.88,(.21,-.15),113,'pearl'),((-1.42,2.18),.62,5.25,1.04,(-.33,.26),114,'chalk')]
 hs=[sponge_vase('Basket_%02d'%i,*x,lod,m)for i,x in enumerate(bodies)]
 metadata.update({'Vases':len(bodies),'RealOpenApertures':sum(hs),'PerVaseOpenings':hs,'Silhouette':'Hollow curved perforated basket, pearl/ivory/celadon silica ridges. No alpha texture.'})

# Curved, hollow individual worm tubes (open dark mouth geometry, not a
# solid pipe or cone). Real layered leaf-like gill fronds.
def tube_surface(name,x,y,z0,height,r,bend,seed,lod,mat,role,m):
 phase=random.Random(seed).uniform(0,TAU);n=7 if lod else 12;steps=5 if lod else 9
 def center(t):return (x+bend[0]*1.48*t*t+.27*math.sin(math.pi*t)*math.sin(phase),y+bend[1]*1.48*t*t+.20*math.sin(math.pi*t)*math.cos(phase),z0+height*t)
 def ring(t,a,inside=0):
  cx,cy,z=center(t);R=r*(.95+.15*math.sin(math.pi*t)+.067*math.sin(TAU*t+phase)*math.sin(math.pi*t)+.12*t**5)*(1+.068*math.sin(3*a+phase+.18*t));R-=inside
  return (cx+R*math.cos(a),cy+R*math.sin(a),z+.028*math.sin(3*a+phase)*t**4)
 vv=[];ff=[]
 for j in range(steps+1):
  t=j/steps;vv.extend([ring(t,TAU*i/n)for i in range(n)])
 for j in range(steps):
  for i in range(n):
   a=j*n+i;b=j*n+(i+1)%n;ff.append((a,b,b+n,a+n))
 # Inside wall and dark cavity actual lower cap, genuine top rim annulus.
 inner_start=len(vv);vv.extend([ring(1,TAU*i/n,r*.24)for i in range(n)]);vv.extend([ring(.91,TAU*i/n,r*.28)for i in range(n)]);top=steps*n
 for i in range(n):
  j=(i+1)%n;ff.extend([(top+i,top+j,inner_start+j,inner_start+i),(inner_start+i,inner_start+j,inner_start+n+j,inner_start+n+i)])
 ff += [tuple(range(n-1,-1,-1)),tuple(inner_start+n+i for i in range(n))]
 msh(name+'_HollowTube',vv,ff,mat,role,weld=True)
 rim=[ring(1,TAU*i/n,.02)for i in range(n+1)];tube(name+'_IvoryGrowthRim',rim,[.043 if lod else .055]*(n+1),5 if lod else 7,m['rim'],'Rims',caps=False)
 mouth=center(1);depth=center(.93)
 # dark bottom cavity overlaps actual internal lower region, preserving
 # open rim even with a retracted worm. No transparent fake hole.
 tube(name+'_CavityPlug',[depth,(depth[0],depth[1],depth[2]+.06)],[r*.60,r*.59],n,m['open'],'Interior')
 return mouth,phase

def plume_blade(name,root,tip,width,heading,fold,lod,mat,role):
 a,b=Vector(root),Vector(tip);d=(b-a).normalized();side=Vector((math.cos(heading),math.sin(heading),0));side=(side-d*side.dot(d)).normalized();normal=d.cross(side).normalized();n=3 if lod else 5
 vv=[];ff=[]
 for i in range(n+1):
  t=i/n;mid=a+(b-a)*t+normal*(.18*math.sin(math.pi*t));w=width*(.13+.87*math.sin(math.pi*t)**.52);s=side*math.cos(fold*t)+normal*math.sin(fold*t);th=.043 if lod else .048;crest=normal*w*.15
  for sign in (1,-1):vv += [tuple(mid-s*w+normal*sign*th),tuple(mid+crest+normal*sign*th),tuple(mid+s*w+normal*sign*th)]
 for i in range(n):
  aa=i*6;bb=(i+1)*6;ff +=[(aa,aa+1,bb+1,bb),(aa+1,aa+2,bb+2,bb+1),(aa+3,bb+3,bb+4,aa+4),(aa+4,bb+4,bb+5,aa+5),(aa,bb,bb+3,aa+3),(aa+2,aa+5,bb+5,bb+2)]
 ff +=[(0,3,4,1),(1,4,5,2),(n*6,n*6+1,n*6+4,n*6+3),(n*6+1,n*6+2,n*6+5,n*6+4)]
 return msh(name,vv,ff,mat,role)

def worm(name,spec,seed,lod,m):
 x,y,h,r,bx,by,openflag=spec;z0=.36+.09*math.sin(seed)
 tongue,phase=tube_surface(name,x,y,z0,h,r,(bx,by),seed,lod,m['bone' if seed%4 else 'sand'],'IvoryTubes'if seed%4 else 'SandTubes',m)
 xx,yy,zz=tongue
 if not openflag:
  # genuine retracted red crown barely above rim, no fake interaction.
  tube(name+'_RetractedCrown',[(xx,yy,zz-.10),(xx,yy,zz+.10),(xx+.015,yy,zz+.14)],[.66*r,.64*r,.24*r],6 if lod else 9,m['darkred'],'Burgundy');return 0
 scale=(.90+.36*(h/7.5));plumeheight=1.48*scale;lean=Vector((.13*math.cos(phase),.13*math.sin(phase),0))
 a=Vector((xx,yy,zz-.14));b=Vector((xx,yy,zz+plumeheight))+lean
 centerpts=[tuple(a),tuple(a.lerp(b,.27)),tuple(a.lerp(b,.60)),tuple(a.lerp(b,.84)),tuple(b)]
 tube(name+'_CarmineGillCore',centerpts,[r*.57,r*.60,r*.52,r*.29,r*.08],6 if lod else 10,m['blood'],'CoreGills')
 # Distinct thick feather-like crown, rising overlapping plumules,
 # bright tips and wine-colored deeper ridges. No foliage-style branches.
 count=5 if lod else 7
 for i in range(count):
  ang=phase+TAU*i/count;dy=.81+.12*math.sin(i*1.71+seed);t=.13+.08*(i%3)
  root=a.lerp(b,t);tip=a.lerp(b,dy)+Vector((math.cos(ang)*r*(1.18+.27*math.sin(i)),math.sin(ang)*r*(1.18+.27*math.sin(i)),.09*math.sin(i*2+seed)))
  key='scarlet'if i%3!=0 else 'darkred';plume_blade(name+'_Plumule_%02d'%i,root,tip,.247*scale*(.9+.12*math.sin(i+phase)),ang+math.pi*.47,.15*math.sin(i+phase),lod,m[key],'RedFeathers'if key=='scarlet'else'WineFeathers')
 return count

def build_tubes(lod,m):
 rocks=[((-.6,-.2,.45),(3.1,2.38,.51),'slate'),((3.02,.1,.33),(1.75,1.55,.39),'blueStone'),((-2.75,.25,.41),(1.8,1.62,.47),'slate'),((-.2,2.32,.3),(1.65,1.2,.36),'blueStone'),((1.35,-2.22,.25),(1.8,1.25,.31),'slate'),((-1.8,-2.14,.25),(1.45,1.15,.31),'blueStone'),((2.93,1.83,.218),(.55,.46,.30),'slate')]
 for i,(p,s,k)in enumerate(rocks):rock('Volcanic_Stone_'+str(i),p,s,m[k],k,800+i,lod)
 # Small local mineral fragments at the true substrate, not huge rocks
 # masking the biologically recognizable pale stems.
 for i,(x,y,z)in enumerate([(-3.8,-.6,.45),(3.9,.8,.39),(-.8,-2.9,.32),(1.8,2.62,.36),(-3.1,1.54,.40),(2.6,-1.95,.35)]):rock('MineralAccent_'+str(i),(x,y,z),(.40,.31,.28),m['sulfur'],'Mineral',633+i,lod)
 # x,y, tube height, radius, actual bend x/y, exposed crown yes; arranged
 # as organic uneven dense field (not a uniform circular ring).
 specs=[(-.15,.5,7.78,.34,-.22,.18,True),(-1.17,.0,6.83,.30,-.34,.12,True),(1.02,.42,7.31,.32,.25,.17,True),(-2.0,.78,5.70,.30,-.42,.08,True),(2.02,1.1,6.70,.31,.38,.12,True),(-.35,1.66,6.20,.25,.0,.22,True),(.68,1.58,5.28,.245,.2,.24,True),(-2.7,-.14,4.5,.26,-.42,-.12,True),(2.73,-.21,5.56,.29,.45,-.15,True),(-1.2,-1.12,4.80,.27,-.27,-.34,True),(.04,-.88,5.67,.28,-.08,-.33,True),(1.27,-.95,4.31,.25,.24,-.21,True),(-2.66,1.52,3.91,.23,-.37,.16,False),(2.93,1.83,3.89,.24,.29,.28,True),(-3.51,.27,3.23,.22,-.5,.12,True),(3.57,.47,3.25,.22,.47,-.15,False),(-2.01,-1.97,3.46,.225,-.35,-.38,True),(.66,-2.0,3.00,.23,.18,-.29,False),(2.12,-1.85,3.54,.23,.25,-.43,True),(-.98,2.32,3.82,.22,-.10,.30,True),(1.48,2.36,3.13,.20,.22,.38,True)]
 counts=[worm('RiftiaInspired_%02d'%i,s,1551+i,lod,m)for i,s in enumerate(specs)]
 metadata.update({'Tubeworms':len(specs),'ExposedPlumes':sum(q>0 for q in counts),'RetractedCrowns':sum(q==0 for q in counts),'IndividualPlumules':sum(counts),'Silhouette':'Pale curved hollow worm tubes, thick red feathered gills, dark uneven mineral ground.'})

def combine(key):
 out=[]
 for role,objs in roles.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objs:o.select_set(True)
  bpy.context.view_layer.objects.active=objs[0]
  if len(objs)>1:bpy.ops.object.join()
  o=bpy.context.object;o.name=key+'_'+role;o.data.name=o.name+'_Mesh';bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR');bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
  unique={m.name for m in o.data.materials if m};assert len(unique)==1,unique;ma=o.data.materials[0];o.data.materials.clear();o.data.materials.append(ma)
  for poly in o.data.polygons:poly.material_index=0
  o.data.validate(verbose=False);o.data.update();out.append(o)
 return out

def inspect(key,objects):
 points=[];le=[]
 for o in objects:
  o.data.calc_loop_triangles();verts=[tuple(o.matrix_world@v.co)for v in o.data.vertices];points.extend(verts);n=len(o.data.loop_triangles);assert 0<n<20000,(o.name,n)
  le.append({'Name':o.name,'Triangles':n,'Vertices':len(verts),'Material':o.data.materials[0].name})
 lo=[min(p[i]for p in points)for i in range(3)];hi=[max(p[i]for p in points)for i in range(3)];radius=max(math.hypot(p[0],p[1])for p in points)
 limit=(7.5,11.0) if KEYS[0] in key else (6.2,10.5);assert radius<=limit[0] and -.18<=lo[2]<=.02 and hi[2]<=limit[1],(key,lo,hi,radius)
 return {'BoundsBlender':[lo,hi],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'HorizontalVertexRadius':radius,'MaxAllowedRadius':limit[0],'MaxAllowedHeight':limit[1],'TotalTriangles':sum(x['Triangles']for x in le),'LargestLeafTriangles':max(x['Triangles']for x in le),'Leaves':le}

def build(key,lod):
 global roles,mats,metadata
 bpy.ops.wm.read_factory_settings(use_empty=True);roles={};mats={};metadata={};full=key+('_LOD1'if lod else '')
 (build_sponge if key==KEYS[0] else build_tubes)(lod,palette());objects=combine(full);data=inspect(key,objects);out=ROOT/'models'/key;out.mkdir(parents=True,exist_ok=True)
 if not lod:bpy.ops.wm.save_as_mainfile(filepath=str(out/(key+'.blend')))
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 path=out/(full+'.glb');bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False)
 data.update({'Key':full,'SourceOnly':True,'NativeVerified':False,'NativePublished':False,'SHA256':hashlib.sha256(path.read_bytes()).hexdigest(),'Bytes':path.stat().st_size,'ArtistDesign':metadata,'Axis':'Blender +X,+Y forward,+Z; Roblox +X,-Z forward,+Y','BlenderVersion':bpy.app.version_string});(out/(full+'_ArtistStats.json')).write_text(json.dumps(data,indent=2)+'\n');print('BUILT',full,data['TotalTriangles'],'max leaf',data['LargestLeafTriangles'],'radius',data['HorizontalVertexRadius'],'bounds',data['BoundsRoblox'],metadata,flush=True)
if __name__=='__main__':
 requested=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else KEYS
 assert all(k in KEYS for k in requested)
 for key in requested:build(key,False);build(key,True)
