-- [ScriptHub Gate v1] Read free.txt from GitHub Raw. Only "true" lets the script run.
-- "false", any other text, or a missing/unreachable file blocks execution.
-- Temporary free gate; will be replaced by a key system later.
local __shFreeOk = false
do
	local __shBase = "https://raw.githubusercontent.com/sq-roscript/ScriptHUB/main/free.txt?t="
	for __shTry = 1, 2 do
		local __shOk, __shRes = pcall(function()
			return game:HttpGet(__shBase .. tostring(os.time()) .. tostring(__shTry))
		end)
		if __shOk and type(__shRes) == "string" then
			local __shVal = string.gsub(__shRes, "%s+", "")
			__shVal = string.lower(__shVal)
			if __shVal == "true" then
				__shFreeOk = true
			end
			break
		end
	end
end
if not __shFreeOk then
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Script Hub",
			Text = "Access disabled (free.txt is not true)",
			Duration = 8,
		})
	end)
	warn("[ScriptHub] Access disabled: free.txt on GitHub is not 'true'.")
	return
end

-- CatBoy Assist for "Tame A CatBoy!" (Roblox, PlaceId 82236937626744)
-- Auto-Throw (Auto-Farm), Auto-Train (mit x2-Bonus-Auto-Klick), Auto-Buy Treat Shop,
-- Auto-Sell, Auto-Equip Best, Auto-Claim (Free + Offline).
-- Remotes (ReplicatedStorage.Remotes):
--   Throw_Start (RF) -> wait ~1.06s (meter peak at ~1.08s) -> Throw_Resolve(0.985)
--   -> wait FlightTime + 1s -> Throw_Complete (catches the animal)
--   Training_Start (RF) -> Training_Bonus (RE: id, expiry) -> Training_TapBonus(id) (RF, x2 Reps)
--   -> Training_Stop (RF)
--   Shop_Buy(index) (RF, Treat Shop), Shop_Equip(index) (RF)
--   Plot_SellAll, Plot_EquipBest, Shop_ClaimFree, Offline_Claim (all no args)
-- Readable master; tools/build.mjs copies it 1:1 to dist/catboy_assist.luau (plain .luau, no obfuscation).

local genv = getgenv and getgenv() or _G
local KEY = "SN_CatBoyAssist"
local run = (genv[KEY] or 0) + 1
genv[KEY] = run
local stopAt = genv.SNStop or 0
local function isAlive()
	return genv[KEY] == run and (genv.SNStop or 0) == stopAt
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local function invoke(name, ...)
	local f = Remotes:FindFirstChild(name)
	if not f then
		return false, { Ok = false, Reason = "NoRemote" }
	end
	local ok, res = pcall(f.InvokeServer, f, ...)
	if not ok then
		return false, { Ok = false, Reason = tostring(res) }
	end
	if type(res) ~= "table" then
		return false, { Ok = false, Reason = "BadResponse" }
	end
	return res.Ok ~= false, res
end

local function pick(t, keys)
	if type(t) ~= "table" then
		return nil
	end
	for _, k in ipairs(keys) do
		local v = rawget(t, k)
		if type(v) == "string" or type(v) == "number" then
			return tostring(v)
		end
	end
	return nil
end

local function describeCatch(res, fin)
	local name = pick(res, { "DisplayName", "ModelName", "Name" })
	local rarity = pick(res, { "Rarity", "RarityName" })
	local income = pick(res, { "Income" })
	local s = name or "gefangen"
	if rarity then
		s = s .. " (" .. rarity .. ")"
	end
	if income then
		s = s .. " +" .. income .. "/s"
	end
	if type(res) == "table" and rawget(res, "IsNew") == true then
		s = s .. " [NEU]"
	end
	if type(fin) == "table" and rawget(fin, "Id") ~= nil then
		s = s .. " #" .. tostring(rawget(fin, "Id"))
	end
	return s
end

local function reasonOf(r)
	local reason = pick(r, { "Reason", "Message", "Error" })
	return reason or "unbekannt"
end

local function fmtNum(n)
	n = tonumber(n) or 0
	local ok, NF = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NumberFormat"))
	end)
	if ok and type(NF) == "table" and type(NF.Money) == "function" then
		local ok2, s = pcall(NF.Money, n)
		if ok2 and type(s) == "string" then
			return s
		end
	end
	return tostring(math.floor(n))
end

-- =========================================================================
-- Shared state
-- =========================================================================
local stats = { throws = 0, catches = 0, fails = 0, sold = 0, soldMoney = 0, x2 = 0, trainSessions = 0, treats = 0 }
local lastErr = ""

-- which toggle callbacks already ran (so saved configs can resume loops after LoadConfig)
local toggleFired = {}

-- coordination between Auto-Throw and Auto-Train
local trainPending = false
local trainingActive = false
local inThrow = false
local autoX2 = true

-- =========================================================================
-- ScriptNow UI
-- =========================================================================
local SN = loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()

local hStatus, hStats, hLast, hTrain, hTreat
local statusText, statsText, lastText, trainText, treatText = "", "", "", "", ""
local function setText(handle, text, which)
	if which == "status" then
		if text == statusText then return end
		statusText = text
	elseif which == "stats" then
		if text == statsText then return end
		statsText = text
	elseif which == "train" then
		if text == trainText then return end
		trainText = text
	elseif which == "treat" then
		if text == treatText then return end
		treatText = text
	else
		if text == lastText then return end
		lastText = text
	end
	if handle then
		pcall(function() handle:SetText(text) end)
	end
end
local function setStatus(t) setText(hStatus, "Status: " .. t, "status") end
local function refreshStats()
	local money = "?"
	pcall(function()
		local ls = game:GetService("Players").LocalPlayer.leaderstats
		money = tostring(ls.Money.Value)
	end)
	local errPart = lastErr ~= "" and (" (" .. lastErr .. ")") or ""
	setText(hStats, string.format("Wuerfe: %d | Faenge: %d | Fehler: %d%s | x2: %d | Geld: %s", stats.throws, stats.catches, stats.fails, errPart, stats.x2, money), "stats")
end
local function setLast(t) setText(hLast, "Letzter Fang: " .. t, "last") end
local function refreshTrain()
	setText(hTrain, string.format("Training: %s | Sessions: %d | x2-Klicks: %d", trainingActive and "laeuft" or "aus", stats.trainSessions, stats.x2), "train")
end

local Window = SN:CreateWindow({
	Title = "CatBoy Assist",
	Subtitle = "Tame A CatBoy!",
	ToggleKey = Enum.KeyCode.RightShift,
	Size = UDim2.fromOffset(440, 540),
	Accent = Color3.fromRGB(255, 140, 200),
	ConfigFolder = "CatBoyAssist",
	AutoSave = true,
	OnClose = function()
		setStatus("Fenster geschlossen")
	end,
})

local Main = Window:CreateTab({ Name = "Farm", Icon = "zap" })
local TrainTab = Window:CreateTab({ Name = "Training", Icon = "activity" })
local Extra = Window:CreateTab({ Name = "Mehr", Icon = "settings" })
local Info = Window:CreateTab({ Name = "Info", Icon = "info" })

-- =========================================================================
-- Auto-Throw (Auto-Farm)
-- =========================================================================
Main:CreateSection("Auto-Farm")

hStatus = Main:CreateLabel("Status: bereit")
hStats = Main:CreateLabel("Wuerfe: 0 | Faenge: 0 | Fehler: 0 | x2: 0 | Geld: ?")
hLast = Main:CreateLabel("Letzter Fang: -")

local throwDelay = 2.5
local METER_WAIT = 1.06 -- meter peak is at ~1.085s (GameConfig.Throw.MeterBaseSpeed 0.55)
local METER_VALUE = 0.985

-- returns ok, info (Resolve result / error table), fin, aborted, skipped
local function throwCycle()
	if trainPending or trainingActive then
		return false, nil, nil, false, true
	end
	inThrow = true
	local ok, st = invoke("Throw_Start")
	if not ok then
		inThrow = false
		return false, st, nil, false, false
	end
	stats.throws = stats.throws + 1
	refreshStats()
	-- wait to the meter peak in small steps (stops promptly if the script is stopped)
	local t0 = os.clock()
	while os.clock() - t0 < METER_WAIT do
		if not isAlive() then
			inThrow = false
			return false, nil, nil, true, false
		end
		task.wait(0.04)
	end
	local ok2, res = invoke("Throw_Resolve", METER_VALUE)
	if not ok2 then
		pcall(invoke, "Throw_Cancel")
		inThrow = false
		return false, res, nil, false, false
	end
	local flight = tonumber(type(res) == "table" and res.FlightTime) or 2.0
	local total = flight + 1.0
	local t1 = os.clock()
	while os.clock() - t1 < total do
		if not isAlive() then
			inThrow = false
			return false, nil, nil, true, false
		end
		task.wait(0.1)
	end
	local ok3, fin = invoke("Throw_Complete")
	inThrow = false
	if not ok3 then
		return false, fin, nil, false, false
	end
	return true, res, fin, false, false
end

Main:CreateToggle({
	Name = "Auto-Throw (Auto-Farm)",
	Description = "Wirft automatisch mit perfektem Meter und faengt die Catboys",
	Default = false,
	Flag = "AutoThrow",
	Callback = function(on, active)
		toggleFired.AutoThrow = true
		if not on then
			setStatus("Auto-Throw aus")
			return
		end
		setStatus("Auto-Throw laeuft...")
		task.spawn(function()
			local failsInRow = 0
			while isAlive() and active() do
				-- pause while Auto-Train is pending or running
				while isAlive() and active() and (trainPending or trainingActive) do
					task.wait(0.15)
				end
				if not isAlive() or not active() then break end
				local ok, res, fin, aborted, skipped = throwCycle()
				if aborted then
					break
				end
				if skipped then
					task.wait(0.1)
					continue
				end
				if ok then
					failsInRow = 0
					lastErr = ""
					stats.catches = stats.catches + 1
					local desc = describeCatch(res, fin)
					setLast(desc)
					setStatus("Fang: " .. desc)
					refreshStats()
				else
					failsInRow = failsInRow + 1
					stats.fails = stats.fails + 1
					local reason = reasonOf(res)
					lastErr = reason
					refreshStats()
					setStatus("Fehler: " .. reason)
					if failsInRow >= 5 then
						setStatus("Gestoppt nach 5 Fehlern: " .. reason)
						break
					end
					task.wait(2)
				end
				local t = os.clock()
				while os.clock() - t < throwDelay do
					if not isAlive() or not active() or trainPending or trainingActive then break end
					task.wait(0.1)
				end
			end
			if isAlive() then
				setStatus("Auto-Throw aus")
			end
		end)
	end,
})

Main:CreateSlider({
	Name = "Pause zwischen Wuerfen",
	Description = "Wartezeit nach einem Fang (Spiel-Cooldown 2.5s)",
	Min = 2.0, Max = 10.0, Default = 2.5, Step = 0.5,
	Suffix = " s", Flag = "ThrowDelay",
	Callback = function(n)
		throwDelay = n
	end,
})

Main:CreateButton({
	Name = "Einmal werfen",
	Description = "Fuehrt einen einzelnen Auto-Wurf aus",
	Callback = function()
		task.spawn(function()
			setStatus("Einzelwurf...")
			local ok, res, fin, aborted, skipped = throwCycle()
			if aborted then
				return
			elseif skipped then
				setStatus("Training laeuft - bitte warten")
			elseif ok then
				stats.catches = stats.catches + 1
				lastErr = ""
				local desc = describeCatch(res, fin)
				setLast(desc)
				setStatus("Fang: " .. desc)
			elseif res then
				stats.fails = stats.fails + 1
				lastErr = reasonOf(res)
				setStatus("Fehler: " .. lastErr)
			end
			refreshStats()
		end)
	end,
})

-- =========================================================================
-- Training: Auto-Train + x2-Boni automatisch klicken
-- =========================================================================
TrainTab:CreateSection("Auto-Train")

hTrain = TrainTab:CreateLabel("Training: aus | Sessions: 0 | x2-Klicks: 0")

local trainDuration = 10
local farmBeforeTrain = 5
local trainStatusActive = false

-- x2 TapBonus: Server schickt Training_Bonus (id, expiry) waehrend des Trainings;
-- Training_TapBonus(id) gibt ExtraReps (x2) und XP.
local function hookBonus()
	local ev = Remotes:FindFirstChild("Training_Bonus")
	if not ev or not ev:IsA("RemoteEvent") then
		return
	end
	ev.OnClientEvent:Connect(function(id, expiry)
		if not isAlive() or not autoX2 or not trainingActive then
			return
		end
		task.spawn(function()
			if type(expiry) == "number" and expiry - workspace:GetServerTimeNow() <= 0.05 then
				return
			end
			local ok, r = invoke("Training_TapBonus", id)
			if ok then
				stats.x2 = stats.x2 + 1
				local extra = tonumber(type(r) == "table" and r.ExtraReps) or 1
				setStatus("x2 Bonus! +" .. tostring(extra) .. " Rep")
				refreshTrain()
				refreshStats()
			end
		end)
	end)
end
pcall(hookBonus)

local function trainSession(duration, activeFn)
	-- wait until a running throw has finished, so Training_Start does not hit "Throwing"
	trainPending = true
	local w0 = os.clock()
	while inThrow and os.clock() - w0 < 10 do
		if not isAlive() or not activeFn() then
			trainPending = false
			return false, nil, true
		end
		task.wait(0.1)
	end
	trainingActive = true
	trainPending = false
	refreshTrain()
	local ok, st = invoke("Training_Start")
	if not ok and reasonOf(st) == "Throwing" then
		pcall(invoke, "Throw_Cancel")
		task.wait(0.7)
		ok, st = invoke("Training_Start")
	end
	if not ok then
		trainingActive = false
		refreshTrain()
		return false, st, false
	end
	stats.trainSessions = stats.trainSessions + 1
	refreshTrain()
	local t0 = os.clock()
	while os.clock() - t0 < duration do
		if not isAlive() or not activeFn() then break end
		task.wait(0.2)
	end
	pcall(invoke, "Training_Stop")
	trainingActive = false
	refreshTrain()
	return true, st, false
end

TrainTab:CreateToggle({
	Name = "Auto-Train",
	Description = "Trainiert automatisch (Training_Start/Stop) nach der Farm-Zeit und klickt die x2-Boni",
	Default = false,
	Flag = "AutoTrain",
	Callback = function(on, active)
		toggleFired.AutoTrain = true
		if not on then
			if trainingActive then
				pcall(invoke, "Training_Stop")
			end
			trainPending = false
			trainingActive = false
			refreshTrain()
			setStatus("Auto-Train aus")
			return
		end
		if trainStatusActive then
			return
		end
		trainStatusActive = true
		setStatus("Auto-Train an (nach " .. tostring(farmBeforeTrain) .. "s Farmen)")
		task.spawn(function()
			while isAlive() and active() do
				local t = os.clock()
				while os.clock() - t < farmBeforeTrain do
					if not isAlive() or not active() then break end
					task.wait(0.1)
				end
				if not isAlive() or not active() then break end
				setStatus("Training laeuft... (" .. tostring(trainDuration) .. "s)")
				local ok, st, aborted = trainSession(trainDuration, active)
				if aborted then break end
				if ok then
					setStatus("Training fertig | x2-Klicks: " .. stats.x2)
					refreshStats()
				else
					setStatus("Training fehlgeschlagen: " .. reasonOf(st))
					task.wait(2)
				end
			end
			if isAlive() then
				if trainingActive then
					pcall(invoke, "Training_Stop")
				end
				trainingActive = false
				trainPending = false
				refreshTrain()
				setStatus("Auto-Train aus")
			end
			trainStatusActive = false
		end)
	end,
})

TrainTab:CreateSlider({
	Name = "Farmen vor Training",
	Description = "So viele Sekunden farmt Auto-Throw, bevor trainiert wird (0 = sofort)",
	Min = 0, Max = 60, Default = 5, Step = 1,
	Suffix = " s", Flag = "FarmBeforeTrain",
	Callback = function(n)
		farmBeforeTrain = n
	end,
})

TrainTab:CreateSlider({
	Name = "Trainingsdauer",
	Description = "So lange laeuft eine Training-Session (0.5s pro Rep)",
	Min = 3, Max = 60, Default = 10, Step = 1,
	Suffix = " s", Flag = "TrainDuration",
	Callback = function(n)
		trainDuration = n
	end,
})

TrainTab:CreateToggle({
	Name = "x2-Boni automatisch klicken",
	Description = "Klickt die x2-TapBonus-Buttons im Training sofort (Training_TapBonus)",
	Default = false,
	Flag = "AutoX2",
	Callback = function(on)
		autoX2 = on and true or false
	end,
})

TrainTab:CreateParagraph({
	Title = "So funktioniert Training",
	Content = "Auto-Train wartet die Farm-Zeit ab, startet dann Training_Start, laesst Auto-Throw pausieren und klickt jeden x2-Bonus (Training_Bonus) per Training_TapBonus. Nach der Trainingsdauer wird Training_Stop gerufen und Auto-Throw macht weiter. Jeder Rep gibt XP (Level erhoeht Throw Power).",
})

-- =========================================================================
-- Mehr: Auto-Sell, Auto-Equip Best, Auto-Claim, Treat Shop
-- =========================================================================
Extra:CreateSection("Verkaufen & Ausruesten")

local sellEvery = 30

local function sellAllNow(silent)
	local ok, r = invoke("Plot_SellAll")
	if ok then
		local count = tonumber(r.Count) or 0
		local money = tonumber(r.Money) or 0
		stats.sold = stats.sold + count
		stats.soldMoney = stats.soldMoney + money
		if not silent then
			setStatus(string.format("Verkauft: %d Catboys fuer %d", count, money))
		end
		refreshStats()
		return true
	end
	local reason = reasonOf(r)
	if not silent and reason ~= "Nothing" then
		setStatus("Verkauf fehlgeschlagen: " .. reason)
	end
	return false
end

Extra:CreateToggle({
	Name = "Auto-Sell (Rucksack)",
	Description = "Verkauft regelmaessig alle Catboys im Rucksack (Plot_SellAll)",
	Default = false,
	Flag = "AutoSell",
	Callback = function(on, active)
		toggleFired.AutoSell = true
		if not on then return end
		task.spawn(function()
			while isAlive() and active() do
				sellAllNow(false)
				local t = os.clock()
				while os.clock() - t < sellEvery do
					if not isAlive() or not active() then break end
					task.wait(0.25)
				end
			end
		end)
	end,
})

Extra:CreateSlider({
	Name = "Sell-Intervall",
	Min = 10, Max = 120, Default = 30, Step = 5,
	Suffix = " s", Flag = "SellEvery",
	Callback = function(n)
		sellEvery = n
	end,
})

Extra:CreateButton({
	Name = "Jetzt alles verkaufen",
	Description = "Ruft Plot_SellAll einmal auf",
	Callback = function()
		task.spawn(function()
			setStatus("Verkaufe...")
			if not sellAllNow(false) then
				setStatus("Verkauf: nichts zu verkaufen")
			end
		end)
	end,
})

Extra:CreateSection("Equip")

local equipEvery = 15

local function equipBestNow(silent)
	local ok, r = invoke("Plot_EquipBest")
	if ok then
		if not silent then setStatus("Beste Catboys ausgeruestet") end
		return true
	end
	if not silent then setStatus("Equip fehlgeschlagen: " .. reasonOf(r)) end
	return false
end

Extra:CreateToggle({
	Name = "Auto-Equip Best",
	Description = "Ruft regelmaessig Plot_EquipBest auf",
	Default = false,
	Flag = "AutoEquip",
	Callback = function(on, active)
		toggleFired.AutoEquip = true
		if not on then return end
		task.spawn(function()
			while isAlive() and active() do
				equipBestNow(true)
				local t = os.clock()
				while os.clock() - t < equipEvery do
					if not isAlive() or not active() then break end
					task.wait(0.25)
				end
			end
		end)
	end,
})

Extra:CreateButton({
	Name = "Jetzt Equip Best",
	Description = "Ruft Plot_EquipBest einmal auf",
	Callback = function()
		task.spawn(function()
			equipBestNow(false)
		end)
	end,
})

Extra:CreateSection("Claims")

local claimEvery = 60

local function claimNow(silent)
	local okFree, rFree = invoke("Shop_ClaimFree")
	local okOff, rOff = invoke("Offline_Claim")
	if okFree or okOff then
		if not silent then
			setStatus("Claim: " .. (okFree and "Free OK" or "Free nein") .. " | " .. (okOff and "Offline OK" or "Offline nein"))
		end
		return true
	end
	if not silent then
		setStatus("Claim: nichts offen (" .. reasonOf(rFree) .. " / " .. reasonOf(rOff) .. ")")
	end
	return false
end

Extra:CreateToggle({
	Name = "Auto-Claim (Free + Offline)",
	Description = "Holt regelmaessig Free-Catboy (Shop_ClaimFree) und Offline-Einnahmen (Offline_Claim)",
	Default = false,
	Flag = "AutoClaim",
	Callback = function(on, active)
		toggleFired.AutoClaim = true
		if not on then return end
		task.spawn(function()
			while isAlive() and active() do
				claimNow(true)
				local t = os.clock()
				while os.clock() - t < claimEvery do
					if not isAlive() or not active() then break end
					task.wait(0.5)
				end
			end
		end)
	end,
})

Extra:CreateButton({
	Name = "Jetzt claimen",
	Description = "Ruft Shop_ClaimFree und Offline_Claim einmal auf",
	Callback = function()
		task.spawn(function()
			claimNow(false)
		end)
	end,
})

-- =========================================================================
-- Treat Shop: Auto-Buy
-- =========================================================================
Extra:CreateSection("Treat Shop")

local FoodsConfig = nil
local DataController = nil
do
	local okF, fc = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("FoodsConfig"))
	end)
	if okF and type(fc) == "table" then
		FoodsConfig = fc
	end
	local okD, dc = pcall(function()
		return require(game:GetService("Players").LocalPlayer.PlayerScripts.Client.Controllers.DataController)
	end)
	if okD and type(dc) == "table" then
		DataController = dc
	end
end

local treatEvery = 5
local equipTreats = true

local function getMoney()
	if DataController then
		local ok, v = pcall(function()
			return DataController:Get("Money")
		end)
		if ok and type(v) == "number" then
			return v
		end
	end
	return 0
end

local function getOwnedFoods()
	local owned = {}
	if DataController then
		local ok, t = pcall(function()
			return DataController:Get("OwnedFoods")
		end)
		if ok and type(t) == "table" then
			for k, v in pairs(t) do
				if v == true then
					local n = tonumber(k)
					if n then
						owned[n] = true
					end
				end
			end
		end
	end
	return owned
end

local function getEquippedFood()
	if DataController then
		local ok, v = pcall(function()
			return DataController:Get("EquippedFood")
		end)
		if ok then
			return tonumber(v) or 0
		end
	end
	return 0
end

-- first unlocked treat that is not owned yet (price > 0)
local function nextTreat()
	if not FoodsConfig then
		return nil, 0, "Daten fehlen", {}
	end
	local owned = getOwnedFoods()
	local count = FoodsConfig.CountAll()
	for i = 1, count do
		local f = FoodsConfig.GetAny(i)
		if f and not owned[i] and not FoodsConfig.IsLocked(i) then
			local price = tonumber(f.Price) or 0
			if price > 0 then
				return i, price, tostring(f.Name or f.ModelName or ("Treat " .. i)), owned
			end
		end
	end
	return nil, 0, nil, owned
end

local function refreshTreat()
	if not FoodsConfig or not DataController then
		setText(hTreat, "Treat Shop: Daten nicht verfuegbar", "treat")
		return
	end
	local idx, price, name = nextTreat()
	local owned = getOwnedFoods()
	local ownedN = 0
	for _ in pairs(owned) do
		ownedN = ownedN + 1
	end
	if idx then
		local affordable = getMoney() >= price and " - kaufbar" or ""
		setText(hTreat, string.format("Naechstes Treat: %s (%s)%s | Besitz: %d | gekauft: %d", name, fmtNum(price), affordable, ownedN, stats.treats), "treat")
	else
		setText(hTreat, string.format("Alle Treats gekauft | Besitz: %d | gekauft: %d", ownedN, stats.treats), "treat")
	end
end

local function buyTreatsNow(silent)
	if not FoodsConfig or not DataController then
		if not silent then
			setStatus("Treat Shop: Daten nicht verfuegbar")
		end
		return 0
	end
	local bought = 0
	for _ = 1, 20 do
		if not isAlive() then break end
		local idx, price, name = nextTreat()
		if not idx then
			if not silent and bought == 0 then
				setStatus("Treat Shop: alles gekauft")
			end
			break
		end
		local money = getMoney()
		if price > money then
			if not silent and bought == 0 then
				setStatus("Treat Shop: " .. name .. " kostet " .. fmtNum(price) .. " (zu teuer)")
			end
			break
		end
		local ok, r = invoke("Shop_Buy", idx)
		if not ok then
			if not silent then
				setStatus("Treat-Kauf fehlgeschlagen: " .. name .. " (" .. reasonOf(r) .. ")")
			end
			break
		end
		bought = bought + 1
		stats.treats = stats.treats + 1
		setStatus("Treat gekauft: " .. name .. " (" .. fmtNum(price) .. ")")
		if equipTreats and idx >= getEquippedFood() then
			local okE = invoke("Shop_Equip", idx)
			if okE then
				setStatus("Treat gekauft + ausgeruestet: " .. name .. " (" .. fmtNum(price) .. ")")
			end
		end
		if not isAlive() then break end
		task.wait(0.3)
	end
	refreshTreat()
	refreshStats()
	return bought
end

hTreat = Extra:CreateLabel("Treat Shop: -")
refreshTreat()

Extra:CreateToggle({
	Name = "Auto-Buy Treats",
	Description = "Kauft automatisch das naechste freie Treat im Treat Shop, sobald es bezahlbar ist",
	Default = false,
	Flag = "AutoBuyTreats",
	Callback = function(on, active)
		toggleFired.AutoBuyTreats = true
		if not on then
			refreshTreat()
			return
		end
		task.spawn(function()
			while isAlive() and active() do
				buyTreatsNow(true)
				local t = os.clock()
				while os.clock() - t < treatEvery do
					if not isAlive() or not active() then break end
					task.wait(0.5)
				end
			end
		end)
	end,
})

Extra:CreateSlider({
	Name = "Treat-Kauf-Intervall",
	Min = 2, Max = 60, Default = 5, Step = 1,
	Suffix = " s", Flag = "TreatEvery",
	Callback = function(n)
		treatEvery = n
	end,
})

Extra:CreateToggle({
	Name = "Neues Treat ausruesten",
	Description = "Ruft nach dem Kauf Shop_Equip auf, wenn das Treat besser als das aktuelle ist",
	Default = false,
	Flag = "EquipTreats",
	Callback = function(on)
		equipTreats = on and true or false
	end,
})

Extra:CreateButton({
	Name = "Jetzt Treats kaufen",
	Description = "Kauft alle freien Treats, die gerade bezahlbar sind",
	Callback = function()
		task.spawn(function()
			local n = buyTreatsNow(false)
			if n > 0 then
				setStatus("Treats gekauft: " .. n)
			end
		end)
	end,
})

-- =========================================================================
-- Info
-- =========================================================================
Info:CreateSection("CatBoy Assist")
Info:CreateParagraph({
	Title = "Auto-Farm",
	Content = "Auto-Throw ruft die echten Throw-Remotes in der Reihenfolge des Spiels auf (Throw_Start -> Throw_Resolve mit Meter-Peak -> Throw_Complete) und haelt die Cooldowns des Spiels ein. Der Charakter bleibt stehen, es gibt keine Teleports.",
})
Info:CreateParagraph({
	Title = "Auto-Train",
	Content = "Nach der eingestellten Farm-Zeit pausiert Auto-Throw und startet ein Training (Training_Start). Die x2-Bonus-Buttons werden sofort per Training_TapBonus geklickt. Nach der Trainingsdauer wird Training_Stop gerufen und Auto-Throw macht weiter. Level-Ups erhoehen Throw Power.",
})
Info:CreateParagraph({
	Title = "Treat Shop",
	Content = "Auto-Buy Treats kauft der Reihe nach das naechste freie Treat (Shop_Buy) sowie es bezahlbar ist und ruft optional Shop_Equip fuer das bessere Treat auf. Verfuegbare Treats: FoodsConfig (58).",
})
Info:CreateParagraph({
	Title = "Hinweise",
	Content = "Auto-Sell verkauft ALLE Catboys im Rucksack (auch gute). Auto-Equip Best ruft Plot_EquipBest auf. Auto-Claim holt Free- und Offline-Belohnungen. Fenster ein-/ausblenden: Rechts-Shift.",
})

-- All toggles are created with Default=false (no Callback at creation, no
-- double-start / invalidated active() loops). Window:LoadConfig fires the
-- Callback once for every saved value that differs from false; then the
-- built-in defaults are applied only on a fresh install (no saved config).
local loaded = Window:LoadConfig()
local BUILTIN_DEFAULTS = { AutoThrow = true, AutoX2 = true, EquipTreats = true }
if not loaded then
	for flag, v in pairs(BUILTIN_DEFAULTS) do
		local h = SN.Flags and SN.Flags[flag]
		if h and type(h.Set) == "function" then
			pcall(function()
				h:Set(v)
			end)
		end
	end
end
-- sync value-only toggles (saved false fires no Callback)
local hX2 = SN.Flags and SN.Flags["AutoX2"]
if hX2 and type(hX2.Get) == "function" then
	local ok, v = pcall(function()
		return hX2:Get()
	end)
	if ok then
		autoX2 = v == true
	end
end
local hEqTreat = SN.Flags and SN.Flags["EquipTreats"]
if hEqTreat and type(hEqTreat.Get) == "function" then
	local ok, v = pcall(function()
		return hEqTreat:Get()
	end)
	if ok then
		equipTreats = v == true
	end
end
refreshStats()
refreshTrain()
refreshTreat()
setStatus("bereit")

-- powered by scriptnow.net
