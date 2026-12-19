-- Başka modlarla uyum.
-- Companion Dogs: köpekler hedefi CD.isThreatZombie ile seçer, o da CD.isFriendlyNPC'ye sorar. Emily'nin taşıdığı
-- NoZombieHandling değişkeni tek başına yetmedi: güncellemeden sonra da köpek saldırdı diyenler oldu. Sebep kesin
-- değil, o yüzden köpeğin sorusu sarılır: Emily her durumda dost sayılır. Değişken eksikken dost sayıldıysa sayılır
-- ve console.txt'ye bir kez yazılır; oyun içi köpek testi de (WP_Tests) bu sayıyı raporlar.
require "WP_Companion"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
local GF = WP.GF

GF.dogCheck = { missed = 0 }

function GF.patchDogs()
    local CD = CompanionDogs
    if GF.dogsOriginal or type(CD) ~= "table" or not CD.isFriendlyNPC then return end
    local original = CD.isFriendlyNPC
    GF.dogsOriginal = original
    -- Köpek bunu her taramada her zombi için sorar: modData okunmaz, Emily olmayanlar için yalnız iki hızlı kontrol.
    CD.isFriendlyNPC = function(o)
        if not o then return false end
        if o == GF.npc then
            if not original(o) then
                GF.dogCheck.missed = GF.dogCheck.missed + 1
                if GF.dogCheck.missed == 1 then print("[WP] Companion Dogs: Emily's friendly marker was missing, kept her friendly") end
            end
            return true
        end
        return o:getVariableBoolean("WPCompanion") or original(o)
    end
end

GF.patchDogs()
Events.OnGameStart.Add(GF.patchDogs)
