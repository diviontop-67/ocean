-- Source-only, content-authored creature motion. No gameplay mechanics:
-- no spawn/state authority, no interaction, no damage, no native asset guesses.
local M = {}
function M.Index(catalog)
    assert(catalog.Schema == 1 and catalog.SourceOnly == true and catalog.GameplayActivated == false)
    local index = {}
    for _, family in ipairs(catalog.Families) do
        assert(index[family.Key] == nil)
        index[family.Key] = family
    end
    return table.freeze(index)
end
-- Exact source manifest and supplied overlay digest must already be verified by
-- the source package reader. Merge add-only modes, never overwrite originals.
function M.ApplyVisualDisplayOverlay(catalog, payloadFile, overlay, displayPayload, observedBaseSHA, observedDisplaySHA)
    if overlay.BaseRichCatalogSHA256~=observedBaseSHA or overlay.DisplayCurvesSHA256~=observedDisplaySHA then return nil,"OverlaySourceIdentityMismatch" end
    if overlay.SourceOnly~=true or overlay.GameplayActivated~=false or overlay.NativeStudioVerified~=false then return nil,"OverlayScopeMismatch" end
    local copy=table.clone(catalog);copy.Families={}
    local index={}
    for _,f in ipairs(catalog.Families) do
        local n=table.clone(f);n.Tiers={}
        for tier,r in pairs(f.Tiers) do local t=table.clone(r);t.Modes=table.clone(r.Modes);n.Tiers[tier]=t end
        index[n.Key]=n;table.insert(copy.Families,n)
    end
    local merged=table.clone(payloadFile);merged.Payloads=table.clone(payloadFile.Payloads)
    for hash,p in pairs(displayPayload.Payloads) do
        if merged.Payloads[hash]~=nil then return nil,"DuplicateCurvePayloadIdentity" end
        merged.Payloads[hash]=p
    end
    for _,patch in ipairs(overlay.Rows) do
        local f=index[patch.VisualKey];local r=f and f.Tiers[patch.Tier]
        if not r or patch.Mode~="VisualDisplay" or r.Modes.VisualDisplay~=nil then return nil,"InvalidDisplayPatch" end
        local d=patch.Descriptor;local p=merged.Payloads[d.CurvePayloadSHA256]
        if not p or p.RigSignature~=r.RigBindSHA256 or p.DurationSeconds~=d.Seconds or p.Loop~=d.Loop then return nil,"DisplayCurveIdentityMismatch" end
        r.Modes.VisualDisplay=d
    end
    return copy,merged
end
function M.Resolve(index, key, tier, mode)
    local family = index[key]
    if family == nil then return nil, "UnknownVisualKey" end
    local row = family.Tiers[tier]
    if row == nil then return nil, "SourceTierUnavailable" end
    local clip = row.Modes[mode or family.DefaultMode]
    if clip == nil then return nil, "SourceVisualModeUnavailable" end
    return {Key=key,Tier=tier,SourceSHA256=row.SourceSHA256,RigBindSHA256=row.RigBindSHA256,JointNames=row.JointNames,ExactClipName=clip.ExactClipName,CurvePayloadSHA256=clip.CurvePayloadSHA256,Seconds=clip.Seconds,Loop=clip.Loop,RequiresGeneratedClipExport=clip.RequiresGeneratedClipExport==true}
end
local function normalize(q)
    local len=0
    for i=1,4 do len+=q[i]*q[i] end
    len=math.sqrt(len)
    assert(len>0)
    return {q[1]/len,q[2]/len,q[3]/len,q[4]/len}
end
local function interp(a,b,x,rotation)
    if not rotation then
        local out={}
        for i=1,#a do out[i]=a[i]+(b[i]-a[i])*x end
        return out
    end
    a=normalize(a); b=normalize(b)
    local dot=0
    for i=1,4 do dot+=a[i]*b[i] end
    if dot<0 then b={-b[1],-b[2],-b[3],-b[4]}; dot=-dot end
    dot=math.clamp(dot,-1,1)
    if dot>.99995 then
        return normalize({a[1]+(b[1]-a[1])*x,a[2]+(b[2]-a[2])*x,a[3]+(b[3]-a[3])*x,a[4]+(b[4]-a[4])*x})
    end
    local theta=math.acos(dot)
    local u,v=math.sin((1-x)*theta)/math.sin(theta),math.sin(x*theta)/math.sin(theta)
    return normalize({u*a[1]+v*b[1],u*a[2]+v*b[2],u*a[3]+v*b[3],u*a[4]+v*b[4]})
end
local function sample(c,t)
    local ts,vs=c.TimesSeconds,c.ValuesXYZW
    local n=#ts
    if t<=ts[1] then return table.clone(vs[1]) end
    if t>=ts[n] then return table.clone(vs[n]) end
    local lo,hi=1,n
    while hi-lo>1 do local m=math.floor((hi+lo)/2); if ts[m]<=t then lo=m else hi=m end end
    if c.Interpolation=="STEP" then return table.clone(vs[lo]) end
    assert(c.Interpolation=="LINEAR")
    return interp(vs[lo],vs[hi],(t-ts[lo])/(ts[hi]-ts[lo]),c.Path=="rotation")
end
-- Produces source-local glTF TRS (XYZW). Caller must use a source-matched rig;
-- missing channels remain imported bind/local defaults, not fabricated resets.
-- The exact native rig coordinate mapping is intentionally not assumed.
function M.SampleSourcePose(descriptor, payloadFile, seconds, observedSourceSHA, observedRigBindSHA)
    if descriptor.SourceSHA256~=observedSourceSHA or descriptor.RigBindSHA256~=observedRigBindSHA then return nil,"SourceOrBindMismatch" end
    local p=payloadFile.Payloads[descriptor.CurvePayloadSHA256]
    if p==nil or p.RigSignature~=descriptor.RigBindSHA256 or p.DurationSeconds~=descriptor.Seconds or p.Loop~=descriptor.Loop then return nil,"CurveIdentityMismatch" end
    if type(seconds)~="number" or seconds~=seconds or math.abs(seconds)==math.huge then return nil,"InvalidTime" end
    local t=if p.Loop then seconds%p.DurationSeconds else math.clamp(seconds,0,p.DurationSeconds)
    local pose={}
    for _,curve in ipairs(p.Curves) do
        local q=pose[curve.Joint] or {}
        q[curve.Path]=sample(curve,t);pose[curve.Joint]=q
    end
    return pose
end
-- A native commission receipt must be independently trusted and confirmed.
-- No receipt here; the entire uncommissioned catalogue remains fail-closed.
function M.CheckNativeCommission(descriptor, trustedReceipt)
    if descriptor.RequiresGeneratedClipExport==true then return nil,"GeneratedClipExportPending" end
    if type(trustedReceipt)~="table" then return nil,"NativeAnimationNotCommissioned" end
    if trustedReceipt.NativeStudioVerified~=true or trustedReceipt.SourceSHA256~=descriptor.SourceSHA256
        or trustedReceipt.RigBindSHA256~=descriptor.RigBindSHA256 or trustedReceipt.ExactClipName~=descriptor.ExactClipName
        or trustedReceipt.CurvePayloadSHA256~=descriptor.CurvePayloadSHA256 then return nil,"NativeCommissionMismatch" end
    local id=trustedReceipt.AnimationId
    if type(id)~="string" or string.match(id,"^rbxassetid://[1-9]%d*$")==nil then return nil,"InvalidNativeAssetIdentity" end
    return id
end
return table.freeze(M)
