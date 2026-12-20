--[[
    worm shadow 🪱 | MM2 Snowflake Auto-Farm v49
    + флинг мардера: BodyVelocity/BodyAngularVelocity/ApplyImpulse на его HRP
    + работает всегда (лобби, раунд, параллельно с фармом)
    + фикс тумблера и авто-ресета
    — бак SnowToken, синхронизированные счётчики
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LP = Players.LocalPlayer
local currentTween = nil
local lastCoin = nil
local bodyVel = nil
local lastFling = 0

local Config = {
    FarmEnabled = true,
    ESPEnabled = true,
    AntiAFK = true,
    AutoReset = true,
    ResetAt = 50,
    MurdererFling = false,
    ESP = {
        Sheriff  = Color3.fromRGB(70, 140, 255),
        Murderer = Color3.fromRGB(255, 70, 90),
        Innocent = Color3.fromRGB(80, 220, 140),
        None     = Color3.fromRGB(140, 140, 150),
    },
}

local resetsCount = 0
local resetDoneForRound = false
local wasAlive = false
local lastRole = nil
local currentBag = 0

local function getChar() return LP.Character end
local function getRoot()
    local c = getChar()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
    local c = getChar()
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function inGame()
    local hum = getHum()
    return LP:GetAttribute("Role") ~= nil
        and LP:GetAttribute("Alive") == true
        and hum ~= nil and hum.Health > 0
end

-- ============================================================
-- ТОЧНЫЙ БАК
-- ============================================================
local function getSnowBag()
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then return nil end
    local main = pg:FindFirstChild("MainGUI")
    if not main then return nil end
    local gameGui = main:FindFirstChild("Game")
    if not gameGui then return nil end
    local coinBags = gameGui:FindFirstChild("CoinBags")
    if not coinBags then return nil end
    local container = coinBags:FindFirstChild("Container")
    if not container then return nil end
    local snow = container:FindFirstChild("SnowToken")
    if not snow then return nil end
    local currency = snow:FindFirstChild("CurrencyFrame")
    if not currency then return nil end
    local icon = currency:FindFirstChild("Icon")
    if not icon then return nil end
    local coins = icon:FindFirstChild("Coins")
    if not coins or not coins:IsA("TextLabel") then return nil end
    return tonumber(coins.Text)
end

-- ============================================================
-- РОЛЬ
-- ============================================================
local function scanTools(container)
    local hasKnife, hasGun = false, false
    if not container then return false, false end
    for _, v in ipairs(container:GetChildren()) do
        if v:IsA("Tool") then
            local nm = v.Name:lower()
            if nm:find("knife") or nm:find("sword") or nm:find("dagger") then hasKnife = true end
            if nm:find("gun") or nm:find("revolver") or nm:find("sheriff") or nm:find("pistol") then hasGun = true end
        end
    end
    return hasKnife, hasGun
end

local function getRole(player)
    if not player then return "None" end
    local char = player.Character
    if not char then return "None" end
    local attr = player:GetAttribute("Role")
    if attr then
        local s = tostring(attr)
        if s == "Murderer" or s == "Sheriff" or s == "Innocent" then return s end
    end
    local bp = player:FindFirstChildOfClass("Backpack")
    local k1, g1 = scanTools(char)
    local k2, g2 = scanTools(bp)
    if k1 or k2 then return "Murderer" end
    if g1 or g2 then return "Sheriff" end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health > 0 then return "Innocent" end
    return "None"
end

-- ============================================================
-- ESP
-- ============================================================
local ESPFolder = Instance.new("Folder")
ESPFolder.Name = "wormshadow_esp"
ESPFolder.Parent = CoreGui
local espMap = {}

local function buildESP(player)
    if player == LP then return end
    local o = {}
    local hl = Instance.new("Highlight")
    hl.FillTransparency = 0.72
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Parent = ESPFolder
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.new(0, 150, 0, 32)
    bb.StudsOffset = Vector3.new(0, 3.2, 0)
    bb.AlwaysOnTop = true
    bb.Parent = ESPFolder
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.TextStrokeTransparency = 0.4
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.Parent = bb
    o.hl, o.bb, o.lbl = hl, bb, lbl
    espMap[player] = o
    return o
end

local function killESP(player)
    local o = espMap[player]
    if o then
        if o.hl then o.hl:Destroy() end
        if o.bb then o.bb:Destroy() end
        espMap[player] = nil
    end
end

local espAccum = 0
local function refreshESP(dt)
    espAccum += dt
    if espAccum < 0.12 then return end
    espAccum = 0
    if not Config.ESPEnabled then return end
    for _, p in pairs(Players:GetPlayers()) do
        if p ~= LP then
            local o = espMap[p] or buildESP(p)
            if o then
                local char = p.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local role = getRole(p)
                    local col = Config.ESP[role] or Config.ESP.None
                    o.hl.Adornee = char
                    o.hl.FillColor = col
                    o.hl.OutlineColor = col
                    o.bb.Adornee = char:FindFirstChild("Head") or hrp
                    o.lbl.Text = p.Name .. " [" .. role .. "]"
                    o.lbl.TextColor3 = col
                else
                    o.hl.Adornee = nil
                    o.bb.Adornee = nil
                end
            end
        end
    end
end

Players.PlayerAdded:Connect(function(p)
    if p ~= LP then
        buildESP(p)
        p.CharacterAdded:Connect(function() task.wait(0.2); buildESP(p) end)
    end
end)
Players.PlayerRemoving:Connect(killESP)
for _, p in pairs(Players:GetPlayers()) do
    if p ~= LP then buildESP(p) end
end

-- ============================================================
-- NOCLIP
-- ============================================================
local function noclipLoop()
    local char = getChar()
    if not char then return end
    for _, child in ipairs(char:GetDescendants()) do
        if child:IsA("BasePart") and child.CanCollide then
            child.CanCollide = false
        end
    end
end

-- ============================================================
-- BODY VELOCITY
-- ============================================================
local function bodyVelocity()
    local root = getRoot()
    if not root then return end
    if bodyVel and bodyVel.Parent then bodyVel:Destroy() end
    local bv = Instance.new("BodyVelocity")
    bv.Name = "vertex_bv"
    bv.Velocity = Vector3.zero
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Parent = root
    bodyVel = bv
end

local function destroyBody()
    if bodyVel and bodyVel.Parent then bodyVel:Destroy() end
    bodyVel = nil
end

-- ============================================================
-- МОНЕТЫ
-- ============================================================
local function getCoinContainer()
    for _, model in pairs(Workspace:GetChildren()) do
        if model:IsA("Model") and not string.find(string.lower(model.Name), "lobby") then
            local cc = model:FindFirstChild("CoinContainer")
            if cc then return cc end
        end
    end
    return nil
end

local function isCoinValid(part)
    if not part or not part:IsA("BasePart") or not part.Parent then return false end
    if part.Name ~= "Coin_Server" then return false end
    if not part:FindFirstChild("TouchInterest") then return false end
    if part:GetAttribute("Collected") == true then return false end
    return true
end

local function findCoin()
    local root = getRoot()
    if not root then return nil end
    local cc = getCoinContainer()
    if not cc then return nil end
    local best, bestDist = nil, math.huge
    for _, v in ipairs(cc:GetChildren()) do
        if isCoinValid(v) then
            local pos = v:FindFirstChild("CoinVisual") and v.CoinVisual.Position or v.Position
            local dist = (pos - root.Position).Magnitude
            if dist < bestDist then
                best, bestDist = v, dist
            end
        end
    end
    return best
end

-- ============================================================
-- ТЕЛЕПОРТ + СБОР
-- ============================================================
local function tweenTeleport(targetCFrame, speed, coin)
    local root = getRoot()
    if not root then return false end
    if currentTween then currentTween:Cancel() end
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero

    local dist = (root.Position - targetCFrame.Position).Magnitude
    local duration = math.clamp(dist / speed, 0.1, 5)
    local info = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.In)
    local move = TweenService:Create(root, info, { CFrame = targetCFrame })
    currentTween = move
    move:Play()

    local touched = false
    local confirmed = false
    local tries = 0
    repeat
        task.wait(0.02)
        tries += 1

        if not coin or not coin.Parent then
            if touched then confirmed = true end
            break
        end

        local pos = coin:FindFirstChild("CoinVisual") and coin.CoinVisual.Position or coin.Position
        if pos and (pos - root.Position).Magnitude <= 4 then
            pcall(function()
                firetouchinterest(coin, root, 1)
                task.wait(0.01)
                firetouchinterest(coin, root, 0)
            end)
            touched = true

            local waitT = 0
            while waitT < 0.15 do
                task.wait(0.02)
                waitT += 0.02
                if not coin or not coin.Parent or coin:GetAttribute("Collected") == true then
                    confirmed = true
                    break
                end
            end
            if confirmed then break end
        end

        if not coin or not coin.Parent then
            if touched then confirmed = true end
            break
        end
        if coin:GetAttribute("Collected") == true then
            if touched then confirmed = true end
            break
        end
    until tries > 60

    currentTween = nil
    return confirmed
end

local function teleportToCoin(coin)
    local root = getRoot()
    if not root or not coin then return false end
    local pos = coin:FindFirstChild("CoinVisual") and coin.CoinVisual.Position or coin.Position
    local dist = (root.Position - pos).Magnitude
    local targetCFrame = CFrame.new(pos) * CFrame.new(0, 1.5, 0)
    if dist > 200 then
        root.CFrame = CFrame.new(pos + Vector3.new(0, 10, 0))
        task.wait(0.1)
        return tweenTeleport(targetCFrame, 5000, coin)
    else
        return tweenTeleport(targetCFrame, 21, coin)
    end
end

-- ============================================================
-- ФЛИНГ МАРДЕРА (долбим его HRP всеми способами)
-- ============================================================
local function findMurderer()
    for _, p in pairs(Players:GetPlayers()) do
        if p ~= LP then
            local role = getRole(p)
            if role == "Murderer" then
                local char = p.Character
                if char and char:FindFirstChild("HumanoidRootPart") then
                    local hum = char:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 then
                        return p
                    end
                end
            end
        end
    end
    return nil
end

local function flingMurderer()
    local role = getRole(LP)
    if role == "Murderer" then
        local hum = getHum()
        if hum and hum.Health > 0 then hum.Health = 0 end
        return
    end

    if tick() - lastFling < 1.5 then return end

    local murderer = findMurderer()
    if not murderer then return end

    local mchar = murderer.Character
    if not mchar then return end
    local mhrp = mchar:FindFirstChild("HumanoidRootPart")
    local mhum = mchar:FindFirstChildOfClass("Humanoid")
    if not mhrp or not mhum or mhum.Health <= 0 then return end

    local root = getRoot()
    if not root then return end

    lastFling = tick()

    -- 1) телепорт к нему
    root.CFrame = mhrp.CFrame * CFrame.new(0, 0, 2)
    task.wait(0.03)

    -- 2) долбим его HRP всеми способами
    mhrp.AssemblyLinearVelocity = Vector3.new(0, 9999, 0)
    mhrp.AssemblyAngularVelocity = Vector3.new(9999, 9999, 9999)

    local bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
    bv.Velocity = Vector3.new(0, 9999, 0)
    bv.Parent = mhrp

    local bav = Instance.new("BodyAngularVelocity")
    bav.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
    bav.AngularVelocity = Vector3.new(9999, 9999, 9999)
    bav.Parent = mhrp

    pcall(function()
        mhrp:ApplyImpulse(Vector3.new(0, 100000, 0))
    end)

    pcall(function()
        mhrp.CFrame = mhrp.CFrame + Vector3.new(0, 5000, 0)
    end)

    task.wait(0.5)

    if bv and bv.Parent then bv:Destroy() end
    if bav and bav.Parent then bav:Destroy() end

    if mhrp and mhrp.Parent and mhum.Health > 0 then
        mhrp.AssemblyLinearVelocity = Vector3.new(0, -9999, 0)
        mhrp.AssemblyAngularVelocity = Vector3.new(9999, 9999, 9999)
    end
end

-- ============================================================
-- RESET
-- ============================================================
local function resetCharacter()
    if currentTween then currentTween:Cancel() end
    destroyBody()
    local hum = getHum()
    if hum and hum.Health > 0 then hum.Health = 0 end
end

-- ============================================================
-- РАУНД / ЛОББИ
-- ============================================================
local function resetRoundState()
    resetDoneForRound = false
    lastCoin = nil
end

local function roundWatcher()
    task.spawn(function()
        while task.wait(0.15) do
            local alive = LP:GetAttribute("Alive") == true
            local role = LP:GetAttribute("Role")
            local playing = role ~= nil and alive

            if not playing then
                if resetDoneForRound then resetRoundState() end
            else
                if role ~= nil and lastRole ~= nil and role ~= lastRole then resetRoundState() end
                if role == nil and lastRole ~= nil then resetRoundState() end
                if role ~= nil and lastRole == nil then resetRoundState() end
                if (not wasAlive and alive) then resetDoneForRound = false end
            end

            wasAlive = alive
            lastRole = role
        end
    end)
end

-- ============================================================
-- ФЛИНГ-ЦИКЛ (всегда)
-- ============================================================
local function flingLoop()
    task.spawn(function()
        while true do
            if Config.MurdererFling then
                pcall(flingMurderer)
            end
            task.wait(0.25)
        end
    end)
end

-- ============================================================
-- ГЛАВНЫЙ ЦИКЛ ФАРМА
-- ============================================================
local function autoFarm()
    task.spawn(function()
        while true do
            if Config.FarmEnabled and inGame() and not resetDoneForRound then
                local bag = getSnowBag()

                if Config.AutoReset and bag and bag >= Config.ResetAt then
                    resetDoneForRound = true
                    resetsCount += 1
                    task.wait(0.25)
                    if inGame() and (getSnowBag() or 0) >= Config.ResetAt then
                        resetCharacter()
                        task.wait(2.5)
                    end
                else
                    pcall(function()
                        local root = getRoot()
                        local coin = findCoin()
                        if root and coin and coin ~= lastCoin then
                            bodyVelocity()
                            local ok = teleportToCoin(coin)
                            lastCoin = coin
                            destroyBody()
                        end
                    end)
                end
            end
            task.wait(0.05)
        end
    end)
end

-- ============================================================
-- АНТИ-АФК
-- ============================================================
LP.Idled:Connect(function()
    if Config.AntiAFK then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new(0, 0))
    end
end)
task.spawn(function()
    while task.wait(25) do
        if Config.AntiAFK then
            VirtualUser:CaptureController()
            VirtualUser:ClickButton1(Vector2.new(0, 0))
        end
    end
end)

-- ============================================================
-- ЗАПУСК
-- ============================================================
RunService.Stepped:Connect(noclipLoop)
RunService.Heartbeat:Connect(function(dt)
    refreshESP(dt)
end)
roundWatcher()
autoFarm()
flingLoop()

-- ============================================================
-- UI
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "wormshadow_ui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = CoreGui

local win = Instance.new("Frame")
win.Size = UDim2.new(0, 340, 0, 560)
win.Position = UDim2.new(0.5, -170, 0.5, -280)
win.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
win.BorderSizePixel = 0
win.Active = true
win.Parent = gui
Instance.new("UICorner", win).CornerRadius = UDim.new(0, 18)
local ws = Instance.new("UIStroke", win)
ws.Color = Color3.fromRGB(100, 100, 160)
ws.Thickness = 1.5
ws.Transparency = 0.4

local iconBox = Instance.new("Frame", win)
iconBox.Size = UDim2.new(0, 34, 0, 34)
iconBox.Position = UDim2.new(0, 16, 0, 14)
iconBox.BackgroundColor3 = Color3.fromRGB(26, 26, 42)
iconBox.BorderSizePixel = 0
Instance.new("UICorner", iconBox).CornerRadius = UDim.new(0, 10)
local iconStroke = Instance.new("UIStroke", iconBox)
iconStroke.Color = Color3.fromRGB(120, 140, 255)
iconStroke.Thickness = 1.5
iconStroke.Transparency = 0.2
local iconGrad = Instance.new("UIGradient", iconBox)
iconGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 150, 255)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 110, 255)),
})
local iconMark = Instance.new("TextLabel", iconBox)
iconMark.Size = UDim2.new(1, 0, 1, 0)
iconMark.BackgroundTransparency = 1
iconMark.Text = "W"
iconMark.TextColor3 = Color3.fromRGB(240, 240, 255)
iconMark.Font = Enum.Font.GothamBlack
iconMark.TextSize = 18

local title = Instance.new("TextLabel", win)
title.Size = UDim2.new(1, -100, 0, 50)
title.Position = UDim2.new(0, 58, 0, 6)
title.BackgroundTransparency = 1
title.Text = "worm shadow"
title.TextColor3 = Color3.fromRGB(220, 220, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 19
title.TextXAlignment = Enum.TextXAlignment.Left
title.Active = true

local minBtn = Instance.new("TextButton", win)
minBtn.Size = UDim2.new(0, 30, 0, 30)
minBtn.Position = UDim2.new(1, -42, 0, 14)
minBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 55)
minBtn.Text = "–"
minBtn.TextColor3 = Color3.fromRGB(200, 200, 240)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 18
minBtn.BorderSizePixel = 0
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(1, 0)

local activeDrag = nil
local dragStartMouse = nil
local dragStartPos = nil
local function isMouseDown()
    return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        or #UserInputService:GetTouches() > 0
end
local function startDrag(frame, input)
    activeDrag = frame
    dragStartMouse = input.Position
    dragStartPos = frame.Position
end
UserInputService.InputChanged:Connect(function(input)
    if activeDrag then
        if not isMouseDown() then activeDrag = nil; return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStartMouse
            activeDrag.Position = UDim2.new(
                dragStartPos.X.Scale, dragStartPos.X.Offset + delta.X,
                dragStartPos.Y.Scale, dragStartPos.Y.Offset + delta.Y
            )
        end
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        activeDrag = nil
    end
end)
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        startDrag(win, input)
    end
end)

local toggles = {}
local function makeToggle(text, y, key)
    local f = Instance.new("Frame", win)
    f.Size = UDim2.new(1, -40, 0, 42)
    f.Position = UDim2.new(0, 20, 0, y)
    f.BackgroundColor3 = Color3.fromRGB(24, 24, 36)
    f.BorderSizePixel = 0
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 12)
    local lbl = Instance.new("TextLabel", f)
    lbl.Size = UDim2.new(1, -80, 1, 0)
    lbl.Position = UDim2.new(0, 14, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = text
    lbl.TextColor3 = Color3.fromRGB(220, 220, 240)
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left

    local sw = Instance.new("Frame", f)
    sw.Size = UDim2.new(0, 40, 0, 22)
    sw.Position = UDim2.new(1, -52, 0.5, -11)
    sw.BackgroundColor3 = Config[key] and Color3.fromRGB(90, 120, 255) or Color3.fromRGB(45, 45, 65)
    sw.BorderSizePixel = 0
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame", sw)
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.Position = Config[key] and UDim2.new(1, -20, 0.5, -8) or UDim2.new(0, 4, 0.5, -8)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local btn = Instance.new("TextButton", f)
    btn.Size = UDim2.new(0, 52, 0, 30)
    btn.Position = UDim2.new(1, -58, 0.5, -15)
    btn.BackgroundTransparency = 1
    btn.Text = ""
    btn.AutoButtonColor = false
    btn.MouseButton1Click:Connect(function()
        Config[key] = not Config[key]
        local state = Config[key]
        TweenService:Create(sw, TweenInfo.new(0.15), {
            BackgroundColor3 = state and Color3.fromRGB(90, 120, 255) or Color3.fromRGB(45, 45, 65)
        }):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = state and UDim2.new(1, -20, 0.5, -8) or UDim2.new(0, 4, 0.5, -8)
        }):Play()
    end)
    table.insert(toggles, { key = key, sw = sw, knob = knob })
end

makeToggle("авто-фарм снежинок", 64, "FarmEnabled")
makeToggle("esp ролей", 112, "ESPEnabled")
makeToggle("анти-афк", 160, "AntiAFK")
makeToggle("авто-ресет 50", 208, "AutoReset")
makeToggle("выкинуть мардера", 256, "MurdererFling")

local function syncToggles()
    for _, t in ipairs(toggles) do
        local state = Config[t.key] == true
        local bg = state and Color3.fromRGB(90, 120, 255) or Color3.fromRGB(45, 45, 65)
        local pos = state and UDim2.new(1, -20, 0.5, -8) or UDim2.new(0, 4, 0.5, -8)
        if t.sw.BackgroundColor3 ~= bg then t.sw.BackgroundColor3 = bg end
        if t.knob.Position ~= pos then t.knob.Position = pos end
    end
end

local resetBtn = Instance.new("TextButton", win)
resetBtn.Size = UDim2.new(0, 130, 0, 32)
resetBtn.Position = UDim2.new(0, 20, 0, 302)
resetBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 100)
resetBtn.Text = "ресет сейчас"
resetBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
resetBtn.Font = Enum.Font.GothamBold
resetBtn.TextSize = 12
resetBtn.BorderSizePixel = 0
Instance.new("UICorner", resetBtn).CornerRadius = UDim.new(0, 10)
resetBtn.MouseButton1Click:Connect(function()
    resetDoneForRound = true
    resetCharacter()
end)

local status = Instance.new("TextLabel", win)
status.Size = UDim2.new(1, -40, 0, 24)
status.Position = UDim2.new(0, 20, 1, -110)
status.BackgroundTransparency = 1
status.Text = ""
status.TextColor3 = Color3.fromRGB(140, 160, 220)
status.Font = Enum.Font.GothamBold
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left

local status2 = Instance.new("TextLabel", win)
status2.Size = UDim2.new(1, -40, 0, 22)
status2.Position = UDim2.new(0, 20, 1, -86)
status2.BackgroundTransparency = 1
status2.Text = ""
status2.TextColor3 = Color3.fromRGB(180, 200, 255)
status2.Font = Enum.Font.GothamBold
status2.TextSize = 11
status2.TextXAlignment = Enum.TextXAlignment.Left

local bagLbl = Instance.new("TextLabel", win)
bagLbl.Size = UDim2.new(1, -40, 0, 22)
bagLbl.Position = UDim2.new(0, 20, 1, -62)
bagLbl.BackgroundTransparency = 1
bagLbl.Text = "бак: ? / 50"
bagLbl.TextColor3 = Color3.fromRGB(255, 220, 150)
bagLbl.Font = Enum.Font.GothamBold
bagLbl.TextSize = 12
bagLbl.TextXAlignment = Enum.TextXAlignment.Left

local diag = Instance.new("TextLabel", win)
diag.Size = UDim2.new(1, -40, 0, 20)
diag.Position = UDim2.new(0, 20, 1, -36)
diag.BackgroundTransparency = 1
diag.Text = ""
diag.TextColor3 = Color3.fromRGB(110, 130, 180)
diag.Font = Enum.Font.Code
diag.TextSize = 9
diag.TextXAlignment = Enum.TextXAlignment.Left
diag.TextWrapped = true

task.spawn(function()
    while task.wait(0.25) do
        syncToggles()
        local bag = getSnowBag()
        currentBag = bag or 0
        local total = resetsCount * Config.ResetAt + currentBag

        local role = LP:GetAttribute("Role")
        status.Text = "всего: " .. total
            .. " • за раунд: " .. currentBag .. " / " .. Config.ResetAt
        status2.Text = (role ~= nil and ("роль: " .. tostring(role)) or "лобби")
            .. (inGame() and " • жив" or " • мёртв/спектатор")
            .. " • ресет: " .. (Config.AutoReset and "вкл" or "выкл")
        bagLbl.Text = "бак: " .. (bag and tostring(bag) or "?") .. " / " .. Config.ResetAt
            .. " • ресетов: " .. resetsCount
        diag.Text = "alive=" .. tostring(LP:GetAttribute("Alive"))
            .. " role=" .. tostring(role)
            .. " resetDone=" .. tostring(resetDoneForRound)
    end
end)

local mini = Instance.new("TextButton", gui)
mini.Size = UDim2.new(0, 54, 0, 54)
mini.Position = win.Position
mini.BackgroundColor3 = Color3.fromRGB(22, 22, 36)
mini.Text = ""
mini.BorderSizePixel = 0
mini.Visible = false
mini.Active = true
Instance.new("UICorner", mini).CornerRadius = UDim.new(1, 0)
local miniStroke = Instance.new("UIStroke", mini)
miniStroke.Color = Color3.fromRGB(120, 140, 255)
miniStroke.Thickness = 2
miniStroke.Transparency = 0.15
local miniGrad = Instance.new("UIGradient", mini)
miniGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(36, 36, 64)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(26, 26, 46)),
})
local miniMark = Instance.new("TextLabel", mini)
miniMark.Size = UDim2.new(1, 0, 1, 0)
miniMark.BackgroundTransparency = 1
miniMark.Text = "W"
miniMark.TextColor3 = Color3.fromRGB(240, 240, 255)
miniMark.Font = Enum.Font.GothamBlack
miniMark.TextSize = 22

local miniDrag = false
local miniStartMouse = nil
mini.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        miniDrag = false
        miniStartMouse = input.Position
        startDrag(mini, input)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if miniStartMouse then
        if not isMouseDown() then miniStartMouse = nil; miniDrag = false; return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - miniStartMouse
            if delta.Magnitude > 5 then miniDrag = true end
        end
    end
end)

local minimized = false
local function toggleMin()
    minimized = not minimized
    if minimized then
        mini.Position = win.Position
        win.Visible = false
        mini.Visible = true
    else
        win.Position = mini.Position
        win.Visible = true
        mini.Visible = false
    end
end
mini.MouseButton1Click:Connect(function()
    if not miniDrag then toggleMin() end
    miniStartMouse = nil
end)
minBtn.MouseButton1Click:Connect(toggleMin)

print("[worm shadow 🪱] v49 loaded")
