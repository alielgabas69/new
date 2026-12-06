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
toggleBtn.Size = UDim2.new(1, -20, 0, 36)
toggleBtn.Position = UDim2.fromOffset(10, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 140, 85)
toggleBtn.TextColor3 = Color3.new(1, 1, 1)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Text = "Auto Sell: OFF"
toggleBtn.Parent = frame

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

local function getRoot()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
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
		if shopBase:IsA("BasePart") then
			return shopBase.CFrame + Vector3.new(0, 3, 0)
		elseif shopBase:IsA("Model") then
			local pivot = shopBase:GetPivot()
			return pivot + Vector3.new(0, 3, 0)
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

local function teleportTo(cf)
	local root = getRoot()
	if root and cf then
		root.CFrame = cf
	end
end

toggleBtn.MouseButton1Click:Connect(function()
	autoSellEnabled = not autoSellEnabled
	wasFull = false
	savedReturnCFrame = nil

	toggleBtn.Text = autoSellEnabled and "Auto Sell: ON" or "Auto Sell: OFF"
	toggleBtn.BackgroundColor3 = autoSellEnabled and Color3.fromRGB(185, 65, 65) or Color3.fromRGB(45, 140, 85)
	statusLabel.Text = autoSellEnabled and "Status: Collecting Sand" or "Status: Idle"
end)

task.spawn(function()
	while screenGui.Parent do
		if autoSellEnabled then
			local fullNow = isBackpackFull()
			local root = getRoot()

			-- Just became full: save current spot and go to ShopBase
			if fullNow and not wasFull and root then
				savedReturnCFrame = root.CFrame
				wasFull = true
				local sellCF = getSellCFrame()
				if sellCF then
					statusLabel.Text = "Status: Selling at ShopBase"
					teleportTo(sellCF)
				else
					statusLabel.Text = "Status: ShopBase not found"
				end

			-- Stay at ShopBase while still full
			elseif fullNow and wasFull then
				local sellCF = getSellCFrame()
				if sellCF then
					statusLabel.Text = "Status: Selling..."
					teleportTo(sellCF)
				end

			-- Just finished selling: return to saved spot
			elseif not fullNow and wasFull then
				wasFull = false
				if savedReturnCFrame then
					statusLabel.Text = "Status: Returning to Spot"
					teleportTo(savedReturnCFrame)
					savedReturnCFrame = nil
				end
				task.wait(0.5)
				statusLabel.Text = "Status: Collecting Sand"
			else
				statusLabel.Text = "Status: Collecting Sand"
			end
		end
		task.wait(0.25)
	end
end)
