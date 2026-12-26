--!strict
-- Pure per-owner normalized command lease. Trusted admission/phase is
-- evaluated by the server before calling accept; no client UID or pose.
local P={}
local MOD=4294967296
local HALF=2147483648
local AXES=table.freeze({"Surge","Strafe","Heave","Yaw","Pitch","Roll","Brake"})
local ALLOWED:{[string]:boolean}={Generation=true,InputEpoch=true,Sequence=true}
for _,k in ipairs(AXES) do ALLOWED[k]=true end
P.Axes=AXES
local function finite(n:any):boolean return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function uint(n:any):boolean return finite(n) and n>=0 and n<MOD and n==math.floor(n) end
function P.neutral(): {[string]:number}
	return {Surge=0,Strafe=0,Heave=0,Yaw=0,Pitch=0,Roll=0,Brake=0}
end
function P.sanitize(raw:any): ({[string]:number}?,string?)
	if type(raw)~="table" then return nil,"Malformed" end
	for k in pairs(raw) do if type(k)~="string" or not ALLOWED[k] then return nil,"UnexpectedField" end end
	if not uint(raw.Generation) or not uint(raw.InputEpoch) or not uint(raw.Sequence) then return nil,"MalformedIdentity" end
	local clean=P.neutral()
	for _,k in ipairs(AXES) do
		local v=raw[k]
		if v~=nil and not finite(v) then return nil,"MalformedAxis" end
		clean[k]=math.clamp(v or 0,if k=="Brake" then 0 else -1,1)
	end
	return clean,nil
end
export type Lease={
	Generation:number, Epoch:number, Sequence:number?, ReceivedAt:number?,
	WindowAt:number, WindowCount:number, ReleaseWindowAt:number, ReleaseCount:number, Input:{[string]:number},
	MaxRate:number, Seconds:number,
}
function P.new(generation:number,now:number,maxRate:number?,seconds:number?):Lease
	return {Generation=generation,Epoch=1,Sequence=nil,ReceivedAt=nil,
		WindowAt=now,WindowCount=0,ReleaseWindowAt=now,ReleaseCount=0,Input=P.neutral(),MaxRate=maxRate or 35,Seconds=seconds or .35}
end
function P.reset(lease:Lease,now:number):number
	lease.Epoch=(lease.Epoch+1)%MOD
	lease.Sequence=nil;lease.ReceivedAt=nil;lease.Input=P.neutral()
	-- Don't refresh the rate window on every explicit release; a malicious
	-- rapid release cannot bypass the same owner receive budget.
	if now-lease.WindowAt>=1 then lease.WindowAt=now;lease.WindowCount=0 end
	return lease.Epoch
end
function P.accept(lease:Lease,raw:any,validContext:boolean,now:number):(boolean,string)
	if not validContext then return false,"InvalidOwnerOrPhase" end
	if not finite(now) or now<lease.WindowAt then return false,"InvalidClock" end
	-- Receiver counts attempts before parsing; malformed floods don't get
	-- free validation or renew the command expiry.
	if now-lease.WindowAt>=1 then lease.WindowAt=now;lease.WindowCount=0 end
	if lease.WindowCount>=lease.MaxRate then return false,"RateLimited" end
	lease.WindowCount+=1
	local clean,reason=P.sanitize(raw)
	if clean==nil then return false,reason or "Malformed" end
	if raw.Generation~=lease.Generation or raw.InputEpoch~=lease.Epoch then return false,"StaleIdentity" end
	if lease.Sequence~=nil then local delta=(raw.Sequence-lease.Sequence)%MOD
		if delta<=0 or delta>=HALF then return false,"StaleSequence" end
	end
	lease.Sequence=raw.Sequence;lease.ReceivedAt=now;lease.Input=clean
	return true,"Accepted"
end
function P.release(lease:Lease,generation:any,epoch:any,validContext:boolean,now:number):(boolean,string)
	if not validContext then return false,"InvalidOwnerOrPhase" end
	if not finite(now) or now<lease.ReleaseWindowAt then return false,"InvalidClock" end
	-- Independent small reliable-release budget: a malformed/stale flood
	-- cannot publish endless epoch bumps, but a valid neutral command is
	-- still available when the ordinary unreliable input budget is full.
	if now-lease.ReleaseWindowAt>=1 then lease.ReleaseWindowAt=now;lease.ReleaseCount=0 end
	if lease.ReleaseCount>=4 then return false,"RateLimited" end
	lease.ReleaseCount+=1
	if not uint(generation) or not uint(epoch) or generation~=lease.Generation or epoch~=lease.Epoch then return false,"StaleIdentity" end
	P.reset(lease,now);return true,"Released"
end
function P.tick(lease:Lease,now:number):boolean
	if lease.ReceivedAt~=nil and now-lease.ReceivedAt>lease.Seconds then P.reset(lease,now);return true end
	return false
end
return table.freeze(P)
