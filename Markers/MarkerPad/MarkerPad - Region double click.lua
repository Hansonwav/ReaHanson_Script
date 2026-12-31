-- @description MarkerPad - 双击区域设置循环，标记由单击动作处理
-- @version 1.0
local r = reaper
local project = r.EnumProjects(-1)
-- REAPER sends the single click before the double click. Never launch a
-- second editor, or change the loop, when that first click hit a marker.
local region
for i = 0, r.CountProjectMarkers(project)-1 do
  local m = r.GetRegionOrMarker(project,i,'')
  if m and r.GetRegionOrMarkerInfo_Value(project,m,'B_UISEL') ~= 0 then
    if region or r.GetRegionOrMarkerInfo_Value(project,m,'B_ISREGION') == 0 then
      region = nil
      break
    end
    region = m
  end
end
if region then
  local a = r.GetRegionOrMarkerInfo_Value(project,region,'D_STARTPOS')
  local b = r.GetRegionOrMarkerInfo_Value(project,region,'D_ENDPOS')
  if b > a then r.GetSet_LoopTimeRange2(project,true,true,a,b,false) end
end
r.defer(function() end)
