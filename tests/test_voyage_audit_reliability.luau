--!nonstrict
-- Real three voyage server entrypoints, shared MemoryStore fixture and
-- deterministic yielding TeleportService/event scheduler. No Roblox live
-- calls; asynchronous failures use freshly constructed TeleportOptions.
local fs=require('@lune/fs');local luau=require('@lune/luau')
local checks=0;local function ck(x,m)checks+=1;assert(x,m or 'check '..checks)end
local function eq(a,b,m)ck(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function copy(v)if type(v)~='table'then return v end;local t={};for k,x in pairs(v)do t[k]=copy(x)end;return t end
local function equalIds(a,b)if #a~=#b then return false end;for i,x in ipairs(a)do if b[i]~=x then return false end end;return true end
local function fixture()
 local sim={Now=1700000000,Serial=0,Queue={},Maps={},Teleports={},Place=123456789,Universe=987654321}
 local function enqueue(at,fn,...)
  local thread=if type(fn)=='thread'then fn else coroutine.create(fn);table.insert(sim.Queue,{At=at,Thread=thread,Args=table.pack(...)})
 end
 function sim:advance(seconds)
  local untilAt=self.Now+seconds;local n=0
  while true do
   local best=nil;for i,row in ipairs(self.Queue)do if row.At<=untilAt and (not best or row.At<self.Queue[best].At)then best=i end end
   if not best then break end;n+=1;assert(n<100000,'fixture scheduler loop')
   local row=table.remove(self.Queue,best);self.Now=math.max(self.Now,row.At)
   local ok,delay=coroutine.resume(row.Thread,table.unpack(row.Args,1,row.Args.n));assert(ok,debug.traceback(row.Thread,tostring(delay)))
   if coroutine.status(row.Thread)~='dead'then enqueue(self.Now+math.max(.001,delay or 0),row.Thread)end
  end
  self.Now=untilAt
 end
 local tasks={spawn=function(f,...)enqueue(sim.Now,f,...)end,defer=function(f,...)enqueue(sim.Now+.001,f,...)end,delay=function(dt,f,...)enqueue(sim.Now+dt,f,...)end,wait=function(dt)return coroutine.yield(dt or .03)end}
 local function signal()
  local s={Links={}};function s:Connect(fn)table.insert(self.Links,fn);return {Disconnect=function()end}end
  function s:Fire(...)for _,fn in ipairs(self.Links)do enqueue(sim.Now,fn,...)end end
  return s
 end
 local function object(class)
  local o={ClassName=class,Name=class,Attrs={}}
  function o:IsA(c)return self.ClassName==c end
  function o:FindFirstChild(name)for _,x in ipairs(self.Children or {})do if x.Name==name then return x end end;return nil end
  function o:SetAttribute(k,v)self.Attrs[k]=v end
  function o:GetAttribute(k)return self.Attrs[k]end
  function o:Destroy()self.Parent=nil end
  return o
 end
 local function map(name)
  if sim.Maps[name]then return sim.Maps[name]end
  local m={Rows={},Writes=0}
  function m:GetAsync(k)local row=self.Rows[k];if row and row.Expires<=sim.Now then self.Rows[k]=nil;row=nil end;return row and copy(row.Value),row and row.Sort end
  function m:SetAsync(k,v,ttl,sort)if self.FailSet then error("fixture set unavailable")end;self.Rows[k]={Value=copy(v),Expires=sim.Now+ttl,Sort=sort};self.Writes+=1;if self.DelaySet then local d=self.DelaySet;self.DelaySet=nil;coroutine.yield(d)end end
  function m:RemoveAsync(k)self.Rows[k]=nil end
  function m:UpdateAsync(k,fn,ttl)
   local delay=self.DelayNext;self.DelayNext=nil
   local old,sort=self:GetAsync(k);local v,key=fn(old,sort);if v==nil then return nil end
   self:SetAsync(k,v,ttl,key or sort)
   if delay then coroutine.yield(delay)end
   return copy(v),key or sort
  end
  function m:GetRangeAsync(direction,limit,lower)
   self.RangeCalls=(self.RangeCalls or 0)+1
   if self.FailRangeAt and self.RangeCalls==self.FailRangeAt then error("fixture range unavailable")end
   local waitFor=self.DelayRange;self.DelayRange=nil
   if waitFor then coroutine.yield(waitFor)end
   if self.HideRange then return {} end
   local out={};for k in pairs(self.Rows)do local v,s=self:GetAsync(k)
    if v and (not lower or (s or 0)>(lower.sortKey or 0)or (s or 0)==(lower.sortKey or 0)and k>lower.key)then out[#out+1]={key=k,value=v,sortKey=s}end
   end
   table.sort(out,function(a,b)
    if (a.sortKey or 0)==(b.sortKey or 0) then return if direction=="Ascending"then a.key<b.key else a.key>b.key end
    return if direction=="Ascending"then (a.sortKey or 0)<(b.sortKey or 0)else (a.sortKey or 0)>(b.sortKey or 0)
   end)
   while #out>limit do table.remove(out)end;return out
  end
  sim.Maps[name]=m;return m
 end
 function sim:server(name,privateId,privateOwner)
  local server={Name=name,Players={},Sent={},Teleports={},Throw=0};local ws=object('Workspace');ws.Attrs.TT_GameplayExperience='SubmarineV12'
  function ws:GetServerTimeNow()return sim.Now end;server.Workspace=ws
  local players=object('Players');players.PlayerAdded=signal();players.PlayerRemoving=signal();function players:GetPlayers()return table.clone(server.Players)end
  local rs=object('ReplicatedStorage');rs.Children={};local modules=object('Folder');modules.Children={}
  for _,key in ipairs({'VoyageConfig','VoyageData'})do local o=object('ModuleScript');o.Name=key;modules.Children[#modules.Children+1]=o end
  local instance={new=function(class)
   local o=object(class);o.Children={}
   if class=='RemoteEvent'then o.OnServerEvent=signal();function o:FireClient(p,...)server.Sent[#server.Sent+1]={Remote=self.Name,Uid=p.UserId,Args=table.pack(...)}end
   elseif class=='TeleportOptions'then function o:SetTeleportData(data)self.Data=copy(data)end;function o:GetTeleportData()return copy(self.Data)end end
   return setmetatable(o,{__newindex=function(t,k,v)rawset(t,k,v);if k=='Parent'and v and v.Children then table.insert(v.Children,t)end end})
  end}
  local teleport={TeleportInitFailed=signal()}
  function teleport:TeleportAsync(place,crew,options)
   local row={Place=place,Crew=table.clone(crew),Data=options:GetTeleportData(),Reserved=options.ReservedServerId,Public=options.ForcePublicServer}
   server.Teleports[#server.Teleports+1]=row;sim.Teleports[#sim.Teleports+1]=row
   if server.Throw>0 then server.Throw-=1;error('injected immediate teleport failure')end
  end
  local http={GenerateGUID=function()sim.Serial+=1;return 'guid-'..sim.Serial end}
  local game={PlaceId=sim.Place,GameId=sim.Universe,PrivateServerId=privateId or '',PrivateServerOwnerId=privateOwner or 0}
  function game:GetService(k)return assert(({Workspace=ws,Players=players,ReplicatedStorage=rs,TeleportService=teleport,HttpService=http,RunService={IsStudio=function()return false end},MemoryStoreService={GetSortedMap=function(_,m)return map(m)end}})[k],k)end
  local cache={};local env={game=game,script={Parent=modules},Instance=instance,Enum={SortDirection={Descending='Descending',Ascending='Ascending'}},task=tasks,os={clock=function()return sim.Now end,time=function()return math.floor(sim.Now)end},warn=function()end,print=function()end}
  env.require=function(m)if cache[m.Name]then return cache[m.Name]end;local out=luau.load(fs.readFile('src/voyage/'..m.Name..'.luau'),{environment=env})();cache[m.Name]=out;return out end
  for _,module in ipairs({'VoyageMenuServer','VoyageLobbyServer','VoyageGameValidator'})do luau.load(fs.readFile('src/voyage/'..module..'.luau'),{environment=env})()end
  server.Config=cache.VoyageConfig;server.Data=cache.VoyageData
  server.Directory=map(server.Config.LobbyDirectoryStoreName);server.Sessions=map(server.Config.VoyageSessionsStoreName)
  function server:add(uid,teleData)
   local p=object('Player');p.UserId=uid;p.DisplayName='Sailor '..uid;p.Parent=players
   function p:GetJoinData()return {SourcePlaceId=sim.Place,TeleportData=copy(teleData)}end
   table.insert(self.Players,p);players.PlayerAdded:Fire(p);sim:advance(0);return p
  end
  function server:remove(p)local i=table.find(self.Players,p);if i then table.remove(self.Players,i)end;p.Parent=nil;players.PlayerRemoving:Fire(p);sim:advance(0)end
  function server:send(remote,p,...)
   local folder=assert(rs:FindFirstChild('VoyageRemotes'));local r=assert(folder:FindFirstChild(remote),remote);r.OnServerEvent:Fire(p,...);sim:advance(0)
  end
  function server:last(remote,p)
   for i=#self.Sent,1,-1 do local row=self.Sent[i];if row.Remote==remote and row.Uid==p.UserId then return table.unpack(row.Args,1,row.Args.n)end end
   return nil
  end
  function server:sentCount(remote,p)local n=0;for _,row in ipairs(self.Sent)do if row.Remote==remote and row.Uid==p.UserId then n+=1 end end;return n end
  function server:failure(p,row,data)
   -- The actual Roblox event constructs a fresh options object.
   local opts=instance.new('TeleportOptions');opts:SetTeleportData(data or row.Data);teleport.TeleportInitFailed:Fire(p,'Failure','fixture delayed failure',row.Place,opts);sim:advance(0)
  end
  function server:summary(p)sim:advance(2.01);self:send('RequestLobbyList',p);local result=self:last('LobbyList',p);sim:advance(.3);return result end
  return server
 end
 return sim
end

-- L1/L9: actual create/list/join/arrive, lost rollback through departure,
-- 12s heartbeats cannot renew a seat; stale exact booking can't consume a
-- replacement seat, and a fresh atomic capacity check agrees with listing.
local sim=fixture();local menu=sim:server('menu');local host=menu:add(11);local guest=menu:add(22);local other=menu:add(33)
menu:send('CreateLobby',host,2,'Public');local create=assert(menu.Teleports[1]);ck(create.Data.bookingId~=nil);eq(create.Data.mode,'MultiplayerLobby')
local lobbyId=create.Data.lobbyId;local pending=menu.Directory:GetAsync(lobbyId);eq(#pending.PendingReservations,1)
local summary=menu:summary(guest)[1];ck(summary and not summary.Joinable and summary.JoinReason=='HostPending');eq(summary.ReservedCount,1);eq(summary.OccupiedCount,1);eq(summary.MemberCount,0);eq(summary.PendingReservations,nil)
local before=#menu.Teleports;menu:send('JoinLobby',guest,lobbyId);eq(#menu.Teleports,before,'no join before host accepted')
local lobby=sim:server('lobby',create.Reserved);menu:remove(host);local captain=lobby:add(11,create.Data);eq(captain:GetAttribute('VoyageMode'),'Lobby');eq(lobby:last('LobbyState',captain).CanInvite,false)
summary=menu:summary(guest)[1];ck(summary.Joinable);eq(summary.OccupiedCount,1);menu:send('JoinLobby',guest,lobbyId);local old=menu.Teleports[#menu.Teleports];ck(old.Data.bookingId~=create.Data.bookingId)
summary=menu:summary(other)[1];ck(not summary.Joinable and summary.JoinReason=='Full');eq(summary.MemberCount,1);eq(summary.ReservedCount,1);eq(summary.OccupiedCount,2)
before=#menu.Teleports;menu:send('JoinLobby',other,lobbyId);eq(#menu.Teleports,before)
menu:remove(guest) -- no rollback/arrival; same directory is heartbeated
sim:advance(300);local live=menu.Directory:GetAsync(lobbyId);eq(live.MemberCount,1);eq(#live.PendingReservations,0);eq(#live.PendingUserIds,0)
local sameGuest=menu:add(22);summary=menu:summary(sameGuest)[1];ck(summary.Joinable);menu:send('JoinLobby',sameGuest,lobbyId);local newer=menu.Teleports[#menu.Teleports];ck(newer.Data.bookingId~=old.Data.bookingId)
local late=lobby:add(22,old.Data);eq(late:GetAttribute('VoyageMode'),nil);eq(late:GetAttribute('VoyageReturnStatus'),'Returning');eq(lobby:last('LobbyState',captain).MemberCount,1);lobby:remove(late)
menu:remove(sameGuest);local acceptedGuest=lobby:add(22,newer.Data);eq(acceptedGuest:GetAttribute('VoyageMode'),'Lobby');eq(lobby:last('LobbyState',captain).MemberCount,2)
-- L4 immediate voluntary failure restores actual roster, not LobbyExited.
local exitCount=lobby:sentCount('LobbyExited',acceptedGuest);lobby.Throw=1;lobby:send('LeaveLobby',acceptedGuest);eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Restored');eq(acceptedGuest:GetAttribute('VoyageMode'),'Lobby');eq(lobby:sentCount('LobbyExited',acceptedGuest),exitCount);eq(lobby:last('LobbyState',acceptedGuest).MemberCount,2)
-- L3 kick removes first; delayed and immediate failures exhaust a bounded
-- return, explicit RetryReturn succeeds without ever granting membership.
lobby.Throw=1;local kicksBefore=#lobby.Teleports;lobby:send('KickPlayer',captain,22);local failedKick=lobby.Teleports[kicksBefore+1];eq(acceptedGuest:GetAttribute('VoyageMode'),nil);eq(lobby:last('LobbyState',captain).MemberCount,1)
sim:advance(2.1);local second=lobby.Teleports[#lobby.Teleports];ck(second.Data.returnAttemptId~=failedKick.Data.returnAttemptId);lobby:failure(acceptedGuest,failedKick);eq(#lobby.Teleports,kicksBefore+2);lobby:failure(acceptedGuest,second)
sim:advance(4.1);local third=lobby.Teleports[#lobby.Teleports];lobby:failure(acceptedGuest,third);eq(#lobby.Teleports,kicksBefore+3);eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Retry')
lobby:send('RetryReturn',acceptedGuest);eq(#lobby.Teleports,kicksBefore+4);eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Returning');ck(lobby.Teleports[#lobby.Teleports].Public==true);eq(acceptedGuest:GetAttribute('VoyageMode'),nil);lobby:remove(acceptedGuest)
-- L9 countdown is visible but never advertises a working Join button.
lobby:send('StartCountdown',captain);eq(lobby:last('LobbyState',captain).State,'Countdown');summary=menu:summary(other)[1];ck(summary and not summary.Joinable and summary.JoinReason=='Countdown');before=#menu.Teleports;menu:send('JoinLobby',other,lobbyId);eq(#menu.Teleports,before)

-- L2 legacy in-flight guest-first: one unexpired host reservation, then
-- atomically promote exactly the first admitted survivor, reject late host.
sim=fixture();menu=sim:server('legacy-menu');local observer=menu:add(33);local cfg=menu.Config;local d=menu.Data;local rec=d.newLobbyRecord({LobbyId='legacy-room',HostUserId=11,HostDisplayName='Absent',ReservedLobbyServerId='legacy-destination',Capacity=3,Visibility='Public',CreatedAt=sim.Now,HostBookingId='host-old'})
rec.PendingReservations=nil;rec.PendingUserIds={11,22};rec.MemberBookings=nil;rec.HostEpoch=nil;menu.Directory:SetAsync(rec.LobbyId,rec,cfg.LobbyDirectoryTTLSeconds,sim.Now)
lobby=sim:server('guest-first','legacy-destination');local first=lobby:add(22,d.lobbyTeleportData(rec.LobbyId));eq(first:GetAttribute('VoyageMode'),'Lobby');eq(lobby:last('LobbyState',first).HostUserId,11)
lobby:send('StartCountdown',first);eq(lobby:last('LobbyState',first).State,'Open');sim:advance(72.1);eq(lobby:last('LobbyState',first).HostUserId,22);eq(menu.Directory:GetAsync(rec.LobbyId).HostUserId,22)
local lateHost=lobby:add(11,d.lobbyTeleportData(rec.LobbyId));eq(lateHost:GetAttribute('VoyageMode'),nil);eq(lobby:last('LobbyState',first).HostUserId,22);lobby:remove(lateHost)
summary=menu:summary(observer)[1];ck(summary.Joinable);menu:send('JoinLobby',observer,rec.LobbyId);local newJoin=menu.Teleports[#menu.Teleports];menu:remove(observer);local nextGuest=lobby:add(33,newJoin.Data);eq(nextGuest:GetAttribute('VoyageMode'),'Lobby');eq(lobby:last('LobbyState',nextGuest).HostUserId,22)
lobby:send('StartCountdown',nextGuest);eq(lobby:last('LobbyState',nextGuest).State,'Open');lobby:send('StartCountdown',first);eq(lobby:last('LobbyState',first).State,'Countdown')

-- L6/L7 real invite-only partial launch in both departure orderings. The
-- original destination remains live through actual GameValidator arrival,
-- source watchdog, old failure packets, and later retries.
for _,departingHost in ipairs({false,true})do
 sim=fixture();menu=sim:server('invite-menu');host=menu:add(11);guest=menu:add(22);menu:send('CreateLobby',host,2,'InviteOnly');ck(menu:last('LobbyState',host).CanInvite)
 sim:advance(.3);menu:send('InvitePlayer',host,22);local inv=assert(menu:last('LobbyInvite',guest));sim:advance(.3);menu:send('RespondInvite',guest,inv.InviteId,true);eq(menu:last('LobbyState',host).MemberCount,2)
 sim:advance(.3);menu:send('StartCountdown',host);sim:advance(5.2);local one=assert(menu.Teleports[1]);eq(#one.Crew,2);local sid=one.Data.sessionId;local frozen=menu.Sessions:GetAsync(sid);ck(equalIds(frozen.ExpectedUserIds,{11,22}));eq(frozen.HostUserId,11)
 local gone=if departingHost then host else guest;local missing=if departingHost then guest else host
 menu:remove(gone);local game=sim:server('actual-game',one.Reserved);local arrived=game:add(gone.UserId,one.Data);eq(arrived:GetAttribute('VoyageMode'),'Game');eq(arrived:GetAttribute('VoyageSessionId'),sid)
 sim:advance(8.1);local stopped=menu:last('LobbyState',missing);ck(stopped.LaunchFailed and stopped.CanRetryLaunch);eq(stopped.State,'Launching');eq(stopped.HostUserId,missing.UserId)
 menu:send('StartCountdown',missing);local two=assert(menu.Teleports[2]);eq(two.Data.sessionId,sid);eq(two.Reserved,one.Reserved);eq(#two.Crew,1);eq(two.Crew[1],missing);ck(two.Data.attemptId~=one.Data.attemptId)
 local saved=menu.Sessions:GetAsync(sid);ck(equalIds(saved.ExpectedUserIds,{11,22}));ck(equalIds(saved.ArrivedUserIds,{gone.UserId}));eq(saved.HostUserId,11)
 menu:failure(missing,one);ck(not menu:last('LobbyState',missing).LaunchFailed);eq(#menu.Teleports,2)
 menu:failure(missing,two);ck(menu:last('LobbyState',missing).LaunchFailed);sim:advance(185);ck(game.Sessions:GetAsync(sid)~=nil,'actual occupied destination stays live beyond initial TTL')
 menu:send('StartCountdown',missing);local three=assert(menu.Teleports[3]);eq(three.Data.sessionId,sid);eq(three.Reserved,one.Reserved)
 menu:failure(missing,two);ck(not menu:last('LobbyState',missing).LaunchFailed)
 menu:failure(missing,three);local closed=menu.Sessions:GetAsync(sid);closed.State='Closed';menu.Sessions:SetAsync(sid,closed,cfg.VoyageSessionTTLSeconds,sim.Now)
 sim:advance(.3);menu:send('StartCountdown',missing);eq(#menu.Teleports,3);local blocked=menu:last('LobbyState',missing);ck(blocked.LaunchFailed and not blocked.CanRetryLaunch)
 sim:advance(.3);menu:send('LeaveLobby',missing);eq(menu:last('LobbyExited',missing).Reason,'left');eq(missing:GetAttribute('VoyageLobbyId'),nil)
end

-- L8 actual rejected GameValidator has no Game admission and independently
-- handles asynchronous failure, exhausted route, explicit retry and stale
-- callback. An accepted or unknown player cannot invoke arbitrary return.
sim=fixture();local badGame=sim:server('bad-game','no-record');local bad=badGame:add(51,{mode='Multiplayer',lobbyId='missing-lobby',sessionId='missing-session',version=1})
eq(bad:GetAttribute('VoyageMode'),nil);eq(bad:GetAttribute('VoyageReturnStatus'),'Returning');local a=badGame.Teleports[1];ck(a.Public==true and a.Data.mode==nil);badGame:failure(bad,a);sim:advance(2.1);local b=badGame.Teleports[2];badGame:failure(bad,a);eq(#badGame.Teleports,2);badGame:failure(bad,b);sim:advance(4.1);local c=badGame.Teleports[3];badGame:failure(bad,c);eq(bad:GetAttribute('VoyageReturnStatus'),'Retry');badGame:send('RetryReturn',bad);eq(#badGame.Teleports,4);eq(bad:GetAttribute('VoyageReturnStatus'),'Returning');eq(bad:GetAttribute('VoyageSessionId'),nil)

-- Exact callback retirement while MemoryStore rollback yields, an accepted
-- booking whose commit acknowledgement yields across heartbeat, and public
-- launch retries following a real partial destination arrival.
local function publicCrew()
 local sim=fixture();local menu=sim:server('public-menu');local h=menu:add(101);local g=menu:add(102)
 menu:send('CreateLobby',h,2,'Public');local create=menu.Teleports[1];menu:remove(h)
 local lobby=sim:server('public-lobby',create.Reserved);local cap=lobby:add(101,create.Data)
 return sim,menu,lobby,cap,g,create.Data.lobbyId
end
sim,menu,lobby,captain,guest,lobbyId=publicCrew()
menu:send('JoinLobby',guest,lobbyId);local firstBooking=menu.Teleports[2]
sim:advance(1.1);menu:send('JoinLobby',guest,lobbyId);eq(#menu.Teleports,2);eq(#menu.Directory:GetAsync(lobbyId).PendingReservations,1)
menu.Directory.DelayNext=2;menu:failure(guest,firstBooking);menu:failure(guest,firstBooking)
sim:advance(1.1);menu:send('JoinLobby',guest,lobbyId);eq(#menu.Teleports,2,'rollback guard remains busy while exact row settles')
sim:advance(1.1);menu:send('JoinLobby',guest,lobbyId);local replacement=menu.Teleports[3];ck(replacement.Data.bookingId~=firstBooking.Data.bookingId)
menu:failure(guest,firstBooking);eq(menu.Directory:GetAsync(lobbyId).PendingReservations[1].BookingId,replacement.Data.bookingId)
menu:remove(guest);lobby.Directory.DelayNext=13
acceptedGuest=lobby:add(102,replacement.Data);eq(acceptedGuest:GetAttribute('VoyageMode'),nil,'commit acknowledgement still in flight')
eq(lobby.Directory:GetAsync(lobbyId).MemberCount,2);lobby:send('StartCountdown',captain);eq(lobby:last('LobbyState',captain).State,'Open')
sim:advance(12.1);eq(lobby.Directory:GetAsync(lobbyId).MemberCount,2,'heartbeat preserves arriving committed seat')
sim:advance(1.1);eq(acceptedGuest:GetAttribute('VoyageMode'),'Lobby');eq(lobby:last('LobbyState',captain).MemberCount,2)
lobby:send('StartCountdown',captain);sim:advance(5.2);local firstLaunch=lobby.Teleports[1];eq(#firstLaunch.Crew,2)
local sharedSid=firstLaunch.Data.sessionId
local actualGame=sim:server('public-actual-game',firstLaunch.Reserved);local wrongGame=sim:server('wrong-dest','other-destination')
local wrongArrival=wrongGame:add(102,firstLaunch.Data);eq(wrongArrival:GetAttribute('VoyageMode'),nil);wrongGame:remove(wrongArrival)
lobby:remove(captain);local gameCaptain=actualGame:add(101,firstLaunch.Data);eq(gameCaptain:GetAttribute('VoyageMode'),'Game')
lobby:failure(acceptedGuest,firstLaunch);sim:advance(1.1);local secondLaunch=lobby.Teleports[2]
eq(secondLaunch.Data.sessionId,sharedSid);eq(secondLaunch.Reserved,firstLaunch.Reserved);eq(#secondLaunch.Crew,1);eq(secondLaunch.Crew[1],acceptedGuest);ck(secondLaunch.Data.attemptId~=firstLaunch.Data.attemptId)
lobby:failure(acceptedGuest,firstLaunch);ck(not lobby:last('LobbyState',acceptedGuest).LaunchFailed)
local different=copy(secondLaunch.Data);different.sessionId='different-session';lobby:failure(acceptedGuest,secondLaunch,different);ck(not lobby:last('LobbyState',acceptedGuest).LaunchFailed)
lobby:failure(acceptedGuest,secondLaunch);sim:advance(2.1);local thirdLaunch=lobby.Teleports[3];eq(thirdLaunch.Reserved,firstLaunch.Reserved);eq(thirdLaunch.Data.sessionId,sharedSid)
lobby:failure(acceptedGuest,thirdLaunch);ck(lobby:last('LobbyState',acceptedGuest).CanRetryLaunch)
sim:advance(185);local retained=actualGame.Sessions:GetAsync(sharedSid);ck(retained~=nil and equalIds(retained.ExpectedUserIds,{101,102})and equalIds(retained.ArrivedUserIds,{101}));eq(retained.HostUserId,101)
lobby:send('StartCountdown',acceptedGuest);local fourthLaunch=lobby.Teleports[4];eq(fourthLaunch.Reserved,firstLaunch.Reserved);eq(fourthLaunch.Data.sessionId,sharedSid)
lobby:failure(acceptedGuest,thirdLaunch);ck(not lobby:last('LobbyState',acceptedGuest).LaunchFailed)
lobby:remove(acceptedGuest);local actualGuest=actualGame:add(102,fourthLaunch.Data);eq(actualGuest:GetAttribute('VoyageSessionId'),sharedSid);ck(equalIds(actualGame.Sessions:GetAsync(sharedSid).ArrivedUserIds,{101,102}))

-- Voluntary return fails while the captain's directory-lock response yields.
-- The departing sailor stays excluded from launch and can explicitly retry
-- the real return. Neither LobbyExited nor false Menu admission is emitted.
sim,menu,lobby,captain,guest,lobbyId=publicCrew();menu:send('JoinLobby',guest,lobbyId);local join=menu.Teleports[2];menu:remove(guest);acceptedGuest=lobby:add(102,join.Data)
lobby.Directory.DelayNext=1;lobby:send('StartCountdown',captain);eq(lobby.Directory:GetAsync(lobbyId).State,'Countdown')
local oldExitCount=lobby:sentCount('LobbyExited',acceptedGuest)
lobby:send('LeaveLobby',acceptedGuest);local returnTrip=lobby.Teleports[1]
eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Returning');lobby:failure(acceptedGuest,returnTrip)
eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Retry');eq(acceptedGuest:GetAttribute('VoyageMode'),nil);eq(lobby:sentCount('LobbyExited',acceptedGuest),oldExitCount)
sim:advance(1.1);eq(lobby:last('LobbyState',captain).State,'Countdown');eq(lobby:last('LobbyState',captain).MemberCount,1)
sim:advance(4.1);local actualLaunch=lobby.Teleports[2];eq(#actualLaunch.Crew,1);eq(actualLaunch.Crew[1],captain)
lobby:send('RetryReturn',acceptedGuest);eq(lobby.Teleports[3].Public,true);lobby:failure(acceptedGuest,returnTrip);eq(acceptedGuest:GetAttribute('VoyageReturnStatus'),'Returning')

-- Silent failure watchdog shares the same bounded per-player retry ledger.
sim=fixture();badGame=sim:server('silent-reject','unknown-game');bad=badGame:add(53,{mode='Multiplayer',lobbyId='none',sessionId='none',version=1})
sim:advance(31);eq(#badGame.Teleports,3);eq(bad:GetAttribute('VoyageReturnStatus'),'Retry')
badGame:send('RetryReturn',bad);eq(#badGame.Teleports,4);eq(bad:GetAttribute('VoyageReturnStatus'),'Returning')
-- Actual L5 local host transfer (before launch) retains usable invitations;
-- reserved lobby explicitly has no such candidate pool or capability.
sim=fixture();menu=sim:server('menu-transfer');host=menu:add(11);guest=menu:add(22);other=menu:add(33)
menu:send('CreateLobby',host,3,'InviteOnly');eq(menu:last('LobbyState',host).CanInvite,true)
sim:advance(.3);menu:send('InvitePlayer',host,22);local transferInvite=menu:last('LobbyInvite',guest)
sim:advance(.3);menu:send('RespondInvite',guest,transferInvite.InviteId,true);menu:remove(host)
eq(menu:last('LobbyState',guest).HostUserId,22);eq(menu:last('LobbyState',guest).CanInvite,true)
sim:advance(.3);menu:send('RequestInviteList',guest);local candidates=menu:last('InvitePlayerList',guest);eq(#candidates,1);eq(candidates[1].UserId,33)
sim:advance(.3);menu:send('InvitePlayer',guest,33);local transferred=menu:last('LobbyInvite',other);eq(transferred.FromUserId,22);menu:send('RespondInvite',other,transferred.InviteId,true);eq(menu:last('LobbyState',guest).MemberCount,2)

-- Two legacy guest commits overlap a missing host. Promotion follows the
-- authoritative accepted order, not which response happened to arrive first.
sim=fixture();menu=sim:server('parallel-legacy-menu');d=menu.Data;cfg=menu.Config
local concurrent=d.newLobbyRecord({LobbyId='parallel',HostUserId=11,HostDisplayName='Absent',ReservedLobbyServerId='parallel-dest',Capacity=3,Visibility='Public',CreatedAt=sim.Now})
concurrent.PendingReservations=nil;concurrent.PendingUserIds={11,22,33};concurrent.MemberBookings=nil
menu.Directory:SetAsync(concurrent.LobbyId,concurrent,cfg.LobbyDirectoryTTLSeconds,sim.Now)
lobby=sim:server('parallel-lobby','parallel-dest');lobby.Directory.DelayNext=1
local earlier=lobby:add(22,d.lobbyTeleportData(concurrent.LobbyId));local later=lobby:add(33,d.lobbyTeleportData(concurrent.LobbyId))
eq(earlier:GetAttribute('VoyageMode'),nil);eq(later:GetAttribute('VoyageMode'),'Lobby')
sim:advance(1.1);eq(earlier:GetAttribute('VoyageMode'),'Lobby');sim:advance(72)
eq(lobby:last('LobbyState',later).HostUserId,22);eq(lobby:last('LobbyState',earlier).HostUserId,22)
lobby:send('RequestInviteList',earlier);eq(#lobby:last('InvitePlayerList',earlier),0);eq(lobby:last('LobbyState',earlier).CanInvite,false)
lobby:send('StartCountdown',later);eq(lobby:last('LobbyState',earlier).State,'Open');lobby:send('StartCountdown',earlier);eq(lobby:last('LobbyState',earlier).State,'Countdown')

-- Security: the authoritative destination chooses the role, not the first
-- player's presentation hints. The exact server-ledger check is mandatory.
sim=fixture();menu=sim:server("authority-menu");host=menu:add(81)
menu:send("RequestSoloVoyage",host)
local booked=assert(menu.Teleports[1])
local public=sim:server("public");local vip=sim:server("vip",booked.Reserved,81)
for _,server in ipairs({public,vip}) do
	local arrival=server:add(81,booked.Data)
	eq(arrival:GetAttribute("VoyageMode"),nil);eq(server.Workspace:GetAttribute("VoyageRuntimeMode"),"Menu")
end
local destination=sim:server("reserved",booked.Reserved)
local rejected=destination:add(82,booked.Data)
eq(rejected:GetAttribute("VoyageMode"),nil);eq(destination.Workspace:GetAttribute("VoyageRuntimeMode"),nil)
local earlyInvalid=destination:add(83,nil);eq(earlyInvalid:GetAttribute("VoyageMode"),nil);eq(destination.Workspace:GetAttribute("VoyageRuntimeMode"),nil)
local admitted=destination:add(81,booked.Data);eq(admitted:GetAttribute("VoyageMode"),"Game");eq(destination.Workspace:GetAttribute("VoyageRuntimeMode"),"Game")
local record=destination.Sessions:GetAsync(booked.Data.sessionId);eq(record.ExpectedUserIds[1],81);eq(#record.ArrivedUserIds,1)
local wrongDestination=sim:server("wrong-reserved","unrelated-id")
local moved=wrongDestination:add(81,booked.Data);eq(moved:GetAttribute("VoyageMode"),nil)
local missing=sim:server("no-session","unknown")
local missingArrival=missing:add(84,menu.Data.soloTeleportData("missing"))
eq(missingArrival:GetAttribute("VoyageMode"),nil);eq(missing.Workspace:GetAttribute("VoyageRuntimeMode"),nil)

-- Mandatory booking write failure cannot start a teleport. A disconnect
-- after the booking committed but before its result returned rolls it back.
sim=fixture();menu=sim:server("failed-booking");host=menu:add(87);menu.Sessions.FailSet=true
menu:send("RequestSoloVoyage",host);sim:advance(2);eq(#menu.Teleports,0)
menu.Sessions.FailSet=false;menu.Sessions.DelaySet=1;sim:advance(.5);menu:send("RequestSoloVoyage",host);eq(#menu.Teleports,0)
menu:remove(host);sim:advance(1.1);eq(#menu.Teleports,0);local residual=next(menu.Sessions.Rows);ck(residual~=nil);eq(menu.Sessions:GetAsync(residual).State,"Closed")

-- Invalid first arrival cannot claim the reserved lobby's role. An accepted
-- host leaving after the first seat write but before its reply closes the
-- orphan directory rather than advertising a nonexistent crew.
sim=fixture();menu=sim:server("host-departure");host=menu:add(91)
menu:send("CreateLobby",host,3,"Public");local launch=assert(menu.Teleports[1])
local reservedLobby=sim:server("first-lobby",launch.Reserved)
local stray=reservedLobby:add(92,nil);eq(stray:GetAttribute("VoyageMode"),nil);eq(reservedLobby.Workspace:GetAttribute("VoyageRuntimeMode"),nil)
reservedLobby.Directory.DelayNext=1
local hostArrival=reservedLobby:add(91,launch.Data);eq(hostArrival:GetAttribute("VoyageMode"),nil)
reservedLobby:remove(hostArrival);sim:advance(1.1)
local closedOrphan=reservedLobby.Directory:GetAsync(launch.Data.lobbyId);eq(closedOrphan.State,"Closed");eq(closedOrphan.MemberCount,0);eq(reservedLobby.Workspace:GetAttribute("VoyageRuntimeMode"),nil)

-- Accepted lobby request spam is bounded before any directory writes.
sim=fixture();menu=sim:server("rate-menu");host=menu:add(99)
menu:send("CreateLobby",host,3,"Public");launch=assert(menu.Teleports[1])
reservedLobby=sim:server("rate-lobby",launch.Reserved);hostArrival=reservedLobby:add(99,launch.Data)
local writesBeforeFlood=reservedLobby.Directory.Writes
for i=1,80 do reservedLobby:send("SetLobbyVisibility",hostArrival,if i%2==1 then "InviteOnly"else "Public")end
ck(reservedLobby.Directory.Writes-writesBeforeFlood<=8,"visibility ingress is bounded")
sim:advance(3);reservedLobby:send("SetLobbyVisibility",hostArrival,"InviteOnly");eq(reservedLobby.Directory:GetAsync(launch.Data.lobbyId).Visibility,"InviteOnly")
print('V12 actual voyage admission/reliability/partial launch/return regression: '..checks..' assertions')

-- Host ownership uses the complete bounded cursor scan, not the browser
-- display cap. Identical sort keys exercise the key tie-break cursor.
local function seedHostedRecords(server,n,targetIndex,uid)
 for i=1,n do
  local id=string.format("lobby-%04d",i)
  local row=server.Data.newLobbyRecord({LobbyId=id,ReservedLobbyServerId="fixture-"..id,HostUserId=if i==targetIndex then uid else 10000+i,Capacity=3,Visibility="Public",CreatedAt=sim.Now})
  server.Directory:SetAsync(id,row,75,sim.Now)
 end
end
sim=fixture();menu=sim:server("pagination");host=menu:add(201)
seedHostedRecords(menu,260,130,201)
menu:send("CreateLobby",host,3,"Public")
eq(#menu.Teleports,0);eq(menu.Directory.RangeCalls,2)
eq(menu.Directory:GetAsync("lobby-0130").HostUserId,201)
-- An old former-host record cannot permanently lock the connection.
local oldOwner=menu.Directory:GetAsync("lobby-0130");oldOwner.HostUserId=303
menu.Directory:SetAsync("lobby-0130",oldOwner,75,sim.Now)
sim:advance(.3);menu:send("CreateLobby",host,3,"Public")
eq(#menu.Teleports,1)
-- A newly confirmed pointer protects against an incomplete transient list.
local otherMenu=sim:server("pointer-reader");local sameHost=otherMenu:add(201)
menu.Directory.HideRange=true
otherMenu:send("CreateLobby",sameHost,3,"Public");eq(#otherMenu.Teleports,0)
menu.Directory.HideRange=false

-- Bounded but incomplete directory scans never assert availability.
sim=fixture();menu=sim:server("scan-cap");host=menu:add(204)
seedHostedRecords(menu,801,801,204)
menu:send("CreateLobby",host,3,"Public");eq(#menu.Teleports,0);eq(menu.Directory.RangeCalls,8)
sim=fixture();menu=sim:server("scan-error");host=menu:add(205)
seedHostedRecords(menu,160,130,205);menu.Directory.FailRangeAt=2
menu:send("CreateLobby",host,3,"Public");eq(#menu.Teleports,0);eq(menu.Directory.RangeCalls,2)

-- New-version concurrent requests for one host, in different source servers.
-- One holds an atomic create fence while its directory read yields.
sim=fixture();menu=sim:server("creator-a");otherMenu=sim:server("creator-b")
host=menu:add(206);sameHost=otherMenu:add(206);menu.Directory.DelayRange=2
menu:send("CreateLobby",host,3,"Public");eq(#menu.Teleports,0)
otherMenu:send("CreateLobby",sameHost,3,"Public");eq(#otherMenu.Teleports,0)
sim:advance(2.1);eq(#menu.Teleports,1);eq(#otherMenu.Teleports,0)
local n=0;for _ in pairs(menu.Directory.Rows)do n+=1 end;eq(n,1)

-- Conservative unknown write outcome: another creator cannot proceed
-- immediately after an ambiguous directory write. Old rows remain intact.
sim=fixture();menu=sim:server("uncertain-a");otherMenu=sim:server("uncertain-b")
host=menu:add(207);sameHost=otherMenu:add(207);menu.Directory.FailSet=true
menu:send("CreateLobby",host,3,"Public");sim:advance(2);eq(#menu.Teleports,0)
menu.Directory.FailSet=false
otherMenu:send("CreateLobby",sameHost,3,"Public");eq(#otherMenu.Teleports,0)
sim:advance(181);otherMenu:send("CreateLobby",sameHost,3,"Public");eq(#otherMenu.Teleports,1)

-- A late confirmed directory write cannot send an already-expired booking.
sim=fixture();menu=sim:server("late-creator");otherMenu=sim:server("new-creator")
host=menu:add(208);sameHost=otherMenu:add(208);menu.Directory.DelaySet=200
menu:send("CreateLobby",host,3,"Public");eq(#menu.Teleports,0)
sim:advance(181);otherMenu:send("CreateLobby",sameHost,3,"Public");eq(#otherMenu.Teleports,1)
sim:advance(20);eq(#menu.Teleports,0)
print("Global hosted lookup / current-version public create fencing: "..checks.." combined assertions")

-- The same authenticated sailor can reclaim an unconsumed reservation
-- after reconnecting to a different source broker, without extending
-- its lifetime or acquiring a rebookSecond seat. Other viewers still see Full.
sim=fixture();menu=sim:server("rebook-source");host=menu:add(301);guest=menu:add(302)
menu:send("CreateLobby",host,2,"Public")
local created=assert(menu.Teleports[1]);lobby=sim:server("rebook-destination",created.Reserved)
captain=lobby:add(301,created.Data);eq(captain:GetAttribute("VoyageMode"),"Lobby")
menu:send("JoinLobby",guest,created.Data.lobbyId)
local rebookFirst=assert(menu.Teleports[2])
local ownOld=assert(menu.Data.findReservation(menu.Directory:GetAsync(created.Data.lobbyId),302,sim.Now))
sim:advance(2)
local retryMenu=sim:server("reconnect-broker");local retryGuest=retryMenu:add(302);local rebookObserver=retryMenu:add(303)
-- Cache is public-by-default: personalization of the same cached list
-- must not mutate an rebookObserver's result nor expose any reservation data.
retryMenu:send("RequestLobbyList",retryGuest)
local ownRow=assert(retryMenu:last("LobbyList",retryGuest)[1]);ck(ownRow.Joinable and ownRow.OccupiedCount==2 and ownRow.ReservedCount==1)
retryMenu:send("RequestLobbyList",rebookObserver)
local otherRow=assert(retryMenu:last("LobbyList",rebookObserver)[1]);eq(otherRow.Joinable,false);eq(otherRow.JoinReason,"Full")
local allowed={LobbyId=true,HostDisplayName=true,MemberCount=true,ReservedCount=true,OccupiedCount=true,Joinable=true,JoinReason=true,Capacity=true,State=true,Visibility=true,CreatedAt=true}
for k in pairs(ownRow)do ck(allowed[k],"own-seat presentation uses existing safe payload allowlist")end
for k in pairs(otherRow)do ck(allowed[k],"another viewer gets only existing safe payload fields")end
sim:advance(.3);retryMenu:send("JoinLobby",rebookObserver,created.Data.lobbyId);eq(#retryMenu.Teleports,0)
retryMenu:send("JoinLobby",retryGuest,created.Data.lobbyId)
local rebookSecond=assert(retryMenu.Teleports[1]);ck(rebookSecond.Data.bookingId~=rebookFirst.Data.bookingId)
local rebooked=retryMenu.Directory:GetAsync(created.Data.lobbyId)
local ownNew=assert(menu.Data.findReservation(rebooked,302,sim.Now))
eq(ownNew.ExpiresAt,ownOld.ExpiresAt);eq(#rebooked.PendingReservations,1);eq(rebooked.MemberCount,1)
-- The previous source fails later; its exact cleanup cannot erase the new booking.
menu:failure(guest,rebookFirst);eq(menu.Data.findReservation(retryMenu.Directory:GetAsync(created.Data.lobbyId),302,sim.Now).BookingId,ownNew.BookingId)
menu:remove(guest)
local lateOld=lobby:add(302,rebookFirst.Data);eq(lateOld:GetAttribute("VoyageMode"),nil);lobby:remove(lateOld)
retryMenu:remove(retryGuest)
local current=lobby:add(302,rebookSecond.Data);eq(current:GetAttribute("VoyageMode"),"Lobby")
local final=retryMenu.Directory:GetAsync(created.Data.lobbyId);eq(final.MemberCount,2);eq(#final.PendingReservations,0);ck(menu.Data.memberBookingMatches(final,302,rebookSecond.Data.bookingId))
local another=sim:server("already-member-broker");retryGuest=another:add(302)
another:send("JoinLobby",retryGuest,created.Data.lobbyId);eq(#another.Teleports,0)
ck(menu.Data.memberBookingMatches(another.Directory:GetAsync(created.Data.lobbyId),302,rebookSecond.Data.bookingId),"committed member never replaced")

-- A retained pending reservation is not a visibility or countdown bypass.
sim=fixture();menu=sim:server("rebook-private");host=menu:add(311);guest=menu:add(312)
menu:send("CreateLobby",host,2,"Public");created=menu.Teleports[1]
lobby=sim:server("private-destination",created.Reserved);captain=lobby:add(311,created.Data)
menu:send("JoinLobby",guest,created.Data.lobbyId);rebookFirst=menu.Teleports[2]
lobby:send("SetLobbyVisibility",captain,"InviteOnly")
retryMenu=sim:server("retry-private");retryGuest=retryMenu:add(312)
retryMenu:send("JoinLobby",retryGuest,created.Data.lobbyId);eq(#retryMenu.Teleports,0)
eq(menu.Data.findReservation(retryMenu.Directory:GetAsync(created.Data.lobbyId),312,sim.Now).BookingId,rebookFirst.Data.bookingId)
lobby:send("SetLobbyVisibility",captain,"Public")
lobby:send("StartCountdown",captain);sim:advance(.3)
retryMenu:send("JoinLobby",retryGuest,created.Data.lobbyId);eq(#retryMenu.Teleports,0)
print("Voyage exact own-pending rebooking and viewer privacy: "..checks.." combined assertions")
-- Existing legacy pending rows have no token. Rotation upgrades them to
-- the same current tokenized format without moving the original deadline.
sim=fixture();menu=sim:server("legacy-rebook");host=menu:add(321);guest=menu:add(322)
menu:send("CreateLobby",host,2,"Public");created=menu.Teleports[1];lobby=sim:server("legacy-rebook-dest",created.Reserved);captain=lobby:add(321,created.Data)
local legacy=menu.Directory:GetAsync(created.Data.lobbyId)
legacy.PendingReservations=nil;legacy.PendingUserIds={322};legacy.CreatedAt=sim.Now-40
menu.Directory:SetAsync(created.Data.lobbyId,legacy,75,legacy.CreatedAt)
local originalDeadline=legacy.CreatedAt+menu.Config.LobbyReservationTTLSeconds
retryMenu=sim:server("legacy-rebook-src");retryGuest=retryMenu:add(322)
retryMenu:send("JoinLobby",retryGuest,created.Data.lobbyId);rebookSecond=assert(retryMenu.Teleports[1])
local upgraded=assert(menu.Data.findReservation(menu.Directory:GetAsync(created.Data.lobbyId),322,sim.Now))
eq(upgraded.ExpiresAt,originalDeadline);eq(upgraded.BookingId,rebookSecond.Data.bookingId)
lateOld=lobby:add(322,menu.Data.lobbyTeleportData(created.Data.lobbyId));eq(lateOld:GetAttribute("VoyageMode"),nil);lobby:remove(lateOld)
retryMenu:remove(retryGuest);current=lobby:add(322,rebookSecond.Data);eq(current:GetAttribute("VoyageMode"),"Lobby")

-- Owner-specific cached display is never renewed beyond the real seat expiry.
sim=fixture();menu=sim:server("short-cache-rebook");host=menu:add(331);guest=menu:add(332)
menu:send("CreateLobby",host,2,"Public");created=menu.Teleports[1];lobby=sim:server("short-cache-dest",created.Reserved);captain=lobby:add(331,created.Data)
menu:send("JoinLobby",guest,created.Data.lobbyId)
local short=menu.Directory:GetAsync(created.Data.lobbyId)
short.PendingReservations[1].ExpiresAt=sim.Now+.5
menu.Directory:SetAsync(created.Data.lobbyId,short,75,short.CreatedAt)
retryMenu=sim:server("short-cache-view");retryGuest=retryMenu:add(332)
retryMenu:send("RequestLobbyList",retryGuest)
ck(retryMenu:last("LobbyList",retryGuest)[1].Joinable==true)
sim:advance(.7);retryMenu:send("RequestLobbyList",retryGuest)
eq(retryMenu:last("LobbyList",retryGuest)[1].Joinable,false)
print("Legacy seat expiry and owner-only cache expiry: "..checks.." combined assertions")

-- Exact reason allowlists still accept every historical value and reject
-- nonmembers, including non-string transport data; static unions now agree.
for _,reason in ipairs({"joined","declined","expired","full","unavailable"})do
 eq(menu.Data.buildInviteResult({Reason=reason}).Reason,reason)
end
for _,reason in ipairs({"left","kicked","closed"})do eq(menu.Data.buildLobbyExited(reason).Reason,reason)end
eq(menu.Data.buildInviteResult({Reason="not-a-reason"}).Reason,"unavailable")
eq(menu.Data.buildInviteResult({Reason=25}).Reason,"unavailable")
eq(menu.Data.buildLobbyExited("not-a-reason").Reason,"left")
eq(menu.Data.buildLobbyExited({}).Reason,"left")
print("Exact historical transport reason allowlists: "..checks.." combined assertions")

-- A directory badRecord whose exact target identity cannot be accepted by
-- the current destination must never reserve a seat or initiate transfer.
for _,kind in ipairs({"WrongPlace","MissingLobbyId","WrongKey","MissingDestination"})do
 sim=fixture();menu=sim:server("broken-directory-"..kind);host=menu:add(401);guest=menu:add(402)
 menu:send("CreateLobby",host,3,"Public")
 local original=assert(menu.Teleports[1])
 lobby=sim:server("broken-directory-destination-"..kind,original.Reserved)
 captain=lobby:add(401,original.Data);eq(captain:GetAttribute("VoyageMode"),"Lobby")
 local badRecord=menu.Directory:GetAsync(original.Data.lobbyId)
 if kind=="WrongPlace"then badRecord.PlaceId=sim.Place+1
 elseif kind=="MissingLobbyId"then badRecord.LobbyId=nil
 elseif kind=="WrongKey"then badRecord.LobbyId="different-key"
 else badRecord.ReservedLobbyServerId=""end
 menu.Directory:SetAsync(original.Data.lobbyId,badRecord,75,badRecord.CreatedAt)
 sim:advance(.3);menu:send("RequestLobbyList",guest)
 local rows=menu:last("LobbyList",guest)
 eq(#rows,0,"malformed target not advertised "..kind)
 local writes=menu.Directory.Writes
 sim:advance(.3);menu:send("JoinLobby",guest,original.Data.lobbyId)
 eq(#menu.Teleports,1,"malformed target cannot initiate transfer "..kind)
 eq(menu.Directory.Writes,writes,"malformed target cannot write booking "..kind)
end
print("Exact malformed directory identities denied before listing or booking: "..checks.." combined assertions")
