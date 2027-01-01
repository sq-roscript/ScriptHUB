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

-- Script Hub v2.5
-- Public builds must never contain credentials.
local HUB_VERSION = "2.5"
local TRACKER_URL = "http://127.0.0.1:8791/api/request"
local REPO_BASE = "https://raw.githubusercontent.com/sq-roscript/ScriptHUB/main/"

-- Public hub (in the GitHub repo) only exposes the six original builds.
-- tools/publish.mjs flips PUBLIC_ONLY to true for the public copy.
-- Every other script stays local and is loaded with readfile from ScriptHub/dist.
local PUBLIC_ONLY = true
local LOCAL_DIRS = {}
local PUBLIC_FILES = {
	["dist/catboy_assist.luau"] = true,
	["dist/chess_assist.luau"] = true,
	["dist/destroy_planets_assist.luau"] = true,
	["dist/paint_town_assist.luau"] = true,
	["dist/parkour_reborn_assist.luau"] = true,
	["dist/table_tennis_assist.luau"] = true,
}

local REGISTRY_ALL = {
	{
		placeId = 98440368952605,
		game = "Phonk Chess[New Pieces!]",
		scriptName = "Chess Assist Phonk",
		file = "dist/chess_assist.luau",
	},
	{
		placeId = 82236937626744,
		game = "Tame A CatBoy!",
		scriptName = "CatBoy Assist",
		file = "dist/catboy_assist.luau",
	},
	{
		placeId = 98104790311419,
		game = "Ugc (Table Tennis)",
		scriptName = "Table Tennis Assist",
		file = "dist/table_tennis_assist.luau",
	},
	{
		placeId = 77724489771924,
		game = "Paint a Town",
		scriptName = "Paint Town Assist",
		file = "dist/paint_town_assist.luau",
	},
	{
		placeId = 124818366084761,
		game = "Paint a Town - Theme Park",
		scriptName = "Paint Town Assist",
		file = "dist/paint_town_assist.luau",
	},
	{
		placeId = 77455314188256,
		game = "Destroy Planets for Powers!",
		scriptName = "Destroy Planets Assist",
		file = "dist/destroy_planets_assist.luau",
	},
	{
		placeId = 11639495622,
		game = "PARKOUR Reborn",
		scriptName = "Parkour Reborn Assist",
		file = "dist/parkour_reborn_assist.luau",
	},
	{
		placeId = 92696620593560,
		game = "Underwell [BETA]",
		scriptName = "Underwell Assist",
		file = "dist/underwell_assist.luau",
	},
	{
		placeId = 2753915549,
		game = "[FREE] Blox Fruits",
		scriptName = "Blox Fruits Assist",
		file = "dist/blox_fruits_assist.luau",
	},
	{
		placeId = 116748614576884,
		game = "Block Mayhem",
		scriptName = "Block Mayhem Assist",
		file = "dist/block_mayhem_assist.luau",
	},
	{
		placeId = 122112804166755,
		game = "AI Empire Tycoon [XMAS]",
		scriptName = "AI Empire Tycoon Assistant",
		file = "dist/ai_empire_tycoon_assist.luau",
	},
	{
		placeId = 102393510184784,
		game = "Pull a Seed",
		scriptName = "Pull a Seed Assistant",
		file = "dist/pull_a_seed_assist.luau",
	},
	{
		placeId = 127888232241302,
		game = "Anime Pixel Legends",
		scriptName = "Anime Pixel Legends Assistant",
		file = "dist/anime_pixel_legends_assist.luau",
	},
	{
		placeId = 107778070777162,
		game = "Steal An Egg",
		scriptName = "Steal An Egg Assistant",
		file = "dist/steal_an_egg_assist.luau",
	},
	{
		placeId = 79546208627805,
		game = "99 Nights in the Forest",
		scriptName = "99 Nights in the Forest Assistant",
		file = "dist/ninety_nine_nights_assist.luau",
	},
	{
		placeId = 86473586185495,
		game = "Chop a Tree and Grow an Egg",
		scriptName = "Chop a Tree & Grow an Egg Assistant",
		file = "dist/chop_tree_grow_egg_assist.luau",
	},
	{
		placeId = 109983668079237,
		game = "Steal a Brainrot",
		scriptName = "Steal a Brainrot Assist",
		file = "dist/steal_a_brainrot_assist.luau",
	},
	{
		placeId = 113191753203169,
		game = "CALAMITY",
		scriptName = "CALAMITY Assistant",
		file = "dist/calamity_assist.luau",
	},
	{
		placeId = 111608858745844,
		game = "Thrift Off!",
		scriptName = "Thrift Off! Assistant",
		file = "dist/thrift_off_assist.luau",
	},
	{
		placeId = 121864768012064,
		game = "Fish It!",
		scriptName = "Fish It! Assistant",
		file = "dist/fish_it_assist.luau",
	},
	{
		placeId = 101277003916102,
		game = "Hyper Realistic Ragdoll",
		scriptName = "Hyper Realistic Ragdoll Assist",
		file = "dist/hyper_ragdoll_assist.luau",
	},
	{
		placeId = 126884695634066,
		game = "Grow a Garden",
		scriptName = "Grow a Garden Assistant",
		file = "dist/grow_a_garden_assist.luau",
	},
	{
		placeId = 134649509355224,
		game = "Snipe For Animals",
		scriptName = "Snipe For Animals Assistant",
		file = "dist/snipe_for_animals_assist.luau",
	},
	{
		placeId = 133151378618377,
		game = "Steal an Anime Pack",
		scriptName = "Steal an Anime Pack Assistant",
		file = "dist/steal_anime_pack_assist.luau",
	},
	{
		placeId = 127962920034579,
		game = "THE BLEAK",
		scriptName = "THE BLEAK Assist",
		file = "dist/the_bleak_assist.luau",
	},
	{
		placeId = 123731982401408,
		game = "Half Ragdoll",
		scriptName = "Half Ragdoll Assistant",
		file = "dist/half_ragdoll_assist.luau",
	},
	{
		placeId = 132335197074703,
		game = "Giftsplosion",
		scriptName = "Giftsplosion Assistant",
		file = "dist/giftsplosion_assist.luau",
	},
-- Add more games here:
	-- { placeId = 0, game = "Game name", scriptName = "Script name", file = "dist/<name>.luau" },
}

local REGISTRY = {}
for _, entry in ipairs(REGISTRY_ALL) do
	if (not PUBLIC_ONLY) or PUBLIC_FILES[entry.file] then
		REGISTRY[#REGISTRY + 1] = entry
	end
end

local function readLocalScript(relPath)
	if type(readfile) ~= "function" then
		return nil
	end
	for _, dir in ipairs(LOCAL_DIRS) do
		local ok, data = pcall(function()
			return readfile(dir .. relPath)
		end)
		if ok and type(data) == "string" and #data > 0 then
			return data
		end
	end
	local ok, data = pcall(function()
		return readfile(relPath)
	end)
	if ok and type(data) == "string" and #data > 0 then
		return data
	end
	return nil
end

local function notify(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Script Hub",
			Text = tostring(text),
			Duration = 5,
		})
	end)
end

local function gameTitle()
	local ok, placeName = pcall(function()
		return game.PlaceName
	end)
	if ok and type(placeName) == "string" and placeName ~= "" then
		return placeName
	end
	local ok2, name = pcall(function()
		return game.Name
	end)
	if ok2 and type(name) == "string" and name ~= "" then
		return name
	end
	return "Unknown game"
end

local function collectRequestFunctions()
	local fns = {}
	local seen = {}
	local function add(fn)
		if type(fn) == "function" and not seen[fn] then
			seen[fn] = true
			table.insert(fns, fn)
		end
	end
	pcall(function()
		add(request)
		add(http_request)
		add(http_request_async)
	end)
	pcall(function()
		local envs = { _G }
		if type(getgenv) == "function" then
			local g = getgenv()
			if type(g) == "table" then
				table.insert(envs, g)
			end
		end
		for _, env in ipairs(envs) do
			if type(env) == "table" then
				add(env.request)
				add(env.http_request)
				if type(env.syn) == "table" then add(env.syn.request) end
				if type(env.http) == "table" then add(env.http.request) end
			end
		end
	end)
	pcall(function()
		if syn then add(syn.request) end
		if http and type(http) == "table" then add(http.request) end
	end)
	return fns
end

local function sendGameRequest(gameName)
	local fn = collectRequestFunctions()[1]
	if not fn then return false, "HTTP unavailable" end
	local ok, saved = pcall(function()
		local httpService = game:GetService("HttpService")
		local res = fn({
			Url = TRACKER_URL,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = httpService:JSONEncode({ game = gameName, placeId = tostring(game.PlaceId) }),
		})
		if type(res) ~= "table" or tonumber(res.StatusCode or res.Status or res.status) ~= 200 then
			return false
		end
		return httpService:JSONDecode(res.Body or res.body).ok == true
	end)
	if ok and saved then return true end
	return false, "Check the local tracker on this PC (port 8791)."
end

local function findEntry(placeId)
	for _, entry in ipairs(REGISTRY) do
		if entry.placeId == placeId then
			return entry
		end
	end
	return nil
end

local function loadEntry(entry)
	local ok, result = pcall(function()
		local source = nil
		if not PUBLIC_ONLY then
			source = readLocalScript(entry.file)
		end
		if not source then
			source = game:HttpGet(REPO_BASE .. entry.file)
		end
		local chunk, err = loadstring(source, "=" .. entry.scriptName)
		if not chunk then
			error("loadstring failed: " .. tostring(err), 0)
		end
		return chunk()
	end)
	if ok then
		return true, result
	end
	return false, result
end

local function showHub(entry, loadError)
	local ok, SN = pcall(function()
		return loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()
	end)
	if not ok or type(SN) ~= "table" then
		if entry then
			notify("Load failed: " .. tostring(loadError))
		else
			notify("No script for this game (PlaceId " .. tostring(game.PlaceId) .. ")")
		end
		return
	end

	local gameName = gameTitle()
	local Window = SN:CreateWindow({
		Title = "Script Hub",
		Subtitle = "v" .. HUB_VERSION .. " | " .. gameName,
		Size = UDim2.fromOffset(480, 430),
		Theme = "Dark",
		Accent = Color3.fromRGB(255, 176, 61),
	})
	local Tab = Window:CreateTab({ Name = "Hub", Icon = "layout-grid" })

	Tab:CreateSection("Current game")
	Tab:CreateParagraph({
		Title = "Detected",
		Content = gameName .. "  |  PlaceId " .. tostring(game.PlaceId),
	})

	if entry then
		Tab:CreateLabel({ Text = "Failed to load " .. entry.scriptName .. ": " .. tostring(loadError), Color = Color3.fromRGB(255, 99, 99) })
		Tab:CreateButton({
			Name = "Retry " .. entry.scriptName,
			Callback = function()
				local ok2, err2 = loadEntry(entry)
				if ok2 then
					Window:Destroy()
					notify("Loaded " .. entry.scriptName)
				else
					notify("Load failed: " .. tostring(err2))
				end
			end,
		})
	else
		Tab:CreateLabel("No script is registered for this game yet.")
		local requestState = "idle"
		local RequestBtn
		local function sendRequest()
			if requestState == "sending" or requestState == "sent" then
				return
			end
			requestState = "sending"
			if RequestBtn then
				pcall(function()
					RequestBtn:SetText("Sending request...")
					RequestBtn:SetDescription("Contacting your local tracker...")
				end)
			end
			local okSend, detail = sendGameRequest(gameName)
			if okSend then
				requestState = "sent"
				if RequestBtn then
					pcall(function()
						RequestBtn:SetText("Request saved")
						RequestBtn:SetDescription("Saved in your local tracker.")
						RequestBtn:SetLocked(true)
					end)
				end
				pcall(function()
					SN:Notify({ Title = "Script Hub", Content = "Request saved locally.", Duration = 4 })
				end)
				notify("Request saved locally.")
			else
				requestState = "idle"
				if RequestBtn then
					pcall(function()
						RequestBtn:SetText("Request this game")
						RequestBtn:SetDescription("Last try failed: " .. tostring(detail))
					end)
				end
				notify("Request failed: " .. tostring(detail))
			end
		end
		Tab:CreateSection("Request a script")
		RequestBtn = Tab:CreateButton({
			Name = "Request this game",
			Description = "Sends game name and PlaceId to your local tracker. It may forward the PlaceId to Discord.",
			Callback = function()
				task.spawn(sendRequest)
			end,
		})
	end

	Tab:CreateSection("Supported games")
	for _, e in ipairs(REGISTRY) do
		if entry and e.placeId == entry.placeId then
			Tab:CreateLabel(e.game .. "  -  " .. e.scriptName .. "  (this game)")
		else
			Tab:CreateLabel(e.game .. "  -  " .. e.scriptName)
		end
	end
end

local placeId = game.PlaceId
local entry = findEntry(placeId)

if entry then
	notify("Loading " .. entry.scriptName .. " ...")
	local ok, err = loadEntry(entry)
	if ok then
		notify("Loaded " .. entry.scriptName)
		return
	end
	showHub(entry, err)
else
	showHub(nil, nil)
end
