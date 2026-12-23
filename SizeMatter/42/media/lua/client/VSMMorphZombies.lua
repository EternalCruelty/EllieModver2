local P = require "VSMMorphPolicy"
Events.OnZombieUpdate.Add(function(zombie)
    if isClient() or isServer() then return end
    P.assignZombie(zombie)
end)
