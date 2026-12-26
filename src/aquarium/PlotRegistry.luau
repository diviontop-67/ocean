--!strict
-- Server-owned ephemeral shared-island slots; never persisted as ownership.
local R = {}
R.__index = R
local function validUid(uid: any): boolean return type(uid)=='number' and uid>0 and uid==math.floor(uid) and uid<9007199254740992 end
local function dto(s: any): any return { UserId=s.UserId, PlotId=s.PlotId, Generation=s.Generation, Ready=s.Ready } end
function R.new(cap: number?)
	cap=cap or 6
	assert(type(cap)=='number' and cap==math.floor(cap) and cap>=1 and cap<=10,'Invalid capacity')
	local self=setmetatable({Slots={},ByUser={},Capacity=cap},R)
	for i=1,cap do self.Slots[i]={PlotId=string.format('Plot%02d',i),Generation=0,Ready=false} end
	return self
end
function R:Reserve(uid: number): (boolean,any)
	if not validUid(uid) then return false,'InvalidUser' end
	local prior=self.ByUser[uid]
	if prior then return false,if prior.Ready then 'AlreadyAdmitted' else 'AdmissionPending' end
	for _,s in ipairs(self.Slots) do
		if not s.UserId then s.Generation+=1; s.UserId=uid; s.Ready=false; self.ByUser[uid]=s; return true,dto(s) end
	end
	return false,'IslandFull'
end
function R:Activate(uid: number,generation: number): (boolean,any)
	local s=self.ByUser[uid]; if not s or s.Generation~=generation then return false,'StalePlot' end
	s.Ready=true; return true,dto(s)
end
function R:GetAdmission(uid: number): any
	local s=self.ByUser[uid]; return if s and s.Ready then dto(s) else nil
end
function R:Owns(uid: number,plotId: string,generation: number): boolean
	local s=self.ByUser[uid]; return s~=nil and s.Ready and s.Generation==generation and s.PlotId==plotId
end
function R:Release(uid: number,generation: number): boolean
	local s=self.ByUser[uid]; if not s or s.Generation~=generation then return false end
	self.ByUser[uid]=nil; s.UserId=nil; s.Ready=false; s.Generation+=1; return true
end
function R:GetPlot(plotId: string): any
	for _,s in ipairs(self.Slots) do if s.PlotId==plotId then return dto(s) end end
	return nil
end
function R:List(): {any}
	local rows={}; for _,s in ipairs(self.Slots) do table.insert(rows,dto(s)) end; return rows
end
return R
