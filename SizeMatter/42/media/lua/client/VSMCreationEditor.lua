require 'VSMMorphCreation'
local E=require 'VSMEditorPanel'
local D=require 'VSMDetails'
local W=require 'VSMWeightPolicy'
local S=require 'VSMStrengthPolicy'
local Traits=require 'VSMTraits'
local Policy=require 'VSMMorphPolicy'
local old=CharacterCreationMain.createNameAndGender
function CharacterCreationMain:createNameAndGender()
 old(self)
 for _,control in ipairs({self.vsmHeightLabel,self.vsmHeight,self.vsmShape,self.vsmMuscle}) do control:setVisible(false) end
 for _,label in ipairs(self.vsmLegacyLabels or {}) do label:setVisible(label==self.vsmBodyModelLabel) end
 self.yOffset=self.vsmEditorStartY or self.yOffset
 local h=self.genderCombo:getHeight()
 -- Keep the body choice visible on the main creation screen, above the
 -- detailed editor button. Both controls use the same selection and preview.
 self.vsmBodyModelLabel:setName(E.text('Model'))
 self.vsmBodyModelLabel:setY(self.yOffset)
 self.vsmBodyModel:setY(self.yOffset)
 self.vsmBodyModel:setVisible(true)
 self.vsmBodyModel.options[1]=E.text('Original')
 self.yOffset=self.yOffset+h+8
 local button=ISButton:new(0,self.yOffset,160,h,E.text('Open'),self,function(panel)
  if panel.vsmEditor then panel.vsmEditor:setVisible(not panel.vsmEditor:getIsVisible());return end
  local width=math.min(440,panel.width*.38)
  local editor=E:new(8,50,width,math.max(240,panel.height-115))
  editor.adapter={get=function()
   local lo,hi=Traits.editorRange()
   local shapeLo,shapeHi=Policy.range("Character","BodyShape");local muscleLo,muscleHi=Policy.range("Character","Muscular")
   return {height=panel.vsmHeight:getCurrentValue(),shape=panel.vsmShape:getCurrentValue(),muscle=panel.vsmMuscle:getCurrentValue(),
    bodyModel=panel.vsmBodyModel.selected==2 and 'tomb' or 'original',details=panel.vsmDetails or D.ZERO,minHeight=lo,maxHeight=hi,
    shapeLo=shapeLo,shapeHi=shapeHi,muscleLo=muscleLo,muscleHi=muscleHi,weightMode=W.enabled(),strengthMode=S.enabled()}
  end,set=function(v)
   if v.height then local lo,hi=Traits.editorRange();if lo then panel.vsmHeight:setCurrentValue(math.max(lo,math.min(hi,v.height))) end end
   if v.shape and not W.enabled() then Policy.slider(panel.vsmShape,'BodyShape',v.shape) end
   if v.muscle and not S.enabled() then Policy.slider(panel.vsmMuscle,'Muscular',v.muscle) end
   if v.bodyModel then panel.vsmBodyModel.selected=v.bodyModel=='tomb' and #panel.vsmBodyModel.options>1 and 2 or 1 end
   if v.details then panel.vsmDetails=D.normalize(v.details) end
   VSMMorphCreation.preview(panel)
   if v.bodyModel then VSMMorphCreation.bodyPreview(panel) end
  end}
  editor:initialise();editor:instantiate();panel:addChild(editor);panel.vsmEditor=editor
  local close=ISButton:new(width-90,8,82,28,E.text('Close'),panel,function(p) p.vsmEditor:setVisible(false) end)
  close:initialise();close:instantiate();editor:addChild(close)
  -- Close control stays above the scroll region in the parent screen.
  editor:removeChild(close);panel:addChild(close);panel.vsmEditorClose=close;close:setX(width-82);close:setY(18)
 end)
 button:initialise();button:instantiate();self.characterPanel:addChild(button)
 table.insert(self.characterPanel.comboResizeTable,button);table.insert(self.characterPanel.repos3Table,button)
 self.yOffset=button:getBottom()+8
end
local update=CharacterCreationMain.update
function CharacterCreationMain:update()
 update(self)
 if self.vsmEditor then
  self.vsmEditor:setHeight(math.max(240,self.height-115));self.vsmEditorClose:setVisible(self.vsmEditor:getIsVisible())
 end
end
