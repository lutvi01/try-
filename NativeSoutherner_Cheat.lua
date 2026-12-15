--[[
	คนใต้เนทีฟ - Native Southerner | Xeno Client Cheat
	Universe: 10775400864   Root place: 129481103505596

	HOW TO USE (Xeno)
	  1. Join the game and wait until the map has fully loaded.
	  2. Attach Xeno, paste this file (or the loader URL), Execute.
	  3. Press RightControl to open/close the menu.

	XENO NOTES
	  - Xeno does not expose every UNC function. Nothing here is required: every
	    executor function is probed once at the top (see "executor capabilities")
	    and each feature degrades to a Roblox-native path when it is missing.
	  - Input is fired through firesignal / fireclickdetector / fireproximityprompt
	    when Xeno provides them, and through VirtualInputManager otherwise.
	  - syn.* is only used when present, so this runs on Xeno without it.

	GENERAL NOTES
	  - Client-side only. Points are not stored on the server, so a rejoin resets them.
	  - Auto-Fish/Auto-Farm work off the game's real prompts and click detectors, but
	    the game updates often, so pattern lists are at the top of the config if a
	    rename ever needs patching.
--]]

-- ============================================================
-- executor capabilities (probed once, never assumed)
-- ============================================================

-- Xeno lacks parts of UNC, so each executor global is looked up defensively
-- instead of being called directly. Anything missing just returns nil.
local function envTables()
	local found = {}
	local ok, genv = pcall(function()
		return getgenv
	end)
	if ok and type(genv) == "function" then
		local ok2, table_ = pcall(genv)
		if ok2 and type(table_) == "table" then
			table.insert(found, table_)
		end
	end
	local ok3, globals = pcall(function()
		return _G
	end)
	if ok3 and type(globals) == "table" then
		table.insert(found, globals)
	end
	local ok4, getfenvFn = pcall(function()
		return getfenv
	end)
	if ok4 and type(getfenvFn) == "function" then
		local ok5, table_ = pcall(getfenvFn, 0)
		if ok5 and type(table_) == "table" then
			table.insert(found, table_)
		end
	end
	return found
end

local function probe(name)
	for _, environment in ipairs(envTables()) do
		local ok, value = pcall(function()
			return environment[name]
		end)
		if ok and value ~= nil then
			return value
		end
	end
	return nil
end

local getgenvGlobal = probe("getgenv")
local gethuiGlobal = probe("gethui")
local firesignalGlobal = probe("firesignal")
local fireclickdetectorGlobal = probe("fireclickdetector")
local fireproximitypromptGlobal = probe("fireproximityprompt")
local synGlobal = probe("syn")

local VirtualInputManager
do
	local ok, svc = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if ok then
		VirtualInputManager = svc
	end
end

-- tear down a previous instance instead of stacking menus
if getgenvGlobal and getgenvGlobal().NS_CHEAT and getgenvGlobal().NS_CHEAT.Destroy then
	pcall(getgenvGlobal().NS_CHEAT.Destroy)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local LocalPlayer = Players.LocalPlayer or Players:WaitForChild("Player", 20)
if not LocalPlayer then
	return
end

-- ============================================================
-- config
-- ============================================================

local state = {
	speed = false,
	jump = false,
	noclip = false,
	fly = false,
	water = false,
	esp = false,
	espObjects = true,
	autofish = false,
	autofarm = false,
	antipolice = false,
}

local cfg = {
	walk = 40,
	jump = 120,
	fly = 60,
	farmRange = 150,
	espRange = 1200,
	espObjectRange = 320,
	espMax = 90,
}

local patterns = {
	rod = { "rod", "reel", "เบ็ด", "คันเบ็ด" },
	fish = { "fish", "ปลา", "grouper", "crab", "ปู", "betta", "กุ้ง" },
	police = { "police", "marine", "guard", "ตำรวจ", "ยาม", "เจ้าหน้าที่", "marinepolice" },
	fruit = {
		"durian", "coconut", "sator", "palm", "rubber", "mango", "banana", "orange", "apple",
		"ทุเรียน", "มะพร้าว", "กระถาง", "ยาง", "มะม่วง", "กล้วย", "ส้ม", "แอปเปิล",
		"fruit", "ผลไม้", "tree", "ต้น", "plant", "crop", "harvest", "เก็บ", "plantation",
	},
	catch = { "catch", "reel", "จับ", "ดึง", "เก็บ" },
	wanted = { "wanted", "star", "ดาว", "police" },
}

local function matches(name, list)
	if typeof(name) ~= "string" then
		return false
	end
	name = name:lower()
	for _, needle in ipairs(list) do
		if name:find(needle, 1, true) then
			return true
		end
	end
	return false
end

-- ============================================================
-- character helpers
-- ============================================================

local function getChar()
	local char = LocalPlayer.Character
	if char and char.Parent then
		return char
	end
	return nil
end

local function getHum()
	local char = getChar()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local function getHRP()
	local char = getChar()
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return nil
end

local function alive()
	return getHum() ~= nil and getHRP() ~= nil
end

-- ============================================================
-- gui
-- ============================================================

local guiParent
if gethuiGlobal then
	local ok, hui = pcall(gethuiGlobal)
	if ok and hui then
		guiParent = hui
	end
end
if not guiParent then
	local ok, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	guiParent = (ok and core) or LocalPlayer:WaitForChild("PlayerGui")
end

local connections = {}
local function track(conn)
	table.insert(connections, conn)
	return conn
end

local screen = Instance.new("ScreenGui")
screen.Name = "NS_Cheat"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.IgnoreGuiInset = true

-- CoreGui can reject the parent on some builds, so fall back to PlayerGui
do
	local ok = pcall(function()
		screen.Parent = guiParent
	end)
	if not ok or not screen.Parent then
		screen.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
end

local frame = Instance.new("Frame")
frame.Name = "Main"
frame.Size = UDim2.fromOffset(232, 452)
frame.Position = UDim2.new(0, 24, 0, 120)
frame.BackgroundColor3 = Color3.fromRGB(22, 24, 28)
frame.BackgroundTransparency = 0.06
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = screen

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = frame

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Color3.fromRGB(32, 36, 43)
header.BorderSizePixel = 0
header.Parent = frame

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 8)
headerCorner.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -14, 1, 0)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(236, 240, 245)
title.Text = "Native Southerner  |  RightCtrl"
title.Parent = header

local list = Instance.new("Frame")
list.Size = UDim2.new(1, -16, 1, -92)
list.Position = UDim2.fromOffset(8, 40)
list.BackgroundTransparency = 1
list.Parent = frame

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -16, 0, 18)
status.Position = UDim2.new(0, 8, 1, -50)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Code
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextColor3 = Color3.fromRGB(140, 148, 160)
status.Text = "idle"
status.Parent = frame

local footer = Instance.new("TextLabel")
footer.Size = UDim2.new(1, -16, 0, 30)
footer.Position = UDim2.new(0, 8, 1, -30)
footer.BackgroundTransparency = 1
footer.Font = Enum.Font.Gotham
footer.TextSize = 10
footer.TextWrapped = true
footer.TextXAlignment = Enum.TextXAlignment.Left
footer.TextColor3 = Color3.fromRGB(104, 112, 124)
footer.Text = "client-side only"
footer.Parent = frame

local order = 0
local function addRow()
	order += 1
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, 0, 0, 26)
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	holder.Parent = list
	return holder
end

local toggleRows = {}
local onToggle = {}

local function addToggle(key, label)
	local holder = addRow()
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 1, 0)
	button.BackgroundColor3 = Color3.fromRGB(38, 42, 49)
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.Gotham
	button.TextSize = 12
	button.TextColor3 = Color3.fromRGB(196, 202, 212)
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.Text = "   " .. label
	button.Parent = holder

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 5)
	rowCorner.Parent = button

	local function paint()
		if state[key] then
			button.BackgroundColor3 = Color3.fromRGB(52, 104, 76)
			button.TextColor3 = Color3.fromRGB(232, 255, 240)
			button.Text = "   [on]  " .. label
		else
			button.BackgroundColor3 = Color3.fromRGB(38, 42, 49)
			button.TextColor3 = Color3.fromRGB(196, 202, 212)
			button.Text = "   " .. label
		end
	end

	button.MouseButton1Click:Connect(function()
		state[key] = not state[key]
		paint()
		if onToggle[key] then
			pcall(onToggle[key])
		end
	end)

	toggleRows[key] = paint
	paint()
end

local function addSlider(key, label, minValue, maxValue)
	local holder = addRow()
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, -62, 1, 0)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Gotham
	text.TextSize = 12
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextColor3 = Color3.fromRGB(196, 202, 212)
	text.Text = "   " .. label
	text.Parent = holder

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(54, 22)
	box.Position = UDim2.new(1, -54, 0, 2)
	box.BackgroundColor3 = Color3.fromRGB(38, 42, 49)
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Code
	box.TextSize = 12
	box.TextColor3 = Color3.fromRGB(236, 240, 245)
	box.Text = tostring(cfg[key])
	box.Parent = holder

	local boxCorner = Instance.new("UICorner")
	boxCorner.CornerRadius = UDim.new(0, 5)
	boxCorner.Parent = box

	box.FocusLost:Connect(function()
		local value = tonumber(box.Text)
		if value then
			cfg[key] = math.clamp(value, minValue, maxValue)
		end
		box.Text = tostring(cfg[key])
	end)
end

addToggle("speed", "WalkSpeed")
addSlider("walk", "  speed value", 16, 250)
addToggle("jump", "JumpPower")
addSlider("jump", "  jump value", 50, 500)
addToggle("noclip", "NoClip")
addToggle("fly", "Fly (WASD / Space)")
addSlider("fly", "  fly speed", 10, 400)
addToggle("water", "Walk on water")
addToggle("esp", "ESP")
addToggle("espObjects", "  fish / police markers")
addToggle("autofish", "Auto-Fish")
addToggle("autofarm", "Auto-Farm")
addToggle("antipolice", "Anti-Police (hide when wanted)")

local visible = true
track(UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.RightControl then
		visible = not visible
		frame.Visible = visible
	end
end))

-- ============================================================
-- movement
-- ============================================================

state.nowFly = false
state.nowWater = false

local flyVelocity, flyGyro

local function clearFly()
	if flyVelocity then
		flyVelocity:Destroy()
		flyVelocity = nil
	end
	if flyGyro then
		flyGyro:Destroy()
		flyGyro = nil
	end
end

local function setFly(on)
	if not on then
		clearFly()
		return
	end
	if not alive() then
		return
	end
	local hrp = getHRP()
	flyVelocity = Instance.new("BodyVelocity")
	flyVelocity.Name = "NS_Fly"
	flyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
	flyVelocity.Velocity = Vector3.zero
	flyVelocity.Parent = hrp
	flyGyro = Instance.new("BodyGyro")
	flyGyro.Name = "NS_Gyro"
	flyGyro.MaxTorque = Vector3.new(4e4, 4e4, 4e4)
	flyGyro.P = 3000
	flyGyro.Parent = hrp
end

onToggle.fly = function()
	setFly(state.fly)
end

local waterY, waterHold, waterState = nil, 0, 0
local waterRay = RaycastParams.new()
waterRay.FilterType = Enum.RaycastFilterType.Exclude

-- Pinning the root part fights the humanoid, so the cheat drops a small
-- invisible platform under the feet instead: the character then stands on solid
-- ground, keeps normal walk speed and can still jump.
local waterPart

local waterNames = { "water", "ocean", "sea", "river", "น้ำ", "ทะเล", "แม่น้ำ" }

-- The sea is not always terrain water and not always a collidable part, so the
-- check looks for either signal. A single ray would stop at the first dock or
-- boat overhead, so it walks down through non-water hits until it reaches the
-- surface. The ray starts well above the head and points down, so it still finds
-- the surface while submerged; a short grace period keeps the pin from
-- flickering when the character dips under the surface.
local function findWaterSurface(origin)
	local point = origin + Vector3.new(0, 80, 0)
	local remaining = 200
	for _ = 1, 6 do
		local hit = workspace:Raycast(point, Vector3.new(0, -remaining, 0), waterRay)
		if not hit then
			return nil
		end
		if hit.Material == Enum.Material.Water or matches(hit.Instance.Name, waterNames) then
			return hit.Position.Y
		end
		-- a sea built from a plain part is normally anchored and non-collidable,
		-- and it is always a wide slab; small decorations are passed through
		if not hit.Instance.CanCollide then
			local size = hit.Instance.Size
			if size.X * size.Z >= 50 then
				return hit.Position.Y
			end
		end
		remaining -= (point.Y - hit.Position.Y) + 0.5
		if remaining <= 0 then
			return nil
		end
		point = hit.Position - Vector3.new(0, 0.5, 0)
	end
	return nil
end

local function waterSurfaceY(hrp)
	local char = getChar()
	if char then
		waterRay.FilterDescendantsInstances = { char }
	end
	local hum = getHum()
	local humState, floor
	if hum then
		local ok, current = pcall(function()
			return hum:GetState()
		end)
		if ok then
			humState = current
		end
		floor = hum.FloorMaterial
	end
	local surfaceY = findWaterSurface(hrp.Position)
	-- only pin when the surface is within reach, not when passing far above
	if surfaceY and math.abs(surfaceY - hrp.Position.Y) < 40 then
		local airborne = humState == Enum.HumanoidStateType.Swimming
			or humState == Enum.HumanoidStateType.Jumping
			or humState == Enum.HumanoidStateType.Freefall
			or floor == Enum.Material.Air
			or floor == Enum.Material.Water
		-- standing on a dock above the sea should stay on the dock
		if airborne then
			return surfaceY
		end
		-- already standing on our own platform: keep following the surface
		if waterPart and waterPart.Parent and math.abs(hrp.Position.Y - surfaceY) < 5 then
			return surfaceY
		end
	end
	-- no surface found: while swimming keep the height we already hold
	if floor == Enum.Material.Water or humState == Enum.HumanoidStateType.Swimming then
		return waterY or hrp.Position.Y
	end
	return nil
end

track(RunService.RenderStepped:Connect(function()
	if not state.fly and not state.water then
		return
	end
	if not alive() then
		return
	end
	local hrp = getHRP()
	local camera = workspace.CurrentCamera

	if state.fly and camera then
		if not flyVelocity or flyVelocity.Parent ~= hrp then
			clearFly()
			setFly(true)
		end
		local direction = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			direction += camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			direction -= camera.CFrame.LookVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			direction += camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			direction -= camera.CFrame.RightVector
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			direction += Vector3.yAxis
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			direction -= Vector3.yAxis
		end
		if direction.Magnitude > 0 then
			direction = direction.Unit
		end
		if flyVelocity then
			flyVelocity.Velocity = direction * cfg.fly
		end
		if flyGyro then
			flyGyro.CFrame = CFrame.new(hrp.Position, hrp.Position + camera.CFrame.LookVector)
		end
	elseif flyVelocity then
		clearFly()
	end

	if state.water then
		local hum = getHum()
		local humState
		if hum then
			local ok, current = pcall(function()
				return hum:GetState()
			end)
			if ok then
				humState = current
			end
		end
		local velocity = hrp.AssemblyLinearVelocity
		local surfaceY = waterSurfaceY(hrp)
		-- let an actual jump through instead of pinning it back down
		local jumping = (humState == Enum.HumanoidStateType.Jumping or humState == Enum.HumanoidStateType.Freefall)
			and velocity.Y > 1
		if surfaceY then
			waterHold = os.clock()
			waterY = surfaceY
			-- park the platform just under the feet so the humanoid stands on it
			if not waterPart or not waterPart.Parent then
				waterPart = Instance.new("Part")
				waterPart.Name = "NS_WaterPlatform"
				waterPart.Size = Vector3.new(18, 1, 18)
				waterPart.Anchored = true
				waterPart.CanCollide = true
				waterPart.CanTouch = false
				waterPart.CanQuery = false
				waterPart.Massless = true
				waterPart.Transparency = 0.85
				waterPart.Color = Color3.fromRGB(120, 200, 255)
				waterPart.Material = Enum.Material.SmoothPlastic
				waterPart.Parent = workspace
			end
			waterPart.CFrame = CFrame.new(hrp.Position.X, surfaceY - 0.5, hrp.Position.Z)
			if not jumping then
				-- small nudge back up if physics drops us through the surface
				if hrp.Position.Y < surfaceY + 2.4 then
					local lift = surfaceY + 2.9
					hrp.CFrame = CFrame.new(hrp.Position.X, lift, hrp.Position.Z) * (hrp.CFrame - hrp.Position)
					hrp.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
				end
				-- Swimming halves the walk speed; nudge the humanoid back to Running a
				-- few times a second so movement on the surface stays at normal speed
				if hum and humState == Enum.HumanoidStateType.Swimming and os.clock() - waterState > 0.25 then
					waterState = os.clock()
					pcall(function()
						hum:ChangeState(Enum.HumanoidStateType.Running)
					end)
				end
			end
		elseif jumping then
			waterHold = os.clock()
		elseif waterY and os.clock() - waterHold < 0.4 then
			-- just stepped past the edge; keep the same height briefly
			if waterPart and waterPart.Parent then
				waterPart.CFrame = CFrame.new(hrp.Position.X, waterY - 0.5, hrp.Position.Z)
			end
		else
			waterY = nil
			if waterPart and waterPart.Parent then
				waterPart:Destroy()
				waterPart = nil
			end
		end
	end
end))

local baseWalk, baseJump

onToggle.speed = function()
	local hum = getHum()
	if state.speed then
		baseWalk = (hum and hum.WalkSpeed) or 16
	else
		if hum then
			hum.WalkSpeed = baseWalk or 16
		end
		baseWalk = nil
	end
end

onToggle.jump = function()
	local hum = getHum()
	if state.jump then
		baseJump = (hum and hum.JumpPower) or 50
	else
		if hum then
			hum.JumpPower = baseJump or 50
		end
		baseJump = nil
	end
end

onToggle.noclip = function()
	if not state.noclip then
		local char = getChar()
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					pcall(function()
						part.CanCollide = true
					end)
				end
			end
		end
	end
end

onToggle.water = function()
	waterY = nil
	waterHold = 0
	waterState = 0
	if not state.water and waterPart then
		waterPart:Destroy()
		waterPart = nil
	end
end

local noclipClock = 0

track(RunService.Heartbeat:Connect(function()
	if not state.speed and not state.jump and not state.noclip then
		return
	end
	local char = getChar()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if state.speed and hum.WalkSpeed ~= cfg.walk then
		if not baseWalk then
			baseWalk = hum.WalkSpeed
		end
		hum.WalkSpeed = cfg.walk
	end
	if state.jump then
		if not baseJump then
			baseJump = hum.JumpPower
		end
		hum.UseJumpPower = true
		hum.JumpPower = cfg.jump
	end
	-- parts can respawn mid-frame; 0.15s is enough and cheaper than every frame
	if state.noclip and os.clock() - noclipClock > 0.15 then
		noclipClock = os.clock()
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end
end))

track(UserInputService.JumpRequest:Connect(function()
	if state.jump and alive() then
		local hum = getHum()
		if hum then
			hum.UseJumpPower = true
			hum.JumpPower = cfg.jump
			hum.Jump = true
		end
	end
end))

LocalPlayer.CharacterAdded:Connect(function()
	clearFly()
	waterY = nil
	if waterPart then
		waterPart:Destroy()
		waterPart = nil
	end
	if state.fly then
		task.wait(1)
		setFly(true)
	end
	if state.noclip then
		-- parts are re-collidable on respawn; the heartbeat loop clears them again
	end
end)

-- ============================================================
-- esp
-- ============================================================

local espFolder = Instance.new("Folder")
espFolder.Name = "NS_ESP"
espFolder.Parent = guiParent

local espCache = {}
local espCount = 0

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.MaxParts = 400

local function removeESP(instance)
	local entry = espCache[instance]
	if not entry then
		return
	end
	espCache[instance] = nil
	espCount -= 1
	for _, object in ipairs(entry) do
		pcall(function()
			object:Destroy()
		end)
	end
end

local function clearESP()
	for instance in pairs(espCache) do
		removeESP(instance)
	end
	espCache = {}
	espCount = 0
end

local function ensureESP(instance, color, label)
	local existing = espCache[instance]
	if existing then
		local existingText = existing[3]
		if label and existingText then
			local hrp = getHRP()
			if hrp and instance:IsA("BasePart") then
				existingText.Text = label .. "  " .. math.floor((instance.Position - hrp.Position).Magnitude) .. "m"
			end
		end
		return
	end
	if espCount >= cfg.espMax then
		return
	end
	local entry = {}

	local highlight = Instance.new("Highlight")
	highlight.FillColor = color
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = color
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = instance
	table.insert(entry, highlight)

	if label then
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(150, 26)
		billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
		billboard.AlwaysOnTop = true
		billboard.MaxDistance = cfg.espRange
		billboard.Parent = instance

		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextSize = 11
		text.TextColor3 = color
		text.TextStrokeTransparency = 0.4
		text.Text = label
		text.Parent = billboard
		table.insert(entry, billboard)
		table.insert(entry, text)
	end

	espCache[instance] = entry
	espCount += 1
end

-- parts near `origin` without walking the whole workspace tree
local function partsNear(origin, radius, maxParts)
	overlapParams.MaxParts = maxParts or 400
	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInRadius(origin, radius, overlapParams)
	end)
	return (ok and parts) or {}
end

local espSeen = {}

local function refreshESP()
	local hrp = getHRP()
	if not hrp then
		if next(espCache) then
			clearESP()
		end
		return
	end
	local origin = hrp.Position
	table.clear(espSeen)

	-- players
	if state.esp then
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer then
				local char = player.Character
				local target = char and char:FindFirstChild("HumanoidRootPart")
				if target and target:IsA("BasePart") then
					local hum = char:FindFirstChildOfClass("Humanoid")
					if hum and hum.Health > 0 and (target.Position - origin).Magnitude <= cfg.espRange then
						espSeen[target] = true
						ensureESP(target, Color3.fromRGB(90, 190, 255), player.DisplayName)
					end
				end
			end
		end
	end

	-- world objects: only nearby parts, capped
	if state.esp and state.espObjects then
		local radius = math.min(cfg.espObjectRange, cfg.espRange)
		for _, part in ipairs(partsNear(origin, radius, 220)) do
			if part.Name ~= "" then
				local char = part.Parent
				if matches(part.Name, patterns.fish) then
					espSeen[part] = true
					ensureESP(part, Color3.fromRGB(120, 255, 150))
				elseif char and matches(char.Name, patterns.police) then
					espSeen[part] = true
					ensureESP(part, Color3.fromRGB(255, 90, 90), char.Name)
				end
			end
		end
	end

	-- prune: stale instances and anything out of range
	for instance in pairs(espCache) do
		if espSeen[instance] then
			continue
		end
		if not instance.Parent then
			removeESP(instance)
		elseif not instance:IsA("BasePart") or (instance.Position - origin).Magnitude > cfg.espRange then
			removeESP(instance)
		end
	end
end

task.spawn(function()
	while screen.Parent do
		task.wait(state.esp and 0.6 or 1.5)
		if state.esp and alive() then
			refreshESP()
		elseif next(espCache) then
			clearESP()
		end
	end
end)

onToggle.esp = function()
	if not state.esp then
		clearESP()
	end
end

onToggle.espObjects = function()
	if not state.espObjects then
		clearESP()
	end
end

-- ============================================================
-- input helpers
-- ============================================================

local function clickGui(button)
	if not button then
		return
	end
	if firesignalGlobal then
		local ok = pcall(function()
			firesignalGlobal(button.MouseButton1Click)
		end)
		if ok then
			return
		end
	end
	if VirtualInputManager then
		local pos = button.AbsolutePosition + button.AbsoluteSize / 2
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, true, game, 1)
			task.wait(0.02)
			VirtualInputManager:SendMouseButtonEvent(pos.X, pos.Y, 0, false, game, 1)
		end)
	end
end

-- Click detectors / prompts are collected from nearby parts, so no full workspace scan
local detectorCache = {}
local detectorClock = 0
local detectorOrigin = Vector3.zero

-- detectors/prompts hang off parts, models or folders; resolve a usable position
local function objectPosition(object)
	local parent = object.Parent
	if not parent then
		return nil
	end
	if parent:IsA("BasePart") then
		return parent.Position
	end
	local part = parent:FindFirstAncestorOfClass("BasePart")
	if part then
		return part.Position
	end
	local model = parent:IsA("Model") and parent or parent:FindFirstAncestorOfClass("Model")
	if model then
		local ok, pivot = pcall(function()
			return model:GetPivot().Position
		end)
		if ok then
			return pivot
		end
	end
	return nil
end

local function rebuildDetectors(position)
	detectorClock = os.clock()
	detectorOrigin = position
	table.clear(detectorCache)
	local seen = {}
	local function scan(root)
		for _, child in ipairs(root:GetChildren()) do
			if (child:IsA("ClickDetector") or child:IsA("ProximityPrompt")) and not seen[child] then
				seen[child] = true
				local at = objectPosition(child)
				if at then
					table.insert(detectorCache, { object = child, position = at })
				end
			end
		end
	end
	for _, part in ipairs(partsNear(position, 220, 250)) do
		scan(part)
		local parent = part.Parent
		if parent and parent ~= workspace then
			scan(parent)
			local grandparent = parent.Parent
			if grandparent and grandparent ~= workspace then
				scan(grandparent)
			end
		end
	end
end

local function clickAt(position)
	if not VirtualInputManager then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local point, onScreen = camera:WorldToViewportPoint(position)
	if not onScreen then
		return
	end
	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(point.X, point.Y, 0, true, game, 1)
		task.wait(0.02)
		VirtualInputManager:SendMouseButtonEvent(point.X, point.Y, 0, false, game, 1)
	end)
end

local function fireOne(object)
	if object:IsA("ProximityPrompt") then
		if fireproximitypromptGlobal then
			pcall(fireproximitypromptGlobal, object)
			return
		end
		-- InputHoldBegin blocks for HoldDuration, so release it from a task instead
		local ok = pcall(function()
			object:InputHoldBegin()
		end)
		if ok then
			task.delay(math.max(object.HoldDuration, 0.05) + 0.05, function()
				pcall(function()
					object:InputHoldEnd()
				end)
			end)
			return
		end
		local at = objectPosition(object)
		if at then
			clickAt(at)
		end
		return
	end
	if fireclickdetectorGlobal then
		pcall(fireclickdetectorGlobal, object)
		return
	end
	local at = objectPosition(object)
	if at then
		clickAt(at)
	end
end

local function fireDetectorsNear(position, radius)
	-- rebuild when stale or when we moved away from the cached area
	if os.clock() - detectorClock > 3 or (position - detectorOrigin).Magnitude > 100 then
		rebuildDetectors(position)
	end
	local radiusSq = radius * radius
	local fired = 0
	for _, entry in ipairs(detectorCache) do
		local object = entry.object
		if object.Parent and (entry.position - position).Magnitude ^ 2 <= radiusSq then
			fireOne(object)
			fired += 1
			if fired >= 6 then
				break
			end
		end
	end
	return fired
end

local function hasRodEquipped()
	local char = getChar()
	if not char then
		return false
	end
	local tool = char:FindFirstChildOfClass("Tool")
	return tool ~= nil and matches(tool.Name, patterns.rod)
end

local catchButton, catchScan = nil, 0

local function validCatchButton(button)
	return button
		and button.Parent
		and button.Visible
		and matches(button.Text, patterns.catch)
		and button.Text ~= ""
end

local function findCatchButton()
	if validCatchButton(catchButton) then
		return catchButton
	end
	catchButton = nil
	-- full PlayerGui rescan is throttled to once per second
	if os.clock() - catchScan < 1 then
		return nil
	end
	catchScan = os.clock()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return nil
	end
	for _, object in ipairs(playerGui:GetDescendants()) do
		if object:IsA("TextButton") and object.Visible then
			if matches(object.Text, patterns.catch) and object.Text ~= "" then
				catchButton = object
				return object
			end
		end
	end
	return nil
end

-- ============================================================
-- auto fish
-- ============================================================

track(ProximityPromptService.PromptShown:Connect(function(prompt)
	if not state.autofish then
		return
	end
	task.spawn(function()
		local ok = pcall(function()
			prompt:InputHoldBegin()
		end)
		if ok then
			if prompt.HoldDuration > 0 then
				task.wait(prompt.HoldDuration + 0.05)
			else
				task.wait(0.05)
			end
			pcall(function()
				prompt:InputHoldEnd()
			end)
			return
		end
		-- InputHoldBegin can be blocked on some executors; fire the prompt instead
		if fireproximitypromptGlobal then
			pcall(fireproximitypromptGlobal, prompt)
		end
	end)
end))

task.spawn(function()
	while screen.Parent do
		task.wait(0.25)
		if state.autofish and alive() then
			local button = findCatchButton()
			if button then
				clickGui(button)
				status.Text = "auto-fish: reeling"
				task.wait(0.2)
			elseif hasRodEquipped() and VirtualInputManager then
				local camera = workspace.CurrentCamera
				if camera then
					local point = camera.ViewportSize / 2
					pcall(function()
						VirtualInputManager:SendMouseButtonEvent(point.X, point.Y, 0, true, game, 1)
					end)
					status.Text = "auto-fish: casting"
					task.wait(math.clamp(0.9, 0.3, 2))
					pcall(function()
						VirtualInputManager:SendMouseButtonEvent(point.X, point.Y, 0, false, game, 1)
					end)
					task.wait(0.6)
				end
			end
		end
	end
end)

-- ============================================================
-- auto farm
-- ============================================================

local farmCooldown = setmetatable({}, { __mode = "k" })
local farmRay = RaycastParams.new()
farmRay.FilterType = Enum.RaycastFilterType.Exclude

-- harvest points are ProximityPrompts whose ActionText says "harvest"/"collect",
-- so the prompt text is the primary signal; object names are only a fallback
local harvest = {
	"harvest", "collect", "pick", "gather", "chop", "cut", "shake", "take",
	"เก็บ", "เก็บเกี่ยว", "ตัด", "เด็ด", "โค่น",
}

local function promptHarvest(prompt)
	return matches(prompt.ActionText, harvest) or matches(prompt.ObjectText, harvest)
		or matches(prompt.Name, harvest)
end

local function objectModel(object)
	local parent = object.Parent
	if not parent then
		return nil
	end
	if parent:IsA("Model") then
		return parent
	end
	return parent:FindFirstAncestorOfClass("Model")
end

-- nearest unused harvest prompt around the player
local function findFarmPrompt(origin, radius)
	local seen, seenRoot = {}, {}
	local best, bestDistance = nil, math.huge
	local function scan(root)
		if not root or seenRoot[root] then
			return
		end
		seenRoot[root] = true
		for _, child in ipairs(root:GetChildren()) do
			if child:IsA("ProximityPrompt") and not seen[child] then
				seen[child] = true
				if child.Enabled and promptHarvest(child) then
					local at = objectPosition(child)
					if at then
						local distance = (at - origin).Magnitude
						if distance < bestDistance and os.clock() - (farmCooldown[child] or 0) >= 1.5 then
							bestDistance = distance
							best = child
						end
					end
				end
			end
		end
	end
	for _, part in ipairs(partsNear(origin, radius, 400)) do
		scan(part)
		local parent = part.Parent
		if parent and parent ~= workspace then
			scan(parent)
			scan(parent.Parent)
		end
	end
	return best
end

local function farmSpot(base, model)
	-- land on the ground under the target instead of inside the canopy: skip
	-- anything belonging to the target itself and re-cast below it
	local char = getChar()
	local ignore = {}
	if char then
		ignore[1] = char
	end
	local spot
	for _ = 1, 4 do
		farmRay.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(base + Vector3.new(0, 8, 0), Vector3.new(0, -80, 0), farmRay)
		if not hit then
			break
		end
		local hitInstance = hit.Instance
		local inside = model and (hitInstance == model or hitInstance:IsDescendantOf(model))
		if not inside then
			spot = hit.Position
			break
		end
		table.insert(ignore, hitInstance)
	end
	return (spot or base) + Vector3.new(0, 3, 0)
end

-- trees are Models, so match the whole model name, not just the leaf part name
local function isFarmTarget(part)
	local parent = part.Parent
	if parent and parent ~= workspace then
		if matches(parent.Name, patterns.fruit) then
			return true
		end
		local model = parent:FindFirstAncestorOfClass("Model")
		if model and matches(model.Name, patterns.fruit) then
			return true
		end
	end
	return matches(part.Name, patterns.fruit)
end

local function farmAnchor(part)
	local model = part:IsA("Model") and part or part:FindFirstAncestorOfClass("Model")
	local base = part.Position
	if model then
		local ok, pivot = pcall(function()
			return model:GetPivot().Position
		end)
		if ok then
			base = pivot
		end
	end
	return farmSpot(base, model)
end

task.spawn(function()
	while screen.Parent do
		task.wait(0.4)
		if state.autofarm and alive() then
			local hrp = getHRP()
			local origin = hrp.Position
			local prompt = findFarmPrompt(origin, cfg.farmRange)
			if prompt then
				farmCooldown[prompt] = os.clock()
				local at = objectPosition(prompt) or origin
				local label = prompt.ActionText
				if label == "" then
					label = prompt.Name
				end
				local spot = farmSpot(at, objectModel(prompt))
				hrp.CFrame = CFrame.new(spot)
				task.wait(0.2)
				hrp.CFrame = CFrame.new(spot)
				fireOne(prompt)
				status.Text = "auto-farm: " .. label
			else
				-- fallback for trees without prompts: match object names
				local best, bestDistance, skipped, closest = nil, math.huge, 0, nil
				for _, part in ipairs(partsNear(origin, cfg.farmRange, 600)) do
					if isFarmTarget(part) then
						local distance = (part.Position - origin).Magnitude
						closest = closest or part
						if os.clock() - (farmCooldown[part] or 0) < 1.5 then
							skipped += 1
						elseif distance < bestDistance then
							bestDistance = distance
							best = part
						end
					end
				end
				if best then
					farmCooldown[best] = os.clock()
					local spot = farmAnchor(best)
					hrp.CFrame = CFrame.new(spot)
					task.wait(0.2)
					hrp.CFrame = CFrame.new(spot)
					local fired = fireDetectorsNear(spot, 20)
					if fired == 0 then
						-- no prompt/clickdetector nearby: click the target itself
						clickAt(best.Position)
					end
					status.Text = ("auto-farm: %s (%d)"):format(best.Name, fired)
				elseif closest then
					status.Text = ("auto-farm: waiting (%d)"):format(skipped)
				else
					status.Text = "auto-farm: no harvest prompt in range"
				end
			end
		end
	end
end)

-- ============================================================
-- anti police
-- ============================================================

local wantedGui = {}
local wantedParts = {}
local wantedScan = 0

local function rescanWanted()
	wantedScan = os.clock()
	table.clear(wantedGui)
	table.clear(wantedParts)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if playerGui then
		for _, object in ipairs(playerGui:GetDescendants()) do
			if (object:IsA("ImageLabel") or object:IsA("Frame")) and matches(object.Name, patterns.wanted) then
				table.insert(wantedGui, object)
			end
		end
	end
	local char = getChar()
	if char then
		for _, object in ipairs(char:GetDescendants()) do
			if matches(object.Name, patterns.wanted) then
				table.insert(wantedParts, object)
			end
		end
	end
end

local function wantedLevel()
	-- full rescan is expensive; refresh the candidate list at most every 2s
	if os.clock() - wantedScan > 2 then
		rescanWanted()
	end
	local level = 0
	for _, object in ipairs(wantedGui) do
		if object.Parent and object.Visible and (object.ImageTransparency or 0) < 0.6 then
			level += 1
		end
	end
	for _, object in ipairs(wantedParts) do
		if object.Parent and object.Visible ~= false then
			level += 1
		end
	end
	return math.min(level, 5)
end

local escaping = false

task.spawn(function()
	while screen.Parent do
		task.wait(0.5)
		if state.antipolice and alive() then
			local level = wantedLevel()
			if level > 0 and not escaping then
				escaping = true
				status.Text = ("wanted %d - hiding"):format(level)
				local hrp = getHRP()
				if hrp then
					pcall(function()
						hrp.CFrame = hrp.CFrame + Vector3.new(0, 90, 0)
					end)
					task.wait(3)
					pcall(function()
						hrp.CFrame = hrp.CFrame - Vector3.new(0, 20, 0)
					end)
				end
				escaping = false
			elseif level == 0 then
				status.Text = "idle"
			end
		else
			task.wait(0.2)
		end
	end
end)

-- ============================================================
-- teardown
-- ============================================================

local function destroy()
	state.speed = false
	state.jump = false
	state.noclip = false
	state.fly = false
	state.water = false
	local hum = getHum()
	if hum then
		pcall(function()
			hum.WalkSpeed = baseWalk or 16
			hum.JumpPower = baseJump or 50
		end)
	end
	waterY = nil
	baseWalk, baseJump = nil, nil
	if waterPart then
		pcall(function()
			waterPart:Destroy()
		end)
		waterPart = nil
	end
	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	clearFly()
	clearESP()
	pcall(function()
		screen:Destroy()
	end)
	pcall(function()
		espFolder:Destroy()
	end)
end

if getgenvGlobal then
	pcall(function()
		getgenvGlobal().NS_CHEAT = {
			Destroy = destroy,
			State = state,
		}
	end)
end

-- restore on script end
if synGlobal and synGlobal.protect_gui then
	pcall(synGlobal.protect_gui, screen)
end

status.Text = "loaded"
