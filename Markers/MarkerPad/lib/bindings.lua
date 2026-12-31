-- Only the unmodified single and double clicks in the shared region/marker
-- context. Do not alter drag gestures, the ruler, or another custom action.
local r = reaper
local folder = debug.getinfo(1,'S').source:match('^@(.+[\\/])lib[\\/]')
local single, double = 'MM_CTX_REGION_MARKER_CLK','MM_CTX_REGION_MARKER_DBLCLK'
local function action(name,commit)
  local id=r.AddRemoveReaScript(true,0,folder..'MarkerPad - '..name..'.lua',commit)
  assert(id>0,'找不到 MarkerPad 脚本')
  return '_'..r.ReverseNamedCommandLookup(id)
end
return function(enable)
  local a=action('Edit clicked marker',false)
  local b=action('Region double click',true)
  local s,d=r.GetMouseModifier(single,0),r.GetMouseModifier(double,0)
  if (s~=a and s~='1 m') or (d~=b and d~='5 m') then
    error('检测到其他自定义鼠标动作，已保留原设置。',0)
  end
  if enable==nil then enable=not (s==a and d==b) end
  local target1,target2=enable and a or '1 m',enable and b or '5 m'
  if s~=target1 then r.SetMouseModifier(single,0,target1) end
  if d~=target2 then r.SetMouseModifier(double,0,target2) end
  if r.GetMouseModifier(single,0)~=target1 or r.GetMouseModifier(double,0)~=target2 then
    r.SetMouseModifier(single,0,s)
    r.SetMouseModifier(double,0,d)
    error('鼠标动作未能生效，已恢复原设置。',0)
  end
  return enable,a,b
end
