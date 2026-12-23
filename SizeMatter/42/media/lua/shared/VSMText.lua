-- Readable labels even when the game translation loader misses a mod file.
local M={}
-- Kahlua's source lexer truncates literal Unicode to eight bits. Build Java
-- characters at runtime; standard Lua test runners instead need UTF-8 bytes.
local function unicode(codes)
 local out={}
 for token in codes:gmatch('%d+') do
  local n=tonumber(token)
  local ok,value=pcall(string.char,n)
  if not ok then
   if n<2048 then value=string.char(192+math.floor(n/64),128+n%64)
   else value=string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64) end
  end
  out[#out+1]=value
 end
 return table.concat(out)
end

local fallback={
EN={
 ["Sandbox_CharacterMaxBodyShape"]="Maximum player body shape",
 ["Sandbox_CharacterMaxBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMaxHeight"]="Maximum player height",
 ["Sandbox_CharacterMaxHeight_tooltip"]="145-220 cm. Allowed height during character creation. Fun mode: any non-negative height in cm.",
 ["Sandbox_CharacterMaxMuscular"]="Maximum player muscularity",
 ["Sandbox_CharacterMaxMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMinBodyShape"]="Minimum player body shape",
 ["Sandbox_CharacterMinBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMinHeight"]="Minimum player height",
 ["Sandbox_CharacterMinHeight_tooltip"]="145-220 cm. Allowed height during character creation. Fun mode: any non-negative height in cm.",
 ["Sandbox_CharacterMinMuscular"]="Minimum player muscularity",
 ["Sandbox_CharacterMinMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_NPCMaxBodyShape"]="Maximum npc body shape",
 ["Sandbox_NPCMaxBodyShape_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_NPCMaxHeight"]="Maximum npc height",
 ["Sandbox_NPCMaxHeight_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_NPCMaxMuscular"]="Maximum npc muscularity",
 ["Sandbox_NPCMaxMuscular_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_NPCMinBodyShape"]="Minimum npc body shape",
 ["Sandbox_NPCMinBodyShape_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_NPCMinHeight"]="Minimum npc height",
 ["Sandbox_NPCMinHeight_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_NPCMinMuscular"]="Minimum npc muscularity",
 ["Sandbox_NPCMinMuscular_tooltip"]="Project A-Life NPCs only. Height: 145-220 cm (Fun mode removes this limit). Body shape: -100 to 100. Muscular: 0 to 100. Reversed limits are sorted.",
 ["Sandbox_VSMBodyShapeFromWeight"]="Body shape depends on weight",
 ["Sandbox_VSMBodyShapeFromWeight_tooltip"]="Gradually adjusts player body shape to nutrition weight within sandbox limits. 50 kg: thin; 80 kg: neutral; 110 kg: fat. Height, muscle and actual weight are unchanged. Disabling restores the manual body shape.",
 ["Sandbox_VSMFunMode"]="Fun mode",
 ["Sandbox_VSMFunMode_tooltip"]="Removes the restriction on setting the sizes of zombies and characters.",
 ["Sandbox_VSMMuscleFromStrength"]="Muscularity depends on Strength",
 ["Sandbox_VSMMuscleFromStrength_tooltip"]="Strength level 0-10 sets muscular appearance to 0-100, within sandbox limits. Does not change Strength. Disabling restores the manual choice.",
 ["Sandbox_VSMZombieBodyByProfession"]="Zombie body shape by profession",
 ["Sandbox_VSMZombieBodyByProfession_tooltip"]="Uses zombie outfits to bias body types: physical jobs more muscular, office/medical outfits more often moderate. All types remain possible. Respects zombie body limits. Existing zombies are assigned once when enabled; disabling keeps saved bodies. Unknown outfits use normal distribution.",
 ["Sandbox_VSMZombieTombBodies"]=unicode("85,115,101,32,84,111,109,98,8217,115,32,98,111,100,105,101,115,32,102,111,114,32,122,111,109,98,105,101,115"),
 ["Sandbox_VSMZombieTombBodies_tooltip"]=unicode("85,115,101,32,84,111,109,98,8217,115,32,98,111,100,105,101,115,32,102,111,114,32,122,111,109,98,105,101,115,46,32,68,105,115,97,98,108,101,100,58,32,111,114,105,103,105,110,97,108,32,108,111,119,101,114,45,100,101,116,97,105,108,32,98,111,100,105,101,115,46,32,82,101,113,117,105,114,101,115,32,84,111,109,98,66,111,100,121,46,32,80,108,97,121,101,114,32,109,111,100,101,108,115,32,97,114,101,32,117,110,99,104,97,110,103,101,100,46,32,69,120,105,115,116,105,110,103,32,122,111,109,98,105,101,115,32,117,112,100,97,116,101,32,103,114,97,100,117,97,108,108,121,46"),
 ["Sandbox_ViewpointSizeMatters"]="Size Matters",
 ["Sandbox_ZombieMaxBodyShape"]="Maximum zombie body shape",
 ["Sandbox_ZombieMaxBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMaxHeight"]="Maximum zombie height",
 ["Sandbox_ZombieMaxHeight_tooltip"]="155-195 cm. Fun mode: any non-negative height in cm.",
 ["Sandbox_ZombieMaxMuscular"]="Maximum zombie muscularity",
 ["Sandbox_ZombieMaxMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMinBodyShape"]="Minimum zombie body shape",
 ["Sandbox_ZombieMinBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMinHeight"]="Minimum zombie height",
 ["Sandbox_ZombieMinHeight_tooltip"]="155-195 cm. Fun mode: any non-negative height in cm.",
 ["Sandbox_ZombieMinMuscular"]="Minimum zombie muscularity",
 ["Sandbox_ZombieMinMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["UI_VSM_Bigfoot"]="Bigfoot",
 ["UI_VSM_BigfootDescription"]="Your minimum height is 195 cm\nInventory size +15%\nAttack radius +20%\nStrength +3\nAdd perk \"All Thumbs\"\nNoise level +30%\nStealth -35%",
 ["UI_VSM_Control_BodyShapeFromWeight"]="Body shape depends on weight",
 ["UI_VSM_Control_FunMode"]="Fun mode",
 ["UI_VSM_Control_HeightLimits"]="Height limits",
 ["UI_VSM_Control_ItemsScaleWithHeight"]="Equipped items scale with height",
 ["UI_VSM_Control_MuscleFromStrength"]="Muscularity depends on Strength",
 ["UI_VSM_Control_ZombieTombBodies"]=unicode("85,115,101,32,84,111,109,98,8217,115,32,98,111,100,105,101,115,32,102,111,114,32,122,111,109,98,105,101,115"),
 ["UI_VSM_DuplicateVersions"]="Size Matter: two versions are enabled.\nSizeMatter / SizeMatter-dev / legacy VSM\nDisable one version in the main mod list and save settings.\nThen quit the game completely and restart it.",
 ["UI_VSM_Editor_Abdomen_Volume"]="Abdomen Volume",
 ["UI_VSM_Editor_AdminHelp"]="World setting. Only the server administrator may change it in multiplayer.",
 ["UI_VSM_Editor_Ankle_Size"]="Ankle Size",
 ["UI_VSM_Editor_Arms"]="Shoulders and arms",
 ["UI_VSM_Editor_BodyShapeFromWeight"]="Shape from weight",
 ["UI_VSM_Editor_Breast"]="Breast / chest tissue",
 ["UI_VSM_Editor_Breast_Projection"]="Breast Projection",
 ["UI_VSM_Editor_Breast_Volume"]="Breast Volume",
 ["UI_VSM_Editor_Breast_Width"]="Breast Width",
 ["UI_VSM_Editor_Budget"]="Each local parameter",
 ["UI_VSM_Editor_BudgetHelp"]="Each local parameter independently ranges from -100 to +100. Changing one does not reduce the others.",
 ["UI_VSM_Editor_Buttock_Projection"]="Buttock Projection",
 ["UI_VSM_Editor_Buttock_Volume"]="Buttock Volume",
 ["UI_VSM_Editor_Buttock_Width"]="Buttock Width",
 ["UI_VSM_Editor_Calf_Size"]="Calf Size",
 ["UI_VSM_Editor_Chest_Depth"]="Chest Depth",
 ["UI_VSM_Editor_Chest_Width"]="Chest Width",
 ["UI_VSM_Editor_Close"]="Close",
 ["UI_VSM_Editor_EnterHelp"]="Enter a whole number and press Enter.",
 ["UI_VSM_Editor_Forearm_Size"]="Forearm Size",
 ["UI_VSM_Editor_Height"]="Height (cm)",
 ["UI_VSM_Editor_HeightLimits"]="Height limits",
 ["UI_VSM_Editor_Hip_Width"]="Hip Width",
 ["UI_VSM_Editor_ItemsScaleWithHeight"]="Scale equipped items",
 ["UI_VSM_Editor_Legs"]="Legs",
 ["UI_VSM_Editor_Model"]="Body model",
 ["UI_VSM_Editor_Muscle"]="Muscularity",
 ["UI_VSM_Editor_MuscleFromStrength"]="Muscle from Strength",
 ["UI_VSM_Editor_Neck"]="Neck",
 ["UI_VSM_Editor_Neck_Size"]="Neck Size",
 ["UI_VSM_Editor_Open"]="Size and shape",
 ["UI_VSM_Editor_Original"]="Original",
 ["UI_VSM_Editor_Pelvis"]="Hips and buttocks",
 ["UI_VSM_Editor_Reset"]="Reset",
 ["UI_VSM_Editor_ResetAll"]="Reset appearance",
 ["UI_VSM_Editor_Shape"]="Body shape",
 ["UI_VSM_Editor_Shoulder_Volume"]="Shoulder Volume",
 ["UI_VSM_Editor_StrengthHelp"]="Calculated from Strength. Disable the strength mode to edit manually.",
 ["UI_VSM_Editor_Thigh_Size"]="Thigh Size",
 ["UI_VSM_Editor_Torso"]="Torso",
 ["UI_VSM_Editor_Unavailable"]="Unavailable for this character or conflicting limits.",
 ["UI_VSM_Editor_Undo"]="Undo reset",
 ["UI_VSM_Editor_UpperArm_Size"]="UpperArm Size",
 ["UI_VSM_Editor_View1"]="Front",
 ["UI_VSM_Editor_View2"]="Side",
 ["UI_VSM_Editor_View3"]="Back",
 ["UI_VSM_Editor_Waist_Depth"]="Waist Depth",
 ["UI_VSM_Editor_Waist_Width"]="Waist Width",
 ["UI_VSM_Editor_WeightHelp"]="Calculated from body weight. Disable the weight mode to edit manually.",
 ["UI_VSM_Editor_Wrist_Size"]="Wrist Size",
 ["UI_VSM_Editor_ZombieTombBodies"]=unicode("84,111,109,98,8217,115,32,122,111,109,98,105,101,32,98,111,100,105,101,115"),
 ["UI_VSM_Height"]="Height",
 ["UI_VSM_ModOrderError"]="Cannot open mod load order. The mod list has been restored.\nDetails were written to console.txt.",
 ["UI_VSM_ModOrderMissing"]="Cannot open mod load order: these active Mod IDs are missing.\nRestore the mods or correct the save's mod selection.\nNo mods were removed.",
 ["UI_VSM_Pocket"]="Pocket-sized",
 ["UI_VSM_PocketDescription"]="Your maximum height is 163 cm.\nAdd perk \"Dextrous\"\nStealth +30%\nNoise level -40%\nInventory size -10%\nAttack radius -15%\nStrength -2",
 ["UI_VSM_StrengthMuscle"]="Strength level 0-10 sets muscular appearance to 0-100, within sandbox limits. Does not change Strength. Disabling restores the manual choice.",
 ["UI_VSM_WeightShape"]="Body shape follows weight during gameplay. Manual selection is saved for when this mode is disabled.",
},
RU={
 ["Sandbox_CharacterMaxBodyShape"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMaxBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMaxHeight"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMaxHeight_tooltip"]=unicode("49,52,53,8211,50,50,48,32,1089,1084,46,32,1054,1075,1088,1072,1085,1080,1095,1077,1085,1080,1077,32,1088,1086,1089,1090,1072,32,1087,1088,1080,32,1089,1086,1079,1076,1072,1085,1080,1080,32,1087,1077,1088,1089,1086,1085,1072,1078,1072,46,32,70,117,110,32,109,111,100,101,58,32,97,110,121,32,110,111,110,45,110,101,103,97,116,105,118,101,32,104,101,105,103,104,116,32,105,110,32,99,109,46"),
 ["Sandbox_CharacterMaxMuscular"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMaxMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMinBodyShape"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMinBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_CharacterMinHeight"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMinHeight_tooltip"]=unicode("49,52,53,8211,50,50,48,32,1089,1084,46,32,1054,1075,1088,1072,1085,1080,1095,1077,1085,1080,1077,32,1088,1086,1089,1090,1072,32,1087,1088,1080,32,1089,1086,1079,1076,1072,1085,1080,1080,32,1087,1077,1088,1089,1086,1085,1072,1078,1072,46,32,70,117,110,32,109,111,100,101,58,32,97,110,121,32,110,111,110,45,110,101,103,97,116,105,118,101,32,104,101,105,103,104,116,32,105,110,32,99,109,46"),
 ["Sandbox_CharacterMinMuscular"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,1087,1077,1088,1089,1086,1085,1072,1078,1072"),
 ["Sandbox_CharacterMinMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_NPCMaxBodyShape"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,78,80,67"),
 ["Sandbox_NPCMaxBodyShape_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_NPCMaxHeight"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,78,80,67"),
 ["Sandbox_NPCMaxHeight_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_NPCMaxMuscular"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,78,80,67"),
 ["Sandbox_NPCMaxMuscular_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_NPCMinBodyShape"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,78,80,67"),
 ["Sandbox_NPCMinBodyShape_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_NPCMinHeight"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,78,80,67"),
 ["Sandbox_NPCMinHeight_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_NPCMinMuscular"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,78,80,67"),
 ["Sandbox_NPCMinMuscular_tooltip"]=unicode("1058,1086,1083,1100,1082,1086,32,78,80,67,32,80,114,111,106,101,99,116,32,65,45,76,105,102,101,46,32,1056,1086,1089,1090,58,32,49,52,53,8211,50,50,48,32,1089,1084,32,40,1073,1077,1079,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1074,32,70,117,110,32,109,111,100,101,41,46,32,1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,58,32,1086,1090,32,45,49,48,48,32,1076,1086,32,49,48,48,46,32,1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,58,32,1086,1090,32,48,32,1076,1086,32,49,48,48,46,32,1055,1077,1088,1077,1087,1091,1090,1072,1085,1085,1099,1077,32,1075,1088,1072,1085,1080,1094,1099,32,1084,1077,1085,1103,1102,1090,1089,1103,32,1084,1077,1089,1090,1072,1084,1080,46"),
 ["Sandbox_VSMBodyShapeFromWeight"]=unicode("1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1074,1077,1089,1072"),
 ["Sandbox_VSMBodyShapeFromWeight_tooltip"]=unicode("1055,1086,1089,1090,1077,1087,1077,1085,1085,1086,32,1084,1077,1085,1103,1077,1090,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,32,1080,1075,1088,1086,1082,1072,32,1087,1086,32,1074,1077,1089,1091,32,1074,32,1087,1088,1077,1076,1077,1083,1072,1093,32,1087,1077,1089,1086,1095,1085,1080,1094,1099,46,32,53,48,32,1082,1075,58,32,1093,1091,1076,1086,1081,59,32,56,48,32,1082,1075,58,32,1086,1073,1099,1095,1085,1099,1081,59,32,49,49,48,32,1082,1075,58,32,1087,1086,1083,1085,1099,1081,46,32,1056,1086,1089,1090,44,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,32,1080,32,1089,1072,1084,32,1074,1077,1089,32,1085,1077,32,1084,1077,1085,1103,1102,1090,1089,1103,46,32,1042,1099,1082,1083,1102,1095,1077,1085,1080,1077,32,1074,1086,1079,1074,1088,1072,1097,1072,1077,1090,32,1088,1091,1095,1085,1086,1081,32,1074,1099,1073,1086,1088,46"),
 ["Sandbox_VSMFunMode"]="Fun mode",
 ["Sandbox_VSMFunMode_tooltip"]="Removes the restriction on setting the sizes of zombies and characters.",
 ["Sandbox_VSMMuscleFromStrength"]=unicode("1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1089,1080,1083,1099"),
 ["Sandbox_VSMMuscleFromStrength_tooltip"]=unicode("1059,1088,1086,1074,1077,1085,1100,32,1089,1080,1083,1099,32,48,8211,49,48,32,1079,1072,1076,1072,1105,1090,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1091,32,48,8211,49,48,48,32,1074,32,1087,1088,1077,1076,1077,1083,1072,1093,32,1087,1077,1089,1086,1095,1085,1080,1094,1099,46,32,1057,1072,1084,32,1085,1072,1074,1099,1082,32,1089,1080,1083,1099,32,1085,1077,32,1084,1077,1085,1103,1077,1090,1089,1103,46,32,1042,1099,1082,1083,1102,1095,1077,1085,1080,1077,32,1074,1086,1079,1074,1088,1072,1097,1072,1077,1090,32,1088,1091,1095,1085,1086,1081,32,1074,1099,1073,1086,1088,46"),
 ["Sandbox_VSMZombieBodyByProfession"]=unicode("1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,32,1079,1086,1084,1073,1080,32,1087,1086,32,1087,1088,1086,1092,1077,1089,1089,1080,1080"),
 ["Sandbox_VSMZombieBodyByProfession_tooltip"]=unicode("1053,1072,1088,1103,1076,32,1074,1083,1080,1103,1077,1090,32,1085,1072,32,1074,1077,1088,1086,1103,1090,1085,1086,1089,1090,1100,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,58,32,1092,1080,1079,1080,1095,1077,1089,1082,1080,1081,32,1090,1088,1091,1076,32,8212,32,1095,1072,1097,1077,32,1084,1091,1089,1082,1091,1083,1080,1089,1090,1099,1077,44,32,1086,1092,1080,1089,1085,1099,1077,32,1080,32,1084,1077,1076,1080,1094,1080,1085,1089,1082,1080,1077,32,1085,1072,1088,1103,1076,1099,32,8212,32,1095,1072,1097,1077,32,1091,1084,1077,1088,1077,1085,1085,1072,1103,32,1082,1086,1084,1087,1083,1077,1082,1094,1080,1103,46,32,1042,1089,1077,32,1074,1072,1088,1080,1072,1085,1090,1099,32,1074,1086,1079,1084,1086,1078,1085,1099,46,32,1057,1086,1073,1083,1102,1076,1072,1077,1090,32,1075,1088,1072,1085,1080,1094,1099,32,1079,1086,1084,1073,1080,46,32,1055,1088,1080,32,1074,1082,1083,1102,1095,1077,1085,1080,1080,32,1089,1091,1097,1077,1089,1090,1074,1091,1102,1097,1080,1077,32,1079,1086,1084,1073,1080,32,1086,1073,1085,1086,1074,1083,1103,1102,1090,1089,1103,32,1086,1076,1080,1085,32,1088,1072,1079,59,32,1074,1099,1082,1083,1102,1095,1077,1085,1080,1077,32,1089,1086,1093,1088,1072,1085,1103,1077,1090,32,1088,1077,1079,1091,1083,1100,1090,1072,1090,46,32,1053,1077,1080,1079,1074,1077,1089,1090,1085,1099,1077,32,1085,1072,1088,1103,1076,1099,32,1080,1089,1087,1086,1083,1100,1079,1091,1102,1090,32,1086,1073,1099,1095,1085,1086,1077,32,1088,1072,1089,1087,1088,1077,1076,1077,1083,1077,1085,1080,1077,46"),
 ["Sandbox_VSMZombieTombBodies"]=unicode("1052,1086,1076,1077,1083,1080,32,84,111,109,98,8217,115,32,1076,1083,1103,32,1079,1086,1084,1073,1080"),
 ["Sandbox_VSMZombieTombBodies_tooltip"]=unicode("1048,1089,1087,1086,1083,1100,1079,1086,1074,1072,1090,1100,32,1090,1077,1083,1072,32,84,111,109,98,8217,115,32,1076,1083,1103,32,1079,1086,1084,1073,1080,46,32,1042,1099,1082,1083,1102,1095,1077,1085,1086,58,32,1089,1090,1072,1085,1076,1072,1088,1090,1085,1099,1077,32,1084,1086,1076,1077,1083,1080,32,1089,32,1084,1077,1085,1100,1096,1080,1084,32,1095,1080,1089,1083,1086,1084,32,1074,1077,1088,1096,1080,1085,46,32,1058,1088,1077,1073,1091,1077,1090,1089,1103,32,84,111,109,98,66,111,100,121,46,32,1052,1086,1076,1077,1083,1080,32,1080,1075,1088,1086,1082,1086,1074,32,1085,1077,32,1084,1077,1085,1103,1102,1090,1089,1103,46,32,1047,1086,1084,1073,1080,32,1086,1073,1085,1086,1074,1083,1103,1102,1090,1089,1103,32,1087,1086,1089,1090,1077,1087,1077,1085,1085,1086,46"),
 ["Sandbox_ViewpointSizeMatters"]="Size Matters",
 ["Sandbox_ZombieMaxBodyShape"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMaxBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMaxHeight"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMaxHeight_tooltip"]=unicode("49,53,53,8211,49,57,53,32,1089,1084,46,32,70,117,110,32,109,111,100,101,58,32,97,110,121,32,110,111,110,45,110,101,103,97,116,105,118,101,32,104,101,105,103,104,116,32,105,110,32,99,109,46"),
 ["Sandbox_ZombieMaxMuscular"]=unicode("1052,1072,1082,1089,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMaxMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMinBodyShape"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMinBodyShape_tooltip"]="Body shape: -100 thin, 0 original, 100 fat. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["Sandbox_ZombieMinHeight"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1088,1086,1089,1090,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMinHeight_tooltip"]=unicode("49,53,53,8211,49,57,53,32,1089,1084,46,32,70,117,110,32,109,111,100,101,58,32,97,110,121,32,110,111,110,45,110,101,103,97,116,105,118,101,32,104,101,105,103,104,116,32,105,110,32,99,109,46"),
 ["Sandbox_ZombieMinMuscular"]=unicode("1052,1080,1085,1080,1084,1072,1083,1100,1085,1099,1081,32,1091,1088,1086,1074,1077,1085,1100,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,1079,1086,1084,1073,1080"),
 ["Sandbox_ZombieMinMuscular_tooltip"]="Muscular appearance: 0-100. Does not change Strength. Applies to new choices/assignments. Existing saved values are preserved. Single-player morphs only.",
 ["UI_VSM_Bigfoot"]="Bigfoot",
 ["UI_VSM_BigfootDescription"]="Your minimum height is 195 cm\nInventory size +15%\nAttack radius +20%\nStrength +3\nAdd perk \"All Thumbs\"\nNoise level +30%\nStealth -35%",
 ["UI_VSM_Control_BodyShapeFromWeight"]=unicode("1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1074,1077,1089,1072"),
 ["UI_VSM_Control_FunMode"]="Fun mode",
 ["UI_VSM_Control_HeightLimits"]=unicode("1051,1080,1084,1080,1090,1099,32,1088,1086,1089,1090,1072"),
 ["UI_VSM_Control_ItemsScaleWithHeight"]=unicode("1056,1072,1079,1084,1077,1088,32,1101,1082,1080,1087,1080,1088,1086,1074,1082,1080,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1088,1086,1089,1090,1072"),
 ["UI_VSM_Control_MuscleFromStrength"]=unicode("1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1089,1080,1083,1099"),
 ["UI_VSM_Control_ZombieTombBodies"]=unicode("1052,1086,1076,1077,1083,1080,32,84,111,109,98,8217,115,32,1076,1083,1103,32,1079,1086,1084,1073,1080"),
 ["UI_VSM_DuplicateVersions"]=unicode("86,105,101,119,112,111,105,110,116,32,83,105,122,101,32,77,97,116,116,101,114,115,58,32,1074,1082,1083,1102,1095,1077,1085,1099,32,1076,1074,1077,32,1074,1077,1088,1089,1080,1080,32,1084,1086,1076,1072,46,10,86,105,101,119,112,111,105,110,116,83,105,122,101,77,97,116,116,101,114,115,32,43,32,86,105,101,119,112,111,105,110,116,83,105,122,101,77,97,116,116,101,114,115,45,100,101,118,10,1054,1090,1082,1083,1102,1095,1080,1090,1077,32,1086,1076,1085,1091,32,1074,1077,1088,1089,1080,1102,32,1074,32,1089,1087,1080,1089,1082,1077,32,1084,1086,1076,1086,1074,32,1080,32,1085,1072,1089,1090,1088,1086,1081,1082,1072,1093,32,1089,1086,1093,1088,1072,1085,1077,1085,1080,1103,46,10,1055,1086,1083,1085,1086,1089,1090,1100,1102,32,1079,1072,1082,1088,1086,1081,1090,1077,32,1080,1075,1088,1091,32,1080,32,1079,1072,1087,1091,1089,1090,1080,1090,1077,32,1077,1105,32,1079,1072,1085,1086,1074,1086,46"),
 ["UI_VSM_Editor_Abdomen_Volume"]=unicode("1054,1073,1098,1105,1084,32,1078,1080,1074,1086,1090,1072"),
 ["UI_VSM_Editor_AdminHelp"]=unicode("1053,1072,1089,1090,1088,1086,1081,1082,1072,32,1084,1080,1088,1072,46,32,1042,32,1084,1091,1083,1100,1090,1080,1087,1083,1077,1077,1088,1077,32,1076,1086,1089,1090,1091,1087,1085,1072,32,1090,1086,1083,1100,1082,1086,32,1072,1076,1084,1080,1085,1080,1089,1090,1088,1072,1090,1086,1088,1091,32,1089,1077,1088,1074,1077,1088,1072,46"),
 ["UI_VSM_Editor_Ankle_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1097,1080,1082,1086,1083,1086,1090,1086,1082"),
 ["UI_VSM_Editor_Arms"]=unicode("1055,1083,1077,1095,1080,32,1080,32,1088,1091,1082,1080"),
 ["UI_VSM_Editor_BodyShapeFromWeight"]=unicode("1060,1086,1088,1084,1072,32,1087,1086,32,1074,1077,1089,1091"),
 ["UI_VSM_Editor_Breast"]=unicode("1043,1088,1091,1076,1100"),
 ["UI_VSM_Editor_Breast_Projection"]=unicode("1042,1099,1089,1090,1091,1087,1072,1085,1080,1077,32,1075,1088,1091,1076,1080"),
 ["UI_VSM_Editor_Breast_Volume"]=unicode("1056,1072,1079,1084,1077,1088,32,47,32,1086,1073,1098,1105,1084,32,1075,1088,1091,1076,1080"),
 ["UI_VSM_Editor_Breast_Width"]=unicode("1064,1080,1088,1080,1085,1072,32,1075,1088,1091,1076,1080,32,40,1084,1103,1075,1082,1080,1077,32,1090,1082,1072,1085,1080,41"),
 ["UI_VSM_Editor_Budget"]=unicode("1050,1072,1078,1076,1099,1081,32,1083,1086,1082,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088"),
 ["UI_VSM_Editor_BudgetHelp"]=unicode("1050,1072,1078,1076,1099,1081,32,1083,1086,1082,1072,1083,1100,1085,1099,1081,32,1087,1072,1088,1072,1084,1077,1090,1088,32,1085,1077,1079,1072,1074,1080,1089,1080,1084,1086,32,1084,1077,1085,1103,1077,1090,1089,1103,32,1086,1090,32,45,49,48,48,32,1076,1086,32,43,49,48,48,46,32,1048,1079,1084,1077,1085,1077,1085,1080,1077,32,1086,1076,1085,1086,1075,1086,32,1085,1077,32,1091,1084,1077,1085,1100,1096,1072,1077,1090,32,1086,1089,1090,1072,1083,1100,1085,1099,1077,46"),
 ["UI_VSM_Editor_Buttock_Projection"]=unicode("1042,1099,1089,1090,1091,1087,1072,1085,1080,1077,32,1103,1075,1086,1076,1080,1094"),
 ["UI_VSM_Editor_Buttock_Volume"]=unicode("1056,1072,1079,1084,1077,1088,32,47,32,1086,1073,1098,1105,1084,32,1103,1075,1086,1076,1080,1094"),
 ["UI_VSM_Editor_Buttock_Width"]=unicode("1064,1080,1088,1080,1085,1072,32,1103,1075,1086,1076,1080,1094"),
 ["UI_VSM_Editor_Calf_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1080,1082,1088"),
 ["UI_VSM_Editor_Chest_Depth"]=unicode("1043,1083,1091,1073,1080,1085,1072,32,1075,1088,1091,1076,1085,1086,1081,32,1082,1083,1077,1090,1082,1080"),
 ["UI_VSM_Editor_Chest_Width"]=unicode("1064,1080,1088,1080,1085,1072,32,1075,1088,1091,1076,1085,1086,1081,32,1082,1083,1077,1090,1082,1080"),
 ["UI_VSM_Editor_Close"]=unicode("1047,1072,1082,1088,1099,1090,1100"),
 ["UI_VSM_Editor_EnterHelp"]=unicode("1042,1074,1077,1076,1080,32,1094,1077,1083,1086,1077,32,1095,1080,1089,1083,1086,32,1080,32,1085,1072,1078,1084,1080,32,69,110,116,101,114,46"),
 ["UI_VSM_Editor_Forearm_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1087,1088,1077,1076,1087,1083,1077,1095,1080,1081"),
 ["UI_VSM_Editor_Height"]=unicode("1056,1086,1089,1090,32,40,1089,1084,41"),
 ["UI_VSM_Editor_HeightLimits"]=unicode("1051,1080,1084,1080,1090,1099,32,1088,1086,1089,1090,1072"),
 ["UI_VSM_Editor_Hip_Width"]=unicode("1064,1080,1088,1080,1085,1072,32,1090,1072,1079,1072"),
 ["UI_VSM_Editor_ItemsScaleWithHeight"]=unicode("1052,1072,1089,1096,1090,1072,1073,32,1101,1082,1080,1087,1080,1088,1086,1074,1082,1080"),
 ["UI_VSM_Editor_Legs"]=unicode("1053,1086,1075,1080"),
 ["UI_VSM_Editor_Model"]=unicode("1052,1086,1076,1077,1083,1100,32,1090,1077,1083,1072"),
 ["UI_VSM_Editor_Muscle"]=unicode("1052,1091,1089,1082,1091,1083,1072,1090,1091,1088,1072"),
 ["UI_VSM_Editor_MuscleFromStrength"]=unicode("1052,1091,1089,1082,1091,1083,1099,32,1087,1086,32,1089,1080,1083,1077"),
 ["UI_VSM_Editor_Neck"]=unicode("1064,1077,1103"),
 ["UI_VSM_Editor_Neck_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1096,1077,1080"),
 ["UI_VSM_Editor_Open"]="Size and shape",
 ["UI_VSM_Editor_Original"]=unicode("1054,1088,1080,1075,1080,1085,1072,1083,1100,1085,1086,1077"),
 ["UI_VSM_Editor_Pelvis"]=unicode("1058,1072,1079,32,1080,32,1103,1075,1086,1076,1080,1094,1099"),
 ["UI_VSM_Editor_Reset"]=unicode("1057,1073,1088,1086,1089"),
 ["UI_VSM_Editor_ResetAll"]=unicode("1057,1073,1088,1086,1089,1080,1090,1100,32,1074,1085,1077,1096,1085,1086,1089,1090,1100"),
 ["UI_VSM_Editor_Shape"]=unicode("1058,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077"),
 ["UI_VSM_Editor_Shoulder_Volume"]=unicode("1054,1073,1098,1105,1084,32,1087,1083,1077,1095,32,47,32,1076,1077,1083,1100,1090"),
 ["UI_VSM_Editor_StrengthHelp"]=unicode("1056,1072,1089,1089,1095,1080,1090,1099,1074,1072,1077,1090,1089,1103,32,1087,1086,32,1089,1080,1083,1077,46,32,1042,1099,1082,1083,1102,1095,1080,32,1079,1072,1074,1080,1089,1080,1084,1086,1089,1090,1100,32,1086,1090,32,1089,1080,1083,1099,32,1076,1083,1103,32,1088,1091,1095,1085,1086,1075,1086,32,1074,1099,1073,1086,1088,1072,46"),
 ["UI_VSM_Editor_Thigh_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1073,1105,1076,1077,1088"),
 ["UI_VSM_Editor_Torso"]=unicode("1058,1086,1088,1089"),
 ["UI_VSM_Editor_Unavailable"]=unicode("1053,1077,1076,1086,1089,1090,1091,1087,1085,1086,32,1076,1083,1103,32,1087,1077,1088,1089,1086,1085,1072,1078,1072,32,1080,1083,1080,32,1086,1075,1088,1072,1085,1080,1095,1077,1085,1080,1103,32,1085,1077,1089,1086,1074,1084,1077,1089,1090,1080,1084,1099,46"),
 ["UI_VSM_Editor_Undo"]=unicode("1054,1090,1084,1077,1085,1080,1090,1100,32,1089,1073,1088,1086,1089"),
 ["UI_VSM_Editor_UpperArm_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1087,1083,1077,1095,1072,58,32,1073,1080,1094,1077,1087,1089,32,1080,32,1090,1088,1080,1094,1077,1087,1089"),
 ["UI_VSM_Editor_View1"]=unicode("1057,1087,1077,1088,1077,1076,1080"),
 ["UI_VSM_Editor_View2"]=unicode("1057,1073,1086,1082,1091"),
 ["UI_VSM_Editor_View3"]=unicode("1057,1079,1072,1076,1080"),
 ["UI_VSM_Editor_Waist_Depth"]=unicode("1043,1083,1091,1073,1080,1085,1072,32,1090,1072,1083,1080,1080"),
 ["UI_VSM_Editor_Waist_Width"]=unicode("1064,1080,1088,1080,1085,1072,32,1090,1072,1083,1080,1080"),
 ["UI_VSM_Editor_WeightHelp"]=unicode("1056,1072,1089,1089,1095,1080,1090,1099,1074,1072,1077,1090,1089,1103,32,1087,1086,32,1074,1077,1089,1091,46,32,1042,1099,1082,1083,1102,1095,1080,32,1079,1072,1074,1080,1089,1080,1084,1086,1089,1090,1100,32,1086,1090,32,1074,1077,1089,1072,32,1076,1083,1103,32,1088,1091,1095,1085,1086,1075,1086,32,1074,1099,1073,1086,1088,1072,46"),
 ["UI_VSM_Editor_Wrist_Size"]=unicode("1054,1073,1093,1074,1072,1090,32,1079,1072,1087,1103,1089,1090,1080,1081"),
 ["UI_VSM_Editor_ZombieTombBodies"]=unicode("1047,1086,1084,1073,1080,32,84,111,109,98,8217,115"),
 ["UI_VSM_Height"]="Height",
 ["UI_VSM_ModOrderError"]=unicode("1053,1077,32,1091,1076,1072,1083,1086,1089,1100,32,1086,1090,1082,1088,1099,1090,1100,32,1087,1086,1088,1103,1076,1086,1082,32,1079,1072,1075,1088,1091,1079,1082,1080,46,32,1057,1087,1080,1089,1086,1082,32,1084,1086,1076,1086,1074,32,1074,1086,1089,1089,1090,1072,1085,1086,1074,1083,1077,1085,46,10,1055,1086,1076,1088,1086,1073,1085,1086,1089,1090,1080,32,1079,1072,1087,1080,1089,1072,1085,1099,32,1074,32,99,111,110,115,111,108,101,46,116,120,116,46"),
 ["UI_VSM_ModOrderMissing"]=unicode("1055,1086,1088,1103,1076,1086,1082,32,1079,1072,1075,1088,1091,1079,1082,1080,32,1085,1077,1076,1086,1089,1090,1091,1087,1077,1085,58,32,1085,1077,1090,32,1079,1072,1087,1080,1089,1077,1081,32,1076,1083,1103,32,1101,1090,1080,1093,32,77,111,100,32,73,68,46,10,1059,1089,1090,1072,1085,1086,1074,1080,1090,1077,32,1085,1077,1076,1086,1089,1090,1072,1102,1097,1080,1077,32,1084,1086,1076,1099,32,1080,1083,1080,32,1080,1089,1087,1088,1072,1074,1100,1090,1077,32,1089,1087,1080,1089,1086,1082,32,1089,1086,1093,1088,1072,1085,1077,1085,1080,1103,46,10,1052,1086,1076,1099,32,1085,1077,32,1073,1099,1083,1080,32,1091,1076,1072,1083,1077,1085,1099,46"),
 ["UI_VSM_Pocket"]="Pocket-sized",
 ["UI_VSM_PocketDescription"]="Your maximum height is 163 cm.\nAdd perk \"Dextrous\"\nStealth +30%\nNoise level -40%\nInventory size -10%\nAttack radius -15%\nStrength -2",
 ["UI_VSM_StrengthMuscle"]=unicode("1059,1088,1086,1074,1077,1085,1100,32,1089,1080,1083,1099,32,48,8211,49,48,32,1079,1072,1076,1072,1105,1090,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1091,32,48,8211,49,48,48,32,1074,32,1087,1088,1077,1076,1077,1083,1072,1093,32,1087,1077,1089,1086,1095,1085,1080,1094,1099,46,32,1057,1072,1084,32,1085,1072,1074,1099,1082,32,1089,1080,1083,1099,32,1085,1077,32,1084,1077,1085,1103,1077,1090,1089,1103,46,32,1042,1099,1082,1083,1102,1095,1077,1085,1080,1077,32,1074,1086,1079,1074,1088,1072,1097,1072,1077,1090,32,1088,1091,1095,1085,1086,1081,32,1074,1099,1073,1086,1088,46"),
 ["UI_VSM_WeightShape"]=unicode("1042,32,1080,1075,1088,1077,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1077,32,1079,1072,1074,1080,1089,1080,1090,32,1086,1090,32,1074,1077,1089,1072,46,32,1056,1091,1095,1085,1086,1081,32,1074,1099,1073,1086,1088,32,1089,1086,1093,1088,1072,1085,1103,1077,1090,1089,1103,32,1085,1072,32,1089,1083,1091,1095,1072,1081,32,1086,1090,1082,1083,1102,1095,1077,1085,1080,1103,32,1088,1077,1078,1080,1084,1072,46"),
},
}
fallback.EN["Sandbox_ZombiesEnabled"]="Enable Size Matter for zombies"
fallback.EN["Sandbox_ZombiesEnabled_tooltip"]="Requires a full game/server restart. Disables zombie proportions, body and clothing deformation, scaling and custom corpse appearance. Players and their corpses remain enabled. Existing saved zombie proportions are ignored while disabled."
fallback.EN["Sandbox_ZombieDiversity"]="Zombie diversity"
fallback.EN["Sandbox_ZombieDiversity_tooltip"]="Requires a full game/server restart. Limits the TOTAL number of height/body shape/muscularity combinations, shared by both sexes within your ranges. Limited modes replace old individual zombie values. Profession-based bodies apply only in Unlimited. Unlimited preserves the previous assignment system. Fewer variants reduce geometry calculations and cache pressure; animation and drawing costs remain."
fallback.EN["Sandbox_ZombieDiversity_option1"]="Low - up to 5 combinations"
fallback.EN["Sandbox_ZombieDiversity_option2"]="Medium - up to 20 combinations"
fallback.EN["Sandbox_ZombieDiversity_option3"]="High - up to 50 combinations"
fallback.EN["Sandbox_ZombieDiversity_option4"]="Unlimited - legacy behavior"
fallback.RU["Sandbox_ZombiesEnabled"]=unicode("1042,1082,1083,1102,1095,1080,1090,1100,32,83,105,122,101,32,77,97,116,116,101,114,32,1076,1083,1103,32,1079,1086,1084,1073,1080")
fallback.RU["Sandbox_ZombiesEnabled_tooltip"]=unicode("1053,1091,1078,1077,1085,32,1087,1086,1083,1085,1099,1081,32,1087,1077,1088,1077,1079,1072,1087,1091,1089,1082,32,1080,1075,1088,1099,47,1089,1077,1088,1074,1077,1088,1072,46,32,1054,1090,1082,1083,1102,1095,1072,1077,1090,32,1087,1088,1086,1087,1086,1088,1094,1080,1080,44,32,1076,1077,1092,1086,1088,1084,1072,1094,1080,1102,32,1090,1077,1083,1072,32,1080,32,1086,1076,1077,1078,1076,1099,44,32,1084,1072,1089,1096,1090,1072,1073,1080,1088,1086,1074,1072,1085,1080,1077,32,1080,32,1074,1085,1077,1096,1085,1086,1089,1090,1100,32,1090,1088,1091,1087,1086,1074,32,1079,1086,1084,1073,1080,46,32,1048,1075,1088,1086,1082,1080,32,1080,32,1080,1093,32,1090,1088,1091,1087,1099,32,1087,1088,1086,1076,1086,1083,1078,1072,1102,1090,32,1086,1073,1088,1072,1073,1072,1090,1099,1074,1072,1090,1100,1089,1103,46,32,1057,1086,1093,1088,1072,1085,1105,1085,1085,1099,1077,32,1087,1088,1086,1087,1086,1088,1094,1080,1080,32,1079,1086,1084,1073,1080,32,1080,1075,1085,1086,1088,1080,1088,1091,1102,1090,1089,1103,44,32,1087,1086,1082,1072,32,1086,1073,1088,1072,1073,1086,1090,1082,1072,32,1074,1099,1082,1083,1102,1095,1077,1085,1072,46")
fallback.RU["Sandbox_ZombieDiversity"]=unicode("1056,1072,1079,1085,1086,1086,1073,1088,1072,1079,1080,1077,32,1079,1086,1084,1073,1080")
fallback.RU["Sandbox_ZombieDiversity_tooltip"]=unicode("1053,1091,1078,1077,1085,32,1087,1086,1083,1085,1099,1081,32,1087,1077,1088,1077,1079,1072,1087,1091,1089,1082,32,1080,1075,1088,1099,47,1089,1077,1088,1074,1077,1088,1072,46,32,1054,1075,1088,1072,1085,1080,1095,1080,1074,1072,1077,1090,32,1054,1041,1065,1045,1045,32,1095,1080,1089,1083,1086,32,1089,1086,1095,1077,1090,1072,1085,1080,1081,32,1088,1086,1089,1090,1072,44,32,1090,1077,1083,1086,1089,1083,1086,1078,1077,1085,1080,1103,32,1080,32,1084,1091,1089,1082,1091,1083,1072,1090,1091,1088,1099,32,1076,1083,1103,32,1086,1073,1086,1080,1093,32,1087,1086,1083,1086,1074,32,1074,32,1079,1072,1076,1072,1085,1085,1099,1093,32,1076,1080,1072,1087,1072,1079,1086,1085,1072,1093,46,32,1054,1075,1088,1072,1085,1080,1095,1077,1085,1085,1099,1077,32,1088,1077,1078,1080,1084,1099,32,1079,1072,1084,1077,1085,1103,1102,1090,32,1087,1088,1077,1078,1085,1080,1077,32,1080,1085,1076,1080,1074,1080,1076,1091,1072,1083,1100,1085,1099,1077,32,1079,1085,1072,1095,1077,1085,1080,1103,32,1079,1086,1084,1073,1080,46,32,1055,1088,1086,1092,1077,1089,1089,1080,1080,32,1091,1095,1080,1090,1099,1074,1072,1102,1090,1089,1103,32,1090,1086,1083,1100,1082,1086,32,1074,32,85,110,108,105,109,105,116,101,100,46,32,85,110,108,105,109,105,116,101,100,32,1089,1086,1093,1088,1072,1085,1103,1077,1090,32,1087,1088,1077,1078,1085,1080,1081,32,1072,1083,1075,1086,1088,1080,1090,1084,46,32,1052,1077,1085,1100,1096,1077,32,1074,1072,1088,1080,1072,1085,1090,1086,1074,32,1089,1085,1080,1078,1072,1077,1090,32,1088,1072,1089,1095,1105,1090,1099,32,1075,1077,1086,1084,1077,1090,1088,1080,1080,32,1080,32,1085,1072,1075,1088,1091,1079,1082,1091,32,1085,1072,32,1082,1101,1096,59,32,1089,1090,1086,1080,1084,1086,1089,1090,1100,32,1072,1085,1080,1084,1072,1094,1080,1081,32,1080,32,1086,1090,1088,1080,1089,1086,1074,1082,1080,32,1086,1089,1090,1072,1105,1090,1089,1103,46")
fallback.RU["Sandbox_ZombieDiversity_option1"]=unicode("76,111,119,32,8212,32,1076,1086,32,53,32,1089,1086,1095,1077,1090,1072,1085,1080,1081")
fallback.RU["Sandbox_ZombieDiversity_option2"]=unicode("77,101,100,105,117,109,32,8212,32,1076,1086,32,50,48,32,1089,1086,1095,1077,1090,1072,1085,1080,1081")
fallback.RU["Sandbox_ZombieDiversity_option3"]=unicode("72,105,103,104,32,8212,32,1076,1086,32,53,48,32,1089,1086,1095,1077,1090,1072,1085,1080,1081")
fallback.RU["Sandbox_ZombieDiversity_option4"]=unicode("85,110,108,105,109,105,116,101,100,32,8212,32,1087,1088,1077,1078,1085,1080,1081,32,1088,1077,1078,1080,1084")
local function russian()
 if Translator and Translator.getLanguage then
  local ok,name=pcall(function() return Translator.getLanguage():name() end)
  return ok and name=='RU'
 end
 return false
end
function M.get(key,...)
 local value=getText and getText(key,...)
 if type(value)=='string' and tostring(key):match('^[Ss][Aa][Nn][Dd][Bb][Oo][Xx]_') then
  local clean=value:gsub('^%*',''):gsub('^Sandbox_',''):gsub('^SANDBOX_','')
  local raw=tostring(key):gsub('^Sandbox_',''):gsub('^SANDBOX_','')
  if clean==raw or clean:match('^Sandbox_') or clean:match('^SANDBOX_') then value=nil
  else value=clean end
 end
 if type(value)=='string' and value~=key and value~='*'..key then return value end
 local lang=russian() and 'RU' or 'EN'
 local text=fallback[lang][key] or fallback.EN[key]
 if text then return text end
 if not tostring(key):match('^UI_VSM_') and not tostring(key):match('^Sandbox_') and not tostring(key):match('^SANDBOX_') then return key end
 return tostring(key):gsub('^Sandbox_',''):gsub('^SANDBOX_',''):gsub('^UI_',''):gsub('^VSM_?',''):gsub('_',' ')
end
return M
