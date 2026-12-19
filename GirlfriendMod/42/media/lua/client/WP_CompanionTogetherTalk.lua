-- Üretildi: together_text.py. Birlikte (Interact) sürerken karşılıklı sohbetlerin konuşmacı sırası (G Emily, P sen).
-- Satırlar IG_UI.json'da: IGUI_WP_GF_<konu>_<n>_<sıra>. WP.GFTalk(oyuncu, false, "<konu>") ile oynar.
require "WP_CompanionTalkData"

GirlfriendMod = GirlfriendMod or {}
local WP = GirlfriendMod -- modun kendi namespace'i; global WP başka modlarla çakışıyordu
WP.GFTalkData = WP.GFTalkData or {}
WP.GFTalkData.TogBed = {
    { "G", "P", "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P", "G" },
    { "G", "P", "G", "P" },
    { "G", "P", "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G", "P" },
    { "G", "P", "G", "P" },
}
WP.GFTalkData.TogRelax = {
    { "G", "P", "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P", "G" },
    { "G", "P", "G", "P" },
}
WP.GFTalkData.TogLapYou = {
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P" },
    { "P", "G", "P", "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G", "P" },
}
WP.GFTalkData.TogLapHer = {
    { "P", "G" },
    { "P", "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G", "P", "G" },
    { "G", "P", "G" },
}
WP.GFTalkData.TogMassageHer = {
    { "G", "P" },
    { "G", "P", "G" },
    { "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G" },
}
WP.GFTalkData.TogMassageYou = {
    { "G", "P" },
    { "P", "G" },
    { "G", "P", "G" },
    { "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G" },
}
WP.GFTalkData.TogDance = {
    { "G", "P" },
    { "G", "P", "G" },
    { "G", "P", "G" },
    { "P", "G", "P", "G" },
    { "G", "P", "G" },
    { "G", "P", "G" },
}
