local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local playerGui = player:WaitForChild("PlayerGui")

local function getSafeUiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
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

local uiParent = getSafeUiParent()

if _G.SandHubControl then
	pcall(function()
		_G.SandHubControl.running = false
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

local sessionId = tostring(math.floor(os.clock() * 1000)) .. "_" .. tostring(math.random(1000, 9999))
local control = {
	running = true,
	sessionId = sessionId,
}
_G.SandHubControl = control

local state = {
	autoSell = false,
	autoUpgrade = false,
	autoRebirth = false,
	busy = false,
	wasFull = false,
	returnCFrame = nil,
	minBackpackCost = nil,
	minShovelCost = nil,
}

local UPGRADE_INDICES = { 184, 197, 170, 162, 145, 48, 136, 52, 241, 120, 12, 76, 104 }
local SELL_INDICES = { 26, 161, 146, 119, 190, 187, 240, 87, 135, 50, 169, 132, 53 }

local sg = Instance.new("ScreenGui")
sg.Name = "SandHub_" .. sessionId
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

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(52, 60, 78)
stroke.Thickness = 1
stroke.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -65, 0, 34)
title.Position = UDim2.fromOffset(10, 0)
title.BackgroundTransparency = 1
title.Text = "SAND AUTO HUB"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 24)
minBtn.Position = UDim2.new(1, -54, 0, 5)
minBtn.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.new(1, 1, 1)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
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
statusLbl.Text = "Status: Ready"
statusLbl.TextColor3 = Color3.fromRGB(140, 220, 170)
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Parent = body

local function setStatus(txt)
	if statusLbl and statusLbl.Parent and control.running then
		statusLbl.Text = "Status: " .. tostring(txt)
	end
end

local function makeBtn(label, y, key)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -20, 0, 34)
	b.Position = UDim2.fromOffset(10, y)
	b.BackgroundColor3 = Color3.fromRGB(36, 42, 56)
	b.Text = label .. ": OFF"
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.Parent = body
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.MouseButton1Click:Connect(function()
		state[key] = not state[key]
		if key == "autoSell" and not state.autoSell then
			state.wasFull = false
			state.returnCFrame = nil
		elseif key == "autoUpgrade" and state.autoUpgrade then
			state.minBackpackCost = nil
			state.minShovelCost = nil
		end
		b.Text = label .. (state[key] and ": ON" or ": OFF")
		b.BackgroundColor3 = state[key] and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(36, 42, 56)
	end)
end

makeBtn("Auto Sell", 28, "autoSell")
makeBtn("Auto Upgrade", 68, "autoUpgrade")
makeBtn("Auto Rebirth", 108, "autoRebirth")

local isMin = false
minBtn.MouseButton1Click:Connect(function()
	isMin = not isMin
	body.Visible = not isMin
	frame.Size = isMin and UDim2.fromOffset(245, 34) or UDim2.fromOffset(245, 205)
	minBtn.Text = isMin and "+" or "-"
end)

closeBtn.MouseButton1Click:Connect(function()
	control.running = false
	state.autoSell = false
	state.autoUpgrade = false
	state.autoRebirth = false
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = false
	end
	sg:Destroy()
end)

do
	local dragging, dragStart, startPos
	title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local function parseNum(s)
	if type(s) ~= "string" then
		return nil
	end
	return tonumber((string.gsub(s, "[^%d%.]", "")))
end

local function getCoins()
	for _, g in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		local c = g and g:FindFirstChild("Buttons") and g.Buttons:FindFirstChild("Coins")
		if c then
			if c:IsA("TextLabel") or c:IsA("TextButton") then
				local n = parseNum(c.Text)
				if n then
					return n
				end
			end
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local n = parseNum(d.Text)
					if n then
						return n
					end
				end
			end
		end
	end
	return nil
end

local function getNeededRebirth()
	for _, g in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		local c = g and g:FindFirstChild("Rebirth") and g.Rebirth:FindFirstChild("Needed") and g.Rebirth.Needed:FindFirstChild("Coins")
		if c then
			if c:IsA("ValueBase") and tonumber(c.Value) then
				return tonumber(c.Value)
			end
			if (c:IsA("TextLabel") or c:IsA("TextButton")) and parseNum(c.Text) then
				return parseNum(c.Text)
			end
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("ValueBase") and tonumber(d.Value) then
					return tonumber(d.Value)
				end
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and parseNum(d.Text) then
					return parseNum(d.Text)
				end
			end
		end
	end
	return nil
end

local function clickBtn(obj)
	if not obj then
		return false
	end
	local b = obj:IsA("GuiButton") and obj or obj:FindFirstChildWhichIsA("GuiButton", true)
	if not b then
		return false
	end
	pcall(function()
		b:Activate()
	end)
	if typeof(firesignal) == "function" then
		pcall(function()
			firesignal(b.MouseButton1Click)
		end)
		pcall(function()
			firesignal(b.Activated)
		end)
	end
	if typeof(getconnections) == "function" then
		for _, sig in ipairs({ b.MouseButton1Click, b.Activated }) do
			pcall(function()
				for _, conn in ipairs(getconnections(sig)) do
					conn:Fire()
				end
			end)
		end
	end
	return true
end

local function getRoot()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function tp(cf)
	local r = getRoot()
	if not r or not cf then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Sit = false
	end
	r.Anchored = true
	r.AssemblyLinearVelocity = Vector3.zero
	r.AssemblyAngularVelocity = Vector3.zero
	r.CFrame = cf + Vector3.new(0, 1.5, 0)
	task.wait(0.15)
	r.Anchored = false
	if hum then
		hum:MoveTo(r.Position + Vector3.new(0.1, 0, 0.1))
	end
end

local function getCF(inst, y)
	y = y or 4
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.CFrame + Vector3.new(0, inst.Size.Y * 0.5 + y, 0)
	end
	if inst:IsA("Model") then
		return inst:GetPivot() + Vector3.new(0, y, 0)
	end
	return nil
end

local function nearestCF(list, pos)
	local best, dist = nil, math.huge
	for _, o in ipairs(list) do
		local cf = getCF(o, 4)
		if cf then
			local d = (cf.Position - pos).Magnitude
			if d < dist then
				dist = d
				best = cf
			end
		end
	end
	return best
end

local function getSellCF(pos)
	local ch = workspace:GetChildren()
	local list = {}
	for _, i in ipairs(SELL_INDICES) do
		local e = ch[i]
		if e then
			local s = e:FindFirstChild("ShopBase", true) or e:FindFirstChild("SellHut", true)
			if s then
				table.insert(list, s)
			elseif e:IsA("BasePart") or e:IsA("Model") then
				table.insert(list, e)
			end
		end
	end
	local h = workspace:FindFirstChild("SellHut", true)
	if h then
		table.insert(list, h)
	end
	return nearestCF(list, pos)
end

local function getUpgradeCF(pos)
	local ch = workspace:GetChildren()
	local list = {}
	for _, i in ipairs(UPGRADE_INDICES) do
		local e = ch[i]
		if e then
			local h = e:FindFirstChild("UpgradeHut", true)
			if h then
				table.insert(list, h)
			elseif e:IsA("BasePart") or e:IsA("Model") then
				table.insert(list, e)
			end
		end
	end
	local h = workspace:FindFirstChild("UpgradeHut", true)
	if h then
		table.insert(list, h)
	end
	return nearestCF(list, pos)
end

local function isFull()
	local p = playerGui:FindFirstChild("Gui") and playerGui.Gui:FindFirstChild("Popups") and playerGui.Gui.Popups:FindFirstChild("BackpackFull")
	return p and p:IsA("GuiObject") and p.Visible or false
end

local function waitForVisibleGui(parent, childName, timeout)
	local elapsed = 0
	while elapsed < timeout do
		local obj = parent and parent:FindFirstChild(childName)
		if obj and obj:IsA("GuiObject") and obj.Visible then
			return obj
		end
		task.wait(0.1)
		elapsed += 0.1
	end
	return parent and parent:FindFirstChild(childName)
end

local function getCatBtn(name)
	local g = playerGui:FindFirstChild("Gui")
	local catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
	return catFrame and catFrame:FindFirstChild(name)
end

local function getBuyCost(buyBtn)
	if not buyBtn then
		return nil
	end
	local txt = (buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) and buyBtn.Text or ""
	if string.find(string.lower(txt), "equip") then
		return nil
	end
	for _, d in ipairs(buyBtn:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find(string.lower(d.Text), "equip") then
			return nil
		end
	end
	for _, n in ipairs({ "Amount", "Coins", "Price", "Cost" }) do
		local f = buyBtn:FindFirstChild(n, true)
		if f and (f:IsA("TextLabel") or f:IsA("TextButton")) and parseNum(f.Text) and parseNum(f.Text) > 0 then
			return parseNum(f.Text)
		end
	end
	if parseNum(txt) and parseNum(txt) > 0 then
		return parseNum(txt)
	end
	for _, d in ipairs(buyBtn:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and parseNum(d.Text) and parseNum(d.Text) > 0 then
			return parseNum(d.Text)
		end
	end
	return nil
end

local function snapShop(shop, buyBtn)
	local t = {}
	if buyBtn and (buyBtn:IsA("TextLabel") or buyBtn:IsA("TextButton")) then
		table.insert(t, buyBtn.Text)
	end
	if buyBtn then
		for _, d in ipairs(buyBtn:GetDescendants()) do
			if d:IsA("TextLabel") or d:IsA("TextButton") then
				table.insert(t, d.Text)
			end
		end
	end
	if shop then
		for _, d in ipairs(shop:GetDescendants()) do
			if d:IsA("TextLabel") then
				table.insert(t, d.Text)
			end
		end
	end
	return table.concat(t, "|")
end

local function scanAndBuy(shop, buyBtn, dirBtn)
	local low = nil
	local function check()
		local coins = getCoins()
		local cost = getBuyCost(buyBtn)
		if cost and cost > 0 then
			if not low or cost < low then
				low = cost
			end
			if coins and coins >= cost and buyBtn.Visible then
				setStatus("Buying (" .. tostring(cost) .. ")")
				task.wait(0.3)
				clickBtn(buyBtn)
				task.wait(0.6)
				return true
			end
		end
		return false
	end
	if check() then
		return true, low
	end
	if not dirBtn then
		return false, low
	end
	for _ = 1, 12 do
		if not control.running then
			break
		end
		local prev = snapShop(shop, buyBtn)
		clickBtn(dirBtn)
		task.wait(0.45)
		if snapShop(shop, buyBtn) == prev then
			break
		end
		if check() then
			return true, low
		end
	end
	return false, low
end

local function closeShops()
	local g = playerGui:FindFirstChild("Gui")
	if not g then
		return
	end
	for _, name in ipairs({ "UpgradeShop", "SelectUpgradeCategory" }) do
		local f = g:FindFirstChild(name)
		if f and f:IsA("GuiObject") and f.Visible then
			for _, d in ipairs(f:GetDescendants()) do
				if d:IsA("GuiButton") and (string.find(string.lower(d.Name), "back") or string.find(string.lower(d.Name), "close") or string.lower(d.Text) == "x") then
					clickBtn(d)
					break
				end
			end
		end
	end
end

local function chooseCat(coins)
	if not coins or coins <= 0 then
		return nil
	end
	local bp = state.minBackpackCost
	local sh = state.minShovelCost
	local canBp = (bp and coins >= bp) or (not bp)
	local canSh = (sh and coins >= sh) or (not sh)
	if canBp and canSh then
		if bp and sh then
			return (bp <= sh) and "Backpack" or "Shovel"
		end
		return "Shovel"
	elseif canSh then
		return "Shovel"
	elseif canBp then
		return "Backpack"
	end
	return nil
end

task.spawn(function()
	while control.running and sg.Parent do
		pcall(function()
			local root = getRoot()
			if state.autoSell and root then
				local full = isFull()
				if full and not state.wasFull and not state.busy then
					state.busy = true
					state.wasFull = true
					state.returnCFrame = root.CFrame + Vector3.new(0, 2, 0)
					local scf = getSellCF(root.Position)
					if scf then
						setStatus("Selling")
						tp(scf)
					else
						state.busy = false
					end
				elseif not full and state.wasFull then
					state.wasFull = false
					if state.returnCFrame then
						setStatus("Returning")
						tp(state.returnCFrame)
						state.returnCFrame = nil
					end
					task.wait(0.3)
					state.busy = false
				end
			end

			if state.autoUpgrade and root and not state.busy and not state.wasFull then
				local coins = getCoins()
				local cat = chooseCat(coins)
				if cat then
					state.busy = true
					local prevCF = root.CFrame + Vector3.new(0, 2, 0)
					local hcf = getUpgradeCF(root.Position)
					if hcf then
						setStatus("Going to Hut -> " .. cat)
						tp(hcf)
						local g = playerGui:FindFirstChild("Gui")
						-- Wait up to 2.5s for SelectUpgradeCategory to open after touching hut
						local catMenu = waitForVisibleGui(g, "SelectUpgradeCategory", 2.5)
						if catMenu and catMenu.Visible then
							setStatus("Selecting " .. cat)
							local catBtn = getCatBtn(cat)
							if catBtn then
								clickBtn(catBtn)
							end
						end
						-- Wait up to 2.0s for UpgradeShop to open
						local shop = waitForVisibleGui(g, "UpgradeShop", 2.0)
						local buyBtn = shop and shop:FindFirstChild("Buy")
						local bought, lowR = false, nil
						local lowL = nil
						if buyBtn and shop and shop.Visible then
							setStatus("Scanning " .. cat)
							bought, lowR = scanAndBuy(shop, buyBtn, shop:FindFirstChild("Right"))
							if not bought then
								bought, lowL = scanAndBuy(shop, buyBtn, shop:FindFirstChild("Left"))
							end
							local lowest = lowR
							if lowL and (not lowest or lowL < lowest) then
								lowest = lowL
							end
							if cat == "Backpack" then
								state.minBackpackCost = bought and nil or lowest
							elseif cat == "Shovel" then
								state.minShovelCost = bought and nil or lowest
							end
						else
							setStatus("Shop UI didn't open")
							task.wait(0.6)
						end
						closeShops()
						task.wait(0.35)
						setStatus("Returning")
						tp(prevCF)
						task.wait(0.4)
					end
					state.busy = false
				end
			end

			if state.autoRebirth and not state.busy then
				local coins = getCoins()
				local need = getNeededRebirth()
				if coins and need and need > 0 and coins >= need then
					for _, g in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
						local rb = g and g:FindFirstChild("Buttons") and g.Buttons:FindFirstChild("Rebirth")
						local conf = g and g:FindFirstChild("Rebirth") and g.Rebirth:FindFirstChild("Rebirth")
						if rb and rb:IsA("GuiObject") and rb.Visible then
							clickBtn(rb)
							task.wait(0.25)
							if conf and conf:IsA("GuiObject") and conf.Visible then
								clickBtn(conf)
							end
							break
						end
					end
				end
			end

			if not state.busy then
				setStatus((state.autoSell or state.autoUpgrade or state.autoRebirth) and "Active" or "Idle")
			end
		end)
		task.wait(0.25)
	end
end)
