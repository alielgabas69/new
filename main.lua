local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")

local player = Players.LocalPlayer
if not player then
	repeat
		task.wait(0.1)
		player = Players.LocalPlayer
	until player
end

local playerGui = player:WaitForChild("PlayerGui")

local function clearDict(t)
	if type(t) ~= "table" then return end
	for k in pairs(t) do
		t[k] = nil
	end
end

local function resolveUiParent()
	local hui
	pcall(function()
		if typeof(gethui) == "function" then
			local result = gethui()
			if typeof(result) == "Instance" then
				hui = result
			end
		end
	end)

	if hui then
		return hui
	end

	local ok = pcall(function()
		return CoreGui.Name
	end)

	return ok and CoreGui or playerGui
end

local uiParent = resolveUiParent()

-- Stop any previous SandHub instance cleanly
if _G.SandHubRuntime then
	_G.SandHubRuntime.active = false
	_G.SandHubRuntime.autoSell = false
	_G.SandHubRuntime.autoUpgrade = false
	_G.SandHubRuntime.autoDig = false
	_G.SandHubRuntime.autoRebirth = false
	_G.SandHubRuntime.autoBuyCrate = false
	_G.SandHubRuntime.autoOpenCrate = false
	if type(_G.SandHubRuntime.connections) == "table" then
		for _, conn in ipairs(_G.SandHubRuntime.connections) do
			pcall(function() conn:Disconnect() end)
		end
	end
end

for _, container in ipairs({uiParent, playerGui, CoreGui}) do
	pcall(function()
		for _, child in ipairs(container:GetChildren()) do
			if string.find(child.Name, "SandHubUI_", 1, true) then
				child:Destroy()
			end
		end
	end)
end

local sessionTag = tostring(math.floor(os.clock() * 1000)) .. "_" .. tostring(math.random(1000, 9999))

local DEFAULT_CRATE_COST_RUBIES = 1500
local TARGET_CRATE_NAME = "Tier6Hat"
local TIMER_WALK_DELAY_SECONDS = 20

local runtime = {
	phase = "initializing",
	active = true,
	tag = sessionTag,
	autoSell = false,
	autoUpgrade = false,
	upgradeCategories = {
		Shovel = true,
		Backpack = true,
		Pet = true,
	},
	autoDig = false,
	autoRebirth = false,
	autoBuyCrate = false,
	autoOpenCrate = false,
	lastBuyCrateStatus = nil,
	capturedBuyArgs = nil,
	capturedOpenArgs = nil,
	backpackFullSignal = false,
	busy = false,
	sellCooldownUntil = 0,
	upgradeCooldownUntil = 0,
	digCooldownUntil = 0,
	rebirthCooldownUntil = 0,
	buyCrateCooldownUntil = 0,
	openCrateCooldownUntil = 0,
	timerReturnCooldownUntil = 0,
	timerTriggeredThisCycle = false,
	lastTimerSeconds = nil,
	savedDigPosition = nil,
	savedDigCFrame = nil,
	lastKnownRebirthCost = nil,
	ownedCache = {},
	skippedCache = {},
	highestBoughtPrice = {},
	latestBoughtItem = {
		Shovel = nil,
		Backpack = nil,
		Pet = nil,
	},
	equippedLatestForCategory = {
		Shovel = false,
		Backpack = false,
		Pet = false,
	},
	connections = {},
}

_G.SandHubRuntime = runtime

local function resetUpgradeProgress()
	clearDict(runtime.ownedCache)
	clearDict(runtime.skippedCache)
	clearDict(runtime.highestBoughtPrice)
	runtime.latestBoughtItem.Shovel = nil
	runtime.latestBoughtItem.Backpack = nil
	runtime.latestBoughtItem.Pet = nil
	runtime.equippedLatestForCategory.Shovel = false
	runtime.equippedLatestForCategory.Backpack = false
	runtime.equippedLatestForCategory.Pet = false
end

local function trackConnection(conn)
	if conn then
		table.insert(runtime.connections, conn)
	end
	return conn
end

local function cleanupConnections()
	for _, conn in ipairs(runtime.connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	clearDict(runtime.connections)
end

-- Remotes & Crate Instances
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

local function markBackpackFullFromEvent()
	if not runtime.active then return end
	runtime.backpackFullSignal = true
	if runtime.autoSell then
		runtime.sellCooldownUntil = 0
	end
end

if backpackFullRemote and backpackFullRemote:IsA("RemoteEvent") then
	trackConnection(backpackFullRemote.OnClientEvent:Connect(function()
		markBackpackFullFromEvent()
	end))
end

-- Capture exact SendOpenCrate arguments if manually triggered (without touching BuyCrate)
pcall(function()
	if typeof(hookmetamethod) == "function" and typeof(getnamecallmethod) == "function" then
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			if runtime.active and getnamecallmethod() == "FireServer" then
				if sendOpenCrateRemote and rawequal(self, sendOpenCrateRemote) then
					runtime.capturedOpenArgs = table.pack(...)
				end
			end
			return oldNamecall(self, ...)
		end)
	end
end)

-- Helpers
local function parseNumber(raw)
	if type(raw) == "number" then
		return raw
	end
	if type(raw) ~= "string" then
		return nil
	end
	local lower = string.lower(raw):gsub(",", "")
	local amount, suffix = lower:match("([%d]+%.?[%d]*)%s*([kmbt])")
	if not amount then
		amount = lower:match("([%d]+%.?[%d]*)")
		suffix = nil
	end
	local number = amount and tonumber(amount)
	if not number then
		return nil
	end
	local multipliers = {k = 1e3, m = 1e6, b = 1e9, t = 1e12}
	return number * (multipliers[suffix] or 1)
end

local function readNumericNode(node)
	if not node then return nil end
	if node:IsA("TextLabel") or node:IsA("TextButton") then
		local value = parseNumber(node.Text)
		if value ~= nil then return value end
	end
	for _, descendant in ipairs(node:GetDescendants()) do
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			local value = parseNumber(descendant.Text)
			if value ~= nil then return value end
		end
	end
	return nil
end

local function getGuiRoot(subPathList)
	local roots = {
		playerGui:FindFirstChild("Gui"),
		StarterGui:FindFirstChild("Gui"),
	}
	for _, rootGui in ipairs(roots) do
		local cur = rootGui
		for _, segment in ipairs(subPathList) do
			cur = cur and cur:FindFirstChild(segment)
		end
		if cur then
			return cur
		end
	end
	return nil
end

local function activateGuiControl(node)
	if not node then return false end
	local activated = false

	local function triggerButton(btn)
		pcall(function() btn:Activate() end)
		if typeof(firesignal) == "function" then
			pcall(function() firesignal(btn.MouseButton1Click) end)
			pcall(function() firesignal(btn.MouseButton1Down) end)
			pcall(function() firesignal(btn.Activated) end)
		end
		activated = true
	end

	if node:IsA("GuiButton") then
		triggerButton(node)
	end
	for _, desc in ipairs(node:GetDescendants()) do
		if desc:IsA("GuiButton") then
			triggerButton(desc)
		end
	end
	return activated
end

-- UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI_" .. sessionTag
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.Parent = uiParent

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromOffset(265, 392)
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
titleBar.Text = "SAND AUTO HUB v6.19"
titleBar.TextColor3 = Color3.new(1, 1, 1)
titleBar.Font = Enum.Font.GothamBold
titleBar.TextSize = 13
titleBar.TextXAlignment = Enum.TextXAlignment.Left
titleBar.Active = true
titleBar.ZIndex = 3
titleBar.Parent = mainFrame

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -54, 0, 5)
minBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.new(1, 1, 1)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.Active = true
minBtn.ZIndex = 6
minBtn.Parent = mainFrame
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -28, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(170, 50, 55)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Active = true
closeBtn.ZIndex = 6
closeBtn.Parent = mainFrame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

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

local function setStatus(value)
	if statusLabel and statusLabel.Parent and runtime.active and _G.SandHubRuntime == runtime then
		statusLabel.Text = "Status: " .. tostring(value)
	end
end

local function anyToggleEnabled()
	return runtime.autoSell
		or runtime.autoUpgrade
		or runtime.autoDig
		or runtime.autoRebirth
		or runtime.autoBuyCrate
		or runtime.autoOpenCrate
end

local function createToggle(labelText, yPos, stateKey)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 34)
	btn.Position = UDim2.fromOffset(10, yPos)
	btn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
	btn.Text = labelText .. ": OFF"
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.Active = true
	btn.ZIndex = 6
	btn.Parent = bodyFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local lastPress = 0

	trackConnection(btn.Activated:Connect(function()
		local now = os.clock()
		if now - lastPress < 0.15 then
			return
		end
		lastPress = now

		runtime[stateKey] = not runtime[stateKey]
		if stateKey == "autoSell" then
			runtime.sellCooldownUntil = 0
		elseif stateKey == "autoUpgrade" then
			runtime.upgradeCooldownUntil = 0
		elseif stateKey == "autoDig" then
			runtime.digCooldownUntil = 0
		elseif stateKey == "autoRebirth" then
			runtime.rebirthCooldownUntil = 0
		elseif stateKey == "autoBuyCrate" then
			runtime.buyCrateCooldownUntil = 0
			runtime.lastBuyCrateStatus = nil
		elseif stateKey == "autoOpenCrate" then
			runtime.openCrateCooldownUntil = 0
		end

		local enabled = runtime[stateKey]
		btn.Text = labelText .. (enabled and ": ON" or ": OFF")
		btn.BackgroundColor3 = enabled
			and Color3.fromRGB(35, 130, 80)
			or Color3.fromRGB(36, 42, 56)

		setStatus(anyToggleEnabled() and "Active" or "Idle")
	end))
end

local function createUpgradeSubToggle(labelText, categoryKey, yPos)
	local btn = Instance.new("TextButton")
	if categoryKey == "Backpack" then
		btn.Position = UDim2.new(0.5, 3, 0, yPos)
		btn.Size = UDim2.new(0.5, -13, 0, 26)
	elseif categoryKey == "Shovel" then
		btn.Position = UDim2.new(0, 10, 0, yPos)
		btn.Size = UDim2.new(0.5, -13, 0, 26)
	else
		btn.Position = UDim2.new(0, 10, 0, yPos)
		btn.Size = UDim2.new(1, -20, 0, 26)
	end

	local initialOn = runtime.upgradeCategories[categoryKey] == true
	btn.BackgroundColor3 = initialOn and Color3.fromRGB(45, 95, 145) or Color3.fromRGB(34, 39, 50)
	btn.Text = labelText .. (initialOn and ": ON" or ": OFF")
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Active = true
	btn.ZIndex = 6
	btn.Parent = bodyFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	local lastPress = 0
	trackConnection(btn.Activated:Connect(function()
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

createToggle("Auto Sell", 28, "autoSell")
createToggle("Auto Upgrade", 68, "autoUpgrade")
createUpgradeSubToggle("Shovel", "Shovel", 106)
createUpgradeSubToggle("Backpack", "Backpack", 106)
createUpgradeSubToggle("Pets", "Pet", 136)
createToggle("Auto Dig", 170, "autoDig")
createToggle("Auto Rebirth", 210, "autoRebirth")
createToggle("Auto Buy Crate", 250, "autoBuyCrate")
createToggle("Auto Open Crate", 290, "autoOpenCrate")

local isMinimized = false

trackConnection(minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	bodyFrame.Visible = not isMinimized
	mainFrame.Size = isMinimized
		and UDim2.fromOffset(265, 34)
		or UDim2.fromOffset(265, 392)
	minBtn.Text = isMinimized and "+" or "-"
end))

trackConnection(closeBtn.MouseButton1Click:Connect(function()
	runtime.active = false
	runtime.autoSell = false
	runtime.autoUpgrade = false
	runtime.autoDig = false
	runtime.autoRebirth = false
	runtime.autoBuyCrate = false
	runtime.autoOpenCrate = false
	cleanupConnections()

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root then root.Anchored = false end
	if hum then hum.PlatformStand = false end

	screenGui:Destroy()
end))

-- Dragging
do
	local dragging = false
	local dragStart
	local frameStart

	trackConnection(titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			frameStart = mainFrame.Position
		end
	end))

	trackConnection(UserInputService.InputChanged:Connect(function(input)
		if dragging and (
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		) then
			local delta = input.Position - dragStart
			mainFrame.Position = UDim2.new(
				frameStart.X.Scale,
				frameStart.X.Offset + delta.X,
				frameStart.Y.Scale,
				frameStart.Y.Offset + delta.Y
			)
		end
	end))

	trackConnection(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
end

-- Character & Currency Helpers
local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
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
	if val ~= nil then
		return val
	end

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

-- Tier6Hat crate strictly costs 1500 Rubies
local function getCrateRubyPrice()
	return DEFAULT_CRATE_COST_RUBIES
end

local function getTier6HatAmount()
	local amountNode = getGuiRoot({ "Crates", "HatCratesFrame", "Scroll", TARGET_CRATE_NAME, "Amount" })
	if not amountNode then return nil end
	local val = readNumericNode(amountNode)
	if val ~= nil then
		return math.max(0, math.floor(val))
	end
	return nil
end

local function getPlayerCoins()
	local candidates = {
		getGuiRoot({ "UpgradeShop", "Coins" }),
		getGuiRoot({ "Buttons", "Coins" }),
	}

	for _, node in ipairs(candidates) do
		local val = readNumericNode(node)
		if val ~= nil then
			return val
		end
	end

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			local name = string.lower(stat.Name)
			if stat:IsA("ValueBase") and (
				string.find(name, "coin", 1, true)
				or string.find(name, "cash", 1, true)
				or string.find(name, "money", 1, true)
			) then
				local value = tonumber(stat.Value)
				if value ~= nil then return value end
			end
		end
	end

	return nil
end

local function getRebirthCost()
	local candidates = {
		getGuiRoot({ "Rebirth", "Needed", "Coins" }),
		getGuiRoot({ "Rebirth", "Needed" }),
	}

	for _, node in ipairs(candidates) do
		local val = readNumericNode(node)
		if val ~= nil and val > 0 then
			return val
		end
	end

	return nil
end

local function checkIfRebirthOccurred()
	local cost = getRebirthCost()
	if cost ~= nil then
		if runtime.lastKnownRebirthCost ~= nil and cost > runtime.lastKnownRebirthCost then
			resetUpgradeProgress()
		end
		runtime.lastKnownRebirthCost = cost
	end
end

local function isBackpackPopupVisible()
	local fullGui = getGuiRoot({ "Popups", "BackpackFull" })
	return fullGui ~= nil and fullGui:IsA("GuiObject") and fullGui.Visible
end

local function isBackpackFull()
	return runtime.backpackFullSignal == true or isBackpackPopupVisible()
end

-- Fixed Auto Buy Crate: requires 1500 Rubies and fires BuyCrate with (ReplicatedStorage.Crates.Tier6Hat, player.Name, 1)
local function resolveBuyCrateRemote()
	if buyCrateRemote and buyCrateRemote.Parent then
		return buyCrateRemote
	end
	local ev = ReplicatedStorage:FindFirstChild("Events")
	buyCrateRemote = ev and ev:FindFirstChild("BuyCrate")
	return buyCrateRemote
end

local function resolveTier6HatCrate()
	if tier6HatCrateInst and tier6HatCrateInst.Parent then
		return tier6HatCrateInst
	end
	local cf = ReplicatedStorage:FindFirstChild("Crates")
	tier6HatCrateInst = cf and cf:FindFirstChild(TARGET_CRATE_NAME)
	return tier6HatCrateInst
end

local function performAutoBuyCrate()
	local remote = resolveBuyCrateRemote()
	if not remote then
		runtime.lastBuyCrateStatus = "BuyCrate remote not found"
		return false, runtime.lastBuyCrateStatus
	end

	local requiredRubies = getCrateRubyPrice() -- 1500
	local rubies = getPlayerRubies()
	if rubies ~= nil and rubies < requiredRubies then
		runtime.lastBuyCrateStatus = "Need " .. tostring(math.floor(requiredRubies)) .. " Rubies (" .. tostring(math.floor(rubies)) .. ")"
		return false, runtime.lastBuyCrateStatus
	end

	local crateInst = resolveTier6HatCrate() or TARGET_CRATE_NAME
	local amountBefore = getTier6HatAmount()
	runtime.lastBuyCrateStatus = "Buying Tier6Hat (1500 Rubies)..."
	setStatus(runtime.lastBuyCrateStatus)

	local ok, callErr = pcall(function()
		if remote:IsA("RemoteEvent") then
			remote:FireServer(crateInst, player.Name, 1)
		elseif remote:IsA("RemoteFunction") then
			remote:InvokeServer(crateInst, player.Name, 1)
		end
	end)

	if not ok then
		runtime.lastBuyCrateStatus = "BuyCrate error: " .. tostring(callErr)
		return false, runtime.lastBuyCrateStatus
	end

	local waitDeadline = os.clock() + 0.6
	while runtime.active and os.clock() < waitDeadline do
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

-- Separate Auto Open Crate logic (kept intact from working flow)
local function fireCrateRemote(remote, packedArgs)
	if not remote then return false, "Remote missing" end
	return pcall(function()
		if packedArgs and packedArgs.n and packedArgs.n > 0 then
			local args = { table.unpack(packedArgs, 1, packedArgs.n) }
			if remote:IsA("RemoteEvent") then
				remote:FireServer(table.unpack(args))
			elseif remote:IsA("RemoteFunction") then
				remote:InvokeServer(table.unpack(args))
			end
		else
			if remote:IsA("RemoteEvent") then
				remote:FireServer(TARGET_CRATE_NAME)
			elseif remote:IsA("RemoteFunction") then
				remote:InvokeServer(TARGET_CRATE_NAME)
			end
		end
	end)
end

local function confirmChooseOpenIfVisible()
	local chooseYes = getGuiRoot({ "Inventory", "ChooseOpen", "Yes" })
	if chooseYes then
		activateGuiControl(chooseYes)
		return true
	end
	return false
end

local function isSpinnerActive()
	local spinner = getGuiRoot({ "Inventory", "CrateSpinner", "Spinner" })
	if not spinner then return false end
	if spinner:IsA("GuiObject") and spinner.Visible then
		return true
	end
	local parentFrame = spinner.Parent
	if parentFrame and parentFrame:IsA("GuiObject") and parentFrame.Visible then
		return true
	end
	return false
end

local function waitForSpinnerToFinish(timeoutSec)
	local deadline = os.clock() + (timeoutSec or 6.0)
	local sawSpin = false
	while runtime.active and os.clock() < deadline do
		confirmChooseOpenIfVisible()
		if isSpinnerActive() then
			sawSpin = true
			setStatus("Spinning crate...")
		elseif sawSpin then
			task.wait(0.2)
			return true
		end
		task.wait(0.12)
	end
	return sawSpin
end

local function performAutoOpenCrate()
	local ownedCrates = getTier6HatAmount()
	if ownedCrates ~= nil and ownedCrates <= 0 then
		return false, "No Tier6Hat crates to open"
	end

	setStatus("Opening crate...")
	local opened = confirmChooseOpenIfVisible()
	if sendOpenCrateRemote then
		local ok, err = fireCrateRemote(sendOpenCrateRemote, runtime.capturedOpenArgs)
		if not ok and not opened then
			return false, "SendOpenCrate failed: " .. tostring(err)
		end
		opened = true
	end

	if opened then
		task.wait(0.12)
		confirmChooseOpenIfVisible()
		waitForSpinnerToFinish(5.0)
		return true, "Opened crate"
	end

	return false, "Open crate failed"
end

-- Stabilized teleport above target (used for Auto Sell only)
local function moveToCFrameSafe(cf, yLift)
	local char = player.Character
	local root = getRootPart()
	if not char or not root or not cf then return false end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = false
		hum.Sit = false
	end

	local _, yRot = cf:ToEulerAnglesYXZ()
	local targetPos = cf.Position + Vector3.new(0, yLift or 3.5, 0)
	local targetCf = CFrame.new(targetPos) * CFrame.Angles(0, yRot, 0)

	root.Anchored = true
	zeroCharacterVelocities(char, root)
	root.CFrame = targetCf
	task.wait(0.2)

	zeroCharacterVelocities(char, root)
	root.Anchored = false
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	task.wait(0.08)
	zeroCharacterVelocities(char, root)
	return true
end

-- Walk directly to nearest block in workspace.SandBlocks from current location
local function walkToSandBlock(aboveSandCf)
	local char = player.Character
	local root = getRootPart()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum or not aboveSandCf then
		return false
	end

	hum.PlatformStand = false
	hum.Sit = false
	root.Anchored = false

	local standGoal = Vector3.new(aboveSandCf.Position.X, aboveSandCf.Position.Y + 2.0, aboveSandCf.Position.Z)
	local horizDist = (Vector3.new(standGoal.X, 0, standGoal.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
	if horizDist <= 4.0 then
		return true
	end

	setStatus("Walking to nearest SandBlock...")

	local path = PathfindingService:CreatePath({
		AgentRadius = 1.8,
		AgentHeight = 4.5,
		AgentCanJump = true,
	})
	local pathOk = pcall(function()
		path:ComputeAsync(root.Position, standGoal)
	end)

	if pathOk and path.Status == Enum.PathStatus.Success then
		local waypoints = path:GetWaypoints()
		for i = 2, #waypoints do
			if not runtime.active then break end
			local curRoot = getRootPart()
			local curHum = char:FindFirstChildOfClass("Humanoid")
			if not curRoot or not curHum then break end

			local wp = waypoints[i]
			if wp.Action == Enum.PathWaypointAction.Jump then
				curHum.Jump = true
			end

			curHum:MoveTo(wp.Position)
			local wpDeadline = os.clock() + 2.5
			while runtime.active and os.clock() < wpDeadline do
				local rNow = getRootPart()
				if not rNow then break end
				local dWp = (Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(rNow.Position.X, 0, rNow.Position.Z)).Magnitude
				if dWp <= 3.5 then
					break
				end
				task.wait(0.08)
			end
		end
	end

	local walkDeadline = os.clock() + 12.0
	while runtime.active and os.clock() < walkDeadline do
		local curRoot = getRootPart()
		local curHum = char:FindFirstChildOfClass("Humanoid")
		if not curRoot or not curHum then break end

		local remaining = (Vector3.new(standGoal.X, 0, standGoal.Z) - Vector3.new(curRoot.Position.X, 0, curRoot.Position.Z)).Magnitude
		if remaining <= 4.0 then
			return true
		end

		curHum:MoveTo(standGoal)
		task.wait(0.12)
	end

	local finalRoot = getRootPart()
	if finalRoot and (Vector3.new(standGoal.X, 0, standGoal.Z) - Vector3.new(finalRoot.Position.X, 0, finalRoot.Position.Z)).Magnitude <= 6.0 then
		return true
	end

	return false
end

local function getTargetCFrame(inst)
	if not inst then return nil end
	if inst:IsA("BasePart") then
		return inst.CFrame + Vector3.new(0, inst.Size.Y * 0.5, 0)
	elseif inst:IsA("Model") then
		local ok, pivot = pcall(function() return inst:GetPivot() end)
		if ok and typeof(pivot) == "CFrame" then
			return pivot
		end
		local part = inst:FindFirstChildWhichIsA("BasePart", true)
		if part then
			return part.CFrame + Vector3.new(0, part.Size.Y * 0.5, 0)
		end
	end
	return nil
end

local function findNearestSellHut(originPos)
	local bestCf
	local bestDist = math.huge

	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == "SellHut" or string.find(string.lower(child.Name), "sell", 1, true) then
			local cf = getTargetCFrame(child)
			if cf then
				local dist = (cf.Position - originPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestCf = cf
				end
			end
		end
	end

	return bestCf
end

-- Timer watcher: detects 0:00, waits ~20 seconds, then walks to nearest block in workspace.SandBlocks
local function parseTimerSeconds(txt)
	if type(txt) ~= "string" then return nil end
	local cleaned = string.lower(txt):gsub("[%s]", "")
	if cleaned == "" then return nil end

	local h, m, s = cleaned:match("^(%d+):(%d+):(%d+)$")
	if h and m and s then
		return (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0)
	end

	local a, b = cleaned:match("^(%d+):(%d+)$")
	if a and b then
		return (tonumber(a) or 0) * 60 + (tonumber(b) or 0)
	end

	local secsOnly = cleaned:match("^(%d+%.?%d*)s?$")
	if secsOnly then
		return tonumber(secsOnly)
	end

	return nil
end

local function readCurrentTimerSeconds()
	local bestSeconds = nil

	local function checkNode(node)
		if not node or not (node:IsA("TextLabel") or node:IsA("TextButton")) then
			return
		end
		local secs = parseTimerSeconds(node.Text)
		if secs ~= nil then
			if bestSeconds == nil or secs < bestSeconds then
				bestSeconds = secs
			end
		end
	end

	local timeLeftGui = getGuiRoot({ "Popups", "TimeLeft" })
	if timeLeftGui then
		checkNode(timeLeftGui)
		for _, desc in ipairs(timeLeftGui:GetDescendants()) do
			checkNode(desc)
		end
		if bestSeconds ~= nil then
			return bestSeconds
		end
	end

	for _, rootGui in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		if rootGui then
			for _, desc in ipairs(rootGui:GetDescendants()) do
				if desc:IsA("TextLabel") or desc:IsA("TextButton") then
					local lowerName = string.lower(desc.Name)
					if string.find(lowerName, "timeleft", 1, true)
						or string.find(lowerName, "timer", 1, true)
						or string.find(desc.Text, ":", 1, true) ~= nil then
						checkNode(desc)
					end
				end
			end
		end
	end

	return bestSeconds
end

local function updateSavedDigPosition()
	if runtime.phase == "timer_return" or runtime.phase == "sell" then
		return
	end
	local root = getRootPart()
	if not root then
		return
	end
	runtime.savedDigCFrame = root.CFrame
	runtime.savedDigPosition = root.Position
end

local function collectSandBlockParts()
	local sandParts = {}
	local sandBlocksFolder = workspace:FindFirstChild("SandBlocks")
	if sandBlocksFolder then
		for _, desc in ipairs(sandBlocksFolder:GetDescendants()) do
			if desc:IsA("BasePart") then
				table.insert(sandParts, desc)
			end
		end
		if #sandParts > 0 then
			return sandParts
		end
	end

	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name:match("^%-?%d+,%s*%-?%d+%.?%d*,%s*%-?%d+") then
			table.insert(sandParts, desc)
		end
	end
	return sandParts
end

local function findAboveNearestSandBlock(currentPos)
	local sandParts = collectSandBlockParts()
	if #sandParts == 0 or not currentPos then
		return nil
	end

	local nearestPart
	local bestDist = math.huge

	for _, part in ipairs(sandParts) do
		local dist = (part.Position - currentPos).Magnitude
		if dist < bestDist then
			bestDist = dist
			nearestPart = part
		end
	end

	if not nearestPart then
		return nil
	end

	local topY = nearestPart.Position.Y + (nearestPart.Size.Y * 0.5)
	return CFrame.new(nearestPart.Position.X, topY, nearestPart.Position.Z)
end

local function runBackgroundTimerReturn()
	local now = os.clock()
	local secs = readCurrentTimerSeconds()

	if secs ~= nil and secs > 0 then
		runtime.lastTimerSeconds = secs
		runtime.timerTriggeredThisCycle = false
		updateSavedDigPosition()
		return
	end

	local hitZero = (secs ~= nil and secs <= 0)
		or (secs == nil and runtime.lastTimerSeconds ~= nil and runtime.lastTimerSeconds <= 1.5)

	if hitZero and not runtime.timerTriggeredThisCycle and now >= runtime.timerReturnCooldownUntil then
		runtime.timerTriggeredThisCycle = true
		runtime.timerReturnCooldownUntil = now + TIMER_WALK_DELAY_SECONDS + 4.0
		runtime.lastTimerSeconds = nil

		local prevPhase = runtime.phase
		runtime.phase = "timer_return"

		-- Wait ~20 seconds after 0:00 before moving to nearest SandBlocks part
		local waitEnd = os.clock() + TIMER_WALK_DELAY_SECONDS
		while runtime.active and os.clock() < waitEnd do
			local rem = math.max(0, math.ceil(waitEnd - os.clock()))
			setStatus("0:00 - waiting " .. tostring(rem) .. "s before sand walk...")
			task.wait(0.25)
		end

		local aboveSandCf
		local searchDeadline = os.clock() + 10.0
		while runtime.active and os.clock() < searchDeadline do
			local r = getRootPart()
			aboveSandCf = findAboveNearestSandBlock(r and r.Position)
			if aboveSandCf then
				break
			end
			task.wait(0.25)
		end

		if runtime.active and aboveSandCf then
			local walked = walkToSandBlock(aboveSandCf)
			if walked then
				runtime.savedDigPosition = aboveSandCf.Position
				setStatus("Walked to nearest SandBlock")
			else
				setStatus("Could not reach SandBlock")
			end
		elseif runtime.active then
			setStatus("No SandBlocks part found")
		end

		runtime.phase = (prevPhase == "timer_return") and "idle" or prevPhase
	elseif secs == nil or secs > 0 then
		runtime.timerTriggeredThisCycle = false
		updateSavedDigPosition()
	end
end

local function fireSellRemoteOnce()
	if not areaSellRemote then return end
	pcall(function()
		if areaSellRemote:IsA("RemoteEvent") then
			areaSellRemote:FireServer()
		elseif areaSellRemote:IsA("RemoteFunction") then
			areaSellRemote:InvokeServer()
		end
	end)
end

-- Auto Sell: tries in-place first, then teleports to SellHut & returns if still full
local function performAutoSell()
	if not areaSellRemote then
		return false, "AreaSell remote missing"
	end

	local root = getRootPart()
	if not root then
		return false, "No character"
	end

	local returnCf = root.CFrame + Vector3.new(0, 1.5, 0)
	local coinsBefore = getPlayerCoins()

	setStatus("Selling...")
	fireSellRemoteOnce()
	task.wait(0.25)

	local coinsAfter = getPlayerCoins()
	local soldInPlace = (coinsBefore ~= nil and coinsAfter ~= nil and coinsAfter > coinsBefore)
		or not isBackpackPopupVisible()

	if soldInPlace then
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

	local sellDeadline = os.clock() + 3.0
	while runtime.active and runtime.autoSell and os.clock() < sellDeadline do
		fireSellRemoteOnce()
		task.wait(0.3)
		if not isBackpackPopupVisible() then
			break
		end
	end

	setStatus("Returning...")
	moveToCFrameSafe(returnCf, 2.5)
	runtime.backpackFullSignal = false

	return true, "Sold & returned"
end

-- Auto Dig: smooth, low-overhead detection directly beneath the player's feet
local digRayParams = RaycastParams.new()
digRayParams.FilterType = Enum.RaycastFilterType.Exclude
digRayParams.IgnoreWater = true

local function getEquippedDigRemote()
	local char = player.Character
	if not char then return nil, nil end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") then
			local remoteClick = child:FindFirstChild("RemoteClick", true)
			if remoteClick then
				return child, remoteClick
			end
		end
	end
	return nil, nil
end

local function findDigTargetUnderPlayer()
	local char = player.Character
	local root = getRootPart()
	if not char or not root then return nil end

	digRayParams.FilterDescendantsInstances = { char }
	local rayResult = workspace:Raycast(root.Position, Vector3.new(0, -10, 0), digRayParams)
	if rayResult and rayResult.Instance and rayResult.Instance:IsA("BasePart") then
		return rayResult.Instance
	end

	local sandBlocksFolder = workspace:FindFirstChild("SandBlocks")
	if sandBlocksFolder then
		local bestPart
		local bestDist = 7.5
		for _, part in ipairs(sandBlocksFolder:GetChildren()) do
			if part:IsA("BasePart") then
				local dx = math.abs(part.Position.X - root.Position.X)
				local dz = math.abs(part.Position.Z - root.Position.Z)
				local dy = root.Position.Y - part.Position.Y
				if dx <= 3.5 and dz <= 3.5 and dy >= -1.0 and dy <= 10.0 then
					local d = math.abs(dy)
					if d < bestDist then
						bestDist = d
						bestPart = part
					end
				end
			end
		end
		if bestPart then
			return bestPart
		end
	end

	return nil
end

local function performAutoDig()
	local _, remoteClick = getEquippedDigRemote()
	if not remoteClick then
		return false, "Equip a shovel/drill"
	end

	local target = findDigTargetUnderPlayer()
	if not target then
		return false, "No sand directly under you"
	end

	local ok, err = pcall(function()
		if remoteClick:IsA("RemoteEvent") then
			remoteClick:FireServer(target)
		elseif remoteClick:IsA("RemoteFunction") then
			remoteClick:InvokeServer(target)
		end
	end)

	return ok, err
end

-- Instant equip helper + Backpack.ChildAdded hook
local function pressKeyOneFast()
	pcall(function()
		local vim = game:GetService("VirtualInputManager")
		if vim and typeof(vim.SendKeyEvent) == "function" then
			vim:SendKeyEvent(true, Enum.KeyCode.One, false, game)
			vim:SendKeyEvent(false, Enum.KeyCode.One, false, game)
		end
	end)
end

local function equipToolDirect(tool)
	if not tool or not tool:IsA("Tool") then return false end
	local char = player.Character
	if char and char:FindFirstChild(tool.Name) then
		return true
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		pcall(function()
			hum:EquipTool(tool)
		end)
	end
	pressKeyOneFast()
	return true
end

local function equipSlotOne(itemName)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")

	if hum and backpack then
		if itemName and char:FindFirstChild(itemName) then
			return true
		end

		local tool = itemName and backpack:FindFirstChild(itemName)
		if not tool and itemName then
			local targetLower = string.lower(itemName)
			for _, child in ipairs(backpack:GetChildren()) do
				if child:IsA("Tool") and string.lower(child.Name) == targetLower then
					tool = child
					break
				end
			end
		end
		if not tool then
			for _, child in ipairs(backpack:GetChildren()) do
				if child:IsA("Tool") then
					tool = child
					break
				end
			end
		end
		if tool then
			return equipToolDirect(tool)
		end
	end

	pressKeyOneFast()
	return true
end

local function hookBackpackInstantEquip(backpack)
	if not backpack or not backpack:IsA("Backpack") then return end
	trackConnection(backpack.ChildAdded:Connect(function(child)
		if not runtime.active then return end
		if child:IsA("Tool") and (runtime.autoUpgrade or runtime.autoRebirth) then
			local latestShovel = runtime.latestBoughtItem.Shovel
			if latestShovel and string.lower(child.Name) == string.lower(latestShovel.name) and runtime.equippedLatestForCategory.Shovel then
				return
			end
			equipToolDirect(child)
			runtime.digCooldownUntil = 0
		end
	end))
end

local initialBackpack = player:FindFirstChildOfClass("Backpack")
if initialBackpack then
	hookBackpackInstantEquip(initialBackpack)
end

trackConnection(player.ChildAdded:Connect(function(child)
	if runtime.active and child:IsA("Backpack") then
		hookBackpackInstantEquip(child)
	end
end))

local function closeGiveRewardPopup()
	local giveReward = getGuiRoot({ "Popups", "GiveReward" })
	if giveReward then
		local closeControl = giveReward:FindFirstChild("Close", true)
		if closeControl then
			activateGuiControl(closeControl)
		end
		if giveReward:IsA("GuiObject") then
			giveReward.Visible = false
		end
	end
end

-- Upgrades: Shovel + Backpack + Pet (filtered by enabled category toggles)
local SKIP_UPGRADE_ITEMS = {
	["dynamite"] = true,
	["c4"] = true,
	["nuke"] = true,
	["golden nuke"] = true,
	["grenade"] = true,
	["firework"] = true,
	["super storage"] = true,
	["super storage 2"] = true,
	["super storage 3"] = true,
	["superstorage"] = true,
	["superstorage 2"] = true,
	["superstorage 3"] = true,
	["superstorge"] = true,
	["superstorge 2"] = true,
	["superstorge 3"] = true,
	["dark pegasus"] = true,
}

local TOOL_CATALOG = {
	{ name = "Spade", price = 100 },
	{ name = "Toy Shovel", price = 250 },
	{ name = "Small Shovel", price = 600 },
	{ name = "Medium Shovel", price = 2100 },
	{ name = "Large Shovel", price = 8800 },
	{ name = "Big Scooper", price = 24000 },
	{ name = "Rake", price = 40000 },
	{ name = "Vacuum", price = 65000 },
	{ name = "Dynamite", price = 185000 },
	{ name = "Lollipop", price = 200000 },
	{ name = "Giant Shovel", price = 250000 },
	{ name = "Chisel", price = 300000 },
	{ name = "Magical Message Bottle", price = 400000 },
	{ name = "Metal Detector", price = 500000 },
	{ name = "C4", price = 1500000 },
	{ name = "Jack Hammer", price = 3000000 },
	{ name = "Golden Spoon", price = 10000000 },
	{ name = "Candy Hammer", price = 20000000 },
	{ name = "Dual Scoops", price = 22000000 },
	{ name = "Pickaxe", price = 25000000 },
	{ name = "Golden Bucket", price = 30000000 },
	{ name = "Drill", price = 45000000 },
	{ name = "Nuke", price = 100000000 },
	{ name = "Easter Basket", price = 250000000 },
	{ name = "Golden Nuke", price = 300000000 },
	{ name = "Dual Drills", price = 500000000 },
	{ name = "Magnifying Glass", price = 1000000000 },
	{ name = "Grenade", price = 1500000000 },
	{ name = "Golden Metal Detector", price = 3000000000 },
	{ name = "Claw Scooper", price = 4000000000 },
	{ name = "Magical Map", price = 5000000000 },
	{ name = "Sword", price = 5000000000 },
	{ name = "Spiked Shovel", price = 6000000000 },
	{ name = "Double Big Scooper", price = 20000000000 },
	{ name = "Firework", price = 80000000000 },
	{ name = "Hoover", price = 100000000000 },
	{ name = "Golden Fork", price = 125000000000 },
	{ name = "Lawn Mower", price = 250000000000 },
	{ name = "Trident", price = 300000000000 },
	{ name = "Lazer Gun", price = 500000000000 },
	{ name = "Great Sword", price = 650000000000 },
	{ name = "Alien Lazer Gun", price = 700000000000 },
	{ name = "Police Baton", price = 800000000000 },
	{ name = "Flaming Axe", price = 1000000000000 },
}

local BACKPACK_CATALOG = {
	{ name = "Small Bag", price = 150 },
	{ name = "Medium Bag", price = 375 },
	{ name = "Large Bag", price = 900 },
	{ name = "XL Bag", price = 3150 },
	{ name = "XXL Bag", price = 13200 },
	{ name = "Super Storage", price = 36000 },
	{ name = "Super Storage 2", price = 75000 },
	{ name = "Sand Safe", price = 150000 },
	{ name = "Sand Vault", price = 350000 },
	{ name = "Super Storage 3", price = 700000 },
	{ name = "Small Canister", price = 1500000 },
	{ name = "Medium Canister", price = 4000000 },
	{ name = "Empty Crate", price = 7500000 },
	{ name = "Large Canister", price = 8000000 },
	{ name = "Ice Cream Sandwich", price = 5000000 },
	{ name = "Hiking Pack", price = 10000000 },
	{ name = "Duffle Bag", price = 12000000 },
	{ name = "Dual Canister", price = 24000000 },
	{ name = "Giant Canister", price = 48000000 },
	{ name = "Magical Fanny Pack", price = 100000000 },
	{ name = "Candy Bucket", price = 200000000 },
	{ name = "Bucket O", price = 250000000 },
	{ name = "Humongous Canister", price = 250000000 },
	{ name = "Dinosaur Cage", price = 330000000 },
	{ name = "Giant Magical Fanny Pack", price = 500000000 },
	{ name = "Brief Case", price = 750000000 },
	{ name = "Chest", price = 1000000000 },
	{ name = "Candy Bag", price = 1250000000 },
	{ name = "Golden Chest", price = 1500000000 },
	{ name = "Egg Preserver", price = 2000000000 },
	{ name = "Giant Safe", price = 2500000000 },
	{ name = "Popcorn Bucket", price = 5000000000 },
	{ name = "Present", price = 20000000000 },
	{ name = "Rubix Cube", price = 50000000000 },
	{ name = "Shield", price = 70000000000 },
	{ name = "Double Humongous Canister", price = 80000000000 },
	{ name = "Rainbow Rock", price = 100000000000 },
}

local PET_CATALOG = {
	{ name = "Duck", price = 7500 },
	{ name = "Squid", price = 14000 },
	{ name = "Hedgehog", price = 27000 },
	{ name = "Snow Fairy", price = 33750 },
	{ name = "Turtle", price = 34000 },
	{ name = "Cat", price = 43000 },
	{ name = "Duckling", price = 49000 },
	{ name = "Ocelot", price = 52500 },
	{ name = "Red Orb", price = 53750 },
	{ name = "Elephant", price = 61250 },
	{ name = "Fighter Jet", price = 67187 },
	{ name = "Parrot", price = 80000 },
	{ name = "Candy", price = 100000 },
	{ name = "Alpaca", price = 110000 },
	{ name = "Eyepatch Parrot", price = 125000 },
	{ name = "Elf", price = 125000 },
	{ name = "Iguana", price = 150000 },
	{ name = "White Orb", price = 150000 },
	{ name = "Gummy Bear", price = 156250 },
	{ name = "Penguin", price = 170000 },
	{ name = "Shark", price = 205000 },
	{ name = "Siamese Cat", price = 256250 },
	{ name = "Hound", price = 256250 },
	{ name = "Crab", price = 256250 },
	{ name = "Seagull", price = 260000 },
	{ name = "Crocodile", price = 300000 },
	{ name = "Octopus", price = 320312 },
	{ name = "Eagle", price = 375000 },
	{ name = "Robot Dog", price = 450000 },
	{ name = "Sloth", price = 500000 },
	{ name = "Robot", price = 1500000 },
	{ name = "Panda", price = 2500000 },
	{ name = "Rocket Cat", price = 3125000 },
	{ name = "Robot Horse", price = 3125000 },
	{ name = "Red Panda", price = 7500000 },
	{ name = "RC Tank", price = 12500000 },
	{ name = "Doge", price = 17500000 },
	{ name = "Polar Bear", price = 35000000 },
	{ name = "Walrus", price = 43750000 },
	{ name = "Dragon", price = 50000000 },
	{ name = "Seahorse", price = 62500000 },
	{ name = "Pony", price = 65000000 },
	{ name = "Robot Bunny", price = 72500000 },
	{ name = "Phoenix", price = 87500000 },
	{ name = "Fairy", price = 90625000 },
	{ name = "Donuts", price = 100000000 },
	{ name = "Unicorn", price = 125000000 },
	{ name = "Black Orb", price = 125000000 },
	{ name = "Dinosaur", price = 150000000 },
	{ name = "Pegasus", price = 200000000 },
	{ name = "Magical Frog", price = 500000000 },
	{ name = "Snowman", price = 625000000 },
	{ name = "Monkey", price = 1000000000 },
	{ name = "Car", price = 1500000000 },
	{ name = "Butterfly", price = 2500000000 },
	{ name = "Pufferfish", price = 5000000000 },
	{ name = "Pinata", price = 10000000000 },
	{ name = "Ship", price = 15000000000 },
	{ name = "Santa", price = 18000000000 },
	{ name = "Booga", price = 20000000000 },
	{ name = "Jellyfish", price = 30000000000 },
	{ name = "Swamp Monster", price = 35000000000 },
	{ name = "Magical Umbrella", price = 40000000000 },
	{ name = "Snow Fox", price = 60000000000 },
	{ name = "Gurt", price = 80000000000 },
	{ name = "Blue Doge", price = 100000000000 },
	{ name = "Blimp", price = 250000000000 },
	{ name = "Moon", price = 337500000000 },
	{ name = "Satellites", price = 500000000000 },
	{ name = "Pink Jellyfish", price = 550000000000 },
	{ name = "K-9", price = 650000000000 },
}

local function extractPriceFromInstance(inst)
	if not inst then return nil end

	for _, attrName in ipairs({ "Price", "Cost", "Coins", "Value" }) do
		local attrVal = inst:GetAttribute(attrName)
		local parsed = parseNumber(attrVal)
		if parsed ~= nil and parsed > 0 then
			return parsed
		end
	end

	for _, child in ipairs(inst:GetDescendants()) do
		if child:IsA("NumberValue") or child:IsA("IntValue") then
			local lower = string.lower(child.Name)
			if lower == "price" or lower == "cost" or lower == "coins" or lower == "value" then
				local val = tonumber(child.Value)
				if val and val > 0 then
					return val
				end
			end
		elseif child:IsA("TextLabel") or child:IsA("TextButton") then
			local lower = string.lower(child.Name)
			if string.find(lower, "price", 1, true)
				or string.find(lower, "cost", 1, true)
				or string.find(lower, "coin", 1, true) then
				local val = parseNumber(child.Text)
				if val ~= nil and val > 0 then
					return val
				end
			end
		end
	end

	return nil
end

local function collectPetEntries()
	local entries = {}
	local seen = {}

	local function addPet(name, price)
		if type(name) ~= "string" or name == "" then return end
		local lower = string.lower(name)
		if SKIP_UPGRADE_ITEMS[lower] or seen[lower] then return end
		if type(price) ~= "number" or price <= 0 then return end
		seen[lower] = true
		table.insert(entries, {
			category = "Pet",
			name = name,
			price = price,
		})
	end

	for _, item in ipairs(PET_CATALOG) do
		addPet(item.name, item.price)
	end

	local petsFolder = ReplicatedStorage:FindFirstChild("Pets")
	if petsFolder then
		for _, child in ipairs(petsFolder:GetChildren()) do
			local price = extractPriceFromInstance(child)
			addPet(child.Name, price)
		end
	end

	local petCatUi = getGuiRoot({ "SelectUpgradeCategory", "Pet" })
	if petCatUi then
		for _, desc in ipairs(petCatUi:GetDescendants()) do
			if desc:IsA("GuiObject") then
				local price = extractPriceFromInstance(desc)
				if price then
					local petName = desc:GetAttribute("PetName")
						or desc:GetAttribute("ItemName")
						or desc.Name
					addPet(petName, price)
				end
			end
		end
	end

	return entries
end

local function buildUpgradeCandidates()
	local list = {}
	local petEntries = collectPetEntries()

	for _, item in ipairs(TOOL_CATALOG) do
		if not SKIP_UPGRADE_ITEMS[string.lower(item.name)] then
			table.insert(list, { category = "Shovel", name = item.name, price = item.price })
		end
	end
	for _, item in ipairs(BACKPACK_CATALOG) do
		if not SKIP_UPGRADE_ITEMS[string.lower(item.name)] then
			table.insert(list, { category = "Backpack", name = item.name, price = item.price })
		end
	end
	for _, item in ipairs(petEntries) do
		table.insert(list, item)
	end

	table.sort(list, function(a, b)
		return a.price > b.price
	end)

	return list
end

local ALL_UPGRADE_CANDIDATES = buildUpgradeCandidates()

local function hasToolInInventory(itemName)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local targetLower = string.lower(itemName)

	if char then
		for _, child in ipairs(char:GetChildren()) do
			if child:IsA("Tool") and string.lower(child.Name) == targetLower then
				return true
			end
		end
	end
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") and string.lower(child.Name) == targetLower then
				return true
			end
		end
	end
	return false
end

local function queryRemoteOwnership(itemName)
	if not checkIfOwnedRemote or not checkIfOwnedRemote:IsA("RemoteFunction") then
		return nil
	end
	local ok, res = pcall(function()
		return checkIfOwnedRemote:InvokeServer(itemName)
	end)
	if ok and type(res) == "boolean" then
		return res
	end
	return nil
end

-- Ensures the latest bought item is equipped once without repeating every tick
local function ensureLatestBoughtEquippedOnce(category)
	local latest = runtime.latestBoughtItem[category]
	if not latest or type(latest.name) ~= "string" then
		return false
	end

	if category == "Shovel" then
		local char = player.Character
		if char and char:FindFirstChild(latest.name) then
			runtime.equippedLatestForCategory.Shovel = true
			return true
		end
		if runtime.equippedLatestForCategory.Shovel then
			return true
		end
		local equipped = equipSlotOne(latest.name)
		if equipped then
			runtime.equippedLatestForCategory.Shovel = true
		end
		return equipped
	end

	runtime.equippedLatestForCategory[category] = true
	return true
end

local function recordLatestBoughtItem(entry, isNewPurchase)
	if not entry then return end
	local cat = entry.category
	local currentLatest = runtime.latestBoughtItem[cat]
	if not currentLatest or entry.price > (currentLatest.price or 0) then
		runtime.latestBoughtItem[cat] = {
			name = entry.name,
			price = entry.price,
			category = cat,
		}
		runtime.equippedLatestForCategory[cat] = false
	elseif isNewPurchase and string.lower(entry.name) == string.lower(currentLatest.name) then
		runtime.equippedLatestForCategory[cat] = false
	end
	ensureLatestBoughtEquippedOnce(cat)
end

local function markCheaperItemsSkipped(purchasedEntry)
	local currentMax = runtime.highestBoughtPrice[purchasedEntry.category] or 0
	if purchasedEntry.price > currentMax then
		runtime.highestBoughtPrice[purchasedEntry.category] = purchasedEntry.price
	end

	for _, entry in ipairs(ALL_UPGRADE_CANDIDATES) do
		if entry.category == purchasedEntry.category and entry.price <= runtime.highestBoughtPrice[purchasedEntry.category] then
			runtime.skippedCache[string.lower(entry.name)] = true
		end
	end
end

local function isItemOwnedOrSkipped(entry)
	local key = string.lower(entry.name)
	if SKIP_UPGRADE_ITEMS[key] or runtime.ownedCache[key] == true or runtime.skippedCache[key] == true then
		return true
	end

	local lifeMax = runtime.highestBoughtPrice[entry.category]
	if lifeMax ~= nil and entry.price <= lifeMax then
		runtime.skippedCache[key] = true
		return true
	end

	if entry.category == "Shovel" and hasToolInInventory(entry.name) then
		runtime.ownedCache[key] = true
		recordLatestBoughtItem(entry, false)
		markCheaperItemsSkipped(entry)
		return true
	end

	local serverOwned = queryRemoteOwnership(entry.name)
	if serverOwned == true then
		runtime.ownedCache[key] = true
		recordLatestBoughtItem(entry, false)
		markCheaperItemsSkipped(entry)
		return true
	end

	return false
end

local function anyUpgradeCategoryEnabled()
	return runtime.upgradeCategories.Shovel == true
		or runtime.upgradeCategories.Backpack == true
		or runtime.upgradeCategories.Pet == true
end

local function tryUpgradeSmart()
	if not checkoutRemote then
		return false, "Checkout remote missing"
	end

	if not anyUpgradeCategoryEnabled() then
		return false, "Select Shovel, Backpack, or Pets"
	end

	checkIfRebirthOccurred()

	-- Make sure latest bought item is equipped once if not already equipped
	for _, cat in ipairs({ "Shovel", "Backpack", "Pet" }) do
		if runtime.upgradeCategories[cat] == true then
			ensureLatestBoughtEquippedOnce(cat)
		end
	end

	if #ALL_UPGRADE_CANDIDATES == 0 then
		ALL_UPGRADE_CANDIDATES = buildUpgradeCandidates()
	end

	local coins = getPlayerCoins()
	if coins == nil then
		return false, "Cannot read coins"
	end

	local chosenEntry
	for _, entry in ipairs(ALL_UPGRADE_CANDIDATES) do
		if not runtime.active or not runtime.autoUpgrade then
			return false, "Stopped"
		end

		if runtime.upgradeCategories[entry.category] == true and entry.price <= coins then
			if not isItemOwnedOrSkipped(entry) then
				chosenEntry = entry
				break
			end
		end
	end

	if not chosenEntry then
		local latestShovel = runtime.upgradeCategories.Shovel and runtime.latestBoughtItem.Shovel
		if latestShovel then
			return false, "Latest " .. latestShovel.name .. " (" .. tostring(math.floor(coins)) .. ")"
		end
		return false, "No affordable upgrade (" .. tostring(math.floor(coins)) .. ")"
	end

	setStatus("Upgrading (" .. chosenEntry.category .. "): " .. chosenEntry.name)
	local ok = pcall(function()
		if checkoutRemote:IsA("RemoteEvent") then
			checkoutRemote:FireServer(chosenEntry.name)
		elseif checkoutRemote:IsA("RemoteFunction") then
			checkoutRemote:InvokeServer(chosenEntry.name)
		end
	end)

	if ok then
		task.wait(0.08)
		local confirmed = queryRemoteOwnership(chosenEntry.name)
		local coinsAfter = getPlayerCoins()
		local coinsSpent = (coinsAfter ~= nil and coinsAfter < coins)
		local gotTool = (chosenEntry.category == "Shovel" and hasToolInInventory(chosenEntry.name))

		if confirmed == true or coinsSpent or gotTool then
			runtime.ownedCache[string.lower(chosenEntry.name)] = true
			recordLatestBoughtItem(chosenEntry, true)
			markCheaperItemsSkipped(chosenEntry)
			if chosenEntry.category == "Shovel" then
				ensureLatestBoughtEquippedOnce("Shovel")
				runtime.digCooldownUntil = 0
			end
			return true, "Upgraded: " .. chosenEntry.name
		end
	end

	return false, "Upgrade not confirmed"
end

-- Auto Rebirth: fires immediately when coins can afford rebirth and resets bought items
local function tryRebirth(coins)
	if not rebirthRemote then
		return false, "Rebirth remote missing"
	end

	local needed = getRebirthCost()
	if needed == nil then
		return false, "Cannot read Rebirth cost"
	end

	if coins < needed then
		return false, "Need " .. tostring(needed) .. " coins"
	end

	setStatus("Rebirthing...")
	local ok, err = pcall(function()
		if rebirthRemote:IsA("RemoteEvent") then
			rebirthRemote:FireServer()
		elseif rebirthRemote:IsA("RemoteFunction") then
			rebirthRemote:InvokeServer()
		end
	end)

	if ok then
		task.wait(0.15)
		local coinsAfter = getPlayerCoins()
		local nextCost = getRebirthCost()
		local stateChanged = (coinsAfter ~= nil and coinsAfter < coins)
			or (nextCost ~= nil and nextCost ~= needed)
			or (coinsAfter == nil and nextCost == nil)

		if stateChanged then
			resetUpgradeProgress()
			if nextCost ~= nil then
				runtime.lastKnownRebirthCost = nextCost
			end
			closeGiveRewardPopup()
			equipSlotOne()
			runtime.digCooldownUntil = 0
			return true, "Rebirthed (items reset)"
		end

		return false, "Rebirth not confirmed"
	end

	return false, "Rebirth failed: " .. tostring(err)
end

-- Always-on background watcher for 0:00 timer, 20s wait, & nearest SandBlocks walk
task.spawn(function()
	updateSavedDigPosition()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		pcall(runBackgroundTimerReturn)
		task.wait(0.2)
	end
end)

-- 1. Dedicated priority loop: Auto Dig runs first and keeps digging whenever enabled
task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		if runtime.autoDig and not runtime.busy then
			local now = os.clock()
			if now >= runtime.digCooldownUntil then
				local root = getRootPart()
				if root then
					local dug, digErr = performAutoDig()
					if dug then
						if runtime.phase ~= "sell" and runtime.phase ~= "rebirth" and runtime.phase ~= "timer_return" and not runtime.autoBuyCrate then
							setStatus("Digging under you")
						end
						runtime.digCooldownUntil = now + 0.16
					else
						if runtime.phase ~= "sell" and runtime.phase ~= "rebirth" and runtime.phase ~= "timer_return" and not runtime.autoBuyCrate then
							setStatus("Dig: " .. tostring(digErr))
						end
						runtime.digCooldownUntil = now + 0.5
					end
				end
			end
			task.wait(0.1)
		else
			task.wait(0.15)
		end
	end
end)

-- 2. Secondary loop: Auto Sell -> Auto Upgrade -> Auto Rebirth -> Auto Buy Crate -> Auto Open Crate
task.spawn(function()
	checkIfRebirthOccurred()
	updateSavedDigPosition()

	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			local root = getRootPart()
			if not root then
				setStatus("Waiting for character...")
				return
			end

			checkIfRebirthOccurred()

			-- Priority 2: Auto Sell (in place first, SellHut + return fallback if still full)
			if runtime.autoSell and not runtime.busy and now >= runtime.sellCooldownUntil then
				if isBackpackFull() then
					runtime.busy = true
					runtime.phase = "sell"
					local _, msg = performAutoSell()
					setStatus(msg)
					runtime.sellCooldownUntil = os.clock() + 2.5
					runtime.phase = "idle"
					runtime.busy = false
					return
				end
			end

			-- Priority 3: Auto Upgrade (Shovel + Backpack + Pet)
			if runtime.autoUpgrade and not runtime.busy and now >= runtime.upgradeCooldownUntil then
				runtime.busy = true
				runtime.phase = "upgrade"
				local upgraded, msg = tryUpgradeSmart()
				setStatus(msg)
				runtime.upgradeCooldownUntil = upgraded and (os.clock() + 0.2) or (os.clock() + 0.5)
				runtime.phase = "idle"
				runtime.busy = false
			end

			-- Priority 4: Auto Rebirth (immediate once affordable)
			if runtime.autoRebirth and not runtime.busy and now >= runtime.rebirthCooldownUntil then
				local coins = getPlayerCoins()
				local needed = getRebirthCost()
				if coins ~= nil and needed ~= nil and coins >= needed then
					runtime.busy = true
					runtime.phase = "rebirth"
					local rebirthed, msg = tryRebirth(coins)
					setStatus(msg)
					runtime.rebirthCooldownUntil = rebirthed and 0 or (os.clock() + 0.15)
					runtime.phase = "idle"
					runtime.busy = false
				elseif coins == nil then
					setStatus("Cannot read coins")
					runtime.rebirthCooldownUntil = os.clock() + 1.0
				end
			end

			-- Priority 5: Separate Auto Buy Crate
			if runtime.autoBuyCrate and not runtime.busy and now >= runtime.buyCrateCooldownUntil then
				runtime.busy = true
				runtime.phase = "buy_crate"
				local okBuy, msg = performAutoBuyCrate()
				setStatus(msg)
				runtime.buyCrateCooldownUntil = okBuy and (os.clock() + 0.35) or (os.clock() + 1.0)
				runtime.phase = "idle"
				runtime.busy = false
			elseif runtime.autoBuyCrate and not runtime.busy and runtime.lastBuyCrateStatus and runtime.phase == "idle" then
				setStatus(runtime.lastBuyCrateStatus)
			end

			-- Priority 6: Separate Auto Open Crate
			if runtime.autoOpenCrate and not runtime.busy and now >= runtime.openCrateCooldownUntil then
				runtime.busy = true
				runtime.phase = "open_crate"
				local okOpen, msg = performAutoOpenCrate()
				setStatus(msg)
				runtime.openCrateCooldownUntil = okOpen and (os.clock() + 0.35) or (os.clock() + 1.0)
				runtime.phase = "idle"
				runtime.busy = false
			end

			if runtime.phase ~= "timer_return" and not runtime.busy and not anyToggleEnabled() then
				setStatus("Idle")
			elseif runtime.phase ~= "timer_return" and not runtime.busy and not runtime.autoDig and runtime.autoSell and not isBackpackFull() and not runtime.autoBuyCrate then
				setStatus("Auto Sell: Ready")
			end
		end)

		if not okTick then
			runtime.busy = false
			runtime.phase = "idle"
			setStatus("Error in " .. tostring(runtime.phase) .. ": " .. tostring(tickErr))
		end

		task.wait(0.1)
	end

	cleanupConnections()
end)
