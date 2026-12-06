local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
local playerGui = player:WaitForChild("PlayerGui")

local parentGui = playerGui
pcall(function()
	if typeof(gethui) == "function" then
		local h = gethui()
		if typeof(h) == "Instance" then parentGui = h end
	end
end)

for _, c in ipairs({ parentGui, playerGui, CoreGui }) do
	pcall(function()
		for _, ch in ipairs(c:GetChildren()) do
			if string.find(ch.Name, "SandHub_", 1, true) then ch:Destroy() end
		end
	end)
end

local sg = Instance.new("ScreenGui")
sg.Name = "SandHub_" .. tostring(math.random(100000, 999999))
sg.ResetOnSpawn = false
sg.DisplayOrder = 999999
sg.Parent = parentGui

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(230, 150)
frame.Position = UDim2.fromOffset(100, 80)
frame.BackgroundColor3 = Color3.fromRGB(22, 26, 35)
frame.Parent = sg
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -34, 0, 30)
title.Position = UDim2.fromOffset(8, 0)
title.BackgroundTransparency = 1
title.Text = "SAND AUTO HUB"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(22, 22)
closeBtn.Position = UDim2.new(1, -26, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(170, 50, 55)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = frame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, -16, 0, 20)
statusLbl.Position = UDim2.fromOffset(8, 34)
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "Status: UI OK"
statusLbl.TextColor3 = Color3.fromRGB(140, 220, 170)
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 12
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Parent = frame

local flags = { sell = false, upgrade = false, rebirth = false }

local function makeToggle(label, y, key)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -16, 0, 26)
	b.Position = UDim2.fromOffset(8, y)
	b.BackgroundColor3 = Color3.fromRGB(38, 44, 58)
	b.Text = label .. ": OFF"
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.Parent = frame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.MouseButton1Click:Connect(function()
		flags[key] = not flags[key]
		b.Text = label .. (flags[key] and ": ON" or ": OFF")
		b.BackgroundColor3 = flags[key] and Color3.fromRGB(35, 130, 80) or Color3.fromRGB(38, 44, 58)
	end)
end

makeToggle("Auto Sell", 58, "sell")
makeToggle("Auto Upgrade", 88, "upgrade")
makeToggle("Auto Rebirth", 118, "rebirth")

closeBtn.MouseButton1Click:Connect(function()
	flags.sell, flags.upgrade, flags.rebirth = false, false, false
	sg:Destroy()
end)

do
	local dragging, dragStart, startPos
	title.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, startPos = true, inp.Position, frame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = inp.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end
