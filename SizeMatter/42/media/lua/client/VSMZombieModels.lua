local C=require 'VSMControls'
local Performance=require 'VSMZombiePerformance'
-- The Java visual lookup reads this table. It never changes world settings.
VSMZombieModelState={enabled=false,tomb=false}
local state=VSMZombieModelState
local seen=setmetatable({}, {__mode='k'})
local initialized=false
local generation=0
local budget=1
local nextRefresh=0
local function initialize()
 local mods=getActivatedMods()
 state.enabled=Performance.enabled() and mods and (mods:contains('TombBody') or mods:contains('\\TombBody')) or false
 state.tomb=C.options().ZombieTombBodies==true
 state.failed=nil;state.readyMale=nil;state.readyFemale=nil
 nextRefresh=0
 initialized=true;generation=generation+1
 seen=setmetatable({}, {__mode='k'})
end
Events.OnGameStart.Add(function()
 if not isClient() and not isServer() then C.load() end
 initialize()
end)
Events.OnTick.Add(function() budget=1 end)
Events.OnZombieUpdate.Add(function(zombie)
 if isServer() or not zombie then return end
 if not initialized then initialize() end
 local tomb=C.options().ZombieTombBodies==true
 if tomb~=state.tomb then
  state.tomb=tomb;state.failed=nil;generation=generation+1
 end
 if not state.enabled or state.failed or zombie:isDead() or zombie:isSkeleton() or budget<=0 then return end
 local row=seen[zombie]
 if row and row.generation==generation and row.done then return end
 local now=getTimestampMs()
 if now<nextRefresh then return end
 local ready=state.tomb or (zombie:isFemale() and state.readyFemale or not zombie:isFemale() and state.readyMale)
 if row and row.generation==generation and (now<row.nextTry or row.tries>=5 and not ready) then return end
 if not zombie:getModelInstance() then return end
 local tries=row and row.generation==generation and row.tries or 0
 zombie:resetModelNextFrame()
 -- At most ten rebuild requests per second, even at high frame rates.
 nextRefresh=now+100
 seen[zombie]={generation=generation,done=ready==true,tries=tries+1,nextTry=now+1000}
 budget=budget-1
end)
