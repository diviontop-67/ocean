"""Read-only source compatibility audit of current old builder and actual author reimport bounds."""
import pathlib,json,re,hashlib
p=pathlib.Path(__file__).resolve().parents[2]
source=p/'ocean_v12_ambient_integrated/src/overhaul_world/WorldArtBounds.luau'
builder=p/'ocean_v12_ambient_integrated/src/overhaul_world/WorldBuilder.luau'
s=source.read_text()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert 'ratio*.12' in builder.read_text()
bounds={k:([float(x)for x in a.split(',')],[float(x)for x in b.split(',')])for k,a,b in re.findall(r'b\.Bounds\.(\w+)=\{Vector3.new\((.*?)\),Vector3.new\((.*?)\)\}',s)}
required=sorted(re.findall(r'b\.Required\.(\w+)=true',s))
rows=[]
def compare(family,key,actual,asset_sha):
    old=bounds.get(key)
    row={"Family":family,"Key":key,"SourceBoundsRoblox":actual,"AssetSHA256":asset_sha,"OldBounds":old}
    if old is None:row['Status']='NoCanonicalRuntimeMetadata'
    else:
        exp=[b-a for a,b in zip(*old)];sz=[b-a for a,b in zip(*actual)]
        scale=[a/b for a,b in zip(exp,sz)];avg=sum(scale)/3
        dev=max(abs(a-avg)/avg for a in scale)
        row.update({"OldUniformNormalizationRatio":avg,"MaxAxisRelativeDeviation":dev,
                    "Status":"OldBuilderAcceptsButRescales"if dev<=.12 and abs(avg-1)>.005 else "OldBuilderRejects"if dev>.12 else "OldBuilderAcceptsNearOriginalScale"})
    rows.append(row)
art=p/'ocean_art_work'
d=json.loads((art/'landmarks_and_capture/reports/selected_art_handoff_manifest.json').read_text())
for key,q in sorted(d["SelectedStaticTemplates"].items()):
    for lod,x in q.items():compare("StructuralSnapshot",key+("_LOD1"if lod=="LOD1"else ""),x["BoundsRoblox"],x["SHA256"])
d=json.loads((art/'reef_and_lighting/reef_import_manifest.json').read_text())
for x in d["Assets"]:compare("Reef",x["Key"],x["BoundsRobloxYUp"],x["SHA256"])
d=json.loads((art/'island_shared/ISLAND_ART_MANIFEST.json').read_text())
for key,x in sorted(d["Assets"].items()):
    lo,hi=x["BoundsBlender"];actual=[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]]
    compare("SharedIsland",key,actual,x["SHA256"])
out={"Status":"Source-only compatibility comparison from ideal correctly normalized imported extents; not native import, not approval. Shop architecture currently subject to latest separate refinement.","WorldArtBoundsSHA256":sha(source.read_bytes()),"WorldBuilderSHA256":sha(builder.read_bytes()),"RequiredKeys":required,"StrictNonObsoleteFloorRequiredCount":sum(not k.startswith("HabitatFloor_") for k in required),"DeferredAquariumAndDecorKeys":[k for k in required if k.startswith(("Aquarium","Decor_"))],"Rows":rows,
     "Rejected":sum(x["Status"]=="OldBuilderRejects" for x in rows)}
f=pathlib.Path(__file__).resolve().parent/'world_bounds_compatibility_audit.json';f.write_text(json.dumps(out,indent=2)+"\n")
for family in sorted(set(x["Family"]for x in rows)):
 r=[x for x in rows if x["Family"]==family]
 print(family,len(r),"reject",sum(x["Status"]=="OldBuilderRejects"for x in r),"old-rescale",sum(x["Status"]=="OldBuilderAcceptsButRescales"for x in r))
print("strict",out["StrictNonObsoleteFloorRequiredCount"],"deferred aquarium/decor",len(out["DeferredAquariumAndDecorKeys"]))
