-- Shared by the two MarkerPad actions. The quick action needs no GUI once set up.
local r, M = reaper, {}
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
local section = 'MarkerPad.v1'
M.slots = 6

function M.position(project)
  local state = r.GetPlayStateEx(project)
  return state & 5 ~= 0 and state & 2 == 0 and r.GetPlayPositionEx(project)
    or r.GetCursorPositionEx(project)
end

function M.capture()
  local project = r.EnumProjects(-1)
  return {project = project, pos = M.position(project)}
end

-- A requested number is specific to this marker, never part of a preset.
function M.numberAvailable(project, id, exceptGUID)
  local count = r.CountProjectMarkers(project)
  for index = 0, count - 1 do
    local ok, region, _, _, _, used = r.EnumProjectMarkers3(project, index)
    if ok > 0 and not region and used == id then
      if not exceptGUID then return false end
      local m = r.GetRegionOrMarker(project, index, '')
      local _, guid = r.GetSetRegionOrMarkerInfo_String(project, m, 'GUID', '', false)
      if guid ~= exceptGUID then return false end
    end
  end
  return true
end

-- The native Region/marker click context marks the target B_UISEL before
-- invoking the action. Never guess a marker from the mouse X coordinate.
function M.clicked()
  local project = r.EnumProjects(-1)
  local hit
  for i = 0, r.CountProjectMarkers(project)-1 do
    local m = r.GetRegionOrMarker(project, i, '')
    if m and r.GetRegionOrMarkerInfo_Value(project, m, 'B_UISEL') ~= 0 then
      if hit or r.GetRegionOrMarkerInfo_Value(project, m, 'B_ISREGION') ~= 0 then return end
      hit = m
    end
  end
  if not hit then return end
  local function get(key) return r.GetRegionOrMarkerInfo_Value(project, hit, key) end
  local ok, guid = r.GetSetRegionOrMarkerInfo_String(project, hit, 'GUID', '', false)
  if not ok or guid == '' then return end
  local _, name = r.GetSetRegionOrMarkerInfo_String(project, hit, 'P_NAME', '', false)
  local color = math.tointeger(get('I_CUSTOMCOLOR'))
  local rgb
  if color & 0x1000000 ~= 0 then
    local red, green, blue = r.ColorFromNative(color & 0xFFFFFF)
    rgb = (red << 16) | (green << 8) | blue
  end
  local pos = get('D_STARTPOS')
  return {project=project, pos=pos, guid=guid, original=pos, name=name,
          rgb=rgb, number=math.tointeger(get('I_NUMBER'))}
end

local function edit(point, name, rgb, number, color)
  local p = point.project
  local m = r.GetRegionOrMarker(p, -1, point.guid)
  if not m or r.GetRegionOrMarkerInfo_Value(p, m, 'B_ISREGION') ~= 0 then
    r.MB('原标记已不存在，本次修改未写入。', 'MarkerPad', 0)
    return false
  end
  number = number or point.number
  if name == point.name and rgb == point.rgb and number == point.number
    and point.pos == point.original then return true end
  -- Only write fields changed in the dialog. Reordering or deleting markers
  -- while it is open cannot redirect a write to a different marker.
  r.Undo_BeginBlock2(p)
  local ok = true
  local function set(key, value)
    if not r.SetRegionOrMarkerInfo_Value(p, m, key, value) then ok = false end
  end
  if name ~= point.name then
    ok = r.GetSetRegionOrMarkerInfo_String(p, m, 'P_NAME', name, true)
  end
  if rgb ~= point.rgb then set('I_CUSTOMCOLOR', color) end
  if number ~= point.number then set('I_NUMBER', number) end
  if point.pos ~= point.original then set('D_STARTPOS', point.pos) end
  r.Undo_EndBlock2(p, '编辑标记 · ' .. point.number, -1)
  r.UpdateTimeline()
  if not ok then r.MB('部分修改未写入，请检查原标记。', 'MarkerPad', 0) end
  return ok
end

function M.insert(point, name, rgb, number)
  local project = point.project
  if r.EnumProjects(-1) ~= project then return false end
  local color = 0
  if rgb then
    color = r.ColorToNative(rgb >> 16, (rgb >> 8) & 255, rgb & 255) | 0x1000000
  end
  if point.guid then return edit(point, name, rgb, number, color) end
  r.Undo_BeginBlock2(project)
  local ok
  if r.AddRegionOrMarker then
    ok = not not r.AddRegionOrMarker(project, false, point.pos, 0, name, number or -1, color)
  else
    ok = r.AddProjectMarker2(project, false, point.pos, 0, name, number or -1, color) >= 0
  end
  r.Undo_EndBlock2(project, '插入标记' .. (name ~= '' and ' · ' .. name or ''), -1)
  r.UpdateTimeline()
  if not ok then r.MB('未能插入标记，请检查当前工程。', 'MarkerPad', 0) end
  return ok
end

-- ASCII encoding keeps Chinese, quotes, delimiters and spaces intact in INI files.
local function encode(name)
  return (name:gsub('.', function(c) return ('%02X'):format(c:byte()) end))
end

function M.read(slot)
  local value = r.GetExtState(section, 'slot' .. slot)
  local color, hex = value:match('^(%w+)|(%x*)$')
  if not color or #hex % 2 ~= 0 then return end
  if color ~= 'default' and (#color ~= 6 or not tonumber(color, 16)) then return end
  local name = hex:gsub('%x%x', function(s) return string.char(tonumber(s, 16)) end)
  if not utf8.len(name) then return end
  return {name = name, rgb = tonumber(color, 16)}
end

function M.active()
  local slot = tonumber(r.GetExtState(section, 'active'))
  if slot and slot >= 1 and slot <= M.slots and slot % 1 == 0 then return slot end
  return 1
end

function M.select(slot)
  r.SetExtState(section, 'active', tostring(slot), true)
end

function M.save(slot, name, rgb)
  local color = rgb and ('%06X'):format(rgb) or 'default'
  local value = color .. '|' .. encode(name)
  if #value > 4000 then return false end
  local key = 'slot' .. slot
  r.SetExtState(section, key, value, true)
  if r.GetExtState(section, key) ~= value then return false end
  M.select(slot)
  return true
end

local function fallback(point, firstQuick)
  if not r.ImGui_GetBuiltinPath then
    r.MB('请先安装 ReaImGui 0.10 或更新版本，再打开标记窗口。', 'MarkerPad', 0)
    return
  end
  local ok, I = pcall(function()
    return dofile(r.ImGui_GetBuiltinPath() .. '/imgui.lua')('0.10')
  end)
  if not ok then
    r.MB('无法载入 ReaImGui 0.10，请检查扩展。\n' .. tostring(I), 'MarkerPad', 0)
    return
  end
  dofile(dir .. 'dialog.lua')(M, I, point, firstQuick)
end

function M.open(point, firstQuick)
  if r.GetOS()=='Win64' and r.JS_Window_AddressFromHandle then
    local load = loadfile(dir..'window.lua')
    if load and load()(M,point,firstQuick,fallback) then return end
  end
  fallback(point,firstQuick)
end

return M
