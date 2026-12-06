local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local existing = playerGui:FindFirstChild("SandAutoUI")
if existing then
	existing:Destroy()
end

local autoSellEnabled = false
local wasFull = false
local savedReturnCFrame = nil

-- Build UI
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandAutoUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(220, 90)
frame.Position = UDim2.fromOffset(20, 120)
frame.BackgroundColor3 = Color3.fromRGB(25, 28, 34)
frame.BorderSizePixel = 0
frame.Parent = screenGui

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -52, 0, 36)
toggleBtn.Position = UDim2.fromOffset(10, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 140, 85)
toggleBtn.TextColor3 = Color3.new(1, 1, 1)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Text = "Auto Sell: OFF"
toggleBtn.Parent = frame

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(32, 36)
closeBtn.Position = UDim2.new(1, -42, 0, 10)
closeBtn.BackgroundColor3 = Color3.fromRGB(165, 50, 50)
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.Text = "X"
closeBtn.Parent = frame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 28)
statusLabel.Position = UDim2.fromOffset(10, 52)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = Color3.fromRGB(210, 215, 225)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Text = "Status: Idle"
statusLabel.Parent = frame

local function getCharacterParts()
	local char = player.Character
	if not char then
		return nil, nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	return root, humanoid
end

local function getSellCFrame()
	local ok, shopBase = pcall(function()
		local children = workspace:GetChildren()
		local target = children[26]
		return target and target:FindFirstChild("ShopBase")
	end)

	if not (ok and shopBase) then
		shopBase = workspace:FindFirstChild("ShopBase", true)
	end

	if shopBase then
		local baseCF
		local topOffset = 4.5
		if shopBase:IsA("BasePart") then
			baseCF = shopBase.CFrame
			topOffset = (shopBase.Size.Y * 0.5) + 3.5
		elseif shopBase:IsA("Model") then
			baseCF = shopBase:GetPivot()
		end
		if baseCF then
			return baseCF + Vector3.new(0, topOffset, 0)
		end
	end

	return nil
end

local function isBackpackFull()
	local gui = playerGui:FindFirstChild("Gui")
	local popups = gui and gui:FindFirstChild("Popups")
	local fullPopup = popups and popups:FindFirstChild("BackpackFull")
	return fullPopup and fullPopup:IsA("GuiObject") and fullPopup.Visible or false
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

toggleBtn.MouseButton1Click:Connect(function()
	autoSellEnabled = not autoSellEnabled
	wasFull = false
	savedReturnCFrame = nil

	local root = getCharacterParts()
	if root and root.Anchored then
		root.Anchored = false
	end

	toggleBtn.Text = autoSellEnabled and "Auto Sell: ON" or "Auto Sell: OFF"
	toggleBtn.BackgroundColor3 = autoSellEnabled and Color3.fromRGB(185, 65, 65) or Color3.fromRGB(45, 140, 85)
	statusLabel.Text = autoSellEnabled and "Status: Collecting Sand" or "Status: Idle"
end)

closeBtn.MouseButton1Click:Connect(function()
	autoSellEnabled = false
	wasFull = false
	savedReturnCFrame = nil

	local root = getCharacterParts()
	if root and root.Anchored then
		root.Anchored = false
	end

	screenGui:Destroy()
end)

task.spawn(function()
	while screenGui.Parent do
		if autoSellEnabled then
			local fullNow = isBackpackFull()
			local root = getCharacterParts()

			-- Backpack just became full: save spot once and teleport to ShopBase once
			if fullNow and not wasFull and root then
				savedReturnCFrame = root.CFrame + Vector3.new(0, 2, 0)
				wasFull = true
				local sellCF = getSellCFrame()
				if sellCF then
					statusLabel.Text = "Status: Selling at ShopBase"
					safeTeleport(sellCF)
				else
					statusLabel.Text = "Status: ShopBase not found"
				end

			-- Still full: let the game finish selling without spamming CFrame
			elseif fullNow and wasFull then
				statusLabel.Text = "Status: Selling..."

			-- Finished selling: teleport back once to saved spot
			elseif not fullNow and wasFull then
				wasFull = false
				if savedReturnCFrame then
					statusLabel.Text = "Status: Returning to Spot"
					safeTeleport(savedReturnCFrame)
					savedReturnCFrame = nil
				end
				task.wait(0.4)
				statusLabel.Text = "Status: Collecting Sand"
			else
				statusLabel.Text = "Status: Collecting Sand"
			end
		end
		task.wait(0.25)
	end
end)
