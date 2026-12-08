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
	autoDigInputMode = nil,
	busy = false,
	sellCooldownUntil = 0,
	upgradeCooldownUntil = 0,
	minBpCost = nil,
	minShCost = nil,
	lastUpgradeCategory = nil,
}

_G.SandHubRuntime = runtime

-- UI

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI_" .. sessionTag
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.Parent = uiParent

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromOffset(245, 172)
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
titleBar.Text = "SAND AUTO HUB"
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
	if statusLabel and statusLabel.Parent and runtime.active
		and _G.SandHubRuntime == runtime then
		statusLabel.Text = "Status: " .. tostring(value)
	end
end

-- Forward declaration used by the Auto Dig target projection.
local getRootPart

-- AUTO DIG: hold the primary mouse button down continuously.
-- This sends one press when enabled and one release when disabled;
-- it does not generate a repeated click loop.
local function getAutoDigScreenPoint()
	local camera = workspace.CurrentCamera
	if not camera then
		return 0, 0, nil
	end

	local root = getRootPart and getRootPart() or nil
	if root then
		local groundPoint = root.Position - Vector3.new(0, 2.5, 0)
		local projected, onScreen = camera:WorldToViewportPoint(groundPoint)
		if onScreen and projected.Z > 0 then
			return projected.X, projected.Y, camera
		end
	end

	return camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2, camera
end

local function releaseAutoDigInput()
	local mode = runtime.autoDigInputMode
	runtime.autoDigInputMode = nil

	pcall(function()
		if mode == "VirtualInputManager" then
			local virtualInput = game:GetService("VirtualInputManager")
			local x, y = getAutoDigScreenPoint()
			virtualInput:SendMouseButtonEvent(x, y, 0, false, game, 0)
		elseif mode == "VirtualUser" then
			local x, y, camera = getAutoDigScreenPoint()
			if camera then
				local virtualUser = game:GetService("VirtualUser")
				virtualUser:Button1Up(Vector2.new(x, y), camera.CFrame)
			end
		end
	end)
end

local function holdAutoDigInput()
	if runtime.autoDigInputMode then
		return true
	end

	local x, y, camera = getAutoDigScreenPoint()
	if not camera then
		return false
	end

	local ok = pcall(function()
		local virtualInput = game:GetService("VirtualInputManager")
		virtualInput:SendMouseButtonEvent(x, y, 0, true, game, 0)
	end)
	if ok then
		runtime.autoDigInputMode = "VirtualInputManager"
		return true
	end

	ok = pcall(function()
		local virtualUser = game:GetService("VirtualUser")
		virtualUser:CaptureController()
		virtualUser:Button1Down(Vector2.new(x, y), camera.CFrame)
	end)
	if ok then
		runtime.autoDigInputMode = "VirtualUser"
		return true
	end

	return false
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

	btn.Activated:Connect(function()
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
			if runtime.autoUpgrade then
				runtime.minBpCost = nil
				runtime.minShCost = nil
				runtime.lastUpgradeCategory = nil
			end
		elseif stateKey == "autoDig" then
			if runtime.autoDig then
				if not holdAutoDigInput() then
					runtime.autoDig = false
					setStatus("Auto Dig input is unavailable in this executor")
				end
			else
				releaseAutoDigInput()
			end
		end

		local enabled = runtime[stateKey]
		btn.Text = labelText .. (enabled and ": ON" or ": OFF")
		btn.BackgroundColor3 = enabled
			and Color3.fromRGB(35, 130, 80)
			or Color3.fromRGB(36, 42, 56)

		setStatus((runtime.autoSell or runtime.autoUpgrade or runtime.autoDig) and "Active" or "Idle")
	end)
end

createToggle("Auto Sell", 30, "autoSell")
createToggle("Auto Upgrade", 74, "autoUpgrade")
createToggle("Auto Dig", 118, "autoDig")
mainFrame.Size = UDim2.fromOffset(245, 216)
bodyFrame.Size = UDim2.new(1, 0, 1, -34)

local isMinimized = false

minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	bodyFrame.Visible = not isMinimized
	mainFrame.Size = isMinimized
		and UDim2.fromOffset(245, 34)
		or UDim2.fromOffset(245, 216)
	minBtn.Text = isMinimized and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	runtime.active = false
	runtime.autoSell = false
	runtime.autoUpgrade = false
	runtime.autoDig = false
	releaseAutoDigInput()

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	if root then
		root.Anchored = false
	end
	if hum then
		hum.PlatformStand = false
	end

	screenGui:Destroy()
end)

-- Dragging

do
	local dragging = false
	local dragStart
	local frameStart

	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			frameStart = mainFrame.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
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
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

-- General helpers

-- Visibility helper is defined before any function that calls it.
-- This avoids executor/Lua scope issues from a later assignment.
local function isVisibleGui(object)
	if not object or not object:IsA("GuiObject") then
		return false
	end

	local current = object
	while current and current ~= playerGui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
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

local function normalizeUiText(value)
	return string.lower(tostring(value or "")):gsub("%s+", "")
end

local function getMainGui()
	return playerGui:FindFirstChild("Gui")
		or StarterGui:FindFirstChild("Gui")
end

local function getPlayerCoins()
	-- Exact live shop balance path supplied by the user:
	-- PlayerGui.Gui.UpgradeShop.Coins
	local gui = playerGui:FindFirstChild("Gui")
	local upgradeShop = gui and gui:FindFirstChild("UpgradeShop")
	local shopCoins = upgradeShop and upgradeShop:FindFirstChild("Coins")

	local function readCoinsNode(node)
		if not node then
			return nil
		end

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

	-- Fallbacks only if the exact live shop balance is unavailable.
	local starterGuiRoot = StarterGui:FindFirstChild("Gui")
	local starterButtons = starterGuiRoot and starterGuiRoot:FindFirstChild("Buttons")
	balance = readCoinsNode(starterButtons and starterButtons:FindFirstChild("Coins"))
	if balance ~= nil then return balance end

	local playerButtons = gui and gui:FindFirstChild("Buttons")
	balance = readCoinsNode(playerButtons and playerButtons:FindFirstChild("Coins"))
	if balance ~= nil then return balance end

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			local name = string.lower(stat.Name)
			if stat:IsA("ValueBase") and (string.find(name, "coin", 1, true)
				or string.find(name, "cash", 1, true) or string.find(name, "money", 1, true)) then
				local value = tonumber(stat.Value)
				if value ~= nil then return value end
			end
		end
	end
	return nil
end

local function triggerGuiButton(object)
	if not object then
		return false
	end

	local button = object
	if not button:IsA("GuiButton") then
		button = nil
		for _, descendant in ipairs(object:GetDescendants()) do
			if descendant:IsA("GuiButton") and isVisibleGui(descendant) then
				button = descendant
				break
			end
		end
	end

	if not button or not isVisibleGui(button) then
		return false
	end

	-- First try executor signal/Roblox activation methods.
	local attempted = false
	pcall(function()
		button:Activate()
		attempted = true
	end)

	if typeof(firesignal) == "function" then
		pcall(function()
			firesignal(button.Activated)
			attempted = true
		end)
		if button:IsA("TextButton") or button:IsA("ImageButton") then
			pcall(function()
				firesignal(button.MouseButton1Click)
				attempted = true
			end)
		end
	end

	-- Some mobile-style shop buttons do not respond to Activate() or
	-- manually fired signals. Send a real mouse press at the center of
	-- the visible button as a final fallback (important for category tiles).
	local centerX = button.AbsolutePosition.X + (button.AbsoluteSize.X / 2)
	local centerY = button.AbsolutePosition.Y + (button.AbsoluteSize.Y / 2)
	local physicalClickSent = false
	pcall(function()
		local virtualInput = game:GetService("VirtualInputManager")
		virtualInput:SendMouseButtonEvent(centerX, centerY, 0, true, game, 1)
		task.wait(0.05)
		virtualInput:SendMouseButtonEvent(centerX, centerY, 0, false, game, 1)
		physicalClickSent = true
		attempted = true
	end)

	-- Dex++ may expose VirtualUser even when VirtualInputManager is blocked.
	if not physicalClickSent then
		pcall(function()
			local camera = workspace.CurrentCamera
			if not camera then return end
			local virtualUser = game:GetService("VirtualUser")
			virtualUser:CaptureController()
			virtualUser:Button1Down(Vector2.new(centerX, centerY), camera.CFrame)
			task.wait(0.05)
			virtualUser:Button1Up(Vector2.new(centerX, centerY), camera.CFrame)
			physicalClickSent = true
			attempted = true
		end)
	end

	return attempted
end
-- Character and movement helpers

getRootPart = function()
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

local function getTargetCFrame(inst, yOffset)
	yOffset = yOffset or 2.5

	if not inst then
		return nil
	end

	if inst:IsA("BasePart") then
		return inst.CFrame + Vector3.new(0, inst.Size.Y * 0.5 + yOffset, 0)
	end

	if inst:IsA("Model") then
		local ok, pivot = pcall(function()
			return inst:GetPivot()
		end)

		if ok and typeof(pivot) == "CFrame" then
			return pivot + Vector3.new(0, yOffset, 0)
		end

		for _, descendant in ipairs(inst:GetDescendants()) do
			if descendant:IsA("BasePart") then
				return descendant.CFrame
					+ Vector3.new(0, descendant.Size.Y * 0.5 + yOffset, 0)
			end
		end
	end

	return nil
end

local function fireTouchOnce(inst)
	local root = getRootPart()

	if not root or not inst or typeof(firetouchinterest) ~= "function" then
		return
	end

	local part = inst:IsA("BasePart")
		and inst
		or inst:FindFirstChildWhichIsA("BasePart", true)

	if part then
		pcall(function()
			firetouchinterest(root, part, 0)
			task.wait(0.05)
			firetouchinterest(root, part, 1)
		end)
	end
end

local function moveToCFrame(cf, inst, doTouch)
	local char = player.Character
	local root = getRootPart()

	if not char or not root or not cf then
		return
	end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = false
		hum.Sit = false
	end

	local _, yRotation = cf:ToEulerAnglesYXZ()
	local uprightPosition = cf.Position + Vector3.new(0, 4.5, 0)
	local uprightCFrame = CFrame.new(uprightPosition)
		* CFrame.Angles(0, yRotation, 0)

	root.Anchored = true
	zeroCharacterVelocities(char, root)
	root.CFrame = uprightCFrame
	task.wait(0.3)

	zeroCharacterVelocities(char, root)
	root.Anchored = false

	if hum then
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end

	task.wait(0.1)
	zeroCharacterVelocities(char, root)

	if doTouch and inst then
		fireTouchOnce(inst)
		task.wait(0.08)
		zeroCharacterVelocities(char, root)
	end
end

local function findNearestWorkspaceHut(hutName, originPosition)
	local bestCFrame
	local bestInstance
	local bestDistance = math.huge

	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == hutName then
			local cf = getTargetCFrame(child, 2.5)

			if cf then
				local distance = (cf.Position - originPosition).Magnitude

				if distance < bestDistance then
					bestDistance = distance
					bestCFrame = cf
					bestInstance = child
				end
			end
		end
	end

	return bestCFrame, bestInstance
end

local function isBackpackFull()
	local gui = getMainGui()
	local popups = gui and gui:FindFirstChild("Popups")
	local fullGui = popups and popups:FindFirstChild("BackpackFull")

	return fullGui ~= nil
		and fullGui:IsA("GuiObject")
		and fullGui.Visible
end

-- Shop discovery helpers

local function getText(object)
	if object:IsA("TextLabel") or object:IsA("TextButton") then
		return object.Text or ""
	end
	return ""
end

local function hasCategoryButtons(object)
	if not object then
		return false
	end

	local hasBackpack = false
	local hasTools = false

	for _, descendant in ipairs(object:GetDescendants()) do
		if descendant:IsA("GuiButton") and isVisibleGui(descendant) then
			local text = normalizeUiText(descendant.Name .. " " .. getText(descendant))

			for _, child in ipairs(descendant:GetDescendants()) do
				if child:IsA("TextLabel") or child:IsA("TextButton") then
					text ..= " " .. normalizeUiText(child.Text)
				end
			end

			if string.find(text, "backpack", 1, true) then
				hasBackpack = true
			end

			if string.find(text, "tools", 1, true)
				or string.find(text, "shovel", 1, true) then
				hasTools = true
			end
		end
	end

	return hasBackpack and hasTools
end

local function getCategoryFrame()
	local gui = getMainGui()
	if not gui then
		return nil
	end

	-- Find the actual "Select A Category" heading rather than assuming
	-- the game's ScreenGui object has a particular instance name.
	for _, object in ipairs(gui:GetDescendants()) do
		if (object:IsA("TextLabel") or object:IsA("TextButton"))
			and isVisibleGui(object) then

			local text = normalizeUiText(object.Text)

			if text == "selectacategory" then
				local ancestor = object.Parent

				for _ = 1, 8 do
					if not ancestor or ancestor == gui then
						break
					end

					if ancestor:IsA("GuiObject")
						and isVisibleGui(ancestor)
						and hasCategoryButtons(ancestor) then
						return ancestor
					end

					ancestor = ancestor.Parent
				end
			end
		end
	end

	-- Fallback: locate a visible container holding both category buttons.
	for _, object in ipairs(gui:GetDescendants()) do
		if object:IsA("GuiObject")
			and isVisibleGui(object)
			and hasCategoryButtons(object) then

			local parent = object.Parent
			if parent and parent:IsA("GuiObject")
				and hasCategoryButtons(parent) then
				return parent
			end

			return object
		end
	end

	return nil
end

local function findCategoryButton(category, categoryFrame)
	if not categoryFrame then
		return nil
	end

	local wanted = category == "Shovel"
		and {"tools", "tool", "shovel", "shovels"}
		or {"backpacks", "backpack"}

	local exact, exactArea
	local partial, partialArea

	for _, object in ipairs(categoryFrame:GetDescendants()) do
		if object:IsA("GuiButton") and isVisibleGui(object) then
			local candidates = {
				normalizeUiText(object.Name),
				normalizeUiText(getText(object)),
			}
			local candidateCount = 2

			for _, child in ipairs(object:GetDescendants()) do
				if child:IsA("TextLabel") or child:IsA("TextButton") then
					candidateCount = candidateCount + 1
					candidates[candidateCount] = normalizeUiText(child.Text)
				end
			end

			local isExact = false
			local isPartial = false
			for _, candidate in ipairs(candidates) do
				for _, label in ipairs(wanted) do
					if candidate == label then
						isExact = true
					elseif candidate ~= "" and string.find(candidate, label, 1, true) then
						isPartial = true
					end
				end
			end

			-- Prefer the largest matching GuiButton. In this game's category
			-- tiles, the outer ImageButton is the actual clickable surface;
			-- smaller nested text/icon buttons can otherwise steal the match.
			local area = object.AbsoluteSize.X * object.AbsoluteSize.Y
			if isExact and (not exactArea or area > exactArea) then
				exact = object
				exactArea = area
			elseif isPartial and (not partialArea or area > partialArea) then
				partial = object
				partialArea = area
			end
		end
	end

	return exact or partial
end
local function findBuyButton(shop)
	if not shop then
		return nil
	end

	-- In this game's UpgradeShop, "Buy" is also the confirmed container
	-- for the live Coins price label. It may be a Frame rather than a
	-- GuiButton, so accept the visible Buy container; triggerGuiButton()
	-- will locate its clickable descendant when a purchase is attempted.
	local namedBuy = shop:FindFirstChild("Buy", true)
	if namedBuy then
		-- The confirmed hierarchy is UpgradeShop.Buy.Coins. Some game
		-- versions use a non-button container for Buy and put the actual
		-- GuiButton deeper inside it. Prefer a clickable descendant, but
		-- retain the container as the price/scan handle when none is found.
		if namedBuy:IsA("GuiButton") then
			return namedBuy
		end
		for _, descendant in ipairs(namedBuy:GetDescendants()) do
			if descendant:IsA("GuiButton") then
				return descendant
			end
		end
		-- Even if this node is a Folder or other container, it is the
		-- confirmed Buy branch. triggerGuiButton() will search descendants.
		return namedBuy
	end

	for _, object in ipairs(shop:GetDescendants()) do
		if object:IsA("GuiButton") and isVisibleGui(object) then
			local text = normalizeUiText(getText(object))
			local name = normalizeUiText(object.Name)

			if text == "buy"
				or text == "purchase"
				or name == "buy"
				or name == "purchase" then
				return object
			end

			for _, child in ipairs(object:GetDescendants()) do
				if child:IsA("TextLabel") or child:IsA("TextButton") then
					local childText = normalizeUiText(child.Text)
					if childText == "buy" or childText == "purchase" then
						return object
					end
				end
			end
		end
	end

	-- Some shops put the price directly on the purchase button.
	for _, object in ipairs(shop:GetDescendants()) do
		if object:IsA("GuiButton") and isVisibleGui(object) then
			local text = string.lower(getText(object))
			if string.find(text, "buy", 1, true) then
				return object
			end
		end
	end

	return nil
end

local function getUpgradeShopGui()
	local gui = getMainGui()
	if not gui then
		return nil
	end

	local categoryFrame = getCategoryFrame()
	local named = gui:FindFirstChild("UpgradeShop", true)
	if named and named:IsA("GuiObject") then
		-- IMPORTANT: Gui.UpgradeShop can remain visible while the category
		-- picker is open. The parent being Visible is NOT proof that an item
		-- panel has opened. Require one of the exact item-panel controls.
		local itemName = named:FindFirstChild("ItemName", true)
		local buyContainer = named:FindFirstChild("Buy", true)
		local buyCoins = buyContainer and buyContainer:FindFirstChild("Coins", true)

		local itemNameVisible = itemName and isVisibleGui(itemName)
		local buyCoinsVisible = buyCoins and isVisibleGui(buyCoins)
		local buyButtonVisible = false
		if buyContainer then
			if buyContainer:IsA("GuiButton") and isVisibleGui(buyContainer) then
				buyButtonVisible = true
			else
				for _, descendant in ipairs(buyContainer:GetDescendants()) do
					if descendant:IsA("GuiButton") and isVisibleGui(descendant) then
						buyButtonVisible = true
						break
					end
				end
			end
		end

		if isVisibleGui(named) and (itemNameVisible or buyCoinsVisible or buyButtonVisible) then
			return named
		end
	end

	-- Fallback discovery is allowed only when the category picker is not
	-- the visible panel. This prevents the selector's own buttons from
	-- being mistaken for an item purchase panel.
	if categoryFrame and isVisibleGui(categoryFrame) then
		return nil
	end

	local buyButton = findBuyButton(gui)
	if buyButton and isVisibleGui(buyButton) then
		local ancestor = buyButton.Parent
		for _ = 1, 10 do
			if not ancestor or ancestor == gui then
				break
			end
			if ancestor:IsA("GuiObject") and isVisibleGui(ancestor) then
				return ancestor
			end
			ancestor = ancestor.Parent
		end
	end

	return nil
end
-- Known upgrade prices supplied by the user.
-- Keys are normalized so capitalization, spaces, and punctuation do not matter.

local function normalizeItemKey(value)
	return string.lower(tostring(value or "")):gsub("[^%w]", "")
end

local TOOL_PRICES = {
	["spade"] = 100,
	["toy shovel"] = 250,
	["small shovel"] = 600,
	["medium shovel"] = 2100,
	["large shovel"] = 8800,
	["big scooper"] = 24000,
	["rake"] = 40000,
	["vacuum"] = 65000,
	["dynamite"] = 185000,
	["giant shovel"] = 250000,
	["metal detector"] = 500000,
	["lollipop"] = 200000,
	["chisel"] = 300000,
	["magical message bottle"] = 400000,
	["c4"] = 1500000,
	["jack hammer"] = 3000000,
	["golden spoon"] = 10000000,
	["dual scoops"] = 22000000,
	["candy hammer"] = 20000000,
	["pickaxe"] = 25000000,
	["drill"] = 45000000,
	["golden bucket"] = 30000000,
	["easter basket"] = 250000000,
	["nuke"] = 100000000,
	["dual drills"] = 500000000,
	["golden nuke"] = 300000000,
	["magnifying glass"] = 1000000000,
	["golden metal detector"] = 3000000000,
	["claw scooper"] = 4000000000,
	["magical map"] = 5000000000,
	["grenade"] = 1500000000,
	["spiked shovel"] = 6000000000,
	["firework"] = 80000000000,
	["sword"] = 5000000000,
	["double big scooper"] = 20000000000,
	["hoover"] = 100000000000,
	["golden fork"] = 125000000000,
	["lawn mower"] = 250000000000,
	["trident"] = 300000000000,
	["lazer gun"] = 500000000000,
	["great sword"] = 650000000000,
	["alien lazer gun"] = 700000000000,
	["police baton"] = 800000000000,
	["flaming axe"] = 1000000000000,
}

local BACKPACK_PRICES = {
	["small bag"] = 150,
	["medium bag"] = 375,
	["large bag"] = 900,
	["xl bag"] = 3150,
	["xxl bag"] = 13200,
	["superstorge"] = 36000,
	["super storage"] = 36000,
	["superstorge 2"] = 75000,
	["super storage 2"] = 75000,
	["sand safe"] = 150000,
	["sand valut"] = 350000,
	["sand vault"] = 350000,
	["superstorge 3"] = 700000,
	["super storage 3"] = 700000,
	["small canister"] = 1500000,
	["medium canister"] = 4000000,
	["large canister"] = 8000000,
	["ice cream sandwich"] = 5000000,
	["duffle bag"] = 12000000,
	["dual canister"] = 24000000,
	["empty crate"] = 7500000,
	["giant canister"] = 48000000,
	["hiking pack"] = 10000000,
	["magical fanny pack"] = 100000000,
	["candy bucket"] = 200000000,
	["humongous canister"] = 250000000,
	["giant magical fanny pack"] = 500000000,
	["bucket o"] = 250000000,
	["brief case"] = 750000000,
	["dinosaur cage"] = 330000000,
	["chest"] = 1000000000,
	["candy bag"] = 1250000000,
	["popcorn bucket"] = 5000000000,
	["golden chest"] = 1500000000,
	["giant safe"] = 2500000000,
	["egg preserver"] = 2000000000,
	["present"] = 20000000000,
	["rubix cube"] = 50000000000,
	["shield"] = 70000000000,
	["double humongous canister"] = 80000000000,
	["rainbow rock"] = 100000000000,
}

local DO_NOT_BUY = {
	[normalizeItemKey("lightning bolt")] = true,
	[normalizeItemKey("black hole")] = true,
	[normalizeItemKey("scythe")] = true,
	[normalizeItemKey("infinite")] = true,
}

local NORMALIZED_PRICES = {
	Shovel = {},
	Backpack = {},
}

for itemName, price in pairs(TOOL_PRICES) do
	NORMALIZED_PRICES.Shovel[normalizeItemKey(itemName)] = price
end

for itemName, price in pairs(BACKPACK_PRICES) do
	NORMALIZED_PRICES.Backpack[normalizeItemKey(itemName)] = price
end

local function getKnownItemInfo(category, shop)
	local prices = NORMALIZED_PRICES[category]
	if not prices or not shop then return nil, nil, false end

	-- Use only the exact selected-item label supplied by the user.
	-- Do not search every visible label: unrelated UI text caused false matches.
	local gui = playerGui:FindFirstChild("Gui")
	local upgradeShop = gui and gui:FindFirstChild("UpgradeShop")
	local nameLabel = upgradeShop and upgradeShop:FindFirstChild("ItemName")
	if not nameLabel then return nil, nil, false end

	local displayed = ""
	if nameLabel:IsA("TextLabel") or nameLabel:IsA("TextButton") then
		displayed = nameLabel.Text or ""
	else
		for _, descendant in ipairs(nameLabel:GetDescendants()) do
			if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
				if descendant.Text and descendant.Text ~= "" then
					displayed = descendant.Text
					break
				end
			end
		end
	end

	local itemKey = normalizeItemKey(displayed)
	if itemKey == "" then return nil, nil, false end

	-- Exact normalized lookup prevents e.g. "shovel" matching the wrong tool.
	if DO_NOT_BUY[itemKey] then return itemKey, nil, true end
	local price = prices[itemKey]
	if price ~= nil then return itemKey, price, false end
	return nil, nil, false
end

local function getItemCost(category, buyButton, shop)
	local itemName, listedPrice, excluded = getKnownItemInfo(category, shop)
	if excluded or not itemName then
		return nil
	end

	-- User-confirmed live price label:
	-- PlayerGui.Gui.UpgradeShop.Buy.Coins
	local gui = playerGui:FindFirstChild("Gui")
	local upgradeShop = gui and gui:FindFirstChild("UpgradeShop")
	local buyFrame = upgradeShop and upgradeShop:FindFirstChild("Buy")
	local coinsLabel = buyFrame and buyFrame:FindFirstChild("Coins")

	if coinsLabel then
		local displayedPrice
		if coinsLabel:IsA("TextLabel") or coinsLabel:IsA("TextButton") then
			displayedPrice = parseNumber(coinsLabel.Text)
		end

		if displayedPrice and displayedPrice > 0 then
			return displayedPrice
		end

		for _, child in ipairs(coinsLabel:GetDescendants()) do
			if child:IsA("TextLabel") or child:IsA("TextButton") then
				displayedPrice = parseNumber(child.Text)
				if displayedPrice and displayedPrice > 0 then
					return displayedPrice
				end
			end
		end
	end

	-- Keep the user-provided price list as a fallback if the live label
	-- is absent or does not contain a readable numeric value.
	return listedPrice
end

local function isAreaLocked(shop)
	if not shop then return false end

	for _, object in ipairs(shop:GetDescendants()) do
		if (object:IsA("TextLabel") or object:IsA("TextButton"))
			and isVisibleGui(object) then
			local message = normalizeUiText(object.Text)

			-- Example shown in the game: "Only Available at Candy Area".
			-- Treat area-restricted items as unavailable in the current area.
			if string.find(message, "onlyavailableat", 1, true)
				or string.find(message, "availableonlyat", 1, true)
				or string.find(message, "notavailableinthisarea", 1, true) then
				return true
			end
		end
	end

	return false
end

local function snapshotShopState(shop)
	local values = {}
	local valueCount = 0

	if shop then
		for _, object in ipairs(shop:GetDescendants()) do
			if (object:IsA("TextLabel") or object:IsA("TextButton"))
				and isVisibleGui(object) then
				valueCount = valueCount + 1
				values[valueCount] = object.Name .. ":" .. tostring(object.Text)
			end
		end
	end

	return table.concat(values, "|")
end

local function clickVisibleConfirmation()
	local gui = playerGui

	for _, object in ipairs(gui:GetDescendants()) do
		if object:IsA("TextButton") and isVisibleGui(object) then
			local text = normalizeUiText(object.Text)

			if text == "yes" or text == "yes!" then
				triggerGuiButton(object)
				return true
			end
		end
	end

	return false
end

local function findDirectionButton(shop, direction)
	if not shop then
		return nil
	end

	local wanted = direction == "Right"
		and {"right", "next", "forward"}
		or {"left", "previous", "prev", "back"}

	for _, object in ipairs(shop:GetDescendants()) do
		if object:IsA("GuiButton") and isVisibleGui(object) then
			local name = normalizeUiText(object.Name)
			local text = normalizeUiText(getText(object))

			for _, candidate in ipairs(wanted) do
				if name == candidate or text == candidate then
					return object
				end
			end
		end
	end

	return nil
end

local function scanAndPurchase(category, shop, buyButton, coins, allowPurchase)
	local lowestCost
	local bestState
	local seenStates = {}
	local directionButton
	local scanComplete = false
	local sawKnownItem = false

	for step = 1, 80 do
		if not runtime.active or not runtime.autoUpgrade then
			return false, lowestCost, false
		end

		shop = getUpgradeShopGui() or shop
		if not shop or not isVisibleGui(shop) then
			return false, lowestCost, false
		end

		local state = snapshotShopState(shop)
		if seenStates[state] then
			scanComplete = sawKnownItem
			break
		end
		seenStates[state] = true

		local itemName, _, excluded = getKnownItemInfo(category, shop)
		if itemName then
			sawKnownItem = true
		end
		local areaLocked = isAreaLocked(shop)
		local currentBuyButton = findBuyButton(shop)
		local currentButtonText = currentBuyButton
			and string.lower(getText(currentBuyButton)) or ""
		local alreadyOwned = string.find(currentButtonText, "equip", 1, true) ~= nil
		local cost = getItemCost(category, currentBuyButton, shop)

		if cost and cost > 0 and not excluded and not alreadyOwned and not areaLocked then
			if not lowestCost or cost < lowestCost then
				lowestCost = cost
				bestState = state
			end
			setStatus(
				"Checking " .. (category == "Shovel" and "Tools" or "Backpacks")
				.. ": " .. tostring(cost)
			)
		elseif areaLocked then
			setStatus("Skipping area-locked item: " .. tostring(itemName or "unknown item"))
		elseif excluded then
			setStatus("Skipping excluded upgrade")
		end

		-- Prefer the forward carousel control. If it does not change the
		-- selected item, try the opposite control before declaring the scan done.
		local rightButton = findDirectionButton(shop, "Right")
		local leftButton = findDirectionButton(shop, "Left")
		directionButton = rightButton or leftButton

		if not directionButton then
			-- No carousel navigation controls are visible; this is a single-item
			-- shop only if at least one known item was successfully identified.
			scanComplete = sawKnownItem
			break
		end

		local moved = false
		local buttonsToTry = {}
		local buttonCount = 0
		if rightButton then
			buttonCount = buttonCount + 1
			buttonsToTry[buttonCount] = rightButton
		end
		if leftButton and leftButton ~= rightButton then
			buttonCount = buttonCount + 1
			buttonsToTry[buttonCount] = leftButton
		end

		for buttonIndex = 1, buttonCount do
			local navButton = buttonsToTry[buttonIndex]
			if not triggerGuiButton(navButton) then
				continue
			end

			task.wait(0.35)
			local updatedShop = getUpgradeShopGui()
			if not updatedShop or not isVisibleGui(updatedShop) then
				return false, lowestCost, false
			end

			local newState = snapshotShopState(updatedShop)
			if newState ~= state then
				shop = updatedShop
				moved = true
				break
			end
		end

		if not moved then
			-- The available controls could not move the carousel. Do not
			-- claim a full scan unless we have identified at least one item.
			scanComplete = sawKnownItem
			break
		end
	end

	if not scanComplete then
		return false, lowestCost, false
	end

	-- A category can be fully scanned but have no items available in this area.
	-- Return a completed scan with no cost so the other category can still be used.
	if not lowestCost then
		return false, nil, true
	end

	if not allowPurchase then
		return false, lowestCost, true
	end

	-- Return to the exact item with the lowest known price before buying it.
	shop = getUpgradeShopGui()
	if not shop or not isVisibleGui(shop) then
		return false, lowestCost, false
	end

	local currentState = snapshotShopState(shop)
	local returnButton = findDirectionButton(shop, "Right")
		or findDirectionButton(shop, "Left")

	if currentState ~= bestState then
		if not returnButton then
			return false, lowestCost, false
		end

		local returned = false
		for _ = 1, 80 do
			if snapshotShopState(shop) == bestState then
				returned = true
				break
			end

			if not triggerGuiButton(returnButton) then
				break
			end
			task.wait(0.3)

			shop = getUpgradeShopGui()
			if not shop or not isVisibleGui(shop) then
				break
			end

			returnButton = findDirectionButton(shop, "Right")
				or findDirectionButton(shop, "Left")
			if not returnButton then
				break
			end
		end

		if not returned and snapshotShopState(shop) ~= bestState then
			return false, lowestCost, false
		end
	end

	buyButton = findBuyButton(shop)
	if not buyButton or not isVisibleGui(buyButton) then
		return false, lowestCost, false
	end

	local buttonText = string.lower(getText(buyButton))
	if string.find(buttonText, "equip", 1, true) then
		return false, lowestCost, true
	end

	local currentCoins = getPlayerCoins()
	if currentCoins == nil then
		return false, lowestCost, false
	end
	if currentCoins < lowestCost then
		return false, lowestCost, true
	end

	setStatus("Buying " .. tostring(lowestCost))
	if not triggerGuiButton(buyButton) then
		return false, lowestCost, false
	end

	task.wait(0.4)
	clickVisibleConfirmation()
	task.wait(0.7)

	return true, lowestCost, true
end

local function returnToCategoryPicker()
	local categoryFrame = getCategoryFrame()

	if categoryFrame and isVisibleGui(categoryFrame) then
		return true
	end

	local shop = getUpgradeShopGui()
	if not shop then
		return false
	end

	local backButton

	for _, object in ipairs(shop:GetDescendants()) do
		if object:IsA("GuiButton") and isVisibleGui(object) then
			local name = normalizeUiText(object.Name)
			local text = normalizeUiText(getText(object))

			if name == "back" or text == "back" then
				backButton = object
				break
			end
		end
	end

	if not backButton then
		return false
	end

	triggerGuiButton(backButton)

	for _ = 1, 25 do
		task.wait(0.15)

		categoryFrame = getCategoryFrame()
		if categoryFrame and isVisibleGui(categoryFrame) then
			return true
		end
	end

	return false
end

local function closeShopOnce()
	local categoryFrame = getCategoryFrame()
	local shop = getUpgradeShopGui()

	for _, panel in ipairs({shop, categoryFrame}) do
		if panel and panel.Parent and panel.Visible then
			local closeButton

			for _, object in ipairs(panel:GetDescendants()) do
				if object:IsA("GuiButton") and isVisibleGui(object) then
					local name = normalizeUiText(object.Name)
					local text = normalizeUiText(getText(object))

					if name == "close"
						or text == "x"
						or text == "×"
						or text == "✕" then
						closeButton = object
						break
					end
				end
			end

			if closeButton then
				triggerGuiButton(closeButton)
				task.wait(0.3)
			end

			-- Only hide the discovered shop panel after both categories
			-- have already been checked successfully.
			if panel.Parent and panel.Visible then
				panel.Visible = false
			end
		end
	end

	shop = getUpgradeShopGui()
	categoryFrame = getCategoryFrame()

	return not (shop and shop.Visible)
		and not (categoryFrame and categoryFrame.Visible)
end

-- Category scan and purchase

local function openCategoryAndScan(category, coins, allowPurchase)
	local categoryFrame = getCategoryFrame()
	local shop = getUpgradeShopGui()

	if categoryFrame and isVisibleGui(categoryFrame) then
		shop = nil
	end

	if not (shop and isVisibleGui(shop)) then
		if not categoryFrame or not isVisibleGui(categoryFrame) then
			setStatus("Category selector not found")
			return false, nil, false, "Category selector not found"
		end

		local categoryButton = findCategoryButton(category, categoryFrame)

		if not categoryButton then
			setStatus(
				"Cannot find " ..
				(category == "Shovel" and "Tools" or "Backpacks") ..
				" button"
			)
			return false, nil, false, "Could not find the category button"
		end

		setStatus(
			"Opening " ..
			(category == "Shovel" and "Tools" or "Backpacks")
		)

		if not triggerGuiButton(categoryButton) then
			setStatus("Could not activate category")
			return false, nil, false, "Category button activation failed"
		end

		local opened = false

		for _ = 1, 30 do
			if not runtime.active or not runtime.autoUpgrade then
				break
			end

			task.wait(0.15)

			categoryFrame = getCategoryFrame()
			shop = getUpgradeShopGui()

			local exactGui = playerGui:FindFirstChild("Gui")
			local exactShop = exactGui and exactGui:FindFirstChild("UpgradeShop")
			local selectedName = exactShop and exactShop:FindFirstChild("ItemName")
			local buyContainer = exactShop and exactShop:FindFirstChild("Buy")
			local buyPrice = buyContainer and buyContainer:FindFirstChild("Coins")
			local itemNameVisible = selectedName and isVisibleGui(selectedName)
			local buyPriceVisible = buyPrice and isVisibleGui(buyPrice)
			local itemPanelVisible = exactShop and isVisibleGui(exactShop)
				and (itemNameVisible or buyPriceVisible)
			if itemPanelVisible then
				opened = true
				break
			end
		end

		if not opened then
			setStatus("Shop panel did not open")
			return false, nil, false,
				"Category click did not open a panel with a Buy button"
		end
	end

	shop = getUpgradeShopGui()
	if not shop or not isVisibleGui(shop) then
		return false, nil, false, "Upgrade panel was not detected after category selection"
	end

	local buyButton = findBuyButton(shop)

	if not buyButton then
		setStatus("Buy button not found")
		return false, nil, false, "Upgrade panel detected, but its Buy button was not found"
	end

	local bought, lowestCost, complete =
		scanAndPurchase(category, shop, buyButton, coins, allowPurchase)

	if category == "Backpack" then
		runtime.minBpCost = lowestCost
	else
		runtime.minShCost = lowestCost
	end

	local detail
	if not complete then
		detail = "Upgrade panel opened, but item scanning did not complete or no listed price matched"
	end
	return bought, lowestCost, complete, detail
end

local function scanBothCategoriesAndPurchase()
	local categories = {"Shovel", "Backpack"}

	if runtime.lastUpgradeCategory == "Shovel" then
		categories = {"Backpack", "Shovel"}
	end

	local costs = {}

	-- First inspect both categories without purchasing or closing anything.
	for index, category in ipairs(categories) do
		runtime.phase = "scan category " .. tostring(category) .. " setup"
		if not runtime.active or not runtime.autoUpgrade then
			return false, false, "Automation stopped"
		end

		runtime.phase = "scan category " .. tostring(category) .. " detect panels"
		local shop = getUpgradeShopGui()
		local picker = getCategoryFrame()

		if shop and isVisibleGui(shop)
			and not (picker and isVisibleGui(picker)) then
			if not returnToCategoryPicker() then
				return false, false, "Could not return to category selector"
			end
		end

		runtime.phase = "scan category " .. tostring(category) .. " open and read items"
		local _, cost, complete, detail =
			openCategoryAndScan(category, nil, false)

		if not complete then
			local categoryName = category == "Shovel" and "Tools" or "Backpacks"
			return false, false,
				categoryName .. " check failed: " ..
				tostring(detail or "Item scanning did not complete")
		end

		-- nil means every recognized item in this category was unavailable
		-- (for example, locked to another area); continue with the other category.
		if cost then
			costs[category] = cost
		end

		if index < #categories then
			runtime.phase = "scan category " .. tostring(category) .. " return to selector"
			if not returnToCategoryPicker() then
				return false, false, "Could not switch categories"
			end
		end
	end

	-- Both prices must be known before making a purchase decision.
	local backpackCost = costs.Backpack
	local shovelCost = costs.Shovel

	if not backpackCost and not shovelCost then
		return false, true, "No available upgrades in this area"
	end

	-- Read the balance again after both price checks.
	runtime.phase = "scan both categories read final coin balance"
	local currentCoins = getPlayerCoins()

	if currentCoins == nil then
		return false, false, "Could not read current coin balance"
	end

	local backpackAffordable = backpackCost ~= nil and currentCoins >= backpackCost
	local shovelAffordable = shovelCost ~= nil and currentCoins >= shovelCost

	setStatus(
		"Both checked | Coins: " .. tostring(currentCoins) ..
		" | Backpack: " .. tostring(backpackCost) ..
		" | Tools: " .. tostring(shovelCost)
	)

	if not backpackAffordable and not shovelAffordable then
		return false, true, "Neither upgrade is affordable"
	end

	local selectedCategory

	if backpackAffordable and shovelAffordable then
		selectedCategory = backpackCost <= shovelCost
			and "Backpack"
			or "Shovel"
	elseif backpackAffordable then
		selectedCategory = "Backpack"
	else
		selectedCategory = "Shovel"
	end

	runtime.phase = "scan both categories prepare purchase"
	if not returnToCategoryPicker() then
		return false, false, "Could not return to selector for purchase"
	end

	-- Re-open the selected category and purchase only after both checks.
	local bought = openCategoryAndScan(
		selectedCategory,
		currentCoins,
		true
	)

	runtime.lastUpgradeCategory = selectedCategory

	if bought then
		return true, true, "Purchased " .. selectedCategory
	end

	return false, true, "Both checked; purchase was not confirmed"
end

-- Main automation loop

task.spawn(function()
	while runtime.active
		and _G.SandHubRuntime == runtime
		and screenGui.Parent do

		local okTick, tickError = pcall(function()
			runtime.phase = "main loop"
			local now = os.clock()
			local root = getRootPart()

			if not root then
				setStatus("Waiting for character...")
				return
			end

			-- AUTO DIG keeps one mouse-down state active; it never loops clicks.
			if runtime.autoDig and not runtime.autoDigInputMode then
				if not holdAutoDigInput() then
					runtime.autoDig = false
					setStatus("Auto Dig input was lost")
				end
			end

			-- AUTO SELL

			if runtime.autoSell
				and not runtime.busy
				and now >= runtime.sellCooldownUntil then

				if isBackpackFull() then
					runtime.busy = true

					local previousCFrame = root.CFrame
					local sellCFrame, sellInstance =
						findNearestWorkspaceHut("SellHut", root.Position)

					if sellCFrame then
						setStatus("Selling")
						moveToCFrame(sellCFrame, sellInstance, true)

						local startTime = os.clock()

						while runtime.active
							and isBackpackFull()
							and os.clock() - startTime < 3 do

							zeroCharacterVelocities(
								player.Character,
								getRootPart()
							)

							fireTouchOnce(sellInstance)
							task.wait(0.35)
						end

						setStatus("Returning")
						moveToCFrame(previousCFrame, nil, false)

						runtime.sellCooldownUntil = os.clock() + 3
					else
						setStatus("SellHut not found")
						runtime.sellCooldownUntil = os.clock() + 2
					end

					runtime.busy = false
				else
					setStatus("Auto Sell: Ready")
				end
			end

			-- AUTO UPGRADE

			if runtime.autoUpgrade
				and not runtime.busy
				and now >= runtime.upgradeCooldownUntil then

				runtime.phase = "read coins"
				local coins = getPlayerCoins()

				if coins == nil then
					setStatus("Cannot read coins - shop kept open")
					runtime.upgradeCooldownUntil = os.clock() + 2
					return
				end

				runtime.busy = true

				local previousCFrame = root.CFrame
				local hutCFrame, hutInstance =
					findNearestWorkspaceHut("UpgradeHut", root.Position)

				if not hutCFrame then
					setStatus("UpgradeHut not found")
					runtime.upgradeCooldownUntil = os.clock() + 2
					runtime.busy = false
					return
				end

				runtime.phase = "travel to upgrade shop"
				setStatus("Going to upgrade shop")
				moveToCFrame(hutCFrame, hutInstance, true)

				-- Wait for the category picker or shop to appear.
				local shopOpened = false

				for _ = 1, 20 do
					if not runtime.active or not runtime.autoUpgrade then
						break
					end

					local picker = getCategoryFrame()
					local shop = getUpgradeShopGui()

					if (picker and isVisibleGui(picker))
						or (shop and isVisibleGui(shop)) then
						shopOpened = true
						break
					end

					zeroCharacterVelocities(
						player.Character,
						getRootPart()
					)

					fireTouchOnce(hutInstance)
					task.wait(0.25)
				end

				if not shopOpened then
					setStatus("Upgrade shop did not open")
					runtime.upgradeCooldownUntil = os.clock() + 2
					runtime.busy = false
					return
				end

				runtime.phase = "scan both categories"
				local bought, bothChecked, result =
					scanBothCategoriesAndPurchase()

				if bothChecked then
					-- Close only after both prices and the coin balance
					-- were successfully read.
					closeShopOnce()
					task.wait(0.25)
					closeShopOnce()

					setStatus(result)
					moveToCFrame(previousCFrame, nil, false)

					runtime.upgradeCooldownUntil = bought
						and (os.clock() + 1.5)
						or (os.clock() + 5)
				else
					-- Do not close the shop if any check failed.
					setStatus(result .. " - keeping shop open")
					runtime.upgradeCooldownUntil = os.clock() + 1
				end

				runtime.busy = false
			end

			if not runtime.busy
				and not runtime.autoSell
				and not runtime.autoUpgrade
				and not runtime.autoDig then
				setStatus("Idle")
			end
		end)

		if not okTick then
			runtime.busy = false
			setStatus("Error in " .. tostring(runtime.phase) .. ": " .. tostring(tickError))
		end

		task.wait(0.25)
	end

	releaseAutoDigInput()
end)
