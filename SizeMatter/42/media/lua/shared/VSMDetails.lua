local M={KEY="VSM_Details",parameters={
 {id='Shoulder_Volume',ru='Объём плеч / дельт',en='Shoulder Volume'},
 {id='UpperArm_Size',ru='Обхват плеча: бицепс и трицепс',en='UpperArm Size'},
 {id='Forearm_Size',ru='Обхват предплечий',en='Forearm Size'},
 {id='Wrist_Size',ru='Обхват запястий',en='Wrist Size'},
 {id='Chest_Width',ru='Ширина грудной клетки',en='Chest Width'},
 {id='Chest_Depth',ru='Глубина грудной клетки',en='Chest Depth'},
 {id='Breast_Volume',ru='Размер / объём груди',en='Breast Volume'},
 {id='Waist_Width',ru='Ширина талии',en='Waist Width'},
 {id='Waist_Depth',ru='Глубина талии',en='Waist Depth'},
 {id='Abdomen_Volume',ru='Объём живота',en='Abdomen Volume'},
 {id='Hip_Width',ru='Ширина таза',en='Hip Width'},
 {id='Buttock_Volume',ru='Размер / объём ягодиц',en='Buttock Volume'},
 {id='Thigh_Size',ru='Обхват бёдер',en='Thigh Size'},
 {id='Calf_Size',ru='Обхват икр',en='Calf Size'},
 {id='Ankle_Size',ru='Обхват щиколоток',en='Ankle Size'},
 {id='Neck_Size',ru='Обхват шеи',en='Neck Size'},
 {id='Breast_Width',ru='Ширина груди (мягкие ткани)',en='Breast Width'},
 {id='Breast_Projection',ru='Выступание груди',en='Breast Projection'},
 {id='Buttock_Width',ru='Ширина ягодиц',en='Buttock Width'},
 {id='Buttock_Projection',ru='Выступание ягодиц',en='Buttock Projection'},
}}
function M.decode(text)
 local values={};for i=1,#M.parameters do values[i]=0 end
 if type(text)~='string' or #text>100 then return values end
 local i=1
 for part in (text..','):gmatch('(.-),') do
  if i>#M.parameters or not part:match('^%-?%d+$') then return M.decode(nil) end
  local n=tonumber(part);if not n or n~=n then return M.decode(nil) end
  values[i]=math.max(-100,math.min(100,n));i=i+1
 end
 if i~=#M.parameters+1 then return M.decode(nil) end
 return values
end
function M.encode(values)
 local out={};for i=1,#M.parameters do out[i]=tostring(values[i] or 0) end
 return table.concat(out,',')
end
M.ZERO=M.encode(M.decode(nil))
function M.normalize(value) return M.encode(M.decode(value)) end
-- Each local parameter has its own range; other choices are preserved.
function M.change(text,index,value)
 local values=M.decode(text)
 values[index]=math.max(-100,math.min(100,math.floor(value+0.5)))
 return M.encode(values)
end
return M
