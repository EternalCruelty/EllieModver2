-- Session policy: restarting avoids stale model slots and baked corpse atlases.
local M = {}
local settings, pool, signature
local limits = {[1]=5, [2]=20, [3]=50}
function M.enabled()
    if not settings then
        local vars = SandboxVars and SandboxVars.ViewpointSizeMatters or {}
        settings = {}
        for k,v in pairs(vars) do settings[k]=v end
        VSMZombiePerformanceState = {enabled=settings.ZombiesEnabled ~= false}
    end
    return VSMZombiePerformanceState.enabled
end
function M.managed(zombie)
    if M.enabled() then return true end
    local d=zombie:getModData()
    return d.ProjectALifeOwned==true or d.ProjectALifeActor==true
end
function M.limited()
    return M.enabled() and limits[settings.ZombieDiversity] ~= nil
end
local function integer(v, fallback, lo, hi)
    if type(v)~='number' or v~=v or v==math.huge or v==-math.huge then v=fallback end
    return math.max(lo,math.min(hi,math.floor(v)))
end
local function range(axis, low, high, min, max)
    local a=integer(settings['ZombieMin'..axis],low,min,max)
    local b=integer(settings['ZombieMax'..axis],high,min,max)
    return math.min(a,b),math.max(a,b)
end
function M.profiles()
    if not M.enabled() then return nil end
    local limit=limits[settings.ZombieDiversity]
    if not limit then return nil end -- missing option and 4 retain legacy behavior
    if pool then return pool,signature end
    local lo,hi=range('Height',155,195,settings.FunMode and 0 or 155,settings.FunMode and 2147483646 or 195)
    local sl,sh=range('BodyShape',-100,100,-100,100)
    local ml,mh=range('Muscular',0,100,0,100)
    local nh,ns,nm=hi-lo+1,sh-sl+1,mh-ml+1
    local total=nh*ns*nm -- maximum < 2^53, exact integer in Lua doubles
    local count=math.min(limit,total)
    signature=table.concat({1,limit,lo,hi,sl,sh,ml,mh},':')
    pool={}
    local seen={}
    local function add(h,s,m)
        local key=h..':'..s..':'..m
        if not seen[key] then seen[key]=true;pool[#pool+1]={cm=h,shape=s,muscle=m} end
    end
    -- Stratify all three axes, including their endpoints. Permutations break
    -- correlation between height, fat and muscle; both sexes use this ONE pool.
    for i=0,count-1 do
        local d=math.max(1,count-1)
        add(lo+math.floor((hi-lo)*i/d+0.5),
            sl+math.floor((sh-sl)*((i*3)%count)/d+0.5),
            ml+math.floor((mh-ml)*((i*7)%count)/d+0.5))
    end
    -- Small discrete ranges may collide. Fill with a bounded mixed-radix walk;
    -- at most 2*limit probes, never enumerate a Fun mode height interval.
    local index=0
    while #pool<count do
        local h=index%nh
        local s=math.floor(index/nh)%ns
        local m=math.floor(index/(nh*ns))%nm
        add(lo+h,sl+s,ml+m)
        index=index+1
    end
    print('[Size Matter] Zombie profile pool: '..#pool..' combinations ('..signature..')')
    return pool,signature
end
function M.assign(zombie)
    if not M.enabled() then return nil end
    local data=zombie:getModData()
    local companion=data.VSM_CompanionBody
    if data.WPCompanion==true and type(companion)=='table' then
        local lo,hi=range('Height',155,195,settings.FunMode and 0 or 155,settings.FunMode and 2147483646 or 195)
        local sl,sh=range('BodyShape',-100,100,-100,100)
        local ml,mh=range('Muscular',0,100,0,100)
        local cm=integer(companion.cm,lo,lo,hi)
        data.ZomboidTest1_HeightCm_v1=cm
        data.VSM_BodyShape=integer(companion.shape,0,sl,sh)
        data.VSM_Muscular=integer(companion.muscle,0,ml,mh)
        data.VSM_Details=type(companion.details)=='string' and #companion.details<=100 and companion.details or nil
        if companion.bodyModel=='original' or companion.bodyModel=='tomb' then
            data.VSM_BodyModel=companion.bodyModel
        end
        return cm
    end
    local profiles,key=M.profiles()
    if not profiles then return nil end
    local id=zombie:getPersistentOutfitID()
    if id==0 then return nil end
    if id<0 then id=id+4294967296 end
    if math.floor(id/32768)%2==1 then id=id-32768 end
    local data=zombie:getModData()
    local previous=data.VSM_ZombieProfileSlot
    if data.VSM_ZombieProfile==key and data.VSM_ZombieProfileToken==id and profiles[previous] then
        local row=profiles[previous]
        if data.ZomboidTest1_HeightCm_v1==row.cm and data.VSM_BodyShape==row.shape
            and data.VSM_Muscular==row.muscle and data.VSM_Details==nil then return row.cm end
    end
    local seed=(id%2147483646)+1
    for i=1,3 do seed=(seed*16807)%2147483647 end
    local slot=math.floor(seed/2147483647*#profiles)+1
    local row=profiles[slot]
    -- Always enforce membership, including records saved in Unlimited mode.
    data.ZomboidTest1_HeightCm_v1=row.cm
    data.VSM_BodyShape,data.VSM_Muscular=row.shape,row.muscle
    data.VSM_Details=nil -- legacy/custom zombie details must not bypass the pool
    data.VSM_ZombieProfile=key
    data.VSM_ZombieProfileSlot,data.VSM_ZombieProfileToken=slot,id
    return row.cm
end
return M
