--!nonstrict
-- Device-safe physical pixel layout for Tempest Tide V1.2. No game authority.
-- The same hierarchy is used on keyboard, touch and gamepad; only touch input
-- surfaces and compact overflow adapt. All actionable touch targets are >=44.
local L={}
local function finite(v,d)return if type(v)=="number" and v==v and math.abs(v)<1e7 then v else d end
local function rect(x,y,w,h)return {X=math.floor(x+.5),Y=math.floor(y+.5),W=math.max(0,math.floor(w+.5)),H=math.max(0,math.floor(h+.5))}end
L.rect=rect
function L.overlap(a,b)
 return a and b and a.X<b.X+b.W and b.X<a.X+a.W and a.Y<b.Y+b.H and b.Y<a.Y+a.H or false
end
function L.inside(a,b)return a.X>=b.X and a.Y>=b.Y and a.X+a.W<=b.X+b.W and a.Y+a.H<=b.Y+b.H end
function L.safe(width,height,insets)
 local w=math.max(280,finite(width,1280));local h=math.max(240,finite(height,720));insets=if type(insets)=="table" then insets else {}
 local x0=math.clamp(finite(insets.Left,0),0,w*.15);local x1=math.clamp(finite(insets.Right,0),0,w*.15)
 local y0=math.clamp(finite(insets.Top,0),0,h*.22);local y1=math.clamp(finite(insets.Bottom,0),0,h*.15)
 return rect(x0,y0,w-x0-x1,h-y0-y1)
end
local function flight(mode)return mode=="Flight" or mode=="Combat" or mode=="Capture" or mode=="Boss" end
function L.layout(width,height,insets,input,mode,opts)
 local s=L.safe(width,height,insets);local x,y,w,h=s.X,s.Y,s.W,s.H;local right,bottom=x+w,y+h
 local p=if w<500 then 8 else 12;local gap=if w<500 then 4 else 8
 local compact=w<760;local portrait=h>w*1.1;local touch=input=="Touch";opts=opts or {}
 local m={Safe=s,Compact=compact,Portrait=portrait,Touch=touch,Mode=mode}
 local topY=y+p;local available=w-2*p;local oneRow=w>=570
 if oneRow then
  local ow=math.clamp(math.floor(available*.20),100,232);local ww=math.clamp(math.floor(available*.16),92,128);local iw=76;local more=44
  local rw=available-ow-ww-iw-more-4*gap
  if rw<88 then ow-=88-rw;rw=88 end
  m.Objective=rect(x+p,topY,ow,44);m.Wallet=rect(right-p-more-gap-iw-gap-ww,topY,ww,44);m.Index=rect(right-p-more-gap-iw,topY,iw,44);m.More=rect(right-p-more,topY,more,44)
  local availRegion=m.Wallet.X-gap-(m.Objective.X+m.Objective.W+gap);local rw2=math.min(availRegion,330)
  m.Region=rect(m.Objective.X+m.Objective.W+gap+(availRegion-rw2)/2,topY,rw2,44)
 else
  local more=44;local idx=math.clamp(math.floor(available*.22),58,84);local wallet=math.clamp(math.floor(available*.28),72,120)
  local objective=available-more-idx-wallet-3*gap
  if objective<60 then objective=60;wallet=math.max(64,available-more-idx-objective-3*gap) end
  m.Objective=rect(x+p,topY,objective,44);m.Wallet=rect(m.Objective.X+m.Objective.W+gap,topY,wallet,44);m.Index=rect(right-p-more-gap-idx,topY,idx,44);m.More=rect(right-p-more,topY,more,44)
  local rw=math.min(276,w-2*p);m.Region=rect(x+(w-rw)/2,topY+48,rw,36)
 end
 local targetY=topY+(if oneRow then 50 else 90);local targetW=math.min(w-2*p,360)
 -- Short landscape uses the center sea lane, leaving side sticks/status clear.
 if touch and not portrait and h<410 then targetW=math.min(targetW,math.max(146,w-2*math.max(156,math.floor(w*.21))-2*p)) end
 m.Target=rect(x+(w-targetW)/2,targetY,targetW,62);m.Notice=rect(m.Target.X,m.Target.Y,m.Target.W,56);m.Tutorial=m.Notice;m.ObjectiveDetail=m.Target
 if flight(mode) then
  if touch and not portrait then
   local joy=if h<410 then 88 else math.clamp(math.floor(math.min(w*.17,h*.29)),94,122)
   local jy=bottom-p-joy;local lx=x+p;local rx=right-p-joy
   m.LeftStick=rect(lx,jy,joy,joy);m.RightStick=rect(rx,jy,joy,joy)
   local start=lx+joy+gap;local finish=rx-gap;local midw=finish-start;local cx=(start+finish)/2
   local primaryW=math.min(172,midw-56);m.Primary=rect(cx-primaryW/2+26,bottom-p-54,primaryW,54);m.Secondary=rect(m.Primary.X-52,bottom-p-49,44,44)
   local item=44;local rowW=188;local yy=m.Primary.Y-50
   for i,id in ipairs({"Weapon1","Weapon2","Sonar","Ability"})do m[id]=rect(cx-rowW/2+(i-1)*48,yy,item,item) end
   local q=44;local colX=right-p-92;m.Rise=rect(colX,jy-50,q,q);m.Dive=rect(colX+48,jy-50,q,q);m.RollLeft=rect(colX,jy-98,q,q);m.RollRight=rect(colX+48,jy-98,q,q)
   -- Status stack in the left instrument lane, not under the capture cue.
   local sw=math.min(144,math.floor(w*.23));local sy=math.min(jy-92,targetY)
   m.Status=rect(lx,sy,sw,62);m.Pods=rect(lx,sy+66,sw,24)
  elseif touch then
   local joy=math.clamp(math.floor(w*.245),76,114);local jy=bottom-p-joy;local lx=x+p;local rx=right-p-joy
   m.LeftStick=rect(lx,jy,joy,joy);m.RightStick=rect(rx,jy,joy,joy)
   local start=lx+joy+gap;local finish=rx-gap;local midw=finish-start;local cx=(start+finish)/2
   local primaryW=math.min(158,midw);m.Primary=rect(cx-primaryW/2,bottom-p-54,primaryW,54)
   local item=44;local cols=if midw>=192 then 4 else 2;local rowW=cols*44+(cols-1)*4;local baseY=m.Primary.Y-50
   for i,id in ipairs({"Weapon1","Weapon2","Sonar","Ability"})do local col=(i-1)%cols;local row=math.floor((i-1)/cols);m[id]=rect(cx-rowW/2+col*48,baseY-row*48,item,item)end
   local statusY=baseY-(if cols==2 then 48 else 0)-68;local single=w<315;local sw=math.min(w-2*p-(if single then 48 else 96),216)
   m.Status=rect(x+p,statusY,sw,62);m.Pods=rect(x+p,statusY-26,sw,24)
   local q=44;local colX=right-p-(if single then 44 else 92)
   if single then m.Rise=rect(colX,jy-50,q,q);m.Dive=rect(colX,jy-98,q,q);m.RollLeft=rect(colX,jy-146,q,q);m.RollRight=rect(colX,jy-194,q,q)
   else m.Rise=rect(colX,jy-50,q,q);m.Dive=rect(colX+48,jy-50,q,q);m.RollLeft=rect(colX,jy-98,q,q);m.RollRight=rect(colX+48,jy-98,q,q)end
   m.Secondary=rect(lx+(joy-44)/2,jy-50,44,44)
  elseif w<720 or h<380 then
   local pw=math.min(180,math.floor(w*.50));local py=bottom-p-54;local cx=x+w/2
   m.Primary=rect(cx-pw/2+24,py,pw,54);m.Secondary=rect(m.Primary.X-50,py+5,44,44)
   local rowW=188;for i,id in ipairs({"Weapon1","Weapon2","Sonar","Ability"})do m[id]=rect(cx-rowW/2+(i-1)*48,py-49,44,44)end
   if oneRow and h<380 then local sw=math.min(144,math.floor(w*.23));m.Status=rect(x+p,targetY,sw,62);m.Pods=rect(x+p,targetY+66,sw,24);m.Target=rect(x+(w-targetW)/2,targetY,math.min(targetW,w-2*sw-2*p),62);m.Target.X=math.floor(x+(w-m.Target.W)/2);m.Notice=rect(m.Target.X,m.Target.Y,m.Target.W,56)
   else local sw=math.min(216,w-2*p);m.Status=rect(cx-sw/2,py-116,sw,62);m.Pods=rect(cx-sw/2,py-142,sw,24)end
  else
   local pw=math.min(180,math.max(132,w*.16));local py=bottom-p-60;m.Primary=rect(right-p-pw,py,pw,60);m.Secondary=rect(m.Primary.X-52,py+8,44,44)
   for i,id in ipairs({"Sonar","Ability","Weapon1","Weapon2"})do m[id]=rect(right-p-218+(i-1)*56,py-58,50,50)end
   local sw=math.min(248,math.floor(w*.25));local sx=math.min(x+(w-sw)/2,right-p-pw-60-sw);m.Status=rect(sx,bottom-p-62,sw,62);m.Pods=rect(sx,m.Status.Y-26,sw,24)
   if w>1060 then m.LeftHint=rect(x+p,bottom-p-44,math.min(310,math.floor(w*.29)),44)end
  end
  m.Reticle=rect(x+w*.5-44,y+h*.43-44,88,88)
 else
  local dockW=math.min(516,w-2*p);local dockY=bottom-p-(if touch and portrait then 172 else 68)
  m.Management=rect(x+(w-dockW)/2,dockY,dockW,68);local cellW=math.floor((dockW-12-3*4)/4)
  m.Tabs={};for i,id in ipairs({"Build","Animals","Supplies","Manage"})do m.Tabs[id]=rect(m.Management.X+math.floor((dockW-4*cellW-12)/2)+(i-1)*(cellW+4),m.Management.Y+5,cellW,58)end
  local primaryW=math.min(232,w-2*p);m.Primary=rect(x+(w-primaryW)/2,m.Management.Y-60,primaryW,54)
  m.VisitBack=rect(x+(w-primaryW)/2,m.Management.Y+8,primaryW,52);m.PlotDirectory=rect(right-p-112,m.Management.Y-60,112,50)
  m.Quickbar=rect(x+(w-math.min(212,w-2*p))/2,m.Management.Y-110,math.min(212,w-2*p),44)
  m.Visitor=rect(x+p,targetY,math.min(224,w-2*p),53)
 end
 return m
end
function L.modal(width,height,insets,kind)
 local s=L.safe(width,height,insets);local w=math.min(1000,s.W-16);local h=math.min(648,s.H-16);local x=s.X+(s.W-w)/2;local y=s.Y+(s.H-h)/2
 local header=if h<330 then 50 else 58;local bodyH=h-header-12;local wide=w>=820 and h>=420
 local out={Panel=rect(x,y,w,h),Title=rect(16,6,w-80,44),Close=rect(w-58,6,44,44),Body=rect(14,header,w-28,bodyH),Wide=wide,Compact=not wide,Safe=s}
 if kind=="Hangar" then
  if wide then
   local leftW=math.min(184,math.floor(w*.21));local rightW=math.min(248,math.floor(w*.26));local centerW=w-leftW-rightW-44
   out.Fleet=rect(14,header,leftW,bodyH);out.Preview=rect(22+leftW,header,centerW,math.max(170,math.floor(bodyH*.56)))
   out.Equipment=rect(22+leftW,out.Preview.Y+out.Preview.H+8,centerW,bodyH-out.Preview.H-8)
   out.Detail=rect(w-rightW-14,header,rightW,bodyH)
  else
   local previewH=if h<330 then 112 else 180
   out.Scroll=out.Body;out.Content={W=w-42,H=previewH+620};out.Preview=rect(0,0,w-42,previewH)
  end
 end
 return out
end
return L
