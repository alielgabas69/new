	if catBtn then
		setStatus("Selecting " .. cat)
		triggerGuiButton(catBtn)
		task.wait(0.55)
	end

	local shop = getUpgradeShopGui()
	local buyBtn = findBuyButton(shop)
	local bought, lowRight, lowLeft = false, nil, nil
	if buyBtn and shop and shop.Visible then
		setStatus("Scanning " .. cat)
		bought, lowRight = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Right", true), coins)
		if not bought then
			bought, lowLeft = scanAndPurchase(shop, buyBtn, shop:FindFirstChild("Left", true), coins)
		end
		local lowest = lowRight
		if lowLeft and (not lowest or lowLeft < lowest) then
			lowest = lowLeft
		end
		if cat == "Backpack" then
			if bought then runtime.minBpCost = nil else runtime.minBpCost = lowest end
		elseif cat == "Shovel" then
			if bought then runtime.minShCost = nil else runtime.minShCost = lowest end
		end
	end
	return bought
end

task.spawn(function()
	while runtime.active and _G.SandHubRuntime == runtime and screenGui.Parent do
		local okTick, tickErr = pcall(function()
			local now = os.clock()
			local char = player.Character
			local root = getRootPart()
			if not root then
				setStatus("Waiting Character...")
				return
			end

			if runtime.autoSell and not runtime.busy and now >= runtime.sellCooldownUntil then
				if isBackpackFull() then
					runtime.busy = true
					local prevCF = root.CFrame
					local sellCF, sellInst = findNearestWorkspaceHut("SellHut", root.Position)
					if sellCF then
						setStatus("Selling")
						moveToCFrame(sellCF, sellInst, true)
						local waitStart = os.clock()
						while runtime.active and isBackpackFull() and (os.clock() - waitStart) < 3 do
							zeroCharacterVelocities(player.Character, getRootPart())
							fireTouchOnce(sellInst)
							task.wait(0.35)
						end
						setStatus("Returning")
						moveToCFrame(prevCF, nil, false)
						runtime.sellCooldownUntil = os.clock() + 3
					else
						setStatus("SellHut Not Found")
						runtime.sellCooldownUntil = os.clock() + 2
					end
					runtime.busy = false
				else
					setStatus("Auto Sell: Ready")
				end
			end

			if runtime.autoUpgrade and not runtime.busy and now >= runtime.upgradeCooldownUntil then
				local coins = getPlayerCoins()
				if not coins or coins <= 0 or not canAffordAnyKnownUpgrade(coins) then
					setStatus("Not Enough Coins")
					runtime.upgradeCooldownUntil = os.clock() + 1.5
				else
					local cat = chooseCategoryToCheck(coins)
					if not cat then
						setStatus("Not Enough Coins")
						runtime.upgradeCooldownUntil = os.clock() + 1.5
					else
						runtime.busy = true
						local prevCF = root.CFrame
						local hutCF, hutInst = findNearestWorkspaceHut("UpgradeHut", root.Position)

						if hutCF then
							setStatus("Going Hut -> " .. cat)
							moveToCFrame(hutCF, hutInst, true)

							local g = getMainGui()
							local catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
							local shop = getUpgradeShopGui()

							if not (shop and shop.Visible) and not (catFrame and catFrame.Visible) then
								for _ = 1, 5 do
									if not runtime.active or not runtime.autoUpgrade then
										break
									end
									zeroCharacterVelocities(player.Character, getRootPart())
									shop = getUpgradeShopGui()
									catFrame = g and g:FindFirstChild("SelectUpgradeCategory")
									if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
										break
									end
									fireTouchOnce(hutInst)
									task.wait(0.25)
								end
							end

							local bought = false
							if (shop and shop.Visible) or (catFrame and catFrame.Visible) then
								bought = openAndScanCategory(cat, coins)
								if not bought and cat == "Shovel" and runtime.minBpCost and coins >= runtime.minBpCost then
									closeShopOnce()
									task.wait(0.25)
									bought = openAndScanCategory("Backpack", coins)
								elseif not bought and cat == "Backpack" and runtime.minShCost and coins >= runtime.minShCost then
									closeShopOnce()
									task.wait(0.25)
									bought = openAndScanCategory("Shovel", coins)
								end
							end

							closeShopOnce()
							setStatus("Returning")
							moveToCFrame(prevCF, nil, false)
							runtime.upgradeCooldownUntil = bought and (os.clock() + 1.5) or (os.clock() + 3.5)
						else
							setStatus("UpgradeHut Not Found")
							runtime.upgradeCooldownUntil = os.clock() + 2
						end
						runtime.busy = false
					end
				end
			end

			if not runtime.busy and not runtime.autoSell and not runtime.autoUpgrade then
				setStatus("Idle")
			end
		end)

		if not okTick then
			runtime.busy = false
			setStatus("Error: " .. tostring(tickErr))
		end
		task.wait(0.25)
	end
end)
