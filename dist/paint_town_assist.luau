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

-- Paint Town Assist for Gearlock Games (PlaceId 77724489771924 / Theme Park 124818366084761)
-- Auto-Paint + Auto-Buy with EN default + DE language toggle
-- Remotes used: ReplicatedStorage.PaintTown.Remotes.Paint (FireServer) and .Buy (InvokeServer)
-- Buy nodes live-verified: Tips L1 = 15, Roller = 80; node keys are "Tips", "Brush", "Roller", ...
-- Catalog fallback costs per level (upgrades table below); Node IDs "Tank1".."Tips12" were wrong.
-- Player attrs: Coins, Tank, TankMax, Tool ("Brush"), Picked, PaintedM2, ItemsPainted, AreaName, AreaPercent, Progress, AreasDone, Nodes (JSON), Loaded, PaintSynced
-- Object: Model with PaintId attribute; malbare BaseParts have PF ~= nil; Faces attr ("Top"/"Front,Left,Right,Top"/nil); TrueColor, Pid, Grown
-- Done=true auf Model; Canvas.objectOf(part) = nearest ancestor Model with PaintId

-- ---------------------------------------------------------------------------
-- Single-Run-Guard
-- ---------------------------------------------------------------------------
local genv = getgenv and getgenv() or _G
local KEY = "SN_PaintTownAssist"
local run = (genv[KEY] or 0) + 1
genv[KEY] = run
local stopAt = genv.SNStop or 0
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local statusLine, coordsLine, statsLine
local function setStatus(text)
	if statusLine then
		pcall(function() statusLine:SetText(tostring(text)) end)
	end
end
local function isAlive()
	return genv[KEY] == run and (genv.SNStop or 0) == stopAt
end

-- ---------------------------------------------------------------------------
-- i18n: English default + German toggle
-- ---------------------------------------------------------------------------
local i18n = {
	en = {
		autoPaint = "Auto-Paint",
		autoPaintDesc = "Paint unpainted objects automatically",
		autoBuy = "Auto-Buy",
		autoBuyDesc = "Buy affordable upgrades automatically",
		toggleOn = "On",
		toggleOff = "Off",
		statusAutoPaint = "Auto-Paint: ",
		buying = "Buying: ",
		done = "Done: ",
		waiting = "Waiting for a new area",
		searching = "Looking for an object...",
		found = "Found: ",
		started = "started",
		stopped = "stopped",
		off = "off",
		active = "mode active",
		bought = " purchased",
		failed = " failed: ",
		cannotAfford = " cannot afford (Coins ",
		closed = "Window closed",
		teleportFailed = "character teleport failed",
		ready = "ready. Right Shift opens/closes the window.",
		language = "Language",
		english = "English",
		german = "Deutsch",
		displayLanguage = "English",
		configFolder = "PaintTownAssist",
	},
	de = {
		autoPaint = "Auto-Malen",
		autoPaintDesc = "Unbemalte Objekte automatisch malen",
		autoBuy = "Auto-Kaufen",
		autoBuyDesc = "Bezahlbare Upgrades automatisch kaufen",
		toggleOn = "An",
		toggleOff = "Aus",
		statusAutoPaint = "Auto-Malen: ",
		buying = "Kaufen: ",
		done = "Fertig: ",
		waiting = "Warten auf eine neue Area",
		searching = "Suche Objekt...",
		found = "Gefunden: ",
		started = "gestartet",
		stopped = "gestoppt",
		off = "aus",
		active = "Modus aktiv",
		bought = " gekauft",
		failed = " fehlgeschlagen: ",
		cannotAfford = " nicht bezahlbar (Coins ",
		closed = "Fenster geschlossen",
		teleportFailed = "Charakter-Teleport fehlgeschlagen",
		ready = "bereit. Rechts-Shift öffnet/schließt das Fenster.",
		language = "Sprache",
		english = "English",
		german = "Deutsch",
		displayLanguage = "Deutsch",
		configFolder = "PaintTownAssist",
	},
}
local lang = "en" -- start English

-- ---------------------------------------------------------------------------
-- Helper: safe FireServer / InvokeServer
-- ---------------------------------------------------------------------------
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("PaintTown"):WaitForChild("Remotes")
local RemotePaint = Remotes:WaitForChild("Paint")
local RemoteBuy = Remotes:WaitForChild("Buy")

local function safeFirePaint(flatPoints, rightVec)
	-- Live verified: Paint:FireServer({pos, normal, pos, normal, ...}, rightVec)
	local ok, err = pcall(function()
		RemotePaint:FireServer(flatPoints, rightVec)
	end)
	return ok, err
end

local function invokeBuy(nodeId)
	-- Live verified call shape: Buy:InvokeServer(nodeId) -> (ok, errMsg)
	-- Returns: callOk, serverOk, serverErr
	return pcall(function()
		return RemoteBuy:InvokeServer(nodeId)
	end)
end

-- ---------------------------------------------------------------------------
-- Helper: nearest unpainted model + part + compute grid points
-- ---------------------------------------------------------------------------
local function findNextPaintable(lp, town)
	-- prefer same area as player, nearest to player
	local playerPos = lp.Character and lp.Character.PrimaryPart and lp.Character.PrimaryPart.Position or Vector3.new(0, 0, 0)
	local playerArea = lp:GetAttribute("AreaName") or ""
	local bestModel, bestPart, bestDist = nil, nil, 1e9

	local function scan(onlyPlayerArea)
		for _, area in ipairs(town:GetChildren()) do
			if not onlyPlayerArea or area.Name == playerArea then
				for _, model in ipairs(area:GetDescendants()) do
					if model:IsA("Model") and model:GetAttribute("PaintId") ~= nil and model:GetAttribute("Done") ~= true then
						for _, part in ipairs(model:GetDescendants()) do
							if part:IsA("BasePart") and part:GetAttribute("PF") ~= nil then
								local dist = (part.Position - playerPos).Magnitude
								if dist < bestDist then
									bestDist = dist
									bestModel = model
									bestPart = part
								end
							end
						end
					end
				end
			end
		end
	end

	-- Finish the current area first; fall back to the whole town.
	if playerArea ~= "" then scan(true) end
	if not bestModel then scan(false) end
	if not bestModel then return nil, nil, nil, nil end

	-- Flat array alternating Vector3 position and Vector3 normal (live verified).
	local size = bestPart.Size
	local pos = bestPart.Position
	local wanted = {}
	local function addFace(label, normal)
		if not wanted[label] then
			wanted[label] = true
			table.insert(wanted, { label = label, normal = normal })
		end
	end

	local rawFaces = bestPart:GetAttribute("Faces")
	if rawFaces == nil or rawFaces == "" then
		addFace("Top", Vector3.new(0, 1, 0))
	elseif type(rawFaces) == "table" then
		for _, label in ipairs(rawFaces) do addFace(label, nil) end
	else
		for label in string.gmatch(tostring(rawFaces), "[^,]+") do
			addFace(string.match(label, "^%s*(.-)%s*$"), nil)
		end
	end

	local normals = {
		Top = Vector3.new(0, 1, 0), Bottom = Vector3.new(0, -1, 0),
		Front = Vector3.new(0, 0, -1), Back = Vector3.new(0, 0, 1),
		Left = Vector3.new(-1, 0, 0), Right = Vector3.new(1, 0, 0),
	}
	local surfaces = {}
	for _, face in ipairs(wanted) do
		local normal = face.normal or normals[face.label]
		if normal then
			for _, entry in ipairs(surfaces) do
				if entry.label == face.label then normal = nil; break end
			end
		end
		if normal then table.insert(surfaces, { label = face.label, normal = normal }) end
	end

	-- A normal is part of the remote protocol; unknown face labels are not sent.
	-- If Faces holds no known label (for example a numeric bitmask), use the top face.
	if #surfaces == 0 then
		surfaces[1] = { label = "Top", normal = Vector3.new(0, 1, 0) }
	end

	-- Offsets as fraction of the half extent; 4 samples per face, at most 12 pairs.
	local slots = { { 0, 0 }, { -0.5, 0 }, { 0.5, 0 }, { 0, -0.5 } }
	local points = {}
	local totalPairs = math.min(12, #surfaces * 4)
	for pairIndex = 0, totalPairs - 1 do
		local surface = surfaces[pairIndex % #surfaces + 1]
		local n = surface.normal
		local slot = slots[math.floor(pairIndex / #surfaces) + 1]
		local px, py, pz = pos.X, pos.Y, pos.Z
		if n.Y ~= 0 then
			px = px + size.X * 0.5 * slot[1]
			pz = pz + size.Z * 0.5 * slot[2]
			py = py + n.Y * size.Y * 0.5
		elseif n.X ~= 0 then
			px = px + n.X * size.X * 0.5
			py = py + size.Y * 0.5 * (slot[2] ~= 0 and slot[2] or slot[1])
			pz = pz + size.Z * 0.5 * slot[2]
		else
			pz = pz + n.Z * size.Z * 0.5
			px = px + size.X * 0.5 * slot[1]
			py = py + size.Y * 0.5 * (slot[1] ~= 0 and slot[1] or slot[2])
		end
		table.insert(points, Vector3.new(px, py, pz))
		table.insert(points, n)
	end

	return bestModel, bestPart, points, bestDist
end

-- ---------------------------------------------------------------------------
-- Main Auto-Paint Loop
-- ---------------------------------------------------------------------------
local function runAutoPaint()
	if not isAlive() then return end

	local town = workspace:FindFirstChild("Town")
	if not town then
		setStatus(i18n[lang].statusAutoPaint .. i18n[lang].waiting)
		return
	end

	setStatus(i18n[lang].statusAutoPaint .. i18n[lang].searching)
	local model, part, points, dist = findNextPaintable(lp, town)
	if not model then
		setStatus(i18n[lang].statusAutoPaint .. i18n[lang].waiting)
		return
	end

	setStatus(i18n[lang].statusAutoPaint .. i18n[lang].found .. model.Name .. " (" .. string.format("%.1f", dist) .. " studs)")
	-- Live verified proximity position (~6.5 studs beside the target).
	if lp.Character then
		local targetCf = CFrame.new(part.Position + Vector3.new(0, 2.2, 6.5))
		local okPivot = pcall(function() lp.Character:PivotTo(targetCf) end)
		if not okPivot then
			setStatus(i18n[lang].statusAutoPaint .. i18n[lang].teleportFailed)
			return
		end
	end
	task.wait(0.15)

	local ok, err = safeFirePaint(points, Vector3.new(1, 0, 0))
	if not ok then
		setStatus(i18n[lang].statusAutoPaint .. tostring(err))
	end

	-- The controlling toggle loop schedules the next pass.
	task.wait(0.5)
end

-- ---------------------------------------------------------------------------
-- Auto-Buy Logic (static cost table + Nodes JSON)
-- ---------------------------------------------------------------------------
-- Node IDs verified live: "Brush", "Tips", "Roller" (Buy:InvokeServer(nodeId)).
-- costs[i] = price for level i (index 1 = level 1), so #costs is the max level.
-- Verified live: Roller 80, Tips level 1 = 15. The other prices come from the
-- earlier catalog snapshot; the server remains authoritative and rejects a buy.
local upgrades = {
	{ id = "Roller", label = "Roller", costs = { 80 } },
	{ id = "SprayGun", label = "Spray Gun", costs = { 500 } },
	{ id = "Tips", label = "Tips", costs = { 15, 40, 65, 90, 115, 140, 165, 190, 215, 240, 265, 290 } },
	{ id = "Tank", label = "Tank", costs = { 60, 180, 450, 1100, 2400, 5000 } },
	{ id = "Hose", label = "Hose", costs = { 150, 300, 450 } },
	{ id = "Pump", label = "Pump", costs = { 280, 560, 840, 1120 } },
	{ id = "Stroke", label = "Stroke", costs = { 10, 50, 90, 130, 170, 210, 250, 290, 330, 370 } },
	{ id = "JobBonus", label = "Job Bonus", costs = { 60, 120, 180, 240, 300 } },
	{ id = "Multishot", label = "Multishot", costs = { 12000, 24000, 36000 } },
	{ id = "Ricochet", label = "Ricochet", costs = { 18000, 36000, 54000 } },
	{ id = "Drone1", label = "Drone 1", costs = { 2000 } },
	{ id = "Drone2", label = "Drone 2", costs = { 3000 } },
	{ id = "AutoRefill", label = "Auto Refill", costs = { 3000 } },
}

local function parseNodes(nodesAttr)
	if type(nodesAttr) == "table" then return nodesAttr end
	if type(nodesAttr) ~= "string" or nodesAttr == "" then return {} end
	local ok, t = pcall(function()
		return game:GetService("HttpService"):JSONDecode(nodesAttr)
	end)
	if ok and type(t) == "table" then return t end
	return {}
end

local function nodeLevel(nodes, id)
	local saved = nodes[id]
	if type(saved) == "number" then return saved end
	if type(saved) == "table" then
		return tonumber(saved.level or saved.Level or saved.lvl or saved.Lvl) or 0
	end
	return 0
end

-- Cheapest upgrade whose next level is affordable. maxLevel is #costs.
local function nextUpgrade(nodes, coins)
	local pick, pickCost = nil, math.huge
	for _, up in ipairs(upgrades) do
		local cost = up.costs[nodeLevel(nodes, up.id) + 1]
		if cost and cost <= coins and cost < pickCost then
			pick, pickCost = up, cost
		end
	end
	return pick, pickCost
end

local function buyUpgrade(up)
	local callOk, serverOk, serverErr = invokeBuy(up.id)
	if not callOk then
		setStatus(i18n[lang].buying .. up.label .. i18n[lang].failed .. tostring(serverOk))
		return false
	end
	if serverOk ~= true then
		setStatus(i18n[lang].buying .. up.label .. i18n[lang].failed .. tostring(serverErr or serverOk))
		return false
	end
	setStatus(i18n[lang].buying .. up.label .. i18n[lang].bought)
	return true
end

-- ---------------------------------------------------------------------------
-- UI: ScriptNow Window with Tabs, Toggles, Language switch
-- ---------------------------------------------------------------------------
local SN = loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()

local Window = SN:CreateWindow({
	Title = "Paint Town Assist",
	Subtitle = "Gearlock Games | Language: " .. i18n[lang].displayLanguage,
	ToggleKey = Enum.KeyCode.RightShift,
	Size = UDim2.fromOffset(520, 620),
	Accent = Color3.fromRGB(255, 140, 200),
	ConfigFolder = "PaintTownAssist",
	AutoSave = true,
	OnClose = function()
		setStatus(i18n[lang].closed)
	end,
})

local LangTab = Window:CreateTab({ Name = "Language", Icon = "globe" })
local MainTab = Window:CreateTab({ Name = "Auto-Paint", Icon = "palette" })
local BuyTab = Window:CreateTab({ Name = "Auto-Buy", Icon = "shopping-cart" })
local autoPaintToggle, autoBuyToggle, langDropdown

local function refreshLanguageUI()
	Window:SetTitle("Paint Town Assist | " .. i18n[lang].displayLanguage)
	if autoPaintToggle then
		autoPaintToggle:SetText(i18n[lang].autoPaint)
		autoPaintToggle:SetDescription(i18n[lang].autoPaintDesc)
	end
	if autoBuyToggle then
		autoBuyToggle:SetText(i18n[lang].autoBuy)
		autoBuyToggle:SetDescription(i18n[lang].autoBuyDesc)
	end
	if langDropdown then
		langDropdown:SetDescription(i18n[lang].language .. ": " .. i18n[lang].displayLanguage)
	end
end

langDropdown = LangTab:CreateDropdown({
	Name = "Language / Sprache",
	Description = i18n[lang].language .. ": " .. i18n[lang].displayLanguage,
	Options = { "English", "Deutsch" },
	Default = "English",
	Flag = "Language",
	Callback = function(value)
		lang = value == "Deutsch" and "de" or "en"
		refreshLanguageUI()
	end,
})

-- ---------------------------------------------------------------------------
-- Auto-Paint Tab
-- ---------------------------------------------------------------------------
autoPaintToggle = MainTab:CreateToggle({
	Name = i18n[lang].autoPaint,
	Description = i18n[lang].autoPaintDesc,
	Default = false,
	Flag = "AutoPaint",
	Callback = function(on, active)
		if on then
			setStatus(i18n[lang].statusAutoPaint .. i18n[lang].started)
			task.spawn(function()
				while isAlive() and active() do
					local ok, err = pcall(runAutoPaint)
					if not ok then
						setStatus(i18n[lang].statusAutoPaint .. tostring(err))
						task.wait(2)
					else
						task.wait(0.5)
					end
				end
			end)
		else
			setStatus(i18n[lang].statusAutoPaint .. i18n[lang].off)
		end
	end,
})

-- ---------------------------------------------------------------------------
-- Auto-Buy Tab
-- ---------------------------------------------------------------------------
autoBuyToggle = BuyTab:CreateToggle({
	Name = i18n[lang].autoBuy,
	Description = i18n[lang].autoBuyDesc,
	Default = false,
	Flag = "AutoBuy",
	Callback = function(on, active)
		if on then
			setStatus(i18n[lang].buying .. i18n[lang].active)
			task.spawn(function()
				while isAlive() and active() do
					local ok, err = pcall(function()
						local coins = lp:GetAttribute("Coins") or 0
						local nodes = parseNodes(lp:GetAttribute("Nodes"))
						local up, cost = nextUpgrade(nodes, coins)
						if up then
							buyUpgrade(up)
							-- small cooldown after a Buy invoke
							task.wait(0.5)
						else
							setStatus(i18n[lang].buying .. i18n[lang].waiting .. " (Coins " .. tostring(coins) .. ")")
						end
					end)
					if not ok then setStatus(i18n[lang].buying .. tostring(err)) end
					task.wait(2)
				end
			end)
		else
			setStatus(i18n[lang].buying .. i18n[lang].off)
		end
	end,
})

-- Status line
statusLine = MainTab:CreateLabel("Status: " .. i18n[lang].ready)
statsLine = MainTab:CreateLabel("Coins: -")
coordsLine = MainTab:CreateLabel("Position: -")
statusLine:SetText(i18n[lang].statusAutoPaint .. i18n[lang].ready)

-- ---------------------------------------------------------------------------
-- Live status loop (update player attrs every few seconds)
-- ---------------------------------------------------------------------------
task.spawn(function()
	while isAlive() do
		task.wait(3)
		if not isAlive() then break end
		local co = lp:GetAttribute("Coins") or 0
		local pm2 = lp:GetAttribute("PaintedM2") or 0
		local tank = lp:GetAttribute("Tank") or 0
		local tool = lp:GetAttribute("Tool") or "Brush"
		local area = lp:GetAttribute("AreaName") or "?"
		local percent = lp:GetAttribute("AreaPercent") or 0
		local prog = lp:GetAttribute("Progress") or 0
		pcall(function()
			coordsLine:SetText("Area: " .. tostring(area) .. " " .. string.format("%.2f", percent) .. "% / Progress " .. string.format("%.2f", prog) .. "%")
		end)
		pcall(function()
			statsLine:SetText("Coins=" .. tostring(co) .. " | M2=" .. string.format("%.1f", pm2) .. " | Tank=" .. string.format("%.1f", tank) .. " | Tool=" .. tostring(tool))
		end)
	end
end)

-- Must be the last statement: callbacks may restore AutoPaint / AutoBuy immediately.
Window:LoadConfig()