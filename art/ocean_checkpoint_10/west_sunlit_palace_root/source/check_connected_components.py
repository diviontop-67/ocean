import bpy,math,json
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
BASE=Path(__file__).resolve().parent.parent
data={}
for tier in ['near','lod1']:
    bpy.ops.wm.open_mainfile(filepath=str(BASE/'models'/f'WestSunlit_PalaceRuins_{tier}.blend'))
    cs=[]
    for ob in bpy.context.scene.objects:
        if ob.type!='MESH':continue
        m=ob.data
        adj=[[] for v in m.vertices]
        for e in m.edges:
            a,b=e.vertices;adj[a].append(b);adj[b].append(a)
        done=set()
        for i in range(len(adj)):
            if i in done:continue
            iv=[i];done.add(i)
            for q in iv:
                for u in adj[q]:
                    if u not in done:done.add(u);iv.append(u)
            ids={v:j for j,v in enumerate(iv)}
            co=[ob.matrix_world@m.vertices[j].co for j in iv]
            poly=[[ids[v] for v in f.vertices] for f in m.polygons if f.vertices[0] in ids]
            if not poly:continue
            lo=tuple(min(v[k] for v in co) for k in range(3));hi=tuple(max(v[k] for v in co) for k in range(3))
            cs.append((ob.name,co,lo,hi,BVHTree.FromPolygons(co,poly,all_triangles=False,epsilon=.002)))
    contacts=[set() for c in cs]
    for i,(name,a,lo,hi,bv1) in enumerate(cs):
        for j in range(i):
            name2,b,lo2,hi2,bv2=cs[j]
            if any(hi[k]+.002<lo2[k] or hi2[k]+.002<lo[k] for k in range(3)):continue
            overlap=bool(bv1.overlap(bv2))
            if overlap:contacts[i].add(j);contacts[j].add(i)
    grounded=[i for i,c in enumerate(cs) if c[2][2]<=.005]
    reached=set(grounded);queue=list(grounded)
    for i in queue:
        for j in contacts[i]:
            if j not in reached:reached.add(j);queue.append(j)
    loose=[{'index':i,'name':c[0],'min':c[2],'max':c[3],'contacts':[cs[j][0] for j in contacts[i]]} for i,c in enumerate(cs) if i not in reached]
    data[tier]={'components':len(cs),'base_components':len(grounded),'base_connected':len(reached),'contact_edges':sum(len(c) for c in contacts)//2,'isolated':loose}
    print(tier,data[tier])
(BASE/'reports'/'ACTUAL_COMPONENT_CONTACT_GRAPH.json').write_text(json.dumps(data,indent=2))
