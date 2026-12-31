-- MarkerPad • ReaImGui 0.10. Coordinates are in ImGui logical units, not device pixels.
return function(pad, I, point, firstQuick)
  local r = reaper
  local ctx = I.CreateContext('MarkerPad', I.ConfigFlags_NoSavedSettings)
  I.SetConfigVar(ctx, I.ConfigVar_NavCaptureKeyboard, 1)
  local function font(family, flags)
    local f = I.CreateFont(family, flags or 0)
    I.Attach(ctx, f)
    return f
  end
  local body = font('Microsoft YaHei UI')
  local bold = font('Microsoft YaHei UI', I.FontFlags_Bold)
  local mono = font('Consolas')
  local W, H = 568, 302
  local ink, sub, hint, rule = 0xF0F0F2FF, 0xC7C8CEFF, 0xA4A6AEFF, 0x44464BFF
  local focusLine, primary, errorText = 0xA9B8EAFF, 0xB9C7EFFF, 0xFF9B8CFF
  local colors = {
    {I.Col_WindowBg, 0x292A2EFF}, {I.Col_PopupBg, 0x25262AFF},
    {I.Col_Text, ink}, {I.Col_TextDisabled, 0x92949CFF}, {I.Col_Border, 0x505157FF},
    {I.Col_FrameBg, 0x191A1DFF}, {I.Col_FrameBgHovered, 0x1F2024FF},
    {I.Col_FrameBgActive, 0x18191DFF}, {I.Col_TextSelectedBg, 0x53658FFF},
    {I.Col_Button, 0x3B3D43FF}, {I.Col_ButtonHovered, 0x494C54FF},
    {I.Col_ButtonActive, 0x32343AFF}, {I.Col_CheckMark, primary},
    {I.Col_Header, 0x414A63FF}, {I.Col_HeaderHovered, 0x515D7DFF},
    {I.Col_HeaderActive, 0x384059FF}, {I.Col_Separator, rule},
  }
  local styles = {
    {I.StyleVar_WindowPadding, 12, 10}, {I.StyleVar_FramePadding, 10, 6},
    {I.StyleVar_ItemSpacing, 8, 6}, {I.StyleVar_FrameRounding, 3},
    {I.StyleVar_PopupRounding, 4}, {I.StyleVar_WindowRounding, 5},
    {I.StyleVar_FrameBorderSize, 1}, {I.StyleVar_WindowBorderSize, 1},
  }
  local flags = I.WindowFlags_NoTitleBar | I.WindowFlags_NoResize |
    I.WindowFlags_NoDocking | I.WindowFlags_NoSavedSettings |
    I.WindowFlags_NoScrollbar | I.WindowFlags_NoScrollWithMouse | I.WindowFlags_NoMove
  local heading = point.guid and '编辑标记' or '新建标记'
  local title = heading .. ' · MarkerPad'
  local native = r.GetOS():match('^Win') and r.JS_Window_GetFocus and
    r.JS_Window_GetTitle and r.JS_WindowMessage_Send
    and r.JS_Mouse_GetState and r.JS_Window_GetRect
  local dragX, dragY
  local palette = {
    0x9B79D1, 0xCC73C4, 0xE779A4, 0xE75C67, 0xF08350, 0xFFB940, 0xEAD65B, 0xBAD66B,
    0x75BD74, 0x49C6A1, 0x59C5D6, 0x609DE0, 0x747ED1, 0xE4E4E4, 0x92949A, 0x15161A,
  }
  local slots, selected = {}, pad.active()
  local active = selected
  for n = 1, pad.slots do slots[n] = pad.read(n) end
  local name, rgb, number = '', 0xFFB940, ''
  if point.guid then
    name, rgb, number = point.name, point.rgb, tostring(point.number)
  elseif slots[selected] then
    name, rgb = slots[selected].name, slots[selected].rgb
  end
  local locked, lastPos, timeText, lockHover = true
  local first, focus, ready, wasPopup = true, 'name', false, false
  local custom, notice, noticeColor, untilTime
  local dl, ox, oy

  local function status(text, color)
    notice, noticeColor, untilTime = text, color or primary, r.time_precise() + 2.6
  end
  if firstQuick then status('请先保存一组快捷预设。') end
  local function save()
    if pad.save(selected, name, rgb) then
      active = selected
      slots[selected] = {name = name, rgb = rgb}
      status(('预设 %02d 已保存，可直接打点'):format(selected))
    else
      status('无法保存，请检查名称长度。', errorText)
    end
  end
  local function choose(n)
    selected, notice = n, nil
    if slots[n] then
      name, rgb = slots[n].name, slots[n].rgb
      pad.select(n)
      active = n
      status(('快捷打点已切换到预设 %02d'):format(n))
    else
      status(('当前内容可另存到预设 %02d'):format(n), sub)
    end
    focus = 'name'
  end
  local function getNumber()
    if number == '' then return true end
    local id = tonumber(number)
    if not number:match('^%d+$') or not id or id > 2147483646 then
      status('请输入有效的标记编号，或留空自动编号。', errorText)
    elseif not pad.numberAvailable(point.project, id, point.guid) then
      status('这个编号已占用，请换一个或留空。', errorText)
    else
      return true, id
    end
    focus = 'number'
    return false
  end

  -- All decorations share the same origin as the actual controls. Nothing here
  -- participates in auto-layout, so a status change cannot move a hit target.
  local function at(x,y) I.SetCursorPos(ctx,x,y) end
  local function line(x,y,x2,y2,c,width)
    I.DrawList_AddLine(dl, ox+x,oy+y, ox+x2,oy+y2,c,width or 1)
  end
  local function fill(x,y,w,h,c,rad)
    I.DrawList_AddRectFilled(dl,ox+x,oy+y,ox+x+w,oy+y+h,c,rad or 0)
  end
  local function stroke(x,y,w,h,c,rad,thick)
    I.DrawList_AddRect(dl,ox+x,oy+y,ox+x+w,oy+y+h,c,rad or 0,0,thick or 1)
  end
  local function text(x,cy,s,color,size,align,face)
    I.PushFont(ctx,face or body,size or 15)
    local w,h=I.CalcTextSize(ctx,s)
    I.DrawList_AddText(dl,ox+math.floor(x-w*(align or 0)+.5),oy+math.floor(cy-h/2+.5),color,s)
    I.PopFont(ctx)
    return w
  end
  local function hit(id,x,y,w,h)
    at(x,y)
    local pressed=I.InvisibleButton(ctx,id,w,h)
    return pressed,I.IsItemHovered(ctx)
  end
  local function colorOf(value)
    return value and (value << 8) | 0xFF or hint
  end
  -- Let the Windows compositor move this one borderless window, independently
  -- of REAPER's deferred Lua frame rate. Scope all messages to our own title bar.
  local function nativeMove()
    if not native or r.JS_Mouse_GetState(1) == 0 then return false end
    local hwnd = r.JS_Window_GetFocus()
    if not hwnd or r.JS_Window_GetTitle(hwnd) ~= title
      or r.JS_Window_GetClassName(hwnd) ~= 'reaper_imgui_context' then return false end
    local ok,l,t,rr,b = r.JS_Window_GetRect(hwnd)
    local x,y = r.GetMousePosition()
    if not ok or x<l or x>=rr or y<t or y>=b then return false end
    -- End ImGui's mouse capture before the native caption drag takes over.
    r.JS_WindowMessage_Send(hwnd,'WM_LBUTTONUP',0,0,x-l,y-t)
    r.JS_WindowMessage_Send(hwnd,'0x0112',0xF012,0,x & 65535,y & 65535)
    return true
  end
  local function moveHandle()
    hit('##titleDrag',2,2,W-217,42)
    if I.IsItemActivated(ctx) and I.IsMouseDown(ctx,0) then
      local x,y=I.GetMousePos(ctx)
      dragX,dragY=x-ox,y-oy
      nativeMove()
    end
  end
  -- Cover motion between the OS input event and the next UI tick, including
  -- a short drag that ended before Windows entered its modal move loop.
  local function syncDrag()
    local x,y=I.PointConvertNative(ctx,r.GetMousePosition())
    local down=(native and r.JS_Mouse_GetState(1)~=0) or (not native and I.IsMouseDown(ctx,0))
    local left,top=math.floor(x-dragX+.5),math.floor(y-dragY+.5)
    if left~=ox or top~=oy then
      I.SetNextWindowPos(ctx,left,top,I.Cond_Always)
    end
    if not down then dragX,dragY=nil,nil end
  end
  local function timeControl()
    local toggle,hover=hit('##timeLock',W-212,6,166,34)
    lockHover=hover
    if toggle then
      locked=not locked
      point.pos=pad.position(point.project)
      status(locked and '已固定到当前时间' or '正在跟随播放头或编辑光标')
    elseif not locked then
      point.pos=pad.position(point.project)
    end
    if lastPos~=point.pos then
      timeText=r.format_timestr_pos(point.pos,'',0)
      lastPos=point.pos
    end
    if hover then
      I.SetMouseCursor(ctx,I.MouseCursor_Hand)
      fill(W-212,6,166,34,0x363940FF,4)
    end
    local c=locked and (hover and ink or sub) or 0x77DBB5FF
    local tw=text(W-57,24,timeText,locked and 0xD1D5DFFF or c,17,1,mono)
    local lx=math.floor(W-80-math.max(88,tw))
    if locked then
      stroke(lx+2,15,8,11,c,4,1.8)
    else
      stroke(lx+6,12,9,11,c,4,1.8)
      fill(lx+11,18,6,7,hover and 0x363940FF or 0x212226FF)
    end
    fill(lx,21,12,10,c,1.6)
    line(lx+6,24,lx+6,27,0x26272BFF,1.8)
    I.DrawList_AddCircleFilled(dl,ox+lx+6.5,oy+24.5,1.4,0x26272BFF)
  end
  local function header()
    fill(1,1,W-2,44,0x212226FF,4)
    line(1,45,W-2,45,0x121316FF)
    line(1,46,W-2,46,0x393A3FFF)
    text(24,23,heading,ink,16,0,bold)
    line(104,16,104,30,0x505158FF)
    text(118,23,'MarkerPad',hint,14)
    moveHandle()
    timeControl()
    local close,hover=hit('##close',W-40,9,28,28)
    if hover then fill(W-40,9,28,28,0x44464DFF,3) end
    local col=hover and ink or hint
    line(W-31,18,W-21,28,col,1.4)
    line(W-21,18,W-31,28,col,1.4)
    return close
  end
  local function field(id,hintText,value,x,w,fieldFlags)
    at(x,64)
    if focus==id then I.SetKeyboardFocusHere(ctx) focus=nil end
    I.SetNextItemWidth(ctx,w)
    local changed,s=I.InputTextWithHint(ctx,'##'..id,hintText,value,
      I.InputTextFlags_AutoSelectAll | (fieldFlags or 0))
    if changed then notice=nil end
    if I.IsItemActive(ctx) or (first and id=='name') then
      local fw,fh=I.GetItemRectSize(ctx)
      stroke(x,64,fw,fh,focusLine,3,1.4)
    end
    return s
  end
  local function colorKeys()
    local mods=I.GetKeyMods(ctx)
    if mods==I.Mod_Ctrl or mods==I.Mod_Alt then
      for n=1,8 do
        if I.IsKeyPressed(ctx,I.Key_1+n-1,false) then
          rgb,notice=palette[n+(mods==I.Mod_Alt and 8 or 0)],nil
        end
      end
    end
  end
  local function colorPicker()
    if not I.BeginPopup(ctx,'picker') then return end
    I.SetNextItemWidth(ctx,274)
    local _,value=I.ColorPicker3(ctx,'##customRGB',custom,
      I.ColorEditFlags_NoSidePreview | I.ColorEditFlags_PickerHueBar |
      I.ColorEditFlags_DisplayRGB | I.ColorEditFlags_DisplayHex | I.ColorEditFlags_NoOptions)
    custom=value
    if I.Button(ctx,'取消##color',133,30) then I.CloseCurrentPopup(ctx) end
    I.SameLine(ctx)
    if I.Button(ctx,'使用此颜色',133,30) then
      rgb,notice=custom,nil
      I.CloseCurrentPopup(ctx)
    end
    I.EndPopup(ctx)
  end
  local function swatches()
    local special=rgb~=nil
    for i,value in ipairs(palette) do
      local x=72+((i-1)%8)*25+(i>8 and 210 or 0)
      local pressed,hover=hit('##sw'..i,x-1,113,24,29)
      if pressed then rgb,notice=value,nil end
      fill(x,116,22,23,colorOf(value),2)
      if rgb==value then
        special=false
        stroke(x-2,114,26,27,ink,3,1.5)
        local check=value==0x15161A and ink or 0x1B1922FF
        line(x+6,127,x+10,131,check,1.9)
        line(x+10,131,x+16,123,check,1.9)
      elseif hover then stroke(x-1,115,24,25,ink,3) end
    end
    local clear,hover=hit('##default',490,113,26,29)
    if clear then rgb,notice=nil,nil end
    fill(492,116,22,23,0x202124FF,2)
    stroke(492,116,22,23,hover and ink or 0x696B74FF,2)
    line(497,134,509,121,sub,1.4)
    if not rgb then stroke(490,114,26,27,ink,3,1.5) end
    local pick,over=hit('##custom',520,113,26,29)
    if pick then
      custom=rgb or 0xFFB940
      I.OpenPopup(ctx,'picker')
    end
    fill(522,116,22,23,special and colorOf(rgb) or 0x3D3E45FF,2)
    stroke(522,116,22,23,over and ink or 0x696B74FF,2)
    local dot=ink
    if special then
      stroke(520,114,26,27,ink,3,1.5)
      if ((rgb>>16)*3+((rgb>>8)&255)*6+(rgb&255))>1350 then dot=0x202124FF end
    end
    for j=-1,1 do I.DrawList_AddCircleFilled(dl,ox+533+j*5,oy+128,1.3,dot) end
    local function group(x,s)
      line(x,149,x,153,rule) line(x,153,x+54,153,rule)
      line(x+143,153,x+196,153,rule) line(x+196,149,x+196,153,rule)
      text(x+98,154,s,hint,12,.5)
    end
    group(72,'Ctrl + 1–8')
    group(282,'Alt + 1–8')
    text(503,154,'默认',hint,12,.5)
    text(533,154,'自选',hint,12,.5)
    colorPicker()
  end
  local function presetName(n)
    local saved=slots[n]
    if not saved then return '空预设' end
    local s=saved.name=='' and '无名称' or saved.name
    local cut=utf8.offset(s,16)
    if cut then s=s:sub(1,cut-1)..'…' end
    return s
  end
  local function presets()
    at(72,197)
    I.SetNextItemWidth(ctx,353)
    local expanded=I.BeginCombo(ctx,'##slots','')
    if expanded then
      for n=1,pad.slots do
        local saved=slots[n]
        local x,y=I.GetCursorScreenPos(ctx)
        if I.Selectable(ctx,'##slot'..n,selected==n,0,0,26) then choose(n) end
        if n==selected then I.SetItemDefaultFocus(ctx) end
        local list=I.GetWindowDrawList(ctx)
        I.DrawList_AddText(list,x+3,y+3,sub,('%02d'):format(n))
        if saved then
          I.DrawList_AddRectFilled(list,x+32,y+7,x+44,y+19,colorOf(saved.rgb),1.5)
          I.DrawList_AddRect(list,x+32,y+7,x+44,y+19,0xFFFFFF38,1.5)
        end
        I.DrawList_AddText(list,x+56,y+3,saved and ink or hint,presetName(n))
      end
      I.EndCombo(ctx)
    end
    local saved=slots[selected]
    text(85,213,('%02d'):format(selected),sub,15,0,mono)
    line(115,205,115,221,rule)
    local start=129
    if saved then
      fill(129,207,12,12,colorOf(saved.rgb),1.5)
      stroke(129,207,12,12,0xFFFFFF38,1.5)
      start=151
    end
    I.DrawList_PushClipRect(dl,ox+start,oy+198,ox+384,oy+228,true)
    text(start,213,presetName(selected),saved and ink or hint,15)
    I.DrawList_PopClipRect(dl)
    at(436,197)
    if I.Button(ctx,'保存预设',108,32) then save() end
  end
  local function footer()
    fill(1,246,W-2,H-247,0x232428FF,4)
    line(1,245,W-2,245,0x17181BFF)
    line(1,246,W-2,246,0x3B3C41FF)
    if notice and r.time_precise()<untilTime then
      text(24,273,notice,noticeColor,13)
    elseif lockHover then
      text(24,273,locked and '点击解锁，跟随播放头或编辑光标' or '点击锁定当前时间',sub,13)
    else
      local a=active
      local caption=slots[a] and ('使用预设 %02d 打点'):format(a) or '保存预设后直接打点'
      text(24,273,'Alt + 小键盘 Enter',sub,13)
      line(153,267,153,279,0x52535AFF)
      text(168,273,caption,hint,13)
    end
    at(349,258)
    local cancel=I.Button(ctx,'取消',78,31)
    at(436,258)
    I.PushStyleColor(ctx,I.Col_Text,0x182034FF)
    I.PushStyleColor(ctx,I.Col_Button,primary)
    I.PushStyleColor(ctx,I.Col_ButtonHovered,0xCFDAFAFF)
    I.PushStyleColor(ctx,I.Col_ButtonActive,0x9FAFDCFF)
    local confirm=I.Button(ctx,point.guid and '保存修改' or '插入标记',108,31)
    I.PopStyleColor(ctx,4)
    return cancel,confirm
  end
  local function draw()
    dl=I.GetWindowDrawList(ctx)
    ox,oy=I.GetWindowPos(ctx)
    local popup=I.IsPopupOpen(ctx,'',I.PopupFlags_AnyPopup)
    local allowKeys=not (popup or wasPopup or first) and I.IsWindowFocused(ctx)
    if allowKeys then colorKeys() end
    local close=header()
    text(24,80,'名称',sub)
    name=field('name','输入标记名称',name,72,336)
    text(430,80,'编号',sub)
    number=field('number','自动',number,474,70,I.InputTextFlags_CharsDecimal)
    text(24,127,'颜色',sub)
    swatches()
    line(24,179,W-24,179,rule)
    text(24,213,'预设',sub)
    presets()
    local cancel,confirm=footer()
    wasPopup=I.IsPopupOpen(ctx,'',I.PopupFlags_AnyPopup)
    local down=I.IsKeyDown(ctx,I.Key_Enter) or I.IsKeyDown(ctx,I.Key_KeypadEnter)
    if allowKeys and not wasPopup then
      if I.IsKeyPressed(ctx,I.Key_Escape,false) then cancel=true end
      if ready and (I.IsKeyPressed(ctx,I.Key_Enter,false) or I.IsKeyPressed(ctx,I.Key_KeypadEnter,false)) then
        confirm=true
      end
    end
    if not down then ready=true end
    return cancel or close,confirm
  end
  local function loop()
    if r.EnumProjects(-1)~=point.project then return end
    I.PushFont(ctx,body,15)
    for _,v in ipairs(colors) do I.PushStyleColor(ctx,table.unpack(v)) end
    for _,v in ipairs(styles) do I.PushStyleVar(ctx,table.unpack(v)) end
    -- Give the native window its final bounds before the first Begin. An
    -- auto-sized axis or a center pivot defers positioning until the next frame.
    if first then
      local mx,my=r.GetMousePosition()
      local l,t,rr,b=r.my_getViewport(0,0,0,0,mx,my,mx+1,my+1,true)
      local cx,cy=I.PointConvertNative(ctx,(l+rr)/2,(t+b)/2)
      I.SetNextWindowSize(ctx,W,H,I.Cond_Always)
      I.SetNextWindowPos(ctx,math.floor(cx-W/2),math.floor(cy-H/2),I.Cond_Always)
      I.SetNextWindowFocus(ctx)
    elseif dragX then
      syncDrag()
    end
    local visible,open=I.Begin(ctx,title,true,flags)
    local cancel,confirm
    if visible then
      cancel,confirm=draw()
      I.End(ctx)
      first=false
    end
    I.PopStyleVar(ctx,#styles)
    I.PopStyleColor(ctx,#colors)
    I.PopFont(ctx)
    if not open or cancel then return end
    if confirm then
      if not locked then point.pos=pad.position(point.project) end
      local valid,id=getNumber()
      if valid then pad.insert(point,name,rgb,id) return end
    end
    r.defer(loop)
  end
  r.defer(loop)
end
