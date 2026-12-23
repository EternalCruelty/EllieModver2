local Body=require 'VSMPlayerBody'
VSMPlayerBodyState=VSMPlayerBodyState or {}
local state=VSMPlayerBodyState
state.tombAvailable=Body.available()
local seen=setmetatable({}, {__mode='k'})
Events.OnGameStart.Add(function() state.tombAvailable=Body.available();seen=setmetatable({}, {__mode='k'}) end)
Events.OnPlayerUpdate.Add(function(player)
 if not player or player:isDead() then return end
 local d=player:getModData();local choice=d[Body.KEY]
 if not Body.valid(choice) then return end
 local female=player:isFemale()
 local ready=choice=='tomb' or not state.tombAvailable or (female and state.readyFemale or not female and state.readyMale)==true
 local signature=choice..':'..tostring(female)..':'..tostring(ready)
 if seen[player]~=signature then
  seen[player]=signature
  player:resetModelNextFrame()
 end
end)
