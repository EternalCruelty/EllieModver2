require 'VSMMorphCreation'
local D=require 'VSMDetails'
local P=require 'VSMMorphPolicy'
local T=require 'VSMTraits'
local pending
local save=CharacterCreationMain.saveBuildStep2
local write=CharacterCreationMain.writeSaveFile
function CharacterCreationMain.writeSaveFile(builds)
 if pending and type(builds[pending.name])=='string' then
  builds[pending.name]=builds[pending.name]:gsub('VSMBody1=[^;]*;','')..pending.value
 end
 return write(builds)
end
function CharacterCreationMain:saveBuildStep2(button,...)
 local previous=pending
 if button.internal~='CANCEL' and self.vsmHeight and self.vsmShape and self.vsmMuscle then
  pending={name=button.parent.entry:getText(),value='VSMBody1='..table.concat({
   self.vsmHeight:getCurrentValue(),self.vsmManualShape or self.vsmShape:getCurrentValue(),
   self.vsmManualMuscle or self.vsmMuscle:getCurrentValue(),
   self.vsmBodyModel.selected==2 and 'tomb' or 'original',D.normalize(self.vsmDetails)},'|')..';'}
 end
 local ok,result=pcall(save,self,button,...)
 pending=previous
 if not ok then error(result) end
 return result
end
local load=CharacterCreationMain.loadOutfit
function CharacterCreationMain:loadOutfit(box)
 load(self,box)
 local name=box.options[box.selected]
 if not name or not self.vsmHeight then return end
 local build=CharacterCreationMain.readSavedOutfitFile()[name]
 if type(build)~='string' then return end
 local h,s,m,model,details=build:match('VSMBody1=(%d+)|(%-?%d+)|(%d+)|(%a+)|([^;]*);')
 h,s,m=tonumber(h),tonumber(s),tonumber(m)
 if not h or h>2147483646 or not P.valid(s,-100,100) or not P.valid(m,0,100)
  or (model~='original' and model~='tomb') then return end
 local lo,hi=T.editorRange()
 if lo then self.vsmHeight:setCurrentValue(math.max(lo,math.min(hi,h))) end
 self.vsmManualShape=nil;self.vsmManualMuscle=nil
 P.slider(self.vsmShape,'BodyShape',s);P.slider(self.vsmMuscle,'Muscular',m)
 self.vsmDetails=D.normalize(details)
 self.vsmBodyModel.selected=model=='tomb' and #self.vsmBodyModel.options>1 and 2 or 1
 VSMMorphCreation.preview(self)
 VSMMorphCreation.bodyPreview(self)
end
