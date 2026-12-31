--!nonstrict
-- Trusted server-only source projector for the actual owner's original board.
-- Never runs imported scripts or accepts a client-provided username. No native
-- setter, remotes, automatic bootstrap or activation before commissioning.
local M={NativeActivationAllowed=false}
local S={};S.__index=S
local source=table.freeze({
 OwnerSourceSHA256="522ef9d48e11d0ed820aad983e219045658522b574ed14c6b74b243bf7784215",
 SanitizedStaticSourceSHA256="111d13fb627d1933125d8478d9bd1ac752d894b54f2fd0725d8a1bb382b54a5c",
 NativeOwnerNamePropertySHA256="357a7b2e64caebff9bb9662f7ce678bb6495f411381df7a642f39274a483fa54",
 NativeOwnerLabelPropertySHA256="3d101b1d4d7a59a8f4c8403e489daca9af0abd38d2a67b5a812f8ece066c552b",
 NativeTitleLabelPropertySHA256="e1208b0673a0262bf860f411e715bd02170ec5159c675669807e47b38337dc85",
 NativeOwnerGuiPropertySHA256="6ecd4bb11c0b522f3a77562633f1c05fb847411229b5f0fd7b3092da79e6662b",
 ModelName="Tidelight  |  Aquarium",
 OwnerNamePath="OwnerName",
 OwnerLabelPath="01   Harbor Discovery/06   Owner sign/OwnerBoard/Marquee/Owner",
 TitleLabelPath="01   Harbor Discovery/06   Owner sign/TitleBoard/Marquee/Title",
 OwnerLabelClass="TextLabel",OwnerGuiClass="SurfaceGui",OwnerNameClass="StringValue",
 OwnerCanvasWidth=2870,OwnerCanvasHeight=166,OwnerLabelWidthScale=.47,OwnerLabelHeightScale=.91,
 FontName="Michroma",OriginalFontToken=34,SourceOwnerLabelNeutral="T I D E L I G H T",
 OriginalTitleLabel="A Q U A R I U M",SafeTextWidth=1328,SafeTextHeight=131,
})
M.SourceContract=source
local function int(v,lo,hi)return type(v)=="number"and v>=lo and v<=hi and v==math.floor(v)end
local function finite(v)return type(v)=="number"and v==v and math.abs(v)<math.huge end
local function plain(v)return type(v)=="table"and getmetatable(v)==nil end
local function id(v)return type(v)=="string"and #v>=1 and #v<=100 and v:match("^[%w_:%-%.]+$")~=nil end
local function call(fn,...)if type(fn)~="function"then return false,nil end;return pcall(fn,...)end
local function bindingMatch(x)
 return plain(x)and x.ActualSourceBindingVerified==true and x.OwnerSourceSHA256==source.OwnerSourceSHA256 and x.SanitizedStaticSourceSHA256==source.SanitizedStaticSourceSHA256 and x.ModelName==source.ModelName
  and x.NativeOwnerNamePropertySHA256==source.NativeOwnerNamePropertySHA256 and x.NativeOwnerLabelPropertySHA256==source.NativeOwnerLabelPropertySHA256 and x.NativeTitleLabelPropertySHA256==source.NativeTitleLabelPropertySHA256 and x.NativeOwnerGuiPropertySHA256==source.NativeOwnerGuiPropertySHA256
  and x.OwnerNamePath==source.OwnerNamePath and x.OwnerLabelPath==source.OwnerLabelPath and x.TitleLabelPath==source.TitleLabelPath and x.OwnerLabelClass==source.OwnerLabelClass and x.OwnerGuiClass==source.OwnerGuiClass and x.OwnerNameClass==source.OwnerNameClass
  and x.OwnerCanvasWidth==source.OwnerCanvasWidth and x.OwnerCanvasHeight==source.OwnerCanvasHeight and x.OwnerLabelWidthScale==source.OwnerLabelWidthScale and x.OwnerLabelHeightScale==source.OwnerLabelHeightScale
  and x.OriginalFontToken==source.OriginalFontToken and x.OriginalTitleLabel==source.OriginalTitleLabel
end
local function readLease(readers,plotId)
 local ok,x=call(readers.ReadVerifiedOwnerLease,plotId)
 if not ok or not plain(x)or x.PlotId~=plotId or x.OwnerSourceSHA256~=source.OwnerSourceSHA256 or x.ActualOwnerLeaseVerified~=true or not int(x.Generation,1,1e12)or not int(x.OwnerUserId,0,9007199254740991) or type(x.Ready)~="boolean"then return nil end
 if (x.OwnerUserId==0 and x.Ready)or(x.OwnerUserId>0 and not x.Ready)then return nil end
 return {PlotId=plotId,OwnerUserId=x.OwnerUserId,Generation=x.Generation,Ready=x.Ready}
end
local function sameLease(a,b)return a and b and a.PlotId==b.PlotId and a.OwnerUserId==b.OwnerUserId and a.Generation==b.Generation and a.Ready==b.Ready end
local function readPlayer(readers,uid)
 -- Native caller must inject the actual Players:GetPlayerByUserId method
 -- inside the trusted server adapter. Never accept a user name or DisplayName.
 local ok,p=call(readers.GetPlayerByUserId,uid);if not ok or p==nil then return nil end
 local got,actualId,name=pcall(function()return p.UserId,p.Name end)
 if not got or actualId~=uid or type(name)~="string"or #name<1 or #name>20 or not name:match("^[A-Za-z0-9_]+$")then return nil end
 return p,name
end
local function fit(self,text)
 local lo,hi,best=12,140,nil
 while lo<=hi do
  local size=math.floor((lo+hi)/2)
  self.Work.Measurements+=1
  local ok,w,h=call(self.Readers.MeasureText,text,source.FontName,size,source.SafeTextWidth,source.SafeTextHeight)
  if not ok or not finite(w)or not finite(h)or w<=0 or h<=0 then return nil end
  if w<=source.SafeTextWidth and h<=source.SafeTextHeight then best=size;lo=size+1 else hi=size-1 end
 end
 return best
end
function M.new(readers)
 if not plain(readers)or type(readers.ReadVerifiedOwnerLease)~="function"or type(readers.GetPlayerByUserId)~="function"or type(readers.ReadVerifiedBoardBinding)~="function"or type(readers.MeasureText)~="function"then return nil,"MissingTrustedBoardReaders"end
 return setmetatable({Readers=readers,LastKey=nil,LastPlayer=nil,LastResult=nil,Work={Measurements=0,ProjectionBuilds=0}},S),nil
end
function S:Retire()self.LastKey=nil;self.LastPlayer=nil;self.LastResult=nil end
function S:Preview(plotId)
 if not id(plotId)then self:Retire();return nil,"InvalidPlotId"end
 local lease=readLease(self.Readers,plotId);if not lease then self:Retire();return nil,"UnverifiedOwnerLease"end
 local bok,board=call(self.Readers.ReadVerifiedBoardBinding,plotId)
 if not bok or not bindingMatch(board)then self:Retire();return nil,"UnverifiedOriginalBoardBinding"end
 if lease.OwnerUserId==0 then
  self:Retire()
  if not sameLease(lease,readLease(self.Readers,plotId))then return nil,"StaleOwnerLease"end
  return table.freeze({SourceOnly=true,NativeActivationAllowed=false,OwnerNameValue="",OwnerLabelText=source.SourceOwnerLabelNeutral,UseOriginalAuthoredNeutralTypography=true,LeaveOriginalTitleUnchanged=true,RichText=false,PlotId=plotId,Generation=lease.Generation}),nil
 end
 local player,name=readPlayer(self.Readers,lease.OwnerUserId)
 if not player then self:Retire();return nil,"ActualOwnerPlayerUnavailable"end
 local key=plotId.."|"..tostring(lease.Generation).."|"..tostring(lease.OwnerUserId).."|"..name
 if self.LastKey==key and self.LastPlayer==player then
  -- Actual authoritative lease is rechecked, not cached through ownership
  -- reassignment. No repeated measurement on unchanged owner events.
  if not sameLease(lease,readLease(self.Readers,plotId))then self:Retire();return nil,"StaleOwnerLease"end
  local p2,n2=readPlayer(self.Readers,lease.OwnerUserId)
  if p2~=player or n2~=name then self:Retire();return nil,"StaleOwnerPlayer"end
  local b2,bound=call(self.Readers.ReadVerifiedBoardBinding,plotId)
  if not b2 or not bindingMatch(bound)then self:Retire();return nil,"UnverifiedOriginalBoardBinding"end
  if not sameLease(lease,readLease(self.Readers,plotId))then self:Retire();return nil,"StaleOwnerLease"end
  if self.LastKey~=key or self.LastPlayer~=player then return nil,"StaleBoardProjection"end
  return self.LastResult,nil
 end
 self:Retire()
 local text=name.."’s"
 local size=fit(self,text);if not size then return nil,"OwnerLabelFitUnverified"end
 -- Measurement can yield. Re-read actual identity, board and lease before
 -- returning a preview which could later be applied at a native boundary.
 if not sameLease(lease,readLease(self.Readers,plotId))then return nil,"StaleOwnerLease"end
 local p2,n2=readPlayer(self.Readers,lease.OwnerUserId)
 if p2~=player or n2~=name then return nil,"StaleOwnerPlayer"end
 local b2,bound=call(self.Readers.ReadVerifiedBoardBinding,plotId)
 if not b2 or not bindingMatch(bound)then return nil,"UnverifiedOriginalBoardBinding"end
 if not sameLease(lease,readLease(self.Readers,plotId))then self:Retire();return nil,"StaleOwnerLease"end
 local result=table.freeze({SourceOnly=true,NativeActivationAllowed=false,OwnerNameValue=name,OwnerLabelText=text,OwnerTextSize=size,TextScaled=false,TextWrapped=false,RichText=false,LeaveOriginalTitleUnchanged=true,PlotId=plotId,Generation=lease.Generation})
 self.Work.ProjectionBuilds+=1;self.LastKey=key;self.LastPlayer=player;self.LastResult=result;return result,nil
end
function M.BindNative()return nil,"NativeOriginalBoardCommissioningRequired"end
return table.freeze(M)
