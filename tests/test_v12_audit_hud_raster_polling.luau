-- Measure real source protected-call work/closure identities with mock GUI
-- objects. No native render/FPS claim, network or asset upload.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rb=require('@lune/roblox')
local Manifest=require('../src/overhaul_ui/HudAtlasManifest')
local measured=false;local callCount=0;local identities:{[any]:boolean}={}
local realPcall=pcall
local function track(fn,...)
 if measured then callCount+=1;identities[fn]=true end
 return realPcall(fn,...)
end
local Provider=luau.load(fs.readFile('src/overhaul_ui/HudRasterPreview.luau'),{environment={pcall=track,Enum=rb.Enum,Color3=rb.Color3,UDim2=rb.UDim2,Vector2=rb.Vector2}})()
local checks=0;local function ck(ok,m)checks+=1;assert(ok,m or tostring(checks))end
local function obj(cls,name,parent)
 local o={ClassName=cls,Name=name,Parent=parent,Visible=true,ZIndex=1,Children={},Attrs={}}
 if parent then table.insert(parent.Children,o)end
 function o:IsA(kind)return kind==self.ClassName or kind=='GuiObject'and (self.ClassName=='Frame'or self.ClassName=='ImageLabel')end
 function o:FindFirstChild(k)for _,v in ipairs(self.Children)do if v.Parent==self and v.Name==k then return v end end;return nil end
 function o:GetChildren()local out={};for _,v in ipairs(self.Children)do if v.Parent==self then table.insert(out,v)end end;return out end
 function o:GetAttribute(k)return self.Attrs[k]end
 function o:IsDescendantOf(a)local p=self.Parent;while p do if p==a then return true end;p=p.Parent end;return false end
 function o:Destroy()self.Parent=nil;self.Destroyed=true end
 return o
end
local top=obj('Folder','Root',nil)
local templates=obj('Folder','Templates',top);local atlases=obj('Folder','HudAtlases',templates)
for i=1,Manifest.PageCount do
 local page=Manifest.Pages[i];local holder=obj('ImageLabel','HudAtlas'..i,atlases);holder.Image='rbxassetid://'..i
 holder.Attrs={TT_VerifiedHudAtlas=true,TT_HudAtlasPNG_SHA256=page.PngSHA256,TT_HudAtlasWidth=page.Width,TT_HudAtlasHeight=page.Height}
end
local scope=obj('Frame','Scope',top);local now=0;local labels=0
local P=Provider.new({Manifest=Manifest,TemplatesProvider=function()return templates end,Root=scope,
 RunService={IsClient=function()return true end},Now=function()return now end,
 MakeLabel=function()labels+=1;local x=obj('ImageLabel','Raster',nil);x.IsLoaded=true;return x end})
ck(P.Enabled and not P.LocalQA)
local targets={}
for i=1,32 do
 local parent=obj('Frame','Icon'..i,scope);local fallback=obj('Frame','Art',parent);local hidden=obj('Frame','InitiallyHidden',parent);hidden.Visible=false
 ck(P:Draw(parent,'Dock',true))
 local binding=P.Bindings[parent];ck(binding.Ready and not fallback.Visible and not hidden.Visible)
 targets[#targets+1]={Parent=parent,Fallback=fallback,Hidden=hidden,Binding=binding}
end
ck(labels==32 and P.Count==32)
measured=true;for _=1,200 do P:Update()end;measured=false
local unique=0;for _ in pairs(identities)do unique+=1 end
print('Steady provider work',callCount,'protected calls',unique,'protected function identities',labels,'labels')
ck(callCount<=32*200*2 and unique<=2,'no per-bound-icon closure churn or redundant attachment protected calls')
ck(labels==32 and P.Count==32,'steady icon state unchanged')
for _,t in ipairs(targets)do ck(t.Binding==P.Bindings[t.Parent]and t.Binding.Ready and not t.Fallback.Visible and not t.Hidden.Visible)end
local t=targets[1];t.Binding.Label.IsLoaded=false;P:Update()
ck(t.Fallback.Visible and not t.Hidden.Visible and not t.Binding.Ready and P.Bindings[t.Parent]==t.Binding)
t.Binding.Label.IsLoaded=true;P:Update();ck(t.Binding.Ready and not t.Fallback.Visible and labels==32)
targets[2].Parent.Parent=nil;P:Update();ck(P.Bindings[targets[2].Parent]==nil and targets[2].Fallback.Visible)
local broken=targets[3];broken.Binding.Label.IsLoaded=nil
setmetatable(broken.Binding.Label,{__index=function(_,key)if key=='IsLoaded'then error('transient unreadable property')end end})
P:Update();ck(P.Bindings[broken.Parent]==nil and broken.Fallback.Visible and P.Blocked[broken.Parent]~=nil)
P:Destroy();ck(P.Count==0 and targets[4].Fallback.Visible and not targets[4].Hidden.Visible)
print('PASS independent HUD raster steady-work and fallback lifecycle',checks,'checks')
