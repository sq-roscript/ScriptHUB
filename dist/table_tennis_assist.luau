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

--[[
  Auto-Parry für „Ugc“ Tischtennis – Practice / Free Practice UND Online-Duelle
  ------------------------------------------------------------------------------
  Das Skript übernimmt automatisch Aufschlag und Return. Es erkennt selbst,
  ob gerade ein Practice-Match gegen einen Bot oder ein Online-Duell läuft:

    • Practice (Free Practice): steuert den lokalen Court direkt über
      Motion-Events und startet nach Spielende mit „again“ neu.
    • Online-Duell (z. B. Quick Match / Ranked / privater Raum): liest die
      Server-Frames (Snapshot + Ballframe) und setzt die Paddel-Ziele über
      den normalen Maus-Pfad des Clients (60-Hz-Motion-Events mit echter
      Sequenznummer und Serverzeit). Nach Spielende wird nichts automatisch
      neu gestartet.

  Nutzung:
    1. Im Spiel ein Practice-Match oder ein Online-Duell betreten
       (das Skript kann auch im Lobby-Menü gestartet werden und wartet dann).
    2. Dieses Skript im Executor ausführen.
    3. Stoppen: getgenv().AutoParryStop()
       Danach sendet der normale Client wieder selbst und man hat die
       Maussteuerung sofort zurück.

  Einstellungen:
    Oben rechts erscheint ein kleines „AP“-Feld. Ein Klick oder F2 öffnet das
    Einstellungsfenster (verschiebbar, F2 schließt es wieder). Solange das
    Fenster offen ist, wird der Mauszeiger freigegeben, damit es auch im
    Match bedienbar ist. Schalter: Practice/Duell an/aus, Aufschlag, Return,
    Practice-Auto-Neustart; Regler für Ausholweg (swingBack) und
    Vorwärtsschwung (swingForward; beide zusammen ergeben Länge und Tempo).
    Returns gehen gerade zurück: Das Paddel setzt das seitliche Ziel früh
    und hält es fest, danach schwingt es nur noch nach vorn durch den Ball. Ist
    „Aufschlag automatisch“ oder „Return automatisch“ aus, übernimmt in diesen
    Situationen wieder die Maus. Die Werte liegen in getgenv().AutoParrySettings.

  Wichtig für Online-Duelle:
    Das Roblox-Fenster muss sichtbar und im Fokus bleiben. Ist es verdeckt
    oder minimiert, pausiert Roblox den Client (Render-/Motion-Schleife),
    während der Server das Duell weiterlaufen lässt – dann kann das Skript
    nicht auf Bälle reagieren. Meldungen und Fehler stehen in
    getgenv().AutoParryLog.

  Ball im Workspace: Workspace.CourtVisuals.Top (nur Anzeige).
  Die Trefferlogik nutzt den echten Simulationsball (Practice: Court-Tabelle,
  Duell: Server-Ballframe pos/vel/acc + landing-Flag).
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LP = Players.LocalPlayer

-- Paddel-Konstanten aus Tennis.lua
local NEUTRAL_U = 0
local NEUTRAL_D = 3.8      -- Paddel etwa in der Mitte der eigenen Hälfte
local BACK = 11            -- Abstand Grundlinie vom Netz (Tennis.back)
local SERVE_BACK_D = 1.55  -- Paddel hinter den Aufschlagpunkt (z ≈ 9.45)
local SERVE_HIT_D = 3.6    -- Vorwärtsschwung durch den Aufschlagpunkt (z ≈ 7.4)
local STEP = 1 / 60        -- gleicher Motion-Takt wie der echte Client

local DUEL_SERVE_HOLD = 0.08      -- Windup-Zeit beim Aufschlag im Duell
-- Rückgabe: Der Ziel-u-Wert wird früh und konstant gesetzt; der Vorwärtsschwung
-- ändert danach nur noch d. Das Spiel bewertet den Return über die letzte
-- Zieländerung (aimSide/aimForward): Δu = 0 hält den Ball gerade, ein großer
-- Δd-Schritt gibt ihm normale Länge und Tempo.
local RET_ALIGN = 0.075     -- Sekunden zwischen u-Ziel setzen und Vorwärtsschwung (> 50 ms Aim-Alter)
local RET_LAT_DUEL = 0.08   -- Vorlauf für Frame-/Zielübertragung im Online-Duell
local RET_WAIT_MIN = -1.0   -- tiefer wartet das Paddel nicht (dort bleibt u in Reichweite)
local RET_FWD_MIN = -2.0    -- tiefster Wert für den Vorwärtsschwung

local PHASES = {
  ready = true, flight = true, point = true, over = true, let = true,
  warmup = true, warmupDone = true, guide = true, drill = true,
  setBreak = true, intro = true,
}

local function isNum(v)
  return type(v) == "number" and v == v and math.abs(v) < 1000000
end

local function isVec3(v)
  return typeof(v) == "Vector3"
end

local function isBall(v)
  return type(v) == "table"
    and isNum(v.x) and isNum(v.y) and isNum(v.z)
    and isNum(v.vx) and isNum(v.vy) and isNum(v.vz)
end

local function isPaddles(v)
  return type(v) == "table" and type(v[1]) == "table" and type(v[-1]) == "table"
    and type(v[1].tu) == "number" and type(v[1].td) == "number"
end

-- Der Client-Controller (u660) ist eine Tabelle mit input/flush/advance und
-- applyStatus/applyFrame. In Practice ist zusätzlich court (mit practiceInput)
-- gesetzt, im Online-Duell ist court = nil.
local function findController()
  for _, v in ipairs(getgc(true)) do
    if type(v) == "table" and type(v.input) == "function" and type(v.flush) == "function"
      and type(v.advance) == "function" and type(v.applyFrame) == "function"
      and type(v.applyStatus) == "function" then
      return v
    end
  end
  return nil
end

-- Aktueller Snapshot (u656), letzter Ballframe (u657), Tennis-Modul (u658-Hand
-- etc.) aus den Upvalues von applyFrame lesen. Funktioniert in Practice und
-- im Online-Duell, weil beide denselben Client-Controller nutzen.
local function readWorld(ctl)
  local ok, vals = pcall(getupvalues, ctl.applyFrame)
  if not ok or type(vals) ~= "table" then return nil end

  local snap = vals[1]
  if not (type(snap) == "table" and type(snap.phase) == "string"
    and type(snap.serial) == "number" and type(snap.inCourt) == "boolean") then
    snap = nil
  end

  local frame = vals[2]
  if not (type(frame) == "table" and isVec3(frame.pos) and isVec3(frame.vel)) then
    frame = nil
  end

  local tennis = vals[5]
  if not (type(tennis) == "table" and type(tennis.mouseFrameTarget) == "function"
    and type(tennis.advanceHand) == "function") then
    tennis = nil
  end

  if not snap then
    for i = 1, #vals do
      local v = vals[i]
      if type(v) == "table" then
        if not snap and type(v.phase) == "string" and type(v.serial) == "number"
          and type(v.inCourt) == "boolean" then
          snap = v
        elseif not frame and isVec3(v.pos) and isVec3(v.vel) and type(v.ph) == "string" then
          frame = v
        elseif not tennis and type(v.mouseFrameTarget) == "function"
          and type(v.advanceHand) == "function" then
          tennis = v
        end
      end
    end
  end

  if not snap then return nil end
  return snap, frame, tennis
end

-- Practice-Zustand aus den Upvalues von CourtSession.tick lesen.
-- In diesem Spielstand: 18 = Ball, 19 = Paddel, 20 = Bounce-Zähler,
-- 21 = Aufschlag-flag, 22 = letzter Schläger (1 = wir, -1 = Bot), 23 = Rally-Länge.
local function readPracticeState(ctl)
  local tick = ctl.court and ctl.court.tick
  if type(tick) ~= "function" then return nil end
  local ok, vals = pcall(getupvalues, tick)
  if not ok or type(vals) ~= "table" then return nil end

  local ballIdx = 18
  if not isBall(vals[ballIdx]) then
    ballIdx = nil
    for i = 1, #vals do
      if isBall(vals[i]) then ballIdx = i; break end
    end
    if not ballIdx then return nil end
  end

  local ball = vals[ballIdx]
  local paddles = vals[ballIdx + 1]
  local bounce = vals[ballIdx + 2]
  local serveMode = vals[ballIdx + 3]
  local lastHitter = vals[ballIdx + 4]
  if not isPaddles(paddles) or type(bounce) ~= "number" or type(lastHitter) ~= "number" then
    return nil
  end

  local phase = vals[11]
  if type(phase) ~= "string" or not PHASES[phase] then
    phase = nil
    for i = 1, #vals do
      local v = vals[i]
      if type(v) == "string" and PHASES[v] then phase = v; break end
    end
    if not phase then return nil end
  end

  return {
    ball = ball,
    paddles = paddles,
    phase = phase,
    bounce = bounce,
    serveMode = serveMode == true,
    lastHitter = lastHitter,
  }
end

-- Alte Instanz beenden, falls das Skript erneut ausgeführt wird.
if type(getgenv().AutoParryStop) == "function" then
  pcall(getgenv().AutoParryStop)
end

-- Einstellungen (liegen in getgenv(), damit ein erneuter Start die
-- gewählten Werte im selben Executor-Spiel übernimmt).
local SETTINGS_DEFAULTS = {
  practiceEnabled = true,
  duelEnabled = true,
  autoServe = true,
  autoReturn = true,
  practiceAgain = true,
  swingBack = 0.75,
  swingForward = 1.0,
}
local SETTINGS_MIN = { swingBack = 0.4, swingForward = 0.6 }
local SETTINGS_MAX = { swingBack = 1.2, swingForward = 1.6 }
local previousSettings = getgenv().AutoParrySettings
local settings = {}
for key, default in pairs(SETTINGS_DEFAULTS) do
  local v = type(previousSettings) == "table" and previousSettings[key] or nil
  if type(default) == "boolean" then
    settings[key] = type(v) == "boolean" and v or default
  else
    settings[key] = type(v) == "number" and v == v
      and math.clamp(v, SETTINGS_MIN[key], SETTINGS_MAX[key]) or default
  end
end
getgenv().AutoParrySettings = settings

local log = {}
getgenv().AutoParryLog = log
local function L(msg)
  log[#log + 1] = string.format("%.2f %s", os.clock() % 1000, msg)
  if #log > 60 then table.remove(log, 1) end
end

local ctl = findController()
if not ctl then
  return "AutoParry: Spiel noch nicht geladen. Bitte im Spiel warten und erneut ausführen."
end
local snap0 = readWorld(ctl)
if not snap0 then
  return "AutoParry: Spielzustand nicht lesbar. Bitte im Spiel warten und erneut ausführen."
end
getgenv().__pong = ctl

local running = true
local conn = nil
local motionAcc = 0
local sendsSinceFlush = 0
local pendingFlush = false
local lastPhase = ""
local lastSerial = nil
local lastSeq = nil
local lastSimTick = nil
local lastErrLog = 0
local lastCourt = nil
local serveStage = 0
local serveAt = 0
local retStage = "idle"   -- "idle" | "wait" | "swing"
local retU = 0
local retDWait = 0
local retDFwd = 0
local retTrig = 0
local overAt = 0
local mode = "idle"        -- "practice" | "duel" | "idle"
local practicePaused = false
local duelPaused = false
local destroyUI = nil
local settingsUI = nil
local uiConns = {}
local uiPanelOpen = false
local uiMouseBefore = nil

-- Online-Duell: Paddel-Ziele über Tennis.mouseFrameTarget einspeisen.
-- Der echte Client ruft mouseFrameTarget jeden Render-Frame auf und setzt
-- damit u658.tu/td; advanceHand setzt u/d (Mausmodus) sofort auf das Ziel und
-- berechnet vu/vd. Anschließend sendet der Client wie gewohnt 60 Motion-Events
-- pro Sekunde mit eigener Sequenznummer und Serverzeit an den Server.
local onlineActive = false
local onlineDrive = true
local onlineTargetU, onlineTargetD = NEUTRAL_U, NEUTRAL_D
local hookInstalled = false
local hookTennis = nil
local hookOriginal = nil
local hookWrapped = nil
local lastFrameT = nil
local lastActiveAt = 0
local frameWarnAt = 0

local function restoreMouseHook()
  if hookInstalled and hookTennis and hookOriginal then
    pcall(function()
      if hookTennis.mouseFrameTarget == hookWrapped then
        hookTennis.mouseFrameTarget = hookOriginal
      end
    end)
  end
  hookInstalled = false
  hookTennis = nil
  hookOriginal = nil
  hookWrapped = nil
end

local function installMouseHook(tennis)
  if hookInstalled and hookTennis == tennis and type(tennis) == "table"
    and tennis.mouseFrameTarget == hookWrapped then
    return true
  end
  if hookInstalled then restoreMouseHook() end
  if type(tennis) ~= "table" or type(tennis.mouseFrameTarget) ~= "function" then
    return false
  end
  local original = tennis.mouseFrameTarget
  local function wrapped(hand, u, d, dt)
    if running and onlineActive and onlineDrive then
      return onlineTargetU, onlineTargetD
    end
    return original(hand, u, d, dt)
  end
  local ok = pcall(function()
    tennis.mouseFrameTarget = wrapped
  end)
  if not ok or tennis.mouseFrameTarget ~= wrapped then
    return false
  end
  hookInstalled = true
  hookTennis = tennis
  hookOriginal = original
  hookWrapped = wrapped
  return true
end

local function resetReturn()
  retStage = "idle"
end

local function resetStages(now)
  serveStage = 0
  serveAt = now
  resetReturn()
end

local function stopInternal(reason)
  if not running then return end
  running = false
  onlineActive = false
  getgenv().AutoParryRunning = false
  getgenv().AutoParryMode = "stopped"
  if conn then pcall(function() conn:Disconnect() end) end
  restoreMouseHook()
  if destroyUI then pcall(destroyUI) end
  if reason then L(reason) end
end

local function logOnceError(now, msg)
  if now - lastErrLog > 1 then
    lastErrLog = now
    L(msg)
  end
end

-- Practice: ein Motion-Event pro 1/60-s-Takt, mit seq = aktuelle Paddel-seq + 1.
-- Der echte Client sendet im selben Takt und erhöht seinen Zähler nur einmal
-- pro Takt. Dadurch liegt unser Event immer eine Nummer vor dem echten Event
-- (das echte Event mit gleicher seq wird vom Court ignoriert) und der
-- Vorsprung wächst nicht. Sobald wir aufhören zu senden, ist der echte
-- Zähler nach 1–2 Takten wieder vorn und die Maussteuerung greift.
local function sendPracticeMotion(state, u, d)
  u = math.clamp(u, -12, 12)
  d = math.clamp(d, -2, 10.5)
  local base = state.paddles[1].seq
  if type(base) ~= "number" then base = lastSeq or 0 end
  local seq = math.max(base, lastSeq or 0) + 1
  lastSeq = seq
  local ok, err = pcall(ctl.input, "motion", seq, u, d, false, 0, 0, true, 1, nil)
  pendingFlush = true
  if not ok then
    local msg = tostring(err)
    if not string.find(msg, "non-RobloxScript", 1, true) then
      logOnceError(os.clock(), "motion err: " .. msg)
    end
  end
end

-- Rückgabe: plant den Treffpunkt am Aufprall-Tick, setzt das seitliche Ziel
-- früh und hält es konstant und schwingt dann nur in d nach vorn durch den
-- Ball. bx/bz = Ballposition in Paddel-Koordinaten (bz = Abstand von der
-- Netzkante auf unserer Seite), vx/vz = Ballgeschwindigkeit (vz > 0 kommt auf
-- uns zu), ax/az = Beschleunigung (nur Duell), lead = Vorlauf der Zielübertragung.
local function driveReturn(bx, bz, vx, vz, ax, az, lead, swingBack, swingForward)
  local db = BACK - bz
  if retStage == "idle" then
    if vz <= 0.6 then
      return NEUTRAL_U, NEUTRAL_D
    end
    local tPlan = RET_ALIGN + lead
    local dTrig = db - vz * tPlan - 0.5 * az * tPlan * tPlan
    retTrig = dTrig
    retDWait = math.clamp(math.max(dTrig - swingBack, RET_WAIT_MIN), RET_WAIT_MIN, 10.5)
    retDFwd = math.clamp(dTrig + swingForward, RET_FWD_MIN, 10.5)
    retU = math.clamp(bx + vx * tPlan + 0.5 * ax * tPlan * tPlan, -12, 12)
    retStage = "wait"
    L(string.format("Return-Plan u=%.2f warten=%.2f schlagen=%.2f Ball=%.2f,%.2f vz=%.1f",
      retU, retDWait, retDFwd, bx, bz, vz))
  end
  if retStage == "wait" then
    if db <= retTrig then
      retStage = "swing"
      L(string.format("Return-Schwung u=%.2f d=%.2f Ball=%.2f,%.2f", retU, retDFwd, bx, bz))
      return retU, retDFwd
    end
    return retU, retDWait
  end
  return retU, retDFwd
end

-- ---------------------------------------------------------------- Practice --
local function tickPractice(now)
  if not settings.practiceEnabled then
    if not practicePaused then
      practicePaused = true
      resetStages(now)
      L("Practice deaktiviert – Pause")
    end
    return
  end
  if practicePaused then
    practicePaused = false
    lastPhase = ""
    lastSeq = nil
    resetStages(now)
    L("Practice aktiviert")
  end

  local state = readPracticeState(ctl)
  if not state then
    logOnceError(now, "Practice-Zustand nicht lesbar")
    return
  end

  local ball = state.ball
  local phase = state.phase
  local bounce = state.bounce
  local serveMode = state.serveMode
  local lastHitter = state.lastHitter

  if phase ~= lastPhase then
    L(string.format("Practice-Phase %s→%s Ball=%.2f,%.2f,%.2f Hitter=%s Bounce=%s",
      tostring(lastPhase), tostring(phase), ball.x, ball.y, ball.z,
      tostring(lastHitter), tostring(bounce)))
    lastPhase = phase
    resetStages(now)
  end

  local tu, td = NEUTRAL_U, NEUTRAL_D
  local drive = true

  if phase == "over" then
    serveStage = 0
    resetReturn()
    if settings.practiceAgain and now - overAt > 1.3 then
      overAt = now
      local ok, err = pcall(ctl.input, "again")
      if not ok then
        local msg = tostring(err)
        -- Bekannter, harmloser Executor-Fehler nach dem Neustart nicht loggen.
        if not string.find(msg, "non-RobloxScript", 1, true) then
          L("again err: " .. msg)
        end
      end
      pcall(ctl.flush)
      pendingFlush = false
      sendsSinceFlush = 0
      L("Neustart (again)")
    end

  elseif phase == "ready" then
    resetReturn()
    if lastHitter == 1 and settings.autoServe then
      -- Eigener Aufschlag: erst hinter den Ball, dann durch den Ball nach vorn.
      if serveStage == 0 then
        if now - serveAt > 0.2 then
          serveStage = 1
          serveAt = now
          L("Aufschlag ausholen")
        end
      end
      if serveStage == 1 then
        tu, td = ball.x, SERVE_BACK_D
        if now - serveAt > 0.05 then
          serveStage = 2
          serveAt = now
          L("Aufschlag schlagen")
        end
      elseif serveStage == 2 then
        tu, td = ball.x, SERVE_HIT_D
        if now - serveAt > 0.4 then
          serveStage = 0
          serveAt = now
          L("Aufschlag erneut versuchen")
        end
      end
    else
      serveStage = 0
      -- Kein Auto-Aufschlag: Maussteuerung übernimmt den Aufschlag.
      if lastHitter == 1 and not settings.autoServe then drive = false end
    end

  elseif phase == "flight" then
    serveStage = 0
    local required = serveMode and 2 or 1
    -- Kein Auto-Return: Maussteuerung übernimmt den Return.
    if lastHitter == -1 and not settings.autoReturn then drive = false end

    -- Nur zurückspielen, wenn der Ball auf unserer Seite aufgetippt ist
    -- (beim Aufschlag zweimal) und der Gegner zuletzt geschlagen hat.
    if drive and lastHitter == -1 and settings.autoReturn then
      local returnable = bounce >= required and ball.z > 1.2 and ball.z < 10.9
      if returnable and (retStage ~= "idle" or ball.vz > 0.6) then
        local wasWait = retStage == "wait"
        tu, td = driveReturn(ball.x, ball.z, ball.vx, ball.vz, 0, 0, 0,
          settings.swingBack, settings.swingForward)
        if wasWait and retStage == "swing" then
          -- Der Court begrenzt u auf die sichtbare Breite. Beim Sprung genau
          -- den Wert senden, den das Paddel schon hat, damit Δu = 0 bleibt.
          local hand = state.paddles and state.paddles[1]
          local handU = hand and hand.u
          if type(handU) == "number" and math.abs(handU - retU) > 0.05 then
            L(string.format("Return: u %.2f → Handwert %.2f (Reichweite)", retU, handU))
            retU = handU
            tu = retU
          end
        end
      else
        resetReturn()
      end
    else
      resetReturn()
    end
  else
    serveStage = 0
    resetReturn()
  end

  if not drive then
    serveStage = 0
    resetReturn()
    return
  end

  sendPracticeMotion(state, tu, td)
  sendsSinceFlush = sendsSinceFlush + 1
  if pendingFlush and sendsSinceFlush >= 3 then
    sendsSinceFlush = 0
    pendingFlush = false
    pcall(ctl.flush)
  end
end

-- ------------------------------------------------------------- Online-Duell --
local function tickDuel(now, snap, frame)
  if not settings.duelEnabled then
    serveStage = 0
    resetReturn()
    return
  end
  local side = snap.side
  local phase = snap.phase

  if snap.serial ~= lastSerial then
    lastSerial = snap.serial
    lastPhase = ""
    resetStages(now)
  end

  if phase ~= lastPhase then
    L(string.format("Duell-Phase %s→%s", tostring(lastPhase), tostring(phase)))
    lastPhase = phase
    resetStages(now)
  end

  -- Steuerung pro Phase: bei ausgeschaltetem Auto-Aufschlag/-Return oder
  -- pausiertem Duell geht das Paddel-Ziel wieder an den echten Maus-Pfad.
  local drive = true
  if phase == "ready" and snap.server == side and not settings.autoServe then
    drive = false
  elseif phase == "flight" and not settings.autoReturn then
    drive = false
  end
  if onlineDrive ~= drive then
    onlineDrive = drive
    resetStages(now)
    L(drive and "Duell: Automatik aktiv" or "Duell: manuelle Steuerung")
  end
  if not drive then
    onlineTargetU = NEUTRAL_U
    onlineTargetD = NEUTRAL_D
    return
  end

  local tu, td = NEUTRAL_U, NEUTRAL_D

  if phase == "ready" then
    resetReturn()
    if snap.server == side and settings.autoServe then
      -- Eigener Aufschlag im Duell: Marker liegt bei u=0, sobald das Paddel
      -- mit d <= 1.8 in der Mitte steht.
      if serveStage == 0 then
        if now - serveAt > 0.25 then
          serveStage = 1
          serveAt = now
          L("Duell: Aufschlag ausholen")
        end
      end
      if serveStage == 1 then
        tu, td = 0, SERVE_BACK_D
        if now - serveAt > DUEL_SERVE_HOLD then
          serveStage = 2
          serveAt = now
          L("Duell: Aufschlag schlagen")
        end
      elseif serveStage == 2 then
        tu, td = 0, SERVE_HIT_D
        if now - serveAt > 0.5 then
          serveStage = 0
          serveAt = now
          L("Duell: Aufschlag erneut versuchen")
        end
      end
    else
      serveStage = 0
    end

  elseif phase == "flight" then
    serveStage = 0
    local landing = type(frame.landing) == "number" and frame.landing or -1
    local tau = math.clamp(workspace:GetServerTimeNow() - frame.t, 0, 0.085)
    local acc = isVec3(frame.acc) and frame.acc or Vector3.zero
    local pos = frame.pos + frame.vel * tau + acc * (0.5 * tau * tau)
    local vel = frame.vel + acc * tau
    local zs = pos.Z * side                 -- Abstand auf unserer Seite
    local vzs = vel.Z * side                -- Geschwindigkeit Richtung uns
    local onOurSide = zs > 1.2 and zs < 10.9

    -- landing == 0 bedeutet: der Ball hat die nötigen Aufpraller (1 im Rally,
    -- 2 beim Aufschlag) auf unserer Seite hinter sich und darf gespielt werden.
    local returnable = settings.autoReturn and frame.ph == "flight"
      and landing == 0 and onOurSide and vzs > -2

    if returnable and (retStage ~= "idle" or vzs > 0.6) then
      tu, td = driveReturn(side * pos.X, zs, side * vel.X, vzs,
        side * acc.X, side * acc.Z, RET_LAT_DUEL,
        settings.swingBack, settings.swingForward)
    else
      resetReturn()
    end
  else
    serveStage = 0
    resetReturn()
  end

  onlineTargetU = tu
  onlineTargetD = td
end

-- -------------------------------------------------------------- Haupt-Tick --
local function tick(now)
  local snap, frame, tennis = readWorld(ctl)
  if not snap then
    logOnceError(now, "Zustand nicht lesbar")
    return
  end

  local inMatch = snap.inCourt == true and snap.side ~= 0 and PHASES[snap.phase] == true

  if not inMatch then
    if mode ~= "idle" then
      mode = "idle"
      onlineActive = false
      getgenv().AutoParryMode = "idle"
      lastCourt = nil
      lastPhase = ""
      lastSerial = nil
      lastSimTick = nil
      lastFrameT = nil
      practicePaused = false
      duelPaused = false
      resetStages(now)
      L("Kein aktives Match – warte auf Practice oder Duell")
    end
    return
  end

  local practiceMode = snap.bot == true and ctl.court ~= nil
    and type(ctl.court.practiceInput) == "function"
  local duelMode = snap.bot == false and ctl.court == nil

  if practiceMode then
    if ctl.court ~= lastCourt then
      -- Neuer Practice-Court: Sequenz und Stall-Erkennung zurücksetzen.
      lastCourt = ctl.court
      lastSeq = nil
      lastSimTick = nil
      lastPhase = ""
      resetStages(now)
    end
    if type(ctl.tick) == "number" then
      -- Wenn das Spielfenster verdeckt/minimiert ist, pausiert Roblox die
      -- Simulation (ctl.tick bleibt stehen). Dann nichts senden, damit kein
      -- seq-Vorsprung entsteht.
      if ctl.tick == lastSimTick then return end
      lastSimTick = ctl.tick
    end
    if mode ~= "practice" then
      mode = "practice"
      practicePaused = not settings.practiceEnabled
      onlineActive = false
      getgenv().AutoParryMode = "practice"
      lastPhase = ""
      resetStages(now)
      L("Modus: Practice")
    end
    tickPractice(now)
    return
  end

  if duelMode then
    if mode ~= "duel" then
      mode = "duel"
      lastCourt = nil
      lastPhase = ""
      lastSerial = nil
      lastFrameT = nil
      lastActiveAt = now
      frameWarnAt = 0
      duelPaused = not settings.duelEnabled
      onlineDrive = true
      resetStages(now)
      getgenv().AutoParryMode = "duel"
      if duelPaused then
        onlineActive = false
        L("Modus: Online-Duell (deaktiviert)")
        return
      end
      if not installMouseHook(tennis) then
        stopInternal("Duell gestoppt: Maus-Hook nicht verfügbar")
        return
      end
      L("Modus: Online-Duell (Server-Frames, Maus-Hook aktiv)")
    end
    if not settings.duelEnabled then
      if not duelPaused then
        duelPaused = true
        onlineActive = false
        resetStages(now)
        L("Duell deaktiviert – Pause")
      end
      return
    end
    if duelPaused then
      duelPaused = false
      lastActiveAt = now
      lastFrameT = nil
      lastPhase = ""
      resetStages(now)
      L("Duell aktiviert")
    end
    if not hookInstalled then
      if not installMouseHook(tennis) then
        stopInternal("Duell gestoppt: Maus-Hook nicht verfügbar")
        return
      end
      L("Duell: Maus-Hook aktiv")
    end
    onlineActive = true

    if not frame or type(frame.t) ~= "number" or frame.t == lastFrameT then
      -- Keine neuen Server-Frames: im Duell heißt das fast immer, dass das
      -- Roblox-Fenster verdeckt/minimiert ist und der Client pausiert.
      if snap.phase ~= "over" and now - lastActiveAt > 1.5 and now - frameWarnAt > 5 then
        frameWarnAt = now
        L("Duell: keine neuen Server-Frames – Roblox-Fenster sichtbar/fokussiert halten")
      end
      return
    end
    if now - lastActiveAt > 0.25 then
      -- Nach einer Pause (z. B. verdecktes Fenster) sauber neu beginnen.
      lastPhase = ""
      resetStages(now)
      L("Duell: Fortsetzung nach Pause")
    end
    lastActiveAt = now
    lastFrameT = frame.t

    tickDuel(now, snap, frame)
    return
  end

  -- Übergangszustand (z. B. Statuswechsel): nichts steuern.
  onlineActive = false
end

conn = RunService.Heartbeat:Connect(function(dt)
  if not running then return end
  motionAcc = motionAcc + math.clamp(dt, 0.0001, 0.1)
  if motionAcc < STEP then return end
  motionAcc = motionAcc % STEP
  local ok, err = pcall(tick, os.clock())
  if not ok and running then
    logOnceError(os.clock(), "Fehler: " .. tostring(err))
  end
end)

getgenv().AutoParryRunning = true
getgenv().AutoParryMode = "idle"

getgenv().AutoParryStop = function()
  stopInternal("gestoppt")
end

-- -------------------------------------------------------- Einstellungs-UI --
destroyUI = function()
  for _, c in ipairs(uiConns) do
    pcall(function() c:Disconnect() end)
  end
  table.clear(uiConns)
  if uiPanelOpen then
    uiPanelOpen = false
    local prev = uiMouseBefore
    uiMouseBefore = nil
    pcall(function()
      local UIS = game:GetService("UserInputService")
      UIS.MouseBehavior = prev or Enum.MouseBehavior.Default
    end)
  end
  if settingsUI then
    pcall(function() settingsUI:Destroy() end)
    settingsUI = nil
  end
  getgenv().AutoParryUI = nil
end

local function createSettingsUI()
  local okPG, playerGui = pcall(function()
    return LP:WaitForChild("PlayerGui", 5)
  end)
  if not okPG or not playerGui then return end
  local old = playerGui:FindFirstChild("AutoParrySettings")
  if old then old:Destroy() end
  local UserInputService = game:GetService("UserInputService")

  local C_BG = Color3.fromRGB(17, 21, 27)
  local C_PANEL = Color3.fromRGB(23, 28, 36)
  local C_ROW = Color3.fromRGB(33, 40, 51)
  local C_ACCENT = Color3.fromRGB(72, 224, 166)
  local C_OFF = Color3.fromRGB(62, 72, 86)
  local C_TEXT = Color3.fromRGB(240, 244, 248)
  local C_MUTED = Color3.fromRGB(140, 152, 168)
  local C_DANGER = Color3.fromRGB(198, 72, 72)

  local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props) do obj[k] = v end
    if parent then obj.Parent = parent end
    return obj
  end
  local function corner(obj, px)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, px)
    c.Parent = obj
  end
  local function circle(obj)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = obj
  end

  local gui = new("ScreenGui", {
    Name = "AutoParrySettings",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
    IgnoreGuiInset = false,
  }, playerGui)
  settingsUI = gui
  getgenv().AutoParryUI = gui

  local icon = new("TextButton", {
    Name = "Toggle",
    Size = UDim2.fromOffset(46, 46),
    Position = UDim2.new(1, -76, 0, 58),
    BackgroundColor3 = C_BG,
    Text = "AP",
    TextColor3 = C_ACCENT,
    Font = Enum.Font.GothamBold,
    TextSize = 18,
    AutoButtonColor = true,
    BorderSizePixel = 0,
    ZIndex = 30,
  }, gui)
  corner(icon, 12)
  local iconStroke = Instance.new("UIStroke")
  iconStroke.Color = C_ACCENT
  iconStroke.Thickness = 1.5
  iconStroke.Transparency = 0.3
  iconStroke.Parent = icon

  local panel = new("Frame", {
    Name = "Panel",
    Size = UDim2.fromOffset(344, 420),
    Position = UDim2.new(1, -360, 0, 112),
    BackgroundColor3 = C_PANEL,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 20,
  }, gui)
  corner(panel, 14)
  local panelStroke = Instance.new("UIStroke")
  panelStroke.Color = Color3.fromRGB(50, 60, 74)
  panelStroke.Thickness = 1
  panelStroke.Parent = panel

  local title = new("Frame", {
    Name = "TitleBar",
    Size = UDim2.new(1, 0, 0, 40),
    BackgroundColor3 = C_BG,
    BorderSizePixel = 0,
    ZIndex = 21,
  }, panel)
  corner(title, 14)
  new("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(14, 0),
    Size = UDim2.new(1, -56, 1, 0),
    Text = "AutoParry Einstellungen · F2",
    TextColor3 = C_TEXT,
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 22,
  }, title)
  local close = new("TextButton", {
    Size = UDim2.fromOffset(28, 24),
    Position = UDim2.new(1, -36, 0, 8),
    BackgroundColor3 = C_ROW,
    Text = "×",
    TextColor3 = C_TEXT,
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    BorderSizePixel = 0,
    AutoButtonColor = true,
    ZIndex = 22,
  }, title)
  corner(close, 7)
  local function setPanelVisible(v)
    if not v and not uiPanelOpen then
      panel.Visible = false
      return
    end
    panel.Visible = v
    if v == uiPanelOpen then return end
    uiPanelOpen = v
    if v then
      uiMouseBefore = UserInputService.MouseBehavior
      pcall(function()
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = true
      end)
    else
      local prev = uiMouseBefore
      uiMouseBefore = nil
      pcall(function()
        UserInputService.MouseBehavior = prev or Enum.MouseBehavior.Default
      end)
    end
  end
  close.Activated:Connect(function() setPanelVisible(false) end)
  icon.Activated:Connect(function() setPanelVisible(not uiPanelOpen) end)
  uiConns[#uiConns + 1] = UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.F2 then
      setPanelVisible(not uiPanelOpen)
    end
  end)

  local refreshers = {}

  local function makeToggle(y, label, key)
    local row = new("Frame", {
      Size = UDim2.new(1, -28, 0, 34),
      Position = UDim2.fromOffset(14, y),
      BackgroundColor3 = C_ROW,
      BorderSizePixel = 0,
    }, panel)
    corner(row, 8)
    new("TextLabel", {
      BackgroundTransparency = 1,
      Position = UDim2.fromOffset(12, 0),
      Size = UDim2.new(1, -86, 1, 0),
      Text = label,
      TextColor3 = C_TEXT,
      Font = Enum.Font.GothamMedium,
      TextSize = 14,
      TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local btn = new("TextButton", {
      Size = UDim2.fromOffset(58, 24),
      Position = UDim2.new(1, -66, 0.5, -12),
      BackgroundColor3 = C_ACCENT,
      Text = "AN",
      TextColor3 = C_BG,
      Font = Enum.Font.GothamBold,
      TextSize = 12,
      BorderSizePixel = 0,
      AutoButtonColor = true,
    }, row)
    corner(btn, 7)
    local function refresh()
      local on = settings[key] == true
      btn.BackgroundColor3 = on and C_ACCENT or C_OFF
      btn.Text = on and "AN" or "AUS"
      btn.TextColor3 = on and C_BG or C_TEXT
    end
    btn.Activated:Connect(function()
      settings[key] = not settings[key]
      refresh()
    end)
    refreshers[#refreshers + 1] = refresh
    refresh()
  end

  local function makeSlider(y, label, key, minV, maxV)
    new("TextLabel", {
      BackgroundTransparency = 1,
      Position = UDim2.fromOffset(16, y),
      Size = UDim2.new(1, -106, 0, 20),
      Text = label,
      TextColor3 = C_TEXT,
      Font = Enum.Font.GothamMedium,
      TextSize = 13,
      TextXAlignment = Enum.TextXAlignment.Left,
      TextTruncate = Enum.TextTruncate.AtEnd,
    }, panel)
    local valLbl = new("TextLabel", {
      BackgroundTransparency = 1,
      Position = UDim2.new(1, -90, 0, y),
      Size = UDim2.fromOffset(74, 20),
      Text = "",
      TextColor3 = C_ACCENT,
      Font = Enum.Font.GothamBold,
      TextSize = 13,
      TextXAlignment = Enum.TextXAlignment.Right,
    }, panel)
    local track = new("Frame", {
      Position = UDim2.fromOffset(16, y + 26),
      Size = UDim2.new(1, -32, 0, 10),
      BackgroundColor3 = C_ROW,
      BorderSizePixel = 0,
      Active = true,
    }, panel)
    corner(track, 5)
    local fill = new("Frame", {
      Size = UDim2.fromOffset(0, 10),
      BackgroundColor3 = C_ACCENT,
      BorderSizePixel = 0,
    }, track)
    corner(fill, 5)
    local knob = new("Frame", {
      Size = UDim2.fromOffset(16, 16),
      AnchorPoint = Vector2.new(0.5, 0.5),
      Position = UDim2.new(0, 0, 0.5, 0),
      BackgroundColor3 = C_TEXT,
      BorderSizePixel = 0,
      ZIndex = 2,
    }, track)
    circle(knob)
    local function refresh()
      local a = math.clamp((settings[key] - minV) / (maxV - minV), 0, 1)
      fill.Size = UDim2.new(a, 0, 0, 10)
      knob.Position = UDim2.new(a, 0, 0.5, 0)
      valLbl.Text = string.format("%.2f", settings[key])
    end
    local sliding = false
    local function setFromX(x)
      local a = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
      local raw = minV + a * (maxV - minV)
      settings[key] = math.clamp(math.floor(raw * 100 + 0.5) / 100, minV, maxV)
      refresh()
    end
    track.InputBegan:Connect(function(input)
      if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        sliding = true
        setFromX(input.Position.X)
      end
    end)
    uiConns[#uiConns + 1] = UserInputService.InputChanged:Connect(function(input)
      if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        setFromX(input.Position.X)
      end
    end)
    uiConns[#uiConns + 1] = UserInputService.InputEnded:Connect(function(input)
      if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        sliding = false
      end
    end)
    refreshers[#refreshers + 1] = refresh
    refresh()
  end

  makeToggle(48, "Practice aktiv", "practiceEnabled")
  makeToggle(86, "Duell aktiv", "duelEnabled")
  makeToggle(124, "Aufschlag automatisch", "autoServe")
  makeToggle(162, "Return automatisch", "autoReturn")
  makeToggle(200, "Practice: Auto-Neustart", "practiceAgain")
  makeSlider(246, "Ausholweg (hinter Treffpunkt)", "swingBack", SETTINGS_MIN.swingBack, SETTINGS_MAX.swingBack)
  makeSlider(296, "Vorwärtsschwung (Tempo)", "swingForward", SETTINGS_MIN.swingForward, SETTINGS_MAX.swingForward)

  local statusLbl = new("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(16, 348),
    Size = UDim2.new(1, -32, 0, 18),
    Text = "Status: …",
    TextColor3 = C_MUTED,
    Font = Enum.Font.GothamMedium,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
  }, panel)

  local resetBtn = new("TextButton", {
    Size = UDim2.fromOffset(112, 32),
    Position = UDim2.fromOffset(14, 374),
    BackgroundColor3 = C_ROW,
    Text = "Standard",
    TextColor3 = C_TEXT,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    BorderSizePixel = 0,
    AutoButtonColor = true,
  }, panel)
  corner(resetBtn, 8)
  resetBtn.Activated:Connect(function()
    for key, default in pairs(SETTINGS_DEFAULTS) do settings[key] = default end
    for _, fn in ipairs(refreshers) do fn() end
  end)

  local stopBtn = new("TextButton", {
    Size = UDim2.fromOffset(196, 32),
    Position = UDim2.fromOffset(134, 374),
    BackgroundColor3 = C_DANGER,
    Text = "Skript stoppen",
    TextColor3 = C_TEXT,
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    BorderSizePixel = 0,
    AutoButtonColor = true,
  }, panel)
  corner(stopBtn, 8)
  stopBtn.Activated:Connect(function()
    if type(getgenv().AutoParryStop) == "function" then
      task.defer(getgenv().AutoParryStop)
    end
  end)

  -- Fenster am Titel ziehen, Position auf den sichtbaren Bereich begrenzen
  local dragging = false
  local dragStartMouse, dragStartAbs
  title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
      or input.UserInputType == Enum.UserInputType.Touch then
      dragging = true
      dragStartMouse = input.Position
      dragStartAbs = panel.AbsolutePosition
    end
  end)
  uiConns[#uiConns + 1] = UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
      or input.UserInputType == Enum.UserInputType.Touch) then
      local d = input.Position - dragStartMouse
      local cam = workspace.CurrentCamera
      local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
      local maxX = math.max(0, vp.X - panel.AbsoluteSize.X)
      local maxY = math.max(0, vp.Y - panel.AbsoluteSize.Y)
      local nx = math.clamp(dragStartAbs.X + d.X, 0, maxX)
      local ny = math.clamp(dragStartAbs.Y + d.Y, 0, maxY)
      panel.Position = UDim2.fromOffset(nx, ny)
    end
  end)
  uiConns[#uiConns + 1] = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
      or input.UserInputType == Enum.UserInputType.Touch then
      dragging = false
    end
  end)

  local lastStatus = ""
  local function refreshStatus()
    if not settingsUI or settingsUI.Parent == nil then return end
    if uiPanelOpen then
      -- Im Match sperrt das Spiel sonst den Mauszeiger; solange das Panel
      -- offen ist, bleibt er für die Bedienung frei.
      if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
        pcall(function() UserInputService.MouseBehavior = Enum.MouseBehavior.Default end)
      end
      if not UserInputService.MouseIconEnabled then
        pcall(function() UserInputService.MouseIconEnabled = true end)
      end
    end
    local txt
    if not running then
      txt = "Gestoppt"
    elseif mode == "practice" then
      txt = settings.practiceEnabled and "Läuft: Practice" or "Pause: Practice aus"
    elseif mode == "duel" then
      txt = settings.duelEnabled and "Läuft: Online-Duell" or "Pause: Duell aus"
    else
      txt = "Bereit – warte auf Match"
    end
    if txt ~= lastStatus then
      lastStatus = txt
      statusLbl.Text = "Status: " .. txt
    end
  end
  refreshStatus()
  uiConns[#uiConns + 1] = RunService.Heartbeat:Connect(refreshStatus)
end

local okUI, errUI = pcall(createSettingsUI)
if not okUI then
  L("UI nicht verfügbar: " .. tostring(errUI))
end

local startMode = "idle"
if snap0.inCourt and snap0.bot == true then
  startMode = "practice"
elseif snap0.inCourt and snap0.bot == false and snap0.side ~= 0 then
  startMode = "duel"
end
L("gestartet (Phase " .. tostring(snap0.phase) .. ", Startmodus " .. startMode .. ")")

if startMode == "practice" then
  return "AutoParry läuft (Practice – Aufschlag, Return, Neustart)"
elseif startMode == "duel" then
  return "AutoParry läuft (Online-Duell – Aufschlag und Return)"
else
  return "AutoParry geladen – warte auf Practice oder Online-Duell"
end
