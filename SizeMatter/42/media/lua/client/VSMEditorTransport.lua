local C=require 'VSMControls'
local P=require 'VSMPolicy'
local M={pending={}}
function M.edit(player,values)
 if not player or player:isDead() then return end
 if not isClient() then C.edit(player,values);return end
 local job=M.pending[player]
 if not job then job={values={},life=player:getModData()[P.LIFE],last=0};M.pending[player]=job end
 for k,v in pairs(values) do job.values[k]=v end
 job.dirty=true
end
Events.OnTick.Add(function()
 local now=getTimestampMs()
 for player,job in pairs(M.pending) do
  if player:isDead() or player:getModData()[P.LIFE]~=job.life then M.pending[player]=nil
  elseif job.dirty and now-job.last>=250 then
   sendClientCommand(player,P.MODULE,'editControls',{protocol=2,life=job.life,values=job.values})
   job.last=now;job.dirty=false;job.sent=now
  elseif not job.dirty and now-(job.sent or now)>2000 then M.pending[player]=nil end
 end
end)
return M
