-- @description MarkerPad - 编辑单击的工程标记
-- @version 1.0
-- A native double click may also dispatch this action twice.
reaper.set_action_options(2)
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
local pad = dofile(dir .. 'lib/marker.lua')
local point = pad.clicked()
if point then
  pad.open(point)
else
  -- Leave native region clicks alone and don't add an empty undo step.
  reaper.defer(function() end)
end
