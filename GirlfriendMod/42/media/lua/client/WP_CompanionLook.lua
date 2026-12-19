-- Emily'nin görünüşü ve adı: Sandbox ayarları > Girlfriend Mod (isim, saç, saç rengi, ten, kıyafet).
-- Bu dosya ve sandbox-options.txt / Sandbox.json aynı listeden üretilir (scratchpad gen_look.py); sıra eşleşmeli.
GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
WP.GF = WP.GF or {}
local GF = WP.GF

local Look = {}
GF.Look = Look

Look.HAIR = {
    "Long2",
    "Long",
    "Long2curly",
    "Longcurly",
    "Kate",
    "KateCurly",
    "PonyTail",
    "PonyTailBraids",
    "LongBraids",
    "LongBraids02",
    "Braids",
    "Bun",
    "BunCurly",
    "Bob",
    "BobCurly",
    "Rachel",
    "RachelCurly",
    "OverEye",
    "OverEyeCurly",
    "OverLeftEye",
    "Back",
    "CentrePartingLong",
    "CentreParting",
    "LeftParting",
    "RightParting",
    "Grungey",
    "GrungeyParted",
    "Grungey02",
    "GrungeyBehindEars",
    "Buffont",
    "TopCurls",
    "ShortCurly",
    "Demi",
    "Spike",
    "Fresh",
    "GreasedBack",
    "FlatTop",
    "Cornrows",
    "MohawkShort",
    "MohawkFan",
    "MohawkSpike",
    "MohawkFlat",
    "LibertySpikes",
    "Bald",
}
Look.COLORS = {
    { 0.93, 0.82, 0.52 },
    { 0.97, 0.93, 0.78 },
    { 0.85, 0.62, 0.45 },
    { 0.62, 0.45, 0.30 },
    { 0.42, 0.28, 0.17 },
    { 0.25, 0.16, 0.10 },
    { 0.08, 0.07, 0.07 },
    { 0.50, 0.20, 0.12 },
    { 0.72, 0.27, 0.12 },
    { 0.62, 0.62, 0.62 },
    { 0.92, 0.92, 0.92 },
    { 0.95, 0.50, 0.70 },
    { 0.35, 0.50, 0.90 },
}
Look.SKINS = {
    "FemaleBody01",
    "FemaleBody02",
    "FemaleBody03",
    "FemaleBody04",
    "FemaleBody05",
}
Look.OUTFITS = {
    "DressNormal",
    "DressShort",
    "DressLong",
    "Kate",
    "Generic01",
    "Generic02",
    "Generic03",
    "Generic04",
    "Generic05",
    "Generic_Skirt",
    "Classy",
    "ClubGoer",
    "Party",
    "Goth",
    "Punk",
    "Rocker",
    "Grunge",
    "Student",
    "Camper",
    "Backpacker",
    "Survivalist",
    "Farmer",
    "Nurse",
    "Doctor",
    "Teacher",
    "OfficeWorkerSkirt",
    "FitnessInstructor",
    "Biker",
    "ArmyCamoGreen",
    "WeddingDress",
}
Look.MALE_HAIR = {
    "Short",
    "Messy",
    "MessyCurly",
    "CrewCut",
    "Fresh",
    "GreasedBack",
    "LeftParting",
    "RightParting",
    "CentreParting",
    "CentrePartingLong",
    "Fabian",
    "FabianCurly",
    "PonyTail",
    "Donny",
    "Metal",
    "Mullet",
    "MulletCurly",
    "ShortAfroCurly",
    "Grungey",
    "GrungeyBehindEars",
    "Buffont",
    "FlatTop",
    "Spike",
    "Cornrows",
    "Braids",
    "LongBraids",
    "LongBraids02",
    "PonyTailBraids",
    "MohawkShort",
    "MohawkFan",
    "MohawkSpike",
    "MohawkFlat",
    "LibertySpikes",
    "Recede",
    "Baldspot",
    "Picard",
    "Bald",
}
Look.BEARDS = {
    "BeardOnly",
    "",
    "Full",
    "Goatee",
    "Moustache",
    "Chops",
    "Chin",
    "PointyChin",
    "Long",
    "LongScruffy",
}
Look.MALE_SKINS = {
    "MaleBody01",
    "MaleBody02",
    "MaleBody03",
    "MaleBody04",
    "MaleBody05",
}
Look.MALE_OUTFITS = {
    "Woodcut",
    "Generic01",
    "Generic02",
    "Generic03",
    "Generic04",
    "Generic05",
    "Classy",
    "OfficeWorker",
    "Groom",
    "Biker",
    "Rocker",
    "Punk",
    "Goth",
    "Grunge",
    "Student",
    "Camper",
    "Backpacker",
    "Survivalist",
    "Hunter",
    "Fisherman",
    "Farmer",
    "Mechanic",
    "ConstructionWorker",
    "Fireman",
    "Doctor",
    "Police",
    "ArmyCamoGreen",
    "Veteran",
    "Trucker",
    "Chef",
}

local function pick(list, i)
    return list[tonumber(i) or 1] or list[1]
end

-- Ayarlar: sandbox'takiler, üstüne oyun içi görünüm penceresinde (WP_CompanionStyle) seçilenler (state.custom).
-- Alanlar sandbox'takilerle aynı: Gender, Name, Hair, MaleHair, Beard, HairColor, Skin, Outfit, MaleOutfit.
function Look.settings()
    local v = SandboxVars and SandboxVars.GirlfriendMod or {}
    local ok, state = pcall(function() return GF.state and GF.state() end)
    local custom = ok and state and state.custom
    if type(custom) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = x end
    for k, x in pairs(custom) do out[k] = x end
    return out
end

-- Seçili görünüş. Ayar yoksa (eski kayıt, test) varsayılanlar: kadın, uzun düz sarı saç, en açık ten, elbise.
-- Erkek: kısa saç, kısa sakal, oduncu kıyafeti; adı Emily bırakıldıysa Daniel.
function Look.choice()
    return Look.resolve(Look.settings())
end

function Look.resolve(v)
    local male = tonumber(v.Gender) == 2
    local name = type(v.Name) == "string" and v.Name:match("^%s*(.-)%s*$") or ""
    if male and (name == "" or name == "Emily") then name = "Daniel" end
    return {
        male = male,
        gender = male and "male" or "female",
        name = name ~= "" and name or nil,
        hair = male and pick(Look.MALE_HAIR, v.MaleHair) or pick(Look.HAIR, v.Hair),
        beard = male and pick(Look.BEARDS, v.Beard) or nil,
        color = pick(Look.COLORS, v.HairColor),
        skin = male and pick(Look.MALE_SKINS, v.Skin) or pick(Look.SKINS, v.Skin),
        outfit = male and pick(Look.MALE_OUTFITS, v.MaleOutfit) or pick(Look.OUTFITS, v.Outfit),
    }
end

function GF.isMale()
    return Look.choice().male
end

function GF.name()
    return Look.choice().name or getText("IGUI_WP_GF_Name")
end

-- Yazılarda geçen "Emily" seçilen isimle değişir.
function GF.named(text)
    if type(text) ~= "string" then return text end
    local name = GF.name()
    if name == "Emily" then return text end
    return (text:gsub("Emily", (name:gsub("%%", "%%%%"))))
end

-- Konuşma ve bildirim yazısı. Erkekse önce erkek sürümü (IGUI_WP_GF_M_...) aranır; yoksa ortak satır.
-- Yazıda geçen "Emily" seçilen isimle değişir.
local function tx(key, ...)
    if select("#", ...) == 0 then return getText(key) end
    return getText(key, ...)
end

function GF.text(key, ...)
    if Look.choice().male then
        local mk = key:gsub("^IGUI_WP_GF_", "IGUI_WP_GF_M_")
        local t = tx(mk, ...)
        if t ~= mk then return GF.named(t) end
    end
    return GF.named(tx(key, ...))
end
