local JendralHans = loadstring(game:HttpGet("https://pastebin.com/raw/kMrXLdJd"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local VirtualUser = game:GetService("VirtualUser")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local Window = JendralHans:Init({
	Name = "Treasure Hunt Simulator",
	Subtitle = "By GANTJENK",
	FolderName = "JHConfigs",
	FileName = tostring(game.GameId) .. ".json"
})

local MainTab = Window:CreateTab("Main", 4483362458)
_G.MainTab = MainTab
local CratesTab = Window:CreateTab("Crates", 4483362458)
local ChestsTab = Window:CreateTab("Chests", 4483362458)

local Events = ReplicatedStorage:WaitForChild("Events")
local AreaSell = Events:WaitForChild("AreaSell")
local RebirthEvent = Events:WaitForChild("Rebirth")
local GetStats = Events:WaitForChild("GetStats")
local EquipShovel = Events:FindFirstChild("EquipShovel")
local Checkout = Events:FindFirstChild("Checkout")
local CheckIfOwned = Events:FindFirstChild("CheckIfOwned")
local BuyCrate = Events:FindFirstChild("BuyCrate")
local SendOpenCrate = Events:FindFirstChild("SendOpenCrate")
local SandBlocks = Workspace:WaitForChild("SandBlocks")
local Shovels = ReplicatedStorage:WaitForChild("Shovels")
local CratesFolder = ReplicatedStorage:FindFirstChild("Crates")
local ChestsFolder = ReplicatedStorage:FindFirstChild("Chests")
local OldChestsFolder = ReplicatedStorage:FindFirstChild("OldChests")

local QUICK_DIG_ID = 3831582
local SELL_POS = CFrame.new(3, 10, -160)
local AREA = { minX = -40, maxX = 20, minZ = -235, maxZ = -175 }
local MINING_POS = CFrame.new(-13.4, 9.6, -202.6)
local miningReturn = nil

local STAT_INDEX = {
	coins = 7,
	rubies = 15,
	candy = 44,
}

local CRATE_INDEX = {
	Tier1 = 16, Tier2 = 17, Tier3 = 18, Tier4 = 19, Tier5 = 20, Tier6 = 21,
	Tier1Hat = 22, Tier2Hat = 23, Tier3Hat = 24, Tier4Hat = 25, Tier5Hat = 26, Tier6Hat = 27,
	Tier1Halloween = 28, Tier2Halloween = 29,
}

local State = {
	autoFarm = false,
	autoMining = false,
	autoSell = true,
	autoRebirth = false,
	antiAfk = false,
	limitArea = false,
	alwaysShovel = false,
	autoBuyCrate = false,
	autoOpenCrate = false,
	digDelay = 0.08,
	digTimeout = 12,
	buyQty = 1,
	openDelay = 10,
	selectedShovel = nil,
	buyCrate = nil,
	openCrate = "All",
	chestsFarmed = 0,
	cratesBought = 0,
	cratesOpened = 0,
	status = "Idle",
}

local excludedChests = {}
local blacklist = {}
local selling = false
local quickDig = false

local function notify(title, content, duration)
	pcall(function()
		Window:Notify({ Title = title, Content = content, Duration = duration or 2 })
	end)
end

pcall(function()
	quickDig = MarketplaceService:UserOwnsGamePassAsync(LocalPlayer.UserId, QUICK_DIG_ID)
end)

local function getHRP()
	local char = LocalPlayer.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getStats()
	local t = { pcall(function() return GetStats:InvokeServer() end) }
	if not t[1] then return nil end
	table.remove(t, 1)
	return t
end

local function hasDigRemote(tool)
	return tool and tool:IsA("Tool") and tool:FindFirstChild("RemoteClick", true) ~= nil
end

local function getTool()
	local char = LocalPlayer.Character
	if not char then return nil end
	for _, child in ipairs(char:GetChildren()) do
		if hasDigRemote(child) then
			return child
		end
	end

	local hum = char:FindFirstChildOfClass("Humanoid")
	local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
	if hum and bp then
		local pick
		if State.selectedShovel and State.selectedShovel ~= "None" then
			local candidate = bp:FindFirstChild(State.selectedShovel)
			if hasDigRemote(candidate) then
				pick = candidate
			end
		end
		if not pick then
			for _, item in ipairs(bp:GetChildren()) do
				if hasDigRemote(item) then
					pick = item
					break
				end
			end
		end
		if pick then
			pcall(function() hum:EquipTool(pick) end)
			local deadline = os.clock() + 0.6
			while os.clock() < deadline do
				if pick.Parent == char and hasDigRemote(pick) then
					return pick
				end
				task.wait(0.05)
			end
		end
	end

	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Tool") then
			return child
		end
	end
	return nil
end

local function getGui()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	return pg and pg:FindFirstChild("Gui")
end

local function backpackFull()
	local ok, res = pcall(function()
		return getGui().Popups.BackpackFull.Visible == true
	end)
	return ok and res
end

local function readNumber(path)
	local ok, res = pcall(function()
		local obj = getGui()
		for _, name in ipairs(path) do
			obj = obj[name]
		end
		return tonumber((obj.Text:gsub("[^%d]", "")))
	end)
	return ok and res or nil
end

local function sellAndReturn()
	if selling then return end
	local hrp = getHRP()
	if not hrp then return end
	selling = true
	local saved = hrp.CFrame
	hrp.CFrame = SELL_POS
	task.wait(0.1)
	pcall(function() AreaSell:FireServer() end)
	task.wait(0.2)
	hrp = getHRP()
	if hrp then hrp.CFrame = saved end
	selling = false
end

local knownChestTemplateNames = {}
do
	for _, folder in ipairs({ ChestsFolder, OldChestsFolder }) do
		if folder then
			for _, tpl in ipairs(folder:GetChildren()) do
				knownChestTemplateNames[tpl.Name:lower()] = tpl.Name
			end
		end
	end
end

local function getChestHealth(block)
	local hp = block:FindFirstChild("Health")
	if hp and hp:IsA("ValueBase") then
		return tonumber(hp.Value) or 0
	end
	return nil
end

local function isChestPart(block)
	if not block or not block:IsA("BasePart") or not block.Parent then
		return false
	end
	local hp = getChestHealth(block)
	if hp ~= nil and hp <= 0 then
		return false
	end
	if block:FindFirstChild("Chest") ~= nil or block:FindFirstChild("BasicChest") ~= nil then
		return true
	end
	if hp ~= nil and block.Name:lower():find("chest", 1, true) ~= nil then
		return true
	end
	return false
end

local function getChestMatchLabels(block)
	local labels = { block.Name:lower() }
	for _, key in ipairs({ "Chest", "BasicChest", "Mat", "ChestType", "Type" }) do
		local child = block:FindFirstChild(key)
		if child then
			table.insert(labels, child.Name:lower())
			if child:IsA("ValueBase") and type(child.Value) == "string" then
				table.insert(labels, child.Value:lower())
			end
		end
	end
	return labels
end

local function isExcluded(block)
	local labels = getChestMatchLabels(block)
	for chestName, excluded in pairs(excludedChests) do
		if excluded then
			local needle = chestName:lower()
			for _, lbl in ipairs(labels) do
				if lbl == needle or string.find(lbl, needle, 1, true) then
					return true
				end
			end
		end
	end
	return false
end

local function inArea(block)
	local p = block.Position
	return p.X >= AREA.minX and p.X <= AREA.maxX and p.Z >= AREA.minZ and p.Z <= AREA.maxZ
end

local function findTarget()
	local hrp = getHRP()
	local origin = hrp and hrp.Position or Vector3.zero
	local best, bestDist = nil, math.huge
	local now = os.clock()

	for _, desc in ipairs(SandBlocks:GetDescendants()) do
		if desc:IsA("BasePart") and isChestPart(desc) then
			local bl = blacklist[desc]
			if not (bl and now < bl) and not isExcluded(desc) and (not State.limitArea or inArea(desc)) then
				local d = (desc.Position - origin).Magnitude
				if d < bestDist then
					best, bestDist = desc, d
				end
			end
		end
	end
	return best
end

local function fireDig(tool, block)
	local remote = tool and tool:FindFirstChild("RemoteClick", true)
	if remote and block and block.Parent then
		local ok = pcall(function()
			if remote:IsA("RemoteEvent") then
				remote:FireServer(block)
			elseif remote:IsA("RemoteFunction") then
				remote:InvokeServer(block)
			end
		end)
		return ok
	end
	return false
end

local function digChest(block)
	local startTime = os.clock()
	local lastProgress = os.clock()
	local lastHp = getChestHealth(block)
	pcall(function() block.CanCollide = false end)

	while State.autoFarm and block and block.Parent and (os.clock() - startTime) < State.digTimeout do
		local curHp = getChestHealth(block)
		if curHp ~= nil and curHp <= 0 then
			break
		end
		if curHp ~= nil and lastHp ~= nil and curHp < lastHp then
			lastHp = curHp
			lastProgress = os.clock()
		end
		if (os.clock() - lastProgress) > 5.0 then
			break
		end

		if State.autoSell and backpackFull() then
			sellAndReturn()
		end

		local hrp = getHRP()
		if not hrp then break end
		if hrp.Anchored then hrp.Anchored = false end
		hrp.CFrame = CFrame.new(block.Position)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero

		local tool = getTool()
		if tool then
			if fireDig(tool, block) then
				lastProgress = os.clock()
			end
		end
		task.wait(State.digDelay)
	end

	local finalHp = getChestHealth(block)
	if not block or not block.Parent or (finalHp ~= nil and finalHp <= 0) then
		State.chestsFarmed += 1
		return true
	end

	blacklist[block] = os.clock() + 12
	return false
end

task.spawn(function()
	while true do
		if State.autoFarm then
			State.status = "Searching chests..."
			local target = findTarget()
			if target then
				State.status = "Digging chest: " .. target.Name
				digChest(target)
			else
				State.status = "No matching chests nearby"
				task.wait(0.4)
			end
			task.wait(0.05)
		else
			task.wait(0.25)
		end
	end
end)

local digRayParams = RaycastParams.new()
digRayParams.FilterType = Enum.RaycastFilterType.Exclude
digRayParams.IgnoreWater = true

local function findDigSandTarget(hrp, char, range)
	if not hrp then return nil end
	digRayParams.FilterDescendantsInstances = { char }
	local rayHit = Workspace:Raycast(hrp.Position, Vector3.new(0, -8, 0), digRayParams)
	if rayHit and rayHit.Instance and rayHit.Instance:IsA("BasePart") then
		local part = rayHit.Instance
		if part:IsDescendantOf(SandBlocks) and not part:FindFirstChild("Rock") then
			return part
		end
	end

	local best, bestDist = nil, range
	for _, b in ipairs(SandBlocks:GetDescendants()) do
		if b:IsA("BasePart") and b:FindFirstChild("Health") and not b:FindFirstChild("Rock") then
			local d = (b.Position - hrp.Position).Magnitude
			if d <= bestDist then
				best, bestDist = b, d
			end
		end
	end
	return best
end

task.spawn(function()
	while true do
		if State.autoMining and not State.autoFarm then
			local tool = getTool()
			local char = LocalPlayer.Character
			local hrp = getHRP()
			if tool and char and hrp then
				local cfg = tool:FindFirstChild("Configurations")
				local isBomb = cfg and cfg:FindFirstChild("ToolType") and cfg.ToolType.Value == "Bomb"
				if not isBomb then
					local range = (cfg and cfg:FindFirstChild("DigRange") and tonumber(cfg.DigRange.Value)) or 18
					local best = findDigSandTarget(hrp, char, range)
					if best then
						State.status = "Auto Digging..."
						fireDig(tool, best)
					else
						State.status = "Auto Dig: no sand in range"
					end
					local baseDelay = (cfg and cfg:FindFirstChild("AttackLength") and tonumber(cfg.AttackLength.Value)) or 0.12
					if quickDig then baseDelay = baseDelay / 2 end
					task.wait(math.max(0.04, baseDelay + 0.03))
				else
					task.wait(0.4)
				end
			else
				task.wait(0.35)
			end
		else
			task.wait(0.25)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if State.autoSell and not State.autoFarm and backpackFull() then
			sellAndReturn()
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if State.autoRebirth then
			local coins = readNumber({ "Buttons", "Coins", "Amount" })
			local needed = readNumber({ "Rebirth", "Needed", "Coins", "Amount" })
			if coins and needed and coins >= needed then
				pcall(function() RebirthEvent:FireServer() end)
				local t = os.clock()
				repeat
					task.wait(0.1)
					local ok, vis = pcall(function() return getGui().Popups.GiveReward.Visible end)
				until (ok and vis) or (os.clock() - t) > 3
				pcall(function() getGui().Popups.GiveReward.Visible = false end)
				notify("Auto Rebirth", "Rebirth successful")
				task.wait(1)
			end
		end
	end
end)

LocalPlayer.Idled:Connect(function()
	if State.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end
end)

local function equippedShovelName()
	local char = LocalPlayer.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end

local function isShovelOwned(name)
	if not CheckIfOwned then return false end
	local ok, res = pcall(function() return CheckIfOwned:InvokeServer(name) end)
	return ok and res == true
end

task.spawn(function()
	while true do
		task.wait(2)
		if State.alwaysShovel and State.selectedShovel and State.selectedShovel ~= "None" then
			if equippedShovelName() ~= State.selectedShovel then
				local name = State.selectedShovel
				if isShovelOwned(name) then
					if EquipShovel then
						pcall(function() EquipShovel:FireServer(name) end)
					end
				else
					local shovel = Shovels:FindFirstChild(name)
					local price = shovel and shovel:FindFirstChild("Price")
					local stats = getStats()
					local coins = stats and stats[STAT_INDEX.coins]
					if price and coins and coins >= price.Value and Checkout then
						pcall(function() Checkout:FireServer(name) end)
					end
				end
			end
		end
	end
end)

local function crateCost(crate)
	if crate:FindFirstChild("CoinsCost") then
		return "coins", crate.CoinsCost.Value
	elseif crate:FindFirstChild("RubyCost") then
		return "rubies", crate.RubyCost.Value
	elseif crate:FindFirstChild("CandyCost") then
		return "candy", crate.CandyCost.Value
	end
	return nil, nil
end

local crateOptions = {}
if CratesFolder then
	for _, c in ipairs(CratesFolder:GetChildren()) do
		table.insert(crateOptions, c.Name)
	end
	table.sort(crateOptions)
end
local openOptions = { "All" }
for _, n in ipairs(crateOptions) do
	table.insert(openOptions, n)
end
State.buyCrate = crateOptions[1]

task.spawn(function()
	while true do
		task.wait(1)
		if State.autoBuyCrate and BuyCrate and CratesFolder and State.buyCrate then
			local crate = CratesFolder:FindFirstChild(State.buyCrate)
			if crate then
				local currency, cost = crateCost(crate)
				local stats = getStats()
				if currency and cost and stats then
					local balance = stats[STAT_INDEX[currency]]
					local total = cost * State.buyQty
					if balance and balance >= total then
						pcall(function()
							BuyCrate:FireServer(crate, LocalPlayer.Name, State.buyQty)
						end)
						State.cratesBought += State.buyQty
						task.wait(0.5)
					end
				end
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.5)
		if State.autoOpenCrate and SendOpenCrate and CratesFolder then
			local stats = getStats()
			if stats then
				local opened = false
				for _, name in ipairs(crateOptions) do
					if not State.autoOpenCrate then break end
					if State.openCrate == "All" or State.openCrate == name then
						local idx = CRATE_INDEX[name]
						local owned = idx and stats[idx] or 0
						local crate = CratesFolder:FindFirstChild(name)
						if crate and type(owned) == "number" and owned > 0 then
							pcall(function() SendOpenCrate:FireServer(crate) end)
							State.cratesOpened += 1
							opened = true
							task.wait(State.openDelay)
							stats = getStats() or stats
						end
					end
				end
				if not opened then
					task.wait(1)
				end
			end
		end
	end
end)

local shovelOptions = {}
for _, s in ipairs(Shovels:GetChildren()) do
	table.insert(shovelOptions, s.Name)
end
table.sort(shovelOptions)

local defaultShovel
do
	local char = LocalPlayer.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	if tool and table.find(shovelOptions, tool.Name) then
		defaultShovel = tool.Name
	else
		defaultShovel = shovelOptions[1] or "None"
	end
end
State.selectedShovel = defaultShovel

-- ===================== UI =====================
MainTab:CreateSection("Auto Farm")

local _, _, _, statusCtrl = MainTab:CreateParagraph({
	Title = "Status",
	Content = "Idle"
})

MainTab:CreateToggle({
	Name = "Auto Farm Chest",
	Description = "Teleport to the nearest chest and dig it automatically",
	Flag = "THS_AutoFarm",
	CurrentValue = false,
	Callback = function(v)
		State.autoFarm = v
		if not v then
			State.status = "Idle"
		end
		notify("Auto Farm", v and "Enabled" or "Disabled")
	end
})

MainTab:CreateToggle({
	Name = "Auto Dig",
	Description = "Digs sand directly below you or nearest sand block in range",
	Flag = "THS_AutoMining",
	CurrentValue = false,
	Callback = function(v)
		if v then
			local hrp = getHRP()
			if hrp then
				miningReturn = hrp.CFrame
				local y = hrp.Position.Y
				if y >= 9 and y <= 11 then
					hrp.CFrame = MINING_POS
				end
			end
			State.autoMining = true
		else
			State.autoMining = false
			task.wait(0.2)
			local hrp = getHRP()
			if hrp and miningReturn then
				hrp.CFrame = miningReturn
			end
			miningReturn = nil
		end
		notify("Auto Dig", v and "Enabled" or "Disabled")
	end
})

MainTab:CreateToggle({
	Name = "Auto Sell",
	Description = "Sell automatically when the backpack is full",
	Flag = "THS_AutoSell",
	CurrentValue = true,
	Callback = function(v)
		State.autoSell = v
	end
})

MainTab:CreateToggle({
	Name = "Auto Rebirth",
	Description = "Rebirth automatically when you have enough coins",
	Flag = "THS_AutoRebirth",
	CurrentValue = false,
	Callback = function(v)
		State.autoRebirth = v
		notify("Auto Rebirth", v and "Enabled" or "Disabled")
	end
})

MainTab:CreateToggle({
	Name = "Limit Start Area",
	Description = "Only farm chests inside the small starter coordinates",
	Flag = "THS_LimitArea",
	CurrentValue = false,
	Callback = function(v)
		State.limitArea = v
	end
})

MainTab:CreateToggle({
	Name = "Anti AFK",
	Flag = "THS_AntiAfk",
	CurrentValue = false,
	Callback = function(v)
		State.antiAfk = v
	end
})

MainTab:CreateSection("Settings")

MainTab:CreateSlider({
	Name = "Dig Delay",
	Description = "Delay between attacks while farming",
	Range = { 0.02, 0.5 },
	Increment = 0.01,
	Suffix = " s",
	Flag = "THS_DigDelay",
	CurrentValue = 0.08,
	Callback = function(v)
		State.digDelay = v
	end
})

MainTab:CreateSlider({
	Name = "Dig Timeout",
	Description = "Skip a chest if it is not destroyed within this time",
	Range = { 3, 30 },
	Increment = 1,
	Suffix = " s",
	Flag = "THS_DigTimeout",
	CurrentValue = 12,
	Callback = function(v)
		State.digTimeout = v
	end
})

MainTab:CreateSection("Shovel")

local shovelDropdown = MainTab:CreateDropdown({
	Name = "Select Shovel",
	Options = shovelOptions,
	CurrentOption = defaultShovel,
	Flag = "THS_Shovel",
	Callback = function(option)
		if type(option) == "table" then option = option[1] end
		if not option then return end
		State.selectedShovel = option
	end
})

do
	local saved = shovelDropdown.State()
	if type(saved) == "string" and table.find(shovelOptions, saved) then
		State.selectedShovel = saved
	else
		shovelDropdown:Set(defaultShovel)
		State.selectedShovel = defaultShovel
	end
end

MainTab:CreateToggle({
	Name = "Always Use This Shovel",
	Description = "Checks every 2s: equips it if owned, buys it if you have enough coins",
	Flag = "THS_AlwaysShovel",
	CurrentValue = false,
	Callback = function(v)
		State.alwaysShovel = v
		notify("Always Use Shovel", v and ("ON: " .. tostring(State.selectedShovel)) or "OFF")
	end
})

MainTab:CreateButton({
	Name = "Equip Selected Shovel",
	Interact = "Equip",
	Callback = function()
		if EquipShovel and State.selectedShovel then
			pcall(function() EquipShovel:FireServer(State.selectedShovel) end)
			notify("Shovel", "Equip: " .. State.selectedShovel)
		end
	end
})

MainTab:CreateButton({
	Name = "Buy Selected Shovel",
	Interact = "Buy",
	Callback = function()
		if Checkout and State.selectedShovel then
			pcall(function() Checkout:FireServer(State.selectedShovel) end)
			notify("Shovel", "Checkout: " .. State.selectedShovel)
		end
	end
})

MainTab:CreateSection("Teleport")

MainTab:CreateButton({
	Name = "Teleport to Sell",
	Interact = "Teleport",
	Callback = function()
		local hrp = getHRP()
		if hrp then hrp.CFrame = SELL_POS end
	end
})

MainTab:CreateButton({
	Name = "Sell Now",
	Interact = "Sell",
	Callback = function()
		task.spawn(sellAndReturn)
	end
})

MainTab:CreateButton({
	Name = "Rebirth Now",
	Interact = "Rebirth",
	Callback = function()
		pcall(function() RebirthEvent:FireServer() end)
	end
})

MainTab:CreateButton({
	Name = "Reset Blacklist",
	Interact = "Reset",
	Callback = function()
		blacklist = {}
		notify("Blacklist", "Cleared")
	end
})

-- Crates tab
CratesTab:CreateSection({ Name = "Auto Buy Crate", Description = "Buy crates automatically when you have enough currency" })

local buyDropdown = CratesTab:CreateDropdown({
	Name = "Crate to Buy",
	Options = crateOptions,
	CurrentOption = crateOptions[1],
	Flag = "THS_BuyCrate",
	Callback = function(option)
		if type(option) == "table" then option = option[1] end
		if option then State.buyCrate = option end
	end
})

do
	local saved = buyDropdown.State()
	if type(saved) == "string" and table.find(crateOptions, saved) then
		State.buyCrate = saved
	end
end

CratesTab:CreateSlider({
	Name = "Buy Quantity",
	Range = { 1, 100 },
	Increment = 1,
	Flag = "THS_BuyQty",
	CurrentValue = 1,
	Callback = function(v)
		State.buyQty = v
	end
})

CratesTab:CreateToggle({
	Name = "Auto Buy Crate",
	Flag = "THS_AutoBuyCrate",
	CurrentValue = false,
	Callback = function(v)
		State.autoBuyCrate = v
		notify("Auto Buy Crate", v and "Enabled" or "Disabled")
	end
})

CratesTab:CreateButton({
	Name = "Buy Once",
	Interact = "Buy",
	Callback = function()
		if BuyCrate and CratesFolder and State.buyCrate then
			local crate = CratesFolder:FindFirstChild(State.buyCrate)
			if crate then
				pcall(function()
					BuyCrate:FireServer(crate, LocalPlayer.Name, State.buyQty)
				end)
			end
		end
	end
})

CratesTab:CreateSection({ Name = "Auto Open Crate", Description = "Open the crates you own in your inventory" })

local openDropdown = CratesTab:CreateDropdown({
	Name = "Crate to Open",
	Options = openOptions,
	CurrentOption = "All",
	Flag = "THS_OpenCrate",
	Callback = function(option)
		if type(option) == "table" then option = option[1] end
		if option then State.openCrate = option end
	end
})

do
	local saved = openDropdown.State()
	if type(saved) == "string" and table.find(openOptions, saved) then
		State.openCrate = saved
	end
end

CratesTab:CreateSlider({
	Name = "Open Delay",
	Description = "Delay between openings (spinner animation is ~9 seconds)",
	Range = { 1, 15 },
	Increment = 1,
	Suffix = " s",
	Flag = "THS_OpenDelay",
	CurrentValue = 10,
	Callback = function(v)
		State.openDelay = v
	end
})

CratesTab:CreateToggle({
	Name = "Auto Open Crate",
	Flag = "THS_AutoOpenCrate",
	CurrentValue = false,
	Callback = function(v)
		State.autoOpenCrate = v
		notify("Auto Open Crate", v and "Enabled" or "Disabled")
	end
})

CratesTab:CreateButton({
	Name = "Open Once",
	Interact = "Open",
	Callback = function()
		if SendOpenCrate and CratesFolder then
			local name = State.openCrate == "All" and State.buyCrate or State.openCrate
			local crate = name and CratesFolder:FindFirstChild(name)
			if crate then
				pcall(function() SendOpenCrate:FireServer(crate) end)
			end
		end
	end
})

-- Chests tab
local function addChestToggles(folder)
	if not folder then return end
	for _, chest in ipairs(folder:GetChildren()) do
		if excludedChests[chest.Name] == nil then
			excludedChests[chest.Name] = false
			local t = ChestsTab:CreateToggle({
				Name = "Skip " .. chest.Name,
				Flag = "THS_Skip_" .. chest.Name,
				CurrentValue = false,
				Callback = function(v)
					excludedChests[chest.Name] = v
				end
			})
			excludedChests[chest.Name] = t.State()
		end
	end
end

ChestsTab:CreateSection({ Name = "Exclude Chests", Description = "ON = chest is skipped during Auto Farm" })
addChestToggles(ChestsFolder)
addChestToggles(OldChestsFolder)

task.spawn(function()
	while true do
		task.wait(1)
		local coins = readNumber({ "Buttons", "Coins", "Amount" }) or 0
		local text = string.format(
			"State: %s\nChests dug: %d\nCrates bought: %d\nCrates opened: %d\nCoins: %d\nQuick Dig: %s",
			State.status,
			State.chestsFarmed,
			State.cratesBought,
			State.cratesOpened,
			coins,
			quickDig and "Yes" or "No"
		)
		pcall(function() statusCtrl:Set(nil, text) end)
	end
end)

notify("Treasure Hunt", "Script loaded", 3)

local Universal = loadstring(game:HttpGet("https://raw.githubusercontent.com/BIANTCA/Script/refs/heads/main/universal.lua"))()
Universal.CreateUniversalTab(Window, JendralHans, Players, RunService)
