-- Exact independent SAT reference (original real convex GLB), not mocked native physics.
local rb=require('@lune/roblox')
local fs=require('@lune/fs')
local serde=require('@lune/serde')
local V=rb.Vector3
local C=require('../src/overhaul_world/TerrainConvexRules')
local Index=require('../src/overhaul_world/TerrainGeometryIndex')
local fixture=serde.decode('json',fs.readFile('tests/fixtures/terrain_reference_cases.json'))
assert(fixture.ProxySHA256==Index.ProxySHA256 and #fixture.Cases>9000)
local g=C.new();local count=0;local ambiguous=0;local fail=0;local statsBefore=g:StatsSnapshot()
assert(statsBefore.DecodedBytes==0 and statsBefore.DecodedComponents==0)
for i,row in ipairs(fixture.Cases)do
 local a,b,h=V.new(row[1],row[2],row[3]),V.new(row[4],row[5],row[6]),V.new(row[7],row[8],row[9])
 local hit,fid,component,why=g:IntersectsSweep(a,b,h)
 assert(type(hit)=='boolean',string.format('Invalid geometry query %d %s',i,tostring(fid)))
 if row[10]==1 then if not hit then fail+=1;print('MISSED exact actual convex reference',i,a,b,h)end
 elseif row[10]==0 then if hit then fail+=1;print('FALSE WALL outside independent expanded reference',i,fid,component,why,a,b,h)end
 else ambiguous+=1 end
 count+=1
end
local s=g:StatsSnapshot();print('Terrain independent exact SAT cases',count,'margin cases',ambiguous,'failures',fail,'queries',s.Queries,'cell visits',s.Cells,'formation visits',s.FormationTests,'component candidates',s.ComponentTests,'support calls',s.SupportCalls,'indeterminate',s.Indeterminate,'decoded bytes',s.DecodedBytes,'components',s.DecodedComponents)
assert(fail==0,'Actual convex source query parity failure')
assert(s.DecodedBytes<=Index.VertexCount*6 and s.DecodedComponents<=Index.ComponentCount and s.Cells<count*80,'Bounded broadphase and lazy data')
assert(g:IntersectsBox(V.new(0,-10,0),V.zero)==false,'No added land/interior geometry beyond authored formations')
assert(g:IntersectsBox(V.new(1500,0,1500),V.zero)==false,'No phantom exterior terrain solid')
assert(g:IntersectsBox(V.zero,V.new(-.1,0,0))==nil,'Invalid shape rejects')
assert(g:IntersectsBox(V.zero,V.new(129,0,0))==nil,'Oversized query rejects')
assert(g:IntersectsSweep(V.zero,V.new(5000,0,0),V.zero)==nil,'Invalid path rejects')
g:Destroy();assert(next(g.Pages)==nil and next(g.Decoded)==nil,'Explicit cleanup')
print('PASS true staged source convex geometry, bounded index and continuous sweep')
