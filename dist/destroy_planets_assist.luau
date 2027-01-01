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

-- Destroy Planets Assist for "Destroy Planets for Powers!" (PlaceId 77455314188256)
-- Auto-Train (Power), Auto-Destroy (Punch), Auto-Upgrade (Shards), Auto-Bag, Quests, Ship Travel, Rebirth
-- EN default + DE language toggle. Built for ScriptNow UI (AutoSave + LoadConfig).
--
-- Live-verified protocol:
--   Remotes folder: ReplicatedStorage.Remotes
--   Punch          RemoteEvent  FireServer(planetId: string, hitPos: Vector3)
--                  -> server answers PunchResult(RemoteEvent) with { CoreGone, Blocks, Coins, Hit }
--                  Live: 10 punches on Mercury ("Mercury", top surface hitPos) -> Health 16000 -> 0,
--                  CoreGone=true, Stat_Obliterated 1 -> 2, Lumber 31919 -> 93671; planet folder resets after.
--   TrainStart     RemoteEvent  FireServer(bagModel) / FireServer(trainingFolder) accepted; standing
--                  at bag (HRP at bagPivot + Vector3(7,3,0)) starts TrainHud and Stat_Reps/Stat_Power grow.
--   TrainStop      RemoteEvent  FireServer()
--   UpgradeAction  RemoteFunction InvokeServer("Buy", node.Id) -> { Ok = true|false }
--                  Live: "W_Fist" cost 3 -> Shards 5 -> 2, Upgrades = ["Core","W_Fist"] (Shards currency).
--                  Nodes from ReplicatedStorage.Shared.UpgradeConfig: { Id, Cost, After, Branch, Stat, Value ... }
--   QuestAction    RemoteFunction InvokeServer("All") -> { Ok = true, Rewards = ... } (live verified).
--   EquipBag       RemoteFunction InvokeServer(bagIndex)     (1-based)
--   BuyBar         RemoteFunction InvokeServer(nextBagIndex) (1-based)
--   ShipTravel     RemoteFunction InvokeServer(planetId) -> { Ok = true, Planet = "Mercury", ... }
--   RebirthAction  RemoteFunction InvokeServer("Rebirth")
--
-- Player attributes seen live: Shards, Scrap, Candy, PowerTotal, Stat_Power, Stat_Reps,
-- Stat_Obliterated, Stat_LumberEarned, Stat_Blocks, OwnedBags ("[1,2]"), BarTier, Upgrades
-- (string array: Core, W_Fist ...), QuestsWaiting, RewardsWaiting, ShipPlanet, ShipLevel.
-- Planes folder: Workspace.Planets.<PlanetFolder> with attrs PlanetId, Center, RadiusStuds,
-- Health, HealthMax, Loaded, Solid, SolidMax. Planet terrain is in Workspace.Terrain; top surface is
-- center.Y + RadiusStuds (verified Mercury radius 60, raycast hit y=322). After obliteration the
-- character is teleported back to the ship, so every punch pass repositions to the surface.

-- ---------------------------------------------------------------------------
-- Single-Run-Guard
-- ---------------------------------------------------------------------------
local genv = getgenv and getgenv() or _G
local KEY = "SN_DestroyPlanetsAssist"
local run = (genv[KEY] or 0) + 1
genv[KEY] = run
local stopAt = genv.SNStop or 0
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local function isAlive()
	return genv[KEY] == run and (genv.SNStop or 0) == stopAt
end

if genv[KEY .. "_conn"] then
	pcall(function() genv[KEY .. "_conn"]:Disconnect() end)
	genv[KEY .. "_conn"] = nil
end

-- ---------------------------------------------------------------------------
-- i18n: English default + German toggle
-- ---------------------------------------------------------------------------
local lang = "en"
local i18n = {
	en = {
		title = "Destroy Planets Assist",
		displayLanguage = "English",
		language = "Language",
		enabled = "enabled",
		off = "off",
		active = "active",
		ready = "ready. Right Shift opens/closes the window.",
		closed = "Window closed",
		statusPrefix = "Status: ",
		secDestroy = "Auto-Destroy",
		planet = "Target planet",
		planetDesc = "Planet punched by Auto-Destroy",
		autoDestroy = "Auto-Destroy",
		autoDestroyDesc = "Punch the selected planet until it is obliterated",
		punchDelay = "Punch delay",
		punchDelayDesc = "Seconds between punches",
		secTrain = "Auto-Train",
		autoTrain = "Auto-Train",
		autoTrainDesc = "Stand at the bag and train Power automatically",
		autoTrainStarted = "Auto-Train active",
		trainPaused = "Auto-Train paused (Auto-Destroy active)",
		training = "Training at the bag",
		secStatus = "Status",
		planetInfo = "Planet: ",
		lineSession = "Session: ",
		destroying = "Destroying ",
		waitingPlanet = "Waiting for a loaded planet",
		obliterated = "Obliterated ",
		noChar = "Character not ready",
		secUpgrades = "Auto-Upgrade",
		autoUpgrade = "Auto-Upgrade",
		autoUpgradeDesc = "Buy affordable upgrades with Shards (cheapest first)",
		reserve = "Shard reserve",
		reserveDesc = "Keep this many Shards unspent",
		shardsSuffix = " shards",
		upgradeLabel = "Next upgrade: ",
		needShards = "Next upgrade needs ",
		upgradeDone = "No more upgrades available",
		upgradeBought = "Bought upgrade ",
		upgradeFail = "Upgrade failed: ",
		secQuests = "Quests",
		autoQuests = "Auto-Claim Quests",
		autoQuestsDesc = "Claims waiting quests automatically",
		claimQuests = "Claim Quests Now",
		claimQuestsDesc = "Invokes QuestAction with All",
		questsClaimed = "Quests claimed",
		questsNone = "Nothing to claim right now",
		secBags = "Bags",
		autoBag = "Auto-Equip Best Bag",
		autoBagDesc = "Equip the highest bag you own",
		equipNow = "Equip Best Bag Now",
		buyBag = "Buy Next Bag",
		bagBought = "Bag bought: #",
		bagFail = "Bag purchase failed: ",
		equipFail = "Equip failed: ",
		bagEquipped = "Equipped bag #",
		secShip = "Ship",
		travelTarget = "Travel target",
		travelDesc = "Planet used for ShipTravel",
		travelBtn = "Travel with Ship",
		travelOk = "Traveled to ",
		travelFail = "Travel failed: ",
		rebirthBtn = "Rebirth",
		rebirthRes = "Rebirth result: ",
		rebirthOk = "done",
		rebirthBlocked = "not possible right now",
	},
	de = {
		title = "Destroy Planets Assist",
		displayLanguage = "Deutsch",
		language = "Sprache",
		enabled = "aktiv",
		off = "aus",
		active = "aktiv",
		ready = "bereit. Rechts-Shift öffnet/schließt das Fenster.",
		closed = "Fenster geschlossen",
		statusPrefix = "Status: ",
		secDestroy = "Auto-Zerstören",
		planet = "Ziel-Planet",
		planetDesc = "Planet, das Auto-Zerstören zerschlägt",
		autoDestroy = "Auto-Zerstören",
		autoDestroyDesc = "Zerschlägt das gewählte Planet bis zur Zerstörung",
		punchDelay = "Schlag-Verzögerung",
		punchDelayDesc = "Sekunden zwischen den Schlägen",
		secTrain = "Auto-Training",
		autoTrain = "Auto-Training",
		autoTrainDesc = "Am Sack stehen und Power automatisch trainieren",
		autoTrainStarted = "Auto-Training aktiv",
		trainPaused = "Auto-Training pausiert (Auto-Zerstören aktiv)",
		training = "Trainiere am Sack",
		secStatus = "Status",
		planetInfo = "Planet: ",
		lineSession = "Sitzung: ",
		destroying = "Zerstöre ",
		waitingPlanet = "Warte auf geladenes Planet",
		obliterated = "Zerstört ",
		noChar = "Charakter nicht bereit",
		secUpgrades = "Auto-Upgrade",
		autoUpgrade = "Auto-Upgrade",
		autoUpgradeDesc = "Kauft bezahlbare Upgrades mit Shards (günstigste zuerst)",
		reserve = "Shard-Reserve",
		reserveDesc = "So viele Shards unangetastet lassen",
		shardsSuffix = " Shards",
		upgradeLabel = "Nächstes Upgrade: ",
		needShards = "Nächstes Upgrade braucht ",
		upgradeDone = "Keine Upgrades mehr verfügbar",
		upgradeBought = "Upgrade gekauft: ",
		upgradeFail = "Upgrade fehlgeschlagen: ",
		secQuests = "Quests",
		autoQuests = "Quests automatisch abholen",
		autoQuestsDesc = "Holt wartende Quests automatisch ab",
		claimQuests = "Quests jetzt abholen",
		claimQuestsDesc = "Ruft QuestAction mit All auf",
		questsClaimed = "Quests abgeholt",
		questsNone = "Nichts abzuholen",
		secBags = "Säcke",
		autoBag = "Besten Sack automatisch ausrüsten",
		autoBagDesc = "Rüstet den höchsten eigenen Sack aus",
		equipNow = "Besten Sack jetzt ausrüsten",
		buyBag = "Nächsten Sack kaufen",
		bagBought = "Sack gekauft: #",
		bagFail = "Sack-Kauf fehlgeschlagen: ",
		equipFail = "Ausrüsten fehlgeschlagen: ",
		bagEquipped = "Sack ausgerüstet #",
		secShip = "Schiff",
		travelTarget = "Reiseziel",
		travelDesc = "Planet für ShipTravel",
		travelBtn = "Mit Schiff reisen",
		travelOk = "Gereist zu ",
		travelFail = "Reise fehlgeschlagen: ",
		rebirthBtn = "Rebirth",
		rebirthRes = "Rebirth-Ergebnis: ",
		rebirthOk = "erledigt",
		rebirthBlocked = "gerade nicht möglich",
	},
}

local function tr(key)
	local dict = i18n[lang] or i18n.en
	return dict[key] or i18n.en[key] or key
end

-- ---------------------------------------------------------------------------
-- Remotes
-- ---------------------------------------------------------------------------
local okRemotes, Remotes = pcall(function()
	return ReplicatedStorage:WaitForChild("Remotes", 10)
end)
if not okRemotes or not Remotes then
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Destroy Planets Assist",
			Text = "Remotes not found - join Destroy Planets for Powers! first.",
			Duration = 6,
		})
	end)
	return
end

local function fireRemote(name, ...)
	local r = Remotes:FindFirstChild(name)
	if not r then return false, "no remote " .. tostring(name) end
	local args = table.pack(...)
	local ok, err = pcall(function() r:FireServer(table.unpack(args, 1, args.n)) end)
	return ok, err
end

-- Returns: callOk, serverOk (Ok ~= false), detail
local function invokeRemote(name, ...)
	local r = Remotes:FindFirstChild(name)
	if not r then return false, false, "no remote " .. tostring(name) end
	local args = table.pack(...)
	local res = table.pack(pcall(function() return r:InvokeServer(table.unpack(args, 1, args.n)) end))
	if not res[1] then return false, false, res[2] end
	local v = res[2]
	if type(v) == "table" then
		local okv = v.Ok
		if okv == nil then okv = v.ok end
		return true, okv ~= false, v.Reason or v.reason or v.Error or v
	end
	return true, v, nil
end

local function detailText(value)
	if type(value) == "string" then return value end
	if type(value) == "table" then
		local t = value.Reason or value.reason or value.Error or value.error
		if type(t) == "string" then return t end
		return "rejected"
	end
	if value == nil then return "rejected" end
	return tostring(value)
end

-- ---------------------------------------------------------------------------
-- Session state + status label
-- ---------------------------------------------------------------------------
local statusLine, planetLine, sessionLine, statsLine, upgradeLine
local function setStatus(text)
	local msg = tostring(text)
	if statusLine then
		pcall(function() statusLine:SetText(tr("statusPrefix") .. msg) end)
	end
end

local destroyed = 0
local punchesFired = 0
local blocksMined = 0
local coinsEarned = 0
local lastTargetId = nil
local recentKillAt = -100

local planetChoice = "Auto"
local travelChoice = "Mercury"
local punchDelay = 0.22
local reserveShards = 0

local destroyOn = false
local trainOn = false
local upgradeOn = false
local autoBagOn = false
local autoQuestsOn = false
local lastEquippedBag = nil
local lastQuestAt = 0
local lastTrainStart = 0

local upgradeConfig = nil
local blockedUntil = {}
local failCounts = {}

-- ---------------------------------------------------------------------------
-- Planets: selection, surface raycast, Punch
-- ---------------------------------------------------------------------------
local KNOWN_PLANETS = { "Mercury", "Mars", "Sulfura", "Serpentia", "Eldergrove", "Terra", "Saturn" }

local function buildPlanetOptions()
	local seen, list = {}, {}
	local planets = workspace:FindFirstChild("Planets")
	if planets then
		for _, f in ipairs(planets:GetChildren()) do
			if f:GetAttribute("Loaded") then
				local id = f:GetAttribute("PlanetId") or f.Name
				if type(id) == "string" and id ~= "" and not seen[id] then
					seen[id] = true
					table.insert(list, id)
				end
			end
		end
	end
	for _, id in ipairs(KNOWN_PLANETS) do
		if not seen[id] then
			seen[id] = true
			table.insert(list, id)
		end
	end
	local targets = { "Auto" }
	for _, id in ipairs(list) do table.insert(targets, id) end
	return targets, list
end

local function resolvePlanet()
	local planets = workspace:FindFirstChild("Planets")
	if not planets then return nil end
	local choice = planetChoice or "Auto"
	local best, bestKey = nil, nil
	for _, f in ipairs(planets:GetChildren()) do
		local id = f:GetAttribute("PlanetId") or f.Name
		local hp = tonumber(f:GetAttribute("Health")) or 0
		local loaded = f:GetAttribute("Loaded") == true
		if loaded and hp > 0 then
			if choice ~= "Auto" then
				if id == choice then return f end
			else
				local maxHp = tonumber(f:GetAttribute("HealthMax")) or hp
				if not best or maxHp < bestKey then
					best, bestKey = f, maxHp
				end
			end
		end
	end
	return best
end

local function surfacePoint(folder)
	local center = folder:GetAttribute("Center")
	local radius = tonumber(folder:GetAttribute("RadiusStuds")) or 60
	if typeof(center) ~= "Vector3" then return nil end
	local terrain = workspace:FindFirstChild("Terrain")
	if terrain then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { terrain }
		local ok, res = pcall(function()
			return workspace:Raycast(
				center + Vector3.new(0, radius + 40, 0),
				Vector3.new(0, -(radius * 2 + 80), 0),
				params
			)
		end)
		if ok and res then
			return res.Position
		end
	end
	-- Geometric fallback: top of the spherical planet.
	return center + Vector3.new(0, radius - 0.5, 0)
end

local function destroyStep()
	local folder = resolvePlanet()
	if not folder then
		setStatus(tr("waitingPlanet"))
		task.wait(0.4)
		return
	end
	local id = folder:GetAttribute("PlanetId") or folder.Name
	lastTargetId = id
	local hitPos = surfacePoint(folder)
	if not hitPos then return end
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		setStatus(tr("noChar"))
		task.wait(0.3)
		return
	end
	local stand = hitPos + Vector3.new(0, 4, 0)
	if (hrp.Position - stand).Magnitude > 10 then
		pcall(function() hrp.CFrame = CFrame.new(stand) end)
		task.wait(0.12)
		if not isAlive() or not destroyOn then return end
	end
	local ok, err = fireRemote("Punch", id, hitPos)
	if ok then
		punchesFired = punchesFired + 1
		setStatus(tr("destroying") .. tostring(id))
	else
		setStatus(tostring(err))
	end
end

local function startDestroyLoop(active)
	task.spawn(function()
		while isAlive() and destroyOn and active() do
			local ok, err = pcall(destroyStep)
			if not ok then
				setStatus(tostring(err))
				task.wait(0.5)
			end
			if os.clock() - recentKillAt < 0.7 then
				task.wait(0.25)
			end
			task.wait(punchDelay)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Auto-Train: stand at the ship training bag and start reps
-- ---------------------------------------------------------------------------
local function findTrainingBag()
	local ships = workspace:FindFirstChild("Ships")
	local ship = ships and ships:FindFirstChild(tostring(lp.UserId))
	local stations = ship and ship:FindFirstChild("Stations")
	local training = stations and stations:FindFirstChild("Training")
	if not training then return nil, nil end
	for _, c in ipairs(training:GetChildren()) do
		if c:IsA("Model") or c:IsA("BasePart") then return c, training end
	end
	return training, training
end

local function trainStep()
	if destroyOn then
		setStatus(tr("trainPaused"))
		return
	end
	local bag = findTrainingBag()
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not bag or not hrp then
		setStatus(tr("noChar"))
		return
	end
	local okP, bagPos = pcall(function() return bag:GetPivot().Position end)
	if not okP or typeof(bagPos) ~= "Vector3" then return end
	local stand = bagPos + Vector3.new(7, 3, 0)
	if (hrp.Position - stand).Magnitude > 6 then
		pcall(function() hrp.CFrame = CFrame.new(stand) end)
		task.wait(0.2)
	end
	if os.clock() - lastTrainStart > 2.5 then
		lastTrainStart = os.clock()
		fireRemote("TrainStart", bag)
	end
	setStatus(tr("training"))
end

local function startTrainLoop(active)
	task.spawn(function()
		while isAlive() and trainOn and active() do
			local ok, err = pcall(trainStep)
			if not ok then setStatus(tostring(err)) end
			task.wait(1.0)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Auto-Upgrade (Shards, cheapest-first, node prerequisites via After)
-- ---------------------------------------------------------------------------
local function getUpgradeConfig()
	if upgradeConfig then return upgradeConfig end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if not shared then return nil end
	local mod = shared:FindFirstChild("UpgradeConfig")
	if not mod then return nil end
	local ok, cfg = pcall(require, mod)
	if ok and type(cfg) == "table" and type(cfg.Nodes) == "table" then
		upgradeConfig = cfg
		return cfg
	end
	return nil
end

local function parseOwnedUpgrades()
	local owned = { Core = true }
	local raw = lp:GetAttribute("Upgrades")
	if type(raw) == "table" then
		for _, id in ipairs(raw) do
			if type(id) == "string" then owned[id] = true end
		end
	elseif type(raw) == "string" then
		for id in string.gmatch(raw, "[%w_]+") do owned[id] = true end
	end
	return owned
end

-- ignoreBudget=true -> preview of the next needed node (even if not affordable yet).
local function findUpgrade(ignoreBudget)
	local cfg = getUpgradeConfig()
	if not cfg then return nil, nil end
	local owned = parseOwnedUpgrades()
	local shards = tonumber(lp:GetAttribute("Shards")) or 0
	local budget = shards - (tonumber(reserveShards) or 0)
	local now = os.clock()
	local best, bestCost = nil, nil
	for _, node in ipairs(cfg.Nodes) do
		local id = node.Id
		if type(id) == "string" and id ~= "Core" and not owned[id] then
			local after = node.After
			if after == nil or owned[after] then
				local cost = tonumber(node.Cost) or math.huge
				local available = ignoreBudget or ((blockedUntil[id] or 0) <= now and cost <= budget)
				if available and (not bestCost or cost < bestCost) then
					best, bestCost = node, cost
				end
			end
		end
	end
	return best, bestCost
end

local function upgradeStep()
	local best, cost = findUpgrade(false)
	if not best then return false end
	local okCall, okRes, reason = invokeRemote("UpgradeAction", "Buy", best.Id)
	if okCall and okRes == true then
		failCounts[best.Id] = nil
		blockedUntil[best.Id] = nil
		setStatus(tr("upgradeBought") .. tostring(best.Id) .. " (-" .. tostring(cost) .. ")")
		return true
	end
	local n = (failCounts[best.Id] or 0) + 1
	failCounts[best.Id] = n
	blockedUntil[best.Id] = os.clock() + math.min(180, 8 * (2 ^ (n - 1)))
	setStatus(tr("upgradeFail") .. tostring(best.Id) .. " (" .. detailText(reason) .. ")")
	return false
end

local function startUpgradeLoop(active)
	task.spawn(function()
		while isAlive() and upgradeOn and active() do
			local ok, err = pcall(upgradeStep)
			if not ok then setStatus(tostring(err)) end
			task.wait(0.9)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Quests, Bags, Ship buttons
-- ---------------------------------------------------------------------------
local function claimQuests()
	local okCall, okRes = invokeRemote("QuestAction", "All")
	if okCall and okRes == true then
		setStatus(tr("questsClaimed"))
		return true
	end
	setStatus(tr("questsNone"))
	return false
end

local function parseOwnedBags()
	local raw = lp:GetAttribute("OwnedBags")
	local out = {}
	if type(raw) == "table" then
		for _, v in ipairs(raw) do
			local n = tonumber(v)
			if n then table.insert(out, n) end
		end
	elseif type(raw) == "string" then
		for d in string.gmatch(raw, "%d+") do table.insert(out, tonumber(d)) end
	end
	if #out == 0 then table.insert(out, 1) end
	table.sort(out)
	return out
end

local function bestBag()
	local bags = parseOwnedBags()
	return bags[#bags] or 1
end

local function equipBestBag(force)
	local bag = bestBag()
	if not force and lastEquippedBag == bag then return end
	local okCall, okRes, reason = invokeRemote("EquipBag", bag)
	if okCall and okRes ~= false then
		lastEquippedBag = bag
		setStatus(tr("bagEquipped") .. tostring(bag))
	else
		setStatus(tr("equipFail") .. detailText(reason))
	end
end

local function buyNextBag()
	local nextBag = bestBag() + 1
	local okCall, okRes, reason = invokeRemote("BuyBar", nextBag)
	if okCall and okRes == true then
		lastEquippedBag = nil
		setStatus(tr("bagBought") .. tostring(nextBag))
	else
		setStatus(tr("bagFail") .. detailText(reason))
	end
end

local function doShipTravel(planet)
	local okCall, okRes, res = invokeRemote("ShipTravel", planet)
	if okCall and okRes ~= false then
		setStatus(tr("travelOk") .. tostring(planet))
	else
		setStatus(tr("travelFail") .. detailText(res))
	end
end

local function doRebirth()
	local okCall, okRes, res = invokeRemote("RebirthAction", "Rebirth")
	if okCall then
		setStatus(tr("rebirthRes") .. (okRes and tr("rebirthOk") or (tr("rebirthBlocked") .. " (" .. detailText(res) .. ")")))
	else
		setStatus(tr("rebirthRes") .. detailText(res))
	end
end

-- ---------------------------------------------------------------------------
-- UI: ScriptNow Window
-- ---------------------------------------------------------------------------
local SN = loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()

local planetOptions, loadedPlanets = buildPlanetOptions()
local travelOptions = {}
for _, id in ipairs(loadedPlanets) do table.insert(travelOptions, id) end
if #travelOptions == 0 then table.insert(travelOptions, "Mercury") end
if planetChoice ~= "Auto" and not table.find(planetOptions, planetChoice) then planetChoice = "Auto" end
if not table.find(travelOptions, travelChoice) then travelChoice = travelOptions[1] end

local Window = SN:CreateWindow({
	Title = "Destroy Planets Assist",
	Subtitle = "Destroy Planets for Powers! | " .. tr("language") .. ": " .. tr("displayLanguage"),
	ToggleKey = Enum.KeyCode.RightShift,
	Size = UDim2.fromOffset(560, 680),
	Accent = Color3.fromRGB(255, 96, 64),
	ConfigFolder = "DestroyPlanetsAssist",
	AutoSave = true,
	OnClose = function()
		setStatus(tr("closed"))
	end,
})

local CombatTab = Window:CreateTab({ Name = "Combat", Icon = "swords" })
local UpgradesTab = Window:CreateTab({ Name = "Upgrades", Icon = "trending-up" })
local ShipTab = Window:CreateTab({ Name = "Ship", Icon = "rocket" })
local LangTab = Window:CreateTab({ Name = "Language", Icon = "globe" })

local refs = {}
local refreshLanguageUI

-- Combat tab
CombatTab:CreateSection(tr("secDestroy"))
refs.planet = CombatTab:CreateDropdown({
	Name = tr("planet"),
	Description = tr("planetDesc"),
	Options = planetOptions,
	Default = planetChoice,
	Flag = "Planet",
	Callback = function(v)
		planetChoice = tostring(v)
	end,
})
refs.punchDelay = CombatTab:CreateSlider({
	Name = tr("punchDelay"),
	Description = tr("punchDelayDesc"),
	Min = 0.1,
	Max = 1.0,
	Step = 0.01,
	Default = 0.22,
	Suffix = "s",
	Flag = "PunchDelay",
	Callback = function(v)
		punchDelay = tonumber(v) or 0.22
	end,
})
refs.autoDestroy = CombatTab:CreateToggle({
	Name = tr("autoDestroy"),
	Description = tr("autoDestroyDesc"),
	Default = false,
	Flag = "AutoDestroy",
	Callback = function(on, active)
		destroyOn = on
		if on then
			if trainOn then pcall(function() fireRemote("TrainStop") end) end
			setStatus(tr("autoDestroy") .. ": " .. tr("active"))
			startDestroyLoop(active)
		else
			setStatus(tr("autoDestroy") .. ": " .. tr("off"))
		end
	end,
})
CombatTab:CreateSection(tr("secTrain"))
refs.autoTrain = CombatTab:CreateToggle({
	Name = tr("autoTrain"),
	Description = tr("autoTrainDesc"),
	Default = false,
	Flag = "AutoTrain",
	Callback = function(on, active)
		trainOn = on
		if on then
			lastTrainStart = -10
			setStatus(tr("autoTrainStarted"))
			startTrainLoop(active)
		else
			pcall(function() fireRemote("TrainStop") end)
			setStatus(tr("autoTrain") .. ": " .. tr("off"))
		end
	end,
})
CombatTab:CreateSection(tr("secStatus"))
statusLine = CombatTab:CreateLabel(tr("statusPrefix") .. tr("ready"))
planetLine = CombatTab:CreateLabel(tr("planetInfo") .. "-")
sessionLine = CombatTab:CreateLabel(tr("lineSession") .. "-")
statsLine = CombatTab:CreateLabel("Shards=0 | Scrap=0 | Candy=0 | Power=0")

-- Upgrades tab
UpgradesTab:CreateSection(tr("secUpgrades"))
refs.autoUpgrade = UpgradesTab:CreateToggle({
	Name = tr("autoUpgrade"),
	Description = tr("autoUpgradeDesc"),
	Default = false,
	Flag = "AutoUpgrade",
	Callback = function(on, active)
		upgradeOn = on
		if on then
			setStatus(tr("autoUpgrade") .. ": " .. tr("active"))
			startUpgradeLoop(active)
		else
			setStatus(tr("autoUpgrade") .. ": " .. tr("off"))
		end
	end,
})
refs.reserve = UpgradesTab:CreateSlider({
	Name = tr("reserve"),
	Description = tr("reserveDesc"),
	Min = 0,
	Max = 50,
	Step = 1,
	Default = 0,
	Suffix = tr("shardsSuffix"),
	Flag = "ReserveShards",
	Callback = function(v)
		reserveShards = tonumber(v) or 0
	end,
})
upgradeLine = UpgradesTab:CreateLabel(tr("upgradeLabel") .. "-")
UpgradesTab:CreateSection(tr("secQuests"))
refs.autoQuests = UpgradesTab:CreateToggle({
	Name = tr("autoQuests"),
	Description = tr("autoQuestsDesc"),
	Default = false,
	Flag = "AutoQuests",
	Callback = function(on, active)
		autoQuestsOn = on
		if on then
			lastQuestAt = 0
			setStatus(tr("autoQuests") .. ": " .. tr("active"))
		else
			setStatus(tr("autoQuests") .. ": " .. tr("off"))
		end
	end,
})
refs.claimBtn = UpgradesTab:CreateButton({
	Name = tr("claimQuests"),
	Description = tr("claimQuestsDesc"),
	Callback = function()
		task.spawn(function()
			local ok, err = pcall(claimQuests)
			if not ok then setStatus(tostring(err)) end
		end)
	end,
})

-- Ship tab
ShipTab:CreateSection(tr("secBags"))
refs.autoBag = ShipTab:CreateToggle({
	Name = tr("autoBag"),
	Description = tr("autoBagDesc"),
	Default = false,
	Flag = "AutoBag",
	Callback = function(on, active)
		autoBagOn = on
		if on then
			lastEquippedBag = nil
			setStatus(tr("autoBag") .. ": " .. tr("active"))
		else
			setStatus(tr("autoBag") .. ": " .. tr("off"))
		end
	end,
})
refs.equipBtn = ShipTab:CreateButton({
	Name = tr("equipNow"),
	Description = "EquipBag",
	Callback = function()
		task.spawn(function()
			local ok, err = pcall(function() equipBestBag(true) end)
			if not ok then setStatus(tostring(err)) end
		end)
	end,
})
refs.buyBagBtn = ShipTab:CreateButton({
	Name = tr("buyBag"),
	Description = "BuyBar",
	Callback = function()
		task.spawn(function()
			local ok, err = pcall(buyNextBag)
			if not ok then setStatus(tostring(err)) end
		end)
	end,
})
ShipTab:CreateSection(tr("secShip"))
refs.travel = ShipTab:CreateDropdown({
	Name = tr("travelTarget"),
	Description = tr("travelDesc"),
	Options = travelOptions,
	Default = travelChoice,
	Flag = "TravelPlanet",
	Callback = function(v)
		travelChoice = tostring(v)
	end,
})
refs.travelBtn = ShipTab:CreateButton({
	Name = tr("travelBtn"),
	Description = "ShipTravel",
	Callback = function()
		task.spawn(function()
			local ok, err = pcall(function() doShipTravel(travelChoice) end)
			if not ok then setStatus(tostring(err)) end
		end)
	end,
})
refs.rebirthBtn = ShipTab:CreateButton({
	Name = tr("rebirthBtn"),
	Description = "RebirthAction",
	Callback = function()
		task.spawn(function()
			local ok, err = pcall(doRebirth)
			if not ok then setStatus(tostring(err)) end
		end)
	end,
})

-- Language tab
LangTab:CreateSection(tr("language"))
refs.lang = LangTab:CreateDropdown({
	Name = "Language / Sprache",
	Description = tr("language") .. ": " .. tr("displayLanguage"),
	Options = { "English", "Deutsch" },
	Default = "English",
	Flag = "Language",
	Callback = function(value)
		lang = (value == "Deutsch") and "de" or "en"
		refreshLanguageUI()
	end,
})

refreshLanguageUI = function()
	pcall(function() Window:SetTitle(tr("title") .. " | " .. tr("displayLanguage")) end)
	local function upd(handle, textKey, descKey)
		if not handle then return end
		pcall(function() handle:SetText(tr(textKey)) end)
		if descKey then
			pcall(function() handle:SetDescription(tr(descKey)) end)
		end
	end
	upd(refs.autoDestroy, "autoDestroy", "autoDestroyDesc")
	upd(refs.autoTrain, "autoTrain", "autoTrainDesc")
	upd(refs.autoUpgrade, "autoUpgrade", "autoUpgradeDesc")
	upd(refs.autoQuests, "autoQuests", "autoQuestsDesc")
	upd(refs.autoBag, "autoBag", "autoBagDesc")
	upd(refs.planet, "planet", "planetDesc")
	upd(refs.punchDelay, "punchDelay", "punchDelayDesc")
	upd(refs.reserve, "reserve", "reserveDesc")
	upd(refs.travel, "travelTarget", "travelDesc")
	upd(refs.claimBtn, "claimQuests", "claimQuestsDesc")
	upd(refs.equipBtn, "equipNow", nil)
	upd(refs.buyBagBtn, "buyBag", nil)
	upd(refs.travelBtn, "travelBtn", nil)
	upd(refs.rebirthBtn, "rebirthBtn", nil)
	if refs.lang then
		pcall(function()
			refs.lang:SetDescription(tr("language") .. ": " .. tr("displayLanguage"))
		end)
	end
	setStatus(tr("ready"))
end

-- ---------------------------------------------------------------------------
-- PunchResult listener: session counters + status
-- ---------------------------------------------------------------------------
local punchConn = Remotes.PunchResult.OnClientEvent:Connect(function(result)
	if not isAlive() then return end
	if type(result) ~= "table" then return end
	local coins = tonumber(result.Coins) or 0
	local blocks = tonumber(result.Blocks) or 0
	if coins > 0 then coinsEarned = coinsEarned + coins end
	blocksMined = blocksMined + blocks
	if result.CoreGone then
		destroyed = destroyed + 1
		recentKillAt = os.clock()
		setStatus(tr("obliterated") .. tostring(lastTargetId or "planet"))
	end
end)
genv[KEY .. "_conn"] = punchConn

-- ---------------------------------------------------------------------------
-- Live status loop (stats, planet info, auto-bag, auto-quests, dropdown refresh)
-- ---------------------------------------------------------------------------
local lastOptionsRefresh = 0

local function refreshPlanetDropdown()
	local opts, loaded = buildPlanetOptions()
	if table.concat(opts, ",") ~= table.concat(planetOptions, ",") then
		planetOptions = opts
		pcall(function() refs.planet:Refresh(opts, true) end)
	end
	local travelOpts = {}
	for i = 2, #opts do table.insert(travelOpts, opts[i]) end
	if #travelOpts == 0 then travelOpts = { "Mercury" } end
	if table.concat(travelOpts, ",") ~= table.concat(travelOptions, ",") then
		travelOptions = travelOpts
		pcall(function() refs.travel:Refresh(travelOpts, true) end)
	end
	return loaded
end

task.spawn(function()
	while isAlive() do
		task.wait(1.5)
		if not isAlive() then break end
		pcall(function()
			local shards = tonumber(lp:GetAttribute("Shards")) or 0
			local scrap = tonumber(lp:GetAttribute("Scrap")) or 0
			local candy = tonumber(lp:GetAttribute("Candy")) or 0
			local power = tonumber(lp:GetAttribute("PowerTotal") or lp:GetAttribute("Stat_Power")) or 0
			if statsLine then
				statsLine:SetText("Shards=" .. shards .. " | Scrap=" .. scrap .. " | Candy=" .. candy .. " | Power=" .. power)
			end
			if planetLine then
				local target = resolvePlanet()
				if target then
					local id = target:GetAttribute("PlanetId") or target.Name
					local hp = tonumber(target:GetAttribute("Health")) or 0
					local maxHp = tonumber(target:GetAttribute("HealthMax")) or 0
					planetLine:SetText(tr("planetInfo") .. tostring(id) .. " " .. string.format("%.0f", hp) .. " / " .. string.format("%.0f", maxHp))
				else
					planetLine:SetText(tr("planetInfo") .. tr("waitingPlanet"))
				end
			end
			if sessionLine then
				sessionLine:SetText(tr("lineSession") .. "Obliterated=" .. destroyed .. " | Punches=" .. punchesFired .. " | Blocks=" .. blocksMined .. " | Coins=" .. coinsEarned)
			end
			if upgradeLine then
				local best, cost = findUpgrade(false)
				if best then
					upgradeLine:SetText(tr("upgradeLabel") .. tostring(best.Id) .. " (" .. tostring(cost) .. " Shards)")
				else
					local cfg = getUpgradeConfig()
					if not cfg then
						upgradeLine:SetText(tr("upgradeLabel") .. "-")
					else
						local nextBest = findUpgrade(true)
						if nextBest then
							local ncost = tonumber(nextBest.Cost) or 0
							upgradeLine:SetText(tr("needShards") .. tostring(ncost) .. " Shards (" .. tostring(nextBest.Id) .. ")")
						else
							upgradeLine:SetText(tr("upgradeDone"))
						end
					end
				end
			end
			if autoBagOn then
				equipBestBag(false)
			end
			if autoQuestsOn and os.clock() - lastQuestAt > 4 then
				local qw = tonumber(lp:GetAttribute("QuestsWaiting")) or 0
				local rw = tonumber(lp:GetAttribute("RewardsWaiting")) or 0
				if qw > 0 or rw > 0 then
					lastQuestAt = os.clock()
					claimQuests()
				end
			end
			if os.clock() - lastOptionsRefresh > 10 then
				lastOptionsRefresh = os.clock()
				refreshPlanetDropdown()
			end
		end)
	end
end)

pcall(function()
	SN:Notify({ Title = "Destroy Planets Assist", Content = tr("ready"), Duration = 4 })
end)

if not isAlive() then return end

-- Must be the last statement: callbacks may restore saved toggles immediately.
Window:LoadConfig()
