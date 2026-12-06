local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local VirtualInputManager = game:GetService("VirtualInputManager")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function getUiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	local okCore = pcall(function()
		return CoreGui.Name
	end)
	if okCore then
		return CoreGui
	end
	return playerGui
end

local uiParent = getUiParent()

for _, parent in ipairs({ uiParent, playerGui, CoreGui }) do
	pcall(function()
		local old = parent:FindFirstChild("SandHubUI")
		if old then
			old:Destroy()
		end
	end)
end

local state = {
	autoSell = false,
	autoUpgrade = false,
	autoRebirth = false,
	busy = false,
	wasFull = false,
	returnCFrame = nil,
	lastUpgradeCheck = 0,
}

local UPGRADE_INDICES = { 184, 197, 170, 162, 145, 48, 136, 52, 241, 120, 12, 76, 104 }
local SELL_INDICES = { 26, 161, 146, 119, 190, 187, 240, 87, 135, 50, 169, 132, 53 }

-- Build UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = uiParent

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.fromOffset(265, 225)
mainFrame.Position = UDim2.fromOffset(24, 110)
mainFrame.BackgroundColor3 = Color3.fromRGB(18, 21, 28)
mainFrame.BorderSizePixel = 0
mainFrame.Parent = screenGui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 10)
mainCorner.Parent = mainFrame

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(48, 56, 72)
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(25, 30, 40)
header.BorderSizePixel = 0
header.Parent = mainFrame

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 10)
headerCorner.Parent = header

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -80, 1, 0)
titleLabel.Position = UDim2.fromOffset(14, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "SAND AUTO HUB"
titleLabel.TextColor3 = Color3.fromRGB(240, 244, 250)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 13
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(26, 26)
minBtn.Position = UDim2.new(1, -62, 0.5, -13)
minBtn.BackgroundColor3 = Color3.fromRGB(42, 49, 64)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.fromRGB(220, 226, 235)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 15
minBtn.Parent = header

local minCorner = Instance.new("UICorner")
minCorner.CornerRadius = UDim.new(0, 6)
minCorner.Parent = minBtn

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(26, 26)
closeBtn.Position = UDim2.new(1, -32, 0.5, -13)
closeBtn.BackgroundColor3 = Color3.fromRGB(165, 52, 58)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = header

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = closeBtn

do
	local dragging = false
	local dragInput, dragStart, startPos

	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = mainFrame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	header.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			local delta = input.Position - dragStart
			mainFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local body = Instance.new("Frame")
body.Name = "Body"
body.Size = UDim2.new(1, 0, 1, -38)
body.Position = UDim2.fromOffset(0, 38)
body.BackgroundTransparency = 1
body.Parent = mainFrame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -24, 0, 22)
statusLabel.Position = UDim2.fromOffset(12, 8)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Status: Ready"
statusLabel.TextColor3 = Color3.fromRGB(145, 215, 175)
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusLabel.Parent = body

local function setStatus(msg, color)
	if statusLabel and statusLabel.Parent then
		statusLabel.Text = "Status: " .. tostring(msg)
		statusLabel.TextColor3 = color or Color3.fromRGB(190, 200, 216)
	end
end

local function makeToggle(name, textOff, yOffset, key)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.new(1, -24, 0, 36)
	btn.Position = UDim2.fromOffset(12, yOffset)
	btn.BackgroundColor3 = Color3.fromRGB(34, 40, 52)
	btn.Text = textOff .. ": OFF"
	btn.TextColor3 = Color3.fromRGB(225, 230, 238)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.Parent = body

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(58, 68, 86)
	stroke.Thickness = 1
	stroke.Parent = btn

	btn.MouseButton1Click:Connect(function()
		state[key] = not state[key]
		if key == "autoSell" and not state.autoSell then
			state.wasFull = false
			state.returnCFrame = nil
		elseif key == "autoUpgrade" and state.autoUpgrade then
			state.lastUpgradeCheck = 0
		end
		if state[key] then
			btn.Text = textOff .. ": ON"
			btn.BackgroundColor3 = Color3.fromRGB(36, 128, 82)
			stroke.Color = Color3.fromRGB(72, 185, 125)
			setStatus(textOff .. " enabled", Color3.fromRGB(130, 225, 170))
		else
			btn.Text = textOff .. ": OFF"
			btn.BackgroundColor3 = Color3.fromRGB(34, 40, 52)
			stroke.Color = Color3.fromRGB(58, 68, 86)
			setStatus(textOff .. " disabled", Color3.fromRGB(190, 200, 216))
		end
	end)

	return btn
end

makeToggle("AutoSellBtn", "Auto Sell", 36, "autoSell")
makeToggle("AutoUpgradeBtn", "Auto Upgrade", 80, "autoUpgrade")
makeToggle("AutoRebirthBtn", "Auto Rebirth", 124, "autoRebirth")

local minimized = false
minBtn.MouseButton1Click:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	mainFrame.Size = minimized and UDim2.fromOffset(265, 38) or UDim2.fromOffset(265, 225)
	minBtn.Text = minimized and "+" or "-"
end)

-- Helpers
local function getCharacterParts()
	local char = player.Character
	if not char then
		return nil, nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	return root, humanoid
end

local function unanchorCharacter()
	local root = getCharacterParts()
	if root and root.Anchored then
		root.Anchored = false
	end
end

local function extractCFrame(inst, extraY)
	extraY = extraY or 4
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.CFrame + Vector3.new(0, (inst.Size.Y * 0.5) + extraY, 0)
	elseif inst:IsA("Model") then
		return inst:GetPivot() + Vector3.new(0, extraY, 0)
	end
	return nil
end

local function getCurrentAreaName()
	local root = getCharacterParts()
	local islandsFolder = ReplicatedStorage:FindFirstChild("Islands")
	if not root or not islandsFolder then
		return nil
	end

	local bestName = nil
	local bestDist = math.huge

	for _, island in ipairs(islandsFolder:GetChildren()) do
		local pos = nil
		if island:IsA("BasePart") then
			pos = island.Position
		elseif island:IsA("Model") then
			pos = island:GetPivot().Position
		elseif island:IsA("ObjectValue") and island.Value then
			if island.Value:IsA("BasePart") then
				pos = island.Value.Position
			elseif island.Value:IsA("Model") then
				pos = island.Value:GetPivot().Position
			end
		end

		if pos then
			local dist = (root.Position - pos).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestName = island.Name
			end
		end
	end

	return bestName
end

local function getNearestCandidate(candidates, referencePos)
	local bestCF = nil
	local bestDist = math.huge

	for _, obj in ipairs(candidates) do
		local cf = extractCFrame(obj, 4)
		if cf then
			local dist = (cf.Position - referencePos).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestCF = cf
			end
		end
	end

	return bestCF
end

local function getMatchingSellCFrame(originPos)
	local children = workspace:GetChildren()
	local candidates = {}

	for _, idx in ipairs(SELL_INDICES) do
		local entry = children[idx]
		if entry then
			local shopBase = entry:FindFirstChild("ShopBase", true) or entry:FindFirstChild("SellHut", true)
			if shopBase then
				table.insert(candidates, shopBase)
			elseif entry:IsA("BasePart") or entry:IsA("Model") then
				table.insert(candidates, entry)
			end
		end
	end

	local sellHut = workspace:FindFirstChild("SellHut", true)
	if sellHut then
		table.insert(candidates, sellHut)
	end

	return getNearestCandidate(candidates, originPos)
end

local function getMatchingUpgradeCFrame(originPos)
	local children = workspace:GetChildren()
	local candidates = {}

	for _, idx in ipairs(UPGRADE_INDICES) do
		local entry = children[idx]
		if entry then
			local hut = entry:FindFirstChild("UpgradeHut", true)
			if hut then
				table.insert(candidates, hut)
			elseif entry:IsA("BasePart") or entry:IsA("Model") then
				table.insert(candidates, entry)
			end
		end
	end

	local hut = workspace:FindFirstChild("UpgradeHut", true)
	if hut then
		table.insert(candidates, hut)
	end

	return getNearestCandidate(candidates, originPos)
end

local function safeTeleport(cf)
	local root, humanoid = getCharacterParts()
	if not root or not cf then
		return
	end

	if humanoid then
		humanoid.Sit = false
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end

	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = cf + Vector3.new(0, 1.5, 0)

	task.wait(0.12)

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = false
end

local function isBackpackFull()
	local gui = playerGui:FindFirstChild("Gui")
	local popups = gui and gui:FindFirstChild("Popups")
	local fullPopup = popups and popups:FindFirstChild("BackpackFull")
	return fullPopup and fullPopup:IsA("GuiObject") and fullPopup.Visible or false
end

local function findClickableTarget(guiObj)
	if not guiObj then
		return nil
	end
	if guiObj:IsA("GuiButton") then
		return guiObj
	end
	local childBtn = guiObj:FindFirstChildWhichIsA("GuiButton", true)
	if childBtn then
		return childBtn
	end
	return guiObj
end

local function realClick(guiObj)
	local target = findClickableTarget(guiObj)
	if not target then
		return false
	end

	local signals = { "TouchTap", "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }

	if typeof(firesignal) == "function" then
		for _, sigName in ipairs(signals) do
			pcall(function()
				if target[sigName] then
					firesignal(target[sigName])
				end
			end)
		end
	end

	if typeof(getconnections) == "function" then
		for _, sigName in ipairs(signals) do
			pcall(function()
				for _, conn in ipairs(getconnections(target[sigName])) do
					conn:Fire()
				end
			end)
		end
	end

	if target:IsA("GuiObject") and VirtualInputManager then
		local pos = target.AbsolutePosition
		local size = target.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			local clickX = pos.X + (size.X * 0.5)
			local clickY = pos.Y + (size.Y * 0.5)

			pcall(function()
				VirtualInputManager:SendTouchEvent(1, 0, clickX, clickY)
				task.wait(0.05)
				VirtualInputManager:SendTouchEvent(1, 2, clickX, clickY)
			end)

			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(clickX, clickY, 0, true, game, 1)
				task.wait(0.05)
				VirtualInputManager:SendMouseButtonEvent(clickX, clickY, 0, false, game, 1)
			end)
		end
	end

	return true
end

local function parseNumber(text)
	if type(text) ~= "string" then
		return nil
	end
	local cleaned = string.gsub(text, "[^%d%.]", "")
	return tonumber(cleaned)
end

local function extractCoinsFromGui(rootGui)
	local buttons = rootGui and rootGui:FindFirstChild("Buttons")
	local coinsObj = buttons and buttons:FindFirstChild("Coins")
	if not coinsObj then
		return nil
	end
	if coinsObj:IsA("TextLabel") or coinsObj:IsA("TextButton") then
		return parseNumber(coinsObj.Text)
	end
	for _, desc in ipairs(coinsObj:GetDescendants()) do
		if desc:IsA("TextLabel") or desc:IsA("TextButton") then
			local n = parseNumber(desc.Text)
			if n then
				return n
			end
		end
	end
	return nil
end

local function getPlayerCoins()
	local fromPg = extractCoinsFromGui(playerGui:FindFirstChild("Gui"))
	if fromPg then
		return fromPg
	end

	local fromSg = extractCoinsFromGui(StarterGui:FindFirstChild("Gui"))
	if fromSg then
		return fromSg
	end

	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, statName in ipairs({ "Coins", "Coin", "Money", "Cash" }) do
			local v = ls:FindFirstChild(statName)
			if v and v:IsA("ValueBase") and tonumber(v.Value) then
				return tonumber(v.Value)
			end
		end
	end

	return nil
end

local function getItemPrice(item)
	if not item then
		return nil
	end
	for _, attrName in ipairs({ "Price", "Cost", "Coins", "Amount" }) do
		local attr = item:GetAttribute(attrName)
		if tonumber(attr) and tonumber(attr) > 0 then
			return tonumber(attr)
		end
	end
	for _, desc in ipairs(item:GetDescendants()) do
		if desc:IsA("NumberValue") or desc:IsA("IntValue") then
			local n = string.lower(desc.Name)
			if (string.find(n, "price") or string.find(n, "cost") or string.find(n, "coin") or string.find(n, "amount")) and tonumber(desc.Value) and tonumber(desc.Value) > 0 then
				return tonumber(desc.Value)
			end
		elseif desc:IsA("TextLabel") or desc:IsA("TextButton") then
			local n = string.lower(desc.Name)
			if string.find(n, "price") or string.find(n, "cost") or string.find(n, "coin") or string.find(n, "amount") then
				local val = parseNumber(desc.Text)
				if val and val > 0 then
					return val
				end
			end
		end
	end
	return nil
end

-- Checks ReplicatedStorage folder first so we only open/teleport when coins cover an item in that folder
local function canAffordFolderItem(folderName, coins)
	if not coins or coins <= 0 then
		return false
	end
	local folder = ReplicatedStorage:FindFirstChild(folderName)
	if not folder then
		-- If folder isn't present in ReplicatedStorage, do not assume affordable
		return false
	end

	local foundAnyPrice = false
	for _, item in ipairs(folder:GetChildren()) do
		local price = getItemPrice(item)
		if price and price > 0 then
			foundAnyPrice = true
			if coins >= price then
				return true
			end
		end
	end

	-- If items have no price values exposed in ReplicatedStorage, return false rather than guessing
	return not foundAnyPrice and false or false
end

local function isBuyButtonEquipped(buyBtn)
	if not buyBtn then
		return false
	end
	if buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton") then
		if string.find(string.lower(buyBtn.Text), "equip") then
			return true
		end
	end
	for _, desc in ipairs(buyBtn:GetDescendants()) do
		if desc:IsA("TextLabel") or desc:IsA("TextButton") then
			if string.find(string.lower(desc.Text), "equip") then
				return true
			end
		end
	end
	return false
end

local function getUpgradeCost(buyBtn)
	if not buyBtn or isBuyButtonEquipped(buyBtn) then
		return nil
	end

	for _, name in ipairs({ "Amount", "Coins", "Price", "Cost" }) do
		local named = buyBtn:FindFirstChild(name, true)
		if named and (named:IsA("TextLabel") or named:IsA("TextButton")) then
			local n = parseNumber(named.Text)
			if n and n > 0 then
				return n
			end
		end
	end

	if buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton") then
		local n = parseNumber(buyBtn.Text)
		if n and n > 0 then
			return n
		end
	end

	for _, desc in ipairs(buyBtn:GetDescendants()) do
		if desc:IsA("TextLabel") or desc:IsA("TextButton") then
			local n = parseNumber(desc.Text)
			if n and n > 0 then
				return n
			end
		end
	end

	return nil
end

local function getShopSnapshot(upgradeShop, buyBtn)
	local parts = {}
	if buyBtn then
		if buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton") then
			table.insert(parts, tostring(buyBtn.Text))
		end
		for _, desc in ipairs(buyBtn:GetDescendants()) do
			if desc:IsA("TextLabel") or desc:IsA("TextButton") then
				table.insert(parts, tostring(desc.Text))
			end
		end
	end
	if upgradeShop then
		for _, desc in ipairs(upgradeShop:GetDescendants()) do
			if desc:IsA("TextLabel") then
				table.insert(parts, tostring(desc.Text))
			end
		end
	end
	return table.concat(parts, "|")
end

local function waitForShopChange(upgradeShop, buyBtn, prevSnap, timeout)
	timeout = timeout or 1.2
	local elapsed = 0
	while elapsed < timeout do
		task.wait(0.1)
		elapsed += 0.1
		if getShopSnapshot(upgradeShop, buyBtn) ~= prevSnap then
			break
		end
	end
	task.wait(0.4)
end

local function closeShopIfOpen(gui)
	local upgradeShop = gui and gui:FindFirstChild("UpgradeShop")
	if upgradeShop and upgradeShop:IsA("GuiObject") and upgradeShop.Visible then
		for _, desc in ipairs(upgradeShop:GetDescendants()) do
			if desc:IsA("GuiButton") then
				local n = string.lower(desc.Name)
				local t = string.lower(desc.Text)
				if n == "back" or n == "close" or n == "x" or t == "back" or t == "x" then
					realClick(desc)
					break
				end
			end
		end
	end
end

local function scanDirectionAndBuy(upgradeShop, buyBtn, dirBtn, maxSteps)
	if not dirBtn then
		return false
	end

	for _ = 1, maxSteps do
		local coins = getPlayerCoins()
		local equipped = isBuyButtonEquipped(buyBtn)
		local cost = getUpgradeCost(buyBtn)

		if not equipped and cost and cost > 0 and coins and coins >= cost and buyBtn.Visible then
			setStatus("Buying (" .. tostring(cost) .. ")", Color3.fromRGB(130, 225, 170))
			task.wait(0.3)
			realClick(buyBtn)
			task.wait(0.55)
			return true
		end

		local prevSnap = getShopSnapshot(upgradeShop, buyBtn)
		setStatus("Tapping " .. dirBtn.Name .. "...", Color3.fromRGB(145, 195, 255))
		realClick(dirBtn)
		waitForShopChange(upgradeShop, buyBtn, prevSnap, 1.1)

		if getShopSnapshot(upgradeShop, buyBtn) == prevSnap then
			break
		end
	end

	return false
end

local function openExactCategoryAndBuy(categoryName)
	local gui = playerGui:FindFirstChild("Gui")
	if not gui then
		return false
	end

	local catFolder = gui:FindFirstChild("SelectUpgradeCategory")
	local catBtn = catFolder and catFolder:FindFirstChild(categoryName)
	local upgradeShop = gui:FindFirstChild("UpgradeShop")
	local buyBtn = upgradeShop and upgradeShop:FindFirstChild("Buy")
	local leftBtn = upgradeShop and upgradeShop:FindFirstChild("Left")
	local rightBtn = upgradeShop and upgradeShop:FindFirstChild("Right")

	if not buyBtn then
		return false
	end

	setStatus("Opening " .. categoryName, Color3.fromRGB(145, 195, 255))
	local prevSnap = getShopSnapshot(upgradeShop, buyBtn)
	if catBtn then
		realClick(catBtn)
		waitForShopChange(upgradeShop, buyBtn, prevSnap, 1.2)
	end

	local bought = scanDirectionAndBuy(upgradeShop, buyBtn, rightBtn, 15)
	if not bought then
		bought = scanDirectionAndBuy(upgradeShop, buyBtn, leftBtn, 15)
	end

	closeShopIfOpen(gui)
	return bought
end

local function tryAutoRebirth()
	local pgGui = playerGui:FindFirstChild("Gui")
	local sgGui = StarterGui:FindFirstChild("Gui")

	local btn = (pgGui and pgGui:FindFirstChild("Buttons") and pgGui.Buttons:FindFirstChild("Rebirth"))
		or (sgGui and sgGui:FindFirstChild("Buttons") and sgGui.Buttons:FindFirstChild("Rebirth"))

	local confirmBtn = (pgGui and pgGui:FindFirstChild("Rebirth") and pgGui.Rebirth:FindFirstChild("Rebirth"))
		or (sgGui and sgGui:FindFirstChild("Rebirth") and sgGui.Rebirth:FindFirstChild("Rebirth"))

	if btn and btn:IsA("GuiObject") and btn.Visible then
		realClick(btn)
		task.wait(0.25)
		if confirmBtn and confirmBtn:IsA("GuiObject") and confirmBtn.Visible then
			realClick(confirmBtn)
		end
		setStatus("Triggered Rebirth", Color3.fromRGB(165, 195, 255))
	end
end

closeBtn.MouseButton1Click:Connect(function()
	state.autoSell = false
	state.autoUpgrade = false
	state.autoRebirth = false
	state.wasFull = false
	state.returnCFrame = nil
	unanchorCharacter()
	screenGui:Destroy()
end)

task.spawn(function()
	while screenGui.Parent do
		pcall(function()
			local root = getCharacterParts()
			local areaName = getCurrentAreaName()

			if state.autoSell and root then
				local fullNow = isBackpackFull()

				if fullNow and not state.wasFull and not state.busy then
					state.busy = true
					state.wasFull = true
					state.returnCFrame = root.CFrame + Vector3.new(0, 2, 0)

					local sellCF = getMatchingSellCFrame(root.Position)
					if sellCF then
						setStatus("Selling (" .. (areaName or "Area") .. ")", Color3.fromRGB(245, 195, 95))
						safeTeleport(sellCF)
					else
						setStatus("Sell spot not found", Color3.fromRGB(235, 110, 110))
						state.busy = false
					end

				elseif fullNow and state.wasFull then
					setStatus("Selling in progress...", Color3.fromRGB(245, 195, 95))

				elseif not fullNow and state.wasFull then
					state.wasFull = false
					if state.returnCFrame then
						setStatus("Returning to sand spot", Color3.fromRGB(130, 225, 170))
						safeTeleport(state.returnCFrame)
						state.returnCFrame = nil
					end
					task.wait(0.35)
					state.busy = false
				end
			end

			if state.autoUpgrade and root and not state.busy and not state.wasFull then
				local now = os.clock()
				if (now - state.lastUpgradeCheck) >= 15 then
					local coins = getPlayerCoins()
					local wantBackpack = canAffordFolderItem("Backpacks", coins)
					local wantShovel = canAffordFolderItem("Shovels", coins)

					-- Only teleport to UpgradeHut if coins cover an item in Backpacks or Shovels
					if wantBackpack or wantShovel then
						state.lastUpgradeCheck = now
						state.busy = true
						local prevCF = root.CFrame + Vector3.new(0, 2, 0)
						local hutCF = getMatchingUpgradeCFrame(root.Position)

						if hutCF then
							setStatus("UpgradeHut (" .. (areaName or "Area") .. ")", Color3.fromRGB(145, 195, 255))
							safeTeleport(hutCF)
							task.wait(0.45)

							local boughtAny = false
							if wantBackpack and canAffordFolderItem("Backpacks", getPlayerCoins()) then
								if openExactCategoryAndBuy("Backpack") then
									boughtAny = true
								end
								task.wait(0.35)
							end

							if wantShovel and canAffordFolderItem("Shovels", getPlayerCoins()) then
								if openExactCategoryAndBuy("Shovel") then
									boughtAny = true
								end
								task.wait(0.35)
							end

							setStatus("Returning to spot", Color3.fromRGB(130, 225, 170))
							safeTeleport(prevCF)
							task.wait(0.35)
							if boughtAny then
								state.lastUpgradeCheck = 0
							end
						end

						state.busy = false
					end
				end
			end

			if state.autoRebirth and not state.busy then
				tryAutoRebirth()
			end

			if not state.busy then
				if state.autoSell or state.autoUpgrade or state.autoRebirth then
					setStatus("Active" .. (areaName and (" (" .. areaName .. ")") or ""), Color3.fromRGB(130, 225, 170))
				else
					setStatus("Idle" .. (areaName and (" (" .. areaName .. ")") or ""), Color3.fromRGB(190, 200, 216))
				end
			end
		end)
		task.wait(0.25)
	end
end)
