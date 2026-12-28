"""Actual individually purchased unified aquarium architectural fixtures.
Exact 884 plan IDs and 32 roof mounts, no runtime/native state or free pieces.
Blender X=Roblox X, Y=-Roblox Z, Z=Roblox Y. Visual source only.
"""
import bpy,math,json,hashlib
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];A=P.parent
K=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
L=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(K)=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
kit=json.loads(K.read_text());plan=json.loads(L.read_text())
PAL={'Ivory':'E3E5DB','PaleLimestone':'D9DACE','Navy':'163647','Marine':'227A9D','Aqua':'6FC8D5','Seal':'183447','DarkSlate':'435D66','SoftGray':'A6B6B6','CoolGlass':'428EA9','WhiteLight':'EFF7F1','BlueLight':'ACEDFA','WarmLight':'F4E6CC','TextWhite':'EAF2EB','Gold':'B39A67','WaveMarine':'236D9B','ReefTeal':'167E86','ReefCoral':'D77975','Jade':'32856E','Amber':'D6AD60','RiverLeaf':'527E55','DeepIndigo':'343C79','DeepViolet':'7A65B6','ApexDeep':'17476F','ApexCyan':'30BFD5','VioletGlow':'D7BEFF','MintGlow':'B8F7DB','AmberGlow':'FFE2A3','CyanGlow':'8CF5FF','CoralGlow':'FFD4C4','SignStarterGold':'EFB64D','SignReefTeal':'1DB5AA','SignBrineJade':'46A86B','SignRiverLeaf':'96BE65','SignDeepViolet':'8E72DB','SignApexBlue':'258CCF','SignWarmCoral':'F87B65','SignInk':'12324A','SignWhite':'FFF6E0','SignCyan':'90F1E6'}
M={};ROOT=None
def linear(x):return x/12.92 if x<.04045 else((x+.055)/1.055)**2.4
def col(h):return tuple(linear(int(h[i:i+2],16)/255)for i in(0,2,4))+(1,)
def initialize():
 global M,ROOT
 bpy.ops.wm.read_factory_settings(use_empty=True);M={}
 for k,h in PAL.items():
    m=bpy.data.materials.new('Interior_'+k);m.diffuse_color=col(h);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=col(h);b.inputs['Roughness'].default_value=.61
    if k in('WhiteLight','BlueLight','WarmLight','VioletGlow','MintGlow','AmberGlow','CyanGlow','CoralGlow'):
      b.inputs['Emission Color'].default_value=col(h);b.inputs['Emission Strength'].default_value=1.7
    M[k]=m
 ROOT=bpy.data.objects.new('PieceRoot',None);bpy.context.collection.objects.link(ROOT);ROOT['AuthoredVisualOnly']=True;ROOT['NativeAssetIdPending']=True
def block(name,c,dim,k,bevel=.04):
 bpy.ops.mesh.primitive_cube_add(size=1,location=(c[0],-c[2],c[1]));o=bpy.context.object;o.name=name;o.data.name=name+'__Mesh';o.dimensions=(dim[0],dim[2],dim[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel:
    mod=o.modifiers.new('ArchitecturalChamfer','BEVEL');mod.width=bevel;mod.segments=1;mod.limit_method='ANGLE';bpy.ops.object.modifier_apply(modifier=mod.name)
 o.data.materials.append(M[k]);o.parent=ROOT;return o
def cyl(name,c,r,height,k,n=16):
 bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=height,location=(c[0],-c[2],c[1]));o=bpy.context.object;o.name=name;o.data.name=name+'__Mesh';o.data.materials.append(M[k]);o.parent=ROOT;return o
def oval_ring(name,c,rx,rz,thick,height,k,n=24):
 # Closed actual ring with absolute solid near/far bounds.
 verts=[];faces=[]
 for y in(-height/2,height/2):
  for r in (0,1):
   for i in range(n):
    t=i*2*math.pi/n;vx=c[0]+(rx-(thick if r else 0))*math.cos(t);vz=c[2]+(rz-(thick if r else 0))*math.sin(t);verts.append((vx,-vz,c[1]+y))
 for i in range(n):
  j=(i+1)%n
  faces.extend([(i,j,2*n+j,2*n+i),(n+i,3*n+i,3*n+j,n+j),(i,n+i,n+j,j),(2*n+i,2*n+j,3*n+j,3*n+i)])
 me=bpy.data.meshes.new(name+'__Mesh');me.from_pydata(verts,[],[tuple(reversed(f)) for f in faces]);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.parent=ROOT;me.materials.append(M[k]);return o
def text_label(name,words,c,width,height,mat='TextWhite'):
 # Static gallery label only. Owner text intentionally absent.
 d=bpy.data.curves.new(name,'FONT');d.body=words;d.align_x='CENTER';d.align_y='CENTER';d.size=.26;d.extrude=.004;d.resolution_u=2
 o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=(c[0],-c[2],c[1]);o.rotation_euler=(math.pi/2,0,0);o.parent=ROOT;d.materials.append(M[mat]);bpy.context.view_layer.update()
 if o.dimensions.x>width or o.dimensions.z>height:
    s=min(width/max(o.dimensions.x,1e-8),height/max(o.dimensions.z,1e-8));o.scale=(s,s,s)
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.convert(target='MESH');bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o=bpy.context.object;o.name=name;o.parent=ROOT
 return o
def arrival_header_text():
 # Actual static architectural identity, exterior -Z facing. No player name.
 name='ArrivalAquariumStaticIdentity';d=bpy.data.curves.new(name,'FONT');d.body='AQUARIUM';d.align_x='CENTER';d.align_y='CENTER';d.size=.80;d.offset=.023;d.extrude=.007;d.resolution_u=2;d.space_character=1.45
 o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=(0,.222,.34);o.rotation_euler=(math.pi/2,0,math.pi);o.parent=ROOT;d.materials.append(M['TextWhite'])
 bpy.context.view_layer.update()
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.convert(target='MESH');o=bpy.context.object;o.name=name;o.parent=ROOT
 # Work in the text mesh's actual local x/y glyph plane, not ambiguous
 # world-aligned object dimensions after the exterior-facing rotation.
 coords=[v.co for v in o.data.vertices];w=max(v.x for v in coords)-min(v.x for v in coords);hh=max(v.y for v in coords)-min(v.y for v in coords)
 assert w>0 and hh>0
 sy=.54/hh;o.scale=(min(7.8/w,sy*1.12),sy,1.0);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)

def sign_prism(name,profile,z,depth,mat):
 # Closed extruded sign silhouette in exact frontal X/Y plane. Actual mesh
 # remains within bought support footprint and safe vertical clearance.
 a=sum(profile[i][0]*profile[(i+1)%len(profile)][1]-profile[(i+1)%len(profile)][0]*profile[i][1]for i in range(len(profile)))
 if a<0:profile=list(reversed(profile))
 n=len(profile);v=[(x,y,z+d)for d in(-depth/2,depth/2)for x,y in profile]
 f=[tuple(reversed(range(n))),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
 return fixture_mesh(name,v,f,mat)
def sign_octagon(w,bottom,top,cut):
 return [(-w/2+cut,bottom),(w/2-cut,bottom),(w/2,bottom+cut),(w/2,top-cut),(w/2-cut,top),(-w/2+cut,top),(-w/2,top-cut),(-w/2,bottom+cut)]
def bold_sign_text(name,word,cy,w,h,z,mat='SignWhite'):
 # Real bold condensed lettering converted to solid mesh. Use actual glyph
 # dimensions, not font metrics or screen CSS. Font file is not distributed.
 d=bpy.data.curves.new(name,'FONT');d.body=word;d.align_x='CENTER';d.align_y='CENTER';d.size=.42;d.extrude=.008;d.resolution_u=2;d.space_character=1.04
 font=bpy.data.fonts.load('/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf',check_existing=True);d.font=font
 o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=(0,-z,cy);o.rotation_euler=(math.pi/2,0,0);o.parent=ROOT;d.materials.append(M[mat])
 bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.convert(target='MESH');o=bpy.context.object;o.name=name
 v=[q.co for q in o.data.vertices];x0,x1=min(q.x for q in v),max(q.x for q in v);y0,y1=min(q.y for q in v),max(q.y for q in v)
 for q in o.data.vertices:q.co.x-=.5*(x0+x1);q.co.y-=.5*(y0+y1)
 scale=min(w/(x1-x0),h/(y1-y0));o.scale=(scale,scale,1);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 # Native dependency is solid converted letters only; do not persist external font path.
 if font.users==0:bpy.data.fonts.remove(font)
 return o
def sign_icon(room,cy,w,z,mat='SignInk'):
 # A distinct marine pictogram cut as actual flat solid geometry seated
 # on the warm/accent shape. Local normalization maintains Apex safe width.
 shapes={
 'StarterHall':[(-.88,0),(-.45,.29),(.20,.32),(.51,.16),(.70,.30),(.70,-.30),(.51,-.16),(.20,-.32),(-.45,-.29)],
 'ReefWing':[(-.13,-.46),(.13,-.46),(.16,-.13),(.55,.20),(.40,.30),(.11,.06),(.14,.46),(-.04,.50),(-.13,.12),(-.60,.31),(-.65,.14),(-.20,-.11)],
 'BrineGallery':[(-.70,-.13),(-.37,.38),(-.12,.14),(.17,.50),(.62,-.03),(.45,-.34),(-.43,-.34)],
 'RiverGallery':[(-.70,-.39),(-.28,.15),(.21,.32),(.67,.34),(.41,-.04),(.09,-.25),(-.21,-.23),(-.42,-.45)],
 'DeepDome':[(-.62,-.29),(-.43,.31),(-.11,.51),(.22,.19),(.44,.35),(.66,-.23),(.38,-.44),(-.32,-.44)],
 'ApexHall':[(-.78,-.22),(-.36,.32),(0,.13),(.36,.32),(.78,-.22),(.22,-.13),(0,-.47),(-.22,-.13)],
 }
 q=[(x*w*.46,cy+y*.64)for x,y in shapes[room]];sign_prism('HabitatGraphic_'+room,q,z,.035,mat)
 # Small matching inset details on real graphic (not standalone deco).
 if room=='StarterHall':block('FishEye',(-.28*w,cy+.044,z+.018),(.062,.062,.020),'SignWhite',.015)
 elif room=='DeepDome':sign_prism('CrystalFacetInset',[(-.10*w,cy+.18),(.05*w,cy+.04),(.07*w,cy-.20),(-.10*w,cy-.10)],z+.018,.020,'SignCyan')
 elif room=='RiverGallery':sign_prism('LeafVeinInset',[(-.22*w,cy-.16),(.12*w,cy+.12),(.14*w,cy+.09),(-.18*w,cy-.20)],z+.018,.018,'SignWhite')
def rich_gallery_plaque(room,near):
 # Wider (within exact independently proved route envelope) and taller than
 # superseded tiny signs. Saturated room-color field, eye-height bold title,
 # large upper pictogram. One paid sign ID, no separately granted prop.
 slim=room=='ApexHall';w=1.32 if slim else 1.86;depth=.34 if slim else .43
 accents={'StarterHall':'SignStarterGold','ReefWing':'SignReefTeal','BrineGallery':'SignBrineJade','RiverGallery':'SignRiverLeaf','DeepDome':'SignDeepViolet','ApexHall':'SignApexBlue'}
 secondary={'StarterHall':'Marine','ReefWing':'SignWarmCoral','BrineGallery':'SignStarterGold','RiverGallery':'SignStarterGold','DeepDome':'SignCyan','ApexHall':'SignCyan'}
 titles={'StarterHall':('STARTER','HALL'),'ReefWing':('REEF','WING'),'BrineGallery':('BRINE','GALLERY'),'RiverGallery':('RIVER','GALLERY'),'DeepDome':('DEEP','DOME'),'ApexHall':('APEX','HALL')}
 accent=accents[room];sub=secondary[room]
 block('IndependentPlaqueBase',(0,.080,0),(w*.58,.16,depth),'SignInk',.035)
 block('BeveledDisplayLeg',(0,.70,0),(w*.37,1.28,depth*.70),accent,.052)
 sign_prism('BoldGalleryShell',sign_octagon(w,1.14,3.30,.12),0,.25,'SignInk')
 sign_prism('VibrantHabitatField',sign_octagon(w-.10,1.23,3.21,.095),.130,.055,accent)
 # Split true broad colored graphic and dark typography field.
 sign_prism('DarkGalleryNameField',sign_octagon(w-.21,1.35,2.47,.068),.161,.043,'SignInk')
 sign_prism('HighContrastHabitatIconSeat',sign_octagon(w*.74,2.54,3.12,.08),.164,.043,'SignWhite')
 sign_icon(room,2.82,w,.192,'SignInk')
 first,second=titles[room]
 bold_sign_text('BoldGalleryPrimaryName',first,2.145,w-.32,.42,.185)
 bold_sign_text('BoldGallerySecondaryName',second,1.73,w-.35,.31,.185)
 block('GalleryColorAccentBand',(0,1.30,.159),(w*.71,.075,.050),sub,.015)
 if near:
    for s in(-1,1):
      block('GalleryPhysicalCornerPin_'+str(s),(s*(w*.5-.12),3.12,.164),(.048,.13,.035),sub,.009)

def s(t):t=max(0,min(1,t));return t*t*(3-2*t)
def h(x,z):
 v=s((z+34)/29);q=s((z+5)/41)
 return 11.55+1.25*v+.15*q+(4.7+5.35*v-.40*q)*max(0,1-(abs(x)/34)**1.7)**1.22
def fixture_mesh(name,verts,faces,k,mats=None,indices=None):
 # Authored Roblox local coordinates mapped to Blender, actual visible mesh.
 verts=[(x,-z,y)for x,y,z in verts]
 me=bpy.data.meshes.new(name+'__Mesh');me.from_pydata(verts,[],faces);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.parent=ROOT
 for mat in (mats or [k]):me.materials.append(M[mat])
 if indices:
    for i,poly in enumerate(me.polygons):poly.material_index=indices[i]
 return o
def shaped_loop(name,profile,y,thickness,k):
 # Closed flattened sculptural volume. Wind CCW in Blender X/Y.
 area=sum(profile[i][0]*profile[(i+1)%len(profile)][1]-profile[(i+1)%len(profile)][0]*profile[i][1]for i in range(len(profile)))
 if area>0:profile=list(reversed(profile))
 n=len(profile);verts=[(x,y+h,z)for h in(-thickness/2,thickness/2)for x,z in profile]
 faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
 return fixture_mesh(name,verts,faces,k)
def curved_ribbon(name,center_x,amplitude,length,width,y,thick,k,phase=0):
 # Real flowing curved closed strip, consistent near/far outline; no flat
 # generic rectangular fixture. Cross-section orientation follows tangent.
 n=16;left=[];right=[]
 for i in range(n+1):
    t=i/n;z=(t-.5)*length;x=center_x+amplitude*math.sin(2*math.pi*t+phase);dx=amplitude*2*math.pi*math.cos(2*math.pi*t+phase)/length
    inv=1/math.sqrt(1+dx*dx);nx=inv;nz=-dx*inv
    # Soft tapered end facets, optical shape preserved at all tiers.
    wide=width*(.74 if i in(0,n)else .94 if i in(1,n-1)else 1)*.5
    left.append((x+nx*wide,z+nz*wide));right.append((x-nx*wide,z-nz*wide))
 return shaped_loop(name,left+list(reversed(right)),y,thick,k)
def leaf_profile(cx,cz,ang,length,width,shift=0):
 # Organic closed petal/leaf profile, fixed decorative silhouette.
 raw=[(-.04,0),(.09,-width*.23),(.29,-width*.43),(.50,-width*.50),(.75,-width*.32),(length,0),(.75,width*.32),(.50,width*.50),(.29,width*.43),(.09,width*.23)]
 # Values along normalized reference length; tip/width expressed actual units.
 adj=[];co,si=math.cos(ang),math.sin(ang)
 for p,q in raw:
    ll=p if p==length else p*length
    adj.append((cx+ll*co-q*si,cz+ll*si+q*co))
 return adj
def petal(name,cx,cz,ang,length,width,y,body,diff,trim=None):
 p=leaf_profile(cx,cz,ang,length,width);shaped_loop(name+'SculptedHousing',p,y,.18,body)
 # Smaller actual shaded diffusing surface integrated immediately below.
 q=leaf_profile(cx,cz,ang,length*.91,width*.76);shaped_loop(name+'LightDiffuser',q,y-.108,.074,diff)
 if trim:
    e=leaf_profile(cx,cz,ang,length*.99,width*.94);shaped_loop(name+'ColorRim',e,y-.065,.055,trim)
def sculpted_mount(y,near):
 # Root exact h-.10. Taper ends at h+.005, itself the only permitted
 # intentional tiny roof contact. One paid fixture includes its real stem.
 low=y+.05;hi=-.16
 cyl('MountSuspendedBody',(0,(low+hi)*.5,0),.09,hi-low+.055,'Navy',12 if near else 8)
 cyl('MountNeck',(0,-.105,0),.065,.15,'SoftGray',12 if near else 8)
 bpy.ops.mesh.primitive_cone_add(vertices=12 if near else 8,radius1=.065,radius2=.010,depth=.135,location=(0,0,.0375))
 o=bpy.context.object;o.name='MountContactTaper';o.data.materials.append(M['Navy']);o.parent=ROOT
 # Deliberate central supporting canopy, connected to stem AND luminaire.
 cyl('MountFixtureCrown',(0,y+.10,0),.29,.24,'Navy',16)
def light(room,near):
 # Original distinct stylized gallery fixtures, not six generic variants of
 # a rectangle. Each is ONE existing independently bought physical unit.
 # Lower housing datum relative to source roof midpoint keeps entire real
 # wave/leaf/halo mesh safely below sloping actual roof.
 y=-.98 if room in ('StarterHall','ReefWing','BrineGallery') else -.90
 sculpted_mount(y,near)
 if room=='StarterHall':
    # Paired gentle wave ribbons, shared integrated central marine bridge.
    block('WaveCentralSupport',(0,y+.075,0),(1.05,.23,.40),'Navy',.10)
    for j,off in enumerate((-.34,.34)):
      curved_ribbon(f'WaveRibbon_{j}_NavyHousing',off,.22,2.68,.43,y,.19,'WaveMarine')
      curved_ribbon(f'WaveRibbon_{j}_PearlDiffuser',off,.22,2.52,.30,y-.112,.075,'WhiteLight')
      if near:curved_ribbon(f'WaveRibbon_{j}_MarineEdge',off,.22,2.52,.38,y-.056,.045,'ApexCyan')
 elif room=='ReefWing':
    # Three broad coral-petal heads around central physically seated crown.
    cyl('ReefBloomCrown',(0,y,0),.36,.24,'ReefTeal',16)
    for i in range(3):
      petal(f'ReefPetal_{i}',0,0,math.pi/2+i*2*math.pi/3,1.06,.72,y,'ReefTeal','MintGlow','ReefCoral' if i==1 else 'Aqua')
    cyl('ReefCenterWarmLight',(0,y-.14,0),.24,.10,'CoralGlow',16)
 elif room=='BrineGallery':
    # Two opposing long leaf/crescent blades in jade and muted amber,
    # genuine opposite sweep and shared structural mounting center.
    block('BrineSharedOrganicBridge',(0,y+.065,0),(.56,.20,.72),'Jade',.10)
    petal('BrineKelpLeaf_A',-.14,0,math.pi/2+.25,1.36,.69,y,'Jade','AmberGlow','Amber')
    petal('BrineKelpLeaf_B',.14,0,-math.pi/2+.25,1.36,.69,y,'Marine','MintGlow','Jade')
    if near:cyl('BrineWarmCenterCap',(0,y-.11,0),.20,.065,'Amber',12)
 elif room=='RiverGallery':
    # Three layered lily-like leaf heads along a graceful central support.
    block('RiverCanopyConnectedSpine',(0,y+.07,0),(.30,.19,2.24),'RiverLeaf',.09)
    for i,(x,z,angle,l,w)in enumerate(((-.19,-.89,.12,.83,.63),(.13,.00,math.pi-.12,1.04,.79),(-.20,.89,.14,.84,.64))):
      # Roots lie at the spine and actual organic leaves are broadest midshape.
      petal(f'RiverLeaf_{i}',x,z,angle,l,w,y,'RiverLeaf','WarmLight','Aqua' if i==1 else 'Jade')
    if near:curved_ribbon('RiverCanopyNavySlimVein',0,.05,1.74,.12,y+.085,.08,'Navy')
 elif room=='DeepDome':
    # Sculpted faceted ring in deep indigo/violet, genuine inner emissive halo.
    oval_ring('DeepOctagonOuterVioletHousing',(0,y,0),1.00,1.12,.27,.19,'DeepIndigo',8)
    oval_ring('DeepOctagonLuminousRing',(0,y-.115,0),.90,1.02,.18,.08,'VioletGlow',8)
    for s in(-1,1):
      block(f'DeepHaloRadialSupport_{s}',(s*.43,y+.012,0),(.93,.18,.17),'DeepViolet',.055)
    cyl('DeepHaloCenterLowPulse',(0,y-.075,0),.22,.075,'CyanGlow',12)
 elif room=='ApexHall':
    # Majestic concentric elongated halos, separate actual luminous surfaces
    # seated together on structural bars, broad scale under high central roof.
    oval_ring('ApexGrandOuterNavyHalo',(0,y,0),1.12,1.75,.21,.17,'ApexDeep',24)
    oval_ring('ApexGrandOuterCyanLight',(0,y-.105,0),1.03,1.65,.125,.074,'CyanGlow',24)
    oval_ring('ApexGrandInnerBlueHalo',(0,y+.005,0),.72,1.20,.18,.16,'Marine',24)
    oval_ring('ApexGrandInnerPearlLight',(0,y-.093,0),.65,1.13,.105,.07,'WhiteLight',24)
    for s in(-1,1):
      block(f'ApexHaloSupportSpoke_{s}',(s*.49,y+.028,0),(1.08,.17,.16),'ApexDeep',.06)
    if near:
      for s in(-1,1):
        block(f'ApexQuietGoldAccent_{s}',(s*.93,y+.06,0),(.12,.08,.27),'Gold',.025)
def modern_profile(name,w,d,rings,near,front_colors,back_colors):
 # Genuine curved footprint with a flat central graphic zone, sweeping
 # corners toward the back. Exact X/Z extents and real closed mesh geometry.
 coords=[(-1,-.68),(-.91,-.90),(-.70,-1),(.70,-1),(.91,-.90),(1,-.68),(1,-.25),(.89,.34),(.70,.72),(.47,1),(-.47,1),(-.70,.72),(-.89,.34),(-1,-.25)] if near else [(-1,-.67),(-.72,-1),(.72,-1),(1,-.67),(1,-.25),(.74,.72),(.47,1),(-.47,1),(-.74,.72),(-1,-.25)]
 # Roblox X/Z -> Blender X/-Y so reverse to outward CCW in Blender.
 coords=list(reversed(coords));n=len(coords);vs=[];fs=[];mats=[]
 for y,sx,sz in rings:
  vs.extend((x*w*.5*sx,-z*d*.5*sz,y)for x,z in coords)
 fs.append(tuple(reversed(range(n))));mats.append(back_colors[0])
 for k in range(len(rings)-1):
  for i in range(n):
   j=(i+1)%n;fs.append((k*n+i,k*n+j,(k+1)*n+j,(k+1)*n+i))
   front=(coords[i][1]+coords[j][1])*.5>.05;mats.append(front_colors[k] if front else back_colors[k])
 fs.append(tuple((len(rings)-1)*n+i for i in range(n)));mats.append(back_colors[-1])
 me=bpy.data.meshes.new(name+'__Mesh');me.from_pydata(vs,[],fs);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.parent=ROOT
 keys=list(dict.fromkeys(mats))
 for m in keys:me.materials.append(M[m])
 for poly,mat in zip(me.polygons,mats):poly.material_index=keys.index(mat)
 return o
def compact_console_wedge(name,w,z0,z1,bottom,back,front,k):
 # Closed trapezoidal slanted console/display; passive screen geometry only.
 coords=[(-w/2,bottom,z0),(w/2,bottom,z0),(w/2,bottom,z1),(-w/2,bottom,z1),
         (-w/2,back,z0),(w/2,back,z0),(w/2,front,z1),(-w/2,front,z1)]
 vs=[(x,-z,y)for x,y,z in coords]
 fs=[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]
 me=bpy.data.meshes.new(name+'__Mesh');me.from_pydata(vs,[],fs);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.parent=ROOT;me.materials.append(M[k]);return o
def slanted_screen(name,w,z0,z1,topfn,k):
 # Actual angled graphic pane with solid backing, mounted within tech kiosk.
 vs=[(-w/2,-z0,topfn(z0)+.025),(w/2,-z0,topfn(z0)+.025),(w/2,-z1,topfn(z1)+.025),(-w/2,-z1,topfn(z1)+.025),
     (-w/2,-z0,topfn(z0)-.02),(w/2,-z0,topfn(z0)-.02),(w/2,-z1,topfn(z1)-.02),(-w/2,-z1,topfn(z1)-.02)]
 fs=[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
 me=bpy.data.meshes.new(name+'__Mesh');me.from_pydata(vs,[],fs);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);o.parent=ROOT;me.materials.append(M[k]);return o
def base_counter(build,near):
 if build:
    # Compact curved pedestal, narrower waist, flared top; exact paid base.
    modern_profile('BuildCounterGroundPlinth',2.20,1.10,[(-.90,.96,.98),(-.83,1,1),(-.74,.94,.96)],near,['Navy','Navy'],['Navy','Navy'])
    modern_profile('BuildCounterSculptedBody',2.15,1.10,[(-.76,.89,.89),(-.58,.82,.88),(-.34,.85,.93),(.16,.94,1),(.37,.98,1),(.66,.90,.93),(.79,1,1)],near,
        ['Ivory','Ivory','Marine','Navy','Marine','Ivory'],['Ivory','Ivory','Ivory','Ivory','Ivory','Ivory'])
    modern_profile('BuildCounterFlaredTop',2.25,1.15,[(.73,.93,.91),(.80,1,1),(.94,1,1)],near,['Navy','Navy'],['Navy','Navy'])
    block('BuildCounterIntegratedPlaqueSeat',(0,.04,.505),(1.45,.45,.10),'Marine',.055)
 else:
    # Distinct gently convex architectural reception front, swept corners,
    # pearl shoulders and integral marine fascia; same planned envelope.
    modern_profile('ReceptionSweptFloorPlinth',5.15,1.72,[(-.65,.97,.97),(-.59,1,1),(-.51,1,1)],near,['Navy','Navy'],['Navy','Navy'])
    modern_profile('ReceptionCurvedBody',5.17,1.72,[(-.54,.95,.95),(-.39,1,1),(-.28,1,1),(.24,1,1),(.31,1,1),(.43,1,1),(.61,.98,.98)],near,
       ['Ivory','PaleLimestone','Marine','Aqua','Marine','Ivory'],['Ivory','Ivory','Ivory','Ivory','Ivory','Ivory'])
    # Actual integrated central plaque on flat tangent of the curved face.
    block('ReceptionCentralGraphicPanel',(0,-.025,.848),(2.40,.42,.10),'Navy',.065)
    text_label('ReceptionLettering','RECEPTION',(0,-.025,.900),2.1,.31)
def fixture(kind,near,room=None):
 if kind=='BuildCounterBase':base_counter(True,near)
 elif kind=='BuildDisplay':
    modern_profile('BuildConsoleGroundFoot',1.53,.80,[(0,.95,.95),(.10,1,1),(.14,.92,.92)],near,['Navy','Navy'],['Navy','Navy'])
    compact_console_wedge('BuildConsoleAngledHousing',1.48,-.34,.34,.105,.65,.20,'Navy')
    top=lambda z:.65-(z+.34)*(.45/.68)
    slanted_screen('BuildConsoleAngledMarineFace',1.30,-.29,.29,top,'Marine')
    slanted_screen('BuildConsoleAngledDarkGlass',1.13,-.24,.22,lambda z:top(z)+.040,'CoolGlass')
    slanted_screen('BuildConsoleIntegratedStatusStripe',.65,.19,.255,lambda z:top(z)+.053,'Aqua')
 elif kind=='BuildPlaque':
    block('BuildPlaqueInset',(0,0,0),(1.35,.36,.10),'Navy',.06)
    text_label('BuildLettering','BUILD',(0,0,.056),1.12,.26)
 elif kind=='ReceptionBase':base_counter(False,near)
 elif kind=='ReceptionCounterTop':
    # Matching large convex separate purchased worktop within 5.25×1.82.
    modern_profile('ReceptionCounterCurvedTop',5.25,1.82,[(-.018,.97,.97),(.035,1,1),(.14,1,1)],near,['Navy','Ivory'],['Navy','Ivory'])
 elif kind=='RegisterDevice':
    block('RegisterFoot',(0,.045,-.15),(1.25,.09,.75),'Navy',.08)
    block('RegisterMainHousing',(0,.20,-.15),(1.10,.26,.65),'Marine',.10)
    block('RegisterScreenBody',(0,.48,-.21),(.98,.40,.19),'Navy',.07)
    block('RegisterBlankGlass',(0,.48,-.105),(.83,.27,.035),'CoolGlass',.045)
 elif kind=='RegisterLight':
    block('RegisterLightSeat',(0,.018,0),(.34,.036,.20),'Navy',.026)
    block('RegisterSmallProminentLamp',(0,.07,0),(.30,.07,.16),'BlueLight',.03)
 elif kind=='OwnerBadgeFrame':
    # Root exact y9.0, original physical entry height8.0 below.
    # Actual strong modern arrival identity header formed as this paid frame,
    # exact original registration anchor y9.0, underside y8.30 above entry.
    block('OwnerBadgeFrameBack',(0,0,0),(12.60,1.40,.28),'Navy',.12)
    block('ArrivalHeaderMarineBorder',(0,.34,-.155),(12.24,.65,.13),'Marine',.09)
    block('ArrivalHeaderDarkFacing',(0,.34,-.184),(11.92,.58,.076),'Navy',.07)
    arrival_header_text()
    block('ArrivalNamePlateSeat',(0,-.36,-.152),(9.22,.50,.105),'Marine',.065)
    for side in(-1,1):
        block(f'ArrivalQuietAccent_{side}',(side*5.80,.33,-.202),(.20,.37,.07),'Aqua',.035)
 elif kind=='OwnerBadgePlate':
    # This separately bought physical plate alone reserves the true dynamic
    # owner's name text; no fake username or duplicate generic header.
    block('OwnerBadgeBlankDynamicTextPlate',(0,-.36,0),(8.82,.43,.13),'Ivory',.07)
 elif kind=='GalleryPlaque':
    rich_gallery_plaque(room,near)
def emit(key,kind,near,room=None):
 initialize()
 if kind=='LightFixture':light(room,near)
 else:fixture(kind,near,room)
 for o in ROOT.children_recursive:
    if o.type!='MESH':continue
    if not o.data.uv_layers:
        uv=o.data.uv_layers.new(name='SurfaceUV')
        for poly in o.data.polygons:
            axes=sorted(range(3),key=lambda i:abs(poly.normal[i]))[:2]
            for li in poly.loop_indices:
                v=o.data.vertices[o.data.loops[li].vertex_index].co;uv.data[li].uv=(v[axes[0]]*.2+.5,v[axes[1]]*.2+.5)
 bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT');ROOT.select_set(True)
 for o in ROOT.children_recursive:o.select_set(True)
 bpy.context.view_layer.objects.active=ROOT
 suffix='' if near else '_LOD1';name=key+suffix
 if near:
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(P/'models'/f'{key}.blend'),compress=True)
 f=P/'models'/f'{name}.glb';bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',use_selection=True,export_yup=True,export_texcoords=True,export_normals=True,export_animations=False,export_extras=True)
 tris=[];vs=[]
 for o in ROOT.children_recursive:
    o.data.calc_loop_triangles();tris.append(len(o.data.loop_triangles));vs.extend((v.x,v.z,-v.y) for v in (o.matrix_world@q.co for q in o.data.vertices))
 b=[[min(v[i]for v in vs)for i in range(3)],[max(v[i]for v in vs)for i in range(3)]]
 return {'AssetKey':name,'RelativeFile':str(f.relative_to(P)),'SHA256':sha(f),'Triangles':sum(tris),'MaxMeshTriangles':max(tris),'Leaves':len(tris),'BoundsRobloxXYZ':b,'ActualNativeAssetId':None,'SourceOnly':True}
SIGNS={'ReefWing':(-27.,-20.5,90.),'StarterHall':(-13.5,-21.75,0.),'BrineGallery':(17.25,-21.75,0.),'RiverGallery':(-25.25,-.75,119.05),'ApexHall':(-3.5,-4.,65.56),'DeepDome':(18.25,3.75,-149.86)}
SVC={'BuildCounterBase':[-6,1,-31.5],'BuildDisplay':[-6,1.94,-31.5],'BuildPlaque':[-6,1.04,-30.99],
 'ReceptionBase':[10.4,.75,-29.1],'ReceptionCounterTop':[10.4,1.36,-29.1],'RegisterDevice':[10.4,1.50,-29.1],
 'RegisterLight':[10.4,2.14,-29.33],'OwnerBadgeFrame':[0,9,-33.88],'OwnerBadgePlate':[0,9,-34.04]}
def run():
 assets={};pieces=[];specs={}
 for pid,row in kit['PieceRows'].items():
    cat=row['Category'];room=row['RoomIds'][0]
    if cat=='IndividualCeilingLight':
      x,_,z=row['PlacementPlan']['SuggestedMountPlotXYZ'];y=h(x,z)-.10;kind='LightFixture';key='InteriorLight_'+room;pos=[x,y,z];yaw=0
    elif pid.startswith('Service:'):
      kind=pid.split(':')[1];key='InteriorService_'+kind;pos=SVC[kind];yaw=0
    elif cat=='IndividualGalleryPlaque':
      x,z,yaw=SIGNS[room];kind='GalleryPlaque';key='InteriorGalleryPlaque_'+room;pos=[x,.04,z]
    else:continue
    specs[key]=(kind,room)
    pieces.append({'PieceId':pid,'RoomId':room,'Category':cat,'RequiresAll':row['RequiresAll'],'PlacementPlotLocalXYZ':pos,'YawDegrees':yaw,
        'Scale':1,'NativeAssetId':None,'PriceCoins':None,'NearAssetKey':key,'LOD1AssetKey':key+'_LOD1',
        'OriginalPlanPlacement':row['PlacementPlan']})
 assert len(pieces)==47 and len(specs)==21
 for key,(kind,room) in sorted(specs.items()):
    for near in(True,False):
        r=emit(key,kind,near,room);assets[r['AssetKey']]=r;assert r['MaxMeshTriangles']<20000
 for r in pieces:
    r['NearSHA256']=assets[r['NearAssetKey']]['SHA256'];r['LOD1SHA256']=assets[r['LOD1AssetKey']]['SHA256']
 d={'Schema':'TempestTideUnifiedInteriorPaidFixturesV1','SourceOnly':True,'NativeVerified':False,'NativeAssetIdsAbsent':True,'NoNewPurchaseIds':True,
    'KitSHA256':sha(K),'LayoutSHA256':sha(L),'ExactPieceCount':len(pieces),'LightCount':32,'ServiceAndSignCount':15,'RawMeshes':assets,'Pieces':pieces,
    'RoofMountContract':'h(x,z) exact Lighting analytic curve, root y=h-.10. Center contact h+.005, housing lower, no actual light authority.',
    'GalleryPlaques':'Physically self-supporting freestanding planned first foundation; actual clearance proof separate. Owner name dynamic not baked.'}
 (P/'reports'/'UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json').write_text(json.dumps(d,indent=2)+'\n')
 print('INTERIOR FIXTURES',len(pieces),'planned ids',len(assets),'real raw models',flush=True)
def badge_only():
 manifest=P/'reports'/'UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';old=json.loads(manifest.read_text())
 keys={'InteriorService_OwnerBadgeFrame','InteriorService_OwnerBadgePlate'}
 before={k:row['SHA256']for k,row in old['RawMeshes'].items()}
 # exact only two existing paid identities; preserve every other raw byte.
 for key in sorted(keys):
    kind=key.removeprefix('InteriorService_')
    for near in (True,False):
        r=emit(key,kind,near);old['RawMeshes'][r['AssetKey']]=r
 for row in old['Pieces']:
    if row['NearAssetKey'] in keys:
        row['NearSHA256']=old['RawMeshes'][row['NearAssetKey']]['SHA256'];row['LOD1SHA256']=old['RawMeshes'][row['LOD1AssetKey']]['SHA256']
        row['ArrivalIdentityNotes']='Static AQUARIUM header on frame; separately bought blank dynamic owner name field. Exact original ids and registration centers, no free part.'
 for k,row in old['RawMeshes'].items():
    if k.removesuffix('_LOD1') not in keys:
        assert row['SHA256']==before[k]and sha(P/row['RelativeFile'])==before[k],k
 old['ArrivalIdentityRevision']={'ExactTwoExistingPieceIds':['Service:OwnerBadgeFrame','Service:OwnerBadgePlate'],'NoOtherRawMeshesChanged':True,'PreviousBadgeRawSHA256':old.get('ArrivalIdentityRevision',{}).get('PreviousBadgeRawSHA256',{k:v for k,v in before.items() if k.removesuffix('_LOD1') in keys}),'FrameWidth':12.60,'FrameMinY':8.30,'DynamicOwnerTextReserved':True,'StaticIdentity':'AQUARIUM'}
 manifest.write_text(json.dumps(old,indent=2)+'\n')
 print('ARRIVAL BADGE exact four revised raw GLBs, other 38 raw unchanged',flush=True)
def service_refine_only():
 manifest=P/'reports'/'UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=json.loads(manifest.read_text())
 keys={'InteriorService_BuildCounterBase','InteriorService_BuildDisplay','InteriorService_ReceptionBase','InteriorService_ReceptionCounterTop'}
 before={k:r['SHA256']for k,r in d['RawMeshes'].items()}
 for key in sorted(keys):
  kind=key.removeprefix('InteriorService_')
  for near in(True,False):
   r=emit(key,kind,near);d['RawMeshes'][r['AssetKey']]=r
 for row in d['Pieces']:
  if row['NearAssetKey']in keys:
   row['NearSHA256']=d['RawMeshes'][row['NearAssetKey']]['SHA256'];row['LOD1SHA256']=d['RawMeshes'][row['LOD1AssetKey']]['SHA256']
 for k,r in d['RawMeshes'].items():
  if k.removesuffix('_LOD1')not in keys:assert r['SHA256']==before[k]and sha(P/r['RelativeFile'])==before[k]
 d['ServiceCurvedRefinement']={'SameExistingFourPaidIds':['Service:BuildCounterBase','Service:BuildDisplay','Service:ReceptionBase','Service:ReceptionCounterTop'],'NoUnpaidNewPieces':True,'AllOtherRawHashesPreserved':True,'PreviousRawSHA256':d.get('ServiceCurvedRefinement',{}).get('PreviousRawSHA256',{k:v for k,v in before.items()if k.removesuffix('_LOD1')in keys})}
 manifest.write_text(json.dumps(d,indent=2)+'\n')
 print('SERVICE CURVE exact eight revised raw tiers, other34 raw untouched',flush=True)
def stylized_lights_only():
 manifest=P/'reports'/'UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=json.loads(manifest.read_text())
 keys={k for k in d['RawMeshes']if k.startswith('InteriorLight_')and not k.endswith('_LOD1')};assert len(keys)==6
 before={k:r['SHA256']for k,r in d['RawMeshes'].items()}
 for key in sorted(keys):
  room=key.removeprefix('InteriorLight_')
  for near in(True,False):
   r=emit(key,'LightFixture',near,room);d['RawMeshes'][r['AssetKey']]=r
 for row in d['Pieces']:
  if row['NearAssetKey']in keys:
   row['NearSHA256']=d['RawMeshes'][row['NearAssetKey']]['SHA256'];row['LOD1SHA256']=d['RawMeshes'][row['LOD1AssetKey']]['SHA256']
 for k,r in d['RawMeshes'].items():
  if k.removesuffix('_LOD1')not in keys:assert r['SHA256']==before[k]and sha(P/r['RelativeFile'])==before[k]
 d['StylizedGalleryLightRevision']={'SameExisting32PaidIds':True,'SixDistinctSculpturalFixtureTypes':True,'NoNewUnpaidComponents':True,'AllOtherRawHashesPreserved':True,
  'HistoricalRawSHA256':d.get('StylizedGalleryLightRevision',{}).get('HistoricalRawSHA256',{k:v for k,v in before.items()if k.removesuffix('_LOD1')in keys})}
 manifest.write_text(json.dumps(d,indent=2)+'\n')
 print('STYLIZED LIGHT exact12 revised near/far GLBs; other30 raw unchanged',flush=True)
def bold_signs_only():
 manifest=P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=json.loads(manifest.read_text())
 keys={k for k in d['RawMeshes']if k.startswith('InteriorGalleryPlaque_')and not k.endswith('_LOD1')};assert len(keys)==6
 before={k:r['SHA256']for k,r in d['RawMeshes'].items()}
 for key in sorted(keys):
  room=key.removeprefix('InteriorGalleryPlaque_')
  for near in(True,False):
   r=emit(key,'GalleryPlaque',near,room);d['RawMeshes'][r['AssetKey']]=r
 for row in d['Pieces']:
  if row['NearAssetKey']in keys:
   row['NearSHA256']=d['RawMeshes'][row['NearAssetKey']]['SHA256'];row['LOD1SHA256']=d['RawMeshes'][row['LOD1AssetKey']]['SHA256']
 for k,r in d['RawMeshes'].items():
  if k.removesuffix('_LOD1')not in keys:assert r['SHA256']==before[k]and sha(P/r['RelativeFile'])==before[k]
 d['BoldGallerySignRevision']={'SameExistingSixPaidIds':True,'PhysicallyWiderTallerBoldTypography':True,'RoomColorAndHabitatPictograms':True,'AllOtherRawHashesPreserved':True,'HistoricalRawSHA256':d.get('BoldGallerySignRevision',{}).get('HistoricalRawSHA256',{k:v for k,v in before.items()if k.removesuffix('_LOD1')in keys})}
 manifest.write_text(json.dumps(d,indent=2)+'\n')
 print('BOLD GALLERY SIGNS exact12 revised raw tiers; other30 raw unchanged',flush=True)
if __name__=='__main__':
 import sys
 args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
 if 'BadgeOnly'in args:badge_only()
 elif 'ServiceRefineOnly'in args:service_refine_only()
 elif 'StylizedLightsOnly'in args:stylized_lights_only()
 elif 'BoldSignsOnly'in args:bold_signs_only()
 else:run()
