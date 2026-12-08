local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
if not player then
	repeat
		task.wait(0.1)
		player = Players.LocalPlayer
	until player
end

local playerGui = player:WaitForChild("PlayerGui")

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

if _G.SandHubRuntime then
	_G.SandHubRuntime.active = false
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

local runtime = {
	phase = "initializing",
	active = true,
	tag = sessionTag,
	autoSell = false,
	autoUpgrade = false,
	autoDig = false,
	busy = false,
	sellCooldownUntil = 0,
	upgradeCooldownUntil = 0,
	digCooldownUntil = 0,
	connections = {},
}

_G.SandHubRuntime = runtime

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
	table.clear(runtime.connections)
end

-- Remote references
local eventsFolder = ReplicatedStorage:WaitForChild("Events", 5)
local areaSellRemote = eventsFolder and eventsFolder:FindFirstChild("AreaSell")
local checkIfOwnedRemote = eventsFolder and eventsFolder:FindFirstChild("CheckIfOwned")
local checkoutRemote = eventsFolder and eventsFolder:FindFirstChild("Checkout")

-- UI

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI_" .. sessionTag
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.Parent = uiParent

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromOffset(245, 216)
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
titleBar.Text = "SAND AUTO HUB (REMOTES)"
titleBar.TextColor3 = Color3.new(1, 1, 1)
titleBar.Font = Enum.Font.GothamBold
titleBar.TextSize = 12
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

local function createToggle(labelText, yPos, stateKey)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 36)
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
		end

		local enabled = runtime[stateKey]
		btn.Text = labelText .. (enabled and ": ON" or ": OFF")
		btn.BackgroundColor3 = enabled
			and Color3.fromRGB(35, 130, 80)
			or Color3.fromRGB(36, 42, 56)

		setStatus((runtime.autoSell or runtime.autoUpgrade or runtime.autoDig) and "Active" or "Idle")
	end))
end

createToggle("Auto Sell", 30, "autoSell")
createToggle("Auto Upgrade", 74, "autoUpgrade")
createToggle("Auto Dig", 118, "autoDig")

local isMinimized = false

trackConnection(minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	bodyFrame.Visible = not isMinimized
	mainFrame.Size = isMinimized
		and UDim2.fromOffset(245, 34)
		or UDim2.fromOffset(245, 216)
	minBtn.Text = isMinimized and "+" or "-"
end))

trackConnection(closeBtn.MouseButton1Click:Connect(function()
	runtime.active = false
	runtime.autoSell = false
	runtime.autoUpgrade = false
	runtime.autoDig = false
	cleanupConnections()
	screenGui:Destroy()
end))

-- Dragging with proper cleanup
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

-- Helpers

local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function parseNumber(raw)
	if type(raw) ~= "string" then return nil end
	local lower = string.lower(raw):gsub(",", "")
	local amount, suffix = lower:match("([%d]+%.?[%d]*)%s*([kmbt])")
	if not amount then
		amount = lower:match("([%d]+%.?[%d]*)")
		suffix = nil
	end
	local number = amount and tonumber(amount)
	if not number then return nil end
	local multipliers = {k = 1e3, m = 1e6, b = 1e9, t = 1e12}
	return number * (multipliers[suffix] or 1)
end

local function getPlayerCoins()
	local gui = playerGui:FindFirstChild("Gui") or StarterGui:FindFirstChild("Gui")
	local upgradeShop = gui and gui:FindFirstChild("UpgradeShop")
	local shopCoins = upgradeShop and upgradeShop:FindFirstChild("Coins")

	local function readCoinsNode(node)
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

	local balance = readCoinsNode(shopCoins)
	if balance ~= nil then return balance end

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

local function isBackpackFull()
	local gui = playerGui:FindFirstChild("Gui") or StarterGui:FindFirstChild("Gui")
	local popups = gui and gui:FindFirstChild("Popups")
	local fullGui = popups and popups:FindFirstChild("BackpackFull")
	return fullGui ~= nil and fullGui:IsA("GuiObject") and fullGui.Visible
end

-- Remote action handlers

local function fireAreaSell()
	if not areaSellRemote then
		return false, "Events.AreaSell not found"
	end

	local root = getRootPart()
	local ok, err = pcall(function()
		if areaSellRemote:IsA("RemoteEvent") then
			areaSellRemote:FireServer()
		elseif areaSellRemote:IsA("RemoteFunction") then
			areaSellRemote:InvokeServer()
		end
	end)

	-- Fallback with position if a zero-arg call is ignored
	if not ok and root then
		ok, err = pcall(function()
			areaSellRemote:FireServer(root.Position)
		end)
	end

	return ok, err
end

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

local function getNilInstance(name, debugId)
	if typeof(getnilinstances) ~= "function" then
		return nil
	end
	local found
	pcall(function()
		for _, obj in ipairs(getnilinstances()) do
			if obj.Name == name and tostring(obj:GetDebugId()) == tostring(debugId) then
				found = obj
				break
			end
		end
	end)
	return found
end

local function findNearestDigTarget(rootPos)
	local bestPart
	local bestDist = 45

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") and obj.Anchored then
			local n = string.lower(obj.Name)
			if string.find(n, "sand", 1, true)
				or string.find(n, "dig", 1, true)
				or string.find(n, "pile", 1, true)
				or string.find(n, "mound", 1, true) then
				local dist = (obj.Position - rootPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestPart = obj
				end
			end
		end
	end

	return bestPart
end

local function fireDigOnce()
	local tool, remoteClick = getEquippedDigRemote()
	if not tool or not remoteClick then
		return false, "No equipped tool with RemoteClick"
	end

	local root = getRootPart()
	local target = root and findNearestDigTarget(root.Position)
	if not target then
		target = getNilInstance("2149, 3.5, -239", "1_10858703")
	end

	local ok, err = pcall(function()
		if remoteClick:IsA("RemoteEvent") then
			if target then
				remoteClick:FireServer(target)
			else
				remoteClick:FireServer()
			end
		elseif remoteClick:IsA("RemoteFunction") then
			if target then
				remoteClick:InvokeServer(target)
			else
				remoteClick:InvokeServer()
			end
		end
	end)

	return ok, err
end

-- Item catalog for remote upgrade checks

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

local function queryOwned(category, itemName)
	if not checkIfOwnedRemote then
		return nil
	end

	local result
	local ok = pcall(function()
		if checkIfOwnedRemote:IsA("RemoteFunction") then
			result = checkIfOwnedRemote:InvokeServer(category, itemName)
			if result == nil then
				result = checkIfOwnedRemote:InvokeServer(itemName)
			end
		elseif checkIfOwnedRemote:IsA("RemoteEvent") then
			checkIfOwnedRemote:FireServer(category, itemName)
		end
	end)

	if ok and type(result) == "boolean" then
		return result
	end
	return nil
end

local function fireCheckout(category, itemName)
	if not checkoutRemote then
		return false, "Events.Checkout not found"
	end

	local ok, err = pcall(function()
		if checkoutRemote:IsA("RemoteEvent") then
			checkoutRemote:FireServer(category, itemName)
		elseif checkoutRemote:IsA("RemoteFunction") then
			checkoutRemote:InvokeServer(category, itemName)
		end
	end)

	return ok, err
end

local function tryRemoteUpgrade(coins)
	if not checkoutRemote then
		return false, "Checkout remote missing"
	end

	local candidates = {}
	for _, item in ipairs(TOOL_CATALOG) do
		if item.price <= coins then
			table.insert(candidates, { category = "Shovel", name = item.name, price = item.price })
		end
	end
	for _, item in ipairs(BACKPACK_CATALOG) do
		if item.price <= coins then
			table.insert(candidates, { category = "Backpack", name = item.name, price = item.price })
		end
	end

	table.sort(candidates, function(a, b)
		return a.price < b.price
	end)

	for _, entry in ipairs(candidates) do
		local owned = queryOwned(entry.category, entry.name)
		if owned ~= true then
			local ok = fireCheckout(entry.category, entry.name)
			if ok then
				return true, "Checkout fired: " .. entry.name
			end
		end
	end

	return false, "No unowned affordable upgrade found"
end

-- Main loop

task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			local root = getRootPart()
			if not root then
				setStatus("Waiting for character...")
				return
			end

			if runtime.autoDig and now >= runtime.digCooldownUntil then
				runtime.phase = "remote dig"
				local dug, digErr = fireDigOnce()
				if dug then
					setStatus("Digging (RemoteClick)")
					runtime.digCooldownUntil = now + 0.25
				else
					setStatus("Dig issue: " .. tostring(digErr))
					runtime.digCooldownUntil = now + 1
				end
			end

			if runtime.autoSell and not runtime.busy and now >= runtime.sellCooldownUntil then
				if isBackpackFull() then
					runtime.busy = true
					runtime.phase = "remote sell"
					local sold, sellErr = fireAreaSell()
					if sold then
						setStatus("Sold via AreaSell")
						runtime.sellCooldownUntil = now + 1.5
					else
						setStatus("Sell failed: " .. tostring(sellErr))
						runtime.sellCooldownUntil = now + 2
					end
					runtime.busy = false
				else
					setStatus("Auto Sell: Ready")
				end
			end

			if runtime.autoUpgrade and not runtime.busy and now >= runtime.upgradeCooldownUntil then
				runtime.busy = true
				runtime.phase = "remote upgrade"
				local coins = getPlayerCoins()
				if coins == nil then
					setStatus("Cannot read coins")
					runtime.upgradeCooldownUntil = now + 2
				else
					local bought, msg = tryRemoteUpgrade(coins)
					setStatus(msg)
					runtime.upgradeCooldownUntil = bought and (now + 1) or (now + 3)
				end
				runtime.busy = false
			end

			if not runtime.busy and not runtime.autoSell and not runtime.autoUpgrade and not runtime.autoDig then
				setStatus("Idle")
			end
		end)

		if not okTick then
			runtime.busy = false
			setStatus("Error in " .. tostring(runtime.phase) .. ": " .. tostring(tickErr))
		end

		task.wait(0.15)
	end

	cleanupConnections()
end)
