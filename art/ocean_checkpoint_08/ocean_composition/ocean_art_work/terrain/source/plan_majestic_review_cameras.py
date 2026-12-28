"""Actual whole-hull clear review candidate actor/camera views of the frozen
larger source art, each locally reachable from a real protected route.
Only art camera choices, no world movement/fake native gameplay."""
import json,math,collections
from pathlib import Path
P=Path(__file__).resolve().parent;T=json.load(open(P/'terrain_plan.json'));W=json.load(open(P/'canonical_world.json'));N=json.load(open(P/'natural_clusters_final.json'));S=json.load(open(P/'scenic_composition_final.json'));M=json.load(open(P/'majestic_layout_proposal.json'));ns={'__file__':str(P/'plan_architecture_clusters.py')};exec((P/'plan_architecture_clusters.py').read_text().split('sites=[')[0],ns);F=ns['floor'];keep=set(M['RetainedPriorOptionalArtIds']);solids=[]
for q in T['Formations']:
 if q['Kind']=='ProposedInterior':solids.append((q['Name'],*q['Position'],q['ClearanceRadius'],q['Height']))
for q in W['HabitatSites']:
 p=q['Position'];m=N['AssetMetadata'].get(q['Template']);hh=m['Height']*q['Scale'] if m and q.get('Decorative') else q.get('VisualHeight',q['AvoidRadius']*1.6);r=m['Radius']*q['Scale'] if m and q.get('Decorative') else q['AvoidRadius'];solids.append((q['Id'],p['X'],p['Y'],p['Z'],r,hh))
for q in N['Placements']+S['Placements']:
 if q['Id'] in keep:solids.append((q['Id'],*q['Position'],q.get('Radius',q.get('ModelRadius')),q.get('Height',q.get('HeightAboveBed'))))
for q in M['NewMajesticPlacements']+M['NewOrientedPlacements']:solids.append((q['Id'],*q['Position'],q['Radius'],q['Height']))
frames={'GUPPY':(6.5,6,12),'MANTA':(11,4.6,14),'TORTOISE':(12,8,17),'KRAKEN':(12,8,20)}

def clear(p,r,h):
 x,y,z=p;bed=F(x,z)
 if bed is None or y-h<bed+.25 or y+h>-.1:return False
 return all(y+h<=b-.04 or y-h>=b+hh+.06 or math.hypot(x-a,z-c)>=r+rr+.16 for _,a,b,c,rr,hh in solids)

def segment(a,b,r,h):
 for _,x,y,z,rr,hh in solids:
  if max(a[1],b[1])+h<=y-.04 or min(a[1],b[1])-h>=y+hh+.06:continue
  if ns['distseg']((x,z),(a[0],a[2]),(b[0],b[2]))<r+rr+.16:return False
 return True

def closest(x,z):
 out=[]
 for q in T['ProtectedCorridors']:
  for a,b in zip(q['Points'],q['Points'][1:]):
   dx,dz=b[0]-a[0],b[1]-a[1];u=max(0,min(1,((x-a[0])*dx+(z-a[1])*dz)/(dx*dx+dz*dz)));xx=a[0]+u*dx;zz=a[1]+u*dz;out.append((math.hypot(x-xx,z-zz),xx,zz,q['Name']))
 return sorted(out)[:5]

hero={q['Template']:q for q in M['NewMajesticPlacements'] if q['Role']!='LargeVisualNatureCandidate'}
# True real source models in every requested habitat; focus target midheight
# or actual multi-model composition, not fictional landmark coordinates.
keys={p['Id']:p for p in M['NewMajesticPlacements']+M['NewOrientedPlacements']}
views=[('Sunlit_CrownMajestic','SunlitShelf','GUPPY',[ -28,-17.2,190],['MajesticHero_05','MajesticHero_13','MajesticNature_30','MajesticOriented_Ridge'],[24,30,39,48],[-15,-18,-20], 'East'),('Sunlit_GroveMajestic','SunlitShelf','GUPPY',[174,-18.5,84],['MajesticHero_12','MajesticFixed_01','MajesticNature_17','MajesticNature_28','MajesticNature_18'],[23,30,38,45],[-15,-18,-20], 'East'),('Sunlit_SeaStackMajestic','SunlitShelf','GUPPY',[40,-18.7,183],['MajesticOriented_Ridge','MajesticHero_05'],[27,35,42],[-15,-18,-20], 'West'),('Root_ColossalSpire','Rootmaze','TORTOISE',[281,-40.1,199],['MajesticHero_06','MajesticHero_14','MajesticNature_20','MajesticNature_22','MajesticNature_21'],[37,47,57,67],[-38,-42,-46], 'West'),('Salt_WreckAndCoral','SaltglassReach','MANTA',[322,-38.8,-280],['MajesticHero_09','MajesticFixed_02','MajesticFixed_03','MajesticNature_23','MajesticHero_10'],[30,40,50,61],[-31,-35,-39], 'West'),('Deep_FossilVault','DeepGrotto','KRAKEN',[341,-113.8,438],['MajesticHero_07','MajesticNature_25','MajesticBackdrop_15','MajesticNature_24'],[39,49,60,72],[-105,-110,-116], 'West'),('Deep_ThermalDistrict','DeepGrotto','KRAKEN',[534,-110.3,151],['MajesticHero_08','MajesticBackdrop_16','MajesticNature_26','MajesticNature_27'],[42,52,63,74],[-102,-109,-115], 'West'),('Deep_SeamountGrotto','DeepGrotto','KRAKEN',[-57,-110,552],['MajesticFixed_04'],[42,54,66,78],[-101,-107,-113], 'NE'),('Deep_PillowBasalt','DeepGrotto','KRAKEN',[331,-116.0,304],['MajesticHero_11'],[29,39,49,59],[-105,-110,-116], 'West')]
cr=keys['MajesticCrystal_Crown'];cp=cr['Position'];views.append(('Deep_ColossalCrystalCrown','DeepGrotto','KRAKEN',[cp[0],cp[1]+cr['Height']*.52,cp[2]],['MajesticCrystal_Crown'],[45,55,65,76],[-101,-107,-113],'Any'))
out=[]
for name,zone,frame,tgt,focus,ranges,ys,direction in views:
 fx,fy,fz=frames[frame];r=math.hypot(fx*.5,fz*.5)+.55;h=fy*.5+.55;tx,ty,tz=tgt;rows=[]
 for rr in ranges:
  for j in range(24):
   a=j*math.tau/24;ux,uz=math.cos(a),math.sin(a)
   if direction=='East' and ux<-.12:continue
   if direction=='West' and ux>.25:continue
   if direction=='NE' and (ux<-.15 or uz>.25):continue
   x,z=tx+rr*ux,tz+rr*uz
   for y in ys:
    actor=[x,y,z]
    if not clear(actor,r,h):continue
    approaches=[]
    for dis,xx,zz,route in closest(x,z):
     if dis>120:continue
     st=[xx,y,zz]
     if not clear(st,r,h):continue
     if segment(st,actor,r,h):approaches.append({'Route':route,'Points':[st,actor],'RouteDistance':dis});break
     for lift in (3,6,9):
      aa=[xx,y+lift,zz];bb=[x,y+lift,z]
      if clear(aa,r,h)and clear(bb,r,h)and segment(st,aa,r,h)and segment(aa,bb,r,h)and segment(bb,actor,r,h):approaches.append({'Route':route,'Points':[st,aa,bb,actor],'RouteDistance':dis});break
     if approaches:break
    if not approaches:continue
    for back in (10,14,18):
     cam=[x+ux*back,y+2.25,z+uz*back]
     if not clear(cam,.78,.78):continue
     # Keep large silhouettes centered rather than low pond-facing angles.
     for lens in (23,26):
      score=abs(rr-40)*.12+approaches[0]['RouteDistance']*.50+abs(y-ys[1])*.15+abs(back-14)*.11+len(approaches[0]['Points'])*.8
      rows.append((score,{'Name':name,'Zone':zone,'Frame':frame,'Actor':[round(v,4)for v in actor],'Camera':[round(v,4)for v in cam],'Target':tgt,'Lens':lens,'FocusActualIds':focus,'ExactProposedLocalApproach':approaches[0],'SourceOnly':True}))
 rows.sort(key=lambda p:p[0]);chosen=rows[:96]
 for i,(_,q)in enumerate(chosen):q['CandidateId']=name+'_'+str(i+1);out.append(q)
 print(name,len(rows),'conservative source candidates, retained',len(chosen),flush=True)
(P/'majestic_review_camera_candidates.json').write_text(json.dumps({'PlacementSHA256':__import__('hashlib').sha256((P/'majestic_layout_proposal.json').read_bytes()).hexdigest(),'Candidates':out},indent=2))
