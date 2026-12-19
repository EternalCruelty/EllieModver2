-- Otomatik üretildi: iç ses kategorisi -> her aşamadaki cümle sayısı { ilk, alışmış, sertleşmiş }.
-- Cümleler IGUI_WP_Voice_<Kategori>_<aşama>_<n>; her biri bağımsızdır.
GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
WP.VoiceLines = {
    Panic = { 7, 6, 6 },
    Combat = { 6, 6, 6 },
    Kill = { 6, 6, 6 },
    Hurt = { 5, 5, 5 },
    Hungry = { 4, 5, 4 },
    Thirsty = { 3, 4, 3 },
    Tired = { 3, 4, 3 },
    Cold = { 3, 3, 3 },
    Sick = { 3, 3, 3 },
    Wet = { 3, 3, 3 },
    Campfire = { 4, 4, 4 },
    Night = { 3, 3, 3 },
    Sad = { 4, 4, 4 },
    Day = { 3, 3, 3 },
}
