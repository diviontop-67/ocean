--!strict
-- Read-only presentation for the optional owner aquarium lift floor stream.
-- The authenticated lift controller decides whether loading is genuinely needed;
-- this module never measures ETA, starts work, changes travel, or grants access.
local R={}
export type Session={Token:number?,Floor:string?,Visible:boolean,Closed:boolean}
export type Rect={X:number,Y:number,W:number,H:number}
local MAX_TOKEN=9007199254740991
local FLOORS:{[string]:string}={F01="1",F02="2",F03="3",F04="4",F05="5"}
local function finite(v:any):boolean
 return type(v)=="number" and v==v and v~=math.huge and v~=-math.huge
end
local function tokenValid(v:any):boolean
 return finite(v) and v>=1 and v<=MAX_TOKEN and v==math.floor(v)
end
function R.new():Session
 return {Token=nil,Floor=nil,Visible=false,Closed=false}
end
-- Exact callback accepts an authoritative monotonic session token. False is
-- hide-only while the authenticated lift session is active: readiness may
-- legitimately be revoked before safe physical open. Explicit retire closes
-- terminal/cancelled tokens. The verified controller owns message ordering.
-- Stale, malformed, or wrong-floor messages cannot mutate current state.
function R.apply(s:Session,visible:any,token:any,destFloor:any):(boolean,boolean,string?)
 if type(visible)~="boolean" or not tokenValid(token) or type(destFloor)~="string" or FLOORS[destFloor]==nil then
  return false,false,"InvalidPresentation"
 end
 local prior=s.Token
 if prior~=nil and token<prior then return false,false,"StaleToken" end
 local nextTrip=prior==nil or token>prior
 if not nextTrip and s.Floor~=destFloor then return false,false,"MismatchedFloor" end
 if not nextTrip and s.Closed and visible then return false,false,"ClosedToken" end
 local changed=s.Visible~=visible or (visible and nextTrip)
 if nextTrip then
  s.Token=token
  s.Floor=destFloor
  s.Closed=false
 end
 s.Visible=visible
 return true,changed,nil
end
-- Cancel/disconnect can explicitly retire even a session that never displayed.
-- The owner controller may call this instead of the visible=false transition.
function R.retire(s:Session,token:any):(boolean,boolean)
 if not tokenValid(token) or token~=s.Token then return false,false end
 local changed=s.Visible
 s.Visible=false
 s.Closed=true
 return true,changed
end
function R.floorNumber(floor:any):string?
 if type(floor)~="string" then return nil end
 return FLOORS[floor]
end
function R.textExtra(value:any):number
 if not finite(value) then return 0 end
 return math.clamp(math.floor(value),0,12)
end
local function rect(v:any):Rect?
 if type(v)~="table" or not finite(v.X) or not finite(v.Y) or not finite(v.W) or not finite(v.H)
 or v.W<=0 or v.H<=0 or v.W>100000 or v.H>100000 or math.abs(v.X)>100000 or math.abs(v.Y)>100000 then
  return nil
 end
 return {X=v.X,Y=v.Y,W=v.W,H=v.H}
end
local function overlaps(a:Rect,b:Rect):boolean
 -- The padding is a visual separation, not a new interaction constraint.
 return a.X<b.X+b.W+6 and a.X+a.W>b.X-6 and a.Y<b.Y+b.H+6 and a.Y+a.H>b.Y-6
end
export type Layout={Rect:Rect,Compact:boolean,TitleSize:number,SubSize:number,TextExtra:number}
-- Prefer low-center in the lift with an unblocked compact presentation, then
-- upper/central alternatives. All candidates stay within the supplied safe
-- area. A visibly blocked layout is withheld, not forced across controls.
function R.layout(safeValue:any,blockedValues:any,extraValue:any):Layout?
 local safe=rect(safeValue)
 if safe==nil then return nil end
 local extra=R.textExtra(extraValue)
 local w=math.min(320,math.floor(safe.W-16))
 if w<154+extra*4 then return nil end
 local compact=extra>=8 or w<244+extra*6
 local h=if compact then 54+extra*2 else 68+extra*2
 if safe.H<h+16 then return nil end
 local minY=math.ceil(safe.Y+8)
 local maxY=math.floor(safe.Y+safe.H-h-8)
 if maxY<minY then return nil end
 local blocked:{Rect}={}
 if type(blockedValues)=="table" then
  for i,v in ipairs(blockedValues) do
   if i>64 then return nil end
   local b=rect(v)
   if b==nil then return nil end
   table.insert(blocked,b)
  end
 elseif blockedValues~=nil then
  return nil
 end
 local x=math.floor(safe.X+(safe.W-w)/2)
 local ys={math.floor(safe.Y+safe.H*.74-h/2),math.floor(safe.Y+8),math.floor(safe.Y+(safe.H-h)/2),math.floor(safe.Y+safe.H-h-8)}
 for _,y in ipairs(ys) do
  y=math.clamp(y,minY,maxY)
  local candidate={X=x,Y=y,W=w,H=h}
  local clear=true
  for _,b in ipairs(blocked) do
   if overlaps(candidate,b) then clear=false;break end
  end
  if clear then
   return {Rect=candidate,Compact=compact,TitleSize=(if compact then 16 else 18)+extra,SubSize=14+extra,TextExtra=extra}
  end
 end
 return nil
end
return R
