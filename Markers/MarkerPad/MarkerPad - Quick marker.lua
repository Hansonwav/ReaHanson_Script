-- @description MarkerPad - 使用已保存的快捷预设打点
-- @version 1.0
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
local pad = dofile(dir .. 'lib/marker.lua')
local point = pad.capture()
local preset = pad.read(pad.active())
if preset then
  pad.insert(point, preset.name, preset.rgb)
else
  pad.open(point, true)
end
