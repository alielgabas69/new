local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local playerGui = player:WaitForChild("PlayerGui")

local function getUiParent()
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
	local hasCore = false
	pcall(function()
		if CoreGui.Name then
			hasCore = true
		end
	end)
	if hasCore then
		return CoreGui
	end
	return playerGui
end

local uiParent = getUiParent()

if _G.SandHubState then
	pcall(function()
		_G.SandHubState.running = false
	end)
end

for _, container in ipairs({ uiParent, playerGui, CoreGui }) do
	pcall(function()
		for _, child in ipairs(container:GetChildren()) do
			if string.find(child.Name, "SandHub_", 1, true) then
				child:Destroy()
			end
		end
	end)
end

local runToken = tostring(math.floor(os.clock() * 1000)) .. "_" .. tostring(math.random(1000, 9999))
local hub = {
	running = true,
	token = runToken,
	autoSell = false,
	autoUpgrade = false,
	autoRebirth = false,
	busy = false,
	wasFull = false,
	returnCF = nil,
	minBpCost = nil,
	minShCost = nil,
}
_G.SandHubState = hub

local sg = Instance.new("ScreenGui")
sg.Name = "SandHub_" .. runToken
sg.ResetOnSpawn = false
sg.DisplayOrder = 999999
sg.IgnoreGuiInset = true
sg.Parent = uiParent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(245, 205)
frame.Position = UDim2.fromOffset(110, 80)
frame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
frame.BorderSizePixel = 0
frame.Parent = sg
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -65, 0, 34)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Text = "SAND AUTO HUB"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Active = true
title.Parent = frame

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -54, 0, 5)
minBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.new(1, 1, 1)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.ZIndex = 5
minBtn.Parent = frame
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 24)
closeBtn.Position = UDim2.new(1, -28, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(170, 50, 55)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.ZIndex = 5
closeBtn.Parent = frame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local body = Instance.new("Frame")
body.Size = UDim2.new(1, 0, 1, -34)
body.Position = UDim2.fromOffset(0, 34)
body.BackgroundTransparency = 1
body.Parent = frame

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -20, 0, 20)
statusLbl.Position = UDim2.fromOffset(10, 4)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "Status: v11 Ready"
statusLbl.TextColor3 = Color3.fromRGB(140, 220, 170)
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Parent = body

local function setStatus(msg)
	if statusLbl and statusLbl.Parent and hub.running and _G.SandHubState == hub then
		statusLbl.Text = "Status: " .. tostring(msg)
	end
end

local function makeToggle(label, y, flag)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 34)
	btn.Position = UDim2.fromOffset(10, y)
	btn.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
	btn.Text = label .. ": OFF"
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.AutoButtonColor = true
	btn.Active = true
	btn.ZIndex = 5
	btn.Parent = body
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local lastClick = 0
	local function onPress()
		local now = os.clock()
		if now - lastClick < 0.15 then
			return
		end
		lastClick = now
		hub[flag] = not hub[flag]
		if flag == "autoSell" and not hub.autoSell then
			hub.wasFull = false
			hub.returnCF = nil
		elseif flag == "autoUpgrade" and hub.autoUpgrade then
			hub.minBpCost = nil
			hub.minShCost = nil
		end
		btn.Text = label .. (hub[flag] and ": ON" or ": OFF")
		btn.BackgroundColor3 = hub[flag] and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
		setStatus((hub.autoSell or hub.autoUpgrade or hub.autoRebirth) and "Running..." or "Idle")
	end

	btn.MouseButton1Click:Connect(onPress)
	btn.Activated:Connect(onPress)
end

makeToggle("Auto Sell", 28, "autoSell")
makeToggle("Auto Upgrade", 68, "autoUpgrade")
makeToggle("Auto Rebirth", 108, "autoRebirth")

local minimized = false
minBtn.MouseButton1Click:Connect(function()
	minimized = not minimized
	body.Visible = not minimized
	frame.Size = minimized and UDim2.fromOffset(245, 34) or UDim2.fromOffset(245, 205)
	minBtn.Text = minimized and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	hub.running = false
	hub.autoSell = false
	hub.autoUpgrade = false
	hub.autoRebirth = false
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		hrp.Anchored = false
	end
	sg:Destroy()
end)

do
	local dragging, dragStart, startPos
	title.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			startPos = frame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local delta = inp.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local function parseNum(str)
	if type(str) ~= "string" then
		return nil
	end
	local lower = str:lower()
	local mult = 1
	if lower:find("k") then
		mult = 1e3
	elseif lower:find("m") then
		mult = 1e6
	elseif lower:find("b") then
		mult = 1e9
	elseif lower:find("t") then
		mult = 1e12
	end
	local clean = string.gsub(str, "[^%d%.]", "")
	local num = tonumber(clean)
	return num and (num * mult) or nil
end

local function getGameGui()
	return playerGui:FindFirstChild("Gui") or StarterGui:FindFirstChild("Gui")
end

local function getCoins()
	local g = getGameGui()
	if g then
		for _, desc in ipairs(g:GetDescendants()) do
			if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and desc.Visible then
				local n = desc.Name:lower()
				local pn = desc.Parent and desc.Parent.Name:lower() or ""
				if n:find("coin") or pn:find("coin") or n:find("cash") or pn:find("cash") then
					local val = parseNum(desc.Text)
					if val and val > 0 then
						return val
					end
				end
			end
		end
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, stat in ipairs(ls:GetChildren()) do
			if stat:IsA("ValueBase") and tonumber(stat.Value) and tonumber(stat.Value) > 0 then
				return tonumber(stat.Value)
			end
		end
	end
	return 1e9
end

local function pressButton(obj)
	if not obj then
		return false
	end
	local btn = obj:IsA("GuiButton") and obj or obj:FindFirstChildWhichIsA("GuiButton", true) or obj
	if btn:IsA("GuiButton") then
		pcall(function()
			btn:Activate()
		end)
		if typeof(firesignal) == "function" then
			for _, ev in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
				pcall(function()
					firesignal(btn[ev])
				end)
			end
		end
		if typeof(getconnections) == "function" then
			for _, ev in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
				pcall(function()
					for _, c in ipairs(getconnections(btn[ev])) do
						c:Fire()
					end
				end)
			end
		end
	end
	return true
end

local function getHrp()
	local ch = player.Character or player.CharacterAdded:Wait()
	return ch:FindFirstChild("HumanoidRootPart") or ch:WaitForChild("HumanoidRootPart", 5)
end

local function getPartCF(inst, offsetY)
	offsetY = offsetY or 2.5
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.CFrame + Vector3.new(0, inst.Size.Y * 0.5 + offsetY, 0)
	end
	if inst:IsA("Model") then
		local ok, piv = pcall(function() return inst:GetPivot() end)
		if ok and piv then
			return piv + Vector3.new(0, offsetY, 0)
		end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then
				return d.CFrame + Vector3.new(0, d.Size.Y * 0.5 + offsetY, 0)
			end
		end
	end
	return nil
end

local function interactWithInstance(inst)
	local hrp = getHrp()
	if not hrp or not inst then
		return
	end
	if typeof(firetouchinterest) == "function" then
		local parts = {}
		if inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		for _, p in ipairs(parts) do
			pcall(function()
				firetouchinterest(hrp, p, 0)
				task.wait(0.03)
				firetouchinterest(hrp, p, 1)
			end)
		end
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("ProximityPrompt") and typeof(fireproximityprompt) == "function" then
			pcall(function()
				fireproximityprompt(d)
			end)
		elseif d:IsA("ClickDetector") and typeof(fireclickdetector) == "function" then
			pcall(function()
				fireclickdetector(d)
			end)
		end
	end
end

local function teleportTo(cf, inst)
	local hrp = getHrp()
	if not hrp or not cf then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Sit = false
	end
	hrp.Anchored = true
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = cf + Vector3.new(0, 1.5, 0)
	task.wait(0.12)
	hrp.Anchored = false
	if inst then
		interactWithInstance(inst)
	end
end

local function findNearestHut(hutName, originPos)
	local bestCF, bestInst, bestDist = nil, nil, math.huge
	for _, child in ipairs(workspace:GetDescendants()) do
		if child.Name == hutName then
			local cf = getPartCF(child, 2.5)
			if cf then
				local d = (cf.Position - originPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestCF = cf
					bestInst = child
				end
			end
		end
	end
	return bestCF, bestInst
end

local function isBackpackFull()
	local g = getGameGui()
	if not g then
		return false
	end
	for _, desc in ipairs(g:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Visible then
			if desc.Name:lower():find("full") then
				return true
			end
			if desc:IsA("TextLabel") or desc:IsA("TextButton") then
				local t = desc.Text:lower()
				if t:find("full") or t:find("max") then
					return true
				end
			end
		end
	end
	return false
end

local function getCategoryBtn(cat)
	local g = getGameGui()
	local catGui = g and g:FindFirstChild("SelectUpgradeCategory", true)
	if not catGui then
		return nil
	end
	local candidates = (cat == "Shovel") and { "shovel", "tools", "tool" } or { "backpack", "bag" }
	for _, desc in ipairs(catGui:GetDescendants()) do
		if desc:IsA("GuiButton") then
			local dn = desc.Name:lower()
			for _, key in ipairs(candidates) do
				if dn:find(key) then
					return desc
				end
			end
			for _, sub in ipairs(desc:GetDescendants()) do
				if sub:IsA("TextLabel") then
					local st = sub.Text:lower()
					for _, key in ipairs(candidates) do
						if st:find(key) then
							return desc
						end
					end
				end
			end
		end
	end
	return nil
end

local function findShopGui()
	local g = getGameGui()
	if not g then
		return nil
	end
	for _, desc in ipairs(g:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Visible then
			local n = desc.Name:lower()
			if n:find("upgradesho") or (n:find("shop") and not n:find("category")) then
				return desc
			end
		end
	end
	return nil
end

local function getItemCost(buyBtn)
	if not buyBtn then
		return nil
	end
	local directTxt = (buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) and buyBtn.Text or ""
	if directTxt:lower():find("equip") then
		return nil
	end
	for _, d in ipairs(buyBtn:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text:lower():find("equip") then
			return nil
		end
	end
	for _, d in ipairs(buyBtn:GetDescendants()) do
		if d:IsA("TextLabel") or d:IsA("TextButton") then
			local num = parseNum(d.Text)
			if num and num > 0 then
				return num
			end
		end
	end
	return parseNum(directTxt)
end

local function snapshotShop(shop, buyBtn)
	local parts = {}
	if shop then
		for _, d in ipairs(shop:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				table.insert(parts, d.Text)
			end
		end
	end
	if buyBtn and (buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) then
		table.insert(parts, buyBtn.Text)
	end
	return table.concat(parts, "|")
end

local function scanShop(shop, buyBtn, dirBtn)
	local lowest = nil
	local function tryBuy()
		local coins = getCoins()
		local cost = getItemCost(buyBtn)
		if cost and cost > 0 then
			if not lowest or cost < lowest then
				lowest = cost
			end
			if coins >= cost and buyBtn.Visible then
				setStatus("Buying (" .. tostring(cost) .. ")")
				task.wait(0.25)
				pressButton(buyBtn)
				task.wait(0.5)
				return true
			end
		end
		return false
	end

	if tryBuy() then
		return true, lowest
	end
	if not dirBtn then
		return false, lowest
	end

	for _ = 1, 12 do
		if not hub.running or not hub.autoUpgrade then
			break
		end
		local before = snapshotShop(shop, buyBtn)
		pressButton(dirBtn)
		task.wait(0.45)
		if snapshotShop(shop, buyBtn) == before then
			break
		end
		if tryBuy() then
			return true, lowest
		end
	end
	return false, lowest
end

local function closeOpenShops()
	local g = getGameGui()
	if not g then
		return
	end
	for _, desc in ipairs(g:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible then
			local n = desc.Name:lower()
			local t = (desc:IsA("TextButton") and desc.Text:lower()) or ""
			if n:find("close") or n:find("back") or t == "x" then
				local anc = desc:FindFirstAncestorWhichIsA("GuiObject")
				if anc and (anc.Name:lower():find("shop") or anc.Name:lower():find("category")) then
					pressButton(desc)
				end
			end
		end
	end
end

local function pickCategory(coins)
	if not coins or coins <= 0 then
		return nil
	end
	local bp = hub.minBpCost
	local sh = hub.minShCost
	local okBp = (bp and coins >= bp) or (not bp)
	local okSh = (sh and coins >= sh) or (not sh)
	if okBp and okSh then
		if bp and sh then
			return (bp <= sh) and "Backpack" or "Shovel"
		end
		return "Shovel"
	elseif okSh then
		return "Shovel"
	elseif okBp then
		return "Backpack"
	end
	return nil
end

task.spawn(function()
	while hub.running and _G.SandHubState == hub and sg.Parent do
		local okLoop, errLoop = pcall(function()
			local hrp = getHrp()
			if not hrp then
				setStatus("No HRP")
				return
			end

			if hub.autoSell then
				local full = isBackpackFull()
				if full and not hub.wasFull and not hub.busy then
					hub.busy = true
					hub.wasFull = true
					hub.returnCF = hrp.CFrame + Vector3.new(0, 2, 0)
					local scf, sInst = findNearestHut("SellHut", hrp.Position)
					if scf then
						setStatus("Selling")
						teleportTo(scf, sInst)
					else
						setStatus("No SellHut")
						hub.busy = false
					end
				elseif not full and hub.wasFull then
					hub.wasFull = false
					if hub.returnCF then
						setStatus("Returning")
						teleportTo(hub.returnCF, nil)
						hub.returnCF = nil
					end
					task.wait(0.3)
					hub.busy = false
				elseif not hub.busy then
					setStatus("Auto Sell: Waiting Full")
				end
			end

			if hub.autoUpgrade and not hub.busy and not hub.wasFull then
				local coins = getCoins()
				local cat = pickCategory(coins) or "Shovel"
				hub.busy = true
				local prevCF = hrp.CFrame + Vector3.new(0, 2, 0)
				local hcf, hInst = findNearestHut("UpgradeHut", hrp.Position)
				if hcf then
					setStatus("Going Hut -> " .. cat)
					teleportTo(hcf, hInst)
					task.wait(0.7)
					local catBtn = getCategoryBtn(cat)
					if catBtn then
						setStatus("Selecting " .. cat)
						pressButton(catBtn)
						task.wait(0.6)
					end
					local shop = findShopGui()
					local buyBtn = shop and (shop:FindFirstChild("Buy", true) or shop:FindFirstChild("Purchase", true))
					local bought, lowRight, lowLeft = false, nil, nil
					if buyBtn and shop and shop.Visible then
						setStatus("Scanning " .. cat)
						bought, lowRight = scanShop(shop, buyBtn, shop:FindFirstChild("Right", true) or shop:FindFirstChild("Next", true))
						if not bought then
							bought, lowLeft = scanShop(shop, buyBtn, shop:FindFirstChild("Left", true) or shop:FindFirstChild("Prev", true))
						end
						local lowest = lowRight
						if lowLeft and (not lowest or lowLeft < lowest) then
							lowest = lowLeft
						end
						if cat == "Backpack" then
							hub.minBpCost = bought and nil or lowest
						elseif cat == "Shovel" then
							hub.minShCost = bought and nil or lowest
						end
					end
					closeOpenShops()
					task.wait(0.35)
					setStatus("Returning")
					teleportTo(prevCF, nil)
					task.wait(0.4)
				else
					setStatus("No UpgradeHut")
				end
				hub.busy = false
			end

			if hub.autoRebirth and not hub.busy then
				local g = getGameGui()
				if g then
					for _, desc in ipairs(g:GetDescendants()) do
						if desc:IsA("GuiButton") and desc.Visible and desc.Name:lower():find("rebirth") then
							pressButton(desc)
							task.wait(0.25)
							break
						end
					end
				end
			end

			if not hub.busy and not hub.autoSell and not hub.autoUpgrade and not hub.autoRebirth then
				setStatus("Idle")
			end
		end)
		if not okLoop then
			setStatus("Err: " .. tostring(errLoop))
		end
		task.wait(0.25)
	end
end)
