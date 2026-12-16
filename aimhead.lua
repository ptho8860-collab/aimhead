-- =====================================================================
-- PHUOCTHOPC CONTROL HUB - V10.0 (BLOX FRUITS & MULTI-GAME EDITION)
-- =====================================================================

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

-- SERVICES
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

if _G.PhuocThoHubV10CleanUp then
    pcall(_G.PhuocThoHubV10CleanUp)
end

-- =====================================================================
-- CẤU HÌNH TRẠNG THÁI & THÔNG SỐ
-- =====================================================================
local Config = {
    -- Combat & Aim (Tối ưu cho Blox Fruits & Shooter)
    SilentAim = true,            -- Bẻ hướng Mouse.Hit + Raycast vào mục tiêu trong FOV
    Aimlock = false,             -- Khóa camera vào mục tiêu
    AutoAimNoKey = true,         -- True: tự khóa khi có mục tiêu trong FOV | False: giữ phím E
    AimlockKey = Enum.KeyCode.E,
    TargetMode = "Players",      -- "Players" | "Mobs" | "Both"
    TargetPart = "HumanoidRootPart", -- "HumanoidRootPart" (ổn định nhất cho Blox Fruits) hoặc "Head"
    TeamCheck = true,            -- Bỏ qua đồng đội / cùng Team
    FovRadius = 180,
    ShowFov = true,
    AimSmoothness = 0.45,
    HitboxEnabled = false,
    HitboxSize = 14,
    HitboxTransparency = 0.75,

    -- Mob Auto Farm Support
    MobScanDistance = 250,
    MaxMobEsp = 25,
    AutoFireMob = false,
    FireDelay = 0.16,

    -- Movement
    SpeedEnabled = false,
    WalkSpeed = 52,
    JumpPowerEnabled = false,
    JumpPower = 80,
    FlyEnabled = false,
    FlySpeed = 75,
    NoclipEnabled = false,
    InfJumpEnabled = false,

    -- Visuals
    HighlightEspEnabled = false,
    SkeletonEspEnabled = true,
    TracerEspEnabled = false,
    InfoEspEnabled = true,
    MobEspEnabled = false,

    -- System
    AntiAfkEnabled = true,
}

local Colors = {
    Enemy = Color3.fromRGB(255, 55, 80),
    Team = Color3.fromRGB(40, 220, 130),
    Mob = Color3.fromRGB(255, 145, 40),
    Locked = Color3.fromRGB(255, 225, 0),
    Neutral = Color3.fromRGB(255, 255, 255),
    Fov = Color3.fromRGB(255, 65, 65),
}

local DEFAULT_HITBOX_SIZE = Vector3.new(2, 2, 1)

local R15_BONES = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
}

local R6_BONES = {
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}

local connections = {}
local playerEspObjects = {}
local mobEspObjects = {}
local originalCanCollide = {}
local cachedMobs = {}
local currentLockedTarget = nil
local currentLockedIsMob = false
local hubRunning = true

local function track(conn)
    table.insert(connections, conn)
    return conn
end

local function safeDrawing(className, props)
    local ok, obj = pcall(function()
        local d = Drawing.new(className)
        if props then
            for k, v in pairs(props) do
                d[k] = v
            end
        end
        return d
    end)
    return ok and obj or nil
end

-- =====================================================================
-- HÀM HỖ TRỢ MỤC TIÊU & TEAM CHECK
-- =====================================================================
local function getScreenCenter()
    if not camera then camera = Workspace.CurrentCamera end
    if not camera then return Vector2.new(0, 0) end
    return Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y * 0.5)
end

local function getRootPart(char)
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
end

local function isSameTeam(otherPlayer)
    if not Config.TeamCheck or not otherPlayer then return false end
    if player.Team ~= nil and otherPlayer.Team ~= nil and player.Team == otherPlayer.Team then
        return true
    end
    return false
end

local function isPlayerCharacter(model)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character == model then
            return true
        end
    end
    return false
end

local function resolveTargetPart(model, isMob)
    if not model then return nil end
    if isMob then
        return model:FindFirstChild("Head")
            or model:FindFirstChild("HumanoidRootPart")
            or getRootPart(model)
    end
    return model:FindFirstChild(Config.TargetPart)
        or model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChild("Head")
end

-- =====================================================================
-- QUÉT QUÁI / NPC ĐỊNH KỲ (TÁCH LUỒNG ĐỂ KHÔNG LAG)
-- =====================================================================
local function scanMobsOnce()
    local found = {}
    local myChar = player.Character
    local myRoot = getRootPart(myChar)

    -- Ưu tiên thư mục Enemies của Blox Fruits nếu có để quét siêu nhanh
    local searchContainer = Workspace:FindFirstChild("Enemies") or Workspace

    for _, obj in ipairs(searchContainer:GetDescendants()) do
        if obj:IsA("Model") and obj ~= myChar and not isPlayerCharacter(obj) then
            local hum = obj:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local root = getRootPart(obj)
                local head = obj:FindFirstChild("Head")
                local anchor = root or head
                if anchor then
                    local dist = myRoot and math.floor((myRoot.Position - anchor.Position).Magnitude) or 0
                    if dist <= Config.MobScanDistance then
                        table.insert(found, {
                            Model = obj,
                            Humanoid = hum,
                            Root = root,
                            Head = head,
                            Distance = dist
                        })
                    end
                end
            end
        end
    end

    table.sort(found, function(a, b)
        return a.Distance < b.Distance
    end)

    if #found > Config.MaxMobEsp then
        local trimmed = {}
        for i = 1, Config.MaxMobEsp do
            trimmed[i] = found[i]
        end
        return trimmed
    end

    return found
end

task.spawn(function()
    while hubRunning do
        local needMobs = Config.MobEspEnabled
            or Config.TargetMode == "Mobs"
            or Config.TargetMode == "Both"
            or Config.AutoFireMob

        if needMobs then
            local ok, res = pcall(scanMobsOnce)
            if ok and type(res) == "table" then
                cachedMobs = res
            end
        else
            cachedMobs = {}
        end
        task.wait(0.4)
    end
end)

-- =====================================================================
-- TÌM MỤC TIÊU TRONG VÙNG FOV GIỮA MÀN HÌNH
-- =====================================================================
local function getBestTargetInFov()
    if not camera then camera = Workspace.CurrentCamera end
    if not camera then return nil, false, math.huge end

    local bestPart = nil
    local bestIsMob = false
    local shortestDist = Config.FovRadius
    local screenCenter = getScreenCenter()

    -- 1. Quét Người chơi
    if Config.TargetMode == "Players" or Config.TargetMode == "Both" then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= player and plr.Character and not isSameTeam(plr) then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                local part = resolveTargetPart(plr.Character, false)
                if hum and hum.Health > 0 and part and part:IsA("BasePart") then
                    local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local dist = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
                        if dist <= shortestDist then
                            shortestDist = dist
                            bestPart = part
                            bestIsMob = false
                        end
                    end
                end
            end
        end
    end

    -- 2. Quét Quái / NPC
    if Config.TargetMode == "Mobs" or Config.TargetMode == "Both" then
        for _, mob in ipairs(cachedMobs) do
            if mob.Model and mob.Model.Parent and mob.Humanoid and mob.Humanoid.Health > 0 then
                local part = resolveTargetPart(mob.Model, true)
                if part and part:IsA("BasePart") then
                    local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local dist = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
                        if dist <= shortestDist then
                            shortestDist = dist
                            bestPart = part
                            bestIsMob = true
                        end
                    end
                end
            end
        end
    end

    return bestPart, bestIsMob, shortestDist
end

-- =====================================================================
-- HOOK METATABLE: MOUSE.HIT / MOUSE.TARGET + RAYCAST (CHUẨN BLOX FRUITS)
-- =====================================================================
local gmt = getrawmetatable and getrawmetatable(game)
local oldIndex = nil
local oldNamecall = nil
local hookInstalled = false

if gmt and setreadonly and newcclosure and getnamecallmethod and checkcaller then
    local ok = pcall(function()
        setreadonly(gmt, false)
        oldIndex = gmt.__index
        oldNamecall = gmt.__namecall

        -- Hook Mouse.Hit & Mouse.Target để chiêu/súng Blox Fruits bay thẳng vào mục tiêu
        gmt.__index = newcclosure(function(self, key)
            if Config.SilentAim and not checkcaller() and self == mouse then
                local targetPart = currentLockedTarget
                if targetPart and targetPart.Parent then
                    if key == "Hit" then
                        return CFrame.new(targetPart.Position)
                    elseif key == "Target" then
                        return targetPart
                    elseif key == "UnitRay" then
                        local origin = camera and camera.CFrame.Position or targetPart.Position
                        return Ray.new(origin, (targetPart.Position - origin).Unit)
                    end
                end
            end
            return oldIndex(self, key)
        end)

        -- Hook Raycast cho các game bắn súng thông thường
        gmt.__namecall = newcclosure(function(self, ...)
            local args = {...}
            local method = getnamecallmethod()

            if Config.SilentAim and not checkcaller() and self == Workspace then
                local targetPart = currentLockedTarget
                if targetPart and targetPart.Parent then
                    if method == "Raycast" and typeof(args[1]) == "Vector3" and typeof(args[2]) == "Vector3" then
                        local origin = args[1]
                        args[2] = (targetPart.Position - origin).Unit * 1500
                        return oldNamecall(self, table.unpack(args))
                    elseif (method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRay") and typeof(args[1]) == "Ray" then
                        local origin = args[1].Origin
                        args[1] = Ray.new(origin, (targetPart.Position - origin).Unit * 1500)
                        return oldNamecall(self, table.unpack(args))
                    end
                end
            end

            return oldNamecall(self, ...)
        end)

        setreadonly(gmt, true)
        hookInstalled = true
    end)
end

-- =====================================================================
-- DỌN DẸP TÀI NGUYÊN & ESP
-- =====================================================================
local function clearBones(espEntry)
    if espEntry and espEntry.Bones then
        for _, line in ipairs(espEntry.Bones) do
            pcall(function() line:Remove() end)
        end
        table.clear(espEntry.Bones)
    end
end

local function clearPlayerVisuals(plr)
    local entry = playerEspObjects[plr]
    if entry then
        if entry.Tracer then pcall(function() entry.Tracer:Remove() end) end
        if entry.Label then pcall(function() entry.Label:Remove() end) end
        clearBones(entry)
        playerEspObjects[plr] = nil
    end
    if plr and plr.Character then
        local hl = plr.Character:FindFirstChild("PhuocTho_HL")
        if hl then pcall(function() hl:Destroy() end) end
    end
end

local function clearSingleMobVisuals(mobModel)
    local entry = mobEspObjects[mobModel]
    if entry then
        if entry.Tracer then pcall(function() entry.Tracer:Remove() end) end
        if entry.Label then pcall(function() entry.Label:Remove() end) end
        mobEspObjects[mobModel] = nil
    end
end

local function clearAllMobVisuals()
    for mobModel, _ in pairs(mobEspObjects) do
        clearSingleMobVisuals(mobModel)
    end
end

local function restoreNoclip()
    for part, canCollide in pairs(originalCanCollide) do
        if part and part.Parent then
            pcall(function() part.CanCollide = canCollide end)
        end
    end
    table.clear(originalCanCollide)
end

local function resetHitboxes()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr.Character then
            local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
            if hrp then
                pcall(function()
                    hrp.Size = DEFAULT_HITBOX_SIZE
                    hrp.Transparency = 1
                end)
            end
        end
    end
end

local function getCharacterBones(char, hum)
    if hum and hum.RigType == Enum.HumanoidRigType.R6 then
        return R6_BONES
    end
    if char:FindFirstChild("UpperTorso") then
        return R15_BONES
    end
    return R6_BONES
end

local function updateSkeletonEsp(char, hum, espEntry, color)
    if not Config.SkeletonEspEnabled then
        for _, line in ipairs(espEntry.Bones) do
            line.Visible = false
        end
        return
    end

    local bonePairs = getCharacterBones(char, hum)
    while #espEntry.Bones < #bonePairs do
        local line = safeDrawing("Line", { Thickness = 1.6, Transparency = 0.9, Visible = false })
        if not line then break end
        table.insert(espEntry.Bones, line)
    end

    for idx, pair in ipairs(bonePairs) do
        local line = espEntry.Bones[idx]
        if line then
            local partA = char:FindFirstChild(pair[1])
            local partB = char:FindFirstChild(pair[2])
            if partA and partB and partA:IsA("BasePart") and partB:IsA("BasePart") then
                local posA, onScreenA = camera:WorldToViewportPoint(partA.Position)
                local posB, onScreenB = camera:WorldToViewportPoint(partB.Position)
                if onScreenA and onScreenB then
                    line.From = Vector2.new(posA.X, posA.Y)
                    line.To = Vector2.new(posB.X, posB.Y)
                    line.Color = color
                    line.Visible = true
                else
                    line.Visible = false
                end
            else
                line.Visible = false
            end
        end
    end

    for idx = #bonePairs + 1, #espEntry.Bones do
        if espEntry.Bones[idx] then
            espEntry.Bones[idx].Visible = false
        end
    end
end

-- =====================================================================
-- GIAO DIỆN RAYFIELD UI V10.0
-- =====================================================================
-- Palette riêng của menu, chỉ áp dụng khi mở hoặc khi chọn màu.
local rgb = Color3.fromRGB
local mint = {
    TextColor = rgb(228, 242, 239),
    Background = rgb(18, 30, 34), Topbar = rgb(26, 43, 47), Shadow = rgb(9, 16, 18),
    NotificationBackground = rgb(26, 43, 47), NotificationActionsBackground = rgb(197, 233, 222),
    TabBackground = rgb(32, 49, 53), TabStroke = rgb(61, 84, 85),
    TabBackgroundSelected = rgb(166, 224, 207), TabTextColor = rgb(213, 231, 228),
    SelectedTabTextColor = rgb(18, 44, 39),
    ElementBackground = rgb(27, 43, 47), ElementBackgroundHover = rgb(35, 55, 58),
    SecondaryElementBackground = rgb(22, 36, 40), ElementStroke = rgb(50, 72, 75),
    SecondaryElementStroke = rgb(43, 61, 65),
    SliderBackground = rgb(48, 91, 88), SliderProgress = rgb(77, 145, 129), SliderStroke = rgb(128, 201, 178),
    ToggleBackground = rgb(21, 34, 38), ToggleEnabled = rgb(159, 224, 200),
    ToggleDisabled = rgb(109, 125, 130), ToggleEnabledStroke = rgb(190, 238, 218),
    ToggleDisabledStroke = rgb(128, 143, 147), ToggleEnabledOuterStroke = rgb(94, 148, 135),
    ToggleDisabledOuterStroke = rgb(62, 80, 84), DropdownSelected = rgb(50, 78, 77),
    DropdownUnselected = rgb(29, 45, 49), InputBackground = rgb(23, 37, 41),
    InputStroke = rgb(73, 98, 100), PlaceholderColor = rgb(169, 191, 191),
}
local themeNames = { "Bạc hà đêm", "Tím thạch anh", "Đại dương", "Hổ phách" }
local menuThemes = {
    [themeNames[1]] = mint,
    [themeNames[2]] = "Amethyst",
    [themeNames[3]] = "Ocean",
    [themeNames[4]] = "AmberGlow",
}
local activeThemeName = themeNames[1]

local Window = Rayfield:CreateWindow({
    Theme = mint,
    ToggleUIKeybind = Enum.KeyCode.Backquote,
    Name = "PHUOCTHOPC HUB v10.0 | BLOX FRUITS & PVP",
    LoadingTitle = "PhuocThoPC  /  Control Hub",
    LoadingSubtitle = "V10  •  Bạc hà đêm",
    ConfigurationSaving = { Enabled = false },
    Discord = { Enabled = false },
    KeySystem = false
})

local TabCombat = Window:CreateTab("⚔️ Combat", 4483362458)
local TabMovement = Window:CreateTab("🏃 Movement", 4483362458)
local TabVisuals = Window:CreateTab("👁️ Visuals", 4483362458)
local TabSystem = Window:CreateTab("⚙️ System", 4483362458)

-- TAB COMBAT
TabCombat:CreateSection("Aimbot & Silent Aim (Hỗ trợ Blox Fruits)")

TabCombat:CreateToggle({
    Name = "Silent Aim (Bẻ hướng chiêu / súng vào mục tiêu)",
    CurrentValue = Config.SilentAim,
    Callback = function(v) Config.SilentAim = v end,
})

TabCombat:CreateToggle({
    Name = "Camera Aimlock (Khóa góc nhìn vào mục tiêu)",
    CurrentValue = Config.Aimlock,
    Callback = function(v) Config.Aimlock = v end,
})

TabCombat:CreateToggle({
    Name = "Tự động khóa khi có mục tiêu (Tắt = Giữ phím E)",
    CurrentValue = Config.AutoAimNoKey,
    Callback = function(v) Config.AutoAimNoKey = v end,
})

TabCombat:CreateDropdown({
    Name = "Đối tượng ưu tiên (Target Mode)",
    Options = { "Players", "Mobs", "Both" },
    CurrentOption = { Config.TargetMode },
    MultipleOptions = false,
    Callback = function(selected)
        local val = type(selected) == "table" and selected[1] or selected
        if val then Config.TargetMode = val end
    end,
})

TabCombat:CreateDropdown({
    Name = "Vị trí ngắm người chơi (Target Part)",
    Options = { "HumanoidRootPart", "Head" },
    CurrentOption = { Config.TargetPart },
    MultipleOptions = false,
    Callback = function(selected)
        local val = type(selected) == "table" and selected[1] or selected
        if val then Config.TargetPart = val end
    end,
})

TabCombat:CreateToggle({
    Name = "Team Check (Bỏ qua đồng đội)",
    CurrentValue = Config.TeamCheck,
    Callback = function(v) Config.TeamCheck = v end,
})

TabCombat:CreateSlider({
    Name = "Bán kính FOV (Giữa màn hình)",
    Range = { 40, 450 },
    Increment = 5,
    CurrentValue = Config.FovRadius,
    Callback = function(v) Config.FovRadius = v end,
})

TabCombat:CreateSlider({
    Name = "Độ bám Camera (Smoothness)",
    Range = { 10, 100 },
    Increment = 5,
    CurrentValue = math.floor(Config.AimSmoothness * 100),
    Callback = function(v) Config.AimSmoothness = v / 100 end,
})

TabCombat:CreateToggle({
    Name = "Hiển thị vòng tròn FOV",
    CurrentValue = Config.ShowFov,
    Callback = function(v) Config.ShowFov = v end,
})

TabCombat:CreateSection("Hitbox & Auto Attack Quái")

TabCombat:CreateToggle({
    Name = "Mở rộng Hitbox người chơi",
    CurrentValue = Config.HitboxEnabled,
    Callback = function(v)
        Config.HitboxEnabled = v
        if not v then resetHitboxes() end
    end,
})

TabCombat:CreateSlider({
    Name = "Kích thước Hitbox",
    Range = { 2, 40 },
    Increment = 1,
    CurrentValue = Config.HitboxSize,
    Callback = function(v) Config.HitboxSize = v end,
})

TabCombat:CreateToggle({
    Name = "Tự động đánh / bắn khi khóa quái",
    CurrentValue = Config.AutoFireMob,
    Callback = function(v) Config.AutoFireMob = v end,
})

-- TAB MOVEMENT
TabMovement:CreateSection("Di chuyển & Bay")

TabMovement:CreateToggle({
    Name = "Speed Hack",
    CurrentValue = Config.SpeedEnabled,
    Callback = function(v) Config.SpeedEnabled = v end,
})

TabMovement:CreateSlider({
    Name = "WalkSpeed",
    Range = { 16, 220 },
    Increment = 2,
    CurrentValue = Config.WalkSpeed,
    Callback = function(v) Config.WalkSpeed = v end,
})

TabMovement:CreateToggle({
    Name = "Custom JumpPower",
    CurrentValue = Config.JumpPowerEnabled,
    Callback = function(v) Config.JumpPowerEnabled = v end,
})

TabMovement:CreateSlider({
    Name = "JumpPower",
    Range = { 50, 250 },
    Increment = 5,
    CurrentValue = Config.JumpPower,
    Callback = function(v) Config.JumpPower = v end,
})

TabMovement:CreateToggle({
    Name = "Fly Mode (WASD + Space / Shift)",
    CurrentValue = Config.FlyEnabled,
    Callback = function(v) Config.FlyEnabled = v end,
})

TabMovement:CreateSlider({
    Name = "Fly Speed",
    Range = { 15, 300 },
    Increment = 5,
    CurrentValue = Config.FlySpeed,
    Callback = function(v) Config.FlySpeed = v end,
})

TabMovement:CreateToggle({
    Name = "Noclip (Xuyên tường)",
    CurrentValue = Config.NoclipEnabled,
    Callback = function(v)
        Config.NoclipEnabled = v
        if not v then restoreNoclip() end
    end,
})

TabMovement:CreateToggle({
    Name = "Infinite Jump",
    CurrentValue = Config.InfJumpEnabled,
    Callback = function(v) Config.InfJumpEnabled = v end,
})

-- TAB VISUALS
TabVisuals:CreateSection("ESP Người chơi & Quái")

TabVisuals:CreateToggle({
    Name = "Skeleton ESP (Khung xương R15 / R6)",
    CurrentValue = Config.SkeletonEspEnabled,
    Callback = function(v)
        Config.SkeletonEspEnabled = v
        if not v then
            for _, entry in pairs(playerEspObjects) do
                for _, line in ipairs(entry.Bones) do
                    line.Visible = false
                end
            end
        end
    end,
})

TabVisuals:CreateToggle({
    Name = "Highlight ESP (Người chơi)",
    CurrentValue = Config.HighlightEspEnabled,
    Callback = function(v) Config.HighlightEspEnabled = v end,
})

TabVisuals:CreateToggle({
    Name = "Info Tag ESP (Tên + HP + Khoảng cách)",
    CurrentValue = Config.InfoEspEnabled,
    Callback = function(v) Config.InfoEspEnabled = v end,
})

TabVisuals:CreateToggle({
    Name = "Tracer Line ESP",
    CurrentValue = Config.TracerEspEnabled,
    Callback = function(v) Config.TracerEspEnabled = v end,
})

TabVisuals:CreateToggle({
    Name = "ESP Quái / NPC trong map (Mob ESP)",
    CurrentValue = Config.MobEspEnabled,
    Callback = function(v)
        Config.MobEspEnabled = v
        if not v then clearAllMobVisuals() end
    end,
})

-- TAB SYSTEM
TabSystem:CreateSection("Giao diện")
TabSystem:CreateDropdown({
    Name = "Bảng màu menu",
    Options = themeNames,
    CurrentOption = { activeThemeName },
    MultipleOptions = false,
    Callback = function(selection)
        local name = type(selection) == "table" and selection[1] or selection
        if menuThemes[name] and name ~= activeThemeName then
            Window.ModifyTheme(menuThemes[name])
            activeThemeName = name
        end
    end,
})

TabSystem:CreateSection("Tiện ích hệ thống")

TabSystem:CreateToggle({
    Name = "Anti-AFK",
    CurrentValue = Config.AntiAfkEnabled,
    Callback = function(v) Config.AntiAfkEnabled = v end,
})

TabSystem:CreateButton({
    Name = "🔄 Rejoin Server",
    Callback = function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player)
    end,
})

TabSystem:CreateButton({
    Name = "📋 Copy JobId",
    Callback = function()
        if setclipboard then
            setclipboard(tostring(game.JobId))
            Rayfield:Notify({ Title = "System", Content = "Đã copy JobId!", Duration = 2 })
        end
    end,
})

TabSystem:CreateButton({
    Name = "🗑️ Dọn dẹp & Tắt Hub",
    Callback = function()
        if _G.PhuocThoHubV10CleanUp then
            pcall(_G.PhuocThoHubV10CleanUp)
        end
        Rayfield:Destroy()
    end,
})

-- =====================================================================
-- VÒNG LẶP RENDER (ƯU TIÊN CAO ĐỂ KHÔNG BỊ GAME GHI ĐÈ CAMERA)
-- =====================================================================
local fovCircle = safeDrawing("Circle", {
    Thickness = 1.6,
    Color = Colors.Fov,
    Filled = false,
    Transparency = 0.8,
    NumSides = 64,
    Visible = false
})

track(player.Idled:Connect(function()
    if Config.AntiAfkEnabled then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

track(UserInputService.JumpRequest:Connect(function()
    if Config.InfJumpEnabled then
        local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end))

track(Players.PlayerRemoving:Connect(function(plr)
    clearPlayerVisuals(plr)
end))

track(player.CharacterAdded:Connect(function()
    restoreNoclip()
end))

local lastShotTime = 0
local renderStepName = "PhuocThoHubV10_Render"

RunService:BindToRenderStep(renderStepName, Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not hubRunning then return end
    if not camera then camera = Workspace.CurrentCamera end
    if not camera then return end

    local screenCenter = getScreenCenter()
    local targetPart, isMob, screenDist = getBestTargetInFov()
    currentLockedTarget = targetPart
    currentLockedIsMob = isMob

    -- 1. Vòng FOV giữa màn hình
    if fovCircle then
        fovCircle.Position = screenCenter
        fovCircle.Radius = Config.FovRadius
        fovCircle.Color = targetPart and Colors.Locked or Colors.Fov
        fovCircle.Visible = Config.ShowFov and (Config.SilentAim or Config.Aimlock)
    end

    -- 2. Camera Aimlock (chạy sau Camera mặc định của game nên không bị giật ngược)
    local keyHeld = Config.AutoAimNoKey or UserInputService:IsKeyDown(Config.AimlockKey)
    if Config.Aimlock and keyHeld and targetPart and targetPart.Parent then
        local desiredCF = CFrame.lookAt(camera.CFrame.Position, targetPart.Position)
        camera.CFrame = camera.CFrame:Lerp(desiredCF, math.clamp(Config.AimSmoothness, 0.05, 1))
    end

    -- 3. Auto Fire khi đang khóa quái
    if Config.AutoFireMob and isMob and targetPart and screenDist <= 55 then
        if (os.clock() - lastShotTime) >= Config.FireDelay then
            lastShotTime = os.clock()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then pcall(function() tool:Activate() end) end
            if mouse1click then pcall(function() mouse1click() end) end
        end
    end

    -- 4. Di chuyển nhân vật
    local char = player.Character
    local root = getRootPart(char)
    local hum = char and char:FindFirstChildOfClass("Humanoid")

    if char and hum then
        if Config.SpeedEnabled then
            hum.WalkSpeed = Config.WalkSpeed
        end
        if Config.JumpPowerEnabled then
            hum.UseJumpPower = true
            hum.JumpPower = Config.JumpPower
        end

        if Config.NoclipEnabled then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if originalCanCollide[part] == nil then
                        originalCanCollide[part] = part.CanCollide
                    end
                    part.CanCollide = false
                end
            end
        end

        if Config.FlyEnabled and root then
            hum.PlatformStand = true
            local moveDir = Vector3.zero
            local camCF = camera.CFrame
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += camCF.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= camCF.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= camCF.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += camCF.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.new(0, 1, 0) end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then moveDir -= Vector3.new(0, 1, 0) end

            if moveDir.Magnitude > 0 then
                root.CFrame = root.CFrame + (moveDir.Unit * Config.FlySpeed * dt)
            end
            root.AssemblyLinearVelocity = Vector3.zero
        elseif hum.PlatformStand then
            hum.PlatformStand = false
        end
    end

    -- 5. Player ESP & Hitbox
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= player and plr.Character then
            local tChar = plr.Character
            local tRoot = getRootPart(tChar)
            local tHum = tChar:FindFirstChildOfClass("Humanoid")

            if tRoot and tHum and tHum.Health > 0 then
                local sameTeam = isSameTeam(plr)
                local isLockedPlr = targetPart and targetPart:IsDescendantOf(tChar)
                local activeColor = isLockedPlr and Colors.Locked or (sameTeam and Colors.Team or Colors.Enemy)

                if Config.HitboxEnabled and not sameTeam then
                    tRoot.Size = Vector3.new(Config.HitboxSize, Config.HitboxSize, Config.HitboxSize)
                    tRoot.Transparency = Config.HitboxTransparency
                    tRoot.CanCollide = false
                else
                    tRoot.Size = DEFAULT_HITBOX_SIZE
                    tRoot.Transparency = 1
                end

                local hl = tChar:FindFirstChild("PhuocTho_HL")
                if Config.HighlightEspEnabled then
                    if not hl then
                        hl = Instance.new("Highlight")
                        hl.Name = "PhuocTho_HL"
                        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                        hl.Parent = tChar
                    end
                    hl.Enabled = true
                    hl.FillColor = activeColor
                    hl.OutlineColor = Colors.Neutral
                    hl.FillTransparency = 0.6
                    hl.OutlineTransparency = 0.2
                elseif hl then
                    hl.Enabled = false
                end

                if not playerEspObjects[plr] then
                    playerEspObjects[plr] = {
                        Tracer = safeDrawing("Line", { Thickness = 1.5, Transparency = 0.85, Visible = false }),
                        Label = safeDrawing("Text", { Size = 14, Center = true, Outline = true, Font = Drawing.Fonts.Plex, Visible = false }),
                        Bones = {}
                    }
                end

                local esp = playerEspObjects[plr]
                local screenPos, onScreen = camera:WorldToViewportPoint(tRoot.Position)

                if onScreen then
                    if esp.Tracer then
                        if Config.TracerEspEnabled then
                            esp.Tracer.From = Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y)
                            esp.Tracer.To = Vector2.new(screenPos.X, screenPos.Y)
                            esp.Tracer.Color = activeColor
                            esp.Tracer.Visible = true
                        else
                            esp.Tracer.Visible = false
                        end
                    end

                    if esp.Label then
                        if Config.InfoEspEnabled then
                            local distStuds = root and math.floor((root.Position - tRoot.Position).Magnitude) or 0
                            local hpText = string.format("%d/%d", math.floor(tHum.Health), math.floor(tHum.MaxHealth))
                            esp.Label.Text = string.format("%s | HP %s | %d studs", plr.DisplayName, hpText, distStuds)
                            esp.Label.Position = Vector2.new(screenPos.X, screenPos.Y - 24)
                            esp.Label.Color = activeColor
                            esp.Label.Visible = true
                        else
                            esp.Label.Visible = false
                        end
                    end

                    updateSkeletonEsp(tChar, tHum, esp, activeColor)
                else
                    if esp.Tracer then esp.Tracer.Visible = false end
                    if esp.Label then esp.Label.Visible = false end
                    for _, line in ipairs(esp.Bones) do
                        line.Visible = false
                    end
                end
            else
                clearPlayerVisuals(plr)
            end
        end
    end

    -- 6. Mob ESP
    if Config.MobEspEnabled then
        local activeMobSet = {}
        for _, mob in ipairs(cachedMobs) do
            local mModel = mob.Model
            local mAnchor = mob.Head or mob.Root
            if mModel and mModel.Parent and mAnchor and mob.Humanoid and mob.Humanoid.Health > 0 then
                activeMobSet[mModel] = true

                if not mobEspObjects[mModel] then
                    mobEspObjects[mModel] = {
                        Tracer = safeDrawing("Line", { Thickness = 1.4, Transparency = 0.85, Visible = false }),
                        Label = safeDrawing("Text", { Size = 13, Center = true, Outline = true, Font = Drawing.Fonts.Plex, Visible = false })
                    }
                end

                local mEsp = mobEspObjects[mModel]
                local screenPos, onScreen = camera:WorldToViewportPoint(mAnchor.Position)

                if onScreen then
                    local mobColor = (targetPart and targetPart:IsDescendantOf(mModel)) and Colors.Locked or Colors.Mob
                    if mEsp.Tracer then
                        if Config.TracerEspEnabled then
                            mEsp.Tracer.From = Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y)
                            mEsp.Tracer.To = Vector2.new(screenPos.X, screenPos.Y)
                            mEsp.Tracer.Color = mobColor
                            mEsp.Tracer.Visible = true
                        else
                            mEsp.Tracer.Visible = false
                        end
                    end

                    if mEsp.Label then
                        if Config.InfoEspEnabled then
                            mEsp.Label.Text = string.format("[NPC] %s | HP %d | %d studs", mModel.Name, math.floor(mob.Humanoid.Health), mob.Distance)
                            mEsp.Label.Position = Vector2.new(screenPos.X, screenPos.Y - 20)
                            mEsp.Label.Color = mobColor
                            mEsp.Label.Visible = true
                        else
                            mEsp.Label.Visible = false
                        end
                    end
                else
                    if mEsp.Tracer then mEsp.Tracer.Visible = false end
                    if mEsp.Label then mEsp.Label.Visible = false end
                end
            end
        end

        for trackedModel, _ in pairs(mobEspObjects) do
            if not activeMobSet[trackedModel] or not trackedModel.Parent then
                clearSingleMobVisuals(trackedModel)
            end
        end
    else
        clearAllMobVisuals()
    end
end)

-- =====================================================================
-- DỌN DẸP TOÀN BỘ KHI TẮT HUB
-- =====================================================================
_G.PhuocThoHubV10CleanUp = function()
    hubRunning = false
    Config.SilentAim = false
    Config.Aimlock = false
    Config.AutoFireMob = false
    Config.FlyEnabled = false
    Config.NoclipEnabled = false
    Config.HitboxEnabled = false

    pcall(function()
        RunService:UnbindFromRenderStep(renderStepName)
    end)

    for _, conn in ipairs(connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(connections)

    if fovCircle then
        pcall(function() fovCircle:Remove() end)
        fovCircle = nil
    end

    for plr, _ in pairs(playerEspObjects) do
        clearPlayerVisuals(plr)
    end

    clearAllMobVisuals()
    restoreNoclip()
    resetHitboxes()

    if player.Character then
        local hum = player.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.PlatformStand = false
            hum.WalkSpeed = 16
            hum.JumpPower = 50
        end
    end
end

Rayfield:Notify({
    Title = "PHUOCTHOPC HUB v10.0",
    Content = hookInstalled and "Đã tải v10.0 (Mouse.Hit Silent Aim + Camera Aimlock)!" or "Đã tải v10.0 (Camera Aimlock + Skeleton ESP).",
    Duration = 3
})
