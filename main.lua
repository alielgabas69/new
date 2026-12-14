local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")

local player = Players.LocalPlayer
while not player do
	task.wait(0.1)
	player = Players.LocalPlayer
end
local playerGui = player:WaitForChild("PlayerGui")

local function clearDict(t)
	if type(t) == "table" then
		for k in pairs(t) do t[k] = nil end
	end
end

local uiParent = (function()
	local hui
	pcall(function()
		if typeof(gethui) == "function" then
			local res = gethui()
			if typeof(res) == "Instance" then hui = res end
		end
	end)
	if hui then return hui end
	return pcall(function() return CoreGui.Name end) and CoreGui or playerGui
end)()

local DEFAULT_CRATE_COST_RUBIES = 1500
local TARGET_CRATE_NAME = "Tier6Hat"
local TIMER_PAUSE_BEFORE_ZERO_SECONDS = 5
local TIMER_WALK_DELAY_SECONDS = 10
local ANTI_AFK_INTERVAL_SECONDS = 600
local MAX_SAFE_ANIM_TRACKS = 48

local runtime = {
	phase = "initializing", active = true,
	tag = tostring(math.floor(os.clock() * 1000)) .. "_" .. tostring(math.random(1000, 9999)),
	antiAfk = true,
	autoSell = false, autoUpgrade = false,
	upgradeCategories = { Shovel = true, Backpack = true, Pet = true },
	autoDig = false, autoRebirth = false, autoBuyCrate = false, autoOpenCrate = false,
	lastBuyCrateStatus = nil, capturedOpenArgs = nil, backpackFullSignal = false, busy = false,
	sellCooldownUntil = 0, upgradeCooldownUntil = 0, digCooldownUntil = 0, digToolEquipRetryUntil = 0,
	rebirthCooldownUntil = 0, buyCrateCooldownUntil = 0, openCrateCooldownUntil = 0,
	timerReturnCooldownUntil = 0, timerTriggeredThisCycle = false, lastTimerSeconds = nil,
	timerPauseActive = false, pendingEquipScheduled = false,
	savedDigPosition = nil, savedDigCFrame = nil, lastKnownRebirthCost = nil,
	ownedCache = {}, ownershipQueryCache = {}, skippedCache = {}, highestBoughtPrice = {},
	sandPartCache = nil, sandPartCacheAt = 0,
	latestBoughtItem = { Shovel = nil, Backpack = nil, Pet = nil },
	equippedLatestForCategory = { Shovel = false, Backpack = false, Pet = false },
	connections = {},
}

if _G.SandHubRuntime then
	local old = _G.SandHubRuntime
	old.active, old.antiAfk, old.autoSell, old.autoUpgrade, old.autoDig, old.autoRebirth, old.autoBuyCrate, old.autoOpenCrate =
		false, false, false, false, false, false, false, false
	if type(old.connections) == "table" then
		for _, conn in ipairs(old.connections) do pcall(function() conn:Disconnect() end) end
	end
end

for _, container in ipairs({ uiParent, playerGui, CoreGui }) do
	pcall(function()
		for _, child in ipairs(container:GetChildren()) do
			if string.find(child.Name, "SandHubUI_", 1, true) then child:Destroy() end
		end
	end)
end

_G.SandHubRuntime = runtime

local function trackConn(conn)
	if conn then table.insert(runtime.connections, conn) end
	return conn
end

local function cleanupConns()
	for _, conn in ipairs(runtime.connections) do pcall(function() conn:Disconnect() end) end
	clearDict(runtime.connections)
end

local function performAntiAFK()
	if not runtime.active or not runtime.antiAfk or runtime.timerPauseActive or runtime.phase == "timer_return" then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new(0, 0))
	end)
end

if player and player.Idled then
	trackConn(player.Idled:Connect(function()
		performAntiAFK()
	end))
end

task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime do
		task.wait(ANTI_AFK_INTERVAL_SECONDS)
		if runtime.active and _G.SandHubRuntime == runtime and runtime.antiAfk then
			performAntiAFK()
		end
	end
end)

local function resetUpgradeProgress()
	clearDict(runtime.ownedCache)
	clearDict(runtime.ownershipQueryCache)
	clearDict(runtime.skippedCache)
	clearDict(runtime.highestBoughtPrice)
	for k in pairs(runtime.latestBoughtItem) do runtime.latestBoughtItem[k] = nil end
	for k in pairs(runtime.equippedLatestForCategory) do runtime.equippedLatestForCategory[k] = false end
end

local eventsFolder = ReplicatedStorage:WaitForChild("Events", 5)
local cratesFolder = ReplicatedStorage:FindFirstChild("Crates")
local tier6HatCrateInst = cratesFolder and cratesFolder:FindFirstChild(TARGET_CRATE_NAME)
local areaSellRemote = eventsFolder and eventsFolder:FindFirstChild("AreaSell")
local backpackFullRemote = eventsFolder and eventsFolder:FindFirstChild("BackpackFull")
local checkIfOwnedRemote = eventsFolder and eventsFolder:FindFirstChild("CheckIfOwned")
local checkoutRemote = eventsFolder and eventsFolder:FindFirstChild("Checkout")
local rebirthRemote = eventsFolder and eventsFolder:FindFirstChild("Rebirth")
local buyCrateRemote = eventsFolder and eventsFolder:FindFirstChild("BuyCrate")
local sendOpenCrateRemote = eventsFolder and eventsFolder:FindFirstChild("SendOpenCrate")

if backpackFullRemote and backpackFullRemote:IsA("RemoteEvent") then
	trackConn(backpackFullRemote.OnClientEvent:Connect(function()
		if not runtime.active then return end
		runtime.backpackFullSignal = true
		if runtime.autoSell then runtime.sellCooldownUntil = 0 end
	end))
end

pcall(function()
	if typeof(hookmetamethod) == "function" and typeof(getnamecallmethod) == "function" and not _G.SandHubOpenCrateHooked then
		_G.SandHubOpenCrateHooked = true
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			local cur = _G.SandHubRuntime
			if cur and cur.active and getnamecallmethod() == "FireServer" and sendOpenCrateRemote and rawequal(self, sendOpenCrateRemote) then
				cur.capturedOpenArgs = table.pack(...)
			end
			return oldNamecall(self, ...)
		end)
	end
end)

local function parseNumber(raw)
	if type(raw) == "number" then return raw end
	if type(raw) ~= "string" then return nil end
	local lower = string.lower(raw):gsub(",", "")
	local amount, suffix = lower:match("([%d]+%.?[%d]*)%s*([kmbt])")
	if not amount then amount, suffix = lower:match("([%d]+%.?[%d]*)"), nil end
	local num = amount and tonumber(amount)
	if not num then return nil end
	local mult = { k = 1e3, m = 1e6, b = 1e9, t = 1e12 }
	return num * (mult[suffix] or 1)
end

local function readNumericNode(node)
	if not node then return nil end
	if node:IsA("TextLabel") or node:IsA("TextButton") then
		local v = parseNumber(node.Text)
		if v ~= nil then return v end
	end
	for _, d in ipairs(node:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			local v = parseNumber(d.Text)
			if v ~= nil then return v end
		end
	end
	return nil
end

local function getGuiRoot(subPathList)
	for _, rootGui in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		local cur = rootGui
		for _, seg in ipairs(subPathList) do cur = cur and cur:FindFirstChild(seg) end
		if cur then return cur end
	end
	return nil
end

local function activateGuiControl(node)
	if not node then return false end
	local function fireBtn(btn)
		pcall(function() btn:Activate() end)
		if typeof(firesignal) == "function" then
			pcall(function()
				firesignal(btn.MouseButton1Click)
				firesignal(btn.MouseButton1Down)
				firesignal(btn.MouseButton1Up)
				firesignal(btn.Activated)
			end)
		end
	end
	if node:IsA("GuiButton") then fireBtn(node) end
	for _, d in ipairs(node:GetDescendants()) do
		if d:IsA("GuiButton") then fireBtn(d) end
	end
	return true
end

-- UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI_" .. runtime.tag
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.Parent = uiParent

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromOffset(265, 432)
mainFrame.Position = UDim2.fromOffset(110, 80)
mainFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
mainFrame.BorderSizePixel = 0
mainFrame.ZIndex = 2
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

local titleBar = Instance.new("TextLabel")
titleBar.Size = UDim2.new(1, -65, 0, 34)
titleBar.Position = UDim2.fromOffset(10, 0)
titleBar.BackgroundTransparency = 1
titleBar.Text = "SAND AUTO HUB working ?"
titleBar.TextColor3 = Color3.new(1, 1, 1)
titleBar.Font = Enum.Font.GothamBold
titleBar.TextSize = 13
titleBar.TextXAlignment = Enum.TextXAlignment.Left
titleBar.Active = true
titleBar.ZIndex = 3
titleBar.Parent = mainFrame

local function makeTopBtn(txt, xOff, bgColor, zIdx)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(24, 24)
	b.Position = UDim2.new(1, xOff, 0, 5)
	b.BackgroundColor3 = bgColor
	b.Text = txt
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = txt == "X" and 12 or 14
	b.Active = true
	b.ZIndex = zIdx
	b.Parent = mainFrame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local minBtn = makeTopBtn("-", -54, Color3.fromRGB(45, 52, 68), 6)
local closeBtn = makeTopBtn("X", -28, Color3.fromRGB(170, 50, 55), 6)

local bodyFrame = Instance.new("Frame")
bodyFrame.Size = UDim2.new(1, 0, 1, -34)
bodyFrame.Position = UDim2.fromOffset(0, 34)
bodyFrame.BackgroundTransparency = 1
bodyFrame.ZIndex = 3
bodyFrame.Parent = mainFrame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 20)
statusLabel.Position = UDim2.fromOffset(10, 4)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Status: Ready"
statusLabel.TextColor3 = Color3.fromRGB(140, 220, 170)
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.ZIndex = 4
statusLabel.Parent = bodyFrame

local lastStatusText = nil
local function setStatus(value)
	local formatted = "Status: " .. tostring(value)
	if formatted == lastStatusText then return end
	if statusLabel and statusLabel.Parent and runtime.active and _G.SandHubRuntime == runtime then
		lastStatusText = formatted
		statusLabel.Text = formatted
	end
end

local function anyToggleEnabled()
	return runtime.autoSell or runtime.autoUpgrade or runtime.autoDig
		or runtime.autoRebirth or runtime.autoBuyCrate or runtime.autoOpenCrate
end

local reEquipDigToolAfterRebirth

local function createToggle(labelText, yPos, stateKey, defaultEnabled)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 34)
	btn.Position = UDim2.fromOffset(10, yPos)
	local enabled = defaultEnabled == true or runtime[stateKey] == true
	runtime[stateKey] = enabled
	btn.BackgroundColor3 = enabled and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
	btn.Text = labelText .. (enabled and ": ON" or ": OFF")
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.Active = true
	btn.ZIndex = 6
	btn.Parent = bodyFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local lastPress = 0
	trackConn(btn.Activated:Connect(function()
		local now = os.clock()
		if now - lastPress < 0.15 then return end
		lastPress = now
		runtime[stateKey] = not runtime[stateKey]
		local cdKey = stateKey .. "CooldownUntil"
		if runtime[cdKey] ~= nil then runtime[cdKey] = 0 end
		if stateKey == "autoBuyCrate" then runtime.lastBuyCrateStatus = nil end
		local nowEnabled = runtime[stateKey]
		btn.Text = labelText .. (nowEnabled and ": ON" or ": OFF")
		btn.BackgroundColor3 = nowEnabled and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
		if stateKey == "autoDig" and nowEnabled then
			runtime.digToolEquipRetryUntil = 0
			if reEquipDigToolAfterRebirth then
				task.defer(function()
					reEquipDigToolAfterRebirth(2.0)
				end)
			end
		end
		if stateKey ~= "antiAfk" then
			setStatus(anyToggleEnabled() and "Active" or "Idle")
		end
	end))
end

local function createUpgradeSubToggle(labelText, categoryKey, yPos)
	local btn = Instance.new("TextButton")
	if categoryKey == "Backpack" then
		btn.Position, btn.Size = UDim2.new(0.5, 3, 0, yPos), UDim2.new(0.5, -13, 0, 26)
	elseif categoryKey == "Shovel" then
		btn.Position, btn.Size = UDim2.new(0, 10, 0, yPos), UDim2.new(0.5, -13, 0, 26)
	else
		btn.Position, btn.Size = UDim2.new(0, 10, 0, yPos), UDim2.new(1, -20, 0, 26)
	end
	local on = runtime.upgradeCategories[categoryKey] == true
	btn.BackgroundColor3 = on and Color3.fromRGB(45, 95, 145) or Color3.fromRGB(34, 39, 50)
	btn.Text = labelText .. (on and ": ON" or ": OFF")
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Active = true
	btn.ZIndex = 6
	btn.Parent = bodyFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local lastPress = 0
	trackConn(btn.Activated:Connect(function()
		local now = os.clock()
		if now - lastPress < 0.15 then return end
		lastPress = now
		local nextVal = not (runtime.upgradeCategories[categoryKey] == true)
		runtime.upgradeCategories[categoryKey] = nextVal
		runtime.upgradeCooldownUntil = 0
		btn.Text = labelText .. (nextVal and ": ON" or ": OFF")
		btn.BackgroundColor3 = nextVal and Color3.fromRGB(45, 95, 145) or Color3.fromRGB(34, 39, 50)
	end))
end

createToggle("Anti-AFK", 28, "antiAfk", true)
createToggle("Auto Sell", 68, "autoSell", false)
createToggle("Auto Upgrade", 108, "autoUpgrade", false)
createUpgradeSubToggle("Shovel", "Shovel", 146)
createUpgradeSubToggle("Backpack", "Backpack", 146)
createUpgradeSubToggle("Pets", "Pet", 176)
createToggle("Auto Dig", 210, "autoDig", false)
createToggle("Auto Rebirth", 250, "autoRebirth", false)
createToggle("Auto Buy Crate", 290, "autoBuyCrate", false)
createToggle("Auto Open Crate", 330, "autoOpenCrate", false)

trackConn(UserInputService.InputBegan:Connect(function(input)
	if not runtime.active or _G.SandHubRuntime ~= runtime then return end
	if input.KeyCode == Enum.KeyCode.LeftControl then
		if screenGui and screenGui.Parent then
			screenGui.Enabled = not screenGui.Enabled
		end
	end
end))

local isMinimized = false
trackConn(minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	bodyFrame.Visible = not isMinimized
	mainFrame.Size = isMinimized and UDim2.fromOffset(265, 34) or UDim2.fromOffset(265, 432)
	minBtn.Text = isMinimized and "+" or "-"
end))

local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function cleanupExcessAnimationTracks(hum, keepUnderCount)
	if not hum then return end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then return end
	local targetLimit = tonumber(keepUnderCount) or MAX_SAFE_ANIM_TRACKS
	pcall(function()
		local tracks = animator:GetPlayingAnimationTracks()
		if #tracks > targetLimit then
			for i = 1, (#tracks - targetLimit) do
				local tr = tracks[i]
				if tr then
					pcall(function() tr:Stop(0) end)
					pcall(function() tr:Destroy() end)
				end
			end
		end
	end)
end

local function restoreNormalHumanoidState(char, root, hum, forceGettingUp)
	if root then
		pcall(function() root.Anchored = false end)
	end
	if hum then
		cleanupExcessAnimationTracks(hum, MAX_SAFE_ANIM_TRACKS)
		local wasStuck = hum.PlatformStand or hum.Sit
		if not wasStuck then
			pcall(function()
				if hum:GetState() == Enum.HumanoidStateType.Physics then
					wasStuck = true
				end
			end)
		end
		pcall(function()
			hum.PlatformStand = false
			hum.Sit = false
			hum.AutoRotate = true
		end)
		if forceGettingUp and wasStuck then
			pcall(function()
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
	end
end

trackConn(closeBtn.MouseButton1Click:Connect(function()
	runtime.active, runtime.antiAfk, runtime.autoSell, runtime.autoUpgrade, runtime.autoDig, runtime.autoRebirth, runtime.autoBuyCrate, runtime.autoOpenCrate =
		false, false, false, false, false, false, false, false
	cleanupConns()
	local char = player.Character
	local root = getRootPart()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	restoreNormalHumanoidState(char, root, hum, true)
	screenGui:Destroy()
end))

do
	local dragging, dragStart, frameStart = false, nil, nil
	trackConn(titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, frameStart = true, input.Position, mainFrame.Position
		end
	end))
	trackConn(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			mainFrame.Position = UDim2.new(frameStart.X.Scale, frameStart.X.Offset + delta.X, frameStart.Y.Scale, frameStart.Y.Offset + delta.Y)
		end
	end))
	trackConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
end

local function zeroCharacterVelocities(char, root)
	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

local function getPlayerRubies()
	local val = readNumericNode(getGuiRoot({ "Buttons", "Rubies" }))
	if val ~= nil then return val end
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			if stat:IsA("ValueBase") and string.find(string.lower(stat.Name), "ruby", 1, true) then
				local num = tonumber(stat.Value)
				if num ~= nil then return num end
			end
		end
	end
	return nil
end

local function getCrateRubyPrice() return DEFAULT_CRATE_COST_RUBIES end

local function getTier6HatAmount()
	local node = getGuiRoot({ "Crates", "HatCratesFrame", "Scroll", TARGET_CRATE_NAME, "Amount" })
	local val = readNumericNode(node)
	return val ~= nil and math.max(0, math.floor(val)) or nil
end

local function getPlayerCoins()
	for _, node in ipairs({ getGuiRoot({ "UpgradeShop", "Coins" }), getGuiRoot({ "Buttons", "Coins" }) }) do
		local val = readNumericNode(node)
		if val ~= nil then return val end
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			local name = string.lower(stat.Name)
			if stat:IsA("ValueBase") and (string.find(name, "coin", 1, true) or string.find(name, "cash", 1, true) or string.find(name, "money", 1, true)) then
				local val = tonumber(stat.Value)
				if val ~= nil then return val end
			end
		end
	end
	return nil
end

local function getRebirthCost()
	for _, node in ipairs({ getGuiRoot({ "Rebirth", "Needed", "Coins" }), getGuiRoot({ "Rebirth", "Needed" }) }) do
		local val = readNumericNode(node)
		if val ~= nil and val > 0 then return val end
	end
	return nil
end

local function resetUpgradeProgressIfRebirthed()
	local cost = getRebirthCost()
	if cost ~= nil then
		if runtime.lastKnownRebirthCost ~= nil and cost ~= runtime.lastKnownRebirthCost then
			resetUpgradeProgress()
		end
		runtime.lastKnownRebirthCost = cost
	end
end

local function isBackpackFull()
	if runtime.backpackFullSignal == true then return true end
	local fullGui = getGuiRoot({ "Popups", "BackpackFull" })
	return fullGui ~= nil and fullGui:IsA("GuiObject") and fullGui.Visible
end

local function performAutoBuyCrate()
	if not buyCrateRemote or not buyCrateRemote.Parent then
		local ev = ReplicatedStorage:FindFirstChild("Events")
		buyCrateRemote = ev and ev:FindFirstChild("BuyCrate")
	end
	if not buyCrateRemote then
		runtime.lastBuyCrateStatus = "BuyCrate remote not found"
		return false, runtime.lastBuyCrateStatus
	end

	local requiredRubies = getCrateRubyPrice()
	local rubies = getPlayerRubies()
	if rubies ~= nil and rubies < requiredRubies then
		runtime.lastBuyCrateStatus = "Need " .. tostring(math.floor(requiredRubies)) .. " Rubies (" .. tostring(math.floor(rubies)) .. ")"
		return false, runtime.lastBuyCrateStatus
	end

	if not tier6HatCrateInst or not tier6HatCrateInst.Parent then
		local cf = ReplicatedStorage:FindFirstChild("Crates")
		tier6HatCrateInst = cf and cf:FindFirstChild(TARGET_CRATE_NAME)
	end
	local crateInst = tier6HatCrateInst or TARGET_CRATE_NAME
	local amountBefore = getTier6HatAmount()
	runtime.lastBuyCrateStatus = "Buying Tier6Hat (1500 Rubies)..."
	setStatus(runtime.lastBuyCrateStatus)

	local ok, callErr = pcall(function()
		if buyCrateRemote:IsA("RemoteEvent") then buyCrateRemote:FireServer(crateInst, player.Name, 1)
		elseif buyCrateRemote:IsA("RemoteFunction") then buyCrateRemote:InvokeServer(crateInst, player.Name, 1) end
	end)
	if not ok then
		runtime.lastBuyCrateStatus = "BuyCrate error: " .. tostring(callErr)
		return false, runtime.lastBuyCrateStatus
	end

	local deadline = os.clock() + 0.6
	while runtime.active and os.clock() < deadline do
		local amountAfter = getTier6HatAmount()
		if amountAfter ~= nil and (amountBefore == nil or amountAfter > amountBefore) then
			runtime.lastBuyCrateStatus = "Bought Tier6Hat (" .. tostring(amountAfter) .. ")"
			return true, runtime.lastBuyCrateStatus
		end
		task.wait(0.06)
	end

	runtime.lastBuyCrateStatus = "Bought/Fired Tier6Hat"
	return true, runtime.lastBuyCrateStatus
end

local function resolveOpenCrateRemote()
	if sendOpenCrateRemote and sendOpenCrateRemote.Parent then
		return sendOpenCrateRemote
	end
	local ev = ReplicatedStorage:FindFirstChild("Events")
	if ev then
		sendOpenCrateRemote = ev:FindFirstChild("SendOpenCrate") or ev:FindFirstChild("OpenCrate")
	end
	return sendOpenCrateRemote
end

local function resolveTier6HatCrateInst()
	if tier6HatCrateInst and tier6HatCrateInst.Parent then
		return tier6HatCrateInst
	end
	local cf = ReplicatedStorage:FindFirstChild("Crates")
	tier6HatCrateInst = cf and cf:FindFirstChild(TARGET_CRATE_NAME)
	return tier6HatCrateInst
end

local function confirmChooseOpenIfVisible()
	local chooseYes = getGuiRoot({ "Inventory", "ChooseOpen", "Yes" })
	if chooseYes then activateGuiControl(chooseYes); return true end
	return false
end

local function performAutoOpenCrate()
	local ownedCrates = getTier6HatAmount()
	if ownedCrates ~= nil and ownedCrates <= 0 then return false, "No Tier6Hat crates to open" end
	setStatus("Opening Tier6Hat crate...")
	local opened = confirmChooseOpenIfVisible()
	local openRemote = resolveOpenCrateRemote()
	local crateInst = resolveTier6HatCrateInst() or TARGET_CRATE_NAME

	if openRemote then
		local ok, err = pcall(function()
			local args = runtime.capturedOpenArgs
			if args and args.n and args.n > 0 then
				local unpacked = { table.unpack(args, 1, args.n) }
				if openRemote:IsA("RemoteEvent") then openRemote:FireServer(table.unpack(unpacked))
				elseif openRemote:IsA("RemoteFunction") then openRemote:InvokeServer(table.unpack(unpacked)) end
			else
				if openRemote:IsA("RemoteEvent") then
					openRemote:FireServer(crateInst, 1)
					task.wait(0.05)
					openRemote:FireServer(crateInst)
					task.wait(0.05)
					openRemote:FireServer(TARGET_CRATE_NAME)
				elseif openRemote:IsA("RemoteFunction") then
					openRemote:InvokeServer(crateInst, 1)
				end
			end
		end)
		if not ok and not opened then return false, "SendOpenCrate failed: " .. tostring(err) end
		opened = true
	end

	if opened then
		task.wait(0.12)
		confirmChooseOpenIfVisible()
		local deadline, sawSpin = os.clock() + 6.0, false
		while runtime.active and os.clock() < deadline do
			confirmChooseOpenIfVisible()
			local spinner = getGuiRoot({ "Inventory", "CrateSpinner", "Spinner" })
			local spinning = spinner and ((spinner:IsA("GuiObject") and spinner.Visible) or (spinner.Parent and spinner.Parent:IsA("GuiObject") and spinner.Parent.Visible))
			if spinning then
				sawSpin = true
				setStatus("Spinning crate...")
			elseif sawSpin then
				task.wait(0.2)
				return true, "Opened Tier6Hat crate"
			end
			task.wait(0.12)
		end
		return true, "Opened Tier6Hat crate"
	end
	return false, "Open crate failed"
end

local function moveToCFrameSafe(cf, yLift)
	local char, root = player.Character, getRootPart()
	if not char or not root or not cf then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	restoreNormalHumanoidState(char, root, hum, true)
	local _, yRot = cf:ToEulerAnglesYXZ()
	root.Anchored = true
	zeroCharacterVelocities(char, root)
	root.CFrame = CFrame.new(cf.Position + Vector3.new(0, yLift or 3.5, 0)) * CFrame.Angles(0, yRot, 0)
	task.wait(0.06)
	zeroCharacterVelocities(char, root)
	restoreNormalHumanoidState(char, root, hum, false)
	task.wait(0.03)
	zeroCharacterVelocities(char, root)
	return true
end

local function getSandBlockParts()
	local now = os.clock()
	if runtime.sandPartCache and now - (runtime.sandPartCacheAt or 0) < 2.0 then
		local valid = {}
		for _, part in ipairs(runtime.sandPartCache) do
			if part and part.Parent and part:IsA("BasePart") then
				table.insert(valid, part)
			end
		end
		runtime.sandPartCache = valid
		if #valid > 0 then return valid end
	end

	local parts = {}
	local seen = {}
	local function addPart(p)
		if p and p:IsA("BasePart") and p.Parent and not seen[p] then
			seen[p] = true
			table.insert(parts, p)
		end
	end

	local folder = workspace:FindFirstChild("SandBlocks")
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			addPart(d)
		end
	end

	if #parts == 0 then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") then
				local lowName = string.lower(d.Name)
				local parentLow = d.Parent and string.lower(d.Parent.Name) or ""
				if d.Name:match("^%-?%d+,%s*%-?%d+%.?%d*,%s*%-?%d+")
					or string.find(lowName, "sand", 1, true)
					or string.find(parentLow, "sand", 1, true) then
					addPart(d)
				end
			end
		end
	end

	runtime.sandPartCache = parts
	runtime.sandPartCacheAt = now
	return parts
end

local function findAboveNearestSandBlock(currentPos)
	if not currentPos then return nil end
	local parts = getSandBlockParts()
	local nearest, bestDist = nil, math.huge
	for _, p in ipairs(parts) do
		if p and p.Parent and p:IsA("BasePart") then
			local center = p.Position
			local dist = (Vector3.new(center.X, 0, center.Z) - Vector3.new(currentPos.X, 0, currentPos.Z)).Magnitude
			if dist < bestDist then
				bestDist, nearest = dist, p
			end
		end
	end
	if not nearest then return nil end
	local c = nearest.Position
	local topY = c.Y + (nearest.Size.Y * 0.5)
	return CFrame.new(c.X, topY, c.Z)
end

local function walkToSandBlock(aboveSandCf)
	if not aboveSandCf then return false end

	local standGoal = Vector3.new(aboveSandCf.Position.X, aboveSandCf.Position.Y + 2.0, aboveSandCf.Position.Z)
	local function getLiveCharacter()
		local char = player.Character
		local root = getRootPart()
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not root or not hum or hum.Health <= 0 then return nil, nil, nil end
		restoreNormalHumanoidState(char, root, hum, false)
		return char, root, hum
	end
	local function distanceTo(goal, root)
		return (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
	end
	local function moveAndWait(goal, timeout, arriveRadius)
		local radius = arriveRadius or 1.5
		local _, root, hum = getLiveCharacter()
		if not root or not hum then return false end
		hum:MoveTo(goal)
		local deadline = os.clock() + timeout
		while runtime.active and runtime.phase == "timer_return" and os.clock() < deadline do
			local _, currentRoot, currentHum = getLiveCharacter()
			if not currentRoot or not currentHum then return false end
			currentHum:MoveTo(goal)
			if distanceTo(goal, currentRoot) <= radius then return true end
			task.wait(0.1)
		end
		local _, finalRoot = getLiveCharacter()
		return finalRoot ~= nil and distanceTo(goal, finalRoot) <= math.max(radius + 0.5, 2.0)
	end

	local char, root, hum = getLiveCharacter()
	if not root then return false end
	if distanceTo(standGoal, root) <= 1.5 then
		restoreNormalHumanoidState(char, root, hum, false)
		return true
	end
	setStatus("Walking to center of nearest SandBlock...")

	local reached = false
	for attempt = 1, 3 do
		if not runtime.active or runtime.phase ~= "timer_return" then break end
		local _, currentRoot = getLiveCharacter()
		if not currentRoot then
			task.wait(0.25)
		else
			local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 4.5, AgentCanJump = true })
			local pathOk = pcall(function() path:ComputeAsync(currentRoot.Position, standGoal) end)
			if pathOk and path.Status == Enum.PathStatus.Success then
				local waypoints = path:GetWaypoints()
				for i = 2, #waypoints do
					if not runtime.active or runtime.phase ~= "timer_return" then break end
					local _, liveRoot, liveHum = getLiveCharacter()
					if not liveRoot or not liveHum then break end
					local wp = waypoints[i]
					if distanceTo(wp.Position, liveRoot) > 1.5 then
						if wp.Action == Enum.PathWaypointAction.Jump then
							local isAirborne = false
							pcall(function()
								local state = liveHum:GetState()
								isAirborne = (state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall)
							end)
							if not isAirborne then
								liveHum.Jump = true
							end
						end
						local timeout = math.clamp((wp.Position - liveRoot.Position).Magnitude / 8, 4, 10)
						if not moveAndWait(wp.Position, timeout, 1.5) then break end
					end
				end
			end

			local _, afterPathRoot = getLiveCharacter()
			local directTimeout = math.clamp((afterPathRoot and (standGoal - afterPathRoot.Position).Magnitude or 20) / 6, 8, 18)
			if moveAndWait(standGoal, directTimeout, 1.5) then
				reached = true
				break
			end
		end
		task.wait(0.35)
	end

	local doneChar, doneRoot, doneHum = getLiveCharacter()
	restoreNormalHumanoidState(doneChar, doneRoot, doneHum, false)
	return reached or (doneRoot ~= nil and distanceTo(standGoal, doneRoot) <= 2.2)
end

local function findNearestSellHut(originPos)
	local bestCf, bestDist = nil, math.huge
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == "SellHut" or string.find(string.lower(child.Name), "sell", 1, true) then
			local cf
			if child:IsA("BasePart") then cf = child.CFrame + Vector3.new(0, child.Size.Y * 0.5, 0)
			elseif child:IsA("Model") then
				local ok, piv = pcall(function() return child:GetPivot() end)
				if ok and typeof(piv) == "CFrame" then cf = piv
				else
					local p = child:FindFirstChildWhichIsA("BasePart", true)
					if p then cf = p.CFrame + Vector3.new(0, p.Size.Y * 0.5, 0) end
				end
			end
			if cf then
				local d = (cf.Position - originPos).Magnitude
				if d < bestDist then bestDist, bestCf = d, cf end
			end
		end
	end
	return bestCf
end

local function parseTimerSeconds(txt)
	if type(txt) ~= "string" then return nil end
	local c = string.lower(txt):gsub("[%s]", "")
	if c == "" then return nil end
	local h, m, s = c:match("^(%d+):(%d+):(%d+)$")
	if h then return (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0) end
	local a, b = c:match("^(%d+):(%d+)$")
	if a then return (tonumber(a) or 0) * 60 + (tonumber(b) or 0) end
	local secsOnly = c:match("^(%d+%.?%d*)s?$")
	return secsOnly and tonumber(secsOnly) or nil
end

local function readCurrentTimerSeconds()
	local best
	local function scanNode(n)
		if n and (n:IsA("TextLabel") or n:IsA("TextButton")) then
			local s = parseTimerSeconds(n.Text)
			if s ~= nil and (best == nil or s < best) then best = s end
		end
	end
	local tl = getGuiRoot({ "Popups", "TimeLeft" })
	if tl then
		scanNode(tl)
		for _, d in ipairs(tl:GetDescendants()) do scanNode(d) end
		if best ~= nil then return best end
	end
	for _, rg in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		if rg then
			for _, d in ipairs(rg:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local ln = string.lower(d.Name)
					if string.find(ln, "timeleft", 1, true) or string.find(ln, "timer", 1, true) or string.find(d.Text, ":", 1, true) ~= nil then
						scanNode(d)
					end
				end
			end
		end
	end
	return best
end

local function runBackgroundTimerReturn()
	local now = os.clock()
	local secs = readCurrentTimerSeconds()
	if secs ~= nil and secs > 0 then
		runtime.lastTimerSeconds = secs
		runtime.timerTriggeredThisCycle = false
		if secs <= TIMER_PAUSE_BEFORE_ZERO_SECONDS and not runtime.timerPauseActive then
			local r = getRootPart()
			if r then runtime.savedDigCFrame, runtime.savedDigPosition = r.CFrame, r.Position end
			runtime.timerPauseActive = true
			setStatus("Timer ending - automation paused")
		elseif not runtime.timerPauseActive and runtime.phase ~= "timer_return" and runtime.phase ~= "sell" then
			local r = getRootPart()
			if r then runtime.savedDigCFrame, runtime.savedDigPosition = r.CFrame, r.Position end
		end
		return
	end

	local hitZero = (secs ~= nil and secs <= 0) or (secs == nil and runtime.lastTimerSeconds ~= nil and runtime.lastTimerSeconds <= 1.5)
	if hitZero and not runtime.timerTriggeredThisCycle and now >= runtime.timerReturnCooldownUntil then
		runtime.timerTriggeredThisCycle = true
		runtime.timerReturnCooldownUntil = now + TIMER_WALK_DELAY_SECONDS + 4.0
		runtime.lastTimerSeconds = nil
		runtime.timerPauseActive = true
		runtime.phase = "timer_return"

		local waitEnd = os.clock() + TIMER_WALK_DELAY_SECONDS
		while runtime.active and os.clock() < waitEnd do
			setStatus("0:00 - waiting " .. tostring(math.max(0, math.ceil(waitEnd - os.clock()))) .. "s after teleport before sand walk...")
			task.wait(0.1)
		end

		local characterReadyEnd = os.clock() + 8.0
		while runtime.active and os.clock() < characterReadyEnd do
			local char = player.Character
			local root = getRootPart()
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum.Health > 0 then break end
			task.wait(0.2)
		end

		runtime.sandPartCache = nil
		local aboveSandCf
		local searchEnd = os.clock() + 12.0
		while runtime.active and os.clock() < searchEnd do
			local r = getRootPart()
			if r then
				aboveSandCf = findAboveNearestSandBlock(r.Position)
				if aboveSandCf then break end
			end
			task.wait(0.25)
		end

		if runtime.active and aboveSandCf then
			if walkToSandBlock(aboveSandCf) then
				runtime.savedDigPosition = aboveSandCf.Position
				setStatus("Walked above center of nearest SandBlock")
			else
				setStatus("Could not reach SandBlock")
			end
		elseif runtime.active then
			setStatus("No SandBlocks part found")
		end

		runtime.timerPauseActive = false
		runtime.phase = "idle"
	elseif secs == nil or secs > 0 then
		runtime.timerTriggeredThisCycle = false
	end
end

local function performAutoSell()
	if not areaSellRemote then return false, "AreaSell remote missing" end
	local root = getRootPart()
	if not root then return false, "No character" end
	local returnCf = root.CFrame + Vector3.new(0, 1.5, 0)
	local coinsBefore = getPlayerCoins()
	setStatus("Selling...")
	local function fireSell()
		pcall(function()
			if areaSellRemote:IsA("RemoteEvent") then areaSellRemote:FireServer()
			elseif areaSellRemote:IsA("RemoteFunction") then areaSellRemote:InvokeServer() end
		end)
	end
	fireSell()
	task.wait(0.15)
	local coinsAfter = getPlayerCoins()
	if (coinsBefore ~= nil and coinsAfter ~= nil and coinsAfter > coinsBefore) or not isBackpackFull() then
		runtime.backpackFullSignal = false
		return true, "Sold in place"
	end
	local hutCf = findNearestSellHut(root.Position)
	if not hutCf then
		runtime.backpackFullSignal = false
		return false, "SellHut not found"
	end
	setStatus("Moving to SellHut...")
	moveToCFrameSafe(hutCf, 3.5)
	local sellEnd = os.clock() + 1.5
	while runtime.active and runtime.autoSell and os.clock() < sellEnd do
		fireSell()
		task.wait(0.2)
		local cNow = getPlayerCoins()
		if not isBackpackFull() or (coinsBefore ~= nil and cNow ~= nil and cNow > coinsBefore) then break end
	end
	setStatus("Returning...")
	moveToCFrameSafe(returnCf, 2.5)
	runtime.backpackFullSignal = false
	return true, "Sold & returned"
end

local SKIP_UPGRADE_ITEMS = {
	["dynamite"] = true, ["c4"] = true, ["nuke"] = true, ["golden nuke"] = true,
	["grenade"] = true, ["firework"] = true, ["super storage"] = true, ["super storage 2"] = true,
	["super storage 3"] = true, ["superstorage"] = true, ["superstorage 2"] = true, ["superstorage 3"] = true,
	["superstorge"] = true, ["superstorge 2"] = true, ["superstorge 3"] = true, ["dark pegasus"] = true,
}

local TOOL_CATALOG = {
	{ name = "Spade", price = 100 }, { name = "Toy Shovel", price = 250 }, { name = "Small Shovel", price = 600 },
	{ name = "Medium Shovel", price = 2100 }, { name = "Large Shovel", price = 8800 }, { name = "Big Scooper", price = 24000 },
	{ name = "Rake", price = 40000 }, { name = "Vacuum", price = 65000 }, { name = "Dynamite", price = 185000 },
	{ name = "Lollipop", price = 200000 }, { name = "Giant Shovel", price = 250000 }, { name = "Chisel", price = 300000 },
	{ name = "Magical Message Bottle", price = 400000 }, { name = "Metal Detector", price = 500000 }, { name = "C4", price = 1500000 },
	{ name = "Jack Hammer", price = 3000000 }, { name = "Golden Spoon", price = 10000000 }, { name = "Candy Hammer", price = 20000000 },
	{ name = "Dual Scoops", price = 22000000 }, { name = "Pickaxe", price = 25000000 }, { name = "Golden Bucket", price = 30000000 },
	{ name = "Drill", price = 45000000 }, { name = "Nuke", price = 100000000 }, { name = "Easter Basket", price = 250000000 },
	{ name = "Golden Nuke", price = 300000000 }, { name = "Dual Drills", price = 500000000 }, { name = "Magnifying Glass", price = 1000000000 },
	{ name = "Grenade", price = 1500000000 }, { name = "Golden Metal Detector", price = 3000000000 }, { name = "Claw Scooper", price = 4000000000 },
	{ name = "Magical Map", price = 5000000000 }, { name = "Sword", price = 5000000000 }, { name = "Spiked Shovel", price = 6000000000 },
	{ name = "Double Big Scooper", price = 20000000000 }, { name = "Firework", price = 80000000000 }, { name = "Hoover", price = 100000000000 },
	{ name = "Golden Fork", price = 125000000000 }, { name = "Lawn Mower", price = 250000000000 }, { name = "Trident", price = 300000000000 },
	{ name = "Lazer Gun", price = 500000000000 }, { name = "Great Sword", price = 650000000000 }, { name = "Alien Lazer Gun", price = 700000000000 },
	{ name = "Police Baton", price = 800000000000 }, { name = "Flaming Axe", price = 1000000000000 },
}

local SHOVEL_RANK_BY_NAME = {}
for _, item in ipairs(TOOL_CATALOG) do
	local low = string.lower(item.name)
	if not SKIP_UPGRADE_ITEMS[low] then
		SHOVEL_RANK_BY_NAME[low] = item.price
	end
end

local function getShovelScore(tool)
	if not tool or not tool:IsA("Tool") then return -1 end
	local low = string.lower(tool.Name)
	if SKIP_UPGRADE_ITEMS[low] then return -1 end
	local latest = runtime.latestBoughtItem and runtime.latestBoughtItem.Shovel
	if latest and type(latest.name) == "string" and string.lower(latest.name) == low then
		return math.max(tonumber(latest.price) or 0, SHOVEL_RANK_BY_NAME[low] or 0) + 1e15
	end
	local catalogPrice = SHOVEL_RANK_BY_NAME[low]
	if catalogPrice then return catalogPrice end
	if tool:FindFirstChild("RemoteClick", true) then return 1 end
	return -1
end

local function pickBestOwnedDigTool(char, backpack)
	local bestTool, bestScore = nil, -1
	local function scanContainer(container)
		if not container then return end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") then
				local score = getShovelScore(item)
				if score > bestScore then
					bestScore, bestTool = score, item
				end
			end
		end
	end
	scanContainer(char)
	scanContainer(backpack)
	return bestTool
end

local function hasDigToolEquipped(char)
	if not char then return false end
	local bestOwned = pickBestOwnedDigTool(char, player:FindFirstChildOfClass("Backpack"))
	if bestOwned then
		return bestOwned.Parent == char
	end
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Tool") and c:FindFirstChild("RemoteClick", true) then
			return true
		end
	end
	return false
end

local digRayParams = RaycastParams.new()
digRayParams.FilterType = Enum.RaycastFilterType.Exclude
digRayParams.IgnoreWater = true

local function performAutoDig()
	local char, root = player.Character, getRootPart()
	if not char or not root then return false, "No character" end
	local remoteClick
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Tool") then
			remoteClick = c:FindFirstChild("RemoteClick", true)
			if remoteClick then break end
		end
	end
	if not remoteClick and reEquipDigToolAfterRebirth and os.clock() >= runtime.digToolEquipRetryUntil then
		runtime.digToolEquipRetryUntil = os.clock() + 1.0
		reEquipDigToolAfterRebirth(2.0)
		char = player.Character
		root = getRootPart()
		if not char or not root then return false, "No character" end
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Tool") then
				remoteClick = c:FindFirstChild("RemoteClick", true)
				if remoteClick then break end
			end
		end
	end
	if not remoteClick then return false, "Waiting for shovel/drill" end

	digRayParams.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -10, 0), digRayParams)
	local target = (hit and hit.Instance and hit.Instance:IsA("BasePart")) and hit.Instance or nil
	if not target then
		local folder = workspace:FindFirstChild("SandBlocks")
		if folder then
			local bestDist = 7.5
			for _, part in ipairs(folder:GetChildren()) do
				if part:IsA("BasePart") then
					local dx, dz = math.abs(part.Position.X - root.Position.X), math.abs(part.Position.Z - root.Position.Z)
					local dy = root.Position.Y - part.Position.Y
					if dx <= 3.5 and dz <= 3.5 and dy >= -1.0 and dy <= 10.0 and math.abs(dy) < bestDist then
						bestDist, target = math.abs(dy), part
					end
				end
			end
		end
	end
	if not target then return false, "No sand directly under you" end

	return pcall(function()
		if remoteClick:IsA("RemoteEvent") then remoteClick:FireServer(target)
		elseif remoteClick:IsA("RemoteFunction") then remoteClick:InvokeServer(target) end
	end)
end

local function equipSlotOne(itemName)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if hum and backpack then
		cleanupExcessAnimationTracks(hum, MAX_SAFE_ANIM_TRACKS)
		if itemName and char:FindFirstChild(itemName) then return true end
		local tool = itemName and backpack:FindFirstChild(itemName)
		if not tool and itemName then
			local tl = string.lower(itemName)
			for _, c in ipairs(backpack:GetChildren()) do
				if c:IsA("Tool") and string.lower(c.Name) == tl then tool = c; break end
			end
		end
		if not tool then
			tool = pickBestOwnedDigTool(char, backpack)
		end
		if not tool then
			for _, c in ipairs(backpack:GetChildren()) do
				if c:IsA("Tool") then tool = c; break end
			end
		end
		if tool then
			if char and char:FindFirstChild(tool.Name) then return true end
			pcall(function() hum:EquipTool(tool) end)
			if char and char:FindFirstChild(tool.Name) then return true end
		end
	end
	pcall(function()
		local vim = game:GetService("VirtualInputManager")
		if vim and typeof(vim.SendKeyEvent) == "function" then
			vim:SendKeyEvent(true, Enum.KeyCode.One, false, game)
			vim:SendKeyEvent(false, Enum.KeyCode.One, false, game)
		end
	end)
	return (itemName and char and char:FindFirstChild(itemName) ~= nil) or (hum ~= nil and backpack ~= nil)
end

reEquipDigToolAfterRebirth = function(maxWait)
	local deadline = os.clock() + (tonumber(maxWait) or 5.0)
	local lastAttemptAt = 0

	while runtime.active and os.clock() < deadline do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")

		if hum then
			cleanupExcessAnimationTracks(hum, MAX_SAFE_ANIM_TRACKS)
		end

		if hasDigToolEquipped(char) then
			return true
		end

		if char and hum and backpack then
			local candidate = pickBestOwnedDigTool(char, backpack)
			if candidate and candidate.Parent == char then
				return true
			end

			if candidate and candidate.Parent == backpack and os.clock() - lastAttemptAt >= 0.25 then
				lastAttemptAt = os.clock()
				task.wait(0.05)
				if candidate.Parent == backpack and char.Parent then
					cleanupExcessAnimationTracks(hum, MAX_SAFE_ANIM_TRACKS)
					pcall(function()
						hum:EquipTool(candidate)
					end)
				end

				local equipEnd = math.min(deadline, os.clock() + 0.6)
				while runtime.active and os.clock() < equipEnd do
					local currentChar = player.Character
					if currentChar and candidate.Parent == currentChar then
						if candidate:FindFirstChild("RemoteClick", true) or hasDigToolEquipped(currentChar) then
							return true
						end
					end
					task.wait(0.06)
				end
			end
		end

		task.wait(0.12)
	end

	return false
end

local function scheduleBestShovelEquip(delaySeconds)
	if not runtime.active or _G.SandHubRuntime ~= runtime then return end
	if runtime.pendingEquipScheduled then return end
	runtime.pendingEquipScheduled = true
	task.defer(function()
		task.wait(delaySeconds or 0.08)
		runtime.pendingEquipScheduled = false
		if not runtime.active or _G.SandHubRuntime ~= runtime then return end
		if not (runtime.autoUpgrade or runtime.autoRebirth or runtime.autoDig) then return end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not char or not hum or not backpack then return end

		cleanupExcessAnimationTracks(hum, MAX_SAFE_ANIM_TRACKS)
		local bestShovel = pickBestOwnedDigTool(char, backpack)
		if bestShovel and bestShovel.Parent == backpack then
			pcall(function() hum:EquipTool(bestShovel) end)
			local latestShovel = runtime.latestBoughtItem.Shovel
			if latestShovel and string.lower(bestShovel.Name) == string.lower(latestShovel.name) then
				runtime.equippedLatestForCategory.Shovel = true
			end
			runtime.digCooldownUntil = 0
		end
	end)
end

local function hookBackpackInstantEquip(backpack)
	if not backpack or not backpack:IsA("Backpack") then return end
	trackConn(backpack.ChildAdded:Connect(function(child)
		if not runtime.active or not child:IsA("Tool") then return end
		if runtime.autoUpgrade or runtime.autoRebirth or runtime.autoDig then
			scheduleBestShovelEquip(0.08)
		end
	end))
end

if player:FindFirstChildOfClass("Backpack") then hookBackpackInstantEquip(player:FindFirstChildOfClass("Backpack")) end
trackConn(player.ChildAdded:Connect(function(c)
	if runtime.active and c:IsA("Backpack") then hookBackpackInstantEquip(c) end
end))

trackConn(player.CharacterAdded:Connect(function()
	if not runtime.active then return end
	task.defer(function()
		task.wait(0.15)
		reEquipDigToolAfterRebirth(5.0)
	end)
end))

local BACKPACK_CATALOG = {
	{ name = "Small Bag", price = 150 }, { name = "Medium Bag", price = 375 }, { name = "Large Bag", price = 900 },
	{ name = "XL Bag", price = 3150 }, { name = "XXL Bag", price = 13200 }, { name = "Super Storage", price = 36000 },
	{ name = "Super Storage 2", price = 75000 }, { name = "Sand Safe", price = 150000 }, { name = "Sand Vault", price = 350000 },
	{ name = "Super Storage 3", price = 700000 }, { name = "Small Canister", price = 1500000 }, { name = "Medium Canister", price = 4000000 },
	{ name = "Empty Crate", price = 7500000 }, { name = "Large Canister", price = 8000000 }, { name = "Ice Cream Sandwich", price = 5000000 },
	{ name = "Hiking Pack", price = 10000000 }, { name = "Duffle Bag", price = 12000000 }, { name = "Dual Canister", price = 24000000 },
	{ name = "Giant Canister", price = 48000000 }, { name = "Magical Fanny Pack", price = 100000000 }, { name = "Candy Bucket", price = 200000000 },
	{ name = "Bucket O", price = 250000000 }, { name = "Humongous Canister", price = 250000000 }, { name = "Dinosaur Cage", price = 330000000 },
	{ name = "Giant Magical Fanny Pack", price = 500000000 }, { name = "Brief Case", price = 750000000 }, { name = "Chest", price = 1000000000 },
	{ name = "Candy Bag", price = 1250000000 }, { name = "Golden Chest", price = 1500000000 }, { name = "Egg Preserver", price = 2000000000 },
	{ name = "Giant Safe", price = 2500000000 }, { name = "Popcorn Bucket", price = 5000000000 }, { name = "Present", price = 20000000000 },
	{ name = "Rubix Cube", price = 50000000000 }, { name = "Shield", price = 70000000000 }, { name = "Double Humongous Canister", price = 80000000000 },
	{ name = "Rainbow Rock", price = 100000000000 },
}

local PET_CATALOG = {
	{ name = "Duck", price = 7500 }, { name = "Squid", price = 14000 }, { name = "Hedgehog", price = 27000 },
	{ name = "Snow Fairy", price = 33750 }, { name = "Turtle", price = 34000 }, { name = "Cat", price = 43000 },
	{ name = "Duckling", price = 49000 }, { name = "Ocelot", price = 52500 }, { name = "Red Orb", price = 53750 },
	{ name = "Elephant", price = 61250 }, { name = "Fighter Jet", price = 67187 }, { name = "Parrot", price = 80000 },
	{ name = "Candy", price = 100000 }, { name = "Alpaca", price = 110000 }, { name = "Eyepatch Parrot", price = 125000 },
	{ name = "Elf", price = 125000 }, { name = "Iguana", price = 150000 }, { name = "White Orb", price = 150000 },
	{ name = "Gummy Bear", price = 156250 }, { name = "Penguin", price = 170000 }, { name = "Shark", price = 205000 },
	{ name = "Siamese Cat", price = 256250 }, { name = "Hound", price = 256250 }, { name = "Crab", price = 256250 },
	{ name = "Seagull", price = 260000 }, { name = "Crocodile", price = 300000 }, { name = "Octopus", price = 320312 },
	{ name = "Eagle", price = 375000 }, { name = "Robot Dog", price = 450000 }, { name = "Sloth", price = 500000 },
	{ name = "Robot", price = 1500000 }, { name = "Panda", price = 2500000 }, { name = "Rocket Cat", price = 3125000 },
	{ name = "Robot Horse", price = 3125000 }, { name = "Red Panda", price = 7500000 }, { name = "RC Tank", price = 12500000 },
	{ name = "Doge", price = 17500000 }, { name = "Polar Bear", price = 35000000 }, { name = "Walrus", price = 43750000 },
	{ name = "Dragon", price = 50000000 }, { name = "Seahorse", price = 62500000 }, { name = "Pony", price = 65000000 },
	{ name = "Robot Bunny", price = 72500000 }, { name = "Phoenix", price = 87500000 }, { name = "Fairy", price = 90625000 },
	{ name = "Donuts", price = 100000000 }, { name = "Unicorn", price = 125000000 }, { name = "Black Orb", price = 125000000 },
	{ name = "Dinosaur", price = 150000000 }, { name = "Pegasus", price = 200000000 }, { name = "Magical Frog", price = 500000000 },
	{ name = "Snowman", price = 625000000 }, { name = "Monkey", price = 1000000000 }, { name = "Car", price = 1500000000 },
	{ name = "Butterfly", price = 2500000000 }, { name = "Pufferfish", price = 5000000000 }, { name = "Pinata", price = 10000000000 },
	{ name = "Ship", price = 15000000000 }, { name = "Santa", price = 18000000000 }, { name = "Booga", price = 20000000000 },
	{ name = "Jellyfish", price = 30000000000 }, { name = "Swamp Monster", price = 35000000000 }, { name = "Magical Umbrella", price = 40000000000 },
	{ name = "Snow Fox", price = 60000000000 }, { name = "Gurt", price = 80000000000 }, { name = "Blue Doge", price = 100000000000 },
	{ name = "Blimp", price = 250000000000 }, { name = "Moon", price = 337500000000 }, { name = "Satellites", price = 500000000000 },
	{ name = "Pink Jellyfish", price = 550000000000 }, { name = "K-9", price = 650000000000 },
}

local function extractPriceFromInstance(inst)
	if not inst then return nil end
	for _, attr in ipairs({ "Price", "Cost", "Coins", "Value" }) do
		local p = parseNumber(inst:GetAttribute(attr))
		if p ~= nil and p > 0 then return p end
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("NumberValue") or d:IsA("IntValue") then
			local ln = string.lower(d.Name)
			if (ln == "price" or ln == "cost" or ln == "coins" or ln == "value") and tonumber(d.Value) and tonumber(d.Value) > 0 then
				return tonumber(d.Value)
			end
		elseif d:IsA("TextLabel") or d:IsA("TextButton") then
			local ln = string.lower(d.Name)
			if string.find(ln, "price", 1, true) or string.find(ln, "cost", 1, true) or string.find(ln, "coin", 1, true) then
				local p = parseNumber(d.Text)
				if p ~= nil and p > 0 then return p end
			end
		end
	end
	return nil
end

local function buildUpgradeCandidates()
	local list, seenPets = {}, {}
	local function addItem(cat, name, price)
		if type(name) ~= "string" or name == "" or type(price) ~= "number" or price <= 0 then return end
		local low = string.lower(name)
		if SKIP_UPGRADE_ITEMS[low] then return end
		if cat == "Pet" then
			if seenPets[low] then return end
			seenPets[low] = true
		end
		table.insert(list, { category = cat, name = name, price = price })
	end
	for _, item in ipairs(TOOL_CATALOG) do addItem("Shovel", item.name, item.price) end
	for _, item in ipairs(BACKPACK_CATALOG) do addItem("Backpack", item.name, item.price) end
	for _, item in ipairs(PET_CATALOG) do addItem("Pet", item.name, item.price) end
	local petsFolder = ReplicatedStorage:FindFirstChild("Pets")
	if petsFolder then
		for _, child in ipairs(petsFolder:GetChildren()) do addItem("Pet", child.Name, extractPriceFromInstance(child)) end
	end
	local petCatUi = getGuiRoot({ "SelectUpgradeCategory", "Pet" })
	if petCatUi then
		for _, desc in ipairs(petCatUi:GetDescendants()) do
			if desc:IsA("GuiObject") then
				local price = extractPriceFromInstance(desc)
				if price then addItem("Pet", desc:GetAttribute("PetName") or desc:GetAttribute("ItemName") or desc.Name, price) end
			end
		end
	end
	table.sort(list, function(a, b) return a.price > b.price end)
	return list
end

local ALL_UPGRADE_CANDIDATES = buildUpgradeCandidates()

local function hasToolInInventory(itemName)
	local tl = string.lower(itemName)
	for _, container in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, c in ipairs(container:GetChildren()) do
				if c:IsA("Tool") and string.lower(c.Name) == tl then return true end
			end
		end
	end
	return false
end

local function queryRemoteOwnership(itemName)
	if not checkIfOwnedRemote or not checkIfOwnedRemote:IsA("RemoteFunction") then return nil end
	local key = string.lower(itemName)
	local now = os.clock()
	local cached = runtime.ownershipQueryCache[key]
	if cached and now - cached.time < 8.0 then
		return cached.value
	end

	local ok, res = pcall(function() return checkIfOwnedRemote:InvokeServer(itemName) end)
	if ok and type(res) == "boolean" then
		runtime.ownershipQueryCache[key] = { value = res, time = now }
		return res
	end
	return nil
end

local function ensureLatestBoughtEquippedOnce(category)
	local latest = runtime.latestBoughtItem[category]
	if not latest or type(latest.name) ~= "string" then return false end
	if category == "Shovel" then
		local char = player.Character
		if char and char:FindFirstChild(latest.name) then
			runtime.equippedLatestForCategory.Shovel = true
			return true
		end
		if runtime.equippedLatestForCategory.Shovel then return true end
		if char and char:FindFirstChildOfClass("Tool") then
			runtime.equippedLatestForCategory.Shovel = true
			return true
		end
		equipSlotOne(latest.name)
		if char and char:FindFirstChild(latest.name) then
			runtime.equippedLatestForCategory.Shovel = true
			return true
		end
		return false
	end
	runtime.equippedLatestForCategory[category] = true
	return true
end

local function markPurchasedItem(entry, isNewPurchase)
	local cat = entry.category
	local currentLatest = runtime.latestBoughtItem[cat]
	if not currentLatest or entry.price > (currentLatest.price or 0) then
		runtime.latestBoughtItem[cat] = { name = entry.name, price = entry.price, category = cat }
		runtime.equippedLatestForCategory[cat] = false
	elseif isNewPurchase and string.lower(entry.name) == string.lower(currentLatest.name) then
		runtime.equippedLatestForCategory[cat] = false
	end
	ensureLatestBoughtEquippedOnce(cat)

	local maxPrice = math.max(runtime.highestBoughtPrice[cat] or 0, entry.price)
	runtime.highestBoughtPrice[cat] = maxPrice
	for _, e in ipairs(ALL_UPGRADE_CANDIDATES) do
		if e.category == cat and e.price <= maxPrice then
			runtime.skippedCache[string.lower(e.name)] = true
		end
	end
end

local function isItemOwnedOrSkipped(entry)
	local key = string.lower(entry.name)
	if SKIP_UPGRADE_ITEMS[key] or runtime.ownedCache[key] or runtime.skippedCache[key] then return true end
	local lifeMax = runtime.highestBoughtPrice[entry.category]
	if lifeMax ~= nil and entry.price <= lifeMax then
		runtime.skippedCache[key] = true
		return true
	end
	if (entry.category == "Shovel" and hasToolInInventory(entry.name)) or queryRemoteOwnership(entry.name) == true then
		runtime.ownedCache[key] = true
		markPurchasedItem(entry, false)
		return true
	end
	return false
end

local function tryUpgradeSmart()
	if not checkoutRemote then return false, "Checkout remote missing" end
	if not (runtime.upgradeCategories.Shovel or runtime.upgradeCategories.Backpack or runtime.upgradeCategories.Pet) then
		return false, "Select Shovel, Backpack, or Pets"
	end
	resetUpgradeProgressIfRebirthed()
	for _, cat in ipairs({ "Shovel", "Backpack", "Pet" }) do
		if runtime.upgradeCategories[cat] then ensureLatestBoughtEquippedOnce(cat) end
	end
	local coins = getPlayerCoins()
	if coins == nil then return false, "Cannot read coins" end

	local chosen
	for _, entry in ipairs(ALL_UPGRADE_CANDIDATES) do
		if not runtime.active or not runtime.autoUpgrade then return false, "Stopped" end
		if runtime.upgradeCategories[entry.category] and entry.price <= coins and not isItemOwnedOrSkipped(entry) then
			chosen = entry
			break
		end
	end
	if not chosen then
		local latestShovel = runtime.upgradeCategories.Shovel and runtime.latestBoughtItem.Shovel
		return false, (latestShovel and ("Latest " .. latestShovel.name .. " ") or "No affordable upgrade ") .. "(" .. tostring(math.floor(coins)) .. ")"
	end

	setStatus("Upgrading (" .. chosen.category .. "): " .. chosen.name)
	local ok = pcall(function()
		if checkoutRemote:IsA("RemoteEvent") then checkoutRemote:FireServer(chosen.name)
		elseif checkoutRemote:IsA("RemoteFunction") then checkoutRemote:InvokeServer(chosen.name) end
	end)
	if ok then
		task.wait(0.25)
		local coinsAfter = getPlayerCoins()
		runtime.ownershipQueryCache[string.lower(chosen.name)] = nil
		if queryRemoteOwnership(chosen.name) == true or (coinsAfter ~= nil and coinsAfter < coins) or (chosen.category == "Shovel" and hasToolInInventory(chosen.name)) then
			runtime.ownedCache[string.lower(chosen.name)] = true
			markPurchasedItem(chosen, true)
			if chosen.category == "Shovel" then
				ensureLatestBoughtEquippedOnce("Shovel")
				runtime.digCooldownUntil = 0
			end
			return true, "Upgraded: " .. chosen.name
		end
	end
	return false, "Upgrade not confirmed"
end

local function tryRebirth(coins)
	if not rebirthRemote then return false, "Rebirth remote missing" end
	local needed = getRebirthCost()
	if needed == nil then return false, "Cannot read Rebirth cost" end
	if coins < needed then return false, "Need " .. tostring(needed) .. " coins" end
	setStatus("Rebirthing...")
	local ok, err = pcall(function()
		if rebirthRemote:IsA("RemoteEvent") then rebirthRemote:FireServer()
		elseif rebirthRemote:IsA("RemoteFunction") then rebirthRemote:InvokeServer() end
	end)
	if ok then
		task.wait(0.15)
		local coinsAfter, nextCost = getPlayerCoins(), getRebirthCost()
		if (coinsAfter ~= nil and coinsAfter < coins) or (nextCost ~= nil and nextCost ~= needed) or (coinsAfter == nil and nextCost == nil) then
			resetUpgradeProgress()
			if nextCost ~= nil then runtime.lastKnownRebirthCost = nextCost end
			local equipped = reEquipDigToolAfterRebirth(5.0)
			runtime.digToolEquipRetryUntil = equipped and 0 or (os.clock() + 0.5)
			runtime.digCooldownUntil = 0
			return true, "Rebirthed (items reset)"
		end
		return false, "Rebirth not confirmed"
	end
	return false, "Rebirth failed: " .. tostring(err)
end

local function runLockedPhase(phaseName, actionFn, onDone)
	runtime.busy = true
	runtime.phase = phaseName
	local ok, msg = actionFn()
	setStatus(msg)
	onDone(ok)
	runtime.phase = "idle"
	runtime.busy = false
end

-- Timer watcher: pause 5 seconds before 0:00, wait 10 seconds after 0:00, then walk above nearest SandBlock
task.spawn(function()
	local r = getRootPart()
	if r then runtime.savedDigCFrame, runtime.savedDigPosition = r.CFrame, r.Position end
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		pcall(runBackgroundTimerReturn)
		task.wait(0.2)
	end
end)

-- 1. Dedicated priority loop: Auto Dig
task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		if runtime.autoDig and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" then
			local now = os.clock()
			if now >= runtime.digCooldownUntil and getRootPart() then
				if not hasDigToolEquipped(player.Character) and reEquipDigToolAfterRebirth and now >= runtime.digToolEquipRetryUntil then
					runtime.digToolEquipRetryUntil = now + 0.75
					reEquipDigToolAfterRebirth(2.0)
				end
				local dug, digErr = performAutoDig()
				if dug then
					if runtime.phase ~= "sell" and runtime.phase ~= "rebirth" and runtime.phase ~= "timer_return" and not runtime.autoBuyCrate then
						setStatus("Digging under you")
					end
					runtime.digCooldownUntil = now + 0.25
				else
					if runtime.phase ~= "sell" and runtime.phase ~= "rebirth" and runtime.phase ~= "timer_return" and not runtime.autoBuyCrate then
						setStatus("Dig: " .. tostring(digErr))
					end
					runtime.digCooldownUntil = now + 0.5
				end
			end
			task.wait(0.1)
		else
			task.wait(0.15)
		end
	end
end)

-- 2. Secondary loop: Auto Rebirth -> Auto Sell -> Auto Upgrade -> Auto Buy Crate -> Auto Open Crate
task.spawn(function()
	resetUpgradeProgressIfRebirthed()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			if not getRootPart() then setStatus("Waiting for character..."); return end
			resetUpgradeProgressIfRebirthed()

			if runtime.autoRebirth and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" and now >= runtime.rebirthCooldownUntil then
				local coins, needed = getPlayerCoins(), getRebirthCost()
				if coins ~= nil and needed ~= nil and coins >= needed then
					runLockedPhase("rebirth", function() return tryRebirth(coins) end, function(rb) runtime.rebirthCooldownUntil = rb and 0 or (os.clock() + 0.15) end)
					return
				elseif coins == nil then
					setStatus("Cannot read coins")
					runtime.rebirthCooldownUntil = os.clock() + 1.0
				end
			end

			if runtime.autoSell and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" and now >= runtime.sellCooldownUntil and isBackpackFull() then
				runLockedPhase("sell", performAutoSell, function() runtime.sellCooldownUntil = os.clock() + 0.4 end)
				return
			end

			if runtime.autoUpgrade and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" and now >= runtime.upgradeCooldownUntil then
				runLockedPhase("upgrade", tryUpgradeSmart, function(up) runtime.upgradeCooldownUntil = os.clock() + (up and 0.2 or 0.5) end)
			end

			if runtime.autoBuyCrate and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" and now >= runtime.buyCrateCooldownUntil then
				runLockedPhase("buy_crate", performAutoBuyCrate, function(b) runtime.buyCrateCooldownUntil = os.clock() + (b and 0.35 or 1.0) end)
			elseif runtime.autoBuyCrate and not runtime.busy and not runtime.timerPauseActive and runtime.lastBuyCrateStatus and runtime.phase == "idle" then
				setStatus(runtime.lastBuyCrateStatus)
			end

			if runtime.autoOpenCrate and not runtime.busy and not runtime.timerPauseActive and runtime.phase ~= "timer_return" and now >= runtime.openCrateCooldownUntil then
				runLockedPhase("open_crate", performAutoOpenCrate, function(o) runtime.openCrateCooldownUntil = os.clock() + (o and 0.35 or 1.0) end)
			end

			if runtime.phase ~= "timer_return" and not runtime.busy then
				if not anyToggleEnabled() then setStatus("Idle")
				elseif not runtime.autoDig and runtime.autoSell and not isBackpackFull() and not runtime.autoBuyCrate then setStatus("Auto Sell: Ready") end
			end
		end)

		if not okTick then
			runtime.busy, runtime.phase = false, "idle"
			setStatus("Error: " .. tostring(tickErr))
		end
		task.wait(0.1)
	end
	cleanupConns()
end)
