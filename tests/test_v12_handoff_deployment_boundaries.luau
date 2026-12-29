-- Source-only checks: neither live Roblox data nor a Studio bridge is used.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local Legacy=require("../src/aquarium/LegacyMigration")

local function archive(value, fishing)
	local profileReads,fishReads=0,0
	-- Only read methods exist. Any accidental write must fail the test.
	local profileStore={GetAsync=function(_,key)
		assert(key=="User_42")
		profileReads+=1
		if not fishing then return {Data=value} end
		return nil
	end}
	local fishingStore={GetAsync=function(_,key)
		assert(key=="Player_42")
		fishReads+=1
		if fishing then return value end
		return nil
	end}
	local ok,result=Legacy.new(profileStore,fishingStore,function()return 100 end)(42)
	assert(profileReads==1 and fishReads==1)
	return ok,result
end
local key=string.rep("x",300000)
for _,fishing in ipairs({false,true}) do
	local ok,record=archive({[key]=true},fishing)
	assert(ok and (if fishing then record.LegacyFishing else record.LegacyProfile)[key]==true)
	local tooBig,reason=archive({[key.."x"]=42},fishing)
	assert(not tooBig and reason=="LegacyArchiveUnsafe")
	local nested,nestedReason=archive({x={[key]=false}},fishing)
	assert(not nested and nestedReason=="LegacyArchiveUnsafe")
	local mixed,mixedReason=archive({[key]="x"},fishing)
	assert(not mixed and mixedReason=="LegacyArchiveUnsafe")
end

for _,file in ipairs({"src/submarine/SubmarineBootstrap.server.luau","src/submarine/SubmarineClient.client.luau"}) do
	local source=fs.readFile(file)
	for _,ids in ipairs({{0,123},{123,0}}) do
		local requests={}
		local environment={game={PlaceId=ids[1],GameId=ids[2],GetService=function(_,which)
			table.insert(requests,which)
			assert(which=="Workspace","invalid identity touched "..which)
			return {GetAttribute=function()return "SubmarineV12" end}
		end}}
		luau.load(source,{environment=environment})()
		assert(#requests==1 and requests[1]=="Workspace",file)
	end
	-- An unconditional early return must not satisfy the negative matrix:
	-- here the valid guard must let both deployed scripts reach the same
	-- first post-guard service. Stop the harness before anything is started.
	for _,ids in ipairs({{0,0},{123,456}}) do
		local environment={game={PlaceId=ids[1],GameId=ids[2],GetService=function(_,which)
			if which=="Players" then error("expected post-guard service") end
			assert(which=="Workspace")
			return {GetAttribute=function()return "SubmarineV12" end}
		end}}
		local ok,reason=pcall(luau.load(source,{environment=environment}))
		assert(not ok and string.find(tostring(reason),"expected post-guard service",1,true),file)
	end
end
print("PASS migration text cap on keys and values; both submarine entries reject mixed private identity before side effects")
