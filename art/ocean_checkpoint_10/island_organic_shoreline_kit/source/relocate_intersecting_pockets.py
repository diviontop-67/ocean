"""Narrow exact repair: move only the three back gardens whose actual raw
triangle intersected previous baked beach pebbles. Every candidate clears
both actual old near+far raised triangles; original source reserves intact."""
from pathlib import Path
import sys,json,math,hashlib
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import fresh,aabb_hits
source=(P/'source/plan_organic_shoreline.py').read_text();# Reuse actual same exact source planning functions, without executing generator.
head=source.split('# Sand pockets are soft irregular')[0];ns={'__file__':str(P/'source/plan_organic_shoreline.py')};exec(compile(head,'same_exact_previous_plan_predicates','exec'),ns)
get=lambda p:json.loads(Path(p).read_text());d=get(P/'ORGANIC_SHORELINE_EXACT_PLAN.json');bad=get(P/'reports/ACTUAL_UNRESOLVED_OLD_PROP_INTERSECTIONS.json');badids={v['Row']for v in bad};assert badids=={'BackMixedLowGarden_64','BackMixedLowGarden_65','BackMixedLowGarden_68'};old=[]
for suffix in ('','_LOD1'):
 t,nn,p=fresh(B/'models'/('StormglassIslandBase'+suffix+'.glb'));old.append((t,nn))
for r in d['Rows']:
 if r['Kind']!='SandPatch' and r['Id']not in badids:
  x,z=r['X'],r['Z'];rx,rz=r['HalfExtent'];ns['claims'].append((r['Id'],[x-rx,z-rz,x+rx,z+rz]))
moved=[]
for r in d['Rows']:
 if r['Id']not in badids:continue
 before={k:r[k]for k in('Id','X','Z','HalfExtent')};x,z=r['X'],r['Z'];rx,rz=r['HalfExtent'];found=None
 for sc in (1.,.90,.78,.65):
  for dx in (0,1.1,-1.1,2.2,-2.2,3.0,-3.0,4.,-4.,5.,-5.,6.,-6.):
   for dz in (0,.55,-.55,1.1,-1.1,1.45,-1.45):
    xx=x+dx;zz=z+dz;a=rx*sc;b=rz*sc
    if not ns['ok'](xx,zz,a,b,r['Kind']):continue
    if any(aabb_hits(t,nn,[xx-a-.012,.13,zz-b-.012],[xx+a+.012,2.0,zz+b+.012])for t,nn in old):continue
    found=(xx,zz,a,b);break
   if found:break
  if found:break
 assert found,(r['Id'],'No conservative actual raw old base clear placement')
 xx,zz,a,b=found;r.update({'X':round(xx,4),'Z':round(zz,4),'HalfExtent':[round(a,4),round(b,4)]});ns['claims'].append((r['Id'],[xx-a,zz-b,xx+a,zz+b]));moved.append({'Original':before,'Repaired':{k:r[k]for k in before}});print('RELOCATED',moved[-1])
d['IndependentlyDetectedActualOldBakedRockIntersectionsCorrected']=moved;d['ExactSupersededOldRawIntersectionReportSHA256']=hashlib.sha256((P/'reports/ACTUAL_UNRESOLVED_OLD_PROP_INTERSECTIONS.json').read_bytes()).hexdigest()
(P/'ORGANIC_SHORELINE_EXACT_PLAN.json').write_text(json.dumps(d,indent=2)+'\n')
