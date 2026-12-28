"""Original species-specific anatomy for three deep-water body plans."""
import math
import bpy
from mathutils import Vector
import procedural_core as C
def raise_tubular_eyes(m):
 # The contiguous skull-lens vertices are deformed, not replaced by floating
 # globes. The outward iris dome becomes a real stalked upward lens.
 s=m.s;L=s['L'];ev={}
 for face,uvs in zip(m.f,m.fuv):
  for i,(u,v) in zip(face,uvs):
   if .755<=u<=.961 and .536<=v<=.742:
    r=math.hypot((u-.858)/.102,(v-.639)/.102)
    ev[i]=min(ev.get(i,1),r)
 for i,r in ev.items():
  if r>=.92:continue
  p=Vector(m.v[i]);side=1 if p.y>0 else -1
  # lift toward upward viewing and draw toward the transparent head center
  # without tearing the stitched skull/eye shared outer ring.
  q=max(0,min(1,(.92-r)/.39));q=q*q*(3-2*q)
  p.z+=.087*L*q;p.y-=side*.014*L*q
  m.v[i]=tuple(p);m.w[i]={'Head':1.}
 m.boss_eye_markers=[((p[0],p[1]-math.copysign(.014*L,p[1]),p[2]+.087*L),(n[0]*.25,n[1]*.30,.92),count)for p,n,count in m.boss_eye_markers]

def head_shield(m,lod,key):
 s=m.s;L=s['L'];d=C.ArtMesh(s,lod)
 # Continuous transparent frontal shield. Lower rim deliberately overlaps
 # existing cranial tissue. No independent floating accessory, no light IDs.
 profile=[(.006,.022,.022),(.035,.079,.090),(.075,.128,.177),(.128,.155,.238),(.180,.160,.250),(.235,.157,.230),(.28,.139,.179),(.313,.124,.137),(.335,.116,.125)]
 nt,na=[(18,30),(12,20),(8,14)][lod];rings=[]
 for i in range(nt+1):
  t=.006+(.335-.006)*i/nt;w,h=C.interp(profile,t);a0=-.14
  ring=[]
  for j in range(na+1):
   a=a0+(math.pi-2*a0)*j/na;z=h*math.sin(a);y=w*math.cos(a)
   # Natural transparent cranial shield blends into actual skull on every
   # rim (both lateral edges plus front/rear), rather than floating beside it.
   edge=min(a-a0,math.pi-a0-a);q=C.smooth_num(edge,0,.32)*C.smooth_num(t,.006,.038)*(1-C.smooth_num(t,.295,.335))
   seated=C.surface(s,t,a,-.0017);raised=C.xyz(s,t,y,z);p=seated.lerp(raised,q)
   ring.append(d.vtx(p,(.5,.5),C.body_weights(s,t)))
  rings.append(ring)
 for i in range(nt):
  for j in range(na):d.face([rings[i][j],rings[i+1][j],rings[i+1][j+1],rings[i][j+1]])
 d.smooth_faces.update(range(len(d.f)))
 mat=bpy.data.materials.new('Transparent_Organic_Dome');mat.use_nodes=True;p=mat.node_tree.nodes.get('Principled BSDF')
 p.inputs['Base Color'].default_value=(.22,.53,.46,1);p.inputs['Alpha'].default_value=.15;p.inputs['Roughness'].default_value=.14;p.inputs['Metallic'].default_value=0.;p.inputs['Specular IOR Level'].default_value=.4
 return d.create(key+'_TransparentHeadShield',mat)

def viper_jaw(m,lod):
 s=m.s;L=s['L'];shape=[(.001,.015,.008,.009,-.073),(.027,.040,.012,.012,-.091),(.061,.065,.014,.013,-.116),(.104,.067,.018,.018,-.124),(.147,.059,.019,.018,-.101),(.183,.047,.018,.017,-.075),(.207,.028,.010,.012,-.053)]
 rr=[];rad=[16,12,8][lod];rows=[13,9,6][lod];m.bind['Jaw']=(C.xyz(s,.195,0,-.060),C.xyz(s,.035,0,-.105),'Head')
 for i in range(rows+1):
  t=.001+.206*i/rows;w,h,b,z=C.interp(shape,t);ring=[]
  for j in range(rad):
   a=math.tau*j/rad;sa=math.sin(a);uv=C.SW['dark']if sa>.55 else C.bodyuv(t,(a+math.pi*.5)%math.tau/math.tau)
   ring.append(m.vtx(C.xyz(s,t,w*math.cos(a),z+(h if sa>=0 else b)*sa),uv,{'Jaw':1.}))
  rr.append(ring)
 for i in range(rows):
  for j in range(rad):m.face([rr[i][j],rr[i+1][j],rr[i+1][(j+1)%rad],rr[i][(j+1)%rad]])
 m.face(rr[0][::-1]);m.face(rr[-1])
 # Natural dentition deliberately curved and physically rooted in actual jaw.
 # No graphic damage or fabricated gameplay consequence.
 for side in (-1,1):
  for j,t in enumerate([.027,.054,.082,.109,.136] if lod<2 else [.027,.064,.106,.14]):
   w,h,b,z=C.interp(shape,t);p=C.xyz(s,t,side*w*.82,z+h*.47)
   ext=[.094,.068,.072,.056,.038][j]
   m.tube([p,p+Vector((.010*L,side*.006*L,ext*.42*L)),p+Vector((.025*L,side*.004*L,ext*.78*L)),p+Vector((.015*L,-side*.003*L,ext*L))],L*(.0054 if j==0 else .0045),6 if lod==0 else 4,C.SW['barbel'],True,'Jaw')
   a=-.51 if side>0 else math.pi+.51;p=C.surface(s,t,a,-.0010);ext2=[.069,.084,.060,.046,.034][j]
   m.tube([p,p+Vector((.006*L,side*.008*L,-.030*L)),p+Vector((-.009*L,side*.005*L,-ext2*.78*L)),p+Vector((-.019*L,0,-ext2*L))],L*.004,6 if lod==0 else 4,C.SW['barbel'],True,'Head')

def clavus(m,lod):
 s=m.s
 # Mola's posterior scalloped muscular fringe, never a forked caudal.
 # One continuous seated posterior membrane, visibly blunt broad end.
 def base(u):return C.xyz(s,.954,0,-.161+.339*u)
 def rim(u):return C.xyz(s,.988+.012*(.5+.5*math.cos(u*math.tau*7)),0,-.168+.355*u)
 m.sheet(base,rim,[25,19,13][lod],[4,3,2][lod],(0,1,0),.004)
