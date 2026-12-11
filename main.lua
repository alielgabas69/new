local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
while not player do
	task.wait(0.1)
	player = Players.LocalPlayer
end
local playerGui = player:WaitForChild("PlayerGui")

local CONFIG = {
	HUB_TITLE = "Treasure Hunt Simulator",
	HUB_SUBTITLE = "v6.30  SAND AUTO HUB",
	DEFAULT_CRATE_COST_RUBIES = 1500,
	TARGET_CRATE_NAME = "Tier6Hat",
	TIMER_WALK_DELAY_SECONDS = 20,
	ANTI_AFK_INTERVAL = 60,
	DIG_COOLDOWN_SUCCESS = 0.25,
	DIG_COOLDOWN_FAIL = 0.5,
	OWNERSHIP_CACHE_TTL = 8.0,
	SAND_FOLDER_CACHE_TTL = 2.0,
	SAND_FALLBACK_CACHE_TTL = 8.0,
	ISLAND_CHEST_RADIUS = 140,
}

local function clearDict(t)
	if type(t) == "table" then
		for k in pairs(t) do t[k] = nil end
	end
end

local uiParent = (function()
	local hui
	pcall(function()
		if typeof(gethui) == "function" then
			local res = gethui()
			if typeof(res) == "Instance" then hui = res end
		end
	end)
	if hui then return hui end
	return pcall(function() return CoreGui.Name end) and CoreGui or playerGui
end)()

local runtime = {
	phase = "idle",
	active = true,
	tag = tostring(math.floor(os.clock() * 1000)) .. "_" .. tostring(math.random(1000, 9999)),
	autoSell = false,
	autoUpgrade = false,
	upgradeCategories = { Shovel = true, Backpack = true, Pet = true },
	autoDig = false,
	autoDigChests = false,
	autoRebirth = false,
	autoBuyCrate = false,
	autoOpenCrate = false,
	antiAFK = true,
	selectedChestTypes = {},
	chestWorkerActive = false,
	guiToggleKey = Enum.KeyCode.LeftControl,
	waitingForGuiKey = false,
	statusText = "Idle",
	cratesBoughtCount = 0,
	cratesOpenedCount = 0,
	lastBuyCrateStatus = nil,
	crateInsufficientNotified = false,
	capturedOpenArgs = nil,
	backpackFullSignal = false,
	busy = false,	
	lockOwner = nil,
	sellCooldownUntil = 0,
	upgradeCooldownUntil = 0,
	digCooldownUntil = 0,
	digToolEquipRetryUntil = 0,
	rebirthCooldownUntil = 0,
	buyCrateCooldownUntil = 0,
	openCrateCooldownUntil = 0,
	timerReturnCooldownUntil = 0,
	timerTriggeredThisCycle = false,
	lastTimerSeconds = nil,
	savedDigPosition = nil,
	savedDigCFrame = nil,
	lastKnownRebirthCost = nil,
	ownedCache = {},
	ownershipQueryCache = {},
	skippedCache = {},
	highestBoughtPrice = {},
	sandPartCache = nil,
	sandPartCacheAt = 0,
	sandPartCacheTtl = CONFIG.SAND_FOLDER_CACHE_TTL,
	latestBoughtItem = { Shovel = nil, Backpack = nil, Pet = nil },
	equippedLatestForCategory = { Shovel = false, Backpack = false, Pet = false },
	connections = {},
}

if _G.SandHubRuntime then
	local old = _G.SandHubRuntime
	old.active, old.autoSell, old.autoUpgrade, old.autoDig, old.autoDigChests, old.autoRebirth, old.autoBuyCrate, old.autoOpenCrate, old.antiAFK =
		false, false, false, false, false, false, false, false, false
	if type(old.connections) == "table" then
		for _, conn in ipairs(old.connections) do pcall(function() conn:Disconnect() end) end
	end
end

for _, container in ipairs({ uiParent, playerGui, CoreGui }) do
	pcall(function()
		for _, child in ipairs(container:GetChildren()) do
			if string.find(child.Name, "SandHubUI_", 1, true) then child:Destroy() end
		end
	end)
end

_G.SandHubRuntime = runtime

local function trackConn(conn)
	if conn then table.insert(runtime.connections, conn) end
	return conn
end

local function cleanupConns()
	for _, conn in ipairs(runtime.connections) do pcall(function() conn:Disconnect() end) end
	clearDict(runtime.connections)
end

-- Non-stiff character state helper
local function restoreCharacterMovementState(char)
	char = char or player.Character
	if not char then return end
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if part.Name == "HumanoidRootPart" then
				part.Anchored = false
			end
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end

	if root then
		root.Anchored = false
	end

	if hum then
		hum.PlatformStand = false
		hum.Sit = false
		hum.AutoRotate = true
		local state = hum:GetState()
		if state == Enum.HumanoidStateType.PlatformStanding
			or state == Enum.HumanoidStateType.Physics
			or state == Enum.HumanoidStateType.Seated
			or state == Enum.HumanoidStateType.FallingDown
			or state == Enum.HumanoidStateType.Ragdoll then
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
	end

	local animate = char:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") and not animate.Enabled then
		animate.Enabled = true
	end
end

restoreCharacterMovementState(player.Character)
trackConn(player.CharacterAdded:Connect(function(newChar)
	if not runtime.active then return end
	task.wait(0.15)
	restoreCharacterMovementState(newChar)
end))

-- Anti-AFK: enabled by default; the Control toggle remains the user's override.
local function performAntiAFK()
	if not runtime.active or not runtime.antiAFK or _G.SandHubRuntime ~= runtime then return false end
	local worked = false
	pcall(function()
		VirtualUser:CaptureController()
		local camera = workspace.CurrentCamera
		local cameraCFrame = camera and camera.CFrame or CFrame.new()
		VirtualUser:Button2Down(Vector2.new(0, 0), cameraCFrame)
		task.wait(0.08)
		VirtualUser:Button2Up(Vector2.new(0, 0), cameraCFrame)
		worked = true
	end)
	if not worked then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
			worked = true
		end)
	end
	return worked
end

if player and player.Idled then
	trackConn(player.Idled:Connect(function()
		if runtime.antiAFK then performAntiAFK() end
	end))
end

task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime do
		task.wait(CONFIG.ANTI_AFK_INTERVAL)
		if runtime.active and runtime.antiAFK and _G.SandHubRuntime == runtime then
			performAntiAFK()
		end
	end
end)

local function resetUpgradeProgress()
	clearDict(runtime.ownedCache)
	clearDict(runtime.ownershipQueryCache)
	clearDict(runtime.skippedCache)
	clearDict(runtime.highestBoughtPrice)
	for k in pairs(runtime.latestBoughtItem) do runtime.latestBoughtItem[k] = nil end
	for k in pairs(runtime.equippedLatestForCategory) do runtime.equippedLatestForCategory[k] = false end
end

local eventsFolder = ReplicatedStorage:WaitForChild("Events", 5)
local cratesFolder = ReplicatedStorage:FindFirstChild("Crates")
local tier6HatCrateInst = cratesFolder and cratesFolder:FindFirstChild(CONFIG.TARGET_CRATE_NAME)
local areaSellRemote = eventsFolder and eventsFolder:FindFirstChild("AreaSell")
local backpackFullRemote = eventsFolder and eventsFolder:FindFirstChild("BackpackFull")
local checkIfOwnedRemote = eventsFolder and eventsFolder:FindFirstChild("CheckIfOwned")
local checkoutRemote = eventsFolder and eventsFolder:FindFirstChild("Checkout")
local rebirthRemote = eventsFolder and eventsFolder:FindFirstChild("Rebirth")
local buyCrateRemote = eventsFolder and eventsFolder:FindFirstChild("BuyCrate")
local sendOpenCrateRemote = eventsFolder and eventsFolder:FindFirstChild("SendOpenCrate")

if backpackFullRemote and backpackFullRemote:IsA("RemoteEvent") then
	trackConn(backpackFullRemote.OnClientEvent:Connect(function()
		if not runtime.active then return end
		runtime.backpackFullSignal = true
		if runtime.autoSell then runtime.sellCooldownUntil = 0 end
	end))
end

pcall(function()
	if typeof(hookmetamethod) == "function" and typeof(getnamecallmethod) == "function" then
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			local isExternalCaller = (typeof(checkcaller) ~= "function") or (not checkcaller())
			if runtime.active and isExternalCaller and getnamecallmethod() == "FireServer"
				and sendOpenCrateRemote and rawequal(self, sendOpenCrateRemote) then
				runtime.capturedOpenArgs = table.pack(...)
			end
			return oldNamecall(self, ...)
		end)
	end
end)

local function parseNumber(raw)
	if type(raw) == "number" then return raw end
	if type(raw) ~= "string" then return nil end
	local lower = string.lower(raw):gsub(",", "")
	local amount, suffix = lower:match("([%d]+%.?[%d]*)%s*([kmbt])")
	if not amount then amount, suffix = lower:match("([%d]+%.?[%d]*)"), nil end
	local num = amount and tonumber(amount)
	if not num then return nil end
	local mult = { k = 1e3, m = 1e6, b = 1e9, t = 1e12 }
	return num * (mult[suffix] or 1)
end

local function readNumericNode(node)
	if not node then return nil end
	if node:IsA("ValueBase") then
		local value = tonumber(node.Value)
		if value ~= nil then return value end
	end
	if node:IsA("TextLabel") or node:IsA("TextButton") or node:IsA("TextBox") then
		local value = parseNumber(node.Text)
		if value ~= nil then return value end
	end
	for _, descendant in ipairs(node:GetDescendants()) do
		if descendant:IsA("ValueBase") then
			local value = tonumber(descendant.Value)
			if value ~= nil then return value end
		elseif descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("TextBox") then
			local value = parseNumber(descendant.Text)
			if value ~= nil then return value end
		end
	end
	return nil
end

local function getGuiRoot(subPathList)
	local function searchRoot(rootGui)
		local cur = rootGui
		for _, seg in ipairs(subPathList) do
			cur = cur and cur:FindFirstChild(seg)
			if not cur then return nil end
		end
		return cur
	end

	-- Search each root independently. ipairs stops at the first nil entry.
	local found = searchRoot(playerGui:FindFirstChild("Gui"))
	if found then return found end
	return searchRoot(StarterGui:FindFirstChild("Gui"))
end

local function activateGuiControl(node)
	if not node then return false end
	local function fireBtn(btn)
		pcall(function() btn:Activate() end)
		if typeof(firesignal) == "function" then
			pcall(function()
				firesignal(btn.MouseButton1Click)
				firesignal(btn.MouseButton1Down)
				firesignal(btn.MouseButton1Up)
				firesignal(btn.Activated)
			end)
		end
	end
	if node:IsA("GuiButton") then fireBtn(node) end
	for _, d in ipairs(node:GetDescendants()) do
		if d:IsA("GuiButton") then fireBtn(d) end
	end
	return true
end

local function getRootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getPlayerRubies()
	local val = readNumericNode(getGuiRoot({ "Buttons", "Rubies" }))
	if val ~= nil then return val end
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			if stat:IsA("ValueBase") and string.find(string.lower(stat.Name), "ruby", 1, true) then
				local num = tonumber(stat.Value)
				if num ~= nil then return num end
			end
		end
	end
	return nil
end

local function getCrateRubyPrice() return CONFIG.DEFAULT_CRATE_COST_RUBIES end

local function getTier6HatAmount()
	local node = getGuiRoot({ "Crates", "HatCratesFrame", "Scroll", CONFIG.TARGET_CRATE_NAME, "Amount" })
	local val = readNumericNode(node)
	return val ~= nil and math.max(0, math.floor(val)) or nil
end

local function getPlayerCoins()
	-- The game's UpgradeShop coin label is the primary source; Buttons.Coins is the fallback.
	local candidates = {
		getGuiRoot({ "UpgradeShop", "Coins" }),
		getGuiRoot({ "Buttons", "Coins" }),
	}
	for _, node in ipairs(candidates) do
		local value = readNumericNode(node)
		if value ~= nil and value >= 0 then return value end
	end

	-- Value-based leaderstats are reliable when the GUI has not loaded yet.
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		for _, stat in ipairs(leaderstats:GetChildren()) do
			local name = string.lower(stat.Name)
			if stat:IsA("ValueBase") and (name == "coins" or name == "coin" or name == "cash" or name == "money") then
				local value = tonumber(stat.Value)
				if value ~= nil and value >= 0 then return value end
			end
		end
	end
	return nil
end

local function getRebirthCost()
	local neededNode = getGuiRoot({ "Rebirth", "Needed" })
	if not neededNode then return nil end

	-- Prefer the exact Coins child. Do not scan the whole Needed panel blindly:
	-- it may contain current progress or decorative text, not the required cost.
	local exactCoinsNode = neededNode:FindFirstChild("Coins")
	local exactCost = readNumericNode(exactCoinsNode)
	if exactCost ~= nil and exactCost > 0 then return exactCost end

	-- Support alternate explicit cost-value names inside Needed, but never use an
	-- arbitrary first number from the panel.
	local acceptedNames = {
		RequiredCoins = true, RebirthCost = true, Cost = true, Required = true, Amount = true,
	}
	for _, descendant in ipairs(neededNode:GetDescendants()) do
		if acceptedNames[descendant.Name] then
			local value = readNumericNode(descendant)
			if value ~= nil and value > 0 then return value end
		end
	end

	-- If Needed itself is a text value (rather than a container), it is safe to read.
	if neededNode:IsA("TextLabel") or neededNode:IsA("TextButton") or neededNode:IsA("ValueBase") then
		local directCost = readNumericNode(neededNode)
		if directCost ~= nil and directCost > 0 then return directCost end
	end
	return nil
end

local function getRebirthCount()
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then return nil end
	for _, stat in ipairs(leaderstats:GetChildren()) do
		local name = string.lower(stat.Name)
		if stat:IsA("ValueBase") and (name == "rebirths" or name == "rebirth" or name == "rebirthcount") then
			local value = tonumber(stat.Value)
			if value ~= nil then return value end
		end
	end
	return nil
end

-- ============================================================================
-- MODERN SIDEBAR UI (Matching Screenshot Theme + Working Collapsible Arrows)
-- ============================================================================
local THEME = {
	WindowBg = Color3.fromRGB(24, 26, 31),
	TopBarBg = Color3.fromRGB(20, 22, 26),
	SidebarBg = Color3.fromRGB(22, 24, 29),
	NavActiveBg = Color3.fromRGB(36, 40, 48),
	AccentBlue = Color3.fromRGB(56, 132, 244),
	CardBg = Color3.fromRGB(32, 35, 42),
	CardBorder = Color3.fromRGB(48, 52, 62),
	TextPrimary = Color3.fromRGB(240, 242, 246),
	TextSecondary = Color3.fromRGB(152, 158, 170),
	SwitchTrackOff = Color3.fromRGB(20, 22, 26),
	SwitchTrackOn = Color3.fromRGB(44, 118, 224),
	SwitchKnobOff = Color3.fromRGB(150, 156, 168),
	SwitchKnobOn = Color3.fromRGB(245, 247, 250),
}

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SandHubUI_" .. runtime.tag
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 999999
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
screenGui.Parent = uiParent

local WIN_W, WIN_H = 560, 400
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromOffset(WIN_W, WIN_H)
mainFrame.Position = UDim2.fromOffset(110, 85)
mainFrame.BackgroundColor3 = THEME.WindowBg
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.ZIndex = 2
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 10)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = THEME.CardBorder
mainStroke.Thickness = 1
mainStroke.Parent = mainFrame

-- Top Header Bar
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 42)
topBar.BackgroundColor3 = THEME.TopBarBg
topBar.BorderSizePixel = 0
topBar.Active = true
topBar.ZIndex = 10
topBar.Parent = mainFrame

local topDivider = Instance.new("Frame")
topDivider.Size = UDim2.new(1, 0, 0, 1)
topDivider.Position = UDim2.new(0, 0, 1, -1)
topDivider.BackgroundColor3 = THEME.CardBorder
topDivider.BorderSizePixel = 0
topDivider.ZIndex = 11
topDivider.Parent = topBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(0, 215, 1, 0)
titleLabel.Position = UDim2.fromOffset(18, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = CONFIG.HUB_TITLE
titleLabel.TextColor3 = THEME.TextPrimary
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 14
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.ZIndex = 11
titleLabel.Parent = topBar

local subTitleLabel = Instance.new("TextLabel")
subTitleLabel.Size = UDim2.new(0, 190, 1, 0)
subTitleLabel.Position = UDim2.fromOffset(234, 1)
subTitleLabel.BackgroundTransparency = 1
subTitleLabel.Text = CONFIG.HUB_SUBTITLE
subTitleLabel.TextColor3 = THEME.TextSecondary
subTitleLabel.Font = Enum.Font.Gotham
subTitleLabel.TextSize = 11
subTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
subTitleLabel.ZIndex = 11
subTitleLabel.Parent = topBar

local function makeHeaderBtn(symbol, rightOffset)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(28, 28)
	btn.Position = UDim2.new(1, rightOffset, 0.5, -14)
	btn.BackgroundTransparency = 1
	btn.Text = symbol
	btn.TextColor3 = THEME.TextSecondary
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = symbol == "X" and 14 or 16
	btn.AutoButtonColor = false
	btn.ZIndex = 12
	btn.Parent = topBar

	trackConn(btn.MouseEnter:Connect(function()
		btn.TextColor3 = symbol == "X" and Color3.fromRGB(240, 90, 95) or THEME.TextPrimary
	end))
	trackConn(btn.MouseLeave:Connect(function()
		btn.TextColor3 = THEME.TextSecondary
	end))
	return btn
end

local minBtn = makeHeaderBtn("-", -66)
local closeBtn = makeHeaderBtn("X", -34)

-- Body Container
local bodyContainer = Instance.new("Frame")
bodyContainer.Size = UDim2.new(1, 0, 1, -42)
bodyContainer.Position = UDim2.fromOffset(0, 42)
bodyContainer.BackgroundTransparency = 1
bodyContainer.ZIndex = 4
bodyContainer.Parent = mainFrame

-- Left Sidebar
local SIDEBAR_W = 152
local sidebar = Instance.new("Frame")
sidebar.Name = "Sidebar"
sidebar.Size = UDim2.new(0, SIDEBAR_W, 1, 0)
sidebar.BackgroundColor3 = THEME.SidebarBg
sidebar.BorderSizePixel = 0
sidebar.Visible = true
sidebar.Active = true
sidebar.ClipsDescendants = false
sidebar.ZIndex = 20
sidebar.Parent = bodyContainer

local sideDivider = Instance.new("Frame")
sideDivider.Name = "SidebarDivider"
sideDivider.Size = UDim2.new(0, 1, 1, 0)
sideDivider.Position = UDim2.fromOffset(SIDEBAR_W - 1, 0)
sideDivider.BackgroundColor3 = THEME.CardBorder
sideDivider.BorderSizePixel = 0
sideDivider.ZIndex = 22
-- Keep the divider outside the sidebar's UIListLayout.
-- If it is parented to sidebar, its full-height size consumes the first
-- layout slot and pushes Main/Crates/Upgrades/Control below the visible area.
sideDivider.Parent = bodyContainer

local navLayout = Instance.new("UIListLayout")
navLayout.Padding = UDim.new(0, 6)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
navLayout.VerticalAlignment = Enum.VerticalAlignment.Top
navLayout.Parent = sidebar

local navPad = Instance.new("UIPadding")
navPad.PaddingTop = UDim.new(0, 12)
navPad.PaddingLeft = UDim.new(0, 8)
navPad.PaddingRight = UDim.new(0, 9)
navPad.Parent = sidebar

-- Content Area (Right)
local contentHolder = Instance.new("Frame")
contentHolder.Name = "ContentHolder"
contentHolder.Size = UDim2.new(1, -SIDEBAR_W, 1, 0)
contentHolder.Position = UDim2.fromOffset(SIDEBAR_W, 0)
contentHolder.BackgroundTransparency = 1
contentHolder.ZIndex = 10
contentHolder.Parent = bodyContainer

local tabPages = {}
local navButtons = {}

local function switchTab(tabName)
	for name, page in pairs(tabPages) do
		page.Visible = (name == tabName)
	end
	for name, info in pairs(navButtons) do
		local isSelected = (name == tabName)
		info.btn.BackgroundColor3 = isSelected and THEME.NavActiveBg or THEME.SidebarBg
		info.btn.BackgroundTransparency = isSelected and 0 or 1
		info.accent.Visible = isSelected
		info.label.TextColor3 = isSelected and THEME.TextPrimary or THEME.TextSecondary
	end
end

local function createTab(tabName, orderIdx)
	local navBtn = Instance.new("TextButton")
	navBtn.Name = "Nav_" .. tabName
	navBtn.LayoutOrder = orderIdx
	navBtn.Size = UDim2.new(1, 0, 0, 36)
	navBtn.BackgroundColor3 = THEME.NavActiveBg
	navBtn.BackgroundTransparency = 1
	navBtn.BorderSizePixel = 0
	navBtn.Text = ""
	navBtn.AutoButtonColor = false
	navBtn.Visible = true
	navBtn.Active = true
	navBtn.Selectable = true
	navBtn.ZIndex = 21
	navBtn.Parent = sidebar
	Instance.new("UICorner", navBtn).CornerRadius = UDim.new(0, 7)

	local accentBar = Instance.new("Frame")
	accentBar.Size = UDim2.new(0, 3, 0, 18)
	accentBar.Position = UDim2.new(0, 0, 0.5, -9)
	accentBar.BackgroundColor3 = THEME.AccentBlue
	accentBar.BorderSizePixel = 0
	accentBar.Visible = false
	accentBar.ZIndex = 22
	accentBar.Parent = navBtn
	Instance.new("UICorner", accentBar).CornerRadius = UDim.new(1, 0)

	local txtLbl = Instance.new("TextLabel")
	txtLbl.Size = UDim2.new(1, -20, 1, 0)
	txtLbl.Position = UDim2.fromOffset(14, 0)
	txtLbl.BackgroundTransparency = 1
	txtLbl.Text = tabName
	txtLbl.TextColor3 = THEME.TextSecondary
	txtLbl.Font = Enum.Font.GothamMedium
	txtLbl.TextSize = 13
	txtLbl.TextXAlignment = Enum.TextXAlignment.Left
	txtLbl.ZIndex = 22
	txtLbl.Parent = navBtn

	local page = Instance.new("ScrollingFrame")
	page.Name = "Page_" .. tabName
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = THEME.CardBorder
	page.CanvasSize = UDim2.fromOffset(0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.ZIndex = 6
	page.Parent = contentHolder

	local pagePad = Instance.new("UIPadding")
	pagePad.PaddingTop = UDim.new(0, 12)
	pagePad.PaddingBottom = UDim.new(0, 14)
	pagePad.PaddingLeft = UDim.new(0, 12)
	pagePad.PaddingRight = UDim.new(0, 14)
	pagePad.Parent = page

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.Padding = UDim.new(0, 8)
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Parent = page

	tabPages[tabName] = page
	navButtons[tabName] = { btn = navBtn, accent = accentBar, label = txtLbl }

	trackConn(navBtn.Activated:Connect(function()
		switchTab(tabName)
	end))

	return page
end

-- Clickable collapsible section header: clicking toggles arrow ("v" <-> ">") and hides/shows member cards
local function createCollapsibleSection(parentPage, sectionTitle, orderIdx)
	local bannerBtn = Instance.new("TextButton")
	bannerBtn.LayoutOrder = orderIdx
	bannerBtn.Size = UDim2.new(1, 0, 0, 34)
	bannerBtn.BackgroundColor3 = THEME.TopBarBg
	bannerBtn.BorderSizePixel = 0
	bannerBtn.Text = ""
	bannerBtn.AutoButtonColor = false
	bannerBtn.ZIndex = 7
	bannerBtn.Parent = parentPage
	Instance.new("UICorner", bannerBtn).CornerRadius = UDim.new(0, 7)

	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.CardBorder
	stroke.Thickness = 1
	stroke.Parent = bannerBtn

	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromOffset(20, 20)
	arrow.Position = UDim2.new(0, 10, 0.5, -10)
	arrow.BackgroundTransparency = 1
	arrow.Text = "v"
	arrow.TextColor3 = THEME.AccentBlue
	arrow.Font = Enum.Font.GothamBold
	arrow.TextSize = 13
	arrow.ZIndex = 8
	arrow.Parent = bannerBtn

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -38, 1, 0)
	lbl.Position = UDim2.fromOffset(32, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = sectionTitle
	lbl.TextColor3 = THEME.TextPrimary
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.ZIndex = 8
	lbl.Parent = bannerBtn

	local members = {}
	local expanded = true

	local function setExpanded(isOpen)
		expanded = isOpen
		arrow.Text = expanded and "v" or ">"
		for _, item in ipairs(members) do
			if item and item.Parent then
				item.Visible = expanded
			end
		end
	end

	trackConn(bannerBtn.Activated:Connect(function()
		setExpanded(not expanded)
	end))

	return {
		register = function(guiObj)
			table.insert(members, guiObj)
			return guiObj
		end,
		setExpanded = setExpanded,
	}
end

local function addToggleCard(parentPage, section, title, subtitle, orderIdx, initialState, onToggle)
	local card = Instance.new("Frame")
	card.LayoutOrder = orderIdx
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = THEME.CardBg
	card.BorderSizePixel = 0
	card.ZIndex = 7
	card.Parent = parentPage
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
	if section then section.register(card) end

	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.CardBorder
	stroke.Thickness = 1
	stroke.Parent = card

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -72, 0, 20)
	titleLbl.Position = UDim2.fromOffset(14, 9)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = title
	titleLbl.TextColor3 = THEME.TextPrimary
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 8
	titleLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.Size = UDim2.new(1, -72, 0, 18)
	descLbl.Position = UDim2.fromOffset(14, 29)
	descLbl.BackgroundTransparency = 1
	descLbl.Text = subtitle
	descLbl.TextColor3 = THEME.TextSecondary
	descLbl.Font = Enum.Font.Gotham
	descLbl.TextSize = 11
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextTruncate = Enum.TextTruncate.AtEnd
	descLbl.ZIndex = 8
	descLbl.Parent = card

	local track = Instance.new("TextButton")
	track.Size = UDim2.fromOffset(42, 22)
	track.Position = UDim2.new(1, -54, 0.5, -11)
	track.BackgroundColor3 = initialState and THEME.SwitchTrackOn or THEME.SwitchTrackOff
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.ZIndex = 8
	track.Parent = card
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = THEME.CardBorder
	trackStroke.Thickness = 1
	trackStroke.Parent = track

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(16, 16)
	knob.Position = initialState and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
	knob.BackgroundColor3 = initialState and THEME.SwitchKnobOn or THEME.SwitchKnobOff
	knob.BorderSizePixel = 0
	knob.ZIndex = 9
	knob.Parent = track
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local state = initialState == true
	local function setVisual(val)
		state = val
		pcall(function()
			TweenService:Create(track, TweenInfo.new(0.14), {
				BackgroundColor3 = state and THEME.SwitchTrackOn or THEME.SwitchTrackOff,
			}):Play()
			TweenService:Create(knob, TweenInfo.new(0.14), {
				Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8),
				BackgroundColor3 = state and THEME.SwitchKnobOn or THEME.SwitchKnobOff,
			}):Play()
		end)
	end

	local lastPress = 0
	trackConn(track.Activated:Connect(function()
		local now = os.clock()
		if now - lastPress < 0.15 then return end
		lastPress = now
		local nextState = not state
		setVisual(nextState)
		if onToggle then onToggle(nextState) end
	end))

	return { card = card, setVisual = setVisual }
end

local function addActionButtonCard(parentPage, section, title, subtitle, buttonText, orderIdx, onClick)
	local card = Instance.new("Frame")
	card.LayoutOrder = orderIdx
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = THEME.CardBg
	card.BorderSizePixel = 0
	card.ZIndex = 7
	card.Parent = parentPage
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
	if section then section.register(card) end

	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.CardBorder
	stroke.Thickness = 1
	stroke.Parent = card

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -104, 0, 20)
	titleLbl.Position = UDim2.fromOffset(14, 9)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Text = title
	titleLbl.TextColor3 = THEME.TextPrimary
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.ZIndex = 8
	titleLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.Size = UDim2.new(1, -104, 0, 18)
	descLbl.Position = UDim2.fromOffset(14, 29)
	descLbl.BackgroundTransparency = 1
	descLbl.Text = subtitle
	descLbl.TextColor3 = THEME.TextSecondary
	descLbl.Font = Enum.Font.Gotham
	descLbl.TextSize = 11
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextTruncate = Enum.TextTruncate.AtEnd
	descLbl.ZIndex = 8
	descLbl.Parent = card

	local actionBtn = Instance.new("TextButton")
	actionBtn.Size = UDim2.fromOffset(78, 28)
	actionBtn.Position = UDim2.new(1, -90, 0.5, -14)
	actionBtn.BackgroundColor3 = THEME.AccentBlue
	actionBtn.BorderSizePixel = 0
	actionBtn.Text = buttonText
	actionBtn.TextColor3 = THEME.TextPrimary
	actionBtn.Font = Enum.Font.GothamBold
	actionBtn.TextSize = 11
	actionBtn.ZIndex = 8
	actionBtn.Parent = card
	Instance.new("UICorner", actionBtn).CornerRadius = UDim.new(0, 6)

	trackConn(actionBtn.Activated:Connect(function()
		if onClick then onClick() end
	end))
	return card
end

local function addKeybindCard(parentPage, section, title, subtitle, orderIdx, initialKey, onKeyChosen)
	local card = Instance.new("Frame")
	card.LayoutOrder = orderIdx
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = THEME.CardBg
	card.BorderSizePixel = 0
	card.ZIndex = 7
	card.Parent = parentPage
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
	if section then section.register(card) end

	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.CardBorder
	stroke.Thickness = 1
	stroke.Parent = card

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -132, 0, 20)
	titleLabel.Position = UDim2.fromOffset(14, 8)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = title
	titleLabel.TextColor3 = THEME.TextPrimary
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 13
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 8
	titleLabel.Parent = card

	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -132, 0, 18)
	descLabel.Position = UDim2.fromOffset(14, 29)
	descLabel.BackgroundTransparency = 1
	descLabel.Text = subtitle
	descLabel.TextColor3 = THEME.TextSecondary
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 10
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.TextTruncate = Enum.TextTruncate.AtEnd
	descLabel.ZIndex = 8
	descLabel.Parent = card

	local keyButton = Instance.new("TextButton")
	keyButton.Size = UDim2.fromOffset(108, 28)
	keyButton.Position = UDim2.new(1, -120, 0.5, -14)
	keyButton.BackgroundColor3 = THEME.TopBarBg
	keyButton.BorderSizePixel = 0
	keyButton.Text = initialKey.Name
	keyButton.TextColor3 = THEME.TextPrimary
	keyButton.Font = Enum.Font.GothamBold
	keyButton.TextSize = 11
	keyButton.ZIndex = 8
	keyButton.Parent = card
	Instance.new("UICorner", keyButton).CornerRadius = UDim.new(0, 6)
	local keyStroke = Instance.new("UIStroke")
	keyStroke.Color = THEME.CardBorder
	keyStroke.Thickness = 1
	keyStroke.Parent = keyButton

	trackConn(keyButton.Activated:Connect(function()
		runtime.waitingForGuiKey = true
		keyButton.Text = "Press a key..."
	end))
	return {
		card = card,
		setKey = function(keyCode)
			keyButton.Text = keyCode.Name
			if onKeyChosen then onKeyChosen(keyCode) end
		end,
		setWaiting = function()
			keyButton.Text = "Press a key..."
		end,
		setCancelled = function(keyCode)
			keyButton.Text = keyCode.Name
		end,
	}
end

-- Create Tabs
local mainPage = createTab("Main", 1)
local upgradesPage = createTab("Upgrades", 2)
local chestsPage = createTab("Chests", 3)
local cratesPage = createTab("Crates", 4)
local controlPage = createTab("Control", 5)

-- MAIN TAB
local autoFarmSection = createCollapsibleSection(mainPage, "Auto Farm", 1)

local statusCard = Instance.new("Frame")
statusCard.LayoutOrder = 2
statusCard.Size = UDim2.new(1, 0, 0, 124)
statusCard.BackgroundColor3 = THEME.CardBg
statusCard.BorderSizePixel = 0
statusCard.ZIndex = 7
statusCard.Parent = mainPage
Instance.new("UICorner", statusCard).CornerRadius = UDim.new(0, 8)
autoFarmSection.register(statusCard)

local statusStroke = Instance.new("UIStroke")
statusStroke.Color = THEME.CardBorder
statusStroke.Thickness = 1
statusStroke.Parent = statusCard

local statusHeader = Instance.new("TextLabel")
statusHeader.Size = UDim2.new(1, -24, 0, 20)
statusHeader.Position = UDim2.fromOffset(14, 10)
statusHeader.BackgroundTransparency = 1
statusHeader.Text = "Status"
statusHeader.TextColor3 = THEME.TextPrimary
statusHeader.Font = Enum.Font.GothamBold
statusHeader.TextSize = 13
statusHeader.TextXAlignment = Enum.TextXAlignment.Left
statusHeader.ZIndex = 8
statusHeader.Parent = statusCard

local statusDetailsLabel = Instance.new("TextLabel")
statusDetailsLabel.Size = UDim2.new(1, -24, 0, 88)
statusDetailsLabel.Position = UDim2.fromOffset(14, 31)
statusDetailsLabel.BackgroundTransparency = 1
statusDetailsLabel.Text = "State: Ready\nCrates bought: 0  |  Opened: 0\nCoins: --  |  Rubies: --\nCurrent Shovel: Not equipped"
statusDetailsLabel.TextColor3 = THEME.TextSecondary
statusDetailsLabel.Font = Enum.Font.Gotham
statusDetailsLabel.TextSize = 12
statusDetailsLabel.TextXAlignment = Enum.TextXAlignment.Left
statusDetailsLabel.TextYAlignment = Enum.TextYAlignment.Top
statusDetailsLabel.TextWrapped = true
statusDetailsLabel.TextTruncate = Enum.TextTruncate.AtEnd
statusDetailsLabel.LineHeight = 1.15
statusDetailsLabel.ZIndex = 8
statusDetailsLabel.Parent = statusCard

local function anyToggleEnabled()
	return runtime.autoSell or runtime.autoUpgrade or runtime.autoDig or runtime.autoDigChests
		or runtime.autoRebirth or runtime.autoBuyCrate or runtime.autoOpenCrate
end

local function refreshStatusCard()
	if not (statusDetailsLabel and statusDetailsLabel.Parent and runtime.active and _G.SandHubRuntime == runtime) then
		return
	end
	local coins = getPlayerCoins()
	local rubies = getPlayerRubies()
	local coinsStr = coins and tostring(math.floor(coins)) or "--"
	local rubiesStr = rubies and tostring(math.floor(rubies)) or "--"
	-- Show the shovel that is actually equipped, not merely the last one purchased.
	local currentShovel = "Not equipped"
	local character = player.Character
	if character then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") and child:FindFirstChild("RemoteClick", true) then
				currentShovel = child.Name
				break
			end
		end
	end

	statusDetailsLabel.Text = string.format(
		"State: %s\nCrates bought: %d  |  Opened: %d\nCoins: %s  |  Rubies: %s\nCurrent Shovel: %s",
		tostring(runtime.statusText),
		runtime.cratesBoughtCount,
		runtime.cratesOpenedCount,
		coinsStr,
		rubiesStr,
		currentShovel
	)
end

local function setStatus(value)
	value = tostring(value)
	-- Avoid needlessly refreshing the State line when the status has not changed.
	if runtime.statusText == value then return end
	runtime.statusText = value
	refreshStatusCard()
end

local function bindRuntimeToggle(page, section, title, subtitle, orderIdx, stateKey)
	return addToggleCard(page, section, title, subtitle, orderIdx, runtime[stateKey], function(enabled)
		runtime[stateKey] = enabled
		local cdKey = stateKey .. "CooldownUntil"
		if runtime[cdKey] ~= nil then runtime[cdKey] = 0 end
		if stateKey == "autoBuyCrate" then
			runtime.lastBuyCrateStatus = nil
			runtime.crateInsufficientNotified = false
		elseif stateKey == "autoDig" then
			-- The timer watcher is controlled by the user's Auto Dig toggle.
			-- Reset its observation state so disabling it cannot trigger a stale 0:00 event.
			runtime.lastTimerSeconds = nil
			runtime.timerTriggeredThisCycle = false
			if not enabled then
				runtime.digCooldownUntil = 0
			end
		elseif stateKey == "autoDigChests" then
			-- Chest automation no longer captures or restores an old CFrame.
			-- This avoids snapping/anchoring the character at a stale position and
			-- lets normal Auto Dig resume beneath the character's current position.
		end
		setStatus(anyToggleEnabled() and "Active" or "Idle")
	end)
end

bindRuntimeToggle(mainPage, autoFarmSection, "Auto Dig", "Automatically digs the sand block directly beneath you", 3, "autoDig")
bindRuntimeToggle(mainPage, autoFarmSection, "Auto Sell", "Sell automatically when the backpack is full", 4, "autoSell")
bindRuntimeToggle(mainPage, autoFarmSection, "Auto Rebirth", "Automatically rebirths once required coins are reached", 5, "autoRebirth")

-- CHESTS TAB
local chestsSection = createCollapsibleSection(chestsPage, "Chest Automation", 1)
bindRuntimeToggle(chestsPage, chestsSection, "Auto Dig Chests", "Finds and digs selected chest types throughout this SandBlocks area", 2, "autoDigChests")

-- Populate Chest Type Selection from every usable template in ReplicatedStorage.Chests.
local chestTemplatesFolder = ReplicatedStorage:FindFirstChild("Chests")
local chestTypeNames = {}
if chestTemplatesFolder then
	for _, template in ipairs(chestTemplatesFolder:GetChildren()) do
		local hasChestMesh = false
		for _, descendant in ipairs(template:GetDescendants()) do
			if descendant.Name == "Chest" and (descendant:IsA("SpecialMesh") or descendant:IsA("MeshPart")) then
				hasChestMesh = true
				break
			end
		end
		if hasChestMesh then
			table.insert(chestTypeNames, template.Name)
			runtime.selectedChestTypes[template.Name] = runtime.selectedChestTypes[template.Name] ~= false
		end
	end
end
table.sort(chestTypeNames)
local chestTypesSection = createCollapsibleSection(chestsPage, "Chest Type Selection", 3)
if #chestTypeNames == 0 then
	local noTypes = Instance.new("TextLabel")
	noTypes.LayoutOrder = 1
	noTypes.Size = UDim2.new(1, 0, 0, 34)
	noTypes.BackgroundTransparency = 1
	noTypes.Text = "No chest templates found"
	noTypes.TextColor3 = THEME.TextSecondary
	noTypes.Font = Enum.Font.Gotham
	noTypes.TextSize = 12
	noTypes.Parent = chestsPage
	chestTypesSection.register(noTypes)
else
	for index, chestTypeName in ipairs(chestTypeNames) do
		addToggleCard(chestsPage, chestTypesSection, chestTypeName, "Allow Auto Dig Chests to target this type", index, runtime.selectedChestTypes[chestTypeName], function(enabled)
			runtime.selectedChestTypes[chestTypeName] = enabled
		end)
	end
end

-- CRATES TAB
local cratesSection = createCollapsibleSection(cratesPage, "Crate Automation", 1)
bindRuntimeToggle(cratesPage, cratesSection, "Auto Buy Crate", "Automatically buys Tier6Hat crates with Rubies", 2, "autoBuyCrate")
bindRuntimeToggle(cratesPage, cratesSection, "Auto Open Crate", "Automatically opens owned Tier6Hat crates", 3, "autoOpenCrate")

-- UPGRADES TAB
local upgradesSection = createCollapsibleSection(upgradesPage, "Auto Upgrades", 1)
bindRuntimeToggle(upgradesPage, upgradesSection, "Auto Upgrade", "Automatically purchases best affordable upgrades", 2, "autoUpgrade")

addToggleCard(upgradesPage, upgradesSection, "Upgrade Shovels", "Include shovels and digging tools in Auto Upgrade", 3, runtime.upgradeCategories.Shovel, function(enabled)
	runtime.upgradeCategories.Shovel = enabled
	runtime.upgradeCooldownUntil = 0
end)

addToggleCard(upgradesPage, upgradesSection, "Upgrade Backpacks", "Include storage bags and canisters in Auto Upgrade", 4, runtime.upgradeCategories.Backpack, function(enabled)
	runtime.upgradeCategories.Backpack = enabled
	runtime.upgradeCooldownUntil = 0
end)

addToggleCard(upgradesPage, upgradesSection, "Upgrade Pets", "Include pets in Auto Upgrade", 5, runtime.upgradeCategories.Pet, function(enabled)
	runtime.upgradeCategories.Pet = enabled
	runtime.upgradeCooldownUntil = 0
end)

-- CONTROL TAB
local controlSection = createCollapsibleSection(controlPage, "Character & Safety", 1)
addToggleCard(controlPage, controlSection, "Anti-AFK", "Always on by default; turn off here whenever you choose", 2, runtime.antiAFK, function(enabled)
	runtime.antiAFK = enabled
	setStatus(enabled and "Anti-AFK enabled" or "Anti-AFK disabled")
end)
local guiKeybindCard = addKeybindCard(controlPage, controlSection, "Toggle GUI Visibility", "Press this key to hide or show the hub", 3, runtime.guiToggleKey, function(keyCode)
	runtime.guiToggleKey = keyCode
end)
addActionButtonCard(controlPage, controlSection, "Unstick Character", "Resets Humanoid physics, Anchored & animation state", "Fix Now", 4, function()
	restoreCharacterMovementState(player.Character)
	setStatus("Character movement state restored")
end)

switchTab("Main")

-- Minimize, Close, Drag & Bottom-Right Resize
local isMinimized = false
local savedSize = UDim2.fromOffset(WIN_W, WIN_H)

trackConn(minBtn.Activated:Connect(function()
	isMinimized = not isMinimized
	if isMinimized then
		savedSize = mainFrame.Size
		bodyContainer.Visible = false
		mainFrame.Size = UDim2.fromOffset(savedSize.X.Offset, 42)
		minBtn.Text = "+"
	else
		bodyContainer.Visible = true
		mainFrame.Size = savedSize
		minBtn.Text = "-"
	end
end))

trackConn(closeBtn.Activated:Connect(function()
	runtime.active, runtime.autoSell, runtime.autoUpgrade, runtime.autoDig, runtime.autoDigChests, runtime.autoRebirth, runtime.autoBuyCrate, runtime.autoOpenCrate, runtime.antiAFK =
		false, false, false, false, false, false, false, false, false
	cleanupConns()
	restoreCharacterMovementState(player.Character)
	screenGui:Destroy()
end))

local resizeGrip = Instance.new("TextButton")
resizeGrip.Size = UDim2.fromOffset(16, 16)
resizeGrip.Position = UDim2.new(1, -16, 1, -16)
resizeGrip.BackgroundTransparency = 1
resizeGrip.Text = "//"
resizeGrip.TextColor3 = THEME.TextSecondary
resizeGrip.Font = Enum.Font.GothamBold
resizeGrip.TextSize = 10
resizeGrip.ZIndex = 12
resizeGrip.Parent = mainFrame

do
	local dragging, dragStart, frameStart = false, nil, nil
	local resizing, resizeStart, sizeStart = false, nil, nil

	trackConn(topBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, dragStart, frameStart = true, input.Position, mainFrame.Position
		end
	end))

	trackConn(resizeGrip.InputBegan:Connect(function(input)
		if not isMinimized and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			resizing, resizeStart, sizeStart = true, input.Position, mainFrame.Size
		end
	end))

	trackConn(UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if runtime.waitingForGuiKey then
			runtime.waitingForGuiKey = false
			if input.KeyCode == Enum.KeyCode.Escape then
				guiKeybindCard.setCancelled(runtime.guiToggleKey)
			else
				guiKeybindCard.setKey(input.KeyCode)
			end
			return
		end
		if UserInputService:GetFocusedTextBox() then return end
		if input.KeyCode == runtime.guiToggleKey then
			mainFrame.Visible = not mainFrame.Visible
		end
	end))

	trackConn(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			if dragging and dragStart and frameStart then
				local delta = input.Position - dragStart
				mainFrame.Position = UDim2.new(frameStart.X.Scale, frameStart.X.Offset + delta.X, frameStart.Y.Scale, frameStart.Y.Offset + delta.Y)
			elseif resizing and resizeStart and sizeStart then
				local delta = input.Position - resizeStart
				local newW = math.max(460, sizeStart.X.Offset + delta.X)
				local newH = math.max(300, sizeStart.Y.Offset + delta.Y)
				mainFrame.Size = UDim2.fromOffset(newW, newH)
				savedSize = mainFrame.Size
			end
		end
	end))

	trackConn(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
			resizing = false
		end
	end))
end

-- ============================================================================
-- GAMEPLAY & AUTOMATION LOGIC
-- ============================================================================
local function resetUpgradeProgressIfRebirthed()
	local cost = getRebirthCost()
	if cost ~= nil then
		if runtime.lastKnownRebirthCost ~= nil and cost > runtime.lastKnownRebirthCost then
			resetUpgradeProgress()
		end
		runtime.lastKnownRebirthCost = cost
	end
end

local function isBackpackFull()
	if runtime.backpackFullSignal == true then return true end
	local fullGui = getGuiRoot({ "Popups", "BackpackFull" })
	return fullGui ~= nil and fullGui:IsA("GuiObject") and fullGui.Visible
end

local function performAutoBuyCrate()
	if not buyCrateRemote or not buyCrateRemote.Parent then
		local ev = ReplicatedStorage:FindFirstChild("Events")
		buyCrateRemote = ev and ev:FindFirstChild("BuyCrate")
	end
	if not buyCrateRemote then
		runtime.lastBuyCrateStatus = "BuyCrate remote not found"
		return false, runtime.lastBuyCrateStatus
	end

	local requiredRubies = getCrateRubyPrice()
	local rubies = getPlayerRubies()
	if rubies ~= nil and rubies < requiredRubies then
		if not runtime.crateInsufficientNotified then
			runtime.crateInsufficientNotified = true
			runtime.lastBuyCrateStatus = nil
			local warning = "Need " .. tostring(math.floor(requiredRubies)) .. " Rubies (" .. tostring(math.floor(rubies)) .. ")"
			setStatus(warning)
			task.delay(3, function()
				if runtime.active and _G.SandHubRuntime == runtime and runtime.autoBuyCrate
					and runtime.statusText == warning then
					setStatus(anyToggleEnabled() and "Active" or "Idle")
				end
			end)
		end
		return false, ""
	end
	-- Re-arm the one-time warning only after the player can afford the crate.
	if rubies ~= nil and rubies >= requiredRubies then
		runtime.crateInsufficientNotified = false
	end

	if not tier6HatCrateInst or not tier6HatCrateInst.Parent then
		local cf = ReplicatedStorage:FindFirstChild("Crates")
		tier6HatCrateInst = cf and cf:FindFirstChild(CONFIG.TARGET_CRATE_NAME)
	end
	local crateInst = tier6HatCrateInst or CONFIG.TARGET_CRATE_NAME
	local amountBefore = getTier6HatAmount()
	runtime.lastBuyCrateStatus = "Buying " .. CONFIG.TARGET_CRATE_NAME .. "..."
	setStatus(runtime.lastBuyCrateStatus)

	local ok, callErr = pcall(function()
		if buyCrateRemote:IsA("RemoteEvent") then buyCrateRemote:FireServer(crateInst, player.Name, 1)
		elseif buyCrateRemote:IsA("RemoteFunction") then buyCrateRemote:InvokeServer(crateInst, player.Name, 1) end
	end)
	if not ok then
		runtime.lastBuyCrateStatus = "BuyCrate error: " .. tostring(callErr)
		return false, runtime.lastBuyCrateStatus
	end

	local deadline = os.clock() + 0.6
	while runtime.active and os.clock() < deadline do
		local amountAfter = getTier6HatAmount()
		if amountAfter ~= nil and (amountBefore == nil or amountAfter > amountBefore) then
			runtime.cratesBoughtCount += math.max(1, amountAfter - (amountBefore or 0))
			runtime.lastBuyCrateStatus = "Bought " .. CONFIG.TARGET_CRATE_NAME .. " (" .. tostring(amountAfter) .. ")"
			return true, runtime.lastBuyCrateStatus
		end
		task.wait(0.06)
	end

	runtime.cratesBoughtCount += 1
	runtime.lastBuyCrateStatus = "Bought/Fired " .. CONFIG.TARGET_CRATE_NAME
	return true, runtime.lastBuyCrateStatus
end

local function resolveOpenCrateRemote()
	if sendOpenCrateRemote and sendOpenCrateRemote.Parent then
		return sendOpenCrateRemote
	end
	local ev = ReplicatedStorage:FindFirstChild("Events")
	if ev then
		sendOpenCrateRemote = ev:FindFirstChild("SendOpenCrate") or ev:FindFirstChild("OpenCrate")
	end
	return sendOpenCrateRemote
end

local function resolveTier6HatCrateInst()
	if tier6HatCrateInst and tier6HatCrateInst.Parent then
		return tier6HatCrateInst
	end
	local cf = ReplicatedStorage:FindFirstChild("Crates")
	tier6HatCrateInst = cf and cf:FindFirstChild(CONFIG.TARGET_CRATE_NAME)
	return tier6HatCrateInst
end

local function confirmChooseOpenIfVisible()
	local chooseYes = getGuiRoot({ "Inventory", "ChooseOpen", "Yes" })
	if chooseYes then activateGuiControl(chooseYes); return true end
	return false
end

local function performAutoOpenCrate()
	local ownedCrates = getTier6HatAmount()
	if ownedCrates ~= nil and ownedCrates <= 0 then
		return false, "No " .. CONFIG.TARGET_CRATE_NAME .. " crates to open"
	end

	local openRemote = resolveOpenCrateRemote()
	local crateInst = resolveTier6HatCrateInst() or CONFIG.TARGET_CRATE_NAME
	if not openRemote and not confirmChooseOpenIfVisible() then
		return false, "Open crate failed"
	end

	local openedAny = false
	local maxIterations = 500
	local iterations = 0

	while runtime.active and runtime.autoOpenCrate and iterations < maxIterations do
		iterations += 1
		local currentAmount = getTier6HatAmount()
		if currentAmount ~= nil and currentAmount <= 0 then
			break
		end

		setStatus("Opening " .. CONFIG.TARGET_CRATE_NAME .. " crate...")
		local firedThisStep = confirmChooseOpenIfVisible()

		if openRemote then
			local ok = pcall(function()
				local args = runtime.capturedOpenArgs
				if args and args.n and args.n > 0 then
					local unpacked = { table.unpack(args, 1, args.n) }
					if openRemote:IsA("RemoteEvent") then
						openRemote:FireServer(table.unpack(unpacked))
					elseif openRemote:IsA("RemoteFunction") then
						openRemote:InvokeServer(table.unpack(unpacked))
					end
				else
					if openRemote:IsA("RemoteEvent") then
						openRemote:FireServer(crateInst, 1)
					elseif openRemote:IsA("RemoteFunction") then
						openRemote:InvokeServer(crateInst, 1)
					end
				end
			end)
			if ok then
				firedThisStep = true
			end
		end

		if not firedThisStep then
			break
		end

		openedAny = true
		runtime.cratesOpenedCount += 1
		task.wait(0.08)
	end

	if openedAny then
		return true, "Opened " .. CONFIG.TARGET_CRATE_NAME .. " crates"
	end
	return false, "No " .. CONFIG.TARGET_CRATE_NAME .. " crates to open"
end

local function moveToCFrameSafe(cf, yLift)
	local char, root = player.Character, getRootPart()
	if not char or not root or not cf then return false end

	restoreCharacterMovementState(char)
	local _, yRot = cf:ToEulerAnglesYXZ()
	local targetCf = CFrame.new(cf.Position + Vector3.new(0, yLift or 3.5, 0)) * CFrame.Angles(0, yRot, 0)

	pcall(function()
		char:PivotTo(targetCf)
	end)
	if (root.Position - targetCf.Position).Magnitude > 1.0 then
		root.CFrame = targetCf
	end

	task.wait(0.05)
	restoreCharacterMovementState(char)
	return true
end

local function walkToSandBlock(aboveSandCf)
	if not runtime.autoDig then return false end
	local char, root = player.Character, getRootPart()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum or not aboveSandCf then return false end
	restoreCharacterMovementState(char)

	-- Place the HumanoidRootPart above the block's top face using the current
	-- rig dimensions. A fixed +2 offset can put some rigs inside the sand or
	-- leave others suspended, which caused the 0:00 sky/under-map teleport.
	local rootHeight = root.Size.Y * 0.5
	local hipHeight = hum.HipHeight or 2
	local standGoal = Vector3.new(
		aboveSandCf.Position.X,
		aboveSandCf.Position.Y + hipHeight + rootHeight + 0.2,
		aboveSandCf.Position.Z
	)
	local horizDist = (Vector3.new(standGoal.X, 0, standGoal.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
	local verticalDist = math.abs(standGoal.Y - root.Position.Y)
	if horizDist <= 4.0 and verticalDist <= 4.0 then return true end

	setStatus("Walking to nearest SandBlock...")
	local path = PathfindingService:CreatePath({ AgentRadius = 1.8, AgentHeight = 4.5, AgentCanJump = true })
	local ok = pcall(function() path:ComputeAsync(root.Position, standGoal) end)
	if ok and path.Status == Enum.PathStatus.Success then
		for i, wp in ipairs(path:GetWaypoints()) do
			if i >= 2 and runtime.active and runtime.autoDig then
				local curRoot, curHum = getRootPart(), char:FindFirstChildOfClass("Humanoid")
				if not curRoot or not curHum then break end
				if wp.Action == Enum.PathWaypointAction.Jump then curHum.Jump = true end
				curHum:MoveTo(wp.Position)
				local wpEnd = os.clock() + 2.5
				while runtime.active and runtime.autoDig and os.clock() < wpEnd do
					local rNow = getRootPart()
					if not rNow or (wp.Position - rNow.Position).Magnitude <= 3.5 then break end
					task.wait(0.08)
				end
			end
		end
	end

	local walkEnd = os.clock() + 12.0
	while runtime.active and runtime.autoDig and os.clock() < walkEnd do
		local curRoot, curHum = getRootPart(), char:FindFirstChildOfClass("Humanoid")
		if not curRoot or not curHum then break end
		local rem = (standGoal - curRoot.Position).Magnitude
		if rem <= 4.0 then return true end
		curHum:MoveTo(standGoal)
		task.wait(0.12)
	end

	local finalRoot = getRootPart()
	return finalRoot and (standGoal - finalRoot.Position).Magnitude <= 6.0
end

local function findNearestSellHut(originPos)
	local bestCf, bestDist = nil, math.huge
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == "SellHut" or string.find(string.lower(child.Name), "sell", 1, true) then
			local cf
			if child:IsA("BasePart") then cf = child.CFrame + Vector3.new(0, child.Size.Y * 0.5, 0)
			elseif child:IsA("Model") then
				local ok, piv = pcall(function() return child:GetPivot() end)
				if ok and typeof(piv) == "CFrame" then cf = piv
				else
					local p = child:FindFirstChildWhichIsA("BasePart", true)
					if p then cf = p.CFrame + Vector3.new(0, p.Size.Y * 0.5, 0) end
				end
			end
			if cf then
				local d = (cf.Position - originPos).Magnitude
				if d < bestDist then bestDist, bestCf = d, cf end
			end
		end
	end
	return bestCf
end

local function parseTimerSeconds(txt)
	if type(txt) ~= "string" then return nil end
	local c = string.lower(txt):gsub("[%s]", "")
	if c == "" then return nil end
	local h, m, s = c:match("^(%d+):(%d+):(%d+)$")
	if h then return (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0) end
	local a, b = c:match("^(%d+):(%d+)$")
	if a then return (tonumber(a) or 0) * 60 + (tonumber(b) or 0) end
	local secsOnly = c:match("^(%d+%.?%d*)s?$")
	return secsOnly and tonumber(secsOnly) or nil
end

local function readCurrentTimerSeconds()
	local best
	local function scanNode(n)
		if n and (n:IsA("TextLabel") or n:IsA("TextButton")) then
			local s = parseTimerSeconds(n.Text)
			if s ~= nil and (best == nil or s < best) then best = s end
		end
	end
	local tl = getGuiRoot({ "Popups", "TimeLeft" })
	if tl then
		scanNode(tl)
		for _, d in ipairs(tl:GetDescendants()) do scanNode(d) end
		if best ~= nil then return best end
	end
	for _, rg in ipairs({ playerGui:FindFirstChild("Gui"), StarterGui:FindFirstChild("Gui") }) do
		if rg then
			for _, d in ipairs(rg:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") then
					local ln = string.lower(d.Name)
					if string.find(ln, "timeleft", 1, true) or string.find(ln, "timer", 1, true) or string.find(d.Text, ":", 1, true) ~= nil then
						scanNode(d)
					end
				end
			end
		end
	end
	return best
end

local function getSandBlockParts()
	local now = os.clock()
	local ttl = runtime.sandPartCacheTtl or CONFIG.SAND_FOLDER_CACHE_TTL
	if runtime.sandPartCache and now - (runtime.sandPartCacheAt or 0) < ttl then
		local valid = {}
		for _, part in ipairs(runtime.sandPartCache) do
			if part and part.Parent and part:IsA("BasePart") then
				table.insert(valid, part)
			end
		end
		runtime.sandPartCache = valid
		return valid
	end

	local parts = {}
	local usedFallback = false
	local folder = workspace:FindFirstChild("SandBlocks")
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end
	end
	if #parts == 0 then
		usedFallback = true
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and d.Name:match("^%-?%d+,%s*%-?%d+%.?%d*,%s*%-?%d+") then
				table.insert(parts, d)
			end
		end
	end
	runtime.sandPartCache = parts
	runtime.sandPartCacheAt = now
	runtime.sandPartCacheTtl = usedFallback and CONFIG.SAND_FALLBACK_CACHE_TTL or CONFIG.SAND_FOLDER_CACHE_TTL
	return parts
end

local function findAboveNearestSandBlock(currentPos)
	-- Timer recovery must select a real sand cell in the active SandBlocks folder.
	-- Compare horizontal distance first: the player's old digging X/Z is the
	-- reliable anchor after the game teleports them out at 0:00. Use vertical
	-- distance only to break ties between stacked cells at the same location.
	if not currentPos then return nil end
	local folder = workspace:FindFirstChild("SandBlocks")
	if not folder then return nil end

	local nearest, bestHorizontal, bestVertical = nil, math.huge, math.huge
	for _, part in ipairs(getSandBlockParts()) do
		if part and part.Parent and part:IsDescendantOf(folder)
			and part:IsA("BasePart")
			and part.Name:match("^%-?%d+,%s*%-?%d+%.?%d*,%s*%-?%d+") then
			local dx = part.Position.X - currentPos.X
			local dz = part.Position.Z - currentPos.Z
			local horizontal = dx * dx + dz * dz
			local vertical = math.abs(part.Position.Y - currentPos.Y)
			if horizontal < bestHorizontal - 0.01
				or (math.abs(horizontal - bestHorizontal) <= 0.01 and vertical < bestVertical) then
				nearest = part
				bestHorizontal = horizontal
				bestVertical = vertical
			end
		end
	end

	if not nearest or not nearest.Parent then return nil end
	-- Return the top surface only. walkToSandBlock adds the character's
	-- correct standing height, rather than placing the root inside the block.
	return CFrame.new(nearest.Position.X, nearest.Position.Y + nearest.Size.Y * 0.5, nearest.Position.Z)
end

local function runBackgroundTimerReturn()
	-- Timer monitoring and the 0:00 wait routine run only while Auto Dig is enabled.
	if not runtime.autoDig then
		runtime.lastTimerSeconds = nil
		runtime.timerTriggeredThisCycle = false
		return
	end
	if runtime.busy then return end
	local now = os.clock()
	local secs = readCurrentTimerSeconds()
	if secs ~= nil and secs > 0 then
		runtime.lastTimerSeconds = secs
		runtime.timerTriggeredThisCycle = false
		if runtime.phase ~= "timer_return" and runtime.phase ~= "sell" then
			local r = getRootPart()
			if r then runtime.savedDigCFrame, runtime.savedDigPosition = r.CFrame, r.Position end
		end
		return
	end

	local hitZero = (secs ~= nil and secs <= 0) or (secs == nil and runtime.lastTimerSeconds ~= nil and runtime.lastTimerSeconds <= 1.5)
	if hitZero and not runtime.timerTriggeredThisCycle and now >= runtime.timerReturnCooldownUntil then
		runtime.timerTriggeredThisCycle = true
		runtime.timerReturnCooldownUntil = now + 10.0
		runtime.lastTimerSeconds = nil
		local prevPhase = runtime.phase
		runtime.phase = "timer_return"

		local root = getRootPart()
		local startPos = root and root.Position
		local waitEnd = os.clock() + 8.0
		while runtime.active and runtime.autoDig and os.clock() < waitEnd do
			setStatus("0:00 - waiting for game teleport...")
			local curRoot = getRootPart()
			if startPos and curRoot and (curRoot.Position - startPos).Magnitude > 12 then
				task.wait(0.25)
				local landedRoot = getRootPart()
				if landedRoot then
					runtime.savedDigCFrame = landedRoot.CFrame
					runtime.savedDigPosition = landedRoot.Position
				end
				setStatus("Game teleported - resuming")
				break
			end
			task.wait(0.15)
		end

		runtime.phase = (prevPhase == "timer_return") and "idle" or prevPhase
	elseif secs == nil or secs > 0 then
		runtime.timerTriggeredThisCycle = false
	end
end

local function performAutoSell()
	if not areaSellRemote then return false, "AreaSell remote missing" end
	local root = getRootPart()
	if not root then return false, "No character" end
	local returnCf = root.CFrame + Vector3.new(0, 1.5, 0)
	local coinsBefore = getPlayerCoins()
	setStatus("Selling...")

	local function fireSell()
		pcall(function()
			if areaSellRemote:IsA("RemoteEvent") then areaSellRemote:FireServer()
			elseif areaSellRemote:IsA("RemoteFunction") then areaSellRemote:InvokeServer() end
		end)
	end

	fireSell()
	task.wait(0.15)
	local coinsAfter = getPlayerCoins()
	if (coinsBefore ~= nil and coinsAfter ~= nil and coinsAfter > coinsBefore) or not isBackpackFull() then
		runtime.backpackFullSignal = false
		return true, "Sold in place"
	end

	local hutCf = findNearestSellHut(root.Position)
	if not hutCf then
		runtime.backpackFullSignal = false
		return false, "SellHut not found"
	end

	local okAction, msgAction = pcall(function()
		setStatus("Moving to SellHut...")
		moveToCFrameSafe(hutCf, 3.5)
		local sellEnd = os.clock() + 1.5
		while runtime.active and runtime.autoSell and os.clock() < sellEnd do
			fireSell()
			task.wait(0.2)
			local cNow = getPlayerCoins()
			if not isBackpackFull() or (coinsBefore ~= nil and cNow ~= nil and cNow > coinsBefore) then break end
		end
		setStatus("Returning...")
		moveToCFrameSafe(returnCf, 2.5)
	end)

	restoreCharacterMovementState(player.Character)
	runtime.backpackFullSignal = false
	if not okAction then
		return false, "Sell error: " .. tostring(msgAction)
	end
	return true, "Sold & returned"
end

local reEquipDigToolAfterRebirth

local digRayParams = RaycastParams.new()
digRayParams.FilterType = Enum.RaycastFilterType.Exclude
digRayParams.IgnoreWater = true

local function isValidSandDigTarget(part)
	if not part or not part:IsA("BasePart") or not part.Parent then return false end
	return true
end

local function findSandBlockDirectlyBelow(root, char)
	if not root then return nil end
	local sandFolder = workspace:FindFirstChild("SandBlocks")
	if not sandFolder then return nil end

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { sandFolder }
	overlapParams.MaxParts = 24
	local queryOk, nearby = pcall(function()
		return workspace:GetPartBoundsInBox(CFrame.new(root.Position - Vector3.new(0, 3.5, 0)), Vector3.new(6, 7, 6), overlapParams)
	end)
	if not queryOk or type(nearby) ~= "table" then return nil end

	local bestPart, bestVerticalDistance = nil, math.huge
	for _, part in ipairs(nearby) do
		if part:IsA("BasePart") and not part:IsDescendantOf(char) then
			local dx = math.abs(part.Position.X - root.Position.X)
			local dz = math.abs(part.Position.Z - root.Position.Z)
			if dx <= (part.Size.X * 0.5) + 1.25 and dz <= (part.Size.Z * 0.5) + 1.25 then
				local vertical = root.Position.Y - (part.Position.Y + part.Size.Y * 0.5)
				if vertical >= -0.5 and vertical <= 6.5 and vertical < bestVerticalDistance then
					bestVerticalDistance = vertical
					bestPart = part
				end
			end
		end
	end
	return bestPart
end

local function performAutoDig()
	local char, root = player.Character, getRootPart()
	if not char or not root then return false, "No character" end
	local remoteClick
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Tool") then
			remoteClick = c:FindFirstChild("RemoteClick", true)
			if remoteClick then break end
		end
	end
	if not remoteClick and reEquipDigToolAfterRebirth and os.clock() >= runtime.digToolEquipRetryUntil then
		runtime.digToolEquipRetryUntil = os.clock() + 3.0
		reEquipDigToolAfterRebirth(4.0)
		char = player.Character
		root = getRootPart()
		if not char or not root then return false, "No character" end
		for _, c in ipairs(char:GetChildren()) do
			if c:IsA("Tool") then
				remoteClick = c:FindFirstChild("RemoteClick", true)
				if remoteClick then break end
			end
		end
	end
	if not remoteClick then return false, "Waiting for shovel/drill" end

	digRayParams.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), digRayParams)
	local target = nil
	if hit and isValidSandDigTarget(hit.Instance) then
		local candidate = hit.Instance
		local topY = candidate.Position.Y + candidate.Size.Y * 0.5
		local horizontalX = math.abs(candidate.Position.X - root.Position.X)
		local horizontalZ = math.abs(candidate.Position.Z - root.Position.Z)
		if horizontalX <= candidate.Size.X * 0.5 + 1.25
			and horizontalZ <= candidate.Size.Z * 0.5 + 1.25
			and topY <= root.Position.Y + 0.5 and topY >= root.Position.Y - 7.0 then
			target = candidate
		end
	end

	if not target then
		target = findSandBlockDirectlyBelow(root, char)
	end
	if not target then return false, "No sand block directly under you" end

	return pcall(function()
		if remoteClick:IsA("RemoteEvent") then remoteClick:FireServer(target)
		elseif remoteClick:IsA("RemoteFunction") then remoteClick:InvokeServer(target) end
	end)
end

local function equipSlotOne(itemName)
	if type(itemName) ~= "string" or itemName == "" then return false end

	local deadline = os.clock() + 2.5
	while runtime.active and os.clock() < deadline do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")

		if char then
			for _, equipped in ipairs(char:GetChildren()) do
				if equipped:IsA("Tool")
					and string.lower(equipped.Name) == string.lower(itemName)
					and equipped:FindFirstChild("RemoteClick", true) then
					return true
				end
			end
		end

		local candidate
		if backpack then
			for _, item in ipairs(backpack:GetChildren()) do
				if item:IsA("Tool")
					and string.lower(item.Name) == string.lower(itemName)
					and item:FindFirstChild("RemoteClick", true) then
					candidate = item
					break
				end
			end
		end

		if candidate and hum and candidate.Parent == backpack then
			pcall(function()
				hum:EquipTool(candidate)
			end)
		end

		task.wait(0.1)
	end

	local finalChar = player.Character
	if finalChar then
		for _, equipped in ipairs(finalChar:GetChildren()) do
			if equipped:IsA("Tool")
				and string.lower(equipped.Name) == string.lower(itemName)
				and equipped:FindFirstChild("RemoteClick", true) then
				return true
			end
		end
	end
	return false
end
reEquipDigToolAfterRebirth = function(maxWait)
	local deadline = os.clock() + (tonumber(maxWait) or 12.0)
	local lastAttemptAt = 0

	while runtime.active and os.clock() < deadline do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")

		if char then
			for _, equipped in ipairs(char:GetChildren()) do
				if equipped:IsA("Tool") and equipped:FindFirstChild("RemoteClick", true) then
					return true
				end
			end
		end

		if char and hum and backpack then
			local candidate
			for _, item in ipairs(backpack:GetChildren()) do
				if item:IsA("Tool") and item:FindFirstChild("RemoteClick", true) then
					candidate = item
					break
				end
			end

			if candidate and candidate.Parent == backpack and os.clock() - lastAttemptAt >= 0.25 then
				lastAttemptAt = os.clock()
				pcall(function()
					hum:EquipTool(candidate)
				end)

				local equipEnd = math.min(deadline, os.clock() + 1.0)
				while runtime.active and os.clock() < equipEnd do
					local currentChar = player.Character
					if currentChar and candidate.Parent == currentChar
						and candidate:FindFirstChild("RemoteClick", true) then
						return true
					end
					task.wait(0.08)
				end
			end
		end

		task.wait(0.15)
	end

	return false
end

local function hookBackpackInstantEquip(backpack)
	if not backpack or not backpack:IsA("Backpack") then return end
	trackConn(backpack.ChildAdded:Connect(function(child)
		if not runtime.active or not child:IsA("Tool") then return end
		-- Only consider the exact shovel just purchased. Never auto-equip arbitrary
		-- tools (temporary items, explosives, or tools granted during another action).
		if not (runtime.autoUpgrade or runtime.autoRebirth) then return end
		local latestShovel = runtime.latestBoughtItem and runtime.latestBoughtItem.Shovel
		if not latestShovel or string.lower(child.Name) ~= string.lower(latestShovel.name or "") then return end
		if not child:FindFirstChild("RemoteClick", true) then return end
		task.defer(function()
			if not runtime.active or not child.Parent or child.Parent ~= backpack then return end
			if runtime.busy or runtime.chestWorkerActive or runtime.phase ~= "idle" then return end
			local currentChar = player.Character
			if not currentChar then return end
			-- Do not replace a currently equipped digging tool; targeted/manual equip
			-- routines and the user's active shovel always take precedence.
			for _, equipped in ipairs(currentChar:GetChildren()) do
				if equipped:IsA("Tool") and equipped:FindFirstChild("RemoteClick", true) then return end
			end
			local hum = currentChar:FindFirstChildOfClass("Humanoid")
			if not hum or not child.Parent then return end
			pcall(function() hum:EquipTool(child) end)
			task.wait(0.1)
			local equippedNow = player.Character == currentChar and child.Parent == currentChar
				and child:FindFirstChild("RemoteClick", true) ~= nil
			if equippedNow then
				runtime.equippedLatestForCategory.Shovel = true
				runtime.digCooldownUntil = 0
			end
		end)
	end))
end

if player:FindFirstChildOfClass("Backpack") then hookBackpackInstantEquip(player:FindFirstChildOfClass("Backpack")) end
trackConn(player.ChildAdded:Connect(function(c)
	if runtime.active and c:IsA("Backpack") then hookBackpackInstantEquip(c) end
end))

local SKIP_UPGRADE_ITEMS = {
	["dynamite"] = true, ["c4"] = true, ["nuke"] = true, ["golden nuke"] = true,
	["grenade"] = true, ["firework"] = true, ["super storage"] = true, ["super storage 2"] = true,
	["super storage 3"] = true, ["superstorage"] = true, ["superstorage 2"] = true, ["superstorage 3"] = true,
	["superstorge"] = true, ["superstorge 2"] = true, ["superstorge 3"] = true, ["dark pegasus"] = true,
}

local TOOL_CATALOG = {
	{ name = "Spade", price = 100 }, { name = "Toy Shovel", price = 250 }, { name = "Small Shovel", price = 600 },
	{ name = "Medium Shovel", price = 2100 }, { name = "Large Shovel", price = 8800 }, { name = "Big Scooper", price = 24000 },
	{ name = "Rake", price = 40000 }, { name = "Vacuum", price = 65000 }, { name = "Dynamite", price = 185000 },
	{ name = "Lollipop", price = 200000 }, { name = "Giant Shovel", price = 250000 }, { name = "Chisel", price = 300000 },
	{ name = "Magical Message Bottle", price = 400000 }, { name = "Metal Detector", price = 500000 }, { name = "C4", price = 1500000 },
	{ name = "Jack Hammer", price = 3000000 }, { name = "Golden Spoon", price = 10000000 }, { name = "Candy Hammer", price = 20000000 },
	{ name = "Dual Scoops", price = 22000000 }, { name = "Pickaxe", price = 25000000 }, { name = "Golden Bucket", price = 30000000 },
	{ name = "Drill", price = 45000000 }, { name = "Nuke", price = 100000000 }, { name = "Easter Basket", price = 250000000 },
	{ name = "Golden Nuke", price = 300000000 }, { name = "Dual Drills", price = 500000000 }, { name = "Magnifying Glass", price = 1000000000 },
	{ name = "Grenade", price = 1500000000 }, { name = "Golden Metal Detector", price = 3000000000 }, { name = "Claw Scooper", price = 4000000000 },
	{ name = "Magical Map", price = 5000000000 }, { name = "Sword", price = 5000000000 }, { name = "Spiked Shovel", price = 6000000000 },
	{ name = "Double Big Scooper", price = 20000000000 }, { name = "Firework", price = 80000000000 }, { name = "Hoover", price = 100000000000 },
	{ name = "Golden Fork", price = 125000000000 }, { name = "Lawn Mower", price = 250000000000 }, { name = "Trident", price = 300000000000 },
	{ name = "Lazer Gun", price = 500000000000 }, { name = "Great Sword", price = 650000000000 }, { name = "Alien Lazer Gun", price = 700000000000 },
	{ name = "Police Baton", price = 800000000000 }, { name = "Flaming Axe", price = 1000000000000 },
}

local BACKPACK_CATALOG = {
	{ name = "Small Bag", price = 150 }, { name = "Medium Bag", price = 375 }, { name = "Large Bag", price = 900 },
	{ name = "XL Bag", price = 3150 }, { name = "XXL Bag", price = 13200 }, { name = "Super Storage", price = 36000 },
	{ name = "Super Storage 2", price = 75000 }, { name = "Sand Safe", price = 150000 }, { name = "Sand Vault", price = 350000 },
	{ name = "Super Storage 3", price = 700000 }, { name = "Small Canister", price = 1500000 }, { name = "Medium Canister", price = 4000000 },
	{ name = "Empty Crate", price = 7500000 }, { name = "Large Canister", price = 8000000 }, { name = "Ice Cream Sandwich", price = 5000000 },
	{ name = "Hiking Pack", price = 10000000 }, { name = "Duffle Bag", price = 12000000 }, { name = "Dual Canister", price = 24000000 },
	{ name = "Giant Canister", price = 48000000 }, { name = "Magical Fanny Pack", price = 100000000 }, { name = "Candy Bucket", price = 200000000 },
	{ name = "Bucket O", price = 250000000 }, { name = "Humongous Canister", price = 250000000 }, { name = "Dinosaur Cage", price = 330000000 },
	{ name = "Giant Magical Fanny Pack", price = 500000000 }, { name = "Brief Case", price = 750000000 }, { name = "Chest", price = 1000000000 },
	{ name = "Candy Bag", price = 1250000000 }, { name = "Golden Chest", price = 1500000000 }, { name = "Egg Preserver", price = 2000000000 },
	{ name = "Giant Safe", price = 2500000000 }, { name = "Popcorn Bucket", price = 5000000000 }, { name = "Present", price = 20000000000 },
	{ name = "Rubix Cube", price = 50000000000 }, { name = "Shield", price = 70000000000 }, { name = "Double Humongous Canister", price = 80000000000 },
	{ name = "Rainbow Rock", price = 100000000000 },
}

local PET_CATALOG = {
	{ name = "Duck", price = 7500 }, { name = "Squid", price = 14000 }, { name = "Hedgehog", price = 27000 },
	{ name = "Snow Fairy", price = 33750 }, { name = "Turtle", price = 34000 }, { name = "Cat", price = 43000 },
	{ name = "Duckling", price = 49000 }, { name = "Ocelot", price = 52500 }, { name = "Red Orb", price = 53750 },
	{ name = "Elephant", price = 61250 }, { name = "Fighter Jet", price = 67187 }, { name = "Parrot", price = 80000 },
	{ name = "Candy", price = 100000 }, { name = "Alpaca", price = 110000 }, { name = "Eyepatch Parrot", price = 125000 },
	{ name = "Elf", price = 125000 }, { name = "Iguana", price = 150000 }, { name = "White Orb", price = 150000 },
	{ name = "Gummy Bear", price = 156250 }, { name = "Penguin", price = 170000 }, { name = "Shark", price = 205000 },
	{ name = "Siamese Cat", price = 256250 }, { name = "Hound", price = 256250 }, { name = "Crab", price = 256250 },
	{ name = "Seagull", price = 260000 }, { name = "Crocodile", price = 300000 }, { name = "Octopus", price = 320312 },
	{ name = "Eagle", price = 375000 }, { name = "Robot Dog", price = 450000 }, { name = "Sloth", price = 500000 },
	{ name = "Robot", price = 1500000 }, { name = "Panda", price = 2500000 }, { name = "Rocket Cat", price = 3125000 },
	{ name = "Robot Horse", price = 3125000 }, { name = "Red Panda", price = 7500000 }, { name = "RC Tank", price = 12500000 },
	{ name = "Doge", price = 17500000 }, { name = "Polar Bear", price = 35000000 }, { name = "Walrus", price = 43750000 },
	{ name = "Dragon", price = 50000000 }, { name = "Seahorse", price = 62500000 }, { name = "Pony", price = 65000000 },
	{ name = "Robot Bunny", price = 72500000 }, { name = "Phoenix", price = 87500000 }, { name = "Fairy", price = 90625000 },
	{ name = "Donuts", price = 100000000 }, { name = "Unicorn", price = 125000000 }, { name = "Black Orb", price = 125000000 },
	{ name = "Dinosaur", price = 150000000 }, { name = "Pegasus", price = 200000000 }, { name = "Magical Frog", price = 500000000 },
	{ name = "Snowman", price = 625000000 }, { name = "Monkey", price = 1000000000 }, { name = "Car", price = 1500000000 },
	{ name = "Butterfly", price = 2500000000 }, { name = "Pufferfish", price = 5000000000 }, { name = "Pinata", price = 10000000000 },
	{ name = "Ship", price = 15000000000 }, { name = "Santa", price = 18000000000 }, { name = "Booga", price = 20000000000 },
	{ name = "Jellyfish", price = 30000000000 }, { name = "Swamp Monster", price = 35000000000 }, { name = "Magical Umbrella", price = 40000000000 },
	{ name = "Snow Fox", price = 60000000000 }, { name = "Gurt", price = 80000000000 }, { name = "Blue Doge", price = 100000000000 },
	{ name = "Blimp", price = 250000000000 }, { name = "Moon", price = 337500000000 }, { name = "Satellites", price = 500000000000 },
	{ name = "Pink Jellyfish", price = 550000000000 }, { name = "K-9", price = 650000000000 },
}

local function extractPriceFromInstance(inst)
	if not inst then return nil end
	for _, attr in ipairs({ "Price", "Cost", "Coins", "Value" }) do
		local p = parseNumber(inst:GetAttribute(attr))
		if p ~= nil and p > 0 then return p end
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("NumberValue") or d:IsA("IntValue") then
			local ln = string.lower(d.Name)
			if (ln == "price" or ln == "cost" or ln == "coins" or ln == "value") and tonumber(d.Value) and tonumber(d.Value) > 0 then
				return tonumber(d.Value)
			end
		elseif d:IsA("TextLabel") or d:IsA("TextButton") then
			local ln = string.lower(d.Name)
			if string.find(ln, "price", 1, true) or string.find(ln, "cost", 1, true) or string.find(ln, "coin", 1, true) then
				local p = parseNumber(d.Text)
				if p ~= nil and p > 0 then return p end
			end
		end
	end
	return nil
end

local function buildUpgradeCandidates()
	local list, seenPets = {}, {}
	local function addItem(cat, name, price)
		if type(name) ~= "string" or name == "" or type(price) ~= "number" or price <= 0 then return end
		local low = string.lower(name)
		if SKIP_UPGRADE_ITEMS[low] then return end
		if cat == "Pet" then
			if seenPets[low] then return end
			seenPets[low] = true
		end
		table.insert(list, { category = cat, name = name, price = price })
	end
	for _, item in ipairs(TOOL_CATALOG) do addItem("Shovel", item.name, item.price) end
	for _, item in ipairs(BACKPACK_CATALOG) do addItem("Backpack", item.name, item.price) end
	for _, item in ipairs(PET_CATALOG) do addItem("Pet", item.name, item.price) end
	local petsFolder = ReplicatedStorage:FindFirstChild("Pets")
	if petsFolder then
		for _, child in ipairs(petsFolder:GetChildren()) do addItem("Pet", child.Name, extractPriceFromInstance(child)) end
	end
	local petCatUi = getGuiRoot({ "SelectUpgradeCategory", "Pet" })
	if petCatUi then
		for _, desc in ipairs(petCatUi:GetDescendants()) do
			if desc:IsA("GuiObject") then
				local price = extractPriceFromInstance(desc)
				if price then addItem("Pet", desc:GetAttribute("PetName") or desc:GetAttribute("ItemName") or desc.Name, price) end
			end
		end
	end
	table.sort(list, function(a, b) return a.price > b.price end)
	return list
end

local ALL_UPGRADE_CANDIDATES = buildUpgradeCandidates()

local function hasToolInInventory(itemName)
	local tl = string.lower(itemName)
	for _, container in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, c in ipairs(container:GetChildren()) do
				if c:IsA("Tool") and string.lower(c.Name) == tl then return true end
			end
		end
	end
	return false
end

local function queryRemoteOwnership(itemName)
	if not checkIfOwnedRemote or not checkIfOwnedRemote:IsA("RemoteFunction") then return nil end
	local key = string.lower(itemName)
	local now = os.clock()
	local cached = runtime.ownershipQueryCache[key]
	if cached and now - cached.time < CONFIG.OWNERSHIP_CACHE_TTL then
		return cached.value
	end

	local ok, res = pcall(function() return checkIfOwnedRemote:InvokeServer(itemName) end)
	if ok and type(res) == "boolean" then
		runtime.ownershipQueryCache[key] = { value = res, time = now }
		return res
	end
	return nil
end

local function ensureLatestBoughtEquippedOnce(category)
	local latest = runtime.latestBoughtItem[category]
	if not latest or type(latest.name) ~= "string" then return false end
	if category == "Shovel" then
		if equipSlotOne(latest.name) then
			runtime.equippedLatestForCategory.Shovel = true
			return true
		end
		runtime.equippedLatestForCategory.Shovel = false
		return false
	end
	runtime.equippedLatestForCategory[category] = true
	return true
end

local function markPurchasedItem(entry, isNewPurchase)
	local cat = entry.category
	local currentLatest = runtime.latestBoughtItem[cat]
	if not currentLatest or entry.price > (currentLatest.price or 0) then
		runtime.latestBoughtItem[cat] = { name = entry.name, price = entry.price, category = cat }
		runtime.equippedLatestForCategory[cat] = false
	elseif isNewPurchase and string.lower(entry.name) == string.lower(currentLatest.name) then
		runtime.equippedLatestForCategory[cat] = false
	end
	ensureLatestBoughtEquippedOnce(cat)

	local maxPrice = math.max(runtime.highestBoughtPrice[cat] or 0, entry.price)
	runtime.highestBoughtPrice[cat] = maxPrice
	for _, e in ipairs(ALL_UPGRADE_CANDIDATES) do
		if e.category == cat and e.price <= maxPrice then
			runtime.skippedCache[string.lower(e.name)] = true
		end
	end
end

local function isItemOwnedOrSkipped(entry)
	local key = string.lower(entry.name)
	if SKIP_UPGRADE_ITEMS[key] or runtime.ownedCache[key] or runtime.skippedCache[key] then return true end
	local lifeMax = runtime.highestBoughtPrice[entry.category]
	if lifeMax ~= nil and entry.price <= lifeMax then
		runtime.skippedCache[key] = true
		return true
	end
	if (entry.category == "Shovel" and hasToolInInventory(entry.name)) or queryRemoteOwnership(entry.name) == true then
		runtime.ownedCache[key] = true
		markPurchasedItem(entry, false)
		return true
	end
	return false
end

local function tryUpgradeSmart()
	if not checkoutRemote then return false, "Checkout remote missing" end
	if not (runtime.upgradeCategories.Shovel or runtime.upgradeCategories.Backpack or runtime.upgradeCategories.Pet) then
		return false, "Select Shovel, Backpack, or Pets"
	end
	resetUpgradeProgressIfRebirthed()
	for _, cat in ipairs({ "Shovel", "Backpack", "Pet" }) do
		if runtime.upgradeCategories[cat] then ensureLatestBoughtEquippedOnce(cat) end
	end
	local coins = getPlayerCoins()
	if coins == nil then return false, "Cannot read coins" end

	local chosen
	for _, entry in ipairs(ALL_UPGRADE_CANDIDATES) do
		if not runtime.active or not runtime.autoUpgrade then return false, "Stopped" end
		if runtime.upgradeCategories[entry.category] and entry.price <= coins and not isItemOwnedOrSkipped(entry) then
			chosen = entry
			break
		end
	end
	if not chosen then
		if not runtime.autoDig then
			setStatus(anyToggleEnabled() and "Active" or "Idle")
		end
		return false, ""
	end

	setStatus("Upgrading (" .. chosen.category .. "): " .. chosen.name)
	local ok = pcall(function()
		if checkoutRemote:IsA("RemoteEvent") then checkoutRemote:FireServer(chosen.name)
		elseif checkoutRemote:IsA("RemoteFunction") then checkoutRemote:InvokeServer(chosen.name) end
	end)
	if ok then
		-- Wait for the server to replicate the purchased shovel into the Backpack.
		local confirmDeadline = os.clock() + (chosen.category == "Shovel" and 4.0 or 1.0)
		local owned = false
		repeat
			runtime.ownershipQueryCache[string.lower(chosen.name)] = nil
			local inventoryHasItem = chosen.category == "Shovel" and hasToolInInventory(chosen.name)
			local remoteSaysOwned = queryRemoteOwnership(chosen.name) == true
			owned = inventoryHasItem or remoteSaysOwned
			if owned then break end
			task.wait(0.2)
		until not runtime.active or os.clock() >= confirmDeadline

		local coinsAfter = getPlayerCoins()
		-- A coin decrease alone is not proof that a shovel was granted.
		local purchaseConfirmed = (chosen.category == "Shovel" and owned)
			or (chosen.category ~= "Shovel" and (owned or (coinsAfter ~= nil and coinsAfter < coins)))
		if purchaseConfirmed then
			runtime.ownedCache[string.lower(chosen.name)] = true
			markPurchasedItem(chosen, true)
			if chosen.category == "Shovel" then
				local equipped = equipSlotOne(chosen.name)
				runtime.equippedLatestForCategory.Shovel = equipped
				runtime.digCooldownUntil = 0
				if not equipped then
					return false, "Purchased " .. chosen.name .. " but equip not verified"
				end
			end
			return true, chosen.category == "Shovel" and ("Purchased & equipped: " .. chosen.name) or ("Upgraded: " .. chosen.name)
		end
	end
	return false, "Upgrade not confirmed"
end

local function tryRebirth(coins)
	if not rebirthRemote or not rebirthRemote.Parent then
		local events = ReplicatedStorage:FindFirstChild("Events")
		rebirthRemote = events and events:FindFirstChild("Rebirth")
	end
	if not rebirthRemote then return false, "Rebirth remote missing" end
	local needed = getRebirthCost()
	if needed == nil then return false, "Cannot read Rebirth cost" end
	if coins == nil then return false, "Cannot read coins" end
	if coins < needed then return false, "Need " .. tostring(math.floor(needed)) .. " coins" end

	local rebirthsBefore = getRebirthCount()
	setStatus("Rebirthing...")
	local ok, err = pcall(function()
		if rebirthRemote:IsA("RemoteEvent") then rebirthRemote:FireServer()
		elseif rebirthRemote:IsA("RemoteFunction") then rebirthRemote:InvokeServer()
		else error("Unsupported Rebirth remote type") end
	end)
	if not ok then return false, "Rebirth failed: " .. tostring(err) end

	-- Wait for replicated stats/UI to update. A missing reading is never treated as success.
	local confirmed, coinsAfter, nextCost = false, nil, nil
	local deadline = os.clock() + 8
	repeat
		task.wait(0.25)
		coinsAfter = getPlayerCoins()
		nextCost = getRebirthCost()
		local rebirthsAfter = getRebirthCount()
		if (coinsAfter ~= nil and coinsAfter < coins)
			or (nextCost ~= nil and nextCost ~= needed)
			or (rebirthsBefore ~= nil and rebirthsAfter ~= nil and rebirthsAfter > rebirthsBefore) then
			confirmed = true
			break
		end
	until os.clock() >= deadline

	if not confirmed then return false, "Rebirth not confirmed - check coin/cost readings" end
	resetUpgradeProgress()
	if nextCost ~= nil then runtime.lastKnownRebirthCost = nextCost end
	local equipped = reEquipDigToolAfterRebirth(12.0)
	runtime.digToolEquipRetryUntil = equipped and 0 or (os.clock() + 1.0)
	runtime.digCooldownUntil = 0
	return true, "Rebirthed (items reset)"
end

local function acquireRuntimeLock(phaseName)
	if runtime.busy then return nil end
	local owner = {}
	runtime.busy = true
	runtime.lockOwner = owner
	runtime.phase = phaseName
	return owner
end

local function releaseRuntimeLock(owner)
	-- Only the task that acquired the lock may release it. A finishing loop must
	-- never clear another loop's busy state or phase.
	if owner and runtime.lockOwner == owner then
		runtime.lockOwner = nil
		runtime.busy = false
		runtime.phase = "idle"
		return true
	end
	return false
end

local function runLockedPhase(phaseName, actionFn, onDone)
	local owner = acquireRuntimeLock(phaseName)
	if not owner then return false end
	local okCall, actionOk, msg = pcall(actionFn)
	if okCall then
		if msg ~= nil and msg ~= "" then setStatus(msg) end
		if onDone then pcall(onDone, actionOk) end
	else
		setStatus("Error (" .. phaseName .. "): " .. tostring(actionOk))
		if onDone then pcall(onDone, false) end
	end
	releaseRuntimeLock(owner)
	return okCall and actionOk
end

-- Background watcher for 0:00 timer; active only while the user enables Auto Dig
task.spawn(function()
	local r = getRootPart()
	if r then runtime.savedDigCFrame, runtime.savedDigPosition = r.CFrame, r.Position end
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		pcall(runBackgroundTimerReturn)
		task.wait(0.2)
	end
end)

-- Periodic UI live stat refresh (Coins, Rubies, Shovel)
task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		pcall(refreshStatusCard)
		task.wait(0.5)
	end
end)

-- Chest detection: live chest parts are coordinate-named BaseParts directly under
-- Workspace.SandBlocks, with Chest and Health children (confirmed from Explorer).
local CHEST_DIG_INTERVAL = 0.22
local CHEST_NO_PROGRESS_TIMEOUT = 8

local function isLiveChestPart(part)
	if not part or not part:IsA("BasePart") or not part.Parent then return false end
	local sandFolder = workspace:FindFirstChild("SandBlocks")
	if not sandFolder or not part:IsDescendantOf(sandFolder) then return false end
	local chestMarker = part:FindFirstChild("Chest")
	local health = part:FindFirstChild("Health")
	if not chestMarker or not health or not health:IsA("ValueBase") then return false end
	local hp = tonumber(health.Value)
	return hp ~= nil and hp > 0
end

local function getChestMeshSignature(meshObject)
	if not meshObject then return nil end
	local meshId, textureId
	if meshObject:IsA("SpecialMesh") then
		meshId, textureId = meshObject.MeshId, meshObject.TextureId
	elseif meshObject:IsA("MeshPart") then
		meshId, textureId = meshObject.MeshId, meshObject.TextureID
	else
		return nil
	end
	if not meshId or meshId == "" then return nil end
	local parentPart = meshObject:IsA("BasePart") and meshObject or meshObject.Parent
	local color = parentPart and parentPart:IsA("BasePart") and parentPart.Color or nil
	local vertexColor = meshObject:IsA("SpecialMesh") and meshObject.VertexColor or nil
	return { meshId = meshId, textureId = textureId or "", color = color, vertexColor = vertexColor }
end

local cachedChestTemplates = {}
if chestTemplatesFolder then
	for _, template in ipairs(chestTemplatesFolder:GetChildren()) do
		local sigs = {}
		for _, descendant in ipairs(template:GetDescendants()) do
			if descendant.Name == "Chest" then
				local sig = getChestMeshSignature(descendant)
				if sig then table.insert(sigs, sig) end
			end
		end
		if #sigs > 0 then
			cachedChestTemplates[template.Name] = sigs
		end
	end
end

local resolvedChestTypeCache = setmetatable({}, { __mode = "k" })

local function colorsClose(a, b)
	if not a or not b then return false end
	-- Color3 uses R/G/B; SpecialMesh.VertexColor is a Vector3 (X/Y/Z).
	local ar, ag, ab
	local br, bg, bb
	if typeof(a) == "Color3" then ar, ag, ab = a.R, a.G, a.B else ar, ag, ab = a.X, a.Y, a.Z end
	if typeof(b) == "Color3" then br, bg, bb = b.R, b.G, b.B else br, bg, bb = b.X, b.Y, b.Z end
	if ar == nil or ag == nil or ab == nil or br == nil or bg == nil or bb == nil then return false end
	return math.abs(ar - br) < 0.025
		and math.abs(ag - bg) < 0.025
		and math.abs(ab - bb) < 0.025
end

local function getChestTypeName(part)
	if not part then return nil end
	local cachedName = resolvedChestTypeCache[part]
	if cachedName ~= nil then return cachedName end

	-- Match the live chest mesh against cached templates. Empty/unreplicated texture
	-- IDs are not wildcards; if mesh/color data cannot uniquely identify a tier,
	-- wait for replication rather than selecting the wrong chest type.
	local liveMesh = part:FindFirstChild("Chest")
	local liveSig = getChestMeshSignature(liveMesh)
	if not liveSig then return nil end
	local bestName, bestScore, tied = nil, -1, false
	for templateName, sigs in pairs(cachedChestTemplates) do
		for _, sig in ipairs(sigs) do
			if sig.meshId == liveSig.meshId then
				local score, compatible = 1, true
				if liveSig.textureId ~= "" and sig.textureId ~= "" then
					if liveSig.textureId ~= sig.textureId then compatible = false else score += 8 end
				elseif liveSig.textureId == "" then
					-- Do not accept a texture-ambiguous match while the live texture
					-- is empty; color must provide a reliable discriminator.
					if not liveSig.vertexColor or not sig.vertexColor
						or not colorsClose(liveSig.vertexColor, sig.vertexColor) then
						compatible = false
					else
						score += 4
					end
				elseif sig.textureId == "" then
					compatible = false
				end
				if compatible then
					if liveSig.color and sig.color and colorsClose(liveSig.color, sig.color) then score += 2 end
					if liveSig.vertexColor and sig.vertexColor and colorsClose(liveSig.vertexColor, sig.vertexColor) then score += 1 end
					if score > bestScore then bestName, bestScore, tied = templateName, score, false
					elseif score == bestScore and bestName ~= templateName then tied = true end
				end
			end
		end
	end
	if tied then return nil end
	if bestName then
		resolvedChestTypeCache[part] = bestName
	end
	return bestName
end

local function isChestTypeSelected(part)
	local typeName = getChestTypeName(part)
	if not typeName then return false end
	return runtime.selectedChestTypes[typeName] == true
end

local islandsFolder = ReplicatedStorage:FindFirstChild("Islands")

local function getAllIslandAnchorPositions()
	local anchors = {}
	if not islandsFolder then return anchors end
	for _, island in ipairs(islandsFolder:GetChildren()) do
		for _, anchorName in ipairs({ "StartPos", "Teleport", "SellCF", "UpgradeCF" }) do
			local anchor = island:FindFirstChild(anchorName)
			local cf = nil
			if anchor and anchor:IsA("CFrameValue") then
				cf = anchor.Value
			elseif anchor and anchor:IsA("BasePart") then
				cf = anchor.CFrame
			end
			if cf then
				table.insert(anchors, cf.Position)
			end
		end
	end
	return anchors
end

local function getCurrentIslandAnchor(pos)
	if not islandsFolder or not pos then return nil end
	local bestPos, bestDist = nil, math.huge
	for _, island in ipairs(islandsFolder:GetChildren()) do
		for _, anchorName in ipairs({ "StartPos", "Teleport", "SellCF", "UpgradeCF" }) do
			local anchor = island:FindFirstChild(anchorName)
			local cf = nil
			if anchor and anchor:IsA("CFrameValue") then
				cf = anchor.Value
			elseif anchor and anchor:IsA("BasePart") then
				cf = anchor.CFrame
			end
			if cf then
				local d = (cf.Position - pos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPos = cf.Position
				end
			end
		end
	end
	return bestPos
end

-- Only check chests in the island you are currently in (within ISLAND_CHEST_RADIUS of current island anchor).
local function findNextChestInCurrentArea(root, excluded)
	local sandFolder = workspace:FindFirstChild("SandBlocks")
	if not sandFolder or not root then return nil end
	local currentIslandPos = getCurrentIslandAnchor(root.Position)
	if not currentIslandPos then return nil end
	local allAnchors = getAllIslandAnchorPositions()

	local nearest, nearestDistance = nil, CONFIG.ISLAND_CHEST_RADIUS
	for _, child in ipairs(sandFolder:GetDescendants()) do
		if child:IsA("BasePart") then
			local wasFailed = type(excluded) == "table" and excluded[child] == true
			if not wasFailed and child:FindFirstChild("Chest") and child:FindFirstChild("Health") then
				local distFromIsland = (child.Position - currentIslandPos).Magnitude
				if distFromIsland < nearestDistance then
					local belongsToCurrentIsland = true
					for _, anchorPos in ipairs(allAnchors) do
						if (child.Position - anchorPos).Magnitude < distFromIsland - 1.0 then
							belongsToCurrentIsland = false
							break
						end
					end
					if belongsToCurrentIsland and isLiveChestPart(child) and isChestTypeSelected(child) then
						local playerDist = (child.Position - root.Position).Magnitude
						if playerDist < nearestDistance then
							nearest, nearestDistance = child, playerDist
						end
					end
				end
			end
		end
	end
	return nearest
end

local function getEquippedRemoteClick()
	local char = player.Character
	if not char then return nil end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") then
			local remote = child:FindFirstChild("RemoteClick", true)
			if remote then return remote end
		end
	end
	return nil
end

local function fireChestDig(remoteClick, chestPart)
	if not remoteClick or not chestPart or not chestPart.Parent then return false end
	local ok = pcall(function()
		if remoteClick:IsA("RemoteEvent") then
			remoteClick:FireServer(chestPart)
		elseif remoteClick:IsA("RemoteFunction") then
			remoteClick:InvokeServer(chestPart)
		end
	end)
	return ok
end

local chestLockSavedCollide = nil
local chestCharacterLocked = false

local function setChestCharacterLocked(locked)
	local char = player.Character
	local root = getRootPart()
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	if locked then
		if not chestCharacterLocked and char then
			chestLockSavedCollide = {}
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					chestLockSavedCollide[part] = part.CanCollide
					part.CanCollide = false
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end
		chestCharacterLocked = true
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.Anchored = true
		end
		if hum then
			hum.Sit = false
			hum.PlatformStand = false
		end
	else
		chestCharacterLocked = false
		if char and chestLockSavedCollide then
			for part, wasCollidable in pairs(chestLockSavedCollide) do
				if part and part.Parent then
					part.CanCollide = wasCollidable
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end
		chestLockSavedCollide = nil
		if root then
			root.Anchored = false
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
		restoreCharacterMovementState(char)
	end
end

local function stableTeleportToChest(chestPart)
	local char = player.Character
	local root = getRootPart()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum or not chestPart or not chestPart.Parent then return false end
	if hum.Health <= 0 then return false end

	setChestCharacterLocked(true)

	local _, yRot = root.CFrame:ToEulerAnglesYXZ()
	local insideCf = CFrame.new(chestPart.Position) * CFrame.Angles(0, yRot, 0)

	root.Anchored = false
	pcall(function() char:PivotTo(insideCf) end)
	if (root.Position - insideCf.Position).Magnitude > 0.2 then
		root.CFrame = insideCf
	end

	task.wait(0.05)
	if not root.Parent or not char.Parent then
		setChestCharacterLocked(false)
		return false
	end

	root.CFrame = insideCf
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true
	return true
end


-- Chest/normal Auto Dig handoff:
-- Chest digging temporarily owns the character only while a valid chest is being
-- processed. When no eligible chest remains (or a chest is unresponsive), the
-- saved digging position is restored and the normal Auto Dig loop is released.
task.spawn(function()
	local failedTargets = {}
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local chestLockOwner = runtime.autoDigChests and acquireRuntimeLock("chest_scan") or nil
		if chestLockOwner then
			-- Chest work and secondary automation share the same owner-checked lock.
			runtime.chestWorkerActive = true
			local chestPart = nil
			local okScan, scanErr = pcall(function()
				local root = getRootPart()
				if root then
					-- Drop references to chests that have already disappeared. Keep
					-- failed live chests excluded so the worker cannot retry one forever.
					for failedPart in pairs(failedTargets) do
						if not failedPart or not failedPart.Parent or not isLiveChestPart(failedPart) then
							failedTargets[failedPart] = nil
						end
					end
					chestPart = findNextChestInCurrentArea(root, failedTargets)
				end
			end)
			if not okScan then
				setStatus("Chest scan error: " .. tostring(scanErr))
			end

			if chestPart and runtime.autoDigChests then
				runtime.phase = "chest_dig"
				local okRun, errRun = pcall(function()
					if not stableTeleportToChest(chestPart) then
						failedTargets[chestPart] = true
						return
					end
					setStatus("Chest Dig: " .. chestPart.Name)
					local noProgressSince = os.clock()
					local healthObject = chestPart:FindFirstChild("Health")
					local lastHealth = healthObject and tonumber(healthObject.Value) or 0
					while runtime.active and runtime.autoDigChests and isLiveChestPart(chestPart) do
						local remoteClick = getEquippedRemoteClick()
						if not remoteClick then
							setStatus("Chest Dig: waiting for shovel")
							task.wait(0.4)
						else
							fireChestDig(remoteClick, chestPart)
							task.wait(CHEST_DIG_INTERVAL)
							if not isLiveChestPart(chestPart) then break end
							local currentHealth = chestPart:FindFirstChild("Health")
							local healthNow = currentHealth and tonumber(currentHealth.Value) or 0
							if healthNow < lastHealth then
								lastHealth = healthNow
								noProgressSince = os.clock()
							elseif os.clock() - noProgressSince > CHEST_NO_PROGRESS_TIMEOUT then
								-- Skip this still-existing chest and hand control back to
								-- normal Auto Dig if no other selected chest is available.
								failedTargets[chestPart] = true
								break
							end
						end
					end
				end)
				if not okRun then
					failedTargets[chestPart] = true
					setStatus("Chest Dig error: " .. tostring(errRun))
				end
			else
				setChestCharacterLocked(false)
				-- No selected chest is available. Do not teleport to an old saved
				-- CFrame; release the shared lock so Auto Dig continues beneath the
				-- character's current, physically valid position.
				if runtime.autoDig then
					setStatus("Digging under you")
				else
					setStatus("Chest Dig: waiting for selected chests")
				end
			end

			if not runtime.autoDigChests or not runtime.active then
				setChestCharacterLocked(false)
			end

			runtime.chestWorkerActive = false
			releaseRuntimeLock(chestLockOwner)
			-- Give normal Auto Dig time to work when no chest is available;
			-- continue polling so newly spawned chests are picked up automatically.
			task.wait(chestPart and runtime.autoDigChests and 0.12 or 0.9)
		else
			setChestCharacterLocked(false)
			task.wait(0.2)
		end
	end
	setChestCharacterLocked(false)
end)

-- 1. Dedicated priority loop: Auto Dig
task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		if runtime.autoDig and not runtime.busy then
			local now = os.clock()
			if now >= runtime.digCooldownUntil and getRootPart() then
				local dug, digErr = performAutoDig()
				local canWriteStatus = (not runtime.busy)
					and runtime.phase ~= "sell"
					and runtime.phase ~= "rebirth"
					and runtime.phase ~= "timer_return"
					and not runtime.autoBuyCrate

				if dug then
					if canWriteStatus then
						setStatus("Digging under you")
					end
					runtime.digCooldownUntil = now + CONFIG.DIG_COOLDOWN_SUCCESS
				else
					if canWriteStatus then
						setStatus("Dig: " .. tostring(digErr))
					end
					runtime.digCooldownUntil = now + CONFIG.DIG_COOLDOWN_FAIL
				end
			end
			task.wait(0.14)
		else
			task.wait(0.2)
		end
	end
end)

-- 2. Secondary loop: Auto Rebirth -> Auto Sell -> Auto Upgrade -> Auto Buy Crate -> Auto Open Crate
task.spawn(function()
	resetUpgradeProgressIfRebirthed()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			if not getRootPart() then setStatus("Waiting for character..."); return end
			resetUpgradeProgressIfRebirthed()

			if runtime.autoRebirth and not runtime.busy and now >= runtime.rebirthCooldownUntil then
				local coins, needed = getPlayerCoins(), getRebirthCost()
				if coins ~= nil and needed ~= nil and coins >= needed then
					runLockedPhase("rebirth", function() return tryRebirth(coins) end, function(rb)
						runtime.rebirthCooldownUntil = rb and 0 or (os.clock() + 0.15)
					end)
					return
				elseif coins == nil then
					setStatus("Cannot read coins")
					runtime.rebirthCooldownUntil = os.clock() + 1.0
				end
			end

			if runtime.autoSell and not runtime.busy and now >= runtime.sellCooldownUntil and isBackpackFull() then
				runLockedPhase("sell", performAutoSell, function()
					runtime.sellCooldownUntil = os.clock() + 0.4
				end)
				return
			end

			if runtime.autoUpgrade and not runtime.busy and now >= runtime.upgradeCooldownUntil then
				local upgraded = runLockedPhase("upgrade", tryUpgradeSmart, function(up)
					runtime.upgradeCooldownUntil = os.clock() + (up and 0.2 or 0.5)
				end)
				if upgraded then return end
			end

			if runtime.autoBuyCrate and not runtime.busy and now >= runtime.buyCrateCooldownUntil then
				local bought = runLockedPhase("buy_crate", performAutoBuyCrate, function(b)
					runtime.buyCrateCooldownUntil = os.clock() + (b and 0.35 or 1.0)
				end)
				if bought then return end
			elseif runtime.autoBuyCrate and not runtime.busy and runtime.lastBuyCrateStatus and runtime.phase == "idle" then
				setStatus(runtime.lastBuyCrateStatus)
			end

			if runtime.autoOpenCrate and not runtime.busy and now >= runtime.openCrateCooldownUntil then
				local opened = runLockedPhase("open_crate", performAutoOpenCrate, function(o)
					runtime.openCrateCooldownUntil = os.clock() + (o and 0.35 or 1.0)
				end)
				if opened then return end
			end

			if runtime.phase ~= "timer_return" and not runtime.busy then
				if not anyToggleEnabled() then
					setStatus("Idle")
				elseif not runtime.autoDig and runtime.autoSell and not isBackpackFull() and not runtime.autoBuyCrate then
					setStatus("Auto Sell: Ready")
				end
			end
		end)

		if not okTick then
			-- Only recover shared state when no task owns the lock; never clear a
			-- chest/secondary action's busy flag or alter its character movement.
			if runtime.lockOwner == nil then
				runtime.busy, runtime.phase = false, "idle"
				restoreCharacterMovementState(player.Character)
			end
			setStatus("Error: " .. tostring(tickErr))
		end
		task.wait(0.1)
	end
	cleanupConns()
end)
