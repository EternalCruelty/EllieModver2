local A=require 'VSMALife'
-- Also covers late network identity stamping and player-shaped driving actors.
Events.OnZombieUpdate.Add(function(actor) A.assign(actor) end)
if Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(function(actor) A.assign(actor) end) end
