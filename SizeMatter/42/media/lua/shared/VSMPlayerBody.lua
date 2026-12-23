local M={KEY='VSM_BodyModel'}
function M.valid(value) return value=='original' or value=='tomb' end
function M.available()
 local mods=getActivatedMods and getActivatedMods()
 return mods and (mods:contains('TombBody') or mods:contains('\\TombBody')) or false
end
function M.normalize(value)
 if value=='original' then return value end
 if value=='tomb' and M.available() then return value end
 return nil -- Existing characters keep their engine/mod-selected body.
end
function M.apply(player,value)
 local value=M.normalize(value)
 if not value then return end
 local data=player:getModData()
 if data[M.KEY]~=value then
  data[M.KEY]=value
  if not isServer() and player.resetModelNextFrame then player:resetModelNextFrame() end
 end
end
return M
