local fs=require("@lune/fs")
local serde=require("@lune/serde")
local M=require("../src/overhaul_world/CreatureVisualMotionSourceResolver")
local function read(n) return serde.decode("json",fs.readFile("art/creature_visual_motion_source_v1/catalog/"..n..".json")) end
local base=read("CreatureVisualMotionSourceCatalog")
local curves=read("CreatureVisualCurves")
local overlay=read("CreatureVisualSpecimenDisplayOverlay")
local display=read("CreatureVisualSpecimenDisplayCurves")
assert(M.ApplyVisualDisplayOverlay(base,curves,overlay,display,"wrong",overlay.DisplayCurvesSHA256)==nil)
assert(M.ApplyVisualDisplayOverlay(base,curves,overlay,display,overlay.BaseRichCatalogSHA256,"wrong")==nil)
local a,b=M.ApplyVisualDisplayOverlay(base,curves,overlay,display,overlay.BaseRichCatalogSHA256,overlay.DisplayCurvesSHA256)
assert(a and b)
local ix=M.Index(a)
local k=0;local g=0;local q=0
for _,f in ipairs(a.Families) do
    for tier,row in pairs(f.Tiers) do
        local m=M.Resolve(ix,f.Key,tier,"VisualDisplay")
        assert(m)
        local z=M.Resolve(ix,f.Key,tier)
        assert(z and z.ExactClipName==row.Modes[f.DefaultMode].ExactClipName)
        for _,ph in ipairs({0,.0833,.1667,.25,.5,.75,.8333,.9166,1}) do
            local p=M.SampleSourcePose(m,b,m.Seconds*ph,m.SourceSHA256,m.RigBindSHA256)
            assert(p and next(p))
            for _,v in pairs(p) do if v.rotation then
                local norm=0
                for i=1,4 do norm+=v.rotation[i]^2 end
                assert(math.abs(norm-1)<.00001)
            end end
            q+=1
        end
        if m.RequiresGeneratedClipExport then
            local id,why=M.CheckNativeCommission(m,{NativeStudioVerified=true,SourceSHA256=m.SourceSHA256,RigBindSHA256=m.RigBindSHA256,ExactClipName=m.ExactClipName,CurvePayloadSHA256=m.CurvePayloadSHA256,AnimationId="rbxassetid://1"})
            assert(id==nil and why=="GeneratedClipExportPending")
            g+=1
        else
            assert(f.Key=="GreenTurtle" and m.ExactClipName=="GreenTurtle_GentleAcceleration")
        end
        k+=1
    end
end
assert(k==145 and g==142)
print("VISUAL_DISPLAY_OVERLAY_PASS",#a.Families,k,g,q)
