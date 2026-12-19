-- Pixel Odyssey | PC
if game.PlaceId ~= 85497205535559 then
    warn("[GuardPro] Unexpected PlaceId " .. tostring(game.PlaceId))
    return
end
if not game:IsLoaded() then game.Loaded:Wait() end

local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local playerGui = player:WaitForChild("PlayerGui")

local function create(class, parent, props)
    local obj = Instance.new(class)
    for key, value in pairs(props) do obj[key] = value end
    obj.Parent = parent
    return obj
end

local guiName = "PixelOdysseyPerfectBlock"
local previous = playerGui:FindFirstChild(guiName)
if previous then previous:Destroy() end
local gui = create("ScreenGui", playerGui, {
    Name = guiName, ResetOnSpawn = false, DisplayOrder = 25,
})
local connections = {}
local function listen(signal, callback)
    table.insert(connections, signal:Connect(callback))
end
local closed = false
gui.Destroying:Connect(function()
    closed = true
    for _, connection in ipairs(connections) do connection:Disconnect() end
end)

local rgb = Color3.fromRGB
local mint, muted, white = rgb(86, 233, 190), rgb(165, 181, 205), rgb(240, 246, 255)
local dark, surface = rgb(15, 21, 33), rgb(34, 45, 64)
local function round(obj, r)
    create("UICorner", obj, {CornerRadius = UDim.new(0, r)})
end
local panel = create("Frame", gui, {
    Position = UDim2.new(1, -348, 0.5, -155), Size = UDim2.fromOffset(324, 310),
    BackgroundColor3 = dark, BorderSizePixel = 0,
})
round(panel, 14)
create("UIStroke", panel, {Color = surface, Thickness = 1.5})

local function widget(class, parent, text, x, y, w, h, color, size)
    local label = class == "TextLabel"
    local obj = create(class, parent, {
        Text = text, TextColor3 = color, TextSize = size, Font = Enum.Font.GothamMedium,
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
        BackgroundColor3 = surface, BackgroundTransparency = label and 1 or 0,
        BorderSizePixel = 0, TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = label and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
    })
    if not label then round(obj, 7) end
    return obj
end
widget("TextLabel", panel, "PIXEL ODYSSEY", 16, 10, 220, 18, mint, 11)
widget("TextLabel", panel, "Perfect Block  /  0.4", 16, 30, 220, 26, white, 21)
local close = widget("TextButton", panel, "×", 278, 14, 30, 30, muted, 20)
listen(close.Activated, function() gui:Destroy() end)

local toggle = widget("TextButton", panel, "", 16, 68, 292, 36, dark, 15)
local minus = widget("TextButton", panel, "−", 16, 116, 34, 32, white, 20)
local plus = widget("TextButton", panel, "+", 274, 116, 34, 32, white, 20)
local status = widget("TextLabel", panel, "", 16, 160, 292, 22, mint, 14)
local last = widget("TextLabel", panel, "F8 dùng mốc thử • F7 lưu sau Perfect", 16, 186, 292, 22, white, 13)

local offset = widget("TextButton", panel, "", 58, 116, 208, 32, white, 14)
local save = widget("TextButton", panel, "F7   Lưu Perfect", 16, 220, 182, 34, mint, 14)
local reset = widget("TextButton", panel, "Xóa mẫu", 208, 220, 100, 34, muted, 14)
widget("TextLabel", panel, "F8 tự đỡ    •    − muộn hơn    + sớm hơn", 16, 265, 292, 24, muted, 13)
local marker = create("Frame", gui, {BackgroundTransparency = 1, Visible = false})
round(marker, 999)
create("UIStroke", marker, {Color = mint, Thickness = 2})

-- Manual samples are measured relative to the viewport height. A confirmed
-- sample sets the target independently of any stationary inner decoration.
local samples, tracks = {}, {}
local enabled, focused, held = false, true, false
-- Estimated median diameter at key down, as a fraction of viewport height.
-- This is a starting point; confirmed manual samples take priority.
local preset = 0.168
local target, pending, current
local trim, lastPress = 0, -math.huge
local function update(delta)
    trim = math.clamp(trim + delta, -120, 120)
    local source = target and (#samples .. " mẫu") or "Mốc thử"
    offset.Text = string.format("%s %.1f%%  •  %+d ms", source, 100 * (target and target.d or preset), trim)
    toggle.Text = enabled and "TỰ ĐỠ    •    BẬT" or "ĐO THỦ CÔNG   •   F8"
    toggle.BackgroundColor3 = enabled and mint or surface
    toggle.TextColor3 = enabled and dark or white
end
update(0)
listen(minus.Activated, function() update(-5) end)
listen(plus.Activated, function() update(5) end)
listen(offset.Activated, function() update(-trim) end)

-- Keep a live index instead of allocating a PlayerGui tree every frame.
local labels, shapes = {}, {}
local function index(obj)
    if obj:IsDescendantOf(gui) then return end
    if obj:IsA("TextLabel") or obj:IsA("TextButton") then
        labels[obj] = true
    elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") or obj:IsA("Frame") or obj:IsA("CanvasGroup") then
        shapes[obj] = true
    end
end
listen(playerGui.DescendantAdded, index)
listen(playerGui.DescendantRemoving, function(obj)
    labels[obj], shapes[obj], tracks[obj] = nil, nil, nil
end)
for _, obj in ipairs(playerGui:GetDescendants()) do index(obj) end

local function visible(obj)
    while obj and obj ~= playerGui do
        if obj:IsA("GuiObject") and not obj.Visible then return false end
        if obj:IsA("LayerCollector") and not obj.Enabled then return false end
        if obj:IsA("CanvasGroup") and obj.GroupTransparency >= 1 then return false end
        obj = obj.Parent
    end
    return obj == playerGui
end


-- Prefer the GUARD badge directly below the character over the global banner.
local function guardPrompt()
    local banner, guard, space
    for obj in pairs(labels) do
        local text = obj.ContentText:upper()
        if (text == "GUARD" or text == "SPACE" or text:find("SPACE TO GUARD", 1, true))
            and obj.TextTransparency < 1 and visible(obj) then
            if text == "GUARD" then guard = obj.AbsolutePosition + obj.AbsoluteSize * 0.5
            elseif text == "SPACE" then space = obj.AbsolutePosition + obj.AbsoluteSize * 0.5
            else banner = true end
        end
    end
    if guard and space and math.abs(guard.X - space.X) < 120 and math.abs(guard.Y - space.Y) < 32 then
        return (guard + space) * 0.5
    end
    return banner
end

local function sample(now, height, anchor, frame)
    local best, fire
    for obj in pairs(shapes) do
        local size = obj.AbsoluteSize
        local d = size.X / height
        local t = tracks[obj]
        if d < 0.065 or d > 0.7 or math.abs(size.X - size.Y) > size.X * 0.08 or not visible(obj) then
            tracks[obj] = nil
            continue
        end
        local center = obj.AbsolutePosition + size * 0.5
        local x, y = center.X / height, center.Y / height
        if anchor ~= true and (math.abs(anchor.X / height - x) > 0.09
            or anchor.Y / height - y < 0.03 or anchor.Y / height - y > 0.22) then
            tracks[obj] = nil
            continue
        end
        if not t or d > t.prev * 1.08 or math.abs(x - t.x) + math.abs(y - t.y) > 0.035 then
            t = {peak = d, prev = d, x = x, y = y, at = now, base = d, speed = 0, count = 0}
            tracks[obj] = t
        end
        local dt = now - t.at
        if dt >= 0.05 then
            local speed = (t.base - d) / dt
            t.speed = t.speed == 0 and speed or 0.65 * speed + 0.35 * t.speed
            t.at, t.base = now, d
        end
        if d < t.prev then t.count += 1 end
        local prev = t.prev
        t.prev = d
        if t.used or t.count < 3 or d >= t.peak * 0.92 or t.speed < 0.04 then continue end
        -- Reject small fading decorations that never approached from outside.
        if t.peak < (target and target.d or preset) * 1.35 then continue end
        if target and anchor == true and math.abs(target.x - x) + math.abs(target.y - y) > 0.1 then continue end
        -- Choose the nearer render frame instead of always waiting one frame.
        local lead = trim / 1000 + math.clamp(frame, 0, 0.04) * 0.5
        local limit = (target and target.d or preset) + t.speed * lead
        -- Remember the previous frame's side of the threshold. The predicted
        -- limit itself can move when the ring accelerates or frame time changes.
        if enabled and t.above and d < prev and d <= limit then
            t.used = true
            if d >= limit - t.speed * 0.08 then fire = d end
        end
        t.above = d > limit
        if not best or d < best.d then
            best = {d = d, x = x, y = y, speed = t.speed, obj = obj, at = now}
        end
    end
    return best, fire
end

local function release()
    if not held then return end
    held = false
    if not pcall(keyrelease, 0x20) then
        enabled = false
        update(0)
        last.Text = "Lỗi nhả phím Space"
    end
end
gui.Destroying:Connect(release)
listen(input.WindowFocusReleased, function()
    focused = false
    release()
end)
listen(input.WindowFocused, function() focused = true end)
local function confirm()
    if not pending or os.clock() - pending.at > 6 then
        last.Text = "Bấm Space trước, rồi F7 nếu Perfect"
        return
    end
    if #samples == 5 then table.remove(samples, 1) end
    table.insert(samples, pending)
    pending = nil
    local sorted = table.clone(samples)
    table.sort(sorted, function(a, b) return a.d < b.d end)
    local mid = math.ceil(#sorted / 2)
    target = table.clone(sorted[mid])
    if #sorted % 2 == 0 then target.d = (target.d + sorted[mid+1].d) / 2 end
    last.Text = string.format("Đã lưu   •   Mốc %.1f%% màn hình", target.d * 100)
    update(0)
end
listen(save.Activated, confirm)
listen(reset.Activated, function()
    table.clear(samples)
    enabled, target, pending = false, nil, nil
    release()
    update(-trim)
    last.Text = "Đã về mốc thử • F8 để bật"
end)
local function switch()
    if not enabled and (type(keypress) ~= "function" or type(keyrelease) ~= "function") then
        last.Text = "Thiếu keypress hoặc keyrelease"
        return
    end
    enabled = not enabled
    pending = nil
    if not enabled then release() end
    update(0)
end
listen(toggle.Activated, switch)
listen(input.InputBegan, function(event, processed)
    if input:GetFocusedTextBox() or not focused then return end
    if event.KeyCode == Enum.KeyCode.F8 and not processed then
        switch()
    elseif event.KeyCode == Enum.KeyCode.F7 and not processed then
        confirm()
    elseif event.KeyCode == Enum.KeyCode.Space and not held then
        lastPress = os.clock()
        pending = nil
        if not enabled and current and lastPress - current.at < 0.08 then
            local age = lastPress - current.at
            pending = {d = current.d - current.speed * age, at = lastPress, x = current.x, y = current.y}
            last.Text = string.format("Space %.1f%%   •   Perfect? Nhấn F7", pending.d * 100)
        elseif not enabled then
            last.Text = "Space   •   Không thấy vòng thu"
        end
    end
end)

listen(game:GetService("RunService").RenderStepped, function(frame)
    if closed then return end
    local anchor = focused and guardPrompt()
    local cam = workspace.CurrentCamera
    if not anchor or not cam or cam.ViewportSize.Y <= 0 then
        table.clear(tracks)
        current = nil
        marker.Visible = false
        status.Text = "Chờ GUARD"
        return
    end
    local now = os.clock()
    local fire
    current, fire = sample(now, cam.ViewportSize.Y, anchor, frame)
    marker.Visible = current ~= nil
    if current then
        local obj = current.obj
        local pos = obj.AbsolutePosition - gui.AbsolutePosition
        marker.Size = UDim2.fromOffset(obj.AbsoluteSize.X, obj.AbsoluteSize.Y)
        marker.Position = UDim2.fromOffset(pos.X, pos.Y)
        status.Text = string.format("Vòng %.1f%%   •   %.0f px/s", current.d * 100, current.speed * cam.ViewportSize.Y)
    else
        status.Text = "GUARD   •   Chờ vòng thu"
    end
    if not fire or not enabled or held or now - lastPress < 0.12 then return end
    if input:GetFocusedTextBox() or input:IsKeyDown(Enum.KeyCode.Space) then return end
    held = true
    if not pcall(keypress, 0x20) then
        held, enabled = false, false
        update(0)
        last.Text = "Lỗi gửi Space"
        return
    end
    lastPress = now
    task.delay(0.045, release)
    last.Text = string.format("Tự gửi Space   •   %.1f%%", fire * 100)
    print(string.format("[GuardPro] SPACE t=%.3f d=%.1fpx height=%d trim=%dms", now, fire * cam.ViewportSize.Y, cam.ViewportSize.Y, trim))
end)
print("[GuardPro] 0.4 READY | F8 toggle")
