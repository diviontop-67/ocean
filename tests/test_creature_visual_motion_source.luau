local fs=require("@lune/fs")
local serde=require("@lune/serde")
local M=require("../src/overhaul_world/CreatureVisualMotionSourceResolver")
local catalog=serde.decode("json",fs.readFile("art/creature_visual_motion_source_v1/catalog/CreatureVisualMotionSourceCatalog.json"))
local payloads=serde.decode("json",fs.readFile("art/creature_visual_motion_source_v1/catalog/CreatureVisualCurves.json"))
local I=M.Index(catalog)
local total=0;local poses=0
local function distance(a,b)
    local sum=0
    for i=1,#a do sum+=(a[i]-b[i])^2 end
    return math.sqrt(sum)
end
for _,fam in ipairs(catalog.Families) do
    assert(M.Resolve(I,fam.Key,"NotATier")==nil)
    for tier,row in pairs(fam.Tiers) do
        assert(M.Resolve(I,fam.Key,tier,"Unknown")==nil)
        for mode,_ in pairs(row.Modes) do
            local d=M.Resolve(I,fam.Key,tier,mode)
            assert(d and d.SourceSHA256==row.SourceSHA256)
            assert(M.SampleSourcePose(d,payloads,0,"wrong",row.RigBindSHA256)==nil)
            assert(M.SampleSourcePose(d,payloads,0,row.SourceSHA256,"wrong")==nil)
            assert(M.CheckNativeCommission(d,nil)==nil)
            assert(M.CheckNativeCommission(d,{NativeStudioVerified=true,AnimationId="rbxassetid://1"})==nil)
            for _,phase in ipairs({0,.125,.25,.5,.75,.875,1}) do
                local p=M.SampleSourcePose(d,payloads,d.Seconds*phase,row.SourceSHA256,row.RigBindSHA256)
                assert(p and next(p))
                for _,j in pairs(p) do
                    if j.rotation then
                        local q=j.rotation;local n=0
                        for i=1,4 do n+=q[i]*q[i] end
                        assert(math.abs(n-1)<.00001)
                    end
                end
                poses+=1
            end
            if d.Loop then
                local a=M.SampleSourcePose(d,payloads,0,row.SourceSHA256,row.RigBindSHA256)
                local b=M.SampleSourcePose(d,payloads,d.Seconds,row.SourceSHA256,row.RigBindSHA256)
                for name,j in pairs(a) do for p,v in pairs(j) do assert(distance(v,b[name][p])<.000001) end end
            end
            total+=1
        end
    end
end
assert(I.GreenTurtle and M.Resolve(I,"GreenTurtle","Near").ExactClipName=="GreenTurtle_Cruise_Guided")
assert(M.Resolve(I,"GreenTurtle","LOD1","CruiseHistorical").ExactClipName=="GreenTurtle_Cruise")
assert(M.Resolve(I,"AmericanLobster","LOD1")==nil)
print("SOURCE_VISUAL_MOTION_TEST_PASS",#catalog.Families,total,poses)
