local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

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
statusLbl.Text = "Status: v5 Ready"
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
	btn.Parent = body
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	btn.MouseButton1Click:Connect(function()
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
	end)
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
	local clean = string.gsub(str, "[^%d%.]", "")
	return tonumber(clean)
end

local function getCoins()
	for _, rootGui in ipairs({ playerGui, StarterGui }) do
		for _, desc in ipairs(rootGui:GetDescendants()) do
			if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and (desc.Name:lower():find("coin") or (desc.Parent and desc.Parent.Name:lower():find("coin"))) then
				local val = parseNum(desc.Text)
				if val then
					return val
				end
			end
		end
	end
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, stat in ipairs(ls:GetChildren()) do
			if stat:IsA("ValueBase") and (stat.Name:lower():find("coin") or stat.Name:lower():find("cash") or stat.Name:lower():find("sand")) then
				return tonumber(stat.Value)
			end
		end
	end
	return nil
end

local function getNeededRebirth()
	for _, rootGui in ipairs({ playerGui, StarterGui }) do
		local rb = rootGui:FindFirstChild("Rebirth", true)
		if rb then
			for _, desc in ipairs(rb:GetDescendants()) do
				if desc:IsA("ValueBase") and tonumber(desc.Value) then
					return tonumber(desc.Value)
				end
				if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and parseNum(desc.Text) then
					return parseNum(desc.Text)
				end
			end
		end
	end
	return nil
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
	if btn:IsA("GuiObject") and VirtualInputManager then
		local p = btn.AbsolutePosition
		local s = btn.AbsoluteSize
		if s.X > 0 and s.Y > 0 then
			local x = p.X + s.X * 0.5
			local y = p.Y + s.Y * 0.5
			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
				task.wait(0.05)
				VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
			end)
		end
	end
	return true
end

local function getHrp()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function teleportTo(cf)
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
	task.wait(0.15)
	hrp.Anchored = false
	if hum then
		hum:MoveTo(hrp.Position + Vector3.new(0.4, 0, 0))
	end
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
		return inst:GetPivot() + Vector3.new(0, offsetY, 0)
	end
	return nil
end

local function findNearestCF(list, originPos)
	local best, bestDist = nil, math.huge
	for _, obj in ipairs(list) do
		local cf = getPartCF(obj, 2.5)
		if cf then
			local d = (cf.Position - originPos).Magnitude
			if d < bestDist then
				bestDist = d
				best = cf
			end
		end
	end
	return best
end

local function getSellCF(pos)
	local found = {}
	for _, desc in ipairs(workspace:GetDescendants()) do
		local n = desc.Name:lower()
		if (n:find("sell") or n:find("shopbase")) and (desc:IsA("BasePart") or desc:IsA("Model")) then
			table.insert(found, desc)
		end
	end
	return findNearestCF(found, pos)
end

local function getUpgradeCF(pos)
	local found = {}
	for _, desc in ipairs(workspace:GetDescendants()) do
		local n = desc.Name:lower()
		if n:find("upgrade") and (desc:IsA("BasePart") or desc:IsA("Model")) then
			table.insert(found, desc)
		end
	end
	return findNearestCF(found, pos)
end

local function isBackpackFull()
	for _, desc in ipairs(playerGui:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Name:lower():find("full") and desc.Visible then
			return true
		end
	end
	return false
end

local function findCategoryGui()
	for _, desc in ipairs(playerGui:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Name:lower():find("category") and desc.Visible then
			return desc
		end
	end
	return nil
end

local function findShopGui()
	for _, desc in ipairs(playerGui:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Name:lower():find("upgradesho") or (desc:IsA("GuiObject") and desc.Name:lower():find("shop") and desc.Visible and not desc.Name:lower():find("category")) then
			if desc.Visible then
				return desc
			end
		end
	end
	return nil
end

local function getCategoryBtn(cat)
	local catGui = findCategoryGui() or playerGui:FindFirstChild("SelectUpgradeCategory", true)
	if not catGui then
		return nil
	end
	local candidates = (cat == "Shovel") and { "shovel", "tools", "tool" } or { "backpack", "bag" }
	for _, desc in ipairs(catGui:GetDescendants()) do
		if desc:IsA("GuiButton") or desc:IsA("TextButton") or desc:IsA("ImageButton") then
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
	local baseNum = parseNum(directTxt)
	if baseNum and baseNum > 0 then
		return baseNum
	end
	return nil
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
			if coins and coins >= cost and buyBtn.Visible then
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
	for _, desc in ipairs(playerGui:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible then
			local n = desc.Name:lower()
			local t = (desc:IsA("TextButton") and desc.Text:lower()) or ""
			if (n:find("close") or n:find("back") or t == "x") and desc:FindFirstAncestorWhichIsA("GuiObject") then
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
		pcall(function()
			local hrp = getHrp()
			if hub.autoSell and hrp then
				local full = isBackpackFull()
				if full and not hub.wasFull and not hub.busy then
					hub.busy = true
					hub.wasFull = true
					hub.returnCF = hrp.CFrame + Vector3.new(0, 2, 0)
					local scf = getSellCF(hrp.Position)
					if scf then
						setStatus("Selling")
						teleportTo(scf)
					else
						setStatus("No Sell Zone")
						hub.busy = false
					end
				elseif not full and hub.wasFull then
					hub.wasFull = false
					if hub.returnCF then
						setStatus("Returning")
						teleportTo(hub.returnCF)
						hub.returnCF = nil
					end
					task.wait(0.3)
					hub.busy = false
				end
			end

			if hub.autoUpgrade and hrp and not hub.busy and not hub.wasFull then
				local coins = getCoins()
				local cat = pickCategory(coins)
				if cat then
					hub.busy = true
					local prevCF = hrp.CFrame + Vector3.new(0, 2, 0)
					local hcf = getUpgradeCF(hrp.Position)
					if hcf then
						setStatus("Going Hut -> " .. cat)
						teleportTo(hcf)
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
						teleportTo(prevCF)
						task.wait(0.4)
					else
						setStatus("No Upgrade Hut")
					end
					hub.busy = false
				end
			end

			if hub.autoRebirth and not hub.busy then
				local coins = getCoins()
				local need = getNeededRebirth()
				if coins and need and need > 0 and coins >= need then
					for _, desc in ipairs(playerGui:GetDescendants()) do
						if desc:IsA("GuiButton") and desc.Visible and desc.Name:lower():find("rebirth") then
							pressButton(desc)
							task.wait(0.25)
							break
						end
					end
				end
			end

			if not hub.busy then
				setStatus((hub.autoSell or hub.autoUpgrade or hub.autoRebirth) and "Active" or "Idle")
			end
		end)
		task.wait(0.25)
	end
end)
