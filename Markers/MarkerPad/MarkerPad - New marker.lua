-- @description MarkerPad - 新建标记（名称、颜色及快捷预设）
-- @version 1.0
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
local pad = dofile(dir .. 'lib/marker.lua')
pad.open(pad.capture())
