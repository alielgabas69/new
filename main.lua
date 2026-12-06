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
	lastUpgradeCategory = nil,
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
statusLabel.Text = "Status: v19 Ready"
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
				runtime.lastUpgradeCategory = nil
			end
		end

		local isOn = runtime[stateKey]
		btn.Text = labelText .. (isOn and ": ON" or ": OFF")
		btn.BackgroundColor3 = isOn and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
		setStatus((runtime.autoSell or runtime.autoUpgrade) and "Active" or "Idle")
	end

	-- Activated fires for mouse, touch, and gamepad. Connecting both events
	-- can toggle twice from one physical click.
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
	if type(raw) ~= "string" then return nil end
	local lower = string.lower(raw):gsub(",", ""):gsub("%s+", "")
	local suffixes = {
		k = 1e3, m = 1e6, b = 1e9, t = 1e12,
		qa = 1e15, qi = 1e18,
	}
	-- Prefer a number followed by a recognized suffix (e.g. 1.2K).
	local amount, suffix = lower:match("([%d%.]+)([a-z]+)$")
	if amount then
		local n = tonumber(amount)
		if n then return n * (suffixes[suffix] or 1) end
	end
	-- Otherwise extract the first ordinary number from text such as "600 Coins".
	local plain = lower:match("[%d%.]+")
	return plain and tonumber(plain) or nil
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

local function safeFireSignal(sig)
	if not sig then
		return
	end
	pcall(function()
		if typeof(firesignal) == "function" then
			firesignal(sig)
		end
	end)
	pcall(function()
		if typeof(getconnections) == "function" then
			local conns = getconnections(sig)
			if type(conns) == "table" then
				for _, conn in ipairs(conns) do
					if type(conn) == "table" and type(conn.Fire) == "function" then
						pcall(function()
							conn:Fire()
						end)
					elseif typeof(conn) == "RBXScriptConnection" then
						-- RBXScriptConnection has no Fire method
					end
				end
			end
		end
	end)
end

local function fireSingleButton(btn)
	if not btn or not btn:IsA("GuiButton") then
		return false
	end
	-- Activate once. The previous code called Activate and also fired several
	-- signals, which could run the same category action multiple times.
	local ok = pcall(function()
		btn:Activate()
	end)
	return ok
end

local function triggerGuiButton(obj)
	if not obj then
		return false
	end
	if obj:IsA("GuiButton") then
		return fireSingleButton(obj)
	end
	-- Some game controls are Frames containing one actual button.
	-- Activate only the first visible button, never every nested button.
	for _, d in ipairs(obj:GetDescendants()) do
		if d:IsA("GuiButton") and d.Visible then
			return fireSingleButton(d)
		end
	end
	return false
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
	if not root or not inst then
		return
	end
	-- firetouchinterest is executor-specific; check the function itself.
	if typeof(firetouchinterest) ~= "function" then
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
	-- Keep the character clear of the hut/table so it does not spawn inside geometry.
	local uprightPos = cf.Position + Vector3.new(0, 4.5, 0)
	local uprightCF = CFrame.new(uprightPos) * CFrame.Angles(0, yRot, 0)

	root.Anchored = true
	zeroCharacterVelocities(char, root)
	root.CFrame = uprightCF
	task.wait(0.30)
	zeroCharacterVelocities(char, root)
	root.Anchored = false
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	task.wait(0.10)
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

local function normalizeUiText(value)
	return string.lower(tostring(value or ""):gsub("%s+", ""))
end

local function findCategoryButton(category, categoryFrame)
	if not categoryFrame or not categoryFrame.Visible then
		return nil
	end

	local wanted = category == "Shovel"
		and { "tools", "tool", "shovel", "shovels" }
		or { "backpacks", "backpack" }

	local exactMatch, partialMatch = nil, nil
	for _, obj in ipairs(categoryFrame:GetDescendants()) do
		if obj:IsA("GuiButton") and obj.Visible then
			local candidates = { normalizeUiText(obj.Name) }
			if obj:IsA("TextButton") then
				table.insert(candidates, normalizeUiText(obj.Text))
			end
			for _, child in ipairs(obj:GetDescendants()) do
				if child:IsA("TextLabel") or child:IsA("TextButton") then
					table.insert(candidates, normalizeUiText(child.Text))
				end
			end

			for _, candidate in ipairs(candidates) do
				for _, label in ipairs(wanted) do
					if candidate == label then
						exactMatch = exactMatch or obj
					elseif candidate ~= "" and string.find(candidate, label, 1, true) then
						partialMatch = partialMatch or obj
					end
				end
			end
		end
	end
	return exactMatch or partialMatch
end

local function findNamedGui(root, wantedName)
	if not root then return nil end
	local direct = root:FindFirstChild(wantedName)
	if direct and direct:IsA("GuiObject") then
		return direct
	end
	for _, obj in ipairs(root:GetDescendants()) do
		if obj.Name == wantedName and obj:IsA("GuiObject") then
			return obj
		end
	end
	return nil
end

local function getCategoryFrame()
	return findNamedGui(getMainGui(), "SelectUpgradeCategory")
end

local function getUpgradeShopGui()
	return findNamedGui(getMainGui(), "UpgradeShop")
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

local function clickVisibleConfirmation()
	-- The recorded shop video shows a Yes/No confirmation after pressing Buy.
	for _, root in ipairs({ playerGui, getMainGui() }) do
		if root then
			for _, obj in ipairs(root:GetDescendants()) do
				if obj:IsA("TextButton") and obj.Visible then
					local t = string.lower((obj.Text or ""):gsub("%s+", ""))
					if t == "yes" or t == "yes!" then
						triggerGuiButton(obj)
						return true
					end
				end
			end
		end
	end
	return false
end

local function scanAndPurchase(shop, buyBtn, dirBtn, coins)
	local lowestCost = nil
	local function checkCurrent()
		-- Always read the live balance; the value captured before teleporting
		-- may be stale by the time the shop UI finishes loading.
		local currentCoins = getPlayerCoins()
		if not currentCoins then currentCoins = coins end

		local cost = getItemCost(buyBtn, shop)
		if cost and cost > 0 then
			if not lowestCost or cost < lowestCost then lowestCost = cost end
			setStatus("Checking price: " .. tostring(cost) .. " coins")
			if currentCoins and currentCoins >= cost and buyBtn and buyBtn.Visible then
				local label = (buyBtn:IsA("TextButton") and string.lower(buyBtn.Text)) or ""
				if string.find(label, "equipped", 1, true) or string.find(label, "equip", 1, true) then
					return false
				end
				setStatus("Affordable upgrade found (" .. tostring(cost) .. ")")
				triggerGuiButton(buyBtn)
				task.wait(0.35)
				clickVisibleConfirmation()
				task.wait(0.75)
				return true
			end
		end
		return false
	end

	-- Allow the detail panel and its price labels time to populate before
	-- deciding that no upgrade is affordable.
	for _ = 1, 20 do
		if not runtime.active or not runtime.autoUpgrade then
			return false, lowestCost, false
		end
		if checkCurrent() then return true, lowestCost, true end
		if lowestCost then break end
		task.wait(0.15)
	end

	if not dirBtn then
		-- A price was read, so affordability was genuinely checked.
		return false, lowestCost, lowestCost ~= nil
	end

	for _ = 1, 30 do
		if not runtime.active or not runtime.autoUpgrade then
			return false, lowestCost, false
		end
		local prevSnap = snapshotShopState(shop, buyBtn)
		triggerGuiButton(dirBtn)
		task.wait(0.55)

		-- Wait briefly for the newly selected item price to render.
		local foundPrice = false
		for _ = 1, 10 do
			local freshBuyBtn = findBuyButton(shop)
			if freshBuyBtn then buyBtn = freshBuyBtn end
			local cost = getItemCost(buyBtn, shop)
			if cost and cost > 0 then
				foundPrice = true
				break
			end
			task.wait(0.1)
		end

		local newSnap = snapshotShopState(shop, buyBtn)
		if newSnap == prevSnap then break end
		if checkCurrent() then return true, lowestCost, true end
		if foundPrice then
			-- Price is known for this item; keep scanning the remaining items.
		end
	end

	-- Only report a completed check when at least one real price was read.
	return false, lowestCost, lowestCost ~= nil
end

local function closeShopOnce()
	local g = getMainGui()
	if not g then return true end

	-- Only touch the two known shop panels. Do not hide ancestors discovered
	-- from arbitrary labels, since those can include unrelated category buttons.
	local panels = {}
	local upgradePanel = findNamedGui(g, "UpgradeShop")
	local categoryPanel = findNamedGui(g, "SelectUpgradeCategory")
	if upgradePanel then table.insert(panels, upgradePanel) end
	if categoryPanel then table.insert(panels, categoryPanel) end

	for _, panel in ipairs(panels) do
		if panel and panel.Parent and panel.Visible then
			local closeButton = nil
			for _, obj in ipairs(panel:GetDescendants()) do
				if obj:IsA("GuiButton") and obj.Visible then
					local nameText = string.lower(obj.Name)
					local buttonText = obj:IsA("TextButton")
						and normalizeUiText(obj.Text) or ""
					if buttonText == "x" or buttonText == "×" or buttonText == "✕"
						or string.find(nameText, "close", 1, true) then
						closeButton = obj
						break
					end
				end
			end

			if closeButton then
				triggerGuiButton(closeButton)
				task.wait(0.3)
			end

			-- If the game's close handler did not hide this known panel,
			-- hide only that panel locally as a final UI cleanup.
			if panel.Parent and panel.Visible then
				panel.Visible = false
			end
		end
	end

	local shop = getUpgradeShopGui()
	local category = getCategoryFrame()
	return not (shop and shop.Visible) and not (category and category.Visible)
end

local function canAffordAnyKnownUpgrade(coins)
	if not coins or coins <= 0 then
		return false
	end

	local bpCost = runtime.minBpCost
	local shCost = runtime.minShCost

	-- Discover any category whose cheapest upgrade price is not known yet.
	-- Once both prices are known, continue only if at least one is affordable.
	if bpCost == nil or shCost == nil then
		return true
	end

	return coins >= bpCost or coins >= shCost
end

local function chooseCategoryToCheck(coins)
	local bpCost = runtime.minBpCost
	local shCost = runtime.minShCost

	local bpAffordable = bpCost ~= nil and coins >= bpCost
	local shAffordable = shCost ~= nil and coins >= shCost

	-- If both are affordable, choose the cheaper one first.
	if bpAffordable and shAffordable then
		if bpCost < shCost then
			return "Backpack"
		elseif shCost < bpCost then
			return "Shovel"
		end
		-- Equal prices: alternate categories.
		return runtime.lastUpgradeCategory == "Shovel" and "Backpack" or "Shovel"
	end

	if bpAffordable then
		return "Backpack"
	end
	if shAffordable then
		return "Shovel"
	end

	-- If neither known upgrade is affordable, inspect an unknown category
	-- before deciding that the player must wait for more coins.
	if bpCost == nil and shCost == nil then
		return runtime.lastUpgradeCategory == "Shovel" and "Backpack" or "Shovel"
	elseif bpCost == nil then
		return "Backpack"
	elseif shCost == nil then
		return "Shovel"
	end

	return nil
end

local function openAndScanCategory(cat, coins)
	local categoryFrame = getCategoryFrame()
	local shop = getUpgradeShopGui()

	if not (shop and shop.Visible and (not categoryFrame or not categoryFrame.Visible)) then
		if not (categoryFrame and categoryFrame.Visible) then
			setStatus("Category picker not visible")
			return false
		end

		local categoryButton = findCategoryButton(cat, categoryFrame)
		if not categoryButton then
			setStatus("Could not find " .. (cat == "Shovel" and "Tools" or "Backpacks") .. " button")
			return false
		end

		setStatus("Selecting " .. (cat == "Shovel" and "Tools" or "Backpacks"))
		if not triggerGuiButton(categoryButton) then
			setStatus("Could not activate category button")
			return false
		end

		-- Wait for the actual panel transition, not a matching label elsewhere
		-- in PlayerGui. Give the game up to 3 seconds to update its UI.
		local opened = false
		for _ = 1, 20 do
			if not runtime.active or not runtime.autoUpgrade then break end
			categoryFrame = getCategoryFrame()
			shop = getUpgradeShopGui()
			if shop and shop.Visible and (not categoryFrame or not categoryFrame.Visible) then
				opened = true
				break
			end
			task.wait(0.15)
		end

		if not opened then
			-- One retry, still scoped to the category picker only.
			categoryFrame = getCategoryFrame()
			if categoryFrame and categoryFrame.Visible then
				local retryButton = findCategoryButton(cat, categoryFrame)
				if retryButton then
					triggerGuiButton(retryButton)
					for _ = 1, 12 do
						categoryFrame = getCategoryFrame()
						shop = getUpgradeShopGui()
						if shop and shop.Visible and (not categoryFrame or not categoryFrame.Visible) then
							opened = true
							break
						end
						task.wait(0.15)
					end
				end
			end
		end

		if not opened then
			setStatus("Category selection did not open the upgrade panel")
			return false
		end
	end

	shop = getUpgradeShopGui()
	local buyBtn = findBuyButton(shop)
	local bought, lowRight, lowLeft = false, nil, nil
	local scanComplete = false
	if buyBtn and shop and shop.Visible then
		setStatus("Checking " .. (cat == "Shovel" and "Tools" or cat) .. " prices")
		local completeRight
		bought, lowRight, completeRight = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Right", true), coins)
		scanComplete = completeRight == true
		if not bought then
			local completeLeft
			bought, lowLeft, completeLeft = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Left", true), coins)
			scanComplete = scanComplete or completeLeft == true
		end

		local lowest = lowRight
		if lowLeft and (not lowest or lowLeft < lowest) then
			lowest = lowLeft
		end
		if cat == "Backpack" then
			if bought then runtime.minBpCost = nil else runtime.minBpCost = lowest end
		elseif cat == "Shovel" then
			if bought then runtime.minShCost = nil else runtime.minShCost = lowest end
		end
	else
		setStatus("Upgrade item panel or Buy button not found")
	end
	return bought, scanComplete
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

							local catFrame = getCategoryFrame()
							local shop = getUpgradeShopGui()

							if not (shop and shop.Visible) and not (catFrame and catFrame.Visible) then
								for _ = 1, 5 do
									if not runtime.active or not runtime.autoUpgrade then
										break
									end
									zeroCharacterVelocities(player.Character, getRootPart())
									shop = getUpgradeShopGui()
									catFrame = getCategoryFrame()
									if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
										break
									end
									fireTouchOnce(hutInst)
									task.wait(0.25)
								end
							end

							local bought, scanComplete = false, false
							if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
								-- Keep the shop open until a real item price has loaded
								-- and the current coin balance has been checked.
								bought, scanComplete = openAndScanCategory(cat, coins)
								runtime.lastUpgradeCategory = cat
							end

							if scanComplete then
								-- Only close after the affordability scan has completed.
								closeShopOnce()
								task.wait(0.25)
								closeShopOnce()
								setStatus(bought and "Upgrade Purchased" or "Checked - No Affordable Upgrade")
								moveToCFrame(prevCF, nil, false)
								runtime.upgradeCooldownUntil = bought and (os.clock() + 1.5) or (os.clock() + 5)
							else
								-- Do not dismiss the menu or teleport away while the
								-- price is still missing/loading. Retry the same visit.
								setStatus("Waiting for item prices - keeping shop open")
								runtime.upgradeCooldownUntil = os.clock() + 1
							end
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
			setStatus("Error: " .. tostring(tickErr))
		end
		task.wait(0.25)
	end
end)
