--!nonstrict
-- Read-only legacy account migration. Exact names/keys from the previous
-- PlayerDataService and FishingService. No UpdateAsync/SetAsync on either.
local M={}
M.ProfileStoreName='TempestTide_Player_v1'
M.FishingStoreName='TempestTideFishing_v1'
local function cloneLegacy(value)
	local budget=20000; local bytes=0; local seen={}
	local function chargeText(v)
		bytes+=#v
		if bytes>300000 then error('Legacy text exceeds safe archival budget') end
	end
	local function walk(v,depth)
		budget-=1; if budget<0 or depth>32 then error('Legacy record exceeds safe archival budget') end
		local t=type(v)
		if t=='string' then chargeText(v); return v
		elseif t=='number' then if v~=v or math.abs(v)==math.huge then error('Nonfinite legacy field') end; return v
		elseif t=='boolean' then return v
		elseif t=='table' then
			if seen[v] then error('Cyclic legacy field') end; seen[v]=true
			local out={};local numeric=0;local high=0;local strings=0
			for k,w in pairs(v) do
				if type(k)=='string'then chargeText(k);strings+=1
				elseif type(k)=='number'then
					-- A JSON array needs dense, positive integer positions. Reject
					-- malformed/mixed keys rather than risk sparse allocation or
					-- an irreversible reinterpretation of previous entitlements.
					if k~=k or k<1 or k>20000 or k%1~=0 then error('Unsafe legacy array key')end
					numeric+=1;high=math.max(high,k);chargeText(tostring(k))
				else error('Unsupported legacy key')end
				out[k]=walk(w,depth+1)
			end
			if numeric>0 and (strings>0 or high~=numeric)then error('Mixed or sparse legacy array')end
			seen[v]=nil; return out
		end
		error('Unsupported legacy field')
	end
	return walk(value,0)
end
function M.new(profileReadStore,fishingReadStore,clock,readOptions)
	assert(profileReadStore and fishingReadStore and type(clock)=='function','Read-only legacy readers required')
	return function(uid)
		local profileOK,raw=pcall(function() return profileReadStore:GetAsync('User_'..uid,readOptions) end)
		local fishOK,fish=pcall(function() return fishingReadStore:GetAsync('Player_'..uid,readOptions) end)
		if not profileOK or not fishOK then return false,'LegacyReadUnavailable' end
		if raw~=nil and (type(raw)~='table' or type(raw.Data)~='table') then return false,'LegacyMalformedProfile' end
		if fish~=nil and type(fish)~='table' then return false,'LegacyMalformedFishing' end
		local ok,archive=pcall(function()
			local profile=raw and cloneLegacy(raw.Data) or nil
			local fishing=fish and cloneLegacy(fish) or nil
			-- Preserve actual previous account+inventory fully, including
			-- cosmetic entitlements; old economy is never converted to new Coins.
			local settings={}
			local old=profile and profile.Settings
			if type(old)=='table' then
				for _,key in ipairs({'MusicVolume','SfxVolume','AmbienceVolume','CameraSensitivity'}) do local v=old[key]; if type(v)=='number' and v>=0 and v<=1 then settings[key]=v end end
				for _,key in ipairs({'ReducedMotion','Subtitles'}) do if type(old[key])=='boolean' then settings[key]=old[key] end end
				if old.Graphics=='Auto' or old.Graphics=='Low' or old.Graphics=='Medium' or old.Graphics=='High' then settings.Graphics=old.Graphics end
			end
			return {Version=1,Status='Complete',MigratedAt=clock(),LegacyProfileFound=profile~=nil,LegacyFishingFound=fishing~=nil,ProfileStore=M.ProfileStoreName,FishingStore=M.FishingStoreName,LegacyProfile=profile,LegacyFishing=fishing,CompatibleSettings=settings}
		end)
		if not ok then return false,'LegacyArchiveUnsafe' end
		return true,archive
	end
end
return M
