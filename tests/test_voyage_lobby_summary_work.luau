-- Public browser sanitization must normalize each accepted record once.
-- This is a deterministic source operation budget, not a Roblox FPS metric.
local D=require("../src/voyage/VoyageData")
local C=require("../src/voyage/VoyageConfig")
D.configure(C)

local now=100
local function record(id: string): any
 return {LobbyId=id,HostDisplayName="Host",MemberUserIds={1,2,3,4,2,0,-7,"3"},MemberCount=99,
  HostUserId=1,Capacity=6,State=C.States.Open,Visibility=C.Visibilities.Public,
  CreatedAt=50,LastHeartbeat=now,Expiry=175,ReservedLobbyServerId="not-public",
  ReservedGameServerId="also-private",InviteCode="secret",PendingUserIds={6}}
end
local function viewed(r: any,count: number,reserved: number,occupied: number,yes: boolean,why: string?)
 local s=D.sanitizePublicLobbySummary(r,now,75)
 assert(s and s.MemberCount==count and s.ReservedCount==reserved and s.OccupiedCount==occupied,tostring(r.LobbyId))
 assert(s.Joinable==yes and s.JoinReason==why,tostring(r.LobbyId))
 assert(s.LobbyId==r.LobbyId and s.HostDisplayName=="Host" and s.Capacity==r.Capacity)
 -- Only the existing public wire allowlist; nil JoinReason is omitted.
 local allowed={LobbyId=true,HostDisplayName=true,MemberCount=true,ReservedCount=true,
  OccupiedCount=true,Joinable=true,JoinReason=true,Capacity=true,State=true,Visibility=true,CreatedAt=true}
 for k in pairs(s)do assert(allowed[k],"unexpected public field "..k)end
 return s
end
local r=record("legacy-a")
viewed(r,4,1,5,true,nil)
assert(#r.MemberUserIds==8 and r.MemberUserIds[5]==2 and #r.PendingUserIds==1)
local legacy=D.activeReservations(r,now)
assert(#legacy==1 and legacy[1].UserId==6 and legacy[1].ExpiresAt==110 and legacy[1].Legacy==true)
r.CreatedAt=20
viewed(r,4,0,4,true,nil) -- unchanged grace anchoring

r=record("reservations")
r.PendingReservations={
 {UserId=2,BookingId="already-member",ExpiresAt=now+5},
 {UserId=9,BookingId="expired",ExpiresAt=now},
 {UserId=8,BookingId="too-far",ExpiresAt=now+C.LobbyReservationTTLSeconds+6},
 {UserId=7,BookingId="?",ExpiresAt=now+5},
 {UserId=5,BookingId="one",ExpiresAt=now+5},
 {UserId=5,BookingId="duplicate",ExpiresAt=now+10},
 {UserId=6,BookingId=nil,Legacy=true,ExpiresAt=now+10},
 {UserId=9,BookingId="over-capacity",ExpiresAt=now+5},
}
viewed(r,4,2,6,false,"Full")
local y,why,reserved,occupied=D.joinAvailability(r,now)
assert(not y and why=="Full" and reserved==2 and occupied==6)
local bookings=D.activeReservations(r,now)
assert(#bookings==2 and bookings[1].BookingId=="one" and bookings[2].Legacy==true)
assert(#r.PendingReservations==8 and r.PendingUserIds[1]==6)
r.State=C.States.Countdown
viewed(r,4,2,6,false,"Countdown")
r.State=C.States.Open;r.HostUserId=9
viewed(r,4,2,6,false,"HostPending")

r=record("numeric-legacy")
r.MemberUserIds=nil;r.MemberCount=100
viewed(r,6,1,6,false,"HostPending") -- count display fallback is not admission
r.PendingReservations={}
viewed(r,6,0,6,false,"HostPending") -- explicit reservation table beats legacy array

local function hidden(key: string,value: any)
 local candidate=record("hidden-row");candidate[key]=value
 assert(D.sanitizePublicLobbySummary(candidate,now,75)==nil,key)
end
hidden("LobbyId","not valid!");hidden("Visibility",C.Visibilities.InviteOnly)
hidden("State",C.States.Closed);hidden("State",C.States.Launching)
hidden("Expiry",now-1);hidden("LastHeartbeat",now-76);hidden("Capacity",7)
hidden("Capacity",1.25);hidden("Capacity","6")
assert(D.sanitizePublicLobbySummary(nil,now,75)==nil)
assert(D.sanitizePublicLobbySummary(false,now,75)==nil)

-- Identical CreatedAt ties sort by LobbyId; both raw records and valid
-- GetRangeAsync wrappers accepted; preserve browser 50-result cap.
local entries: { any }={}
for i=54,1,-1 do
 local row=record(string.format("lobby-%02d",i))
 if i%2==0 then entries[#entries+1]={value=row} else entries[#entries+1]=row end
end
local newest=record("newest");newest.CreatedAt=now;entries[#entries+1]={value=newest}
local private=record("private");private.Visibility=C.Visibilities.InviteOnly;entries[#entries+1]=private
entries[#entries+1]=false
local ordered=D.sanitizeLobbyList(entries,now,75)
assert(#ordered==50 and ordered[1].LobbyId=="newest")
for i=2,50 do assert(ordered[i].LobbyId==string.format("lobby-%02d",i-1))end

local batch: { any }={}
for i=1,50 do batch[i]={value=record("batch-"..i)}end
local original=D.memberIds
local calls=0
D.memberIds=function(row)calls+=1;return original(row)end
local summaries=D.sanitizeLobbyList(batch,now,75)
D.memberIds=original
assert(#summaries==50 and calls==50,"expected 50 actual normalizations, got "..calls)
print("PASS exact browser parity and 50 public rows / 50 member-list normalizations")
