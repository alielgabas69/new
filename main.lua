local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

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
statusLbl.Text = "Status: v2 Ready"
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

local function tapGuiObject(obj)
	if not obj then
		return false
	end
	local target = obj:IsA("GuiButton") and obj or obj:FindFirstChildWhichIsA("GuiButton", true) or obj

	if target:IsA("GuiButton") then
		pcall(function()
			target:Activate()
		end)
		if typeof(firesignal) == "function" then
			for _, sigName in ipairs({ "TouchTap", "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
				pcall(function()
					firesignal(target[sigName])
				end)
			end
		end
		if typeof(getconnections) == "function" then
			for _, sigName in ipairs({ "TouchTap", "MouseButton1Down", "MouseButton1Click", "Activated", "MouseButton1Up" }) do
				pcall(function()
					for _, conn in ipairs(getconnections(target[sigName])) do
						conn:Fire()
					end
				end)
			end
		end
	end

	-- Physical screen tap at the center of the button for LDPlayer / Android
	if target:IsA("GuiObject") and VirtualInputManager then
		local pos = target.AbsolutePosition
		local size = target.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			local cx = pos.X + (size.X * 0.5)
			local cy = pos.Y + (size.Y * 0.5)
			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
				task.wait(0.05)
				VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
			end)
			pcall(function()
				VirtualInputManager:SendTouchEvent(1, 0, cx, cy)
				task.wait(0.05)
				VirtualInputManager:SendTouchEvent(1, 2, cx, cy)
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
	r.AssemblyLinearVelocity = Vector3.zero
	r.AssemblyAngularVelocity = Vector3.zero
	r.CFrame = cf + Vector3.new(0, 1.5, 0)
	task.wait(0.15)
	if hum then
		hum:MoveTo(r.Position + Vector3.new(0.4, 0, 0))
	end
end

local function getCF(inst, y)
	y = y or 2.5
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
	local bestCF, dist = nil, math.huge
	for _, o in ipairs(list) do
		local cf = getCF(o, 2.5)
		if cf then
			local d = (cf.Position - pos).Magnitude
			if d < dist then
				dist = d
				bestCF = cf
			end
		end
	end
	return bestCF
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

local function getCategoryButton(catType)
	local g = playerGui:FindFirstChild("Gui")
	local catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
	if not catFrame then
		return nil
	end
	local names = (catType == "Shovel") and { "Shovel", "Tools", "Shovels", "Tool" } or { "Backpack", "Backpacks" }
	for _, n in ipairs(names) do
		local found = catFrame:FindFirstChild(n, true)
		if found then
			return found
		end
	end
	return nil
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
				tapGuiObject(buyBtn)
				task
