-- Optional Project A-Life adapter. No A-Life files or runtime functions are replaced.
local M = {}
local KEY = 'ZomboidTest1_HeightCm_v1'
local function integer(n, fallback, lo, hi)
 if type(n)~='number' or n~=n or n==math.huge or n==-math.huge then n=fallback end
 return math.max(lo,math.min(hi,math.floor(n)))
end
local function range(v, axis, low, high, absoluteLow, absoluteHigh)
 local a=integer(v['NPCMin'..axis],low,absoluteLow,absoluteHigh)
 local b=integer(v['NPCMax'..axis],high,absoluteLow,absoluteHigh)
 return math.min(a,b),math.max(a,b)
end
function M.assign(actor)
 if not actor then return nil end
 local d=actor:getModData()
 if not (d.ProjectALifeOwned==true or d.ProjectALifeActor==true) then return nil end
 local uid=d.ProjectALifeUID
 if (type(uid)~='string' and type(uid)~='number') or tostring(uid)=='' then return nil end
 uid=tostring(uid)
 local v=SandboxVars and SandboxVars.ViewpointSizeMatters or {}
 local lo,hi=range(v,'Height',145,220,v.FunMode==true and 0 or 145,v.FunMode==true and 2147483646 or 220)
 local sl,sh=range(v,'BodyShape',-100,100,-100,100)
 local ml,mh=range(v,'Muscular',0,100,0,100)
 local row=d.VSM_ALifeBody_v1
 if type(row)~='table' or row.uid~=uid or row.lo~=lo or row.hi~=hi or row.sl~=sl or row.sh~=sh or row.ml~=ml or row.mh~=mh then
  local seed=104729
  for i=1,#uid do seed=(seed*31+uid:byte(i))%2147483647 end
  seed=(seed*48271)%2147483647
  local cm=lo+math.floor(seed/2147483647*(hi-lo+1))
  seed=(seed*48271)%2147483647
  -- Sixteen body variants share the existing morph cache, as with zombies.
  local slot=math.floor(seed/2147483647*16)
  row={uid=uid,lo=lo,hi=hi,sl=sl,sh=sh,ml=ml,mh=mh,cm=cm,
   shape=sl+math.floor((sh-sl)*slot/15+0.5),muscle=ml+math.floor((mh-ml)*((slot*7+3)%16)/15+0.5)}
  d.VSM_ALifeBody_v1=row
 end
 d[KEY],d.VSM_BodyShape,d.VSM_Muscular=row.cm,row.shape,row.muscle
 return row.cm
end
return M
