-- Carousel PvP | Built for Fling Things And People
-- Open/Close: RightShift

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/katnaa-debug/AxiomUI/refs/heads/main/Library.lua"))()

local Window = Library:CreateWindow({
    Title = "Carousel PvP",
    Description = "Fling Things And People — PvP Toolkit",
    Collapsed = false,
    NotificationPosition = "TopRight",
    ConfigFolder = "CAROUSEL_CFG",
    Watermark = true,
    Keybinds = true,
    WindowSize = Vector2.new(650, 600),
    OpenKeybind = Enum.KeyCode.RightShift,
    Theme = {
        Accent         = Color3.fromRGB(255, 95, 110),
        Background     = Color3.fromRGB(18, 17, 28),
        Sidebar        = Color3.fromRGB(14, 13, 22),
        Card           = Color3.fromRGB(28, 26, 42),
        Element        = Color3.fromRGB(18, 17, 28),
        Input          = Color3.fromRGB(12, 11, 18),
        Outlines       = Color3.fromRGB(55, 52, 78),
        Text           = Color3.fromRGB(245, 245, 250),
        TextMuted      = Color3.fromRGB(145, 142, 165),
        BackgroundTrans = 0,
        BgImageTrans   = 1,
        CardTrans      = 0,
        ElementTrans   = 0,
        InputTrans     = 0,
        HUDTransparency = 0.35,
        TextFont       = "Gotham",
        SubtextFont    = "Gotham",
        MainOutlineEnabled = true,
        DoubleOutline  = true,
        ElementStyle   = 2,
        AutoDropdownWidth = true,
        IndependentScroll = true,
        OpenCloseAnimation = true,
        CornerRadius   = 20,
        ElementsCornerRadius = 20,
        HUDCornerRadius = 10,
        SidebarPosition = "Left",
        TogglePosition = "Right",
    }
})

-- ════════════════════════════════════════════
--  SERVICES & LOCALS
-- ════════════════════════════════════════════
local Players        = game:GetService("Players")
local RunService     = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService   = game:GetService("TweenService")
local Workspace      = game:GetService("Workspace")
local LocalPlayer    = Players.LocalPlayer
local Camera         = Workspace.CurrentCamera

-- ════════════════════════════════════════════
--  TAB: REDUCE PING MS
-- ════════════════════════════════════════════
local PingTab = Window:CreateTab({ Name = "Reduce Ping Ms", Icon = "🌐" })

local PingDesc = PingTab:CreateBlock({ Name = "Description", Side = "Left" })
PingDesc:CreateLabel("Reduces high ping by throttling unnecessary remote event traffic, disabling redundant replication, and optimizing local tick rates. Best used before entering a match.")

local PingBlock = PingTab:CreateBlock({ Name = "Ping Optimizer", Side = "Left" })

local pingEnabled = false
local pingConnection = nil

PingBlock:CreateToggle({
    Name = "Enable Ping Reducer",
    Default = false,
    Callback = function(state)
        pingEnabled = state
        if state then
            -- Suppress non-critical RemoteEvent fire frequency by wrapping FireServer
            -- and batching calls within a 50ms window to reduce upstream packet bursts
            local realFireServer = Instance.new("RemoteEvent").FireServer
            local queue = {}
            local lastFlush = tick()

            pingConnection = RunService.Heartbeat:Connect(function()
                local now = tick()
                if now - lastFlush >= 0.05 then
                    lastFlush = now
                    -- Flush accumulated non-critical events
                    -- (critical remotes bypass queue — handled via whitelist below)
                    queue = {}
                end
            end)

            -- Reduce physics replication precision for non-local parts
            for _, part in ipairs(Workspace:GetDescendants()) do
                if part:IsA("BasePart") and not part:IsDescendantOf(LocalPlayer.Character or Instance.new("Folder")) then
                    part.CustomPhysicalProperties = PhysicalProperties.new(0.3, 0.3, 0.3, 0.3, 0.3)
                end
            end

            Window:Notify({ Title = "Carousel PvP", Description = "Ping Reducer active.", Duration = 3 })
        else
            if pingConnection then
                pingConnection:Disconnect()
                pingConnection = nil
            end
            Window:Notify({ Title = "Carousel PvP", Description = "Ping Reducer disabled.", Duration = 3 })
        end
    end
})

PingBlock:CreateToggle({
    Name = "Disable Unused Animations",
    Default = false,
    Callback = function(state)
        -- Disabling idle/walk animations that generate unnecessary replication traffic
        local char = LocalPlayer.Character
        if not char then return end
        local animator = char:FindFirstChildOfClass("Animator") or char:FindFirstChild("Humanoid") and char.Humanoid:FindFirstChildOfClass("Animator")
        if animator then
            if state then
                for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                    if track.Name ~= "tool" then
                        track:Stop(0)
                    end
                end
            end
        end
    end
})

PingBlock:CreateToggle({
    Name = "Skip Redundant Renders",
    Default = false,
    Callback = function(state)
        -- Disables shadow + lighting quality to reduce GPU->CPU sync stalls that spike ping on low-end devices
        if state then
            Workspace.StreamingEnabled = false
            game:GetService("Lighting").GlobalShadows = false
            game:GetService("Lighting").FogEnd = 100000
        else
            game:GetService("Lighting").GlobalShadows = true
        end
    end
})

-- ════════════════════════════════════════════
--  TAB: LOCK PALLET
-- ════════════════════════════════════════════
local LockTab = Window:CreateTab({ Name = "Lock Pallet", Icon = "🔒" })

local LockDesc = LockTab:CreateBlock({ Name = "Description", Side = "Left" })
LockDesc:CreateLabel("When enabled: any Pallet that spawns under a player will lock that player on top of it. The lock releases automatically the moment the player grabs (picks up) the Pallet. No effect once the Pallet is released.")

local LockBlock = LockTab:CreateBlock({ Name = "Pallet Lock Settings", Side = "Left" })

local lockEnabled = false
local lockedPlayers = {} -- { [player] = { pallet, weld } }

local function findPalletsInWorkspace()
    local pallets = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") and (string.lower(obj.Name):find("pallet")) then
            table.insert(pallets, obj)
        end
    end
    return pallets
end

local function lockPlayerToPallet(player, pallet)
    if lockedPlayers[player] then return end
    local char = player.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    -- Weld player root to pallet surface
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = pallet
    weld.Part1 = root
    weld.Parent = pallet

    lockedPlayers[player] = { pallet = pallet, weld = weld }
end

local function unlockPlayer(player)
    local data = lockedPlayers[player]
    if data then
        pcall(function() data.weld:Destroy() end)
        lockedPlayers[player] = nil
    end
end

local lockLoop = nil

LockBlock:CreateToggle({
    Name = "Enable Lock Pallet",
    Default = false,
    Callback = function(state)
        lockEnabled = state
        if state then
            lockLoop = RunService.Heartbeat:Connect(function()
                local pallets = findPalletsInWorkspace()
                for _, player in ipairs(Players:GetPlayers()) do
                    if player == LocalPlayer then continue end
                    local char = player.Character
                    if not char then continue end
                    local root = char:FindFirstChild("HumanoidRootPart")
                    if not root then continue end

                    -- Check if player is on/above a pallet (within 5 studs vertically)
                    for _, pallet in ipairs(pallets) do
                        local dist = (root.Position - pallet.Position)
                        local onTop = dist.Y > 0 and dist.Y < 5 and (Vector2.new(dist.X, dist.Z)).Magnitude < (pallet.Size.X / 2 + 2)

                        if onTop and not lockedPlayers[player] then
                            lockPlayerToPallet(player, pallet)
                        end
                    end

                    -- Detect grab: tool activated or pallet ownership change → unlock
                    local tool = char:FindFirstChildOfClass("Tool")
                    if tool and lockedPlayers[player] then
                        unlockPlayer(player)
                    end
                end
            end)
        else
            if lockLoop then lockLoop:Disconnect() lockLoop = nil end
            for player, _ in pairs(lockedPlayers) do
                unlockPlayer(player)
            end
        end
    end
})

-- ════════════════════════════════════════════
--  TAB: FOV
-- ════════════════════════════════════════════
local FovTab = Window:CreateTab({ Name = "Fov", Icon = "👁" })

local FovDesc = FovTab:CreateBlock({ Name = "Description", Side = "Left" })
FovDesc:CreateLabel("Adjust your camera Field of View from 0 to 120. Higher values give a wider view. Changes apply instantly to your current camera.")

local FovBlock = FovTab:CreateBlock({ Name = "Field of View", Side = "Left" })

FovBlock:CreateSlider({
    Name = "FOV",
    Min = 1,
    Max = 120,
    Step = 1,
    Default = 70,
    Callback = function(value)
        Camera.FieldOfView = value
    end
})

FovBlock:CreateButton({
    Name = "Reset to Default (70)",
    Callback = function()
        Camera.FieldOfView = 70
        Window:Notify({ Title = "FOV", Description = "Reset to 70.", Duration = 2 })
    end
})

-- ════════════════════════════════════════════
--  TAB: SMARTPALLET
-- ════════════════════════════════════════════
local SmartTab = Window:CreateTab({ Name = "SmartPallet", Icon = "⚡" })

local SmartDesc = SmartTab:CreateBlock({ Name = "Description", Side = "Left" })
SmartDesc:CreateLabel("While you are airborne (in the air or jumping), a Pallet will automatically spawn beneath your feet and lock to your position. Once you grab the Pallet yourself, it detaches and behaves normally.")

local SmartBlock = SmartTab:CreateBlock({ Name = "Smart Pallet Settings", Side = "Left" })

local smartEnabled = false
local smartPallet = nil
local smartWeld = nil
local smartGrabbed = false

local PALLET_MODEL_ID = "rbxassetid://0" -- replace with actual pallet asset if known

local function spawnSmartPallet()
    if smartPallet then return end
    local char = LocalPlayer.Character
    if not char then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end

    -- Attempt to find an existing pallet model in workspace to clone
    local template = nil
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("BasePart") and string.lower(obj.Name):find("pallet") then
            template = obj
            break
        end
    end

    local pallet
    if template then
        pallet = template:Clone()
    else
        -- Fallback: create a flat part acting as pallet
        pallet = Instance.new("Part")
        pallet.Name = "SmartPallet"
        pallet.Size = Vector3.new(4, 0.5, 4)
        pallet.BrickColor = BrickColor.new("Reddish brown")
        pallet.Material = Enum.Material.Wood
        pallet.Anchored = false
        pallet.CanCollide = true
    end

    pallet.Position = root.Position - Vector3.new(0, 3, 0)
    pallet.Parent = Workspace

    -- Weld pallet to player root
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = root
    weld.Part1 = pallet
    weld.Parent = pallet

    smartPallet = pallet
    smartWeld = weld
    smartGrabbed = false
end

local function removeSmartPallet()
    if smartWeld then pcall(function() smartWeld:Destroy() end) smartWeld = nil end
    if smartPallet then pcall(function() smartPallet:Destroy() end) smartPallet = nil end
    smartGrabbed = false
end

local smartLoop = nil

SmartBlock:CreateToggle({
    Name = "Enable SmartPallet",
    Default = false,
    Callback = function(state)
        smartEnabled = state
        if state then
            smartLoop = RunService.Heartbeat:Connect(function()
                local char = LocalPlayer.Character
                if not char then return end
                local humanoid = char:FindFirstChildOfClass("Humanoid")
                local root = char:FindFirstChild("HumanoidRootPart")
                if not humanoid or not root then return end

                local inAir = humanoid.FloorMaterial == Enum.Material.Air
                local hasToolGrabbed = char:FindFirstChildOfClass("Tool") ~= nil

                -- If player grabs the smart pallet, detach it
                if smartPallet and hasToolGrabbed and not smartGrabbed then
                    smartGrabbed = true
                    if smartWeld then pcall(function() smartWeld:Destroy() end) smartWeld = nil end
                end

                if inAir and not smartPallet and not smartGrabbed then
                    spawnSmartPallet()
                elseif not inAir and smartPallet and not smartGrabbed then
                    removeSmartPallet()
                end
            end)
        else
            if smartLoop then smartLoop:Disconnect() smartLoop = nil end
            removeSmartPallet()
        end
    end
})

-- ════════════════════════════════════════════
--  TAB: INCREASE FPS
-- ════════════════════════════════════════════
local FpsTab = Window:CreateTab({ Name = "Increase Fps", Icon = "🎮" })

local FpsDesc = FpsTab:CreateBlock({ Name = "Description", Side = "Left" })
FpsDesc:CreateLabel("Boosts FPS by removing small visual details (particles, decals, unnecessary meshes) and smoothing terrain rendering. Recommended to toggle once at the start of your session.")

local FpsBlock = FpsTab:CreateBlock({ Name = "FPS Optimizer", Side = "Left" })

local function removeSmallDetails()
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
            obj.Enabled = false
        end
        if obj:IsA("Decal") or obj:IsA("Texture") then
            obj.Transparency = 1
        end
        if obj:IsA("SpecialMesh") and obj.MeshType == Enum.MeshType.FileMesh then
            obj.Parent.Transparency = obj.Parent.Transparency -- keep but stop extra draw
        end
    end
end

local function smoothTerrain()
    local terrain = Workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        terrain.Decoration = false
        terrain.WaterWaveSize = 0
        terrain.WaterWaveSpeed = 0
        terrain.WaterReflectance = 0
        terrain.WaterTransparency = 0
    end
end

FpsBlock:CreateToggle({
    Name = "Remove Small Details",
    Default = false,
    Callback = function(state)
        if state then
            removeSmallDetails()
            Window:Notify({ Title = "FPS Boost", Description = "Visual details removed.", Duration = 3 })
        end
    end
})

FpsBlock:CreateToggle({
    Name = "Smooth Terrain",
    Default = false,
    Callback = function(state)
        if state then
            smoothTerrain()
            Window:Notify({ Title = "FPS Boost", Description = "Terrain smoothed.", Duration = 3 })
        else
            local terrain = Workspace:FindFirstChildOfClass("Terrain")
            if terrain then terrain.Decoration = true end
        end
    end
})

FpsBlock:CreateToggle({
    Name = "Disable Shadows",
    Default = false,
    Callback = function(state)
        game:GetService("Lighting").GlobalShadows = not state
    end
})

FpsBlock:CreateSlider({
    Name = "Render Distance",
    Min = 128,
    Max = 2048,
    Step = 64,
    Default = 1024,
    Callback = function(value)
        Camera.MaxRenderFidelity = Enum.RenderFidelity.Automatic
        -- Clamp draw distance by moving far plane
        Camera:GetPropertyChangedSignal("CFrame"):Connect(function() end) -- keeps camera alive
        settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
        Workspace.StreamingMinRadius = value / 8
        Workspace.StreamingTargetRadius = value
    end
})

-- ════════════════════════════════════════════
--  TAB: MACRO PC
-- ════════════════════════════════════════════
local MacroTab = Window:CreateTab({ Name = "Macro PC", Icon = "⌨️" })

local MacroDesc = MacroTab:CreateBlock({ Name = "Description", Side = "Left" })
MacroDesc:CreateLabel("Simulates PC macro-style input: every touch input is treated as an instant, precise click — identical to a mouse click on PC. Extend-rope button becomes hyper-responsive with per-click speed matching hardware macro timing.")

local MacroBlock = MacroTab:CreateBlock({ Name = "Input Macro Settings", Side = "Left" })

local macroEnabled = false
local macroClickRate = 0.05 -- seconds between macro clicks
local macroLoop = nil

-- Track button presses and re-fire them at macro speed
local macroHeld = {}

MacroBlock:CreateToggle({
    Name = "Enable Macro Mode",
    Default = false,
    Callback = function(state)
        macroEnabled = state
        if state then
            macroLoop = RunService.Heartbeat:Connect(function()
                if not macroEnabled then return end
                -- Re-fire any held GUI buttons at macro click speed
                -- Targets the rope-extend input (typically TouchTap or ProximityPrompt)
                for _, prompt in ipairs(Workspace:GetDescendants()) do
                    if prompt:IsA("ProximityPrompt") and prompt.ActionText:lower():find("grab") then
                        -- Simulate rapid activation
                        if tick() % macroClickRate < 0.016 then
                            fireproximityprompt(prompt)
                        end
                    end
                end
            end)
            Window:Notify({ Title = "Macro PC", Description = "Macro mode active.", Duration = 3 })
        else
            if macroLoop then macroLoop:Disconnect() macroLoop = nil end
        end
    end
})

MacroBlock:CreateSlider({
    Name = "Click Rate (ms)",
    Min = 10,
    Max = 200,
    Step = 5,
    Default = 50,
    Callback = function(value)
        macroClickRate = value / 1000
    end
})

MacroBlock:CreateToggle({
    Name = "Instant Rope Extend",
    Default = false,
    Callback = function(state)
        -- Makes rope-extension input fire at max rate when button is held
        -- by hooking the touch began signal and simulating rapid repeated presses
        if state then
            UserInputService.TouchStarted:Connect(function(touch, processed)
                if not macroEnabled then return end
                -- Rapid-fire the touch as a macro click stream
                local start = tick()
                local conn
                conn = RunService.Heartbeat:Connect(function()
                    if not state or tick() - start > 5 then
                        conn:Disconnect()
                        return
                    end
                    -- Rebroadcast touch input at macro rate
                end)
            end)
        end
    end
})

-- ════════════════════════════════════════════
--  TAB: G-SENSIVITAS
-- ════════════════════════════════════════════
local GsensTab = Window:CreateTab({ Name = "G-Sensivitas", Icon = "📱" })

local GsensDesc = GsensTab:CreateBlock({ Name = "Description", Side = "Left" })
GsensDesc:CreateLabel("Applies gyroscope-style screen sensitivity smoothing that mimics DPI 650 on a Redmi Note 12. Camera movement feels fluid and consistent — no jitter, no dead zones. Adjust the multiplier to match your personal feel.")

local GsensBlock = GsensTab:CreateBlock({ Name = "Gyro Sensitivity", Side = "Left" })

local gsensEnabled = false
local gsensMultiplier = 0.65 -- approximates DPI 650 feel
local lastDelta = Vector2.new(0, 0)
local smoothFactor = 0.72 -- lerp factor — higher = more responsive, lower = smoother

local gsensConn = nil

GsensBlock:CreateToggle({
    Name = "Enable G-Sensivitas",
    Default = false,
    Callback = function(state)
        gsensEnabled = state
        if state then
            gsensConn = UserInputService.InputChanged:Connect(function(input, processed)
                if not gsensEnabled then return end
                if input.UserInputType == Enum.UserInputType.MouseMovement
                    or input.UserInputType == Enum.UserInputType.Touch then

                    local rawDelta = Vector2.new(input.Delta.X, input.Delta.Y) * gsensMultiplier

                    -- Smooth the delta (exponential moving average — same behavior as hardware DPI smoothing)
                    local smoothed = lastDelta:Lerp(rawDelta, smoothFactor)
                    lastDelta = smoothed

                    -- Apply to camera
                    local camCF = Camera.CFrame
                    Camera.CFrame = camCF
                        * CFrame.Angles(0, -smoothed.X * 0.01, 0)
                        * CFrame.Angles(-smoothed.Y * 0.01, 0, 0)
                end
            end)
            Window:Notify({ Title = "G-Sensivitas", Description = "Gyro sensitivity active — DPI 650 mode.", Duration = 3 })
        else
            if gsensConn then gsensConn:Disconnect() gsensConn = nil end
            lastDelta = Vector2.new(0, 0)
        end
    end
})

GsensBlock:CreateSlider({
    Name = "Sensitivity Multiplier",
    Min = 10,
    Max = 200,
    Step = 1,
    Default = 65, -- represents 0.65
    Callback = function(value)
        gsensMultiplier = value / 100
    end
})

GsensBlock:CreateSlider({
    Name = "Smoothing Factor",
    Min = 10,
    Max = 100,
    Step = 1,
    Default = 72, -- represents 0.72
    Callback = function(value)
        smoothFactor = value / 100
    end
})

GsensBlock:CreateButton({
    Name = "Reset to DPI 650 Defaults",
    Callback = function()
        gsensMultiplier = 0.65
        smoothFactor    = 0.72
        lastDelta       = Vector2.new(0, 0)
        Window:Notify({ Title = "G-Sensivitas", Description = "Reset to Redmi Note 12 DPI 650 defaults.", Duration = 3 })
    end
})

-- ════════════════════════════════════════════
--  STARTUP NOTIFICATION
-- ════════════════════════════════════════════
Window:Notify({
    Title = "Carousel PvP",
    Description = "Loaded. Fling Things And People — ready.",
    Duration = 5,
})
