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

-- Parkour Reborn Assist for [FREE] PARKOUR Reborn (PlaceId 11639495622)
-- Live-verified: Workspace.WorldRewards GiftCube models (attrs GiftId, Tier, ExpiresAt) are
-- collected by touching them (PivotTo works, Credits +1028 in test).
-- Daily rewards: ReplicatedStorage.Packages.Knit.Services.RewardsService.RF.ClaimDailyRewards
-- and PullDailies (both returned true live). Currencies are shown in the Menu GUI
-- (Menu.Leftbar.ScrollingFrame.Buttons.Currency.Credits / Tokens).
-- Checkpoints: Workspace.SystemParts.Checkpoints (>200 Configurations, attrs District,
-- DisplayName, child Model = position). MissionMarkers: BaseParts in SystemParts.MissionMarkers.
-- EN default + DE language toggle. ScriptNow UI with AutoSave + LoadConfig last.

-- ---------------------------------------------------------------------------
-- Single-Run-Guard
-- ---------------------------------------------------------------------------
local genv = getgenv and getgenv() or _G
local KEY = "SN_ParkourRebornAssist"
if type(genv[KEY .. "_cleanup"]) == "function" then
	pcall(genv[KEY .. "_cleanup"])
end
local run = (genv[KEY] or 0) + 1
genv[KEY] = run
local stopAt = genv.SNStop or 0

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local lp = Players.LocalPlayer
local ws = workspace

local statusLine, statsLine, posLine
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
		title = "Parkour Reborn Assist",
		language = "Language",
		displayLanguage = "English",
		tabFarm = "Farm",
		tabMove = "Movement",
		tabTp = "Teleport",
		tabEsp = "ESP",
		tabLang = "Language",
		secGifts = "Gift Farming (Credits)",
		autoGifts = "Auto-Collect Gifts",
		autoGiftsDesc = "Teleports to WorldRewards gift cubes and collects them for Credits",
		tier = "Gift Tier Filter",
		tierDesc = "Only collect gifts of this tier",
		tierAll = "All tiers",
		tier1 = "Tier 1 (Common)",
		tier2 = "Tier 2 (Rare)",
		tier3 = "Tier 3 (Rarest)",
		delay = "Collect Delay",
		delayDesc = "Pause between two gifts",
		secDaily = "Daily Rewards",
		autoDaily = "Auto-Claim Daily Rewards",
		autoDailyDesc = "Claims daily rewards automatically",
		claimNow = "Claim Now",
		secStatus = "Status",
		statusPrefix = "Status: ",
		lineStats = "Credits: - | Tokens: -",
		lineGifts = "Gifts: - | Collected: - | Dailies: -",
		linePos = "Position: -",
		secSpeed = "Speed & Jump",
		walkSpeed = "WalkSpeed",
		walkSpeedDesc = "Applied continuously to your character",
		jumpPower = "JumpPower",
		jumpPowerDesc = "Applied continuously to your character",
		secExtra = "Movement Extras",
		infiniteJump = "Infinite Jump",
		infiniteJumpDesc = "Jump again in mid-air",
		noclip = "Noclip",
		noclipDesc = "Walk through walls and objects",
		fly = "Fly",
		flyDesc = "WASD move, Space up, Ctrl down",
		flySpeed = "Fly Speed",
		flySpeedDesc = "Speed while flying",
		resetChar = "Reset Character",
		secCp = "Checkpoints",
		cpSelect = "Checkpoint",
		cpSelectDesc = "Choose a checkpoint to teleport to",
		tpCp = "Teleport to Checkpoint",
		tpNearestGift = "Teleport to Nearest Gift",
		tpSpawn = "Teleport to Respawn Platform",
		secPlayers = "Players",
		playerSelect = "Player",
		playerSelectDesc = "Choose a player on the server",
		tpPlayer = "Teleport to Player",
		secEsp = "ESP",
		espGifts = "Gift ESP",
		espGiftsDesc = "Highlights all gift cubes (tier colored)",
		espPlayers = "Player ESP",
		espPlayersDesc = "Highlights other players",
		espMarkers = "Mission Marker ESP",
		espMarkersDesc = "Highlights mission marker zones",
		espCp = "Nearest Checkpoint ESP",
		espCpDesc = "Shows the nearest checkpoint on screen",
		ready = "ready. Right Shift opens/closes the window.",
		closed = "Window closed",
		started = "started",
		stopped = "stopped",
		off = "off",
		active = "active",
		collecting = "Collecting gifts...",
		waitingGifts = "Waiting for new gifts...",
		giftGot = "Gift collected!",
		teleported = "Teleported to ",
		noChar = "Character not ready",
		noTarget = "Target not found",
		tpFailed = "Teleport failed",
		claimed = "Daily rewards claimed",
		claimFail = "Daily claim failed",
		configFolder = "ParkourRebornAssist",
	},
	de = {
		title = "Parkour Reborn Assist",
		language = "Sprache",
		displayLanguage = "Deutsch",
		tabFarm = "Farm",
		tabMove = "Bewegung",
		tabTp = "Teleport",
		tabEsp = "ESP",
		tabLang = "Sprache",
		secGifts = "Geschenke-Farming (Credits)",
		autoGifts = "Auto-Geschenke sammeln",
		autoGiftsDesc = "Teleportiert zu WorldRewards-Geschenk-Würfeln und sammelt sie für Credits",
		tier = "Geschenk-Tier-Filter",
		tierDesc = "Nur Geschenke dieses Tiers sammeln",
		tierAll = "Alle Tiers",
		tier1 = "Tier 1 (Common)",
		tier2 = "Tier 2 (Rare)",
		tier3 = "Tier 3 (Rarest)",
		delay = "Sammel-Delay",
		delayDesc = "Pause zwischen zwei Geschenken",
		secDaily = "Tägliche Belohnungen",
		autoDaily = "Auto-Daily-Belohnungen",
		autoDailyDesc = "Holt tägliche Belohnungen automatisch ab",
		claimNow = "Jetzt abholen",
		secStatus = "Status",
		statusPrefix = "Status: ",
		lineStats = "Credits: - | Tokens: -",
		lineGifts = "Geschenke: - | Gesammelt: - | Dailies: -",
		linePos = "Position: -",
		secSpeed = "Speed & Sprung",
		walkSpeed = "WalkSpeed",
		walkSpeedDesc = "Wird dauerhaft auf den Charakter angewendet",
		jumpPower = "JumpPower",
		jumpPowerDesc = "Wird dauerhaft auf den Charakter angewendet",
		secExtra = "Bewegungs-Extras",
		infiniteJump = "Unendlicher Sprung",
		infiniteJumpDesc = "In der Luft erneut springen",
		noclip = "Noclip",
		noclipDesc = "Durch Wände und Objekte laufen",
		fly = "Fliegen",
		flyDesc = "WASD bewegen, Leertaste hoch, Strg runter",
		flySpeed = "Fluggeschwindigkeit",
		flySpeedDesc = "Geschwindigkeit beim Fliegen",
		resetChar = "Charakter zurücksetzen",
		secCp = "Checkpoints",
		cpSelect = "Checkpoint",
		cpSelectDesc = "Checkpoint zum Teleportieren wählen",
		tpCp = "Zum Checkpoint teleportieren",
		tpNearestGift = "Zum nächsten Geschenk teleportieren",
		tpSpawn = "Zur Respawn-Plattform teleportieren",
		secPlayers = "Spieler",
		playerSelect = "Spieler",
		playerSelectDesc = "Spieler auf dem Server wählen",
		tpPlayer = "Zum Spieler teleportieren",
		secEsp = "ESP",
		espGifts = "Geschenke-ESP",
		espGiftsDesc = "Hebt alle Geschenk-Würfel hervor (Tier-Farben)",
		espPlayers = "Spieler-ESP",
		espPlayersDesc = "Hebt andere Spieler hervor",
		espMarkers = "Missionsmarker-ESP",
		espMarkersDesc = "Hebt Missionsmarker-Zonen hervor",
		espCp = "Nächster-Checkpoint-ESP",
		espCpDesc = "Zeigt den nächsten Checkpoint auf dem Bildschirm",
		ready = "bereit. Rechts-Shift öffnet/schließt das Fenster.",
		closed = "Fenster geschlossen",
		started = "gestartet",
		stopped = "gestoppt",
		off = "aus",
		active = "aktiv",
		collecting = "Sammle Geschenke...",
		waitingGifts = "Warte auf neue Geschenke...",
		giftGot = "Geschenk gesammelt!",
		teleported = "Teleportiert zu ",
		noChar = "Charakter nicht bereit",
		noTarget = "Ziel nicht gefunden",
		tpFailed = "Teleport fehlgeschlagen",
		claimed = "Daily-Belohnungen abgeholt",
		claimFail = "Daily-Abholung fehlgeschlagen",
		configFolder = "ParkourRebornAssist",
	},
}
local lang = "en"
local function tr(key)
	local t = i18n[lang]
	return t[key] or i18n.en[key] or tostring(key)
end

-- ---------------------------------------------------------------------------
-- Helper
-- ---------------------------------------------------------------------------
local function getHRP()
	local c = lp.Character
	if not c then return nil end
	return c:FindFirstChild("HumanoidRootPart")
end

local function pivotTo(pos)
	local c = lp.Character
	if not c then return false end
	local ok = pcall(function()
		c:PivotTo(CFrame.new(pos))
	end)
	return ok
end

local function formatDist(d)
	if d >= 1000 then
		return string.format("%.1fk", d / 1000)
	end
	return string.format("%.0fm", d)
end

-- Currency labels live in the Menu GUI. Read defensively.
local function readCurrency()
	local credits, tokens = "?", "?"
	pcall(function()
		local menu = lp.PlayerGui:FindFirstChild("Menu")
		local lb = menu and menu:FindFirstChild("Leftbar")
		local sf = lb and lb:FindFirstChild("ScrollingFrame")
		local btns = sf and sf:FindFirstChild("Buttons")
		local cur = btns and btns:FindFirstChild("Currency")
		if cur then
			local cr = cur:FindFirstChild("Credits")
			local tk = cur:FindFirstChild("Tokens")
			if cr then credits = tostring(cr.Text) end
			if tk then tokens = tostring(tk.Text) end
		end
	end)
	return credits, tokens
end

local RewardsRF = nil
pcall(function()
	RewardsRF = ReplicatedStorage.Packages.Knit.Services.RewardsService.RF
end)

-- ---------------------------------------------------------------------------
-- Gift cubes (Workspace.WorldRewards)
-- ---------------------------------------------------------------------------
local visited = {}
local collectedCount = 0
local tierFilter = 0 -- 0 = all, 1..3 = tier
local collectDelay = 0.25

local function getGiftCubes()
	local out = {}
	local wr = ws:FindFirstChild("WorldRewards")
	if not wr then return out end
	for _, cube in ipairs(wr:GetChildren()) do
		if cube:IsA("Model") then
			local expires = tonumber(cube:GetAttribute("ExpiresAt"))
			if not expires or expires > os.time() then
				local tier = tonumber(cube:GetAttribute("Tier")) or 0
				if tierFilter == 0 or tier == tierFilter then
					local okP, cf = pcall(function() return cube:GetPivot() end)
					if okP and cf then
						out[#out + 1] = { cube = cube, pos = cf.Position, tier = tier }
					end
				end
			end
		end
	end
	return out
end

local function giftKey(cube)
	local id = cube:GetAttribute("GiftId")
	return (id ~= nil and tostring(id) or tostring(cube))
end

local function findNearestGift(fromPos, ignoreVisited)
	local best, bestDist = nil, math.huge
	for _, g in ipairs(getGiftCubes()) do
		local key = giftKey(g.cube)
		local last = visited[key]
		if not ignoreVisited or not last or os.clock() - last > 6 then
			local d = (g.pos - fromPos).Magnitude
			if d < bestDist then
				best, bestDist = g, d
			end
		end
	end
	return best, bestDist
end

local function startGiftLoop(active)
	task.spawn(function()
		while isAlive() and active() do
			local ok, err = pcall(function()
				local hrp = getHRP()
				if not hrp then
					setStatus(tr("noChar"))
					return
				end
				local g = findNearestGift(hrp.Position, true)
				if not g then
					setStatus(tr("autoGifts") .. ": " .. tr("waitingGifts"))
					return
				end
				local key = giftKey(g.cube)
				setStatus(tr("collecting") .. " (Tier " .. tostring(g.tier) .. ")")
				pivotTo(g.pos + Vector3.new(0, 2.5, 0))
				visited[key] = os.clock()
				task.wait(math.max(0.1, collectDelay))
				if g.cube.Parent == nil then
					collectedCount += 1
					setStatus(tr("giftGot"))
				end
			end)
			if not ok then
				setStatus(tostring(err))
				task.wait(0.5)
			end
			task.wait(math.max(0.1, collectDelay))
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Daily rewards
-- ---------------------------------------------------------------------------
local dailyClaims = 0
local function claimDailies(silent)
	if not RewardsRF then
		if not silent then setStatus(tr("claimFail")) end
		return false
	end
	pcall(function() RewardsRF.PullDailies:InvokeServer() end)
	local ok, res = pcall(function()
		return RewardsRF.ClaimDailyRewards:InvokeServer()
	end)
	if ok and res == true then
		dailyClaims += 1
		if not silent then setStatus(tr("claimed")) end
		return true
	end
	if not silent then setStatus(tr("claimFail")) end
	return false
end

local function startDailyLoop(active)
	task.spawn(function()
		local first = true
		while isAlive() and active() do
			pcall(function()
				if first then
					claimDailies(false)
					first = false
				else
					claimDailies(true)
				end
			end)
			task.wait(30)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Checkpoints & markers
-- ---------------------------------------------------------------------------
local checkpointEntries = {}
local checkpointMap = {}

local function scanCheckpoints()
	local entries = {}
	local folder = ws:FindFirstChild("SystemParts")
	folder = folder and folder:FindFirstChild("Checkpoints")
	if not folder then return entries end
	for _, conf in ipairs(folder:GetChildren()) do
		local model = nil
		for _, c in ipairs(conf:GetChildren()) do
			if c:IsA("Model") then model = c break end
		end
		if not model then
			model = conf:FindFirstChildWhichIsA("Model", true)
		end
		if model then
			local okP, cf = pcall(function() return model:GetPivot() end)
			if okP and cf then
				local display = conf:GetAttribute("DisplayName")
				local district = conf:GetAttribute("District")
				entries[#entries + 1] = {
					name = tostring(display or conf.Name),
					district = tostring(district or ""),
					pos = cf.Position,
					model = model,
				}
			end
		end
	end
	return entries
end

local function buildCheckpointOptions(entries)
	local counts = {}
	for _, e in ipairs(entries) do
		local base = e.name .. (e.district ~= "" and (" (" .. e.district .. ")") or "")
		e.base = base
		counts[base] = (counts[base] or 0) + 1
	end
	local seen = {}
	local options, map = {}, {}
	for _, e in ipairs(entries) do
		local label = e.base
		if counts[e.base] > 1 then
			seen[e.base] = (seen[e.base] or 0) + 1
			label = e.base .. " #" .. tostring(seen[e.base])
		end
		options[#options + 1] = label
		map[label] = e
	end
	return options, map
end

local function getMissionMarkers()
	local out = {}
	local sp = ws:FindFirstChild("SystemParts")
	local mm = sp and sp:FindFirstChild("MissionMarkers")
	if mm then
		for _, c in ipairs(mm:GetChildren()) do
			if c:IsA("BasePart") then out[#out + 1] = c end
		end
	end
	return out
end

local function getRespawnPos()
	local sp = ws:FindFirstChild("SystemParts")
	if not sp then return nil end
	local hrp = getHRP()
	local bestPos, bestDist = nil, math.huge
	local origin = hrp and hrp.Position or Vector3.zero
	for _, c in ipairs(sp:GetChildren()) do
		if c.Name == "RespawnPlatform" and c:IsA("BasePart") then
			local d = (c.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				bestPos = c.Position + Vector3.new(0, 4, 0)
			end
		end
	end
	return bestPos
end

-- ---------------------------------------------------------------------------
-- Movement state
-- ---------------------------------------------------------------------------
local walkSpeedVal = 16
local jumpPowerVal = 50
local flySpeedVal = 80
local noclipOn = false
local flyOn = false

local function applyMovementLoop()
	task.spawn(function()
		while isAlive() do
			task.wait(0.4)
			if not isAlive() then break end
			pcall(function()
				local c = lp.Character
				local hum = c and c:FindFirstChildOfClass("Humanoid")
				if hum then
					if hum.WalkSpeed ~= walkSpeedVal then hum.WalkSpeed = walkSpeedVal end
					if hum.JumpPower ~= jumpPowerVal or hum.UseJumpPower ~= true then
						hum.UseJumpPower = true
						hum.JumpPower = jumpPowerVal
					end
				end
			end)
		end
	end)
end

local noclipConn = nil
local function setNoclip(on)
	noclipOn = on
	if on then
		if noclipConn then pcall(function() noclipConn:Disconnect() end) end
		noclipConn = RunService.Stepped:Connect(function()
			if not isAlive() or not noclipOn then return end
			local c = lp.Character
			if not c then return end
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					d.CanCollide = false
				end
			end
		end)
	else
		if noclipConn then
			pcall(function() noclipConn:Disconnect() end)
			noclipConn = nil
		end
		pcall(function()
			local c = lp.Character
			if c then
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") then d.CanCollide = true end
				end
			end
		end)
	end
end

local function startFlyLoop(active)
	task.spawn(function()
		local bv, gyro, lastHrp
		local function cleanup()
			if bv then pcall(function() bv:Destroy() end) bv = nil end
			if gyro then pcall(function() gyro:Destroy() end) gyro = nil end
			lastHrp = nil
		end
		while isAlive() and active() do
			local ok, err = pcall(function()
				local hrp = getHRP()
				if not hrp then
					cleanup()
					task.wait(0.2)
					return
				end
				if hrp ~= lastHrp then
					cleanup()
					lastHrp = hrp
					bv = Instance.new("BodyVelocity")
					bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
					bv.P = 1e4
					bv.Velocity = Vector3.zero
					bv.Parent = hrp
					gyro = Instance.new("BodyGyro")
					gyro.MaxTorque = Vector3.new(0, 0, 0)
					gyro.P = 0
					gyro.Parent = hrp
					pcall(function() hrp.CanCollide = false end)
				end
				local cam = ws.CurrentCamera
				if not cam then return end
				local cf = cam.CFrame
				local dir = Vector3.zero
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cf.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cf.LookVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cf.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cf.RightVector end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.new(0, 1, 0) end
				if dir.Magnitude > 0 then
					dir = dir.Unit * flySpeedVal
				end
				bv.Velocity = dir
			end)
			if not ok then
				pcall(cleanup)
			end
			task.wait(0.03)
		end
		cleanup()
		pcall(function()
			local hrp = getHRP()
			if hrp then hrp.CanCollide = true end
		end)
	end)
end

local infJumpOn = false
local infJumpConn = nil
local function setInfiniteJump(on)
	infJumpOn = on
	if on then
		if infJumpConn then pcall(function() infJumpConn:Disconnect() end) end
		infJumpConn = UserInputService.JumpRequest:Connect(function()
			if not isAlive() or not infJumpOn then return end
			local c = lp.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			if hum then
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end)
	else
		if infJumpConn then
			pcall(function() infJumpConn:Disconnect() end)
			infJumpConn = nil
		end
	end
end

-- ---------------------------------------------------------------------------
-- ESP
-- ---------------------------------------------------------------------------
local espGui = nil
local espHighlights = {} -- [target] = Highlight
local espLabels = {}
local espCpBillboard = nil
local espCpLabel = nil

local function ensureEspGui()
	if espGui and espGui.Parent then return espGui end
	espGui = Instance.new("ScreenGui")
	espGui.Name = "SN_ParkourReborn_ESP"
	espGui.ResetOnSpawn = false
	espGui.IgnoreGuiInset = true
	espGui.DisplayOrder = 5
	local parented = pcall(function() espGui.Parent = game:GetService("CoreGui") end)
	if not parented or not espGui.Parent then
		espGui.Parent = lp.PlayerGui
	end
	return espGui
end

local function makeHighlight(target, fill, outline)
	local h = Instance.new("Highlight")
	h.Adornee = target
	h.FillColor = fill
	h.FillTransparency = 0.55
	h.OutlineColor = outline or fill
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.Parent = ensureEspGui()
	return h
end

local function clearHighlight(target)
	local h = espHighlights[target]
	if h then
		pcall(function() h:Destroy() end)
		espHighlights[target] = nil
	end
end

local espGiftOn, espPlayersOn, espMarkersOn, espCpOn = false, false, false, false

local function syncEspList(list, keyFn, fillFn, stateKey)
	local wanted = {}
	for _, item in ipairs(list) do
		wanted[item] = true
		if not espHighlights[item] then
			local fill = fillFn(item)
			espHighlights[item] = makeHighlight(item, fill, fill)
		end
	end
	for target, h in pairs(espHighlights) do
		if not wanted[target] and espLabels[target] == stateKey then
			clearHighlight(target)
		end
	end
	for _, item in ipairs(list) do
		espLabels[item] = stateKey
	end
end

local TIER_COLORS = {
	[0] = Color3.fromRGB(230, 230, 230),
	[1] = Color3.fromRGB(240, 240, 240),
	[2] = Color3.fromRGB(90, 170, 255),
	[3] = Color3.fromRGB(255, 190, 40),
}

local function clearEspByKey(key)
	local stale = {}
	for target, k in pairs(espLabels) do
		if k == key then stale[#stale + 1] = target end
	end
	for _, target in ipairs(stale) do
		espLabels[target] = nil
		clearHighlight(target)
	end
end

local function updateEsp()
	if not isAlive() then return end
	pcall(function()
		if espGiftOn then
			local list = {}
			local wr = ws:FindFirstChild("WorldRewards")
			if wr then
				for _, cube in ipairs(wr:GetChildren()) do
					if cube:IsA("Model") then
						list[#list + 1] = cube
					end
				end
			end
			syncEspList(list, nil, function(item)
				return TIER_COLORS[tonumber(item:GetAttribute("Tier")) or 0] or TIER_COLORS[0]
			end, "gift")
		else
			clearEspByKey("gift")
		end
		if espPlayersOn then
			local list = {}
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl ~= lp and pl.Character then
					list[#list + 1] = pl.Character
				end
			end
			syncEspList(list, nil, function() return Color3.fromRGB(255, 80, 80) end, "player")
		else
			clearEspByKey("player")
		end
		if espMarkersOn then
			local list = getMissionMarkers()
			syncEspList(list, nil, function() return Color3.fromRGB(255, 220, 60) end, "marker")
		else
			clearEspByKey("marker")
		end
		-- Nearest checkpoint billboard
		if espCpOn then
			local hrp = getHRP()
			if hrp then
				local best, bestDist = nil, math.huge
				for _, e in ipairs(checkpointEntries) do
					local d = (e.pos - hrp.Position).Magnitude
					if d < bestDist then best, bestDist = e, d end
				end
				if best then
					if not espCpBillboard or not espCpBillboard.Parent then
						espCpBillboard = Instance.new("BillboardGui")
						espCpBillboard.Name = "SN_NearestCheckpoint"
						espCpBillboard.Size = UDim2.fromOffset(200, 34)
						espCpBillboard.AlwaysOnTop = true
						espCpBillboard.MaxDistance = 2000
						espCpBillboard.StudsOffsetWorldSpace = Vector3.new(0, 6, 0)
						espCpLabel = Instance.new("TextLabel")
						espCpLabel.Size = UDim2.fromScale(1, 1)
						espCpLabel.BackgroundTransparency = 0.35
						espCpLabel.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
						espCpLabel.TextColor3 = Color3.fromRGB(120, 255, 170)
						espCpLabel.TextScaled = true
						espCpLabel.Font = Enum.Font.GothamBold
						espCpLabel.Parent = espCpBillboard
						espCpBillboard.Parent = ensureEspGui()
					end
					local anchor = best.model
					if anchor and anchor:IsA("Model") then
						espCpBillboard.Adornee = anchor
						pcall(function() espCpBillboard.StudsOffsetWorldSpace = Vector3.new(0, 6, 0) end)
					end
					espCpLabel.Text = best.name .. " - " .. formatDist(bestDist)
				end
			end
		elseif espCpBillboard then
			pcall(function() espCpBillboard:Destroy() end)
			espCpBillboard = nil
			espCpLabel = nil
		end
	end)
end

local function cleanupEsp()
	pcall(function()
		if espCpBillboard then espCpBillboard:Destroy() end
		espCpBillboard = nil
		for target, h in pairs(espHighlights) do
			pcall(function() h:Destroy() end)
		end
		espHighlights = {}
		espLabels = {}
		if espGui then espGui:Destroy() end
		espGui = nil
	end)
end

-- ---------------------------------------------------------------------------
-- UI: ScriptNow Window
-- ---------------------------------------------------------------------------
local SN = loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()
local Window = SN:CreateWindow({
	Title = tr("title"),
	Subtitle = "PARKOUR Reborn | " .. tr("language") .. ": " .. tr("displayLanguage"),
	ToggleKey = Enum.KeyCode.RightShift,
	Size = UDim2.fromOffset(560, 680),
	Accent = Color3.fromRGB(92, 200, 255),
	ConfigFolder = "ParkourRebornAssist",
	AutoSave = true,
	OnClose = function()
		setStatus(tr("closed"))
	end,
})

local FarmTab = Window:CreateTab({ Name = tr("tabFarm"), Icon = "gift" })
local MoveTab = Window:CreateTab({ Name = tr("tabMove"), Icon = "move" })
local TpTab = Window:CreateTab({ Name = tr("tabTp"), Icon = "map-pin" })
local EspTab = Window:CreateTab({ Name = tr("tabEsp"), Icon = "eye" })
local LangTab = Window:CreateTab({ Name = tr("tabLang"), Icon = "globe" })

local refs = {}
local refreshLanguageUI

-- Update dropdown lists from live game
checkpointEntries = scanCheckpoints()
local cpOptions, cpMap = buildCheckpointOptions(checkpointEntries)
checkpointMap = cpMap
local cpChoice = cpOptions[1] or ""
if cpChoice == "" then cpChoice = "No checkpoints" end

local function playerNames()
	local names = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= lp then names[#names + 1] = pl.Name end
	end
	table.sort(names)
	return names
end
local playerOptions = playerNames()
local playerChoice = playerOptions[1] or ""
if playerChoice == "" then playerChoice = "No players" end

-- Farm tab
FarmTab:CreateSection(tr("secGifts"))
refs.autoGifts = FarmTab:CreateToggle({
	Name = tr("autoGifts"),
	Description = tr("autoGiftsDesc"),
	Default = false,
	Flag = "AutoGifts",
	Callback = function(on, active)
		if on then
			setStatus(tr("autoGifts") .. ": " .. tr("active"))
			startGiftLoop(active)
		else
			setStatus(tr("autoGifts") .. ": " .. tr("off"))
		end
	end,
})
refs.tier = FarmTab:CreateDropdown({
	Name = tr("tier"),
	Description = tr("tierDesc"),
	Options = { tr("tierAll"), tr("tier1"), tr("tier2"), tr("tier3") },
	Default = tr("tierAll"),
	Flag = "GiftTier",
	Callback = function(v)
		if v == tr("tier1") then
			tierFilter = 1
		elseif v == tr("tier2") then
			tierFilter = 2
		elseif v == tr("tier3") then
			tierFilter = 3
		else
			tierFilter = 0
		end
	end,
})
refs.delay = FarmTab:CreateSlider({
	Name = tr("delay"),
	Description = tr("delayDesc"),
	Min = 0.1,
	Max = 1.0,
	Step = 0.05,
	Default = 0.25,
	Suffix = "s",
	Flag = "CollectDelay",
	Callback = function(v)
		collectDelay = tonumber(v) or 0.25
	end,
})
FarmTab:CreateSection(tr("secDaily"))
refs.autoDaily = FarmTab:CreateToggle({
	Name = tr("autoDaily"),
	Description = tr("autoDailyDesc"),
	Default = false,
	Flag = "AutoDaily",
	Callback = function(on, active)
		if on then
			setStatus(tr("autoDaily") .. ": " .. tr("active"))
			startDailyLoop(active)
		else
			setStatus(tr("autoDaily") .. ": " .. tr("off"))
		end
	end,
})
refs.claimNow = FarmTab:CreateButton({
	Name = tr("claimNow"),
	Description = tr("autoDailyDesc"),
	Callback = function()
		task.spawn(function()
			claimDailies(false)
		end)
	end,
})
FarmTab:CreateSection(tr("secStatus"))
statusLine = FarmTab:CreateLabel(tr("statusPrefix") .. tr("ready"))
statsLine = FarmTab:CreateLabel(tr("lineStats"))
local giftsLine = FarmTab:CreateLabel(tr("lineGifts"))
posLine = FarmTab:CreateLabel(tr("linePos"))

-- Movement tab
MoveTab:CreateSection(tr("secSpeed"))
refs.walkSpeed = MoveTab:CreateSlider({
	Name = tr("walkSpeed"),
	Description = tr("walkSpeedDesc"),
	Min = 16,
	Max = 400,
	Step = 1,
	Default = 16,
	Flag = "WalkSpeed",
	Callback = function(v)
		walkSpeedVal = tonumber(v) or 16
	end,
})
refs.jumpPower = MoveTab:CreateSlider({
	Name = tr("jumpPower"),
	Description = tr("jumpPowerDesc"),
	Min = 50,
	Max = 400,
	Step = 1,
	Default = 50,
	Flag = "JumpPower",
	Callback = function(v)
		jumpPowerVal = tonumber(v) or 50
	end,
})
MoveTab:CreateSection(tr("secExtra"))
refs.infiniteJump = MoveTab:CreateToggle({
	Name = tr("infiniteJump"),
	Description = tr("infiniteJumpDesc"),
	Default = false,
	Flag = "InfiniteJump",
	Callback = function(on)
		setInfiniteJump(on)
		if on then setStatus(tr("infiniteJump") .. ": " .. tr("active")) else setStatus(tr("infiniteJump") .. ": " .. tr("off")) end
	end,
})
refs.noclip = MoveTab:CreateToggle({
	Name = tr("noclip"),
	Description = tr("noclipDesc"),
	Default = false,
	Flag = "Noclip",
	Callback = function(on)
		setNoclip(on)
		if on then setStatus(tr("noclip") .. ": " .. tr("active")) else setStatus(tr("noclip") .. ": " .. tr("off")) end
	end,
})
refs.fly = MoveTab:CreateToggle({
	Name = tr("fly"),
	Description = tr("flyDesc"),
	Default = false,
	Flag = "Fly",
	Callback = function(on, active)
		flyOn = on
		if on then
			setStatus(tr("fly") .. ": " .. tr("active"))
			startFlyLoop(active)
		else
			setStatus(tr("fly") .. ": " .. tr("off"))
		end
	end,
})
refs.flySpeed = MoveTab:CreateSlider({
	Name = tr("flySpeed"),
	Description = tr("flySpeedDesc"),
	Min = 10,
	Max = 400,
	Step = 5,
	Default = 80,
	Suffix = " st/s",
	Flag = "FlySpeed",
	Callback = function(v)
		flySpeedVal = tonumber(v) or 80
	end,
})
refs.resetChar = MoveTab:CreateButton({
	Name = tr("resetChar"),
	Callback = function()
		task.spawn(function()
			local c = lp.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Health = 0
			else
				setStatus(tr("noChar"))
			end
		end)
	end,
})

-- Teleport tab
TpTab:CreateSection(tr("secCp"))
refs.cpSelect = TpTab:CreateDropdown({
	Name = tr("cpSelect"),
	Description = tr("cpSelectDesc"),
	Options = cpOptions,
	Default = cpChoice,
	Flag = "Checkpoint",
	Callback = function(v)
		cpChoice = tostring(v)
	end,
})
refs.tpCp = TpTab:CreateButton({
	Name = tr("tpCp"),
	Callback = function()
		task.spawn(function()
			local e = checkpointMap[cpChoice]
			if not e then
				setStatus(tr("noTarget"))
				return
			end
			if pivotTo(e.pos + Vector3.new(0, 4, 0)) then
				setStatus(tr("teleported") .. e.name)
			else
				setStatus(tr("tpFailed"))
			end
		end)
	end,
})
refs.tpNearestGift = TpTab:CreateButton({
	Name = tr("tpNearestGift"),
	Callback = function()
		task.spawn(function()
			local hrp = getHRP()
			if not hrp then
				setStatus(tr("noChar"))
				return
			end
			local g = findNearestGift(hrp.Position, false)
			if not g then
				setStatus(tr("noTarget"))
				return
			end
			if pivotTo(g.pos + Vector3.new(0, 2.5, 0)) then
				setStatus(tr("teleported") .. "Tier " .. tostring(g.tier) .. " Gift")
				visited[giftKey(g.cube)] = os.clock()
			else
				setStatus(tr("tpFailed"))
			end
		end)
	end,
})
refs.tpSpawn = TpTab:CreateButton({
	Name = tr("tpSpawn"),
	Callback = function()
		task.spawn(function()
			local pos = getRespawnPos()
			if not pos then
				setStatus(tr("noTarget"))
				return
			end
			if pivotTo(pos) then
				setStatus(tr("teleported") .. "Respawn")
			else
				setStatus(tr("tpFailed"))
			end
		end)
	end,
})
TpTab:CreateSection(tr("secPlayers"))
refs.playerSelect = TpTab:CreateDropdown({
	Name = tr("playerSelect"),
	Description = tr("playerSelectDesc"),
	Options = playerOptions,
	Default = playerChoice,
	Flag = "Player",
	Callback = function(v)
		playerChoice = tostring(v)
	end,
})
refs.tpPlayer = TpTab:CreateButton({
	Name = tr("tpPlayer"),
	Callback = function()
		task.spawn(function()
			local target = Players:FindFirstChild(playerChoice)
			local hrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
			if not hrp then
				setStatus(tr("noTarget"))
				return
			end
			if pivotTo(hrp.Position + Vector3.new(0, 3, 0)) then
				setStatus(tr("teleported") .. target.Name)
			else
				setStatus(tr("tpFailed"))
			end
		end)
	end,
})

-- ESP tab
EspTab:CreateSection(tr("secEsp"))
refs.espGifts = EspTab:CreateToggle({
	Name = tr("espGifts"),
	Description = tr("espGiftsDesc"),
	Default = false,
	Flag = "EspGifts",
	Callback = function(on)
		espGiftOn = on
		setStatus(tr("espGifts") .. ": " .. (on and tr("active") or tr("off")))
	end,
})
refs.espPlayers = EspTab:CreateToggle({
	Name = tr("espPlayers"),
	Description = tr("espPlayersDesc"),
	Default = false,
	Flag = "EspPlayers",
	Callback = function(on)
		espPlayersOn = on
		setStatus(tr("espPlayers") .. ": " .. (on and tr("active") or tr("off")))
	end,
})
refs.espMarkers = EspTab:CreateToggle({
	Name = tr("espMarkers"),
	Description = tr("espMarkersDesc"),
	Default = false,
	Flag = "EspMarkers",
	Callback = function(on)
		espMarkersOn = on
		setStatus(tr("espMarkers") .. ": " .. (on and tr("active") or tr("off")))
	end,
})
refs.espCp = EspTab:CreateToggle({
	Name = tr("espCp"),
	Description = tr("espCpDesc"),
	Default = false,
	Flag = "EspCheckpoint",
	Callback = function(on)
		espCpOn = on
		setStatus(tr("espCp") .. ": " .. (on and tr("active") or tr("off")))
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
	Callback = function(v)
		lang = (v == "Deutsch") and "de" or "en"
		refreshLanguageUI()
	end,
})

refreshLanguageUI = function()
	pcall(function() Window:SetTitle(tr("title") .. " | " .. tr("displayLanguage")) end)
	local function upd(handle, key, descKey)
		if not handle then return end
		pcall(function() handle:SetText(tr(key)) end)
		if descKey then pcall(function() handle:SetDescription(tr(descKey)) end) end
	end
	upd(refs.autoGifts, "autoGifts", "autoGiftsDesc")
	upd(refs.tier, "tier", "tierDesc")
	upd(refs.delay, "delay", "delayDesc")
	upd(refs.autoDaily, "autoDaily", "autoDailyDesc")
	upd(refs.claimNow, "claimNow", nil)
	upd(refs.walkSpeed, "walkSpeed", "walkSpeedDesc")
	upd(refs.jumpPower, "jumpPower", "jumpPowerDesc")
	upd(refs.infiniteJump, "infiniteJump", "infiniteJumpDesc")
	upd(refs.noclip, "noclip", "noclipDesc")
	upd(refs.fly, "fly", "flyDesc")
	upd(refs.flySpeed, "flySpeed", "flySpeedDesc")
	upd(refs.resetChar, "resetChar", nil)
	upd(refs.cpSelect, "cpSelect", "cpSelectDesc")
	upd(refs.tpCp, "tpCp", nil)
	upd(refs.tpNearestGift, "tpNearestGift", nil)
	upd(refs.tpSpawn, "tpSpawn", nil)
	upd(refs.playerSelect, "playerSelect", "playerSelectDesc")
	upd(refs.tpPlayer, "tpPlayer", nil)
	upd(refs.espGifts, "espGifts", "espGiftsDesc")
	upd(refs.espPlayers, "espPlayers", "espPlayersDesc")
	upd(refs.espMarkers, "espMarkers", "espMarkersDesc")
	upd(refs.espCp, "espCp", "espCpDesc")
	if giftsLine then pcall(function() giftsLine:SetText(tr("lineGifts")) end) end
	if statsLine then pcall(function() statsLine:SetText(tr("lineStats")) end) end
	if posLine then pcall(function() posLine:SetText(tr("linePos")) end) end
	-- Refresh tier dropdown option labels, keep selection
	local tierOpts = { tr("tierAll"), tr("tier1"), tr("tier2"), tr("tier3") }
	pcall(function()
		refs.tier:Refresh(tierOpts, true)
		refs.tier:Set(tierOpts[tierFilter + 1] or tierOpts[1])
	end)
	if refs.lang then
		pcall(function() refs.lang:SetDescription(tr("language") .. ": " .. tr("displayLanguage")) end)
	end
	setStatus(tr("ready"))
end

-- ---------------------------------------------------------------------------
-- Live status loop + dropdown refresh + ESP ticker
-- ---------------------------------------------------------------------------
local function refreshDropdowns()
	local entries = scanCheckpoints()
	if #entries > 0 then
		local opts, map = buildCheckpointOptions(entries)
		checkpointEntries = entries
		checkpointMap = map
		if table.concat(opts, "|") ~= table.concat(cpOptions, "|") then
			cpOptions = opts
			if not map[cpChoice] then
				cpChoice = opts[1] or ""
				pcall(function() refs.cpSelect:Set(cpChoice) end)
			end
			pcall(function() refs.cpSelect:Refresh(opts, true) end)
		end
	end
	local names = playerNames()
	if #names > 0 and table.concat(names, "|") ~= table.concat(playerOptions, "|") then
		playerOptions = names
		if not table.find(names, playerChoice) then
			playerChoice = names[1]
			pcall(function() refs.playerSelect:Set(playerChoice) end)
		end
		pcall(function() refs.playerSelect:Refresh(names, true) end)
	end
end

task.spawn(function()
	local lastStatus = 0
	local lastDropdown = 0
	local lastEsp = 0
	while isAlive() do
		task.wait(0.3)
		if not isAlive() then break end
		local now = os.clock()
		if now - lastEsp >= 0.4 then
			lastEsp = now
			updateEsp()
		end
		if now - lastStatus >= 2 then
			lastStatus = now
			pcall(function()
				local credits, tokens = readCurrency()
				if statsLine then
					local t = string.gsub(tr("lineStats"), "Credits: %-", "Credits: " .. credits)
					t = string.gsub(t, "Tokens: %-", "Tokens: " .. tokens)
					statsLine:SetText(t)
				end
				local giftsNow = #getGiftCubes()
				if giftsLine then
					local t = string.gsub(tr("lineGifts"), "Geschenke: %-", "Geschenke: " .. giftsNow)
					t = string.gsub(t, "Gifts: %-", "Gifts: " .. giftsNow)
					t = string.gsub(t, "Gesammelt: %-", "Gesammelt: " .. collectedCount)
					t = string.gsub(t, "Collected: %-", "Collected: " .. collectedCount)
					t = string.gsub(t, "Dailies: %-", "Dailies: " .. dailyClaims)
					giftsLine:SetText(t)
				end
				local hrp = getHRP()
				if posLine then
					if hrp then
						posLine:SetText("Position: " .. string.format("%.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z))
					else
						posLine:SetText(tr("linePos"))
					end
				end
			end)
		end
		if now - lastDropdown >= 10 then
			lastDropdown = now
			pcall(refreshDropdowns)
		end
	end
end)

-- Full cleanup hook for re-runs / shutdown
genv[KEY .. "_cleanup"] = function()
	pcall(cleanupEsp)
	pcall(function() setNoclip(false) end)
	pcall(function() setInfiniteJump(false) end)
	if noclipConn then pcall(function() noclipConn:Disconnect() end) noclipConn = nil end
	if infJumpConn then pcall(function() infJumpConn:Disconnect() end) infJumpConn = nil end
end

applyMovementLoop()

pcall(function()
	SN:Notify({ Title = "Parkour Reborn Assist", Content = tr("ready"), Duration = 4 })
end)

if not isAlive() then return end

-- Must be the last statement: callbacks may restore saved toggles immediately.
Window:LoadConfig()
