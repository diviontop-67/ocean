--!nonstrict
-- Optional Expedition Journal. Actual Tasks/Surveys/Events and daily
-- visit reward, no new remote, payout, participant progress, or steering.
local T=require(script.Parent.OverhaulUITheme)
local U=require(script.Parent.OverhaulUIModel)
local J=require(script.Parent.OverhaulUIJournalRules)
local P=T.Colors
local V={}
local function pretty(s)if type(s)~='string' then return '—' end;return (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' '))end
-- Compute wrapped label height before constructing its card. Use native
-- TextService where available, plus conservative deterministic fallback for
-- the source fixture (no dependency on delayed TextBounds/AbsoluteSize).
local function wrappedHeight(text,fontSize,width,face,minimum)
 width=math.max(72,width);local lines,used=1,0
 local function measure(token)return (utf8.len(token) or #token)*fontSize*.65 end
 for token in string.gmatch(text or '','%S+')do
  local tw=measure(token);local gap=if used>0 then measure(' ') else 0
  if used>0 and used+gap+tw>width then lines+=1;used=0;gap=0 end
  if tw>width then local chunks=math.ceil(tw/width);lines+=chunks-1;used=tw-(chunks-1)*width else used+=gap+tw end
 end
 local fallback=math.ceil(lines*fontSize*1.22+7);local measured=0
 local ok,bounds=pcall(function()return game:GetService('TextService'):GetTextSize(text,fontSize,face,Vector2.new(width,10000))end)
 if ok and typeof(bounds)=='Vector2' then measured=math.ceil(bounds.Y+8)end
 return math.max(minimum or 0,fallback,measured)
end
local function block(parent,h,name)
 local order=#parent:GetChildren();local o=T.panel(parent,name or 'Card');o.Size=UDim2.new(1,-2,0,h);o.LayoutOrder=order;if parent:GetAttribute('GarageDetail') then o:SetAttribute('GarageDetail',true)end;return o
end
local function title(p,text,size,y)
 local strong=p:GetAttribute('GarageDetail')==true;local o=T.label(p,text,(size or 18)+(if strong then 1 else 0),{Bold=true,Color=if strong then P.White else P.Ink});if strong then o.Font=Enum.Font.GothamBlack;o.TextStrokeTransparency=.10 end;o.Position=UDim2.fromOffset(14,y or 6);o.Size=UDim2.new(1,-28,0,28);return o
end
local function desc(p,text,y,h,color)
 local strong=p:GetAttribute('GarageDetail')==true;local o=T.label(p,text,if strong then 15 else 14,{Wrap=true,Bold=strong,Color=color or (if strong then P.HudText else P.Muted)});if strong then o.TextStrokeTransparency=.18 end;o.Position=UDim2.fromOffset(14,y or 36);o.Size=UDim2.new(1,-28,0,h or 35);return o
end
local function header(parent,a,b)
 local extra=T.textExtra();local strong=parent:GetAttribute('GarageDetail')==true;local detailHeight=if strong and b then wrappedHeight(b,15+extra,(parent:GetAttribute('ContentWidth') or 198)-45,Enum.Font.GothamBold,26+extra) else 26+extra;local f=T.make('Frame',parent,{Name='Section_'..a,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,if b then math.max(60+extra*2,32+extra+detailHeight+2) else 40+extra),LayoutOrder=#parent:GetChildren(),ZIndex=4})
 if parent:GetAttribute('GarageDetail') then f:SetAttribute('GarageDetail',true)end
 local accent=T.make('Frame',f,{Name='SectionRule',Position=UDim2.fromOffset(2,7),Size=UDim2.fromOffset(3,23),BackgroundColor3=P.Gold,BorderSizePixel=0,ZIndex=5});T.round(accent,2)
 local l=title(f,a,21,0);l.Position=UDim2.fromOffset(13,2);l.Size=UDim2.new(1,-26,0,32+extra)
 if b then desc(f,b,32+extra,detailHeight)end;return f
end
local function note(parent,a,b,clr)
 local extra=T.textExtra();local strong=parent:GetAttribute('GarageDetail')==true;local detailH=if strong and b then wrappedHeight(b,15+extra,(parent:GetAttribute('ContentWidth') or 198)-45,Enum.Font.GothamBold,48+extra) else 48+extra
 local h=(if b then 84 else 50)+extra*2;if b and strong then h=math.max(h,31+extra+detailH+5)end
 local f=block(parent,h);title(f,a,17,5);if b then local d=desc(f,b,31+extra,detailH,clr);if strong then d.Name='NoteDetail'end end;return f
end
local function button(p,name,label,enabled,fn,style,x,y,w,h)
 local b=T.button(p,name,label,style or 'primary',nil,fn);b.Object.Position=UDim2.new(x or 0,if x then 4 else 14,0,y or 0);b.Object.Size=UDim2.new(w or 1,if w then -8 else -28,0,h or 46);b:set(label,enabled,style);return b.Object
end
local function row(parent,name,detail,action,enabled,fn,style)
 local extra=T.textExtra();local width=parent:GetAttribute('ContentWidth') or 0;local horizontal=action and width>=460 and extra<=4;local strong=parent:GetAttribute('GarageDetail')==true
 local actionWidth=if horizontal then math.min(200,math.floor(width*.39)) else 0
 local detailY=33+extra;local detailH=if strong then wrappedHeight(detail or '',15+extra,width-(if horizontal then actionWidth+53 else 45),Enum.Font.GothamBold,38+extra) else 38+extra
 local actionY=if strong then math.max(70+extra*2,detailY+detailH+4) else 70+extra*2
 local cardH=(if horizontal then 82 elseif action then 120 else 72)+extra*2
 if strong then cardH=math.max(cardH,if action and not horizontal then actionY+44+6 else detailY+detailH+6)end
 local f=block(parent,cardH,name)
 local h=title(f,name,18);local d=desc(f,detail or '',detailY,detailH);if strong then d.Name='RowDetail'end
 if horizontal then
  h.Size=UDim2.new(1,-actionWidth-36,0,28);d.Size=UDim2.new(1,-actionWidth-36,0,detailH)
  local b=T.button(f,'Action',action,style or 'primary',nil,fn);b.Object.Position=UDim2.new(1,-actionWidth-12,.5,-22);b.Object.Size=UDim2.fromOffset(actionWidth,44);b:set(action,enabled,style)
 elseif action then button(f,'Action',action,enabled,fn,style,nil,actionY,nil,44)end
 return f
end
local function owner(s,action,data)return function()s:owner(action,data)end end
local function redraw(s,fn)return function()fn();s:uiCue('UI.Select');s:refreshModal()end end
local function realOwner(s,action,payload)return s.Model:canOwnerAction(action,payload) and s.Model.Pending==nil and type(s.Actions.owner)=='function' end
local function tabs(s,body,selected)
 local strip=block(body,48,'JournalSections')
 for i,page in ipairs({{'Quests','TASKS'},{'Research','SURVEYS'},{'Events','EVENTS'}})do
  local kind,label=page[1],page[2]
  local b=button(strip,'JournalSection_'..kind,label,true,function()if s.Model.Panel~=kind then s:open(kind,true)end end,if selected==kind then 'primary'else 'paper',(i-1)/3,2,1/3,44)
  local l=b:FindFirstChild('ButtonText');if l then l.TextSize=15+math.min(2,T.textExtra())end
 end
end
local function allQuests(s,body)
 tabs(s,body,'Quests')
 local p=s.Model.Private;if not p or type(p.Quests)~='table' then note(body,'Quest log unavailable','Wait for your private collection profile.');return end
 local kinds={'Daily','Weekly','Monthly','Achievements'};if J.questSummary(s.Model,'Archived').Total>0 then table.insert(kinds,'Archived')end
 local names={Daily='Daily',Weekly='Weekly',Monthly='Monthly',Achievements='Milestones',Archived='Unclaimed'};local kind=s.QuestKind or 'Daily';if not table.find(kinds,kind) then kind='Daily';s.QuestKind=kind end
 local summary=J.questSummary(s.Model,kind)
 for _,q in ipairs(summary.Rows)do
  if q.Repeatable then q.Detail=(if q.Detail then q.Detail..' · 'else '')..'Repeatable contract'
  elseif q.Archived then q.Detail='Earlier '..string.lower(q.ArchiveSourceKind)..' tasks · '..tostring(q.Count)..' saved rewards' end
 end
 local extra=T.textExtra();local width=body:GetAttribute('ContentWidth') or 320;local short=s.Input=='Touch' and body.Size.Y.Offset<315
 -- Ready count belongs to the selected optional tab, not the persistent HUD.
 local tabCols=if width<380 and #kinds==5 then 3 else #kinds;local tabRows=math.ceil(#kinds/tabCols)
 local tabs=block(body,tabRows*48+4,'QuestTabs')
 for i,k in ipairs(kinds)do local q=J.questSummary(s.Model,k);local col=(i-1)%tabCols;local ri=math.floor((i-1)/tabCols);local txt=names[k]..(if q.Ready>0 then ' · '..tostring(q.Ready)..' ready' else '')
  local b=button(tabs,k,txt,true,function()if s.QuestKind~=k then s.QuestKind=k;s:uiCue('UI.Select');s:refreshModal()end end,if kind==k then 'primary' elseif q.Ready>0 then 'gold' else 'paper',col/tabCols,2+ri*48,1/tabCols,44)
  local l=b:FindFirstChild('ButtonText');if l then l.TextSize=if width/tabCols<105 then 12 else 15 end
 end
 if not short then header(body,if kind=='Achievements' then tostring(summary.MilestonesClaimed)..' / '..tostring(summary.MilestonesTotal)..' milestones claimed' else tostring(summary.Completed)..' / '..tostring(summary.Total)..' completed',if summary.Ready>0 then tostring(summary.Ready)..' rewards ready' elseif kind=='Archived' then 'Completed rewards are kept' else 'Optional tasks · Earn rewards as you play')end
 local cols=if width>=550 then 3 elseif width>=350 then 2 else 1;local gap=9;local cellW=math.floor((width-17-(cols-1)*gap)/cols);local rowFrame=nil
 local function rewardText(q)
  local values={};if type(q.Coins)=='number' and q.Coins>0 then table.insert(values,'+'..U.exactCoins(q.Coins)..' Coins')end;if type(q.XP)=='number' and q.XP>0 then table.insert(values,'+'..U.exactNumber(q.XP)..' Aquarium XP')end
  return table.concat(values,' · ')
 end
 local compactRows=width>=430 and (body.Size.Y.Offset<235 or s.Input=='Touch' and body.Size.Y.Offset<315)
 if compactRows then
  local actionW=math.min(154,math.floor(width*.25));local leftW=width-actionW-37;local add=math.min(3,extra)
  for _,q in ipairs(summary.Rows)do
   local progress=math.clamp(q.Progress,0,q.Goal);local earned=progress>=q.Goal;local claimed=q.Claimed==true;local ready=earned and not claimed
   local titleH=wrappedHeight(q.Name,16+add,leftW-42,Enum.Font.GothamBlack,24+add)
   local detailH=if q.Detail then wrappedHeight(q.Detail,13+add,leftW-10,Enum.Font.GothamBold,19+add)else 0
   local progressText=if q.ProgressUnit=='Percent'then tostring(math.floor(progress))..'%'elseif kind=='Archived'then tostring(q.Count)..(if q.Count==1 then ' task reward'else ' task rewards')else tostring(math.floor(progress))..' / '..tostring(q.Goal)
   local reward=rewardText(q);local statW=math.min(116,math.floor(leftW*.32));local rewardW=leftW-statW-16
   local rowH=math.max(22+add,wrappedHeight(reward,14+add,rewardW,Enum.Font.GothamBold,22+add),wrappedHeight(progressText,13+add,statW,Enum.Font.GothamBold,22+add))
   local h=math.max(80,8+titleH+detailH+rowH+15)
   local tile=block(body,h,q.Id);local edge=tile:FindFirstChildOfClass('UIStroke');if edge and ready then edge.Color=P.Gold;edge.Thickness=3 elseif edge and claimed then edge.Color=P.Mint end
   local icon=T.icon(tile,if claimed then 'Award'elseif q.Coins>0 then 'Coin'else 'Quest',if claimed then P.Mint elseif ready then P.Gold else P.Cyan);icon.Position=UDim2.fromOffset(7,6);icon.Size=UDim2.fromOffset(30,30)
   local name=T.label(tile,q.Name,16+add,{Name='QuestTitle',Bold=true,Wrap=true,Color=P.White});name.Font=Enum.Font.GothamBlack;name.Position=UDim2.fromOffset(42,5);name.Size=UDim2.fromOffset(leftW-42,titleH)
   local y=6+titleH
   if detailH>0 then local d=T.label(tile,q.Detail,13+add,{Name='QuestActualProgress',Bold=true,Wrap=true,Color=P.HudMuted});d.Position=UDim2.fromOffset(9,y);d.Size=UDim2.fromOffset(leftW-10,detailH);y+=detailH end
   local stat=T.label(tile,progressText,13+add,{Name='QuestProgress',Bold=true,Wrap=true,Color=if ready then P.Gold elseif claimed then P.Mint else P.HudText});stat.Position=UDim2.fromOffset(9,y);stat.Size=UDim2.fromOffset(statW,rowH)
   local amount=T.label(tile,reward,14+add,{Name='QuestReward',Bold=true,Wrap=true,Color=P.Gold,X=Enum.TextXAlignment.Right});amount.Position=UDim2.fromOffset(16+statW,y);amount.Size=UDim2.fromOffset(rewardW,rowH);y+=rowH
   local bar=T.bar(tile,'Progress',if earned then P.Gold else P.Cyan,7);bar.Object.Position=UDim2.fromOffset(9,y);bar.Object.Size=UDim2.fromOffset(leftW-9,7);bar:set(progress/q.Goal)
   local action=if claimed then 'CLAIMED'elseif ready then 'CLAIM'else 'IN PROGRESS'
   local b=T.button(tile,'Claim',action,if ready then 'gold'else 'hud',nil,owner(s,'ClaimQuest',q.ClaimPayload or {}))
   b.Object.Position=UDim2.new(1,-actionW-10,.5,-22);b.Object.Size=UDim2.fromOffset(actionW,44);b:set(action,ready and q.ClaimPayload~=nil and realOwner(s,'ClaimQuest',q.ClaimPayload),if ready then 'gold'else 'hud')
  end
 else
 for i,q in ipairs(summary.Rows)do
  local col=(i-1)%cols
  if col==0 then
   local height=0
   for j=i,math.min(i+cols-1,#summary.Rows)do local t=summary.Rows[j];local ht=wrappedHeight(t.Name or t.Id,(if short then 15 else 17)+extra,cellW-44,Enum.Font.GothamBlack,29+extra);local detail=if type(t.Detail)=='string' and t.Detail~='' then wrappedHeight(t.Detail,13+extra,cellW-16,Enum.Font.GothamBold,21+extra) else 0;local reward=wrappedHeight(rewardText(t),14+extra,cellW-18,Enum.Font.GothamBold,21+extra);height=math.max(height,9+ht+detail+18+9+reward+44+8)end
   rowFrame=T.make('Frame',body,{Name='QuestCardRow_'..tostring(i),BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,height),LayoutOrder=#body:GetChildren(),ZIndex=4})
  end
  local progress=math.clamp(q.Progress,0,q.Goal);local earned=progress>=q.Goal;local claimed=q.Claimed==true;local ready=earned and not claimed
  local tile=T.panel(rowFrame,q.Id,'solid');tile.Position=UDim2.fromOffset(col*(cellW+gap),0);tile.Size=UDim2.new(0,cellW,1,0)
  local edge=tile:FindFirstChildOfClass('UIStroke');if edge and ready then edge.Color=P.Gold;edge.Thickness=3 elseif edge and claimed then edge.Color=P.Mint end
  local icon=T.icon(tile,if claimed then 'Award' elseif (q.Coins or 0)>0 then 'Coin' else 'Quest',if claimed then P.Mint elseif ready then P.Gold else P.Cyan);icon.Position=UDim2.fromOffset(7,6);icon.Size=UDim2.fromOffset(30,30)
  local titleSize=if short then 15 else 17;local titleH=wrappedHeight(q.Name or q.Id,titleSize+extra,cellW-44,Enum.Font.GothamBlack,29+extra)
  local titleLabel=T.label(tile,q.Name or q.Id,titleSize,{Name='QuestTitle',Bold=true,Color=P.White,Wrap=true});titleLabel.Font=Enum.Font.GothamBlack;titleLabel.TextStrokeTransparency=.06;titleLabel.Position=UDim2.fromOffset(40,4);titleLabel.Size=UDim2.new(1,-46,0,titleH)
  local y=5+titleH
  if type(q.Detail)=='string' and q.Detail~='' then local dh=wrappedHeight(q.Detail,13+extra,cellW-16,Enum.Font.GothamBold,21+extra);local d=T.label(tile,q.Detail,13,{Name='QuestActualProgress',Bold=true,Color=P.HudMuted,Wrap=true});d.Position=UDim2.fromOffset(8,y);d.Size=UDim2.new(1,-16,0,dh);y+=dh end
  local progressText=if q.ProgressUnit=='Percent' then tostring(math.floor(progress))..'%' elseif kind=='Archived' then tostring(q.Count or q.Goal)..(if (q.Count or q.Goal)==1 then ' task reward' else ' task rewards') else tostring(math.floor(progress))..' / '..tostring(q.Goal)
  local stat=T.label(tile,progressText,13,{Name='QuestProgress',Bold=true,Color=if ready then P.Gold elseif claimed then P.Mint else P.HudText,X=Enum.TextXAlignment.Center});stat.Position=UDim2.fromOffset(6,y);stat.Size=UDim2.new(1,-12,0,18);y+=18
  local bar=T.bar(tile,'Progress',if earned then P.Gold else P.Cyan,7);bar.Object.Position=UDim2.fromOffset(9,y);bar.Object.Size=UDim2.new(1,-18,0,7);bar:set(progress/q.Goal);y+=9
  local reward=rewardText(q);local rh=wrappedHeight(reward,14+extra,cellW-18,Enum.Font.GothamBold,21+extra);local amount=T.label(tile,reward,14,{Name='QuestReward',Bold=true,Color=P.Gold,Wrap=true,X=Enum.TextXAlignment.Center});amount.Position=UDim2.fromOffset(8,y);amount.Size=UDim2.new(1,-16,0,rh)
  local action=if claimed then 'CLAIMED' elseif ready then 'CLAIM' else 'IN PROGRESS';local enabled=ready and q.ClaimPayload~=nil and realOwner(s,'ClaimQuest',q.ClaimPayload);local btn=T.button(tile,'Claim',action,if ready then 'gold' else 'hud',nil,owner(s,'ClaimQuest',q.ClaimPayload or {}));btn.Object.Position=UDim2.new(0,8,1,-49);btn.Object.Size=UDim2.new(1,-16,0,44);btn:set(action,enabled,if ready then 'gold' else 'hud')
 end
 end
 if summary.Total==0 then note(body,'No tasks in this tab','Optional tasks appear when ready.')end
 local nextGoal=s.Model:tutorial()
 if nextGoal and nextGoal.Offer then
  local offer=nextGoal.Offer
  local def=s.Catalog and s.Catalog.Utility and s.Catalog.Utility[offer.Id]
  local name=if def then def.Name else pretty(offer.Id)
  local taskText=if nextGoal.Target=='OwnRegister' then 'Collect coins' elseif nextGoal.Target=='BoardingPoint' then 'Catch another fish' else nextGoal.Title
  note(body,name..' · '..U.exactCoins(offer.Cost)..' coins',taskText)
 end
 local guide=s.Model:tutorial();if guide then row(body,'First expedition · '..guide.Step..' / '..guide.Total,guide.Title,if guide.CanSkip then (if s.SkipConfirm then 'CONFIRM SKIP' else 'SKIP TUTORIAL…') else nil,guide.CanSkip and realOwner(s,'SkipTutorial'),if s.SkipConfirm then owner(s,'SkipTutorial',{})else redraw(s,function()s.SkipConfirm=true end),'paper')end
end
local function dailyRewards(s,body)
 local p=s.Model.Private;local d=p and p.DailyRewards
 if not d then note(body,'Daily rewards unavailable');return end
 local extra=T.textExtra();header(body,'Seven visits','Come back any day. No lost streaks.')
 local cols=if (body:GetAttribute('ContentWidth') or 0)>=430 then 4 else 3;local cardRow
 for i,r in ipairs(d.Rows or {})do
  local col=(i-1)%cols;if col==0 then cardRow=T.make('Frame',body,{Name='DailyRow_'..i,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,108+extra*2),LayoutOrder=#body:GetChildren(),ZIndex=4})end
  local tile=T.panel(cardRow,'Day_'..r.TrackIndex,'paper');tile.Position=UDim2.new(col/cols,3,0,3);tile.Size=UDim2.new(1/cols,-6,1,-6)
  local edge=tile:FindFirstChildOfClass('UIStroke');if r.Current then edge.Color=P.Gold;edge.Thickness=2;edge.Transparency=.15 end
  local lbl=T.label(tile,'DAY '..r.TrackIndex,13,{Bold=true,Color=if r.Current then P.Gold else P.HudMuted,X=Enum.TextXAlignment.Center});lbl.Position=UDim2.fromOffset(2,4);lbl.Size=UDim2.new(1,-4,0,22+extra)
  local ico=T.icon(tile,if r.Claimed then 'Award' else 'Coin',if r.Claimed then P.Mint else P.Gold);ico.Position=UDim2.new(.5,-17,0,26+extra);ico.Size=UDim2.fromOffset(34,34)
  local amount=T.label(tile,if r.Claimed then 'COLLECTED' else U.coins(r.Coins),if r.Claimed then 11 else 18,{Bold=true,Color=if r.Claimed then P.Mint else P.HudText,X=Enum.TextXAlignment.Center});amount.Position=UDim2.new(0,3,1,-34-extra);amount.Size=UDim2.new(1,-6,0,30+extra)
 end
 if d.ClaimedToday then note(body,'Today’s reward confirmed','Visit again on the next server day.')
 elseif d.NextIndex then row(body,'Day '..tostring(d.NextIndex),U.exactCoins(d.NextCoins)..' Coins','CLAIM REWARD',d.CanClaim==true and realOwner(s,'ClaimDailyReward'),owner(s,'ClaimDailyReward',{DayKey=d.DayKey,TrackIndex=d.NextIndex}),'gold')end
end
local function researchView(s)
 return J.surveys(s.Model,s.Model.Research,s:now())
end
local function eventView(s)
 return J.eventView(s.Model,s.Model.WorldEvent,s:now())
end
local function summaryBar(body,name,caption)
 local extra=T.textExtra();local width=body:GetAttribute('ContentWidth')or 300
 local h=wrappedHeight(caption,16+extra,width-22,Enum.Font.GothamBold,32+extra)
 local f=block(body,h+8,name)
 local l=T.label(f,caption,16,{Name='JournalSummaryText',Bold=true,Color=P.HudText,Wrap=true,X=Enum.TextXAlignment.Center})
 l.Position=UDim2.fromOffset(8,4);l.Size=UDim2.new(1,-16,0,h)
 return f
end
local researchLabels={Recorded='RECORDED',Saving='SAVING…',Locked='LOCKED',Scan='AT MARKER',Hold='HOLD POSITION',Available='AVAILABLE',NotRecorded='NOT RECORDED',Unknown='UPDATING…'}
local function surveyCTA(s,id)
 local view=researchView(s)
 if not view or not J.canOpen(s.Model)then return false end
 for _,r in ipairs(view.Rows)do if r.Id==id then
  local function remember()
   local m=s.Model;local p=m.Private
   s.LastSurvey={Session=m.SessionId,Owner=p.OwnerUserId,Plot=p.PlotId,Generation=p.Generation,Id=id}
  end
  if r.Status=='Scan'or r.Status=='Hold'then remember();return s:open(nil,true)end
  if r.CanGuide and type(s.Actions.guideSite)=='function'then
   local ok,why=s.Actions.guideSite(id)
   if ok==true then remember();return s:open(nil,true)end
   s:notify('Route unavailable','Check the current submarine and chart.','info');return false,why
  end
 end end
 s:refreshModal();return false
end
local function research(s,body)
 tabs(s,body,'Research')
 local v=researchView(s);if not v then note(body,'Research unavailable','Wait for your admitted collection profile.');return end
 local prior=s.LastSurvey
 local profile=s.Model.Private
 if prior and prior.Session==s.Model.SessionId and prior.Owner==profile.OwnerUserId
  and prior.Generation==profile.Generation and prior.Plot==profile.PlotId then
  -- surveys() creates a fresh list. Never reorder the authoritative DTO.
  for i,entry in ipairs(v.Rows) do
   if entry.Id==prior.Id and i>1 then table.insert(v.Rows,1,table.remove(v.Rows,i));break end
  end
 else s.LastSurvey=nil end
 local summary={}
 if v.Tier then table.insert(summary,'TIER '..v.Tier)end
 if v.ResearchStars then table.insert(summary,tostring(v.ResearchStars)..' STARS')end
 -- If profile history is absent, do not falsely assert a collection count.
 if v.Known==v.Total then table.insert(summary,v.Recorded..' / '..v.Total..' RECORDED')end
 local short=body.Size.Y.Offset<250 and (body:GetAttribute('ContentWidth')or 0)>=430
 if #summary>0 and not short then summaryBar(body,'SurveySummary',table.concat(summary,'  ·  '))end
 local extra=if short then 0 else T.textExtra();local width=body:GetAttribute('ContentWidth')or 300;local cols=if width>=430 then 2 else 1;local gap=8;local w=math.floor((width-15-(cols-1)*gap)/cols)
 local function measures(r)
  local th=wrappedHeight(r.Name,(if short then 17 else 18)+extra,w-51,Enum.Font.GothamBlack,if short then 24 else 28+extra)
  local st=r.WaterType..' · '..researchLabels[r.Status];local sh=wrappedHeight(st,(if short then 12 else 13)+extra,w-18,Enum.Font.GothamBold,if short then 20 else 22+extra)
  local dh=wrappedHeight(r.Detail,(if short then 13 else 14)+extra,w-20,Enum.Font.GothamBold,if short then 20 else 26+extra)
  local bar=if not short and r.Status=='Hold'and type(r.RequiredSeconds)=='number'then 12 else 0
  return {Title=th,Status=sh,Detail=dh,Bar=bar,Height=(if short then 6 else 8)+th+sh+dh+bar+51}
 end
 local rowFrame=nil
 for i,r in ipairs(v.Rows)do
  local col=(i-1)%cols;local m=measures(r)
  if col==0 then
   local h=m.Height;for k=i+1,math.min(i+cols-1,#v.Rows)do h=math.max(h,measures(v.Rows[k]).Height)end
   rowFrame=T.make('Frame',body,{Name='SurveyRow_'..i,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,h),LayoutOrder=#body:GetChildren(),ZIndex=4})
  end
  local tile=T.panel(rowFrame,r.Id,'solid');tile.Position=UDim2.fromOffset(col*(w+gap),0);tile.Size=UDim2.new(0,w,1,0)
  local tone=if r.Completed then P.Mint elseif r.Status=='Locked'then P.HudMuted elseif r.Pending then P.Gold else P.Cyan
  local edge=tile:FindFirstChildOfClass('UIStroke');if edge and r.Completed then edge.Color=P.Mint end
  local icon=T.icon(tile,if r.Completed then 'Award'else 'Sonar',tone);icon.Position=UDim2.fromOffset(7,8);icon.Size=UDim2.fromOffset(31,31)
  local titleLabel=T.label(tile,r.Name,if short then 17 else 18,{Name='SurveyName',Bold=true,Wrap=true,Color=P.White});titleLabel.Font=Enum.Font.GothamBlack;titleLabel.Position=UDim2.fromOffset(44,6);titleLabel.Size=UDim2.new(1,-50,0,m.Title)
  local y=6+m.Title
  local status=T.label(tile,r.WaterType..' · '..researchLabels[r.Status],if short then 12 else 13,{Name='SurveyStatus',Bold=true,Wrap=true,Color=tone});status.Position=UDim2.fromOffset(9,y);status.Size=UDim2.new(1,-18,0,m.Status);y+=m.Status
  local detail=T.label(tile,r.Detail,if short then 13 else 14,{Name='SurveyDetail',Wrap=true,Bold=true,Color=P.HudText});detail.Position=UDim2.fromOffset(9,y);detail.Size=UDim2.new(1,-18,0,m.Detail);y+=m.Detail
  if m.Bar>0 then local b=T.bar(tile,'SurveyDwell',P.Cyan,7);b.Object.Position=UDim2.fromOffset(9,y+2);b.Object.Size=UDim2.new(1,-18,0,7);b:set(math.clamp(r.ProgressSeconds/r.RequiredSeconds,0,1));y+=m.Bar end
  local at=r.Status=='Scan'or r.Status=='Hold';local guide=r.CanGuide and type(s.Actions.guideSite)=='function'
  local enabled=guide or at and J.canOpen(s.Model)
  local caption=if guide then 'FIND MARKER'elseif at then 'BACK TO SUB'elseif r.Completed then 'RECORDED'elseif r.Pending then 'SAVING…'elseif r.Status=='Locked'then 'LOCKED'elseif r.Status=='Unknown'then 'UPDATING…'else 'NOT RECORDED'
  local b=T.button(tile,'SurveyAction',caption,if enabled then 'primary'else 'hud',nil,function()surveyCTA(s,r.Id)end);b.Object.Position=UDim2.new(0,8,1,-49);b.Object.Size=UDim2.new(1,-16,0,44);b:set(caption,enabled,if enabled then 'primary'else 'hud')
 end
 if #summary>0 and short then summaryBar(body,'SurveySummary',table.concat(summary,'  ·  '))end
 if type(s.Model.track)=='function' then
  local goal=s.Model.Goal
  if goal and goal.Kind=='Survey' then
   row(body,goal.Name,if goal.Done then 'Survey complete' else 'Follow the survey marker','UNTRACK',true,function()s.Model.Goal=nil;s:refreshModal()end)
  else
   for _,entry in ipairs(v.Rows)do
    if entry.CanGuide then
     row(body,'My expedition',entry.Name,'TRACK',true,function()s.Model:track('Survey',entry.Id);s:refreshModal()end)
     break
    end
   end
  end
 end

end
local function canChart(s)
 return J.canOpen(s.Model)and type(s._mapReady)=='function'and s:_mapReady()and type(s.Actions.setWaypoint)=='function'
end
local function events(s,body)
 tabs(s,body,'Events')
 local v=eventView(s);if not v then note(body,'Ocean report unavailable','Wait for your admitted profile.');return end
 local live=v.Live;local width=body:GetAttribute('ContentWidth')or 300;local short=body.Size.Y.Offset<250 and width>=430;local extra=if short then math.min(3,T.textExtra())else T.textExtra()
 if live then
  local compact=width>=420 and (extra<=4 or short);local actionW=if compact then math.min(180,math.floor(width*.35))else 0
  local titleWidth=width-60-actionW;local detailW=width-24-actionW
  local th=wrappedHeight(live.Name,19+extra,titleWidth,Enum.Font.GothamBlack,28+extra)
  local sub=pretty(live.RegionId)..' · '..string.upper(live.Phase)
  local sh=wrappedHeight(sub,14+extra,detailW,Enum.Font.GothamBold,21+extra)
  local dh=wrappedHeight(live.Advice,14+extra,detailW,Enum.Font.GothamBold,24+extra)
  local yClock=8+th+sh;local clockH=24+extra
  local yDetail=yClock+clockH;local h=yDetail+dh+8+(if compact then 0 else 48)
  local tile=block(body,h,'LiveOceanEvent');local icon=T.icon(tile,'Map',P.Gold);icon.Position=UDim2.fromOffset(9,8);icon.Size=UDim2.fromOffset(31,31)
  local name=T.label(tile,live.Name,19,{Name='LiveEventName',Bold=true,Wrap=true,Color=P.White});name.Font=Enum.Font.GothamBlack;name.Position=UDim2.fromOffset(48,4);name.Size=UDim2.fromOffset(titleWidth,th)
  local state=T.label(tile,sub,14,{Name='LiveEventPhase',Bold=true,Wrap=true,Color=P.HudText});state.Position=UDim2.fromOffset(10,8+th);state.Size=UDim2.fromOffset(detailW,sh)
  local clock=T.label(tile,J.eventClock(s.Model.WorldEvent,s.Model.SessionId,s:now())or 'Updating event…',16,{Name='LiveEventClock',Bold=true,Color=P.Gold});clock.Position=UDim2.fromOffset(10,yClock);clock.Size=UDim2.fromOffset(detailW,clockH)
  local advice=T.label(tile,live.Advice,14,{Name='LiveEventAdvice',Wrap=true,Color=P.HudText});advice.Position=UDim2.fromOffset(10,yDetail);advice.Size=UDim2.fromOffset(detailW,dh)
  local able=canChart(s)
  local b=T.button(tile,'EventChart','VIEW CHART','primary',nil,function()if canChart(s)then s:open('Map',true)end end)
  if compact then b.Object.Position=UDim2.new(1,-actionW-10,.5,-22);b.Object.Size=UDim2.fromOffset(actionW,44)
  else b.Object.Position=UDim2.new(0,9,1,-49);b.Object.Size=UDim2.new(1,-18,0,44)end
  b:set('VIEW CHART',able,'primary')
 else summaryBar(body,'OceanEventStatus',if v.Status=='No active event'then 'NO ACTIVE EVENT'else 'AWAITING OCEAN REPORT')end
 local event=s.Model.WorldEvent
 if event and event.EventId and event.WorldSessionId==s.Model.SessionId then
  local progress=event.ProgressGeneration==(s.Model.Vehicle and s.Model.Vehicle.Generation) and event.Progress
  local status=({Confirmed='Participation saved',Pending='Verifying participation',Interrupted='Attempt interrupted',Participating='Participating'})[progress]
  if live then
   note(body,status or 'How to join','Stay in the zone for '..(if live.Kind=='Whirlpool' then '15' else '20')..' seconds. Travel 24 studs or use sonar. Survive or leave safely for 5 seconds.')
  elseif event.Phase=='Ended' then
   row(body,if progress=='Confirmed' or progress=='Pending' then status else 'Event ended','Explore an unfinished survey','SURVEYS',true,function()s:open('Research',true)end)
  end
 end
 -- History is the owner's durable first-recorded status, never progress
 -- or a claim for the current global event.
 header(body,'Event records','Previously recorded events')
 local cols=if width>=440 then 3 else if width>=278 then 2 else 1;local gap=7;local w=math.floor((width-12-(cols-1)*gap)/cols)
 local row=nil
 for i,r in ipairs(v.History)do
  local col=(i-1)%cols;local titleH=wrappedHeight(r.Name,16+extra,w-14,Enum.Font.GothamBlack,26+extra)
  local statusH=wrappedHeight(r.Status,13+extra,w-12,Enum.Font.GothamBold,24+extra)
  if col==0 then
   local h=titleH+statusH+43
   for k=i+1,math.min(i+cols-1,#v.History)do local other=v.History[k];h=math.max(h,wrappedHeight(other.Name,16+extra,w-14,Enum.Font.GothamBlack,26+extra)+wrappedHeight(other.Status,13+extra,w-12,Enum.Font.GothamBold,24+extra)+43)end
   row=T.make('Frame',body,{Name='EventRecords_'..i,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,h),LayoutOrder=#body:GetChildren(),ZIndex=4})
  end
  local tile=T.panel(row,r.Kind,'solid');tile.Position=UDim2.fromOffset(col*(w+gap),0);tile.Size=UDim2.new(0,w,1,0)
  local icon=T.icon(tile,if r.Recorded then 'Award'else 'Map',if r.Recorded then P.Mint else P.Steel);icon.Position=UDim2.new(.5,-16,0,5);icon.Size=UDim2.fromOffset(32,32)
  local l=T.label(tile,r.Name,16,{Name='EventRecordName',Bold=true,Wrap=true,Color=P.White,X=Enum.TextXAlignment.Center});l.Font=Enum.Font.GothamBlack;l.Position=UDim2.fromOffset(5,39);l.Size=UDim2.new(1,-10,0,titleH)
  local status=T.label(tile,r.Status,13,{Name='EventRecordStatus',Bold=true,Wrap=true,Color=if r.Recorded then P.Mint else P.HudMuted,X=Enum.TextXAlignment.Center});status.Position=UDim2.fromOffset(5,39+titleH);status.Size=UDim2.new(1,-10,0,statusH)
 end
end
function V.fingerprint(s,kind)
 if kind=='Research'then
  local v=researchView(s);if not v then return 'research:none'end
  local keys={'research',tostring(v.Tier),tostring(v.ResearchStars),tostring(v.Recorded),tostring(v.Known)}
  for _,r in ipairs(v.Rows)do keys[#keys+1]=table.concat({r.Id,r.Status,r.Detail,tostring(r.CanGuide)},':')end
  return table.concat(keys,'|')
 elseif kind=='Events'then
  local v=eventView(s);if not v then return 'events:none'end
  local a=v.Live;local keys={'events',tostring(s.Model.WorldEvent and s.Model.WorldEvent.Progress),v.Status,if a then a.Kind..':'..a.RegionId..':'..a.Phase else '',tostring(s.Model.WorldEvent and s.Model.WorldEvent.EventId)}
  for _,r in ipairs(v.History)do keys[#keys+1]=r.Kind..':'..r.Status end
  return table.concat(keys,'|')
 end
 return nil
end
function V.updateClock(s,body)
 if s.Model.Panel~='Events'or not body then return false end
 local l=body:FindFirstChild('LiveEventClock',true);if not l then return false end
 local text=J.eventClock(s.Model.WorldEvent,s.Model.SessionId,s:now())or 'Updating event…'
 if l.Text==text then return false end;l.Text=text;return true
end
function V.render(s,body,kind)
 local f=({Quests=allQuests,Research=research,Events=events,DailyRewards=dailyRewards})[kind]
 if f then f(s,body);return true end
 return false
end
return V
