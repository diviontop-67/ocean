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
-- Open-ocean HUD. The transparent instrument lane and independent touch
-- controls leave the central sea clear. All coordinates are already in the
-- ScreenGui's CoreUISafeInsets space; do not subtract the top bar twice.
local function voyageHud(m,opts)
 local s=m.Safe;local x,y,w,h=s.X,s.Y,s.W,s.H;local right,bottom=x+w,y+h
 if m.Portrait or w<540 or h<240 then return nil end
 local p=if h<330 then 8 else 12;local gap=if h<330 then 6 else 8;local bx,by=right-p,bottom-p;local giant=opts.GiantCargo==true
 local groupH=if giant then 120 else 104;local podsH=if giant then 48 else 32
 local function shortcuts(hasMap,size)
  local i=0;local wide=math.max(60,size);if hasMap then m.Map=rect(x+p,y+p,wide,size);i+=1 end
  m.Journal=rect(x+p,y+p+i*(size+gap),wide,size);i+=1
  m.Index=rect(x+p,y+p+i*(size+gap),wide,size);i+=1
  m.Cargo=rect(x+p,y+p+i*(size+gap),wide,size)
 end
 local targetL,targetR=x+p+54+gap,right-p-54;local noticeY=y+p+52
 if m.Touch then
  local joy=math.clamp(math.floor(h*.28+.5),76,104);local attack=math.clamp(math.floor(h*.25+.5),72,88);local catch=math.clamp(math.floor(attack*.78+.5),56,68)
  local k=if h>=330 and w>=760 then 48 else 46
  local edge=3;local actionGap=if h>=330 then 12 else 10;local controlGap=if h>=330 then 12 else 10
  m.LeftStick=rect(x+p,by-joy,joy,joy);m.RightStick=rect(bx-joy,by-joy,joy,joy)
  m.DirectAttacks=true;m.Weapon2=rect(m.RightStick.X-actionGap-attack,by-attack,attack,attack)
  m.Weapon1=rect(m.Weapon2.X-actionGap-attack,by-attack,attack,attack);m.Primary=rect(m.Weapon1.X-actionGap-catch,by-catch,catch,catch);m.Secondary=rect(m.Primary.X-actionGap-44,by-44,44,44)
  -- Spread piloting across thumbs: roll next to movement, depth next to
  -- look. The larger capture/attack targets keep their proven lower lane.
  local axisY=by-math.max(joy,attack,catch)-controlGap-k
  local rollX=x+p;local rollY=m.LeftStick.Y-controlGap-k
  m.RollLeft=rect(rollX,rollY,k,k);m.RollRight=rect(rollX+k+controlGap,rollY,k,k)
  local axisX=bx-(2*k+controlGap)
  m.Rise=rect(axisX,axisY,k,k);m.Dive=rect(axisX+k+controlGap,axisY,k,k)
  -- Scan/ability get their own row centered over Capture/first gadget.
  -- Leave a full extra gap beside the orientation/vertical controls.
  local gearX=math.floor(m.Primary.X+(m.Primary.W-k)*.5+.5)
  local gearY=axisY
  m.Sonar=rect(gearX,gearY,k,k)
  m.Ability=rect(math.floor(m.Weapon1.X+(m.Weapon1.W-k)*.5+.5),gearY,k,k)
  m.AimToggle=m.Sonar
  local mapD=math.min(math.clamp(math.floor(h*.36+.5),92,128),axisY-y-edge-gap)
  if mapD>=72 and opts.Challenge~=true then m.MapMini=rect(right-edge-mapD,y+edge,mapD,mapD)end
  m.FlightMenu=rect(right-edge-78,y+edge,78,44)
  -- Respect safe cutouts: only clear ornamental padding, not the inset.
  -- The former left shortcut lane remains clear of navigation buttons.
  local sx=x+edge;local sy=y+edge;local sw=math.min(188,gearX-gap-sx)
  if sy+groupH>math.min(m.LeftStick.Y-gap,rollY-gap)or sw<132 then return nil end
  m.Status=rect(sx,sy,sw,62);m.Pods=rect(sx,sy+groupH-podsH,sw,podsH)
  noticeY=y+edge;targetL=sx+sw+gap;targetR=if m.MapMini then m.MapMini.X-gap else m.FlightMenu.X-gap
  if targetR-targetL<132 then noticeY=m.Pods.Y+m.Pods.H+gap;targetL=sx;targetR=gearX-gap;if noticeY+62>rollY-gap then return nil end end
  if opts.Challenge==true then
   -- Skill HUD uses the largest centered unobstructed upper lane. No extra
   -- map or gear control during actual CHALLENGE. The two action controls
   -- align on the same baseline within reach of the right thumb.
   m.MapMini=nil;m.FlightMenu=nil
   local gh=58;local gy=y+p;local gl=x+p;local gr=bx
   if gy+gh>m.Status.Y-gap then gl=math.max(gl,m.Status.X+m.Status.W+gap)end
   if gy+gh>axisY-gap then gr=math.min(gr,axisX-gap)end
   local mid=x+w*.5;local symmetric=2*math.min(mid-gl,gr-mid)
   local gw=math.min(360,gr-gl);if symmetric>=220 then gw=math.min(gw,symmetric)end
   if gw<180 then return nil end
   m.Challenge=rect(math.clamp(mid-gw*.5,gl,gr-gw),gy,gw,gh)
   local al=m.Status.X+m.Status.W+gap;local ar=m.RightStick.X-gap;local aw=ar-al;local cancel=if aw>=240 then 70 else 58;local hold=math.min(176,aw-cancel-gap)
   if hold<44 then return nil end
   local left=math.floor(ar-hold-gap-cancel);m.Secondary=rect(left,by-54,cancel,54);m.Primary=rect(left+cancel+gap,by-54,hold,54)
   m.Attack=nil
  end
 else
  local size=if w>=1000 and h>=500 then 54 else 44;local k=if w>=1000 and h>=500 then 66 elseif w>=700 and h>=300 then 54 else 44;m.UniformActions=true
  shortcuts(false,size);if h<390 then for i,key in ipairs({'Journal','Index','Cargo'})do m[key]=rect(x+p+(i-1)*(60+gap),y+p,60,size)end end
  local d=math.clamp(math.floor(h*.22),100,160)
  local sw=math.min(232,math.floor(w*.28));m.Status=rect(x+p,by-groupH,sw,62);m.Pods=rect(x+p,by-podsH-4,sw,podsH)
  m.DirectAttacks=true;m.Weapon2=rect(bx-k,by-k,k,k);m.Weapon1=rect(m.Weapon2.X-gap-k,by-k,k,k);m.Primary=rect(m.Weapon1.X-gap-k,by-k,k,k);m.Secondary=rect(m.Primary.X-gap-k,by-k,k,k)
  local row=2*k+gap;local gx=bx-row;local gy=by-2*k-gap;m.DesktopGearRow={Right=bx,Y=gy,Size=k,Gap=gap}
  d=math.min(d,gy-(y+p)-gap);if d>=72 and opts.Challenge~=true then m.MapMini=rect(bx-d,y+p,d,d)end
  for i,id in ipairs({'Sonar','Ability'})do m[id]=rect(gx+(i-1)*(k+gap),gy,k,k)end
  targetL=x+p+math.max(60,size)+gap;targetR=if m.MapMini then m.MapMini.X-gap else bx-54
  if h<390 then targetR=math.min(targetR,gx-gap)end
  if opts.Challenge==true then
   local left=m.Status.X+m.Status.W+gap;local available=bx-left;local gw=math.min(360,available);local cx=math.clamp(x+w*.5,left+gw*.5,bx-gw*.5);local py=by-54
   m.Challenge=rect(cx-gw*.5,math.max(y+p+52,py-68),gw,58);local cancel=if available>=246 then 74 else 44;local hold=math.min(176,available-cancel-gap);local ax=math.floor(cx-(cancel+gap+hold)*.5+.5);m.Secondary=rect(ax,py+5,cancel,44);m.Primary=rect(ax+cancel+gap,py,hold,54);m.Attack=nil
  end
 end
 local tw=math.min(if m.Touch then 280 else 360,targetR-targetL)
 if tw<132 then return nil end
 local tx=math.clamp(x+(w-tw)*.5,targetL,targetR-tw);m.Target=rect(tx,noticeY,tw,62);m.Notice=rect(tx,noticeY,tw,56);m.Tutorial=m.Notice;m.ObjectiveDetail=m.Target
 m.Reticle=rect(x+w*.5-44,y+h*.43-44,88,88);m.VoyageHud=true;return m
end
-- Empty/unavailable slots do not leave ornamental holes in a desktop
-- toolbar. Keep the actual equipped order and align the row to the right.
-- The packed lane is a subset of the already collision-checked four cells.
function L.packDesktopGear(m,visible)
 local row=m and m.DesktopGearRow;if not row or m.Challenge then return {}end
 local keys={};for _,key in ipairs({'Sonar','Ability'})do if visible[key]==true then table.insert(keys,key)end end
 local out={};local left=row.Right-#keys*row.Size-math.max(0,#keys-1)*row.Gap
 for i,key in ipairs(keys)do out[key]=rect(left+(i-1)*(row.Size+row.Gap),row.Y,row.Size,row.Size)end
 return out
end
-- STYLE B independent candidate: desktop single aligned action dock and
-- a compact staggered two-row thumb island. The center ocean stays open;
-- the true safe rectangle, existing touch targets and skill fallback remain.
local function simulatorHud(m,opts)
 local s=m.Safe;local x,y,w,h=s.X,s.Y,s.W,s.H;local right,bottom=x+w,y+h
 if m.Portrait or h<255 or w<610 or (not m.Touch and w<940) then return nil end
 local p=h<330 and 8 or 12;local gap=h<330 and 10 or 12
 local bx,by=right-p,bottom-p;local edge=3
 local giant=opts.GiantCargo==true;local groupH=giant and 120 or 104;local podsH=giant and 48 or 32
 m.StyleB=true;m.DirectAttacks=true
 if m.Touch then
  local joy=math.clamp(math.floor(h*.27+.5),76,96);local attack=math.clamp(math.floor(h*.235+.5),72,88);local catch=math.clamp(math.floor(attack*.79+.5),56,68)
  local k=(h>=330 and w>=760)and 48 or 46;local scan=math.max(48,k+4)
  m.LeftStick=rect(x+p,by-joy,joy,joy);m.RightStick=rect(bx-joy,by-joy,joy,joy)
  local attackY=by-joy-gap-attack
  local depthX=bx-2*k-gap
  m.Weapon2=rect(math.min(m.RightStick.X,depthX)-gap-attack,attackY,attack,attack)
  m.Weapon1=rect(m.Weapon2.X-gap-attack,attackY,attack,attack)
  m.Primary=rect(m.RightStick.X-gap-catch,by-catch,catch,catch)
  m.Secondary=rect(m.Primary.X-gap-k,by-k,k,k)
  m.Sonar=rect(m.Secondary.X-gap-scan,by-scan,scan,scan)
  m.Ability=rect(m.Weapon1.X-gap-k,attackY+(attack-k)*.5,k,k)
  m.AimToggle=m.Sonar
  local depthY=m.RightStick.Y-gap-k
  m.Rise=rect(depthX,depthY,k,k);m.Dive=rect(depthX+k+gap,depthY,k,k)
  local rollY=m.LeftStick.Y-gap-k
  m.RollLeft=rect(m.LeftStick.X,rollY,k,k);m.RollRight=rect(m.LeftStick.X+k+gap,rollY,k,k)
  -- A complete minimap stays high-right, separate from both rows.
  local d=math.min(math.clamp(math.floor(h*.31+.5),88,116),attackY-y-gap-edge)
  if d<72 or m.Weapon2.X+m.Weapon2.W>depthX or m.Sonar.X<m.RollRight.X+m.RollRight.W+gap then return nil end
  m.MapMini=rect(right-edge-d,y+edge,d,d);m.FlightMenu=rect(right-edge-78,y+edge,78,44)
  local sw=math.min(188,m.Ability.X-gap-(x+edge))
  if sw<132 or y+edge+groupH>rollY-gap then return nil end
  m.Status=rect(x+edge,y+edge,sw,62);m.Pods=rect(x+edge,y+edge+groupH-podsH,sw,podsH)
 else
  local k=72;local nav=62;m.UniformActions=true
  -- Three desktop-only navigation tiles at the bottom left; status is
  -- genuinely raised to the upper left, no enclosure/banner/wallet.
  for i,key in ipairs({'Cargo','Index','Journal'})do m[key]=rect(x+p+(i-1)*(nav+gap),by-nav,nav,nav)end
  local sy=y+edge;local sw=math.min(240,math.floor(w*.24))
  m.Status=rect(x+edge,sy,sw,62);m.Pods=rect(x+edge,sy+groupH-podsH,sw,podsH)
  local rowY=by-k
  m.Weapon2=rect(bx-k,rowY,k,k);m.Weapon1=rect(m.Weapon2.X-gap-k,rowY,k,k)
  m.Primary=rect(m.Weapon1.X-gap-k,rowY,k,k);m.Secondary=rect(m.Primary.X-gap-k,rowY,k,k)
  m.DesktopGearRow={Right=m.Secondary.X-gap,Y=rowY,Size=k,Gap=gap}
  m.Ability=rect(m.DesktopGearRow.Right-k,rowY,k,k);m.Sonar=rect(m.Ability.X-gap-k,rowY,k,k)
  if m.Sonar.X<m.Journal.X+m.Journal.W+gap then return nil end
  local d=math.clamp(math.floor(h*.194+.5),110,148);m.MapMini=rect(right-edge-d,y+edge,d,d)
 end
 local left=m.Status.X+m.Status.W+gap;local rn=m.MapMini.X-gap
 local tw=math.min(m.Touch and 284 or 356,rn-left)
 if tw<136 then return nil end
 local tx=math.clamp(x+(w-tw)*.5,left,rn-tw)
 m.Target=rect(tx,y+edge,tw,62);m.Notice=rect(tx,y+edge,tw,56);m.Tutorial=m.Notice;m.ObjectiveDetail=m.Target
 m.Reticle=rect(x+w*.5-44,y+h*.43-44,88,88)
 -- No fallback into a cramped or intersecting modern lane.
 local ids={'Status','Pods','Target','MapMini','Primary','Secondary','Weapon1','Weapon2','Sonar','Ability','LeftStick','RightStick','RollLeft','RollRight','Rise','Dive','Cargo','Index','Journal'}
 for i,id in ipairs(ids)do local a=m[id];if a then
  if not L.inside(a,s)then return nil end
  for j=i+1,#ids do local b=m[ids[j]];if b and L.overlap(a,b)then return nil end end
 end end
 if opts.Challenge then
  m.MapMini=nil;m.FlightMenu=nil;m.Attack=nil
  if m.Touch then
   local gl=m.Status.X+m.Status.W+gap;local gr=bx;local gw=math.min(360,gr-gl)
   if gw<180 then return nil end
   local center=math.clamp(x+w*.5,gl+gw*.5,gr-gw*.5)
   m.Challenge=rect(center-gw*.5,y+edge,gw,58)
   local al=m.LeftStick.X+m.LeftStick.W+gap;local ar=m.RightStick.X-gap
   local cancel=ar-al>=240 and 70 or 58;local hold=math.min(176,ar-al-cancel-gap)
   if hold<44 then return nil end
   m.Primary=rect(ar-hold,by-54,hold,54);m.Secondary=rect(ar-hold-gap-cancel,by-54,cancel,54)
  else
   local gl=m.Journal.X+m.Journal.W+gap;local gr=bx;local gw=math.min(380,gr-gl)
   local center=math.clamp(x+w*.55,gl+gw*.5,gr-gw*.5);local py=by-54
   m.Challenge=rect(center-gw*.5,py-68,gw,58)
   local cancel,hold=76,176;local ax=center-(cancel+hold+gap)*.5
   m.Secondary=rect(ax,py,cancel,54);m.Primary=rect(ax+cancel+gap,py,hold,54)
  end
  local active={'Status','Pods','Primary','Secondary','Challenge','LeftStick','RightStick','Rise','Dive','RollLeft','RollRight','Cargo','Index','Journal'}
  for i,id in ipairs(active)do local a=m[id];if a then if not L.inside(a,s)then return nil end;for j=i+1,#active do if m[active[j]] and L.overlap(a,m[active[j]])then return nil end end end end
 end
 m.VoyageHud=true;return m
end
function L.layout(width,height,insets,input,mode,opts)
 local s=L.safe(width,height,insets);local x,y,w,h=s.X,s.Y,s.W,s.H;local right,bottom=x+w,y+h
 local p=if w<500 then 8 else 12;local gap=if w<500 then 4 else 8
 local compact=w<760;local portrait=h>w*1.1;local touch=input=="Touch";opts=opts or {}
 local m={Safe=s,Compact=compact,Portrait=portrait,Touch=touch,Mode=mode,GiantCargo=opts.GiantCargo==true}
 if mode=="Crash" then local cw=math.min(540,w-2*p);m.Crash=rect(x+(w-cw)/2,y+h*.24,cw,92);return m end
 if mode=="Recovery" then local cw=math.min(440,w-2*p);local ch=math.min(230,h-2*p);m.Recovery=rect(x+(w-cw)/2,y+(h-ch)/2,cw,ch);return m end
 if flight(mode) then local modern=simulatorHud(table.clone(m),opts) or voyageHud(table.clone(m),opts);if modern then return modern end end
 local topY=y+p;local available=w-2*p;local oneRow=w>=570
 if oneRow then
  -- One small top rail. Map has its own icon at desktop/tablet widths;
  -- on compact phones it remains available from the More sheet.
  local ow=math.clamp(math.floor(available*.19),94,206);local ww=math.clamp(math.floor(available*.13),92,126);local iw=70;local more=44;local mapW=if w>=690 then 44 else 0
  local trailing=more+gap+iw+gap+ww+(if mapW>0 then mapW+gap else 0)
  local rw=available-ow-trailing-2*gap;if rw<82 then ow=math.max(44,ow-(82-rw));rw=82 end
  m.Objective=rect(x+p,topY,ow,44);m.More=rect(right-p-more,topY,more,44)
  local cursor=m.More.X-gap;if mapW>0 then m.Map=rect(cursor-mapW,topY,mapW,44);cursor=m.Map.X-gap end
  m.Index=rect(cursor-iw,topY,iw,44);cursor=m.Index.X-gap;m.Wallet=rect(cursor-ww,topY,ww,44)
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
   -- Portrait orientation transitions keep the status above the left
   -- secondary touch target and thumbstick, rather than underneath them.
   local statusY=math.min(baseY-(if cols==2 then 48 else 0)-68,jy-50-gap-62);local single=w<315;local sw=math.min(w-2*p-(if single then 48 else 96),216)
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
   local sw=math.min(216,math.floor(w*.25));local sx=x+p;m.Status=rect(sx,bottom-p-62,sw,62);m.Pods=rect(sx,m.Status.Y-26,sw,24)
   if w>1060 then m.LeftHint=rect(sx+sw+gap,bottom-p-44,math.min(310,math.floor(w*.29)),44)end
  end
  m.Reticle=rect(x+w*.5-44,y+h*.43-44,88,88)
  if touch then m.FlightMenu=table.clone(m.More);if mode=='Capture'or mode=='Boss'then m.AimToggle=m.Sonar end end
 else
  local dockW=math.min(516,w-2*p);local dockY=bottom-p-(if touch and portrait then 172 else 68)
  m.Management=rect(x+(w-dockW)/2,dockY,dockW,68);local cellW=math.floor((dockW-12-3*4)/4)
  m.Tabs={};for i,id in ipairs({"Build","Animals","Supplies","Manage"})do m.Tabs[id]=rect(m.Management.X+math.floor((dockW-4*cellW-12)/2)+(i-1)*(cellW+4),m.Management.Y+5,cellW,58)end
  local primaryW=math.min(232,w-2*p);m.Primary=rect(x+(w-primaryW)/2,m.Management.Y-60,primaryW,54)
  m.VisitBack=rect(x+(w-primaryW)/2,m.Management.Y+8,primaryW,52);m.PlotDirectory=rect(right-p-112,m.Management.Y-60,112,50)
  m.Quickbar=rect(x+(w-math.min(212,w-2*p))/2,m.Management.Y-110,math.min(212,w-2*p),44)
  m.Visitor=rect(x+p,targetY,math.min(224,w-2*p),53)
 end
 -- During an accepted skill stage the ordinary weapon/aim row is not
 -- actionable. Use the free center-bottom lane, above one Hold and Cancel
 -- pair, without moving the ship status or native thumb controls.
 if opts.Challenge==true and flight(mode) then
  local laneL,laneR=x+p,right-p;local py=bottom-p-54;local gaugeY=py-90;local separateGauge=false
  if touch then
   laneL=math.max(laneL,m.LeftStick.X+m.LeftStick.W+gap);laneR=math.min(laneR,m.RightStick.X-gap,m.Rise.X-gap,m.RollLeft.X-gap)
   if not portrait then laneL=math.max(laneL,m.Status.X+m.Status.W+gap)
   elseif laneR-laneL<148 then
    -- Very narrow transient portrait leaves the full-width instrument
    -- above the lowest movement/status rail while the touch pair stays low.
    separateGauge=true;gaugeY=math.min(m.Pods.Y,m.RollRight.Y,m.RollLeft.Y)-90
   end
  elseif m.Status then
   if portrait and m.Status.X>x+p+8 then separateGauge=true;gaugeY=m.Pods.Y-90
   else laneL=math.max(laneL,m.Status.X+m.Status.W+gap)end
  end
  local available=math.max(1,laneR-laneL);local actionCenter=(laneL+laneR)*.5
  local gaugeL,gaugeR=if separateGauge then x+p else laneL,if separateGauge then right-p else laneR
  local gaugeW=math.floor(math.min(480,gaugeR-gaugeL));local center=math.clamp(x+w*.5,gaugeL+gaugeW*.5,gaugeR-gaugeW*.5);local gaugeX=math.floor(center-gaugeW*.5+.5)
  local cancelW=if available>=246 then 74 else 44;local holdW=math.floor(math.min(176,math.max(44,available-cancelW-gap)))
  local actionsW=holdW+cancelW+gap;if actionsW<=available then actionCenter=math.clamp(center,laneL+actionsW*.5,laneR-actionsW*.5)end;local actionX=math.floor(actionCenter-actionsW*.5+.5)
  -- Transient narrow portrait leaves Cancel in its original separate
  -- touch lane if two true hit targets cannot fit between the sticks.
  if actionsW>available and touch and portrait then m.Primary=rect(laneL,py,math.max(44,math.floor(available)),54)
  else m.Primary=rect(actionX+cancelW+gap,py,holdW,54);m.Secondary=rect(actionX,py+5,cancelW,44) end
  m.Challenge=rect(gaugeX,gaugeY,gaugeW,58)
 end
 -- Optional mini-map lane: never reserved by default or overlap normal
 -- primary controls. Chart remains available when no lane fits.
 local mapW=math.clamp(math.floor(w*.19),160,220);local mapH=math.floor(mapW*.70)
 if opts.Challenge==true then m.MapMini=nil elseif w>=880 then m.MapMini=rect(right-p-mapW,topY+52,mapW,mapH)
 elseif portrait and h>=530 then m.MapMini=rect(right-p-mapW,targetY+70,mapW,mapH)end
 if m.MapMini then
  if not L.inside(m.MapMini,s) then m.MapMini=nil
  else
   for _,key in ipairs({'Primary','Secondary','Status','Pods','LeftStick','RightStick','Rise','Dive','RollLeft','RollRight','Ability','Sonar','Weapon1','Weapon2','Target','Objective','Wallet','Index','More','Map','Region','Quickbar','PlotDirectory','Visitor','Management','VisitBack'})do
    if L.overlap(m.MapMini,m[key]) then m.MapMini=nil;break end
   end
  end
 end
 return m
end
-- One small arrow adjacent to an actual actionable UI widget. Prefer the
-- empty lane above/below; do not hide any other visible control.
function L.tutorialPointer(layout,target,visible,targetRect)
 local r=targetRect or layout[target] or (layout.Tabs and layout.Tabs[target]);local safe=layout.Safe;if not r or not safe then return nil end
 local aw,ah=82,34;local cx=r.X+r.W*.5;local cy=r.Y+r.H*.5
 local candidates={{X=cx-aw*.5,Y=r.Y-ah-6,W=aw,H=ah,Direction="Down"},{X=cx-aw*.5,Y=r.Y+r.H+6,W=aw,H=ah,Direction="Up"},{X=r.X-aw-6,Y=cy-ah*.5,W=aw,H=ah,Direction="Right"},{X=r.X+r.W+6,Y=cy-ah*.5,W=aw,H=ah,Direction="Left"}}
 -- Direct attack buttons now fill the immediate left-of-stick lane. The
 -- actual movement/aim thumb is still highlighted; put its one text/arrow
 -- in the free lane immediately above the neighboring movement row.
 if target=='RightStick' and layout.Touch and layout.RollRight then table.insert(candidates,{X=cx-aw*.5,Y=layout.RollRight.Y-ah-6,W=aw,H=ah,Direction='Down'})end
 for _,candidate in ipairs(candidates)do candidate.X=math.floor(candidate.X+.5);candidate.Y=math.floor(candidate.Y+.5);local fits=L.inside(candidate,safe)
  if fits then for key,yes in pairs(visible or {})do if yes and key~=target then local other=layout[key] or (layout.Tabs and layout.Tabs[key]);if other and L.overlap(candidate,other) then fits=false;break end end end end
  if fits then return candidate end
 end
 return nil
end
-- Fixed mobile overview: four full-width instrument rows and two short
-- metadata lines. The purchase/detail action is in the central hero lane,
-- not competing with these permanently visible stats.
function L.mobileShowroomCore(width,height)
 local w,h=math.floor(width),math.floor(height);local p=5;local tall=h>=242;local roleH=if tall then 25 else 20;local stateH=if tall then 18 else 14;local metaH=if tall then 24 else 18;local gap=2
 local statsY=p+roleH+stateH+3;local metaY=h-p-metaH*2-3;local rowH=math.floor((metaY-statsY-gap*3-3)/4)
 local r={Role=rect(p,p,w-p*2,roleH),State=rect(p,p+roleH,w-p*2,stateH),Cargo=rect(p,metaY,w-p*2,metaH),Ability=rect(p,metaY+metaH+3,w-p*2,metaH),Stats={}}
 for i,name in ipairs({'HEALTH','SHIELD','SPEED','DEPTH'})do r.Stats[name]=rect(p,statsY+(i-1)*(rowH+gap),w-p*2,rowH)end
 return r
end
function L.modal(width,height,insets,kind,opts)
 local s=L.safe(width,height,insets);opts=opts or {};local capW=({Hangar=1180,FrameEngineer=1180,Utility=1180,Gear=1180,Map=920,Visit=680,Inventory=680,Expansion=440,Purchase=440,More=420,Status=650,Settings=680,Plots=710,Merchants=580,Animals=1000,Build=760,Manage=690,Supplies=690,Quests=880,Index=1000,Passes=560,MoneyChoice=460,Bait=720})[kind] or 1000;local capH=({Hangar=710,FrameEngineer=710,Utility=710,Gear=710,Expansion=405,Purchase=306,More=416,Status=568,Settings=586,Passes=340,MoneyChoice=260,Bait=318,Visit=math.clamp(160+(opts.Exhibits or 2)*104,270,590)})[kind] or 648;if opts.CompactTutorial and kind=='Animals' then capW=460;capH=332 elseif kind=='Bait' then local n=math.clamp(finite(opts.BaitRecipes,6),1,6);capW=if n<=2 then 600 else 720;local availableWidth=math.min(capW,s.W-16)-28;capH=if availableWidth<470 then 410 else (if n<=4 then 244 else 264)+math.clamp(finite(opts.BaitExtra,0),0,6)*2 end;local w=math.min(capW,s.W-16);local h=math.min(capH,s.H-16)
 if kind=='Inventory' and opts.Touch~=true and s.W>=900 and s.H>=500 then
  -- A compact centered expedition ledger, not a screen-filling overlay.
  -- Keep actual native list scrolling and close target; small desktop
  -- windows and physical mobile retain their existing safe-area layout.
  w=math.min(w,math.clamp(math.floor(s.W*.40+.5),420,620))
  h=math.min(h,math.clamp(math.floor(s.H*.52+.5),300,460))
 end
 if kind=='Map' then
  -- The map is the entire body. Fit a near-square chart to the actual
  -- public world aspect (provided by controller), with one slim status line.
  -- No giant empty sidebar or stretched geography.
  local ratio=math.clamp(finite(opts.MapAspect,1.065),.5,2.5)
  local canvasH=math.max(1,math.min(h-104,(w-44)/ratio))
  w=math.min(w,math.max(if opts.ChartMenu==true then 300 else 196,math.floor(canvasH*ratio+44+.5)))
  h=math.min(h,math.max(180,math.floor(canvasH+104+.5)))
 end
 local dealer=kind=='Hangar' or kind=='FrameEngineer' or kind=='Utility' or kind=='Gear'
 local compactLandscape=dealer and opts.Touch==true and s.W>s.H*1.1 and w>=580 and h>=254
 -- Phone/tablet landscape uses the safe screen, not a desktop card scaled
 -- down and scrolled. The desktop/portrait fallbacks are unchanged.
 if compactLandscape then w=math.min(capW,s.W-8);h=math.min(capH,s.H-8)end
 local x=s.X+(s.W-w)/2;local y=s.Y+(s.H-h)/2
 local header=if compactLandscape then 54 elseif h<330 then 50 else 58;local bodyH=h-header-(if compactLandscape then 6 else 12)
 local wide=w>=820 and h>=420 or compactLandscape
 local out={Panel=rect(x,y,w,h),Title=rect(54,6,w-118,44),Close=rect(w-58,6,44,44),Body=rect(if compactLandscape then 8 else 14,header,w-(if compactLandscape then 16 else 28),bodyH),Wide=wide,Compact=not wide,CompactLandscape=compactLandscape,Safe=s}
 if kind=='Map' and opts.ChartMenu==true then out.ChartMenu=rect(w-136,6,70,44);out.Title=rect(54,6,math.max(26,w-196),44)end
 if kind=="Hangar" or kind=="FrameEngineer" or kind=="Utility" or kind=="Gear" then
  if wide then
   local railW=if compactLandscape then math.clamp(math.floor(w*.10),60,88) elseif w>=1000 then 98 else 74;local rightW=if compactLandscape then math.clamp(math.floor(w*.32),198,320) else math.max(270,math.floor(w*.30));local margin=if compactLandscape then 8 else 14;local laneGap=if compactLandscape then 8 else 10;local previewX=margin+railW+laneGap
   local previewW=w-rightW-previewX-margin-(if compactLandscape then laneGap else 12)
   out.Rail=rect(margin,header,railW,bodyH);out.Preview=rect(previewX,header,previewW,bodyH)
   out.Detail=rect(w-rightW-margin,header,rightW,bodyH)
   if compactLandscape then out.ShowroomAction=rect(previewX,header+bodyH-44,previewW,44);out.MobileCore=L.mobileShowroomCore(rightW,bodyH)end
  else
   local previewH=if h<330 then 112 else 180
   out.Scroll=out.Body;out.Content={W=w-42,H=previewH+620};out.Preview=rect(0,0,w-42,previewH)
  end
 end
 return out
end
return L
