-- Pixel Odyssey | PC
print("[GuardDebug] BOOT PlaceId=" .. tostring(game.PlaceId))
local players = game:GetService("Players")
local deadline = os.clock() + 15
if not game:IsLoaded() or not players.LocalPlayer then
    print("[GuardDebug] Waiting for game and LocalPlayer")
    repeat task.wait(0.1) until (game:IsLoaded() and players.LocalPlayer) or os.clock() >= deadline
end
local player = assert(players.LocalPlayer, "[GuardDebug] LocalPlayer missing after 15s")
assert(game:IsLoaded(), "[GuardDebug] Game still loading after 15s")
local input = game:GetService("UserInputService")
local playerGui = assert(player:WaitForChild("PlayerGui", 10), "[GuardDebug] PlayerGui missing after 10s")
local wrongPlace = game.PlaceId ~= 85497205535559
print("[GuardDebug] Building panel, PlaceId=" .. tostring(game.PlaceId))

local function create(class, parent, props)
    local obj = Instance.new(class)
    for key, value in pairs(props) do obj[key] = value end
    obj.Parent = parent
    return obj
end

local guiName = wrongPlace and "GuardDebugNotice" or "PixelOdysseyPerfectBlock"
local previous = playerGui:FindFirstChild(guiName)
if previous then previous:Destroy() end
local gui = create("ScreenGui", playerGui, {
    Name = guiName, ResetOnSpawn = false, DisplayOrder = 1000, Enabled = true,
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
    Position = UDim2.new(1, -348, 0.5, -119), Size = UDim2.fromOffset(324, 238),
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
widget("TextLabel", panel, "Guard Debug", 16, 30, 220, 26, white, 21)
local close = widget("TextButton", panel, "×", 278, 14, 30, 30, muted, 20)
listen(close.Activated, function() gui:Destroy() end)

if wrongPlace then
    local message = "PlaceId = " .. tostring(game.PlaceId)
    print("[GuardDebug] Wrong place. " .. message)
    widget("TextLabel", panel, "Khác PlaceId • Chưa ghi log", 16, 80, 292, 28, white, 16)
    widget("TextLabel", panel, message, 16, 116, 292, 28, mint, 15)
    widget("TextLabel", panel, "Vào trận rồi chạy lại hoặc gửi ID này.", 16, 158, 292, 28, muted, 14)
    return
end

-- Same GUI slot as Pro so the two versions never send inputs during a recording.
local toggle = widget("TextButton", panel, "Start", 16, 70, 140, 36, mint, 15)
local copy = widget("TextButton", panel, "Copy Log", 168, 70, 140, 36, white, 15)
local status = widget("TextLabel", panel, "Nhấn Start rồi đỡ bằng Space", 16, 116, 292, 24, white, 14)
local last = widget("TextLabel", panel, "Chưa ghi", 16, 146, 292, 24, mint, 13)
local note = widget("TextLabel", panel, "Start mới sẽ xóa log cũ", 16, 190, 292, 24, muted, 13)
local tracks = {}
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

local function sample(now, height, anchor)
    local best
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
        t.prev = d
        if t.count < 3 or d >= t.peak * 0.92 or t.speed < 0.04 then continue end

        if not best or size.X < best.d then
            best = {d = size.X, speed = t.speed * height, track = t, at = now}
        end
    end
    return best
end

-- Keep only timing, geometry and fixed labels. Never export arbitrary UI text.
local lines, started, recording = {}, 0, false
local current, guarding, previousResult, nextSample, recent = nil, false, nil, 0, 0
local function log(message)
    local line = string.format("[%07.3f] %s", os.clock() - started, message)
    if #lines >= 500 then table.remove(lines, 1) end
    table.insert(lines, line)
    last.Text = line
    print("[GuardDebug] " .. line)
end
local function measure(ring)
    if not ring then return "no-ring" end
    return string.format("d=%.1fpx speed=%.0fpx/s", ring.d, ring.speed)
end

listen(toggle.Activated, function()
    recording = not recording
    toggle.Text = recording and "Stop" or "Start"
    if recording then
        table.clear(lines)
        table.clear(tracks)
        current, guarding, previousResult, nextSample, recent = nil, false, nil, 0, 0
        started = os.clock()
        note.Text = "Đang ghi • Nhấn Stop khi xong"
        log("START")
    else
        log("STOP")
        status.Text = "Đã dừng • " .. #lines .. " dòng"
        note.Text = "Copy Log trước khi nhấn Start lại"
    end
end)
listen(copy.Activated, function()
    if #lines == 0 then note.Text = "Chưa có log" return end
    local text = table.concat(lines, "\n")
    if type(setclipboard) == "function" and pcall(setclipboard, text) then
        note.Text = "Đã chép " .. #lines .. " dòng"
    else
        print("[GuardDebug]\n" .. text)
        note.Text = "Xem GuardDebug trong Console"
    end
end)

listen(input.InputBegan, function(event)
    if not recording or event.KeyCode ~= Enum.KeyCode.Space or input:GetFocusedTextBox() then return end
    local now = os.clock()
    if not guarding and not guardPrompt() then return end
    local ring = current and now - current.at < 0.1 and current or nil
    log("SPACE " .. measure(ring) .. (ring and string.format(" age=%.0fms", (now - ring.at)*1000) or ""))
end)

local function resultLabel()
    for obj in pairs(labels) do
        local word = obj.ContentText:upper():match("^%s*(%a+)!*%s*$")
        if (word == "PERFECT" or word == "GOOD" or word == "MISS" or word == "DODGED")
            and obj.TextTransparency < 1 and visible(obj) then
            return word
        end
    end
    return nil
end

listen(game:GetService("RunService").RenderStepped, function()
    if closed or not recording then return end
    local now, cam = os.clock(), workspace.CurrentCamera
    local anchor = guardPrompt()
    if anchor and cam and cam.ViewportSize.Y > 0 then
        local height = cam.ViewportSize.Y
        if not guarding then log("GUARD height=" .. height) end
        guarding, recent = true, now + 0.6
        local ring = sample(now, height, anchor)
        if ring and (not current or ring.track ~= current.track or now >= nextSample) then
            log("RING " .. measure(ring))
            nextSample = now + 0.1
        elseif not ring and current then
            log("RING_END")
        end
        current = ring
        status.Text = "GUARD • " .. measure(ring)
    else
        if guarding then
            log("GUARD_END")
            table.clear(tracks)
        end
        current, guarding = nil, false
        status.Text = "Chờ GUARD"
    end
    local result = now <= recent and resultLabel() or nil
    if result and result ~= previousResult then log("UI " .. result) end
    previousResult = result
end)
print("[GuardDebug] READY - press Start")
