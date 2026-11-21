-- VicHop Own - local-only sync; derived from the recovered Yuki1004 share build.
if not game:IsLoaded() then
    local GuiService = game:GetService("GuiService")
    local CoreGui = game:GetService("CoreGui")
    local t0 = os.clock()
    while not game:IsLoaded() and (os.clock() - t0) < 20 do
        local okG, gErr = pcall(function() return GuiService:GetErrorMessage() or "" end)
        local rp = CoreGui:FindFirstChild("RobloxPromptGui")
        local po = rp and rp:FindFirstChild("promptOverlay")
        local ep = po and po:FindFirstChild("ErrorPrompt")
        if (okG and gErr ~= "") or (ep and ep.Visible) then break end
        task.wait(0.25)
    end
end
if game.PlaceId ~= 1537690962 then return end

do
    local g = getgenv().VicHopOwnConfig or {}
    if g.delay == nil then g.delay = 2 end
    if g.minlvl == nil then g.minlvl = 1 end
    if g.maxlvl == nil then g.maxlvl = 12 end
    if g.onlygifted == nil then g.onlygifted = false end
    if g.mainuser == nil then g.mainuser = "" end -- Empty: use the current account as main
    if g.mainwait == nil then g.mainwait = false end
    if g.hidename == nil then g.hidename = "" end
end
-- Main and alt clients must share the same executor workspace for file sync.
-- Shared local sync folder in executor workspace: vichop_own_sync/

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local CoreGui = game:GetService("CoreGui")

local function hasPromptError()
    local ok, gErr = pcall(function() return GuiService:GetErrorMessage() or "" end)
    if ok and gErr ~= "" then return true end
    local rp = CoreGui:FindFirstChild("RobloxPromptGui")
    local po = rp and rp:FindFirstChild("promptOverlay")
    local ep = po and po:FindFirstChild("ErrorPrompt")
    return (ep ~= nil and ep.Visible) or false
end

local _loadStart = os.clock()
while not game:IsLoaded() and (os.clock() - _loadStart) < 12 and not hasPromptError() do
    task.wait(0.2)
end

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local g = getgenv().VicHopOwnConfig or {}
local CONFIG = {
    mainuser = tostring(g.mainuser or "") ~= "" and tostring(g.mainuser) or LocalPlayer.Name,
    role = tostring(g.role or "auto"):lower(),
    delay = tonumber(g.delay) or 2,            -- Delay trước khi Alt hop (2 giây)
    minlvl = tonumber(g.minlvl) or 1,
    maxlvl = tonumber(g.maxlvl) or 12,
    onlygifted = g.onlygifted == true,
    mainwait = g.mainwait == true,            -- true: wait for alts; false: main also searches servers
    queue_ttl = tonumber(g.queue_ttl) or 180,   -- Thời gian sống tối đa của 1 Vic trong queue (giây)
    claim_ttl = tonumber(g.claim_ttl) or 300,  -- Thời gian khóa server không cho Alt khác vào lại (giây)
    pool_ttl = tonumber(g.pool_ttl) or 90,     -- Thời gian làm mới danh sách server
    tween_speed = tonumber(g.tween_speed) or 65, -- Tốc độ bay tween / đuổi Vic (studs/giây)
    field_speed = tonumber(g.field_speed) or 95, -- Tốc độ bay tới field/Vic (studs/giây)
    hidename = (g.hidename == false) and "" or tostring(g.hidename or ""),
    placeId = game.PlaceId,
}

local function isMainSession()
    if CONFIG.role == "main" then return true end
    if CONFIG.role == "alt" then return false end
    return LocalPlayer.Name:lower() == CONFIG.mainuser:lower()
end

math.randomseed(os.time() + ((tonumber(tostring(LocalPlayer.UserId):sub(-6)) or 1) * 37))

-- Chống kick AFK 20 phút (hữu ích khi treo Main trên Cloud Phone)
pcall(function()
    local vu = game:GetService("VirtualUser")
    LocalPlayer.Idled:Connect(function()
        pcall(function()
            vu:CaptureController()
            vu:ClickButton2(Vector2.new())
        end)
    end)
end)

-- Ẩn tên người dùng trên mọi UI client (PlayerGui thông báo Vic/Chat, Workspace Hive/Platform, CoreGui PlayerList/Menu)
if CONFIG.hidename ~= "" then
    task.spawn(function()
        local spoofName = CONFIG.hidename
        local spoofLower = spoofName:lower()
        local targets = {}
        local seen = {}
        for _, raw in ipairs({ LocalPlayer.Name, LocalPlayer.DisplayName }) do
            local s = tostring(raw or "")
            local sl = s:lower()
            if #s >= 2 and sl ~= spoofLower and not seen[sl] then
                seen[sl] = true
                table.insert(targets, { raw = s, lower = sl, len = #s })
            end
        end
        if #targets == 0 then return end
        table.sort(targets, function(a, b) return a.len > b.len end)

        local function scrubString(str)
            if type(str) ~= "string" or str == "" then return str, false end
            local out = str
            local changed = false
            for _, t in ipairs(targets) do
                local lowerOut = out:lower()
                local sPos = string.find(lowerOut, t.lower, 1, true)
                if sPos then
                    local parts = {}
                    local idx = 1
                    local iterChanged = false
                    while sPos do
                        if sPos > idx then
                            table.insert(parts, string.sub(out, idx, sPos - 1))
                        end
                        if string.sub(lowerOut, sPos, sPos + #spoofLower - 1) == spoofLower then
                            table.insert(parts, string.sub(out, sPos, sPos + t.len - 1))
                        else
                            table.insert(parts, spoofName)
                            iterChanged = true
                        end
                        idx = sPos + t.len
                        sPos = string.find(lowerOut, t.lower, idx, true)
                    end
                    if iterChanged then
                        if idx <= #out then
                            table.insert(parts, string.sub(out, idx))
                        end
                        out = table.concat(parts)
                        changed = true
                    end
                end
            end
            return out, changed
        end

        local hookedObjs = setmetatable({}, { __mode = "k" })
        local busyObjs = setmetatable({}, { __mode = "k" })

        local function applyScrub(obj)
            if busyObjs[obj] then return end
            local okTxt, cur = pcall(function() return obj.Text end)
            if not okTxt or type(cur) ~= "string" or cur == "" then return end
            local nextTxt, changed = scrubString(cur)
            if changed then
                busyObjs[obj] = true
                pcall(function() obj.Text = nextTxt end)
                busyObjs[obj] = nil
            end
        end

        local function hookObj(obj)
            if hookedObjs[obj] then
                applyScrub(obj)
                return
            end
            local okIs, isText = pcall(function()
                return obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")
            end)
            if not okIs or not isText then return end
            hookedObjs[obj] = true
            applyScrub(obj)
            pcall(function()
                obj:GetPropertyChangedSignal("Text"):Connect(function()
                    applyScrub(obj)
                end)
            end)
        end

        local function watchRoot(root)
            if not root then return end
            pcall(function()
                for _, d in ipairs(root:GetDescendants()) do
                    hookObj(d)
                end
                root.DescendantAdded:Connect(hookObj)
            end)
        end

        local function spoofHumanoid(char)
            if not char then return end
            task.spawn(function()
                local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 8)
                if hum then
                    pcall(function() hum.DisplayName = spoofName end)
                end
            end)
        end

        if LocalPlayer.Character then spoofHumanoid(LocalPlayer.Character) end
        pcall(function() LocalPlayer.CharacterAdded:Connect(spoofHumanoid) end)

        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15)
        watchRoot(playerGui)
        watchRoot(workspace)
        watchRoot(CoreGui)

        -- Đồng bộ thêm các node lazy-mount (CoreGui PlayerList / Hive sau khi claim)
        if isMainSession() then
            task.spawn(function()
                while true do
                    task.wait(2)
                    pcall(function()
                        local honeycombs = workspace:FindFirstChild("Honeycombs")
                        if honeycombs then
                            for _, d in ipairs(honeycombs:GetDescendants()) do hookObj(d) end
                        end
                        local platforms = workspace:FindFirstChild("HivePlatforms")
                        if platforms then
                            for _, d in ipairs(platforms:GetDescendants()) do hookObj(d) end
                        end
                        local pl = CoreGui:FindFirstChild("PlayerList")
                        if pl then
                            for _, d in ipairs(pl:GetDescendants()) do hookObj(d) end
                        end
                    end)
                end
            end)
        end
    end)
end

local SYNC_DIR = "vichop_own_sync"
local POOL_FILE = SYNC_DIR .. "/servers_pool.json"
local POOL_CURSOR_FILE = SYNC_DIR .. "/pool_cursor.json"
local CLAIMED_FILE = SYNC_DIR .. "/claimed_servers.json"
local QUEUE_FILE = SYNC_DIR .. "/vic_queue.json"
local POOL_LOCK_FILE = SYNC_DIR .. "/pool.lock"
local STATS_FILE = SYNC_DIR .. "/stinger_stats_" .. LocalPlayer.Name:lower() .. ".json"
local HEARTBEAT_FILE = SYNC_DIR .. "/hb_" .. tostring(LocalPlayer.UserId) .. ".txt"

pcall(function()
    if isfolder and makefolder and not isfolder(SYNC_DIR) then
        makefolder(SYNC_DIR)
    end
end)

-- ==========================================
-- TIỆN ÍCH ĐỌC / GHI JSON AN TOÀN
-- ==========================================
local function safeReadJSON(path, defaultVal)
    if not (isfile and readfile) then return defaultVal end
    for _ = 1, 3 do
        local okF, exists = pcall(isfile, path)
        if okF and exists then
            local ok, raw = pcall(readfile, path)
            if ok and raw and raw ~= "" then
                local ok2, decoded = pcall(function()
                    return HttpService:JSONDecode(raw)
                end)
                if ok2 and type(decoded) == "table" then
                    return decoded
                end
            end
        end
        task.wait(0.05)
    end
    return defaultVal
end

local function safeWriteJSON(path, data)
    if not writefile then return false end
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(data)
    end)
    if not ok then
        return false
    end
    for _ = 1, 3 do
        local wok = pcall(writefile, path, encoded)
        if wok then
            return true
        end
        task.wait(0.05)
    end
    return false
end

local function httpRequest(opts)
    if type(opts) ~= "table" or type(opts.Url) ~= "string"
        or not opts.Url:match("^https://games%.roblox%.com/v1/games/%d+/servers/Public%?")
        or (opts.Method and opts.Method ~= "GET") then
        return nil
    end
    local req = request or http_request or (syn and syn.request) or (http and http.request)
    if req then
        return req(opts)
    end
    if opts.Method == "GET" or not opts.Method then
        return { StatusCode = 200, Body = game:HttpGet(opts.Url) }
    end
    return nil
end

-- ==========================================
-- OVERLAY UI TRẠNG THÁI & THỐNG KÊ STINGER
-- ==========================================
local StatusLabel, QueueLabel, StingerLabel, TimeLabel
local resetStingerStatsFn
do
    local guiParent = (gethui and gethui()) or game:GetService("CoreGui")
    local old = guiParent:FindFirstChild("VicHopCustomUI")
    if old then old:Destroy() end

    local sg = Instance.new("ScreenGui")
    sg.Name = "VicHopCustomUI"
    sg.DisplayOrder = 9999
    sg.ResetOnSpawn = false
    sg.Parent = guiParent

    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(0, 315, 0, 102)
    frame.Position = UDim2.new(0, 14, 0, 14)
    frame.BackgroundColor3 = Color3.fromRGB(16, 17, 20)
    frame.BackgroundTransparency = 0.08
    frame.BorderSizePixel = 0
    frame.ClipsDescendants = true
    frame.Active = true
    frame.Draggable = true
    frame.Parent = sg

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(50, 54, 62)
    stroke.Thickness = 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 26)
    header.BackgroundColor3 = Color3.fromRGB(22, 24, 29)
    header.BorderSizePixel = 0
    header.Parent = frame

    local headLine = Instance.new("Frame")
    headLine.Size = UDim2.new(1, 0, 0, 1)
    headLine.Position = UDim2.new(0, 0, 0, 26)
    headLine.BackgroundColor3 = Color3.fromRGB(50, 54, 62)
    headLine.BorderSizePixel = 0
    headLine.Parent = frame

    local role = isMainSession() and "MAIN" or "ALT"
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(0, 176, 0, 26)
    title.Position = UDim2.new(0, 10, 0, 0)
    title.BackgroundTransparency = 1
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextColor3 = Color3.fromRGB(236, 238, 242)
    title.Text = "VicHop By HoangAn"
    title.Parent = header

    local roleTag = Instance.new("TextLabel")
    roleTag.Size = UDim2.new(0, 40, 0, 16)
    roleTag.Position = UDim2.new(0, 190, 0, 5)
    roleTag.BackgroundColor3 = Color3.fromRGB(38, 41, 48)
    roleTag.BorderSizePixel = 0
    roleTag.Font = Enum.Font.GothamBold
    roleTag.TextSize = 10
    roleTag.TextColor3 = Color3.fromRGB(165, 172, 184)
    roleTag.Text = role
    roleTag.Parent = header

    local roleCorner = Instance.new("UICorner")
    roleCorner.CornerRadius = UDim.new(0, 3)
    roleCorner.Parent = roleTag

    local resetBtn = Instance.new("TextButton")
    resetBtn.Size = UDim2.new(0, 44, 0, 17)
    resetBtn.Position = UDim2.new(1, -52, 0, 4)
    resetBtn.BackgroundColor3 = Color3.fromRGB(38, 41, 48)
    resetBtn.BorderSizePixel = 0
    resetBtn.Font = Enum.Font.Gotham
    resetBtn.TextSize = 11
    resetBtn.TextColor3 = Color3.fromRGB(175, 182, 194)
    resetBtn.Text = "Reset"
    resetBtn.Parent = header

    local btnCorner = Instance.new("UICorner")
    btnCorner.CornerRadius = UDim.new(0, 3)
    btnCorner.Parent = resetBtn

    resetBtn.MouseButton1Click:Connect(function()
        if resetStingerStatsFn then
            resetStingerStatsFn()
        end
    end)

    local statusDot = Instance.new("Frame")
    statusDot.Size = UDim2.new(0, 6, 0, 6)
    statusDot.Position = UDim2.new(0, 11, 0, 39)
    statusDot.BackgroundColor3 = Color3.fromRGB(100, 205, 130)
    statusDot.BorderSizePixel = 0
    statusDot.Parent = frame

    local dotCorner = Instance.new("UICorner")
    dotCorner.CornerRadius = UDim.new(1, 0)
    dotCorner.Parent = statusDot

    StatusLabel = Instance.new("TextLabel")
    StatusLabel.Size = UDim2.new(1, -32, 0, 18)
    StatusLabel.Position = UDim2.new(0, 22, 0, 33)
    StatusLabel.BackgroundTransparency = 1
    StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
    StatusLabel.TextTruncate = Enum.TextTruncate.AtEnd
    StatusLabel.Font = Enum.Font.Gotham
    StatusLabel.TextSize = 12
    StatusLabel.TextColor3 = Color3.fromRGB(236, 238, 242)
    StatusLabel.Text = "Initializing..."
    StatusLabel.Parent = frame

    QueueLabel = Instance.new("TextLabel")
    QueueLabel.Size = UDim2.new(1, -20, 0, 16)
    QueueLabel.Position = UDim2.new(0, 10, 0, 54)
    QueueLabel.BackgroundTransparency = 1
    QueueLabel.TextXAlignment = Enum.TextXAlignment.Left
    QueueLabel.TextTruncate = Enum.TextTruncate.AtEnd
    QueueLabel.Font = Enum.Font.Gotham
    QueueLabel.TextSize = 11
    QueueLabel.TextColor3 = Color3.fromRGB(156, 163, 175)
    QueueLabel.Text = "Queue 0  ·  Pool 0"
    QueueLabel.Parent = frame

    local footLine = Instance.new("Frame")
    footLine.Size = UDim2.new(1, -20, 0, 1)
    footLine.Position = UDim2.new(0, 10, 0, 75)
    footLine.BackgroundColor3 = Color3.fromRGB(42, 45, 52)
    footLine.BorderSizePixel = 0
    footLine.Parent = frame

    StingerLabel = Instance.new("TextLabel")
    StingerLabel.Size = UDim2.new(1, -76, 0, 16)
    StingerLabel.Position = UDim2.new(0, 10, 0, 79)
    StingerLabel.BackgroundTransparency = 1
    StingerLabel.TextXAlignment = Enum.TextXAlignment.Left
    StingerLabel.TextTruncate = Enum.TextTruncate.AtEnd
    StingerLabel.Font = Enum.Font.Gotham
    StingerLabel.TextSize = 11
    StingerLabel.TextColor3 = Color3.fromRGB(125, 132, 144)
    StingerLabel.Text = "Stingers +0 (--)  ·  0.0/h"
    StingerLabel.Parent = frame

    TimeLabel = Instance.new("TextLabel")
    TimeLabel.Size = UDim2.new(0, 56, 0, 16)
    TimeLabel.Position = UDim2.new(1, -66, 0, 79)
    TimeLabel.BackgroundTransparency = 1
    TimeLabel.TextXAlignment = Enum.TextXAlignment.Right
    TimeLabel.Font = Enum.Font.Gotham
    TimeLabel.TextSize = 11
    TimeLabel.TextColor3 = Color3.fromRGB(156, 163, 175)
    TimeLabel.Text = "00:00:00"
    TimeLabel.Parent = frame
end

local function setStatus(text)
    if StatusLabel then
        StatusLabel.Text = tostring(text)
    end
end

local function getCurrentStingers()
    local events = ReplicatedStorage:FindFirstChild("Events")
    local retrieve = events and events:FindFirstChild("RetrievePlayerStats")
    if retrieve and retrieve:IsA("RemoteFunction") then
        local ok, stats = pcall(function()
            return retrieve:InvokeServer()
        end)
        if ok and type(stats) == "table" and type(stats.Eggs) == "table" then
            return tonumber(stats.Eggs.Stinger)
        end
    end
    return nil
end

local function formatDuration(sec)
    sec = math.max(0, math.floor(sec))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function updateStingerUI(forceFetch)
    local now = os.time()
    local data = safeReadJSON(STATS_FILE, nil)
    local current = forceFetch and getCurrentStingers() or (data and data.lastStingers) or nil

    -- Tự reset nếu chưa có dữ liệu hoặc phiên cũ cách đây > 1 giờ
    if not data or type(data.startTime) ~= "number" or (data.updatedAt and (now - data.updatedAt) > 3600) then
        if current == nil then
            current = getCurrentStingers()
        end
        data = {
            startTime = now,
            updatedAt = now,
            lastStingers = current or 0,
            farmed = 0,
        }
        safeWriteJSON(STATS_FILE, data)
    elseif current ~= nil then
        if type(data.lastStingers) == "number" and current > data.lastStingers then
            data.farmed = (tonumber(data.farmed) or 0) + (current - data.lastStingers)
        end
        data.lastStingers = current
        data.updatedAt = now
        safeWriteJSON(STATS_FILE, data)
    end

    local elapsed = math.max(now - (data.startTime or now), 1)
    local farmed = tonumber(data.farmed) or 0
    local perHour = (farmed / elapsed) * 3600
    if StingerLabel then
        local curStr = current and tostring(current) or (data.lastStingers and tostring(data.lastStingers) or "--")
        StingerLabel.Text = string.format("Stingers +%d (%s)  ·  %.1f/h", farmed, curStr, perHour)
    end
    if TimeLabel then
        TimeLabel.Text = formatDuration(now - (data.startTime or now))
    end
end

resetStingerStatsFn = function()
    local now = os.time()
    local current = getCurrentStingers() or 0
    safeWriteJSON(STATS_FILE, {
        startTime = now,
        updatedAt = now,
        lastStingers = current,
        farmed = 0,
    })
    updateStingerUI(false)
end

task.spawn(function()
    updateStingerUI(true)
    local isMainRole = isMainSession()
    local hbTick = 0
    while true do
        if writefile then
            hbTick += 1
            if hbTick >= 5 or not isMainRole then
                hbTick = 0
                pcall(writefile, HEARTBEAT_FILE, tostring(os.time()))
            end
        end
        task.wait(isMainRole and 5 or 1)
        updateStingerUI(isMainRole)
    end
end)

-- ==========================================
-- QUẢN LÝ POOL SERVER & CLAIM KHÔNG TRÙNG (TRƯỢT CURSOR SÂU TRÁNH TRÙNG REVO)
-- ==========================================
local lastPoolFetchTry = 0
local function fetchServerPool()
    local now = os.time()
    local existing = safeReadJSON(POOL_FILE, { updatedAt = 0, servers = {} })
    if (now - lastPoolFetchTry) < 12 then
        return existing
    end
    lastPoolFetchTry = now

    local cursorState = safeReadJSON(POOL_CURSOR_FILE, { cursor = "", page = 0, updatedAt = 0, cooldownUntil = 0 })
    if now < (tonumber(cursorState.cooldownUntil) or 0) then
        return existing
    end

    local lock = safeReadJSON(POOL_LOCK_FILE, nil)
    if lock and lock.at and (now - lock.at) < 12 and lock.by ~= "" and lock.by ~= LocalPlayer.Name then
        -- Alt khác đang fetch pool, chờ ngắn rồi đọc lại
        task.wait(1.5)
        existing = safeReadJSON(POOL_FILE, { updatedAt = 0, servers = {} })
        if type(existing.servers) == "table" and #existing.servers > 0 then
            return existing
        end
    end

    safeWriteJSON(POOL_LOCK_FILE, { by = LocalPlayer.Name, at = now })

    -- Giữ cursor đang trượt qua các trang sâu hơn (tránh reset về trang 0-2 nơi Revo tập trung), chỉ reset khi quá cũ hoặc hết dải 2-4 người
    local cursor = tostring(cursorState.cursor or "")
    local pageIdx = tonumber(cursorState.page) or 0
    if cursor ~= "" and (now - (tonumber(cursorState.updatedAt) or 0)) > 600 then
        cursor = ""
        pageIdx = 0
    end
    if pageIdx >= 15 then
        cursor = ""
        pageIdx = 0
    end

    local startPage = pageIdx
    local collected = {}
    local onePlayerFallback = {}
    local deepCount = 0
    local pagesThisRun = 0

    local function markRateLimited(reqNow)
        cursorState.cursor = cursor
        cursorState.page = pageIdx
        cursorState.cooldownUntil = reqNow + 25
        safeWriteJSON(POOL_CURSOR_FILE, cursorState)
    end

    while pagesThisRun < 2 do
        local url = string.format(
            "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100%s",
            CONFIG.placeId,
            cursor ~= "" and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
        )
        local ok, resp = pcall(httpRequest, { Url = url, Method = "GET" })
        local reqNow = os.time()

        if not ok then
            if string.find(tostring(resp), "429") then
                markRateLimited(reqNow)
            end
            break
        end

        if resp and tonumber(resp.StatusCode) == 429 then
            -- Bị rate limit: giữ nguyên cursor hiện tại và chia sẻ cooldown cho các Alt khác
            markRateLimited(reqNow)
            break
        end

        if resp and tonumber(resp.StatusCode) == 400 then
            -- Cursor hết hạn -> reset về đầu cho lượt kế
            cursor = ""
            pageIdx = 0
            safeWriteJSON(POOL_CURSOR_FILE, { cursor = "", page = 0, updatedAt = reqNow, cooldownUntil = 0 })
            break
        end

        if resp and resp.Body then
            local dok, data = pcall(function() return HttpService:JSONDecode(resp.Body) end)
            if dok and data and type(data.errors) == "table" and #data.errors > 0 then
                markRateLimited(reqNow)
                break
            elseif dok and data and type(data.data) == "table" then
                if #data.data == 0 then
                    cursor = ""
                    pageIdx = 0
                    safeWriteJSON(POOL_CURSOR_FILE, { cursor = "", page = 0, updatedAt = reqNow, cooldownUntil = 0 })
                    break
                end

                local addedOnPage = 0
                local oneOnPage = 0
                for _, srv in ipairs(data.data) do
                    local pCount = tonumber(srv.playing) or 0
                    local maxP = tonumber(srv.maxPlayers) or 6
                    if srv.id and srv.id ~= game.JobId and (maxP - pCount) >= 2 then
                        if pCount >= 2 and pCount <= 4 then
                            table.insert(collected, {
                                id = srv.id,
                                playing = pCount,
                                maxPlayers = maxP,
                            })
                            addedOnPage += 1
                            if pCount >= 3 then
                                deepCount += 1
                            end
                        elseif pCount == 1 then
                            table.insert(onePlayerFallback, {
                                id = srv.id,
                                playing = pCount,
                                maxPlayers = maxP,
                            })
                            oneOnPage += 1
                        end
                    end
                end

                pageIdx += 1
                pagesThisRun += 1
                local nextC = (type(data.nextPageCursor) == "string") and data.nextPageCursor or ""
                -- Nếu hết server 2-4 người (hoặc đi tới trang 15) -> quay vòng lại
                if nextC == "" or pageIdx >= 15 or (pageIdx >= 6 and addedOnPage == 0 and oneOnPage == 0) then
                    cursor = ""
                    pageIdx = 0
                else
                    cursor = nextC
                end
                safeWriteJSON(POOL_CURSOR_FILE, {
                    cursor = cursor,
                    page = pageIdx,
                    updatedAt = reqNow,
                    cooldownUntil = 0,
                })
                if cursor == "" then
                    break
                end
            else
                break
            end
        else
            break
        end
        if pagesThisRun < 2 then
            task.wait(0.6)
        end
    end

    safeWriteJSON(POOL_LOCK_FILE, { by = "", at = 0 })

    local finalServers = collected
    if #finalServers < 15 then
        for _, srv in ipairs(onePlayerFallback) do
            table.insert(finalServers, srv)
        end
    end

    if #finalServers > 0 then
        local poolData = {
            updatedAt = os.time(),
            placeId = CONFIG.placeId,
            startPage = startPage,
            nextPage = pageIdx,
            deepCount = deepCount,
            servers = finalServers,
        }
        safeWriteJSON(POOL_FILE, poolData)
        return poolData
    end
    return existing
end

local failedJobs = {}

local function isJobBlocked(jid, now)
    local t = failedJobs[jid]
    if t and (now - t) < 180 then
        return true
    end
    failedJobs[jid] = nil
    return false
end

local function filterAvailableServers(poolServers, claimed, now)
    local available = {}
    local tier34 = {}
    local tier2 = {}
    for _, srv in ipairs(poolServers or {}) do
        if srv.id and srv.id ~= game.JobId and not claimed[srv.id] and not isJobBlocked(srv.id, now) then
            table.insert(available, srv)
            local p = tonumber(srv.playing) or 0
            if p >= 3 and p <= 4 then
                table.insert(tier34, srv)
            elseif p == 2 then
                table.insert(tier2, srv)
            end
        end
    end
    return available, tier34, tier2
end

local function claimNextServer()
    local now = os.time()
    local pool = safeReadJSON(POOL_FILE, { updatedAt = 0, servers = {} })
    local claimed = safeReadJSON(CLAIMED_FILE, {})

    -- Dọn các claim đã hết hạn
    for jid, info in pairs(claimed) do
        if type(info) ~= "table" or (now - (info.claimedAt or 0)) > CONFIG.claim_ttl then
            claimed[jid] = nil
        end
    end

    local available, tier34, tier2 = filterAvailableServers(pool.servers, claimed, now)
    local age = now - (tonumber(pool.updatedAt) or 0)
    -- Nếu pool hiện tại vẫn nằm ở trang nông (chưa có server 3-4 người), trượt nhanh sau 22s sang trang sâu hơn
    local effectiveTtl = (#tier34 >= 5) and math.max(CONFIG.pool_ttl, 150) or 22

    if #available < 8 or age > effectiveTtl then
        pool = fetchServerPool()
        available, tier34, tier2 = filterAvailableServers(pool.servers, claimed, now)
    end

    if QueueLabel then
        local q = safeReadJSON(QUEUE_FILE, { queue = {} })
        QueueLabel.Text = string.format("Queue %d  ·  Pool %d (3-4p:%d P%d)", #(q.queue or {}), #available, #tier34, tonumber(pool.startPage) or 0)
    end

    if #available == 0 then
        return nil
    end

    -- Ưu tiên tuyệt đối server 3-4 người (tránh bãi 1-2 người của Revo, vẫn còn >=2 chỗ cho Main)
    local poolToPick = (#tier34 > 0) and tier34 or ((#tier2 > 0) and tier2 or available)
    local pickIdx = math.random(1, #poolToPick)
    local chosen = poolToPick[pickIdx]

    claimed[chosen.id] = {
        claimedBy = (CONFIG.hidename ~= "" and CONFIG.hidename or LocalPlayer.Name),
        claimedAt = os.time(),
    }
    safeWriteJSON(CLAIMED_FILE, claimed)
    return chosen.id
end

local function restoreRenderBeforeHop()
    -- Bật lại FPS & 3D render trước khi teleport để tránh treo màn hình Loading / TeleportGui
    pcall(function()
        RunService:Set3dRenderingEnabled(true)
    end)
    if setfpscap then
        pcall(setfpscap, 60)
    end
end

local recoveringDisconnect = false
local function handleDisconnectPrompt()
    if recoveringDisconnect then return end
    local rp = CoreGui:FindFirstChild("RobloxPromptGui")
    local po = rp and rp:FindFirstChild("promptOverlay")
    local errPrompt = po and po:FindFirstChild("ErrorPrompt")
    if not errPrompt or not errPrompt.Visible then
        pcall(function() GuiService:ClearError() end)
        return
    end
    -- Đợi UI ErrorPrompt dựng đủ nút rồi thử Reconnect/Retry, nếu không được (vd Error 279) -> ép Teleport
    task.wait(0.6)
    local reconBtn = errPrompt:FindFirstChild("ReconnectButton", true) or errPrompt:FindFirstChild("RetryButton", true)
    recoveringDisconnect = true
    pcall(function()
        warn("[VicHop] Disconnect ErrorPrompt detected -> auto Reconnect/Teleport")
        restoreRenderBeforeHop()
        task.wait(1.0)
        if reconBtn and reconBtn.Parent then
            if firesignal then
                pcall(firesignal, reconBtn.Activated)
                pcall(firesignal, reconBtn.MouseButton1Click)
            elseif getconnections then
                for _, sig in ipairs({ reconBtn.Activated, reconBtn.MouseButton1Click }) do
                    local okC, conns = pcall(getconnections, sig)
                    if okC and type(conns) == "table" then
                        for _, c in ipairs(conns) do
                            pcall(function()
                                if c.Fire then c:Fire() elseif c.Function then c.Function() end
                            end)
                        end
                    end
                end
            end
            for _ = 1, 8 do
                task.wait(0.5)
                local curEp = po:FindFirstChild("ErrorPrompt")
                if not curEp or not curEp.Visible then
                    return
                end
            end
        end
        pcall(function() GuiService:ClearError() end)
        task.wait(0.3)
        pcall(function()
            TeleportService:Teleport(CONFIG.placeId, LocalPlayer)
        end)
    end)
    recoveringDisconnect = false
end

task.spawn(function()
    local rp = CoreGui:FindFirstChild("RobloxPromptGui")
    local po = rp and rp:FindFirstChild("promptOverlay")
    if po then
        po.ChildAdded:Connect(function(child)
            if child.Name == "ErrorPrompt" then
                task.delay(0.4, handleDisconnectPrompt)
            end
        end)
    end
    while true do
        if hasPromptError() then
            handleDisconnectPrompt()
        end
        task.wait(3)
    end
end)

local function hopToJobId(jobId)
    if not jobId or jobId == "" then return false end
    if hasPromptError() then
        handleDisconnectPrompt()
        task.wait(1)
    end
    restoreRenderBeforeHop()
    task.wait(0.1)

    local failed = false
    local isBusy = false
    local conn
    conn = TeleportService.TeleportInitFailed:Connect(function(_, result, msg)
        failed = true
        if result == Enum.TeleportResult.IsTeleporting then
            isBusy = true
        end
        warn("[VicHop] TeleportInitFailed:", result, msg)
    end)

    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(CONFIG.placeId, jobId, LocalPlayer)
    end)
    if not ok then
        failed = true
        warn("[VicHop] Teleport error:", err)
    end

    local t0 = os.clock()
    while not failed and (os.clock() - t0) < 7 do
        local gErr = ""
        pcall(function() gErr = GuiService:GetErrorMessage() or "" end)
        if gErr ~= "" then
            failed = true
            warn("[VicHop] GuiService error during hop:", gErr)
            break
        end
        task.wait(0.25)
    end
    if conn then conn:Disconnect() end
    failedJobs[jobId] = os.time()
    if hasPromptError() then
        handleDisconnectPrompt()
    end
    if isBusy then
        task.wait(4)
    end
    -- Nếu quá 12 giây vẫn còn trong server này -> coi như kẹt teleport, trả về false để thử server khác
    return false
end

-- ==========================================
-- QUÉT VICIOUS BEE & HÀNG CHỜ FIFO
-- ==========================================
local function getNearestField(pos)
    local fz = workspace:FindFirstChild("FlowerZones")
    if not fz then return "Unknown Field" end
    local bestName, bestDist = "Unknown Field", math.huge
    for _, z in ipairs(fz:GetChildren()) do
        if z:IsA("BasePart") then
            local d = (z.Position - pos).Magnitude
            if d < bestDist then
                bestDist = d
                bestName = z.Name
            end
        end
    end
    return bestName
end

local function parseViciousMonster(model)
    local name = model.Name
    if not string.find(name, "Vicious Bee") then
        return nil
    end
    local gifted = string.find(name, "Gifted") ~= nil
    local lvl = tonumber(string.match(name, "Lvl%s*(%d+)")) or 1
    local pos = model:GetPivot().Position
    local hpPct = nil
    pcall(function()
        local hum = model:FindFirstChildOfClass("Humanoid")
        if hum and hum.MaxHealth > 0 then
            hpPct = (hum.Health / hum.MaxHealth) * 100
        end
    end)
    return {
        source = "Monster",
        name = name,
        gifted = gifted,
        level = lvl,
        hpPct = hpPct,
        position = { pos.X, pos.Y, pos.Z },
        field = getNearestField(pos),
        model = model,
    }
end

local FIELD_ESTIMATED_LEVEL = {
    ["Pepper Patch"] = 10,
    ["Mountain Top Field"] = 8,
    ["Rose Field"] = 6,
    ["Cactus Field"] = 5,
    ["Spider Field"] = 3,
    ["Clover Field"] = 2,
}

local function findViciousInServer()
    local monsters = workspace:FindFirstChild("Monsters")
    if monsters then
        for _, m in ipairs(monsters:GetChildren()) do
            local parsed = parseViciousMonster(m)
            if parsed then
                return parsed
            end
        end
    end

    local particles = workspace:FindFirstChild("Particles")
    local wts = particles and particles:FindFirstChild("WTs")
    if wts then
        for _, child in ipairs(wts:GetChildren()) do
            local pos
            if child:IsA("BasePart") then
                pos = child.Position
            elseif child:IsA("Model") then
                pos = child:GetPivot().Position
            end
            if pos then
                local fieldName = getNearestField(pos)
                local estLvl = FIELD_ESTIMATED_LEVEL[fieldName] or 4
                return {
                    source = "WaitingThorn",
                    name = "WaitingThorn",
                    gifted = false,
                    level = estLvl, -- Ước lượng level theo Field để lọc Clover/Spider và xếp ưu tiên chuẩn
                    estimated = true,
                    position = { pos.X, pos.Y, pos.Z },
                    field = fieldName,
                    instance = child,
                }
            end
        end
    end
    return nil
end

local function cleanAndReadQueue()
    local now = os.time()
    local data = safeReadJSON(QUEUE_FILE, { queue = {} })
    local cleaned = {}
    local seenJobs = {}
    for _, item in ipairs(data.queue or {}) do
        if item.jobId then
            seenJobs[item.jobId] = item.status or true
        end
        local itemTtl = (item.source == "Monster") and math.min(CONFIG.queue_ttl, 75) or CONFIG.queue_ttl
        if item.status ~= "done" and (now - (item.detectedAt or 0)) <= itemTtl then
            -- Nếu Main bị crash/disconect giữa chừng ở in_progress quá 90s -> trả về pending
            if item.status == "in_progress" and (now - (item.claimedAt or 0)) > 90 then
                item.status = "pending"
                item.claimedBy = nil
                item.claimedAt = nil
            end
            table.insert(cleaned, item)
        end
    end
    data.queue = cleaned
    return data
end

local function enqueueVicious(vicInfo)
    local data = cleanAndReadQueue()
    for _, item in ipairs(data.queue) do
        if item.jobId == game.JobId then
            return false -- Đã có trong hàng chờ
        end
    end

    table.insert(data.queue, {
        jobId = game.JobId,
        placeId = CONFIG.placeId,
        level = vicInfo.level,
        gifted = vicInfo.gifted,
        field = vicInfo.field,
        source = vicInfo.source,
        position = vicInfo.position,
        detectedBy = (CONFIG.hidename ~= "" and CONFIG.hidename or LocalPlayer.Name),
        detectedAt = os.time(),
        status = "pending",
        claimedBy = nil,
        claimedAt = nil,
    })
    safeWriteJSON(QUEUE_FILE, data)

    return true
end

-- ==========================================
-- DI CHUYỂN & ĐÁNH VICIOUS BEE (CHO MAIN)
-- ==========================================
local function getHRP()
    local char = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
    return char:WaitForChild("HumanoidRootPart", 10), char:WaitForChild("Humanoid", 10)
end

local function beginFlight(hrp, hum)
    if hum and hum.Parent then hum.PlatformStand = true end
    local bv = hrp:FindFirstChild("VicHopAntiGrav")
    if not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "VicHopAntiGrav"
        bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
        bv.Velocity = Vector3.zero
        bv.Parent = hrp
    end
    -- Zero vận tốc trên Stepped trước mỗi bước vật lý để Tween/Heartbeat CFrame không bị rung giật
    local conn = RunService.Stepped:Connect(function()
        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        local char = LocalPlayer.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    part.CanCollide = false
                end
            end
        end
    end)
    return function()
        if conn then conn:Disconnect() end
        if hrp and hrp.Parent then
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
            local b = hrp:FindFirstChild("VicHopAntiGrav")
            if b then b:Destroy() end
        end
        if hum and hum.Parent then hum.PlatformStand = false end
    end
end

local function tweenTo(targetPos, speed)
    local hrp, hum = getHRP()
    if not hrp then return end
    local rot = hrp.CFrame - hrp.CFrame.Position
    local dist = (hrp.Position - targetPos).Magnitude
    if dist < 1.5 then
        hrp.CFrame = CFrame.new(targetPos) * rot
        return
    end
    local moveSpeed = speed or CONFIG.tween_speed or 65
    local duration = math.clamp(dist / moveSpeed, 0.05, 60)

    local endFlight = beginFlight(hrp, hum)
    local tw = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
        CFrame = CFrame.new(targetPos) * rot
    })
    tw:Play()
    tw.Completed:Wait()
    endFlight()
end

local function hasClaimedHive()
    local hcStat = LocalPlayer:FindFirstChild("Honeycomb")
    if hcStat and hcStat.Value ~= nil then
        return true
    end
    local honeycombs = workspace:FindFirstChild("Honeycombs")
    if honeycombs then
        for _, hive in ipairs(honeycombs:GetChildren()) do
            local owner = hive:FindFirstChild("Owner")
            if owner and owner.Value == LocalPlayer then
                return true
            end
        end
    end
    return false
end

local function ensureHiveClaimed()
    if hasClaimedHive() then
        return true
    end
    local honeycombs = workspace:FindFirstChild("Honeycombs")
    local events = ReplicatedStorage:FindFirstChild("Events")
    local claimEvent = events and events:FindFirstChild("ClaimHive")
    if not honeycombs or not claimEvent then return false end

    local hrp = getHRP()
    local candidates = {}
    for _, hive in ipairs(honeycombs:GetChildren()) do
        local owner = hive:FindFirstChild("Owner")
        local hiveId = hive:FindFirstChild("HiveID")
        if owner and owner.Value == nil and hiveId then
            local platformVal = hive:FindFirstChild("Platform")
            local targetObj = (platformVal and platformVal:IsA("ObjectValue") and platformVal.Value) or hive:FindFirstChild("patharrow") or hive
            local pos = targetObj:GetPivot().Position
            local dist = hrp and (hrp.Position - pos).Magnitude or 0
            table.insert(candidates, { hive = hive, owner = owner, hiveId = hiveId, pos = pos, dist = dist })
        end
    end
    table.sort(candidates, function(a, b) return a.dist < b.dist end)

    for _, item in ipairs(candidates) do
        if hasClaimedHive() then
            return true
        end
        if item.owner.Value == nil then
            tweenTo(item.pos + Vector3.new(0, 3.5, 0), CONFIG.field_speed)
            task.wait(0.25)
            if item.owner.Value == nil then
                pcall(function()
                    claimEvent:FireServer(item.hiveId.Value)
                end)
                for _ = 1, 12 do
                    task.wait(0.15)
                    if hasClaimedHive() or item.owner.Value == LocalPlayer then
                        return true
                    end
                end
            end
        end
    end
    return hasClaimedHive()
end

local function fightViciousAsMain()
    setStatus("Claiming hive...")
    ensureHiveClaimed()

    local vic = findViciousInServer()
    if not vic then return false end

    if vic.source == "WaitingThorn" then
        setStatus("Activating thorn at " .. vic.field)
        local p = vic.position
        local thornTarget = Vector3.new(p[1], p[2] + 2, p[3])
        tweenTo(thornTarget, CONFIG.field_speed)
        local hrpT, humT = getHRP()
        local endThornFlight = (hrpT and hrpT.Parent) and beginFlight(hrpT, humT) or nil
        local t0 = os.clock()
        while (os.clock() - t0) < 8 do
            if hrpT and hrpT.Parent then
                hrpT.CFrame = CFrame.new(thornTarget) * (hrpT.CFrame - hrpT.CFrame.Position)
                if firetouchinterest and vic.instance and vic.instance.Parent then
                    if vic.instance:IsA("BasePart") then
                        pcall(firetouchinterest, hrpT, vic.instance, 0)
                        pcall(firetouchinterest, hrpT, vic.instance, 1)
                    else
                        for _, part in ipairs(vic.instance:GetDescendants()) do
                            if part:IsA("BasePart") then
                                pcall(firetouchinterest, hrpT, part, 0)
                                pcall(firetouchinterest, hrpT, part, 1)
                            end
                        end
                    end
                end
            end
            vic = findViciousInServer()
            if vic and vic.source == "Monster" then break end
            task.wait(0.25)
        end
        if endThornFlight then endThornFlight() end
    end

    if not vic or vic.source ~= "Monster" or not vic.model then
        return false
    end

    setStatus("Flying to " .. vic.name)
    local hoverOffset = Vector3.new(0, 15, 0) -- Bay ngay trên đầu Vic (+15) giữ aggro ong mà vẫn né gai dưới field
    local hrp, hum = getHRP()
    if hrp and hrp.Parent and vic.model and vic.model.Parent then
        -- Chạm nhẹ vào Vic một nhịp để kích aggro + cho ong khóa mục tiêu rồi mới nhấc lên đầu Vic
        tweenTo(vic.model:GetPivot().Position + Vector3.new(0, 3, 0), CONFIG.field_speed)
        if firetouchinterest and vic.model and vic.model.Parent then
            for _, part in ipairs(vic.model:GetDescendants()) do
                if part:IsA("BasePart") then
                    pcall(firetouchinterest, hrp, part, 0)
                    pcall(firetouchinterest, hrp, part, 1)
                end
            end
        end
        task.wait(0.1)
    end

    setStatus("Fighting " .. vic.name)
    local endFlight = (hrp and hrp.Parent) and beginFlight(hrp, hum) or nil

    -- Asset ID chuẩn từ ReplicatedStorage BSS: Impale, Rage, Melody
    local PRIORITY_TOKEN_RANK = {
        ["2319083910"] = 1, -- Impale
        ["1442700745"] = 2, -- Rage
        ["253828517"]  = 3, -- Melody
    }
    local touchedTokens = {}
    local fightStart = os.clock()
    local lastTokenSweep = 0
    while vic.model and vic.model.Parent and (os.clock() - fightStart) < 120 do
        local dt = RunService.Heartbeat:Wait()
        dt = math.min(dt, 0.05)

        if hrp and hrp.Parent then
            local mPos = vic.model:GetPivot().Position
            local nowClock = os.clock()
            local collectibles = workspace:FindFirstChild("Collectibles")

            local priorityTok, bestRank, bestDist = nil, math.huge, math.huge
            if collectibles then
                for _, tok in ipairs(collectibles:GetChildren()) do
                    if tok:IsA("BasePart") and tok.Transparency < 0.5 then
                        local seenAt = touchedTokens[tok]
                        if not seenAt or (nowClock - seenAt) > 2 then
                            local dec = tok:FindFirstChild("FrontDecal") or tok:FindFirstChildOfClass("Decal")
                            local tid = dec and string.match(dec.Texture or "", "%d+")
                            local rank = tid and PRIORITY_TOKEN_RANK[tid]
                            if rank and (tok.Position - mPos).Magnitude <= 55 then
                                local dPlayer = (tok.Position - hrp.Position).Magnitude
                                if rank < bestRank or (rank == bestRank and dPlayer < bestDist) then
                                    priorityTok, bestRank, bestDist = tok, rank, dPlayer
                                end
                            end
                        end
                    end
                end
            end

            -- Treo yên trên đầu Vic (+15), chỉ lao nhanh xuống khi có Impale/Rage/Melody rồi bay lên lại ngay
            local targetPos = priorityTok
                and (priorityTok.Position + Vector3.new(0, 2, 0))
                or (mPos + hoverOffset)
            local delta = targetPos - hrp.Position
            local stepSpeed = priorityTok and math.max(CONFIG.field_speed or 95, 110) or (CONFIG.tween_speed or 65)
            local maxMove = stepSpeed * dt
            local rot = hrp.CFrame - hrp.CFrame.Position
            if delta.Magnitude > maxMove and delta.Magnitude > 0.01 then
                hrp.CFrame = CFrame.new(hrp.Position + delta.Unit * maxMove) * rot
            else
                hrp.CFrame = CFrame.new(targetPos) * rot
                if priorityTok then
                    touchedTokens[priorityTok] = nowClock
                    if firetouchinterest then
                        pcall(firetouchinterest, hrp, priorityTok, 0)
                        pcall(firetouchinterest, hrp, priorityTok, 1)
                    end
                end
            end

            -- Quét token gần người chơi (<= 16 studs) khi đang ở tầm thấp để server BSS nhận pickup hợp lệ
            if firetouchinterest and collectibles and (nowClock - lastTokenSweep) >= 0.2 then
                lastTokenSweep = nowClock
                for _, tok in ipairs(collectibles:GetChildren()) do
                    if tok:IsA("BasePart") and tok.Transparency < 0.5 and (tok.Position - hrp.Position).Magnitude <= 16 then
                        pcall(firetouchinterest, hrp, tok, 0)
                        pcall(firetouchinterest, hrp, tok, 1)
                    end
                end
            end
        end
    end

    if endFlight then endFlight() end

    -- Stinger cộng thẳng vào kho khi Vic chết, chỉ chờ ngắn cập nhật stats rồi hop ngay
    setStatus("Vic defeated!")
    task.wait(0.2)
    updateStingerUI(true)

    return true
end

-- ==========================================
-- VÒNG LẶP CHÍNH THEO VAI TRÒ (ALT / MAIN)
-- ==========================================
local isMain = isMainSession()

if isMain then
    task.spawn(function()
        setStatus("Checking current server...")
        task.wait(0.5)

        -- Kiểm tra server hiện tại có Vic trong queue hoặc trong map không
        local qData = cleanAndReadQueue(true)
        local currentInQueue = false
        for _, item in ipairs(qData.queue) do
            if item.jobId == game.JobId then
                currentInQueue = true
                break
            end
        end

        local vicHere = findViciousInServer()
        if currentInQueue or vicHere then
            fightViciousAsMain()
            -- Đánh dấu done cho jobId hiện tại
            local updated = cleanAndReadQueue()
            for _, item in ipairs(updated.queue) do
                if item.jobId == game.JobId then
                    item.status = "done"
                end
            end
            safeWriteJSON(QUEUE_FILE, updated)
        end

        -- Chọn Vic ưu tiên: 1. Gifted -> 2. Level cao nhất -> 3. Kèo mới phát hiện nhất (LIFO tránh hết đêm)
        while true do
            local q = cleanAndReadQueue(true)
            local pendingCount = 0
            local nextTarget = nil
            for _, item in ipairs(q.queue) do
                if item.status == "pending" then
                    pendingCount = pendingCount + 1
                    if item.jobId ~= game.JobId then
                        if not nextTarget then
                            nextTarget = item
                        else
                            local curGift = nextTarget.gifted == true
                            local newGift = item.gifted == true
                            if newGift and not curGift then
                                nextTarget = item
                            elseif newGift == curGift then
                                local curLvl = tonumber(nextTarget.level) or 0
                                local newLvl = tonumber(item.level) or 0
                                if newLvl > curLvl then
                                    nextTarget = item
                                elseif newLvl == curLvl then
                                    local curTime = tonumber(nextTarget.detectedAt) or 0
                                    local newTime = tonumber(item.detectedAt) or 0
                                    if newTime >= curTime then
                                        nextTarget = item
                                    end
                                end
                            end
                        end
                    end
                end
            end

            if QueueLabel then
                QueueLabel.Text = string.format("Queue %d waiting", pendingCount)
            end

            if nextTarget then
                nextTarget.status = "in_progress"
                nextTarget.claimedBy = (CONFIG.hidename ~= "" and CONFIG.hidename or LocalPlayer.Name)
                nextTarget.claimedAt = os.time()
                safeWriteJSON(QUEUE_FILE, q)

                local lvlStr = (tonumber(nextTarget.level) or 0) > 0 and tostring(nextTarget.level) or "?"
                setStatus(string.format("Hopping to %s (Lv.%s)", nextTarget.field or "Vic", lvlStr))
                local ok = hopToJobId(nextTarget.jobId)
                if not ok then
                    -- Server đầy/chết -> đánh dấu done để qua con tiếp theo
                    local q2 = cleanAndReadQueue()
                    for _, item in ipairs(q2.queue) do
                        if item.jobId == nextTarget.jobId then
                            item.status = "done"
                        end
                    end
                    safeWriteJSON(QUEUE_FILE, q2)
                end
            else
                if CONFIG.mainwait then
                    setStatus("Waiting for Alts...")
                    task.wait(1)
                else
                    setStatus("Queue empty, hopping...")
                    local jid = claimNextServer()
                    if jid then hopToJobId(jid) end
                    task.wait(2)
                end
            end
        end
    end)
else
    -- ALT SEARCHER: hạ đồ họa/âm thanh và giới hạn FPS sau khi load xong để tránh treo TeleportGui
    pcall(function()
        local ugs = UserSettings():GetService("UserGameSettings")
        ugs.SavedQualityLevel = Enum.SavedQualitySetting.QualityLevel1
        ugs.MasterVolume = 0
    end)

    task.spawn(function()
        local tWaitLoad = os.clock()
        local earlyVic = nil
        local worldReadyAt = nil
        while not game:IsLoaded() and (os.clock() - tWaitLoad) < 10 and not hasPromptError() do
            setStatus("Waiting game load...")
            earlyVic = findViciousInServer()
            if earlyVic then break end
            local p = workspace:FindFirstChild("Particles")
            if workspace:FindFirstChild("Monsters") and workspace:FindFirstChild("FlowerZones") and p and p:FindFirstChild("WTs") then
                if not worldReadyAt then worldReadyAt = os.clock() end
                if (os.clock() - tWaitLoad) >= 2.5 and (os.clock() - worldReadyAt) >= 1.0 then
                    break
                end
            end
            task.wait(0.25)
        end

        if not hasPromptError() then
            pcall(function()
                RunService:Set3dRenderingEnabled(false)
            end)
            if setfpscap then
                pcall(setfpscap, 15)
            end

            setStatus("Scanning server...")
            if not earlyVic then task.wait(0.15) end

            local vic = earlyVic or findViciousInServer()
            if vic then
                local passLevel = (vic.level >= CONFIG.minlvl and vic.level <= CONFIG.maxlvl)
                local passGifted = (not CONFIG.onlygifted) or vic.gifted or (vic.source == "WaitingThorn")
                local passHp = (vic.source ~= "Monster") or (vic.hpPct == nil) or (vic.hpPct >= 35)

                if passLevel and passGifted and passHp then
                    enqueueVicious(vic)
                    setStatus(vic.source == "Monster" and ("Found Active Vic! (" .. vic.field .. ")") or ("Found Vic! Queued (" .. vic.field .. ")"))
                elseif not passHp then
                    setStatus(string.format("Vic skipped (low HP %d%%)", math.floor(vic.hpPct or 0)))
                else
                    setStatus("Vic skipped (filter)")
                end
            else
                setStatus("No Vic found")
            end

            -- Hop nhanh ngay sau khi quét xong
            local d = math.min(CONFIG.delay, 0.15)
            setStatus(string.format("Hopping in %.2fs...", d))
            task.wait(d)
        else
            setStatus("Prompt error, forcing hop...")
        end

        local hopFails = 0
        while true do
            local nextJob = claimNextServer()
            if nextJob then
                setStatus("Hopping to unique server...")
                hopToJobId(nextJob)
                hopFails += 1
                if hopFails >= 2 then
                    setStatus("Fallback random hop...")
                    if setfpscap then pcall(setfpscap, 60) end
                    pcall(function()
                        TeleportService:Teleport(CONFIG.placeId, LocalPlayer)
                    end)
                    hopFails = 0
                    task.wait(5)
                else
                    task.wait(0.5)
                end
            else
                setStatus("Pool empty -> random hop...")
                restoreRenderBeforeHop()
                pcall(function()
                    TeleportService:Teleport(CONFIG.placeId, LocalPlayer)
                end)
                task.wait(4)
            end
        end
    end)
end
