local getText=require('VSMText').get
require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'ISUI/ISLabel'
require 'ISUI/ISTextEntryBox'
require 'ISUI/ISComboBox'
require 'RadioCom/ISUIRadio/ISSliderPanel'
local D=require 'VSMDetails'
local Body=require 'VSMPlayerBody'
local E=ISPanel:derive('VSMEditorPanel')
-- This panel overlays vanilla appearance controls. Consume pointer events so
-- adjusting proportions cannot also open a hair/clothing combo behind it.
function E:onMouseDown() return true end
function E:onMouseUp() return true end
function E:onMouseMove() return true end
function E:onRightMouseDown() return true end
function E:onRightMouseUp() return true end
local Slider=ISSliderPanel:derive('VSMEditorSlider')
function Slider:finishDrag()
 local value=self.pendingValue
 self.pendingValue=nil
 self.lastDragUpdate=nil
 if value~=nil and not self.disabled then self.applyValue(value) end
end
function Slider:onMouseDown(x,y)
 if not self.disabled then
  self:setCapture(true)
  ISSliderPanel.onMouseDown(self,x,y)
 end
 return true
end
function Slider:onMouseMove(x,y)
 ISSliderPanel.onMouseMove(self,x,y)
 return true
end
function Slider:onMouseUp(x,y)
 self:setCapture(false)
 ISSliderPanel.onMouseUp(self,x,y)
 self:finishDrag()
 return true
end
function Slider:onMouseUpOutside(x,y)
 self:setCapture(false)
 ISSliderPanel.onMouseUpOutside(self,x,y)
 self:finishDrag()
 return true
end
local function tr(key) return getText('UI_VSM_Editor_'..key) end
E.text=tr
local groups={{'Torso',{5,6,8,9,10}},{'Breast',{7,17,18}},{'Arms',{1,2,3,4}}, {'Pelvis',{11,12,19,20}},{'Legs',{13,14,15}},{'Neck',{16}}}
local function child(p,w) w:initialise();w:instantiate();p:addChild(w);return w end
function E:button(text,callback) return child(self,ISButton:new(0,0,70,self.rowHeight,text,self,callback)) end
function E:initialise()
 ISPanel.initialise(self)
end
function E:createChildren()
 self.rowHeight=math.max(24,getTextManager():getFontHeight(UIFont.Small)+8)
 self.backgroundColor={r=.08,g=.09,b=.11,a=.96};self.borderColor={r=.22,g=.26,b=.29,a=1}
 self.rows={};self.headers={};self.expanded={};self.fields={}
 self:addScrollBars();self:setScrollChildren(true)
 self.model=child(self,ISComboBox:new(0,0,150,self.rowHeight,self,function(p)
  if not p.refreshing then p:commit({bodyModel=p.model.selected==2 and 'tomb' or 'original'}) end
 end));self.model:addOption(tr('Original'));if Body.available() then self.model:addOption("Tomb's") end
 self.modelLabel=child(self,ISLabel:new(0,0,self.rowHeight,tr('Model'),1,1,1,1,UIFont.Small,true))
 self:row('height',tr('Height'),nil,1,2147483646)
 self:row('shape',tr('Shape'),nil,-100,100)
 self:row('muscle',tr('Muscle'),nil,0,100)
 self.budget=child(self,ISLabel:new(0,0,self.rowHeight,'',.65,.85,.8,1,UIFont.Small,true))
 self.budget.tooltip=tr('BudgetHelp')
 for _,g in ipairs(groups) do
  local id=g[1]
  local header=self:button('+ '..tr(id),function(p) p.expanded[id]=not p.expanded[id];p:layout() end)
  header.group=id;self.headers[id]=header
  local reset=self:button(tr('Reset'),function(p)
   local values=D.decode(p.adapter.get().details);for _,i in ipairs(g[2]) do values[i]=0 end;p:commit({details=D.encode(values)})
  end);header.reset=reset
  for _,i in ipairs(g[2]) do self:row(i,tr(D.parameters[i].id),id,-100,100) end
 end
 self.reset=self:button(tr('ResetAll'),function(p)
  local current=p.adapter.get();p.undo={height=current.height,shape=current.shape,muscle=current.muscle,bodyModel=current.bodyModel,details=current.details}
  p:commit({height=175,shape=0,muscle=0,details=D.ZERO})
 end)
 self.undoButton=self:button(tr('Undo'),function(p) if p.undo then p:commit(p.undo);p.undo=nil end end)
 self:layout()
end
function E:commit(values)
 if self.refreshing or not self.adapter then return end
 self.adapter.set(values)
end
function E:row(id,title,group,lo,hi)
 local row={id=id,group=group,lo=lo,hi=hi};self.rows[#self.rows+1]=row;self.fields[id]=row
 row.label=child(self,ISLabel:new(0,0,self.rowHeight,title,1,1,1,1,UIFont.Small,true))
 row.entry=child(self,ISTextEntryBox:new('',0,0,60,self.rowHeight));row.entry:setOnlyNumbers(lo>=0)
 local function apply(value)
  if type(id)=='number' then self:commit({details=D.change(self.adapter.get().details,id,value)}) else self:commit({[id]=value}) end
 end
 row.entry.onCommandEntered=function(entry)
  local text=entry:getText();local n=tonumber(text)
  if n and n==n and text:match('^%-?%d+$') and n>=row.lo and n<=row.hi then apply(n) else entry:setText(tostring(row.value or 0)) end
 end
 if id~='height' then
  row.slider=child(self,Slider:new(0,0,160,20,self,function(p,value)
   if p.refreshing then return end
   local slider=row.slider
   if slider and slider.dragInside then
    local now=getTimestampMs()
    if slider.lastDragUpdate and now-slider.lastDragUpdate<100 then slider.pendingValue=value;return end
    slider.lastDragUpdate=now
    slider.pendingValue=nil
   end
   apply(value)
  end))
  row.slider.applyValue=apply
  row.slider:setValues(lo,hi,1,10,true)
 end
 row.reset=self:button(tr('Reset'),function() apply(id=='height' and 175 or 0) end)
 return row
end
function E:layout()
 if not self.model then return end
 local w=self.width-30;local y=10;local h=self.rowHeight
 self.modelLabel:setX(12);self.modelLabel:setY(y);self.model:setX(math.max(110,w-150));self.model:setY(y);y=y+h+8
 local function place(row)
  local visible=not row.group or self.expanded[row.group]==true
  for _,c in ipairs({row.label,row.entry,row.reset}) do c:setVisible(visible) end
  if row.slider then row.slider:setVisible(visible) end
  if not visible then return end
  row.label:setX(12);row.label:setY(y)
  row.entry:setX(w-130);row.entry:setY(y+h)
  row.reset:setX(w-64);row.reset:setY(y+h);row.reset:setWidth(64)
  if row.slider then row.slider:setX(12);row.slider:setY(y+h+3);row.slider:setWidth(math.max(50,w-154)) end
  y=y+h*2+10
 end
 for _,row in ipairs(self.rows) do if not row.group then place(row) end end
 self.budget:setX(12);self.budget:setY(y);y=y+h+8
 for _,g in ipairs(groups) do
  local head=self.headers[g[1]];head:setX(12);head:setY(y);head:setWidth(w-82);head:setTitle((self.expanded[g[1]] and '- ' or '+ ')..tr(g[1]))
  head.reset:setX(w-64);head.reset:setY(y);head.reset:setWidth(64);y=y+h+8
  for _,row in ipairs(self.rows) do if row.group==g[1] then place(row) end end
 end
 self.reset:setX(12);self.reset:setY(y);self.reset:setWidth(math.max(110,(w-22)/2))
 self.undoButton:setX(22+self.reset.width);self.undoButton:setY(y);self.undoButton:setWidth(math.max(80,w-self.undoButton.x))
 self:setScrollHeight(y+h+16);self.layoutWidth=self.width
end
function E:onMouseWheel(delta)
 self:setYScroll(math.min(0,math.max(math.min(0,self.height-self:getScrollHeight()),self:getYScroll()+delta*40)));return true
end
function E:update()
 if not self.adapter then return end
 if self.layoutWidth~=self.width then self:layout() end
 local state=self.adapter.get();local values=D.decode(state.details);self.refreshing=true
 self.model.selected=state.bodyModel=='tomb' and #self.model.options>1 and 2 or 1
 self.model.disabled=state.dead
 self.budget:setName(tr('Budget')..': -100 .. +100')
 for _,row in ipairs(self.rows) do
  local value=type(row.id)=='number' and values[row.id] or state[row.id] or 0
  local locked=state.dead or row.id=='shape' and state.weightMode or row.id=='muscle' and state.strengthMode
  if row.id=='height' then row.lo=state.minHeight or 1;row.hi=state.maxHeight or 2147483646;locked=locked or not state.minHeight end
  row.entry:setEditable(not locked);row.reset:setEnable(not locked)
  local hint=locked and (row.id=='shape' and tr('WeightHelp') or row.id=='muscle' and tr('StrengthHelp') or tr('Unavailable')) or (type(row.id)=='number' and tr('BudgetHelp') or tr('EnterHelp'))
  row.entry.tooltip=hint;row.label.tooltip=hint
  if not row.entry:isFocused() then row.entry:setText(tostring(value)) end
  if row.slider then
   local lo=state[tostring(row.id)..'Lo'] or row.lo;local hi=state[tostring(row.id)..'Hi'] or row.hi
   if row.lo~=lo or row.hi~=hi then row.lo=lo;row.hi=hi;row.slider.disabled=false;row.slider:setValues(lo,lo==hi and hi+1 or hi,1,10,true) end
   locked=locked or lo==hi
   if not row.slider.dragInside and row.slider:getCurrentValue()~=value then row.slider.disabled=false;row.slider:setCurrentValue(value,true) end
   row.slider.disabled=locked;row.slider.tooltip=hint
  end
  row.value=value
 end
 self.undoButton:setEnable(self.undo~=nil and not state.dead);self.reset:setEnable(not state.dead)
 self.refreshing=false
end
function E:prerender()
 ISPanel.prerender(self)
 self:setStencilRect(0,0,self.width,self.height)
end
function E:render()
 self:clearStencilRect()
 self:repaintStencilRect(0,0,self.width,self.height)
end
return E
