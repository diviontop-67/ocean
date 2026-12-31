--!nonstrict
local M=require("../src/aquarium/OwnerAquariumUsernameBoard")
local n=0;local function ck(x,m)n+=1;assert(x,m or ("check "..n))end;local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
local s=M.SourceContract;local owner={UserId=17,Name="Actual_User17",DisplayName="NOT THE USERNAME"};local lease={PlotId="Plot01",OwnerUserId=17,Generation=4,Ready=true,ActualOwnerLeaseVerified=true,OwnerSourceSHA256=s.OwnerSourceSHA256}
local board={ActualSourceBindingVerified=true};for _,k in ipairs({"NativeOwnerNamePropertySHA256","NativeOwnerLabelPropertySHA256","NativeTitleLabelPropertySHA256","NativeOwnerGuiPropertySHA256","OwnerSourceSHA256","SanitizedStaticSourceSHA256","ModelName","OwnerNamePath","OwnerLabelPath","TitleLabelPath","OwnerLabelClass","OwnerGuiClass","OwnerNameClass","OwnerCanvasWidth","OwnerCanvasHeight","OwnerLabelWidthScale","OwnerLabelHeightScale","OriginalFontToken","OriginalTitleLabel"})do board[k]=s[k]end
local during=nil;local boardReadCount=0;local replaceAfterBoard=nil
local readers={
 ReadVerifiedOwnerLease=function(plot)return if plot==lease.PlotId then lease else nil end,
 ReadVerifiedBoardBinding=function(plot)boardReadCount+=1;if replaceAfterBoard==boardReadCount then lease.Generation+=1 end;return if plot==lease.PlotId then board else nil end,
 GetPlayerByUserId=function(uid)return if uid==owner.UserId then owner else nil end,
 MeasureText=function(text,font,size,w,h)
  eq(font,"Michroma");eq(w,1328);eq(h,131);ck(size>=12 and size<=140)
  if during then local f=during;during=nil;f()end
  return #text*size*.55,size*1.1
 end,
}
local st=assert(M.new(readers));local p,why=st:Preview("Plot01");ck(p,why);eq(p.OwnerLabelText,"Actual_User17’s");eq(p.OwnerNameValue,"Actual_User17");eq(p.RichText,false);eq(p.TextWrapped,false);eq(p.LeaveOriginalTitleUnchanged,true);eq(p.NativeActivationAllowed,false)
ck(#p.OwnerLabelText*(p.OwnerTextSize)*.55<=1328 and p.OwnerTextSize*1.1<=131)
local measurements=st.Work.Measurements;for _=1,100 do eq(st:Preview("Plot01"),p)end;eq(st.Work.Measurements,measurements);eq(st.Work.ProjectionBuilds,1)
owner.DisplayName="Changed arbitrary nickname";eq(st:Preview("Plot01"),p);eq(st.Work.Measurements,measurements)
owner.Name="Renamed_RealUser";local renamed=st:Preview("Plot01");eq(renamed.OwnerLabelText,"Renamed_RealUser’s");ck(st.Work.Measurements>measurements)
-- Async measurement completion cannot apply stale owner/source/Player.
owner.Name="New_Actual_Name";during=function()lease.Generation+=1 end;local stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"StaleOwnerLease")
local fresh=st:Preview("Plot01");eq(fresh.Generation,5)
owner.Name="Another_Actual";during=function()owner={UserId=17,Name="Another_Actual",DisplayName="same"}end;stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"StaleOwnerPlayer")
owner.Name="<b>fake</b>";stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"ActualOwnerPlayerUnavailable")
owner.Name=string.rep("A",21);stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"ActualOwnerPlayerUnavailable")
owner.Name=string.rep("W",20);local wide=st:Preview("Plot01");ck(wide and #wide.OwnerLabelText*wide.OwnerTextSize*.55<=1328)
board.OwnerLabelPath="arbitrary/client/board";stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"UnverifiedOriginalBoardBinding");board.OwnerLabelPath=s.OwnerLabelPath
board.OriginalFontToken=1;stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"UnverifiedOriginalBoardBinding");board.OriginalFontToken=s.OriginalFontToken
lease.OwnerSourceSHA256=string.rep("a",64);stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"UnverifiedOwnerLease");lease.OwnerSourceSHA256=s.OwnerSourceSHA256
lease.OwnerUserId=0;lease.Ready=false;lease.Generation+=1;local neutral=st:Preview("Plot01");eq(neutral.OwnerNameValue,"");eq(neutral.OwnerLabelText,"T I D E L I G H T");eq(neutral.LeaveOriginalTitleUnchanged,true);eq(neutral.UseOriginalAuthoredNeutralTypography,true)
lease.Ready=true;stale,reason=st:Preview("Plot01");eq(stale,nil);eq(reason,"UnverifiedOwnerLease")
local bound,r=M.BindNative();eq(bound,nil);eq(r,"NativeOriginalBoardCommissioningRequired")
print("Exact owner-username board source projector "..n.." checks; actual Name not DisplayName, 100 unchanged events no measurement, stale/no owner/source fail closed, no native writes.")

lease.Ready=true;lease.OwnerUserId=17
local baseline=assert(st:Preview("Plot01"));replaceAfterBoard=boardReadCount+2
local v,why=st:Preview("Plot01");eq(v,nil);eq(why,"StaleOwnerLease");replaceAfterBoard=nil
baseline=assert(st:Preview("Plot01"));owner.Name="Second_Actual";replaceAfterBoard=boardReadCount+2
v,why=st:Preview("Plot01");eq(v,nil);eq(why,"StaleOwnerLease");replaceAfterBoard=nil
for _,k in ipairs({"NativeOwnerNamePropertySHA256","NativeOwnerLabelPropertySHA256","NativeTitleLabelPropertySHA256","NativeOwnerGuiPropertySHA256"})do board[k]=string.rep("f",64);v,why=st:Preview("Plot01");eq(v,nil);eq(why,"UnverifiedOriginalBoardBinding");board[k]=s[k]end
print("Native property hashes and final re-read regression PASS")
