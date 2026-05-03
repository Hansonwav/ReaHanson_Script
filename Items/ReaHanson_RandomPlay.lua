-- @description Folder-Aware Play Tool (Skip Child Items)
-- @author Gemini
-- @version 1.0

local mode = 0 -- 0: 序列, 1: 智能随机, 2: 完全随机
local last_index = -1
local seq_index = 0

function ExecutePlay()
    local count = reaper.CountSelectedMediaItems(0)
    if count == 0 then return end

    -- --- 1. 智能过滤：剔除子轨道的 Item ---
    local valid_items = {}
    local selected_tracks = {}
    
    -- 先记录当前所有被选中的轨道
    for i = 0, count - 1 do
        local item = reaper.GetSelectedMediaItem(0, i)
        local track = reaper.GetMediaItem_Track(item)
        selected_tracks[track] = true
    end
    
    -- 再次遍历，只保留“顶层”Item（丢弃那些母轨道也处于选中状态的子轨Item）
    for i = 0, count - 1 do
        local item = reaper.GetSelectedMediaItem(0, i)
        local track = reaper.GetMediaItem_Track(item)
        
        local is_child_of_selected = false
        local parent = reaper.GetParentTrack(track)
        
        -- 向上追溯，看看它的祖先轨道是不是也被选中了
        while parent do
            if selected_tracks[parent] then
                is_child_of_selected = true
                break
            end
            parent = reaper.GetParentTrack(parent)
        end
        
        -- 如果它的母轨没被选中（说明它是当前选中的最高层级），则加入播放池
        if not is_child_of_selected then
            table.insert(valid_items, item)
        end
    end

    local pool_size = #valid_items
    if pool_size == 0 then return end

    -- --- 2. 确定目标索引 (基于过滤后的 valid_items 池) ---
    local target_idx = 1
    if mode == 0 then -- 序列播放
        seq_index = seq_index + 1
        if seq_index > pool_size then seq_index = 1 end
        target_idx = seq_index
    elseif mode == 1 then -- 智能随机
        if pool_size > 1 then
            repeat 
                target_idx = math.random(1, pool_size) 
            until target_idx ~= last_index
        else 
            target_idx = 1 
        end
    else -- 完全随机
        target_idx = math.random(1, pool_size)
    end
    last_index = target_idx
    
    -- 取出最终要播放的那个母 Item
    local targetItem = valid_items[target_idx]
    local targetTrack = reaper.GetMediaItem_Track(targetItem)

    reaper.Undo_BeginBlock()

    -- --- 3. 核心 Solo 逻辑 ---
    reaper.SoloAllTracks(0) -- 清除所有 Solo
    
    -- 关键修复：使用 1 (Normal Solo)，这样才能让母轨道正常接收子轨道的声音
    reaper.SetMediaTrackInfo_Value(targetTrack, "I_SOLO", 1) 

    -- --- 4. 设置播放光标并播放 ---
    local pos = reaper.GetMediaItemInfo_Value(targetItem, "D_POSITION")
    reaper.SetEditCurPos(pos, true, false)
    reaper.OnPlayButton()
    
    reaper.Undo_EndBlock("Play Group Parent Item", -1)
    reaper.UpdateArrange()
end

-- --- GUI 界面 ---
function DrawGUI()
    gfx.init("Group Play Master v5", 250, 220)
    gfx.setfont(1, "Arial", 16)

    local function draw()
        local char = gfx.getchar()
        if char == 27 or char == -1 then return end

        local options = {"Sequence (顺序跳转)", "Smart Rand (不重复随机)", "Pure Rand (完全随机)"}
        for i = 0, 2 do
            -- 绘制选项状态
            if mode == i then gfx.set(1, 0.6, 0.2, 1) else gfx.set(0.6, 0.6, 0.6, 1) end
            gfx.rect(25, 30 + i*35, 12, 12, mode == i and 1 or 0)
            
            -- 绘制文字
            gfx.set(1, 1, 1, 1)
            gfx.x, gfx.y = 50, 28 + i*35
            gfx.drawstr(options[i+1])
            
            -- 点击检测
            if gfx.mouse_cap == 1 and not last_cap then
                if gfx.mouse_x > 25 and gfx.mouse_x < 220 and gfx.mouse_y > 30 + i*35 and gfx.mouse_y < 55 + i*35 then
                    mode = i
                    seq_index = 0 -- 切换模式时重置顺序
                end
            end
        end

        -- PLAY 按钮
        gfx.set(0.9, 0.3, 0.2, 1) -- 醒目的颜色
        gfx.rect(25, 140, 200, 50, 1)
        gfx.set(1, 1, 1, 1)
        local txt = "PLAY GROUP"
        local w, h = gfx.measurestr(txt)
        gfx.x, gfx.y = (250-w)/2, 140 + (50-h)/2
        gfx.drawstr(txt)

        -- 按钮点击
        if gfx.mouse_cap == 1 and not last_cap then
            if gfx.mouse_x > 25 and gfx.mouse_x < 225 and gfx.mouse_y > 140 and gfx.mouse_y < 190 then
                ExecutePlay()
            end
        end

        last_cap = gfx.mouse_cap ~= 0
        reaper.defer(draw)
    end
    draw()
end

math.randomseed(os.time())
DrawGUI()
