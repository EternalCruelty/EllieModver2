local getText=require('VSMText').get
require 'ISUI/ISPanel'
require 'ISUI/ISTickBox'
require 'ISUI/ISUI3DModel'
require 'XpSystem/ISUI/ISCharacterInfoWindow'
local E=require 'VSMEditorPanel'
local C=require 'VSMControls'
local P=require 'VSMPolicy'
local D=require 'VSMDetails'
local Body=require 'VSMPlayerBody'
local Morph=require 'VSMMorphPolicy'
local W=require 'VSMWeightPolicy'
local S=require 'VSMStrengthPolicy'
local T=require 'VSMEditorTransport'
local Panel=ISPanel:derive('VSMSizeShapeTab')
-- Keep invalidation even while the tab is hidden; coalesce events until update.
local clothingRevision=setmetatable({}, {__mode='k'})
Events.OnClothingUpdated.Add(function(character)
 if character then clothingRevision[character]=(clothingRevision[character] or 0)+1 end
end)
local order={'MuscleFromStrength','BodyShapeFromWeight','HeightLimits','ItemsScaleWithHeight','ZombieTombBodies'}
function Panel:player() return getSpecificPlayer(self.playerNum) end
function Panel:state()
 local player=self:player();local d=player and player:getModData() or {};local lo,hi=C.heightRange(player)
 local shapeLo,shapeHi=Morph.range('Character','BodyShape');local muscleLo,muscleHi=Morph.range('Character','Muscular')
 local pending=T.pending[player];local values=pending and pending.values or {}
 return {height=values.height or d[P.KEY] or 175,shape=W.enabled() and (d.VSM_BodyShape or 0) or Morph.character(values.shape or d.VSM_BodyShape,"BodyShape"),muscle=S.enabled() and (d.VSM_Muscular or 0) or Morph.character(values.muscle or d.VSM_Muscular,"Muscular"),
 details=values.details or d[D.KEY] or D.ZERO,bodyModel=values.bodyModel or d.VSM_BodyModel or (Body.available() and "tomb" or "original"),minHeight=lo,maxHeight=hi,
 shapeLo=shapeLo,shapeHi=shapeHi,muscleLo=muscleLo,muscleHi=muscleHi,weightMode=W.enabled(),strengthMode=S.enabled(),dead=not player or player:isDead()}
end
function Panel:initialise()
 ISPanel.initialise(self)
 self.editor=E:new(0,0,340,400);self.editor.adapter={get=function() return self:state() end,set=function(v) T.edit(self:player(),v) end}
 self.editor:initialise();self:addChild(self.editor)
 self.avatar=ISUI3DModel:new(350,10,210,300);self.avatar:initialise();self.avatar:instantiate();self:addChild(self.avatar)
 -- Switching the body invalidates the animation palette. The world may be
 -- paused while this editor is open, but its private preview must rebuild poses.
 self.avatar:setAnimateWhilePaused(true)
 self.avatar:setState('idle')
 self.checks={}
 for _,key in ipairs(order) do
  local box=ISTickBox:new(350,320,240,24,'',self,function(target,index,value)
   local p=target:player();if not p or not C.admin(p) then return end
   if isClient() then sendClientCommand(p,P.MODULE,'optionControls',{protocol=2,key=key,value=value})
   else C.saveOption(key,value);C.items(p);if key=='HeightLimits' and value then for i=0,getNumActivePlayers()-1 do C.enforceHeight(getSpecificPlayer(i)) end end end
  end)
  box:initialise();box:instantiate();box:addOption(E.text(key));box.tooltip=getText('UI_VSM_Control_'..key)..' — '..E.text('AdminHelp');self:addChild(box);self.checks[key]=box
 end
 self.views={}
 for i,dir in ipairs({'S','E','N'}) do
  local button=ISButton:new(0,0,62,24,E.text('View'..i),self,function(p) if p.avatar.setDirection then p.avatar:setDirection(IsoDirections[dir]) end end)
  button:initialise();button:instantiate();self:addChild(button);self.views[i]=button
 end
 self.zoom=1
 for i,sign in ipairs({-1,1}) do
  local button=ISButton:new(0,0,28,24,sign<0 and '-' or '+',self,function(p)
   p.zoom=math.max(.7,math.min(1.6,p.zoom+sign*.1));if p.avatar.setZoom then p.avatar:setZoom(p.zoom) end
  end);button:initialise();button:instantiate();self:addChild(button);self.views[i+3]=button
 end
end
function Panel:update()
 local player=self:player();if not player then return end
 local state=self:state()
 if self.boundPlayer~=player then self.boundPlayer=player;self.editor.undo=nil end
 local readyState=VSMPlayerBodyState or {}
 local ready=player:isFemale() and readyState.readyFemale or not player:isFemale() and readyState.readyMale
 local signature=tostring(player)..':'..tostring(player:isFemale())..':'..tostring(state.bodyModel)..':'..tostring(ready)
 local revision=clothingRevision[player] or 0
 if signature~=self.avatarSignature or revision~=self.avatarClothingRevision then
  self.avatar.vsmBodyModel=state.bodyModel
  self.avatar:setCharacter(player);self.avatarSignature=signature
  self.avatarClothingRevision=revision
 end
 self.avatar.vsmHeightCm=state.height;self.avatar.vsmBodyShape=state.shape;self.avatar.vsmMuscular=state.muscle
 self.avatar.vsmDetails=state.details;self.avatar.vsmMorphFemale=player:isFemale()
 local options=C.snapshot()
 for key,box in pairs(self.checks) do box:setSelected(1,options[key]);box.enable=not state.dead and C.admin(player) end
end
function Panel:prerender()
 ISPanel.prerender(self)
 local tabs=self.parent;local win=tabs and tabs.parent
 if win and not self.vsmEmbedded then
  win:setWidth(math.max(win:getWidth(),660));win:setHeight(math.max(win:getHeight(),540))
  tabs:setWidth(win:getWidth());tabs:setHeight(win:getHeight()-win:titleBarHeight()-win:resizeWidgetHeight())
  self:setWidth(tabs:getWidth());self:setHeight(tabs:getHeight()-tabs.tabHeight)
 end
 local left=math.floor(self.width*.51);local right=left+12;local w=self.width-right-12
 self.editor:setWidth(left);self.editor:setHeight(self.height)
 local line=math.max(28,getTextManager():getFontHeight(UIFont.Small)+10)
 local h=math.max(120,self.height-5*line-60);self.avatar:setX(right);self.avatar:setWidth(w);self.avatar:setHeight(h)
 for i,b in ipairs(self.views) do b:setX(right+(i-1)*math.floor(w/5));b:setY(h+12);b:setWidth(math.floor(w/5)-3) end
 for i,key in ipairs(order) do local b=self.checks[key];b:setX(right);b:setY(h+44+(i-1)*line);b:setWidth(w) end
end
local old=ISCharacterInfoWindow.createChildren
function ISCharacterInfoWindow:createChildren()
 old(self)
 if self.vsmSizeShape then return end
 local ok,err=pcall(function()
  local panel=Panel:new(0,0,660,500);panel.playerNum=self.playerNum;panel:initialise()
  self.panel:addView('Size and shape',panel);self.vsmSizeShape=panel
  local row=table.remove(self.panel.viewList);local index=1
  for i,v in ipairs(self.panel.viewList) do if v.view==self.charScreen then index=i+1;break end end
  table.insert(self.panel.viewList,index,row);for i,v in ipairs(self.panel.viewList) do v.id=i end
 end)
 if not ok then print('[VSM] Appearance editor could not open: '..tostring(err)) end
end
return Panel
