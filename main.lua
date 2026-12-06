-- Save this file as main.lua
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Remove old UI if re-executed
local existing = playerGui:FindFirstChild("SandAutoUI")
if existing then
	existing:Destroy()
end

local SAND_CFRAME = CFrame.new(0, 5, 0)
local GREEN_CIRCLE_CFRAME = CFrame.new(25, 5, 0)
local running = false

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandAutoUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(220, 130)
frame.Position = UDim2.fromOffset(20, 120)
frame.BackgroundColor3 = Color3.fromRGB(25, 28, 34)
frame.BorderSizePixel = 0
frame.Parent = screenGui

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -20, 0, 34)
toggleBtn.Position = UDim2.fromOffset(10, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 140, 85)
toggleBtn.TextColor3 = Color3.new(1, 1, 1)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 14
toggleBtn.Text = "Auto Sand: OFF"
toggleBtn.Parent = frame

local setSandBtn = Instance.new("TextButton")
setSandBtn.Size = UDim2.new(0.5, -15, 0, 28)
setSandBtn.Position = UDim2.fromOffset(10, 52)
setSandBtn.BackgroundColor3 = Color3.fromRGB(55, 65, 80)
setSandBtn.TextColor3 = Color3.new(1, 1, 1)
setSandBtn.Font = Enum.Font.Gotham
setSandBtn.TextSize = 12
setSandBtn.Text = "Set Sand Pos"
setSandBtn.Parent = frame

local setSellBtn = Instance.new("TextButton")
setSellBtn.Size = UDim2.new(0.5, -15, 0, 28)
setSellBtn.Position = UDim2.new(0.5, 5, 0, 52)
setSellBtn.BackgroundColor3 = Color3.fromRGB(55, 65, 80)
setSellBtn.TextColor3 = Color3.new(1, 1, 1)
setSellBtn.Font = Enum.Font.Gotham
setSellBtn.TextSize = 12
setSellBtn.Text = "Set Circle Pos"
setSellBtn.Parent = frame

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 30)
statusLabel.Position = UDim2.fromOffset(10, 90)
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

local function isBackpackFull()
	local gui = playerGui:FindFirstChild("Gui")
	local popups = gui and gui:FindFirstChild("Popups")
	local fullPopup = popups and popups:FindFirstChild("BackpackFull")
	return fullPopup and fullPopup:IsA("GuiObject") and fullPopup.Visible or false
end

local function moveTo(cf)
	local root = getRoot()
	if root then
		root.CFrame = cf + Vector3.new(0, 3, 0)
	end
end

setSandBtn.MouseButton1Click:Connect(function()
	local root = getRoot()
	if root then
		SAND_CFRAME = root.CFrame
		statusLabel.Text = "Status: Sand Pos Saved"
	end
end)

setSellBtn.MouseButton1Click:Connect(function()
	local root = getRoot()
	if root then
		GREEN_CIRCLE_CFRAME = root.CFrame
		statusLabel.Text = "Status: Circle Pos Saved"
	end
end)

toggleBtn.MouseButton1Click:Connect(function()
	running = not running
	toggleBtn.Text = running and "Auto Sand: ON" or "Auto Sand: OFF"
	toggleBtn.BackgroundColor3 = running and Color3.fromRGB(185, 65, 65) or Color3.fromRGB(45, 140, 85)
	statusLabel.Text = running and "Status: Running..." or "Status: Idle"
end)

task.spawn(function()
	while screenGui.Parent do
		if running then
			if isBackpackFull() then
				statusLabel.Text = "Status: Full -> Green Circle"
				moveTo(GREEN_CIRCLE_CFRAME)
			else
				statusLabel.Text = "Status: Collecting Sand"
				moveTo(SAND_CFRAME)
			end
		end
		task.wait(0.4)
	end
end)
