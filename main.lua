local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
if not player then
	repeat
		task.wait(0.1)
		player = Players.LocalPlayer
	until player
end

local playerGui = player:WaitForChild("PlayerGui")

local function resolveUiParent()
	local hui = nil
	pcall(function()
		if typeof(gethui) == "function" then
			local g = gethui()
			if typeof(g) == "Instance" then
				hui = g
			end
		end
	end)
	if hui then
		return hui
	end
	local coreOk = false
	pcall(function()
		if CoreGui and CoreGui.Name then
			coreOk = true
		end
	end)
	if coreOk then
		return CoreGui
	end
	return playerGui
end

local uiParent = resolveUiParent()

if _G.SandHubRuntime then
	pcall(function()
		_G.SandHubRuntime.active = false
	end)
end

for _, container in ipairs({ uiParent, playerGui, CoreGui }) do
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
	active = true,
	tag = sessionTag,
	autoSell = false,
	autoUpgrade = false,
	busy = false,
	sellCooldownUntil = 0,
	upgradeCooldownUntil = 0,
	minBpCost = nil,
	minShCost = nil,
}
_G.SandHubRuntime = runtime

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
minBtn.AutoButtonColor = true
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
closeBtn.AutoButtonColor = true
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
statusLabel.Text = "Status: v16 Ready"
statusLabel.TextColor3 = Color3.fromRGB(140, 220, 170)
statusLabel.Font = Enum.Font.GothamMedium
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.ZIndex = 4
statusLabel.Parent = bodyFrame

local function setStatus(text)
	if statusLabel and statusLabel.Parent and runtime.active and _G.SandHubRuntime == runtime then
		statusLabel.Text = "Status: " .. tostring(text)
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
	btn.AutoButtonColor = true
	btn.Active = true
	btn.ZIndex = 6
	btn.Parent = bodyFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local lastPress = 0
	local function handleToggle()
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
			end
		end

		local isOn = runtime[stateKey]
		btn.Text = labelText .. (isOn and ": ON" or ": OFF")
		btn.BackgroundColor3 = isOn and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
		setStatus((runtime.autoSell or runtime.autoUpgrade) and "Active" or "Idle")
	end

	btn.MouseButton1Click:Connect(handleToggle)
	btn.Activated:Connect(handleToggle)
end

createToggle("Auto Sell", 30, "autoSell")
createToggle("Auto Upgrade", 74, "autoUpgrade")

local isMinimized = false
minBtn.MouseButton1Click:Connect(function()
	isMinimized = not isMinimized
	bodyFrame.Visible = not isMinimized
	mainFrame.Size = isMinimized and UDim2.fromOffset(245, 34) or UDim2.fromOffset(245, 172)
	minBtn.Text = isMinimized and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	runtime.active = false
	runtime.autoSell = false
	runtime.autoUpgrade = false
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

do
	local dragging = false
	local dragStart = nil
	local frameStart = nil
	titleBar.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			frameStart = mainFrame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local delta = inp.Position - dragStart
			mainFrame.Position = UDim2.new(
				frameStart.X.Scale,
				frameStart.X.Offset + delta.X,
				frameStart.Y.Scale,
				frameStart.Y.Offset + delta.Y
			)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local function parseNumber(raw)
	if type(raw) ~= "string" then
		return nil
	end
	local lower = string.lower(raw)
	local multiplier = 1
	if string.find(lower, "k", 1, true) then
		multiplier = 1e3
	elseif string.find(lower, "m", 1, true) then
		multiplier = 1e6
	elseif string.find(lower, "b", 1, true) then
		multiplier = 1e9
	elseif string.find(lower, "t", 1, true) then
		multiplier = 1e12
	elseif string.find(lower, "qa", 1, true) then
		multiplier = 1e15
	elseif string.find(lower, "qi", 1, true) then
		multiplier = 1e18
	end
	local cleaned = string.gsub(raw, "[^%d%.]", "")
	local num = tonumber(cleaned)
	return num and (num * multiplier) or nil
end

local function getMainGui()
	return playerGui:FindFirstChild("Gui") or StarterGui:FindFirstChild("Gui")
end

local function getPlayerCoins()
	local g = getMainGui()
	if g then
		local buttons = g:FindFirstChild("Buttons")
		local coinsNode = buttons and buttons:FindFirstChild("Coins")
		if coinsNode then
			if (coinsNode:IsA("TextLabel") or coinsNode:IsA("TextButton")) and coinsNode.Visible then
				local n = parseNumber(coinsNode.Text)
				if n then
					return n
				end
			end
			for _, d in ipairs(coinsNode:GetDescendants()) do
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible then
					local n = parseNumber(d.Text)
					if n then
						return n
					end
				end
			end
		end
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, stat in ipairs(ls:GetChildren()) do
			if stat:IsA("ValueBase") and tonumber(stat.Value) then
				return tonumber(stat.Value)
			end
		end
	end
	return nil
end

local function fireSingleButton(btn)
	if not btn or not btn:IsA("GuiButton") then
		return
	end
	pcall(function()
		btn:Activate()
	end)
	if typeof(firesignal) == "function" then
		for _, sigName in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
			pcall(function()
				firesignal(btn[sigName])
			end)
		end
	end
	if typeof(getconnections) == "function" then
		for _, sigName in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
			pcall(function()
				for _, conn in ipairs(getconnections(btn[sigName])) do
					conn:Fire()
				end
			end)
		end
	end
end

local function triggerGuiButton(obj)
	if not obj then
		return false
	end
	local firedAny = false
	if obj:IsA("GuiButton") then
		fireSingleButton(obj)
		firedAny = true
	end
	for _, d in ipairs(obj:GetDescendants()) do
		if d:IsA("GuiButton") then
			fireSingleButton(d)
			firedAny = true
		end
	end
	if not firedAny then
		local ancBtn = obj:FindFirstAncestorWhichIsA("GuiButton")
		if ancBtn then
			fireSingleButton(ancBtn)
			firedAny = true
		end
	end
	return firedAny
end

local function getRootPart()
	local ch = player.Character
	if not ch then
		return nil
	end
	return ch:FindFirstChild("HumanoidRootPart")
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
		local ok, piv = pcall(function()
			return inst:GetPivot()
		end)
		if ok and typeof(piv) == "CFrame" then
			return piv + Vector3.new(0, yOffset, 0)
		end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then
				return d.CFrame + Vector3.new(0, d.Size.Y * 0.5 + yOffset, 0)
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
	local targetPart = inst:IsA("BasePart") and inst or inst:FindFirstChildWhichIsA("BasePart", true)
	if targetPart then
		pcall(function()
			firetouchinterest(root, targetPart, 0)
			task.wait(0.05)
			firetouchinterest(root, targetPart, 1)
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

	local _, yRot, _ = cf:ToEulerAnglesYXZ()
	local uprightPos = cf.Position + Vector3.new(0, 2.5, 0)
	local uprightCF = CFrame.new(uprightPos) * CFrame.Angles(0, yRot, 0)

	root.Anchored = true
	zeroCharacterVelocities(char, root)
	root.CFrame = uprightCF
	task.wait(0.12)
	zeroCharacterVelocities(char, root)
	root.Anchored = false
	zeroCharacterVelocities(char, root)

	if doTouch and inst then
		fireTouchOnce(inst)
		task.wait(0.08)
		zeroCharacterVelocities(char, root)
	end
end

local function findNearestWorkspaceHut(hutName, originPos)
	local bestCF, bestInst, bestDist = nil, nil, math.huge
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == hutName then
			local cf = getTargetCFrame(child, 2.5)
			if cf then
				local dist = (cf.Position - originPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestCF = cf
					bestInst = child
				end
			end
		end
	end
	return bestCF, bestInst
end

local function isBackpackFull()
	local g = getMainGui()
	local popups = g and g:FindFirstChild("Popups")
	local fullGui = popups and popups:FindFirstChild("BackpackFull")
	if fullGui and fullGui:IsA("GuiObject") and fullGui.Visible then
		return true
	end
	return false
end

local function findCategoryButton(category)
	local g = getMainGui()
	local catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
	if not catFrame then
		return nil
	end
	local names = (category == "Shovel") and { "Shovel", "Tools", "Shovels", "Tool" } or { "Backpack", "Backpacks" }
	for _, n in ipairs(names) do
		local found = catFrame:FindFirstChild(n, true)
		if found then
			return found
		end
	end
	for _, desc in ipairs(catFrame:GetDescendants()) do
		if desc:IsA("GuiObject") then
			local dn = string.lower(desc.Name)
			for _, n in ipairs(names) do
				if string.find(dn, string.lower(n), 1, true) then
					return desc
				end
			end
			if desc:IsA("TextLabel") or desc:IsA("TextButton") then
				local st = string.lower(desc.Text)
				for _, n in ipairs(names) do
					if string.find(st, string.lower(n), 1, true) then
						return desc
					end
				end
			end
		end
	end
	return nil
end

local function getUpgradeShopGui()
	local g = getMainGui()
	if not g then
		return nil
	end
	local direct = g:FindFirstChild("UpgradeShop")
	if direct and direct:IsA("GuiObject") and direct.Visible then
		return direct
	end
	return nil
end

local function findBuyButton(shop)
	if not shop then
		return nil
	end
	local direct = shop:FindFirstChild("Buy", true)
	if direct then
		return direct
	end
	for _, d in ipairs(shop:GetDescendants()) do
		if d:IsA("GuiObject") then
			local dn = string.lower(d.Name)
			local dt = ((d:IsA("TextLabel") or d:IsA("TextButton")) and string.lower(d.Text)) or ""
			if string.find(dn, "buy", 1, true) or string.find(dt, "buy", 1, true) then
				return d
			end
		end
	end
	return nil
end

local function getItemCost(buyBtn, shop)
	local function isEquippedText(s)
		return type(s) == "string" and string.find(string.lower(s), "equip", 1, true) ~= nil
	end

	if buyBtn then
		local txt = ((buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) and buyBtn.Text) or ""
		if isEquippedText(txt) then
			return nil
		end
		for _, d in ipairs(buyBtn:GetDescendants()) do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and isEquippedText(d.Text) then
				return nil
			end
		end
		for _, fieldName in ipairs({ "Amount", "Coins", "Price", "Cost" }) do
			local f = buyBtn:FindFirstChild(fieldName, true)
			if f and (f:IsA("TextLabel") or f:IsA("TextButton")) then
				local num = parseNumber(f.Text)
				if num and num > 0 then
					return num
				end
			end
		end
		local directNum = parseNumber(txt)
		if directNum and directNum > 0 then
			return directNum
		end
		for _, d in ipairs(buyBtn:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				local num = parseNumber(d.Text)
				if num and num > 0 then
					return num
				end
			end
		end
	end

	if shop then
		for _, d in ipairs(shop:GetDescendants()) do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and not isEquippedText(d.Text) then
				local dn = string.lower(d.Name)
				if string.find(dn, "cost", 1, true) or string.find(dn, "price", 1, true) or string.find(dn, "amount", 1, true) or string.find(dn, "coin", 1, true) or string.find(dn, "buy", 1, true) then
					local num = parseNumber(d.Text)
					if num and num > 0 then
						return num
					end
				end
			end
		end
	end

	return nil
end

local function snapshotShopState(shop, buyBtn)
	local items = {}
	if buyBtn and (buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) then
		table.insert(items, buyBtn.Text)
	end
	if buyBtn then
		for _, d in ipairs(buyBtn:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				table.insert(items, d.Text)
			end
		end
	end
	if shop then
		for _, d in ipairs(shop:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				table.insert(items, d.Text)
			end
		end
	end
	return table.concat(items, "|")
end

local function scanAndPurchase(shop, buyBtn, dirBtn, coins)
	local lowestCost = nil
	local function checkCurrent()
		local currentCoins = coins or getPlayerCoins()
		local cost = getItemCost(buyBtn, shop)
		if cost and cost > 0 then
			if not lowestCost or cost < lowestCost then
				lowestCost = cost
			end
			if currentCoins and currentCoins >= cost and buyBtn.Visible then
				setStatus("Buying (" .. tostring(cost) .. ")")
				for _ = 1, 3 do
					triggerGuiButton(buyBtn)
					task.wait(0.22)
				end
				task.wait(0.35)
				return true
			end
		end
		return false
	end

	if checkCurrent() then
		return true, lowestCost
	end
	if not dirBtn then
		return false, lowestCost
	end

	for _ = 1, 14 do
		if not runtime.active or not runtime.autoUpgrade then
			break
		end
		local prevSnap = snapshotShopState(shop, buyBtn)
		triggerGuiButton(dirBtn)
		task.wait(0.4)
		if snapshotShopState(shop, buyBtn) == prevSnap then
			break
		end
		if checkCurrent() then
			return true, lowestCost
		end
	end
	return false, lowestCost
end

local function closeShopOnce()
	local g = getMainGui()
	if not g then
		return
	end
	for _, menuName in ipairs({ "UpgradeShop", "SelectUpgradeCategory" }) do
		local menu = g:FindFirstChild(menuName)
		if menu and menu:IsA("GuiObject") and menu.Visible then
			for _, d in ipairs(menu:GetDescendants()) do
				if d:IsA("GuiButton") and d.Visible then
					local dn = string.lower(d.Name)
					local dt = (d:IsA("TextButton") and string.lower(d.Text)) or ""
					if string.find(dn, "back", 1, true) or string.find(dn, "close", 1, true) or dt == "x" then
						triggerGuiButton(d)
						task.wait(0.25)
						break
					end
				end
			end
		end
	end
end

local function canAffordAnyKnownUpgrade(coins)
	if not coins or coins <= 0 then
		return false
	end
	local bp = runtime.minBpCost
	local sh = runtime.minShCost
	if bp and sh then
		return coins >= math.min(bp, sh)
	elseif bp then
		return coins >= bp
	elseif sh then
		return coins >= sh
	end
	return true
end

local function chooseCategoryToCheck(coins)
	local bp = runtime.minBpCost
	local sh = runtime.minShCost
	local canBp = bp and coins >= bp
	local canSh = sh and coins >= sh
	if canBp and canSh then
		return (bp <= sh) and "Backpack" or "Shovel"
	elseif canSh then
		return "Shovel"
	elseif canBp then
		return "Backpack"
	end
	if not sh then
		return "Shovel"
	elseif not bp then
		return "Backpack"
	end
	return nil
end

local function openAndScanCategory(cat, coins)
	local catBtn = findCategoryButton(cat)
	if catBtn then
		setStatus("Selecting " .. cat)
		triggerGuiButton(catBtn)
		task.wait(0.55)
	end

	local shop = getUpgradeShopGui()
	local buyBtn = findBuyButton(shop)
	local bought, lowRight, lowLeft = false, nil, nil
	if buyBtn and shop and shop.Visible then
		setStatus("Scanning " .. cat)
		bought, lowRight = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Right", true), coins)
		if not bought then
			bought, lowLeft = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Left", true), coins)
		end
		local lowest = lowRight
		if lowLeft and (not lowest or lowLeft < lowest) then
			lowest = lowLeft
		end
		if cat == "Backpack" then
			runtime.minBpCost = bought and nil or lowest
		elseif cat == "Shovel" then
			runtime.minShCost = bought and nil or lowest
		end
	end
	return bought
end

task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			local char = player.Character
			local root = getRootPart()
			if not root then
				setStatus("Waiting Character...")
				return
			end

			if runtime.autoSell and not runtime.busy and now >= runtime.sellCooldownUntil then
				if isBackpackFull() then
					runtime.busy = true
					local prevCF = root.CFrame
					local sellCF, sellInst = findNearestWorkspaceHut("SellHut", root.Position)
					if sellCF then
						setStatus("Selling")
						moveToCFrame(sellCF, sellInst, true)
						local waitStart = os.clock()
						while runtime.active and isBackpackFull() and (os.clock() - waitStart) < 3 do
							zeroCharacterVelocities(player.Character, getRootPart())
							fireTouchOnce(sellInst)
							task.wait(0.35)
						end
						setStatus("Returning")
						moveToCFrame(prevCF, nil, false)
						runtime.sellCooldownUntil = os.clock() + 3
					else
						setStatus("SellHut Not Found")
						runtime.sellCooldownUntil = os.clock() + 2
					end
					runtime.busy = false
				else
					setStatus("Auto Sell: Ready")
				end
			end

			if runtime.autoUpgrade and not runtime.busy and now >= runtime.upgradeCooldownUntil then
				local coins = getPlayerCoins()
				if not coins or coins <= 0 or not canAffordAnyKnownUpgrade(coins) then
					setStatus("Not Enough Coins")
					runtime.upgradeCooldownUntil = os.clock() + 1.5
				else
					local cat = chooseCategoryToCheck(coins)
					if not cat then
						setStatus("Not Enough Coins")
						runtime.upgradeCooldownUntil = os.clock() + 1.5
					else
						runtime.busy = true
						local prevCF = root.CFrame
						local hutCF, hutInst = findNearestWorkspaceHut("UpgradeHut", root.Position)

						if hutCF then
							setStatus("Going Hut -> " .. cat)
							moveToCFrame(hutCF, hutInst, true)

							local g = getMainGui()
							local catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
							local shop = getUpgradeShopGui()

							if not (shop and shop.Visible) and not (catFrame and catFrame.Visible) then
								for _ = 1, 5 do
									if not runtime.active or not runtime.autoUpgrade then
										break
									end
									zeroCharacterVelocities(player.Character, getRootPart())
									shop = getUpgradeShopGui()
									catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
									if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
										break
									end
									fireTouchOnce(hutInst)
									task.wait(0.25)
								end
							end

							local bought = false
							if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
								bought = openAndScanCategory(cat, coins)
								if not bought and cat == "Shovel" and runtime.minBpCost and coins >= runtime.minBpCost then
									closeShopOnce()
									task.wait(0.25)
									bought = openAndScanCategory("Backpack", coins)
								elseif not bought and cat == "Backpack" and runtime.minShCost and coins >= runtime.minShCost then
									closeShopOnce()
									task.wait(0.25)
									bought = openAndScanCategory("Shovel", coins)
								end
							end

							closeShopOnce()
							setStatus("Returning")
							moveToCFrame(prevCF, nil, false)
							runtime.upgradeCooldownUntil = bought and (os.clock() + 1.5) or (os.clock() + 3.5)
						else
							setStatus("UpgradeHut Not Found")
							runtime.upgradeCooldownUntil = os.clock() + 2
						end
						runtime.busy = false
					end
				end
			end

			if not runtime.busy and not runtime.autoSell and not runtime.autoUpgrade then
				setStatus("Idle")
			end
		end)

		if not okTick then
			runtime.busy = false
			setStatus("Error:
