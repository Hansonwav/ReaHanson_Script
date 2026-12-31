-- @description MarkerPad - 开关标记单击和双击编辑，保留新建快捷键
-- @version 1.0
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
local r=reaper
local binding=dofile(dir..'lib/bindings.lua')
local ok,result=pcall(binding)
if ok then
  local x,y=r.GetMousePosition()
  r.TrackCtl_SetToolTip(result and 'MarkerPad 编辑已开启' or '已恢复 REAPER 标记编辑',x+12,y+16,true)
else
  r.MB(result,'MarkerPad',0)
end
r.defer(function() end)
