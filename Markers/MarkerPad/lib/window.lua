-- The window owns its Win32 message loop. REAPER owns all timeline operations.
-- One private, short-lived local mailbox per dialog. No scripts or commands
-- come from it. Byte 0 transfers ownership of a request, bytes 1/2 signal exit.
local r = reaper
local dir = debug.getinfo(1,'S').source:match('^@(.+[\\/])')
local exe = dir .. 'MarkerPadWindow.exe'
local function hex(s)
  return (s:gsub('.',function(c) return ('%02X'):format(c:byte()) end))
end
local function encode(t)
  if not t then return '-' end
  return (t.rgb and ('%06X'):format(t.rgb) or 'default')..'|'..hex(t.name)
end
local function time(pos)
  return r.format_timestr_pos(pos,'',0):sub(1,46)
end

return function(pad,point,firstQuick,fallback)
  if not r.file_exists(exe) then return false end
  local tmp = os.getenv('TEMP')
  if not tmp then return false end
  local path = tmp..'\\MarkerPad-'..r.genGuid():gsub('[^%x]','')..'.tmp'
  local f = io.open(path,'w+b')
  if not f then return false end
  f:setvbuf('no')
  local function put(offset,data)
    f:seek('set',offset)
    f:write(data)
  end
  local function get(offset,n)
    f:seek('set',offset)
    return f:read(n)
  end
  local active = pad.active()
  local config = {'MarkerPad/3',tostring(active),tostring(point.number or -1),
                  firstQuick and '1' or '0',point.guid and encode(point) or '-'}
  for n=1,pad.slots do config[#config+1]=encode(pad.read(n)) end
  put(0,'?--')
  put(16,time(point.pos)..'\0')
  put(16384, table.concat(config,'\n')..'\n')
  local function dispose()
    if f then
      put(2,'!')
      f:close()
      f=nil
    end
    return os.remove(path)
  end
  local function finish()
    local stop=r.time_precise()+1.5
    local function cleanup()
      if not dispose() and r.file_exists(path) and r.time_precise()<stop then r.defer(cleanup) end
    end
    cleanup()
  end
  local owner = math.floor(r.JS_Window_AddressFromHandle(r.GetMainHwnd()))
  local cmd=('"%s" "%s" %d'):format(exe,path,owner)
  local started = r.time_precise()
  -- Do not let a child process inherit REAPER's open file handle on Windows.
  f:close()
  f=nil
  local result=r.ExecProcess(cmd,-1)
  f=io.open(path,'r+b')
  if not result or not f then dispose() return false end
  f:setvbuf('no')
  r.atexit(dispose)
  local locked, lastPos = true, point.pos
  local function sample()
    point.pos=pad.position(point.project)
    if lastPos~=point.pos then
      lastPos=point.pos
      put(16,time(point.pos)..'\0')
    end
  end
  local function request()
    local data=get(256,'l') or ''
    local op,slot,col,num,name=data:match('^([ULSPA])|([1-6])|(%w+)|(%d*)|(%x*)$')
    if not op or #name%2~=0 or #name>15000 then return 'E' end
    local rgb = tonumber(col,16)
    if col~='default' and (not rgb or #col~=6) then return 'E' end
    slot=tonumber(slot)
    name=name:gsub('%x%x',function(s) return string.char(tonumber(s,16)) end)
    if not utf8.len(name) then return 'E' end
    if op=='L' or op=='U' then
      sample()
      locked=op=='L'
    elseif op=='P' then
      if not pad.read(slot) then return 'E' end
      pad.select(slot)
    elseif op=='S' then
      if not pad.save(slot,name,rgb) then return 'E' end
    elseif op=='A' then
      if not locked then sample() end
      local id=tonumber(num)
      if id and (id>2147483646 or not pad.numberAvailable(point.project,id,point.guid)) then return 'N' end
      if not pad.insert(point,name,rgb,id) then return 'E' end
      return 'X'
    end
    return 'K'
  end
  local function loop()
    if not f or r.EnumProjects(-1)~=point.project then finish() return end
    local state=get(0,3)
    if not state or #state~=3 or state:sub(2,2)=='D' then finish() return end
    local token=state:sub(1,1)
    if token=='?' then
      if r.time_precise()-started>2.5 then
        dispose()
        fallback(point,firstQuick)
        return
      end
    else
      if token=='W' then
        local ack=request()
        put(0,ack)
        if ack=='X' then finish() return end
      elseif not locked then sample() end
    end
    r.defer(loop)
  end
  r.defer(loop)
  return true
end
