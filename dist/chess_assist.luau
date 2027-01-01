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

-- Chess Assist for Phonk Chess (Roblox)
-- Live best-move arrows on the board + small settings UI.
-- Engine: built-in Lua chess search (iterative deepening, PVS, transposition
-- table, killers/history, check extensions, quiescence), Lua 5.1 compatible.
-- Overlay: ScreenGui frames (works in executors without the Drawing library).

-- cleanup from a previous run of this script
if getgenv and getgenv().ChessAssistCleanup then
	pcall(getgenv().ChessAssistCleanup)
end

-- run token: an older copy of this script stops its loop when a new copy starts
local runToken = {}
if getgenv then
	getgenv().ChessAssistRun = runToken
end
local function isAlive()
	if not getgenv then return true end
	return getgenv().ChessAssistRun == runToken
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

-- remove old overlays / probe helpers
local function purgeOld()
	local roots = { PG }
	local okh, hui = pcall(function() return gethui and gethui() or nil end)
	if okh and hui then table.insert(roots, hui) end
	local okc, cg = pcall(function() return game:GetService("CoreGui") end)
	if okc and cg then table.insert(roots, cg) end
	for _, root in ipairs(roots) do
		local ok, kids = pcall(function() return root:GetChildren() end)
		if ok then
			for _, c in ipairs(kids) do
				if c.Name == "ChessAssistOverlay" then
					pcall(function() c:Destroy() end)
				end
			end
		end
	end
end
purgeOld()

-- optional hidden debug holder: created only when getgenv().ChessAssistDebug is true
local dbgGui = nil
if getgenv and getgenv().ChessAssistDebug then
	dbgGui = PG:FindFirstChild("ChessAssistDebug")
	if not dbgGui then
		dbgGui = Instance.new("ScreenGui")
		dbgGui.Name = "ChessAssistDebug"
		dbgGui.ResetOnSpawn = false
		dbgGui.Enabled = false
		dbgGui.Parent = PG
	end
end

-- =========================================================================
-- Chess engine (0..63 board, 0 = a1, 63 = h8; white = 1..6, black = 9..14)
-- =========================================================================
local C_WHITE, C_BLACK = 0, 1
local PROMOS = { 5, 4, 3, 2 } -- queen, rook, bishop, knight
local MATE = 100000
local NODE_LIMIT = 300000

local MAT = { 100, 320, 330, 500, 900, 0 }

-- piece-square tables, white view, a1 first
local PST = {
	[1] = { -- pawn
		  0,  0,  0,  0,  0,  0,  0,  0,
		  5, 10, 10,-20,-20, 10, 10,  5,
		  5, -5,-10,  0,  0,-10, -5,  5,
		  0,  0,  0, 20, 20,  0,  0,  0,
		  5,  5, 10, 25, 25, 10,  5,  5,
		 10, 10, 20, 30, 30, 20, 10, 10,
		 50, 50, 50, 50, 50, 50, 50, 50,
		  0,  0,  0,  0,  0,  0,  0,  0,
	},
	[2] = { -- knight
		-50,-40,-30,-30,-30,-30,-40,-50,
		-40,-20,  0,  5,  5,  0,-20,-40,
		-30,  5, 10, 15, 15, 10,  5,-30,
		-30,  0, 15, 20, 20, 15,  0,-30,
		-30,  5, 15, 20, 20, 15,  5,-30,
		-30,  0, 10, 15, 15, 10,  0,-30,
		-40,-20,  0,  0,  0,  0,-20,-40,
		-50,-40,-30,-30,-30,-30,-40,-50,
	},
	[3] = { -- bishop
		-20,-10,-10,-10,-10,-10,-10,-20,
		-10,  5,  0,  0,  0,  0,  5,-10,
		-10, 10, 10, 10, 10, 10, 10,-10,
		-10,  0, 10, 10, 10, 10,  0,-10,
		-10,  5,  5, 10, 10,  5,  5,-10,
		-10,  0,  5, 10, 10,  5,  0,-10,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-20,-10,-10,-10,-10,-10,-10,-20,
	},
	[4] = { -- rook
		  0,  0,  0,  5,  5,  0,  0,  0,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		  5, 10, 10, 10, 10, 10, 10,  5,
		  0,  0,  0,  0,  0,  0,  0,  0,
	},
	[5] = { -- queen
		-20,-10,-10, -5, -5,-10,-10,-20,
		-10,  0,  5,  0,  0,  0,  0,-10,
		-10,  5,  5,  5,  5,  5,  0,-10,
		  0,  0,  5,  5,  5,  5,  0, -5,
		 -5,  0,  5,  5,  5,  5,  0, -5,
		-10,  0,  5,  5,  5,  5,  0,-10,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-20,-10,-10, -5, -5,-10,-10,-20,
	},
	[6] = { -- king (middlegame)
		 20, 30, 10,  0,  0, 10, 30, 20,
		 20, 20,  0,  0,  0,  0, 20, 20,
		-10,-20,-20,-20,-20,-20,-20,-10,
		-20,-30,-30,-40,-40,-30,-30,-20,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
	},
}

-- king table for the endgame, a1 first
local KING_END = {
	-50,-30,-30,-30,-30,-30,-30,-50,
	-30,-30,  0,  0,  0,  0,-30,-30,
	-30,-10, 20, 30, 30, 20,-10,-30,
	-30,-10, 30, 40, 40, 30,-10,-30,
	-30,-10, 30, 40, 40, 30,-10,-30,
	-30,-10, 20, 30, 30, 20,-10,-30,
	-30,-20,-10,  0,  0,-10,-20,-30,
	-50,-40,-30,-20,-20,-30,-40,-50,
}

local function pType(p) return p % 8 end
local function pColor(p) return p >= 8 and 1 or 0 end

-- move encoding with plain numbers: from + to*64 + promo*4096 + flag*32768
-- flag: 1 = en passant, 2 = castle, 4 = double pawn push
local function enc(f, t, promo, flag)
	return f + t * 64 + (promo or 0) * 4096 + (flag or 0) * 32768
end
local function mFrom(m) return m % 64 end
local function mTo(m) return math.floor(m / 64) % 64 end
local function mPromo(m) return math.floor(m / 4096) % 8 end
local function mFlag(m) return math.floor(m / 32768) % 8 end
local function mirrorSq(sq) return (sq % 8) + (7 - math.floor(sq / 8)) * 8 end
local function hasBit(v, b) return math.floor(v / b) % 2 == 1 end
local function clearBit(v, b)
	if math.floor(v / b) % 2 == 1 then return v - b end
	return v
end

local NMOVES, KMOVES = {}, {}
local BISHOP_DIRS = { {1,1}, {1,-1}, {-1,1}, {-1,-1} }
local ROOK_DIRS = { {1,0}, {-1,0}, {0,1}, {0,-1} }
local QUEEN_DIRS = { {1,1}, {1,-1}, {-1,1}, {-1,-1}, {1,0}, {-1,0}, {0,1}, {0,-1} }

for i = 0, 63 do
	local f, r = i % 8, math.floor(i / 8)
	NMOVES[i] = {}
	for _, d in ipairs({ {1,2}, {2,1}, {2,-1}, {1,-2}, {-1,-2}, {-2,-1}, {-2,1}, {-1,2} }) do
		local nf, nr = f + d[1], r + d[2]
		if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 then
			table.insert(NMOVES[i], nr * 8 + nf)
		end
	end
	KMOVES[i] = {}
	for _, d in ipairs({ {1,0}, {1,1}, {0,1}, {-1,1}, {-1,0}, {-1,-1}, {0,-1}, {1,-1} }) do
		local nf, nr = f + d[1], r + d[2]
		if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 then
			table.insert(KMOVES[i], nr * 8 + nf)
		end
	end
end

local function sqIndex(s)
	return (s:byte(2) - 49) * 8 + (s:byte(1) - 97)
end

local function sqName(i)
	return string.char(97 + (i % 8)) .. tostring(math.floor(i / 8) + 1)
end

-- arrow list: best move first, then the next best candidates (no duplicates)
local function buildArrowList(best, bestScore, lines, maxN)
	local out = {}
	if not best then return out end
	out[1] = { from = sqName(mFrom(best)), to = sqName(mTo(best)), sc = bestScore or 0, rank = 1 }
	-- dedupe by from/to so promotion choices do not draw the same arrow twice
	local function key(m) return mFrom(m) + mTo(m) * 64 end
	local seen = { [key(best)] = true }
	for i = 1, #(lines or {}) do
		if #out >= maxN then break end
		local ln = lines[i]
		local k = key(ln.m)
		if not seen[k] then
			seen[k] = true
			out[#out + 1] = { from = sqName(mFrom(ln.m)), to = sqName(mTo(ln.m)), sc = ln.sc, rank = #out + 1 }
		end
	end
	return out
end

-- =========================================================================
-- Zobrist hashing (additive, no bitwise ops) for the transposition table
-- =========================================================================
local HASHMOD = 281474976710656 -- 2^48
local Z, ZCASTLE, ZEP = {}, {}, {}
local ZSIDE
do
	local seed = 20240607
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		local a = seed
		seed = (seed * 1103515245 + 12345) % 2147483648
		return (a * 32768 + math.floor(seed / 65536)) % HASHMOD
	end
	for p = 0, 14 do
		if p % 8 ~= 0 then
			Z[p] = {}
			for sq = 0, 63 do Z[p][sq] = rnd() end
		end
	end
	ZSIDE = rnd()
	for c = 0, 15 do ZCASTLE[c] = rnd() end
	for sq = 0, 63 do ZEP[sq] = rnd() end
end

local function hashPos(b, st)
	local h = 0
	for sq = 0, 63 do
		local p = b[sq]
		if p ~= 0 then h = h + Z[p][sq] end
	end
	if st.side == C_BLACK then h = h + ZSIDE end
	h = h + ZCASTLE[st.castle]
	if st.ep >= 0 then h = h + ZEP[st.ep] end
	return h % HASHMOD
end

local function attacked(b, sq, by)
	local f, r = sq % 8, math.floor(sq / 8)
	-- pawns
	local pr = by == C_WHITE and (r - 1) or (r + 1)
	if pr >= 0 and pr < 8 then
		local pp = by == C_WHITE and 1 or 9
		if f > 0 and b[pr * 8 + f - 1] == pp then return true end
		if f < 7 and b[pr * 8 + f + 1] == pp then return true end
	end
	-- knights
	local kn = by == C_WHITE and 2 or 10
	for _, t in ipairs(NMOVES[sq]) do
		if b[t] == kn then return true end
	end
	-- king
	local kg = by == C_WHITE and 6 or 14
	for _, t in ipairs(KMOVES[sq]) do
		if b[t] == kg then return true end
	end
	-- bishops / queens
	local bp = by == C_WHITE and 3 or 11
	local qp = by == C_WHITE and 5 or 13
	for _, d in ipairs(BISHOP_DIRS) do
		local nf, nr = f + d[1], r + d[2]
		while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
			local p = b[nr * 8 + nf]
			if p ~= 0 then
				if p == bp or p == qp then return true end
				break
			end
			nf = nf + d[1]
			nr = nr + d[2]
		end
	end
	-- rooks / queens
	local rp = by == C_WHITE and 4 or 12
	for _, d in ipairs(ROOK_DIRS) do
		local nf, nr = f + d[1], r + d[2]
		while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
			local p = b[nr * 8 + nf]
			if p ~= 0 then
				if p == rp or p == qp then return true end
				break
			end
			nf = nf + d[1]
			nr = nr + d[2]
		end
	end
	return false
end

local function kingSq(b, color, st)
	if st then
		local k = (color == C_WHITE) and st.wk or st.bk
		if k and k >= 0 and k < 64 and b[k] == (color == C_WHITE and 6 or 14) then
			return k
		end
	end
	local kp = color == C_WHITE and 6 or 14
	for i = 0, 63 do
		if b[i] == kp then return i end
	end
	return -1
end

local function inCheck(b, color, st)
	local k = kingSq(b, color, st)
	if k < 0 then return false end
	return attacked(b, k, 1 - color)
end

local function genMoves(b, side, st)
	local out = {}
	local dir = side == C_WHITE and 1 or -1
	local startRank = side == C_WHITE and 1 or 6
	local promoRank = side == C_WHITE and 7 or 0
	for sq = 0, 63 do
		local p = b[sq]
		if p ~= 0 and pColor(p) == side then
			local t = p % 8
			if t == 1 then
				-- pawn pushes
				local one = sq + dir * 8
				if one >= 0 and one <= 63 and b[one] == 0 then
					if math.floor(one / 8) == promoRank then
						for _, pr in ipairs(PROMOS) do out[#out + 1] = enc(sq, one, pr, 0) end
					else
						out[#out + 1] = enc(sq, one, 0, 0)
						local two = sq + dir * 16
						if math.floor(sq / 8) == startRank and b[two] == 0 then
							out[#out + 1] = enc(sq, two, 0, 4)
						end
					end
				end
				-- pawn captures
				local nf0 = sq % 8
				local nr = math.floor(sq / 8) + dir
				if nr >= 0 and nr < 8 then
					for _, df in ipairs({ -1, 1 }) do
						local nf = nf0 + df
						if nf >= 0 and nf < 8 then
							local tsq = nr * 8 + nf
							local q = b[tsq]
							if q ~= 0 and pColor(q) ~= side then
								if nr == promoRank then
									for _, pr in ipairs(PROMOS) do out[#out + 1] = enc(sq, tsq, pr, 0) end
								else
									out[#out + 1] = enc(sq, tsq, 0, 0)
								end
							elseif q == 0 and tsq == st.ep then
								out[#out + 1] = enc(sq, tsq, 0, 1)
							end
						end
					end
				end
			elseif t == 2 or t == 6 then
				local tbl = (t == 2) and NMOVES or KMOVES
				for _, tsq in ipairs(tbl[sq]) do
					local q = b[tsq]
					if q == 0 or pColor(q) ~= side then
						out[#out + 1] = enc(sq, tsq, 0, 0)
					end
				end
			else
				local dirs
				if t == 3 then dirs = BISHOP_DIRS
				elseif t == 4 then dirs = ROOK_DIRS
				else dirs = QUEEN_DIRS end
				local f0, r0 = sq % 8, math.floor(sq / 8)
				for _, d in ipairs(dirs) do
					local nf, nr = f0 + d[1], r0 + d[2]
					while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
						local tsq = nr * 8 + nf
						local q = b[tsq]
						if q == 0 then
							out[#out + 1] = enc(sq, tsq, 0, 0)
						else
							if pColor(q) ~= side then
								out[#out + 1] = enc(sq, tsq, 0, 0)
							end
							break
						end
						nf = nf + d[1]
						nr = nr + d[2]
					end
				end
			end
		end
	end
	-- castling
	if side == C_WHITE then
		if b[4] == 6 then
			if hasBit(st.castle, 1) and b[5] == 0 and b[6] == 0 and b[7] == 4
				and not attacked(b, 4, C_BLACK) and not attacked(b, 5, C_BLACK) and not attacked(b, 6, C_BLACK) then
				out[#out + 1] = enc(4, 6, 0, 2)
			end
			if hasBit(st.castle, 2) and b[1] == 0 and b[2] == 0 and b[3] == 0 and b[0] == 4
				and not attacked(b, 4, C_BLACK) and not attacked(b, 3, C_BLACK) and not attacked(b, 2, C_BLACK) then
				out[#out + 1] = enc(4, 2, 0, 2)
			end
		end
	else
		if b[60] == 14 then
			if hasBit(st.castle, 4) and b[61] == 0 and b[62] == 0 and b[63] == 12
				and not attacked(b, 60, C_WHITE) and not attacked(b, 61, C_WHITE) and not attacked(b, 62, C_WHITE) then
				out[#out + 1] = enc(60, 62, 0, 2)
			end
			if hasBit(st.castle, 8) and b[57] == 0 and b[58] == 0 and b[59] == 0 and b[56] == 12
				and not attacked(b, 60, C_WHITE) and not attacked(b, 59, C_WHITE) and not attacked(b, 58, C_WHITE) then
				out[#out + 1] = enc(60, 58, 0, 2)
			end
		end
	end
	return out
end

local function makeMove(b, m, st)
	local from = mFrom(m)
	local to = mTo(m)
	local promo = mPromo(m)
	local flag = mFlag(m)
	local p = b[from]
	local side = pColor(p)
	local u = {
		m = m, cap = b[to], ep = st.ep, castle = st.castle,
		wk = st.wk, bk = st.bk, h = st.h,
	}

	-- castling rights
	local c = st.castle
	if p == 6 then c = clearBit(clearBit(c, 1), 2)
	elseif p == 14 then c = clearBit(clearBit(c, 4), 8)
	elseif p == 4 then
		if from == 0 then c = clearBit(c, 2) elseif from == 7 then c = clearBit(c, 1) end
	elseif p == 12 then
		if from == 56 then c = clearBit(c, 8) elseif from == 63 then c = clearBit(c, 4) end
	end
	local cap = b[to]
	if cap == 4 then
		if to == 0 then c = clearBit(c, 2) elseif to == 7 then c = clearBit(c, 1) end
	elseif cap == 12 then
		if to == 56 then c = clearBit(c, 8) elseif to == 63 then c = clearBit(c, 4) end
	end
	st.castle = c

	-- hash: remove old side/ep/castle parts
	local h = st.h
	if u.ep >= 0 then h = h - ZEP[u.ep] end
	h = h - ZCASTLE[u.castle]
	if side == C_BLACK then h = h - ZSIDE end
	h = h - Z[p][from]

	-- en passant capture removes the pawn behind the target square
	if flag == 1 then
		local capsq = side == C_WHITE and (to - 8) or (to + 8)
		u.epCap = capsq
		u.epCapPiece = b[capsq]
		h = h - Z[b[capsq]][capsq]
		b[capsq] = 0
	elseif u.cap ~= 0 then
		h = h - Z[u.cap][to]
	end

	b[from] = 0
	if promo ~= 0 then
		local np = promo + (side == C_WHITE and 0 or 8)
		b[to] = np
		h = h + Z[np][to]
	else
		b[to] = p
		h = h + Z[p][to]
	end

	-- castling: move rook too
	if flag == 2 then
		local rp = side == C_WHITE and 4 or 12
		if side == C_WHITE then
			if to == 6 then u.rf, u.rt = 7, 5 else u.rf, u.rt = 0, 3 end
		else
			if to == 62 then u.rf, u.rt = 63, 61 else u.rf, u.rt = 56, 59 end
		end
		b[u.rf], b[u.rt] = 0, rp
		h = h - Z[rp][u.rf] + Z[rp][u.rt]
	end

	if p == 6 then st.wk = to elseif p == 14 then st.bk = to end

	if flag == 4 then
		st.ep = math.floor((from + to) / 2)
	else
		st.ep = -1
	end
	st.side = 1 - side

	-- hash: add new side/ep/castle parts
	h = h + ZCASTLE[st.castle]
	if st.ep >= 0 then h = h + ZEP[st.ep] end
	if st.side == C_BLACK then h = h + ZSIDE end
	st.h = h % HASHMOD
	return u
end

local function unmakeMove(b, st, u)
	local m = u.m
	local from = mFrom(m)
	local to = mTo(m)
	local promo = mPromo(m)
	local flag = mFlag(m)
	local moved = b[to]
	if promo ~= 0 then
		moved = (moved >= 8) and 9 or 1
	end
	b[from] = moved
	if flag == 1 then
		b[to] = 0
		b[u.epCap] = u.epCapPiece
	elseif flag == 2 then
		b[to] = 0
		b[u.rf] = b[u.rt]
		b[u.rt] = 0
	else
		b[to] = u.cap
	end
	st.ep = u.ep
	st.castle = u.castle
	st.side = 1 - st.side
	st.wk = u.wk
	st.bk = u.bk
	st.h = u.h
end

-- =========================================================================
-- Evaluation: material + piece-square tables + pawn structure + bishop pair
-- + rook files + king safety (middlegame/endgame table). White view.
-- =========================================================================
-- EWT = lowest white pawn rank per file (9 = none): a black pawn is passed
-- when no white pawn on its or a neighbouring file stands below it (EWT >= r).
-- EBT = highest black pawn rank per file (-1 = none): a white pawn is passed
-- when no black pawn on its or a neighbouring file stands above it (EBT <= r).
local EWF, EBF, EWT, EBT = {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}, {9,9,9,9,9,9,9,9}, {-1,-1,-1,-1,-1,-1,-1,-1}
local PAWN_PASS = { [4] = 12, [5] = 24, [6] = 40, [7] = 65 }

local function evaluate(b)
	for f = 1, 8 do
		EWF[f] = 0
		EBF[f] = 0
		EWT[f] = 9
		EBT[f] = -1
	end
	local npm, wb, bb = 0, 0, 0
	for sq = 0, 63 do
		local p = b[sq]
		if p ~= 0 then
			local t = p % 8
			if t == 1 then
				local r = math.floor(sq / 8)
				local f = sq % 8 + 1
				if p < 8 then
					EWF[f] = EWF[f] + 1
					if r < EWT[f] then EWT[f] = r end
				else
					EBF[f] = EBF[f] + 1
					if r > EBT[f] then EBT[f] = r end
				end
			elseif t == 3 then
				if p < 8 then wb = wb + 1 else bb = bb + 1 end
				npm = npm + MAT[t]
			elseif t ~= 6 then
				npm = npm + MAT[t]
			end
		end
	end
	local kt = (npm <= 1300) and KING_END or PST[6]
	local score = 0
	for sq = 0, 63 do
		local p = b[sq]
		if p ~= 0 then
			local t = p % 8
			if p < 8 then
				score = score + PST[t][sq + 1]
				if t == 6 then
					score = score + kt[sq + 1]
				else
					score = score + MAT[t]
					if t == 1 then
						local r = math.floor(sq / 8)
						local pp = PAWN_PASS[r]
						if pp then
							local f = sq % 8 + 1
							if EBT[f] <= r and (f == 1 or EBT[f - 1] <= r) and (f == 8 or EBT[f + 1] <= r) then
								score = score + pp
							end
						end
					elseif t == 4 then
						local f = sq % 8 + 1
						if EWF[f] == 0 then
							if EBF[f] == 0 then score = score + 14 else score = score + 7 end
						end
					end
				end
			else
				local ms = mirrorSq(sq)
				score = score - PST[t][ms + 1]
				if t == 6 then
					score = score - kt[ms + 1]
				else
					score = score - MAT[t]
					if t == 1 then
						local r = math.floor(sq / 8)
						local pp = PAWN_PASS[7 - r]
						if pp then
							local f = sq % 8 + 1
							if EWT[f] >= r and (f == 1 or EWT[f - 1] >= r) and (f == 8 or EWT[f + 1] >= r) then
								score = score - pp
							end
						end
					elseif t == 4 then
						local f = sq % 8 + 1
						if EBF[f] == 0 then
							if EWF[f] == 0 then score = score - 14 else score = score - 7 end
						end
					end
				end
			end
		end
	end
	-- pawn structure: doubled and isolated pawns
	for f = 1, 8 do
		local w = EWF[f]
		if w > 0 then
			if w > 1 then score = score - 10 * (w - 1) end
			if (f == 1 or EWF[f - 1] == 0) and (f == 8 or EWF[f + 1] == 0) then
				score = score - 14 * w
			end
		end
		local bl = EBF[f]
		if bl > 0 then
			if bl > 1 then score = score + 10 * (bl - 1) end
			if (f == 1 or EBF[f - 1] == 0) and (f == 8 or EBF[f + 1] == 0) then
				score = score + 14 * bl
			end
		end
	end
	if wb >= 2 then score = score + 28 end
	if bb >= 2 then score = score - 28 end
	return score
end

-- =========================================================================
-- Search: iterative deepening, PVS, transposition table, killers, history
-- =========================================================================
local TTSIZE = 65536
local TTKEY, TTDEPTH, TTSCORE, TTFLAG, TTMOVE = {}, {}, {}, {}, {}
for i = 1, TTSIZE do
	TTKEY[i] = 0
	TTDEPTH[i] = 0
	TTSCORE[i] = 0
	TTFLAG[i] = 0
	TTMOVE[i] = 0
end

local KILL1, KILL2, HIST = {}, {}, {}
for i = 1, 64 do KILL1[i] = 0 KILL2[i] = 0 end
for i = 1, 4096 do HIST[i] = 0 end

local searchNodes = 0
local searchDeadline = 0
local searchAborted = false
local searchAlive = nil
local EXT_BUDGET = 4

local function tickNode()
	searchNodes = searchNodes + 1
	if searchNodes % 1200 == 0 then
		if searchNodes >= NODE_LIMIT or os.clock() > searchDeadline or (searchAlive and not searchAlive()) then
			searchAborted = true
		end
		task.wait()
	end
end

-- insertion sort, highest score first; scores are computed once per move
local function sortByScore(moves, scores)
	for i = 2, #moves do
		local mv, sc = moves[i], scores[i]
		local j = i - 1
		while j >= 1 and scores[j] < sc do
			moves[j + 1] = moves[j]
			scores[j + 1] = scores[j]
			j = j - 1
		end
		moves[j + 1] = mv
		scores[j + 1] = sc
	end
end

local function scoreMoves(b, moves, scores, ttMove, k1, k2)
	for i = 1, #moves do
		local m = moves[i]
		local s
		if m == ttMove then
			s = 1000000
		else
			local from = m % 64
			local to = math.floor(m / 64) % 64
			local victim = b[to]
			local flag = math.floor(m / 32768) % 8
			local promo = math.floor(m / 4096) % 8
			if victim ~= 0 then
				s = 100000 + MAT[victim % 8] * 10 - MAT[b[from] % 8]
			elseif flag == 1 then
				s = 100100
			else
				s = 0
			end
			if promo ~= 0 then s = s + 90000 + MAT[promo] end
			if s == 0 then
				if m == k1 then
					s = 80000
				elseif m == k2 then
					s = 79000
				else
					local hv = HIST[from * 64 + to + 1]
					if hv > 70000 then hv = 70000 end
					s = hv
				end
			end
		end
		scores[i] = s
	end
end

local search, qsearch

qsearch = function(b, st, alpha, beta, ply)
	tickNode()
	if searchAborted then return 0 end
	local side = st.side
	local inChk = inCheck(b, side, st)
	local stand = 0
	if not inChk then
		stand = evaluate(b) * (side == C_WHITE and 1 or -1)
		if stand >= beta then return stand end
		if stand > alpha then alpha = stand end
	end
	local moves = genMoves(b, side, st)
	local caps, scs = {}, {}
	for i = 1, #moves do
		local m = moves[i]
		local to = math.floor(m / 64) % 64
		local victim = b[to]
		local flag = math.floor(m / 32768) % 8
		local promo = math.floor(m / 4096) % 8
		-- when in check every legal move is tried (evasions, no stand-pat)
		if inChk or victim ~= 0 or flag == 1 or promo ~= 0 then
			local s
			if victim ~= 0 then
				s = 100000 + MAT[victim % 8] * 10 - MAT[b[m % 64] % 8]
			elseif flag == 1 then
				s = 100100
			else
				s = 0
			end
			if promo ~= 0 then s = s + 90000 + MAT[promo] end
			-- delta pruning: a capture that cannot reach alpha is skipped
			if not inChk then
				local gain = (victim ~= 0 and MAT[victim % 8] or 0) + (promo ~= 0 and MAT[promo] or 0)
				if stand + gain + 130 < alpha then s = -1 end
			end
			caps[#caps + 1] = m
			scs[#scs + 1] = s
		end
	end
	sortByScore(caps, scs)
	local legal = 0
	for i = 1, #caps do
		if scs[i] >= 0 then
			local m = caps[i]
			local u = makeMove(b, m, st)
			if not inCheck(b, side, st) then
				legal = legal + 1
				local sc = -qsearch(b, st, -beta, -alpha, ply + 1)
				unmakeMove(b, st, u)
				if searchAborted then return 0 end
				if sc >= beta then return sc end
				if sc > alpha then alpha = sc end
			else
				unmakeMove(b, st, u)
			end
		end
	end
	if inChk and legal == 0 then return -MATE + ply end
	return alpha
end

search = function(b, st, depth, alpha, beta, ply, ext)
	tickNode()
	if searchAborted then return 0 end
	local side = st.side
	local inChk = inCheck(b, side, st)
	-- check extension with a small budget per line
	if inChk and ext > 0 and ply < 40 then
		depth = depth + 1
		ext = ext - 1
	end
	if depth <= 0 then
		return qsearch(b, st, alpha, beta, ply)
	end
	local alphaOrig = alpha
	local ttMove = 0
	local idx = (st.h % TTSIZE) + 1
	if TTFLAG[idx] ~= 0 and TTKEY[idx] == st.h then
		ttMove = TTMOVE[idx]
		if TTDEPTH[idx] >= depth then
			local sc = TTSCORE[idx]
			if sc > MATE - 1000 then
				sc = sc - ply
			elseif sc < -MATE + 1000 then
				sc = sc + ply
			end
			local fl = TTFLAG[idx]
			if fl == 1 then return sc end
			if fl == 2 and sc >= beta then return sc end
			if fl == 3 and sc <= alpha then return sc end
		end
	end
	local moves = genMoves(b, side, st)
	local scores = {}
	scoreMoves(b, moves, scores, ttMove, KILL1[ply + 1], KILL2[ply + 1])
	sortByScore(moves, scores)
	local legal = 0
	local best = -MATE * 2
	local bestMove = 0
	for i = 1, #moves do
		local m = moves[i]
		local u = makeMove(b, m, st)
		if not inCheck(b, side, st) then
			legal = legal + 1
			local sc
			if legal == 1 then
				sc = -search(b, st, depth - 1, -beta, -alpha, ply + 1, ext)
			else
				sc = -search(b, st, depth - 1, -alpha - 1, -alpha, ply + 1, ext)
				if sc > alpha and sc < beta then
					sc = -search(b, st, depth - 1, -beta, -alpha, ply + 1, ext)
				end
			end
			unmakeMove(b, st, u)
			if searchAborted then return 0 end
			if sc > best then
				best = sc
				bestMove = m
				if sc > alpha then
					alpha = sc
					if alpha >= beta then
						if b[mTo(m)] == 0 and mFlag(m) == 0 and mPromo(m) == 0 then
							if KILL1[ply + 1] ~= m then
								KILL2[ply + 1] = KILL1[ply + 1]
								KILL1[ply + 1] = m
							end
							local hi = mFrom(m) * 64 + mTo(m) + 1
							local hv = HIST[hi] + depth * depth
							if hv > 70000 then hv = 70000 end
							HIST[hi] = hv
						end
						break
					end
				end
			end
		else
			unmakeMove(b, st, u)
		end
	end
	if legal == 0 then
		if inChk then return -MATE + ply end
		return 0
	end
	-- store in transposition table (mate scores are stored relative to the node)
	local flag, store = 1, best
	if best <= alphaOrig then
		flag = 3
	elseif best >= beta then
		flag = 2
	end
	if store > MATE - 1000 then
		store = store + ply
	elseif store < -MATE + 1000 then
		store = store - ply
	end
	if TTFLAG[idx] == 0 or TTKEY[idx] ~= st.h or TTDEPTH[idx] <= depth then
		TTKEY[idx] = st.h
		TTDEPTH[idx] = depth
		TTSCORE[idx] = store
		TTFLAG[idx] = flag
		TTMOVE[idx] = bestMove
	end
	return best
end

local function newState(b, side, ep, castle)
	local st = { side = side, ep = ep or -1, castle = castle or 0 }
	st.wk = kingSq(b, C_WHITE)
	st.bk = kingSq(b, C_BLACK)
	st.h = hashPos(b, st)
	return st
end

local function findBestMove(b0, side, castle, ep, thinkMs, maxDepth, alive)
	local b = {}
	for i = 0, 63 do b[i] = b0[i] end
	local st = newState(b, side, ep, castle)
	searchNodes = 0
	searchAborted = false
	searchAlive = alive
	searchDeadline = os.clock() + (thinkMs / 1000)
	for i = 1, 64 do KILL1[i] = 0 KILL2[i] = 0 end
	for i = 1, 4096 do HIST[i] = math.floor(HIST[i] / 2) end

	local moves = genMoves(b, side, st)
	local scores = {}
	scoreMoves(b, moves, scores, 0, 0, 0)
	sortByScore(moves, scores)
	local legal = {}
	for i = 1, #moves do
		local m = moves[i]
		local u = makeMove(b, m, st)
		if not inCheck(b, side, st) then legal[#legal + 1] = m end
		unmakeMove(b, st, u)
	end
	if #legal == 0 then return nil, 0, 0, {}, 0 end

	local bestMove = legal[1]
	local bestScore = 0
	local reached = 0
	local bestLines = {}
	local prev = {}
	for depth = 1, maxDepth do
		local alpha = -MATE * 2
		local localBest, localScore = nil, -MATE * 2
		local depthLines = {}
		for i = 1, #legal do
			local m = legal[i]
			local u = makeMove(b, m, st)
			local sc
			if i == 1 then
				sc = -search(b, st, depth - 1, -MATE * 2, MATE * 2, 1, EXT_BUDGET)
			else
				sc = -search(b, st, depth - 1, -alpha - 1, -alpha, 1, EXT_BUDGET)
				if sc > alpha then
					sc = -search(b, st, depth - 1, -MATE * 2, -alpha, 1, EXT_BUDGET)
				end
			end
			unmakeMove(b, st, u)
			if searchAborted then break end
			depthLines[#depthLines + 1] = { m = m, sc = sc }
			if localBest == nil or sc > localScore then
				localBest = m
				localScore = sc
			end
			if sc > alpha then alpha = sc end
		end
		if searchAborted then break end
		if localBest then
			bestMove = localBest
			bestScore = localScore
			reached = depth
			bestLines = depthLines
			prev = {}
			for i = 1, #depthLines do prev[depthLines[i].m] = depthLines[i].sc end
			-- next iteration starts with the best moves of this one
			table.sort(legal, function(x, y)
				local sx, sy = prev[x], prev[y]
				if sx and sy then return sx > sy end
				return sx ~= nil
			end)
		end
		if math.abs(bestScore) > MATE - 200 then break end
		if os.clock() > searchDeadline then break end
	end
	table.sort(bestLines, function(x, y) return x.sc > y.sc end)
	return bestMove, bestScore, reached, bestLines, searchNodes
end

-- =========================================================================
-- Board reading (Phonk Chess GUI)
-- =========================================================================
local function findBoard()
	local fs = PG:FindFirstChild("ForkStudy")
	if not fs then return nil, nil, nil end
	local bd = fs:FindFirstChild("Backdrop")
	local stage = bd and bd:FindFirstChild("Stage")
	local board = stage and stage:FindFirstChild("Board")
	return board, stage, fs
end

local PIECE_MAP = { p = 1, n = 2, b = 3, r = 4, q = 5, k = 6 }

local function scanBoard(board)
	-- Piece labels keep their original names but are moved to the current square.
	-- The real square is found by matching each piece's center to the named square
	-- frames a1..h8, so a flipped (black view) or resized board still reads right.
	local b = {}
	for i = 0, 63 do b[i] = 0 end
	local count = 0
	local squares = {}
	for _, c in ipairs(board:GetChildren()) do
		if c:IsA("GuiObject") and c.Name:match("^[a-h][1-8]$") then
			local p, s = c.AbsolutePosition, c.AbsoluteSize
			if s.X > 20 and s.Y > 20 then
				squares[#squares + 1] = { idx = sqIndex(c.Name), cx = p.X + s.X / 2, cy = p.Y + s.Y / 2, half = s.X / 2 }
			end
		end
	end
	if #squares < 64 then return b, 0 end
	for _, c in ipairs(board:GetChildren()) do
		if c.Visible and c:IsA("ImageLabel") then
			local _, col, pc = c.Name:match("^([a-h][1-8])_([wb])([pnbrqk])$")
			if col then
				local pos = c.AbsolutePosition
				local px = pos.X + c.AbsoluteSize.X / 2
				local py = pos.Y + c.AbsoluteSize.Y / 2
				local bestIdx, bestD, bestHalf = nil, 1e9, 60
				for _, s in ipairs(squares) do
					local d = math.abs(px - s.cx) + math.abs(py - s.cy)
					if d < bestD then bestD = d bestIdx = s.idx bestHalf = s.half end
				end
				if bestIdx and bestD <= bestHalf then
					b[bestIdx] = PIECE_MAP[pc] + (col == "b" and 8 or 0)
					count = count + 1
				end
			end
		end
	end
	return b, count
end

-- a usable snapshot needs exactly one king per side
local function boardSane(b)
	local wk, bk = 0, 0
	for i = 0, 63 do
		if b[i] == 6 then wk = wk + 1 elseif b[i] == 14 then bk = bk + 1 end
	end
	return wk == 1 and bk == 1
end

local function boardSig(b)
	local parts = {}
	for i = 0, 63 do parts[i + 1] = tostring(b[i]) end
	return table.concat(parts, ",")
end

local INITIAL = {}
for i = 0, 63 do INITIAL[i] = 0 end
INITIAL[0], INITIAL[1], INITIAL[2], INITIAL[3], INITIAL[4], INITIAL[5], INITIAL[6], INITIAL[7] = 4, 2, 3, 5, 6, 3, 2, 4
for i = 8, 15 do INITIAL[i] = 1 end
for i = 48, 55 do INITIAL[i] = 9 end
INITIAL[56], INITIAL[57], INITIAL[58], INITIAL[59], INITIAL[60], INITIAL[61], INITIAL[62], INITIAL[63] = 12, 10, 11, 13, 14, 11, 10, 12
local INITIAL_SIG = boardSig(INITIAL)

local function readHeading(stage)
	local h = stage and stage:FindFirstChild("Heading")
	if not h then return nil, nil, false end
	local colorText, yourMove, otherMove, over = nil, false, false, false
	for _, c in ipairs(h:GetDescendants()) do
		if c:IsA("TextLabel") and c.Visible and c.Text ~= "" then
			local l = c.Text:lower()
			if l:find("you're white", 1, true) or l:find("you are white", 1, true) or l:find("you’re white", 1, true) then
				colorText = 0
			elseif l:find("you're black", 1, true) or l:find("you are black", 1, true) or l:find("you’re black", 1, true) then
				colorText = 1
			end
			if l:find("checkmate", 1, true) or l:find("you win", 1, true) or l:find("you lose", 1, true) or l:find("you lost", 1, true) or l:find("game over", 1, true) or l:find("stalemate", 1, true) or l:find("rematch", 1, true) or l:find("draw", 1, true) then
				over = true
			end
			if l:find("your move", 1, true) then
				yourMove = true
			elseif l:find("move", 1, true) or l:find("thinking", 1, true) or l:find("wait", 1, true) or l:find("turn", 1, true) or l:find("opponent", 1, true) then
				otherMove = true
			end
		end
	end
	local turn = nil
	if yourMove then turn = true
	elseif otherMove then turn = false end
	return colorText, turn, over
end

-- =========================================================================
-- Overlay (ScreenGui frames, parented into gethui/CoreGui/PlayerGui)
-- =========================================================================
local overlay = nil
local overlayErr = ""
local ARROW_COLORS = { Color3.fromRGB(0, 255, 150), Color3.fromRGB(90, 170, 255), Color3.fromRGB(190, 120, 255) }

local function buildOverlay()
	if overlay then return overlay end
	local ok, res = pcall(function()
		local parent = nil
		local okh, hui = pcall(function() return gethui and gethui() or nil end)
		if okh and hui then parent = hui end
		if not parent then
			local okc, cg = pcall(function() return game:GetService("CoreGui") end)
			if okc and cg then parent = cg end
		end
		if not parent then parent = PG end
		local sg = Instance.new("ScreenGui")
		sg.Name = "ChessAssistOverlay"
		sg.IgnoreGuiInset = true
		sg.DisplayOrder = 99999
		sg.ResetOnSpawn = false
		local function mkFrame(color, trans, name)
			local f = Instance.new("Frame")
			f.Name = name or "A"
			f.BackgroundColor3 = color
			f.BackgroundTransparency = trans
			f.BorderSizePixel = 0
			f.Active = false
			f.Visible = false
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Parent = sg
			return f
		end
		local function mkSquare(color, name)
			local f = mkFrame(color, 0.52, name)
			f.AnchorPoint = Vector2.new(0, 0)
			local st = Instance.new("UIStroke")
			st.Color = color
			st.Thickness = 3
			st.Transparency = 0.05
			st.Parent = f
			return f
		end
		local g = {
			gui = sg,
			sqFrom = mkSquare(Color3.fromRGB(0, 230, 140), "From"),
			sqTo = mkSquare(Color3.fromRGB(255, 210, 60), "To"),
			arrows = {},
		}
		for i = 1, 3 do
			local trans = (i == 1) and 0.06 or 0.35
			g.arrows[i] = {
				shaft = mkFrame(ARROW_COLORS[i], trans, "Shaft" .. i),
				head = mkFrame(ARROW_COLORS[i], trans, "Head" .. i),
			}
		end
		-- drop leftovers of an earlier run so only one overlay exists
		local okk, kids = pcall(function() return parent:GetChildren() end)
		if okk then
			for _, c in ipairs(kids) do
				if c.Name == "ChessAssistOverlay" then pcall(function() c:Destroy() end) end
			end
		end
		local okp, errp = pcall(function() sg.Parent = parent end)
		if not okp then
			local okp2, errp2 = pcall(function() sg.Parent = PG end)
			if not okp2 then
				error("parent failed: " .. tostring(errp) .. " / " .. tostring(errp2))
			end
		end
		return g
	end)
	if ok then
		overlay = res
	else
		overlayErr = tostring(res)
	end
	return overlay
end

local arrowOn = false
local arrowList = {}

local function hideArrows()
	if not overlay then return end
	pcall(function()
		overlay.sqFrom.Visible = false
		overlay.sqTo.Visible = false
	end)
	for i = 1, 3 do
		pcall(function()
			overlay.arrows[i].shaft.Visible = false
			overlay.arrows[i].head.Visible = false
		end)
	end
end

-- The game's ScreenGui has IgnoreGuiInset = true, but its own origin sits at
-- (0, -topbarHeight) in AbsolutePosition (e.g. 0,-58). Child AbsolutePosition values
-- include that shift, while our gethui overlay draws at raw offsets. So add the
-- opposite of the game ScreenGui origin to land exactly on its squares.
local function boardOffset(fs)
	local ox, oy = 0, 0
	if fs then
		local ok, p = pcall(function() return fs.AbsolutePosition end)
		if ok and p then
			ox = -p.X
			oy = -p.Y
		end
	end
	return ox, oy
end

local function squareRect(board, sq, ox, oy)
	local sf = board:FindFirstChild(sq)
	if sf and sf:IsA("GuiObject") then
		local pos, size = sf.AbsolutePosition, sf.AbsoluteSize
		return pos.X + ox, pos.Y + oy, size.X, size.Y
	end
	return nil
end

local function renderArrows()
	local g = overlay or buildOverlay()
	if not g then return end
	if not arrowOn or #arrowList == 0 then
		hideArrows()
		return
	end
	local board, _, fsg = findBoard()
	if not board then hideArrows() return end
	local ox, oy = boardOffset(fsg)

	local firstDrawn = false
	for idx = 1, 3 do
		local item = arrowList[idx]
		local a = g.arrows[idx]
		local drawn = false
		if item then
			local fx, fy, fs, fsz = squareRect(board, item.from, ox, oy)
			local tx, ty, ts, tsz = squareRect(board, item.to, ox, oy)
			if fx and tx then
				local fcx, fcy = fx + fs / 2, fy + fs / 2
				local tcx, tcy = tx + ts / 2, ty + ts / 2
				local dx, dy = tcx - fcx, tcy - fcy
				local len = math.sqrt(dx * dx + dy * dy)
				if len >= 1 then
					local ux, uy = dx / len, dy / len
					local sq = (fs + ts) / 2
					local headLen = math.min(len * 0.42, sq * ((idx == 1) and 0.46 or 0.34))
					local thick = math.max(5, sq * ((idx == 1) and 0.105 or 0.065))
					local hcX, hcY = tcx - ux * headLen * 0.8, tcy - uy * headLen * 0.8
					local side = headLen * 1.15
					local mx, my = (fcx + hcX) / 2, (fcy + hcY) / 2
					local slen = math.sqrt((hcX - fcx) ^ 2 + (hcY - fcy) ^ 2)
					local angle = math.deg(math.atan2(dy, dx))
					local oksh, esh = pcall(function()
						a.shaft.Position = UDim2.fromOffset(mx, my)
						a.shaft.Size = UDim2.fromOffset(math.max(1, slen), thick)
						a.shaft.Rotation = angle
						a.shaft.Visible = true
						a.head.Position = UDim2.fromOffset(hcX, hcY)
						a.head.Size = UDim2.fromOffset(side, side)
						a.head.Rotation = angle + 45
						a.head.Visible = true
					end)
					drawn = oksh
					if idx == 1 and drawn then
						pcall(function()
							g.sqFrom.Position = UDim2.fromOffset(fx, fy)
							g.sqFrom.Size = UDim2.fromOffset(fs, fsz)
							g.sqFrom.Visible = true
							g.sqTo.Position = UDim2.fromOffset(tx, ty)
							g.sqTo.Size = UDim2.fromOffset(ts, tsz)
							g.sqTo.Visible = true
						end)
						firstDrawn = true
					end
					if not oksh then
						pcall(function()
							a.shaft.Visible = false
							a.head.Visible = false
						end)
					end
				end
			end
		end
		if not drawn then
			pcall(function()
				a.shaft.Visible = false
				a.head.Visible = false
			end)
		end
	end
	if not firstDrawn then
		pcall(function()
			g.sqFrom.Visible = false
			g.sqTo.Visible = false
		end)
	end
end

local heartbeatConn = RunService.Heartbeat:Connect(function()
	if arrowOn and #arrowList > 0 then
		pcall(renderArrows)
	end
end)

-- =========================================================================
-- ScriptNow UI + live loop
-- =========================================================================
local SN = loadstring(game:HttpGet("https://scriptnow.net/ui/v1.luau"))()

local Window = SN:CreateWindow({
	Title = "Chess Assist",
	Subtitle = "Phonk Chess",
	ToggleKey = Enum.KeyCode.RightShift,
	Size = UDim2.fromOffset(390, 360),
	Accent = Color3.fromRGB(79, 140, 255),
	ConfigFolder = "ChessAssist4",
	AutoSave = true,
	OnClose = function()
		arrowOn = false
		hideArrows()
	end,
})

local Main = Window:CreateTab({ Name = "Assist", Icon = "target" })
local Settings = Window:CreateTab({ Name = "Einstellungen", Icon = "settings" })

Main:CreateSection("Engine")

local hStatus = Main:CreateLabel("Status: warte auf Partie...")
local statusText = "Status: warte auf Partie..."
local function setStatus(t)
	if t == statusText then return end
	statusText = t
	pcall(function() hStatus:SetText(t) end)
end

local hInfo = Main:CreateLabel("Tiefe: -")
local infoText = "Tiefe: -"
local function setInfo(t)
	if t == infoText then return end
	infoText = t
	pcall(function() hInfo:SetText(t) end)
end

local thinkMs = 800
local sideSetting = "Auto"
local top3 = true
local forceRecompute = false
local assState

Main:CreateSlider({
	Name = "Denkzeit",
	Description = "Mehr Zeit = staerkerer Zug",
	Min = 200, Max = 3000, Default = 800, Step = 100,
	Suffix = " ms", Flag = "ThinkMs",
	Callback = function(n)
		thinkMs = n
		forceRecompute = true
	end,
})

Main:CreateDropdown({
	Name = "Meine Seite",
	Options = { "Auto", "Weiß", "Schwarz" },
	Default = "Auto",
	Flag = "Side",
	Callback = function(v)
		sideSetting = v
		forceRecompute = true
	end,
})

Main:CreateToggle({
	Name = "Top 3 Züge",
	Description = "Zeigt bis zu 3 Pfeile",
	Default = true,
	Flag = "Top3",
	Callback = function(on)
		top3 = on
		if assState and assState.lines and assState.bestMove then
			arrowList = buildArrowList(assState.bestMove, assState.bestScore, assState.lines, on and 3 or 1)
			if arrowOn then pcall(renderArrows) end
		end
	end,
})

Main:CreateParagraph({
	Title = "So liest du den Pfeil",
	Content = "Gruen = Figur, die zieht. Gelb = Zielfeld. Der gruene Pfeil ist der beste Zug, blaue und violette Pfeile sind die naechsten Kandidaten. Nach jedem Zug wird neu gerechnet. Bei Bauernumwandlung wird die Dame vorgeschlagen. Auto-Farm spielt den berechneten Zug automatisch.",
})

Settings:CreateSettingsSection()
Settings:CreateConfigSection()

-- live state
assState = {
	sig = "",
	castle = 15,
	ep = -1,
	prev = nil,
	color = 0,
	doneSig = nil,
	doneColor = nil,
	lines = nil,
	needCompute = true,
}

-- auto move state (auto farm)
local autoMove = false
local autoMethodNames = { "signal-click", "signal-drag" }
local autoMethod = 1
local autoInfo = { sent = 0, fails = 0 }
local autoState = { sig = nil, tries = 0, lastAt = -1e9, done = false, oppSeen = true, postSig = nil }

local dbg = { polls = 0, computes = 0, lastMs = 0, lastDepth = 0, lastNodes = 0, side = nil, turn = nil, lastErr = "" }

local function dbgFlush()
	if not dbgGui then return end
	local parts = {}
	for i = 1, #arrowList do
		parts[#parts + 1] = arrowList[i].from .. ">" .. arrowList[i].to
	end
	local s = "poll=" .. tostring(dbg.polls) .. " comp=" .. tostring(dbg.computes)
		.. " arrow=" .. tostring(arrowOn) .. " side=" .. tostring(dbg.side)
		.. " turn=" .. tostring(dbg.turn) .. " depth=" .. tostring(dbg.lastDepth)
		.. " ms=" .. tostring(dbg.lastMs) .. " nodes=" .. tostring(dbg.lastNodes)
		.. " top3=" .. tostring(top3) .. " auto=" .. tostring(autoMove) .. "/" .. tostring(autoMethodNames[autoMethod]) .. "/" .. tostring(autoInfo.sent) .. "/" .. tostring(autoInfo.fails)
		.. " list=" .. table.concat(parts, ",")
	local ov = "overlay=" .. tostring(overlay ~= nil) .. " err=" .. tostring(overlayErr)
	pcall(function()
		dbgGui:SetAttribute("info", s)
		dbgGui:SetAttribute("status", tostring(statusText))
		dbgGui:SetAttribute("overlay", ov)
	end)
end

-- =========================================================================
-- Auto move (auto farm): plays the shown best move by clicking the squares
-- =========================================================================
local UIS = game:GetService("UserInputService")

local function autoReset()
	autoState.sig = nil
	autoState.tries = 0
	autoState.lastAt = -1e9
	autoState.done = false
	autoState.postSig = nil
end

-- frame that listens for board clicks (the game maps input through its rect)
local function findHandlerFrame(board)
	local p = board
	local hops = 0
	while p and hops < 3 and p:IsA("GuiObject") do
		local ok, conns = pcall(getconnections, p.InputBegan)
		if ok and type(conns) == "table" and #conns > 0 then
			return p, conns
		end
		p = p.Parent
		hops = hops + 1
	end
	-- the click catcher can sit next to the board (e.g. "HitArea")
	local parent = board.Parent
	if parent then
		for _, ch in ipairs(parent:GetChildren()) do
			if ch ~= board and ch:IsA("GuiObject") and ch.Active then
				local ok, conns = pcall(getconnections, ch.InputBegan)
				if ok and type(conns) == "table" and #conns > 0 then
					return ch, conns
				end
			end
		end
	end
	return nil, nil
end

local function fireConns(conns, input)
	for _, c in ipairs(conns) do
		if c.Enabled ~= false and c.Function then pcall(c.Function, input) end
	end
end

local function fireEvent(signal, input)
	local ok, conns = pcall(getconnections, signal)
	if ok and type(conns) == "table" then fireConns(conns, input) end
end

local function fakeInput(kind, state, pos)
	return {
		UserInputType = kind,
		UserInputState = state,
		Position = pos,
		Delta = Vector3.new(0, 0, 0),
	}
end

-- square centre in the handler frame's coordinate space
local function clickPoint(f, board, sq)
	local sf = board:FindFirstChild(sq)
	if not (sf and sf:IsA("GuiObject")) then return nil end
	local sp, ss = sf.AbsolutePosition, sf.AbsoluteSize
	local bp, bs = board.AbsolutePosition, board.AbsoluteSize
	if bs.X <= 0 or bs.Y <= 0 then return nil end
	local fp, fsz = f.AbsolutePosition, f.AbsoluteSize
	local rx = (sp.X + ss.X / 2 - bp.X) / bs.X
	local ry = (sp.Y + ss.Y / 2 - bp.Y) / bs.Y
	return Vector3.new(fp.X + rx * fsz.X, fp.Y + ry * fsz.Y, 0)
end

local function isShown(d, root)
	local p = d
	while p and p ~= root do
		if p:IsA("GuiObject") and not p.Visible then return false end
		p = p.Parent
	end
	if d:IsA("GuiObject") then
		local s = d.AbsoluteSize
		if s.X < 8 or s.Y < 8 then return false end
	end
	return true
end

local function clickButton(btn)
	local fired = 0
	for _, evName in ipairs({ "Activated", "MouseButton1Click" }) do
		local ok, ev = pcall(function() return btn[evName] end)
		if ok and ev then
			local okc, conns = pcall(getconnections, ev)
			if okc and type(conns) == "table" then
				for _, c in ipairs(conns) do
					if c.Enabled ~= false and c.Function then
						pcall(c.Function)
						fired = fired + 1
					end
				end
			end
		end
	end
	if fired == 0 and type(firesignal) == "function" then
		for _, evName in ipairs({ "Activated", "MouseButton1Click" }) do
			pcall(function() firesignal(btn[evName]) end)
		end
	end
end

-- promotion picker: click the queen button when the game asks for a piece
local function pickQueen(fs)
	if not fs then return false end
	for _, d in ipairs(fs:GetDescendants()) do
		if d:IsA("GuiButton") and isShown(d, fs) then
			local txt = d:IsA("TextButton") and d.Text or ""
			local label = (d.Name .. " " .. txt):lower()
			if label:find("queen", 1, true) or label:find("dame", 1, true)
				or label == "q" or label:match("^q[%s_%-]") then
				clickButton(d)
				return true
			end
		end
	end
	return false
end

-- wait until the board shows a new stable position
local function waitStableSig(board, oldSig, timeout)
	local deadline = os.clock() + timeout
	local last = nil
	while os.clock() < deadline do
		task.wait(0.08)
		local b2, c2 = scanBoard(board)
		if c2 >= 2 and boardSane(b2) then
			local s2 = boardSig(b2)
			if s2 == last and s2 ~= oldSig then return s2 end
			last = s2
		else
			last = nil
		end
	end
	return nil
end

-- send from-square and then to-square through the game's own click handlers
local function sendMove(method, board, fromSq, toSq)
	local MB1 = Enum.UserInputType.MouseButton1
	local f, conns = findHandlerFrame(board)
	if not f then return false end
	local p1 = clickPoint(f, board, fromSq)
	local p2 = clickPoint(f, board, toSq)
	if not (p1 and p2) then return false end
	if method == 1 then
		-- click from, then click to
		fireConns(conns, fakeInput(MB1, Enum.UserInputState.Begin, p1))
		task.wait(0.05)
		fireEvent(UIS.InputEnded, fakeInput(MB1, Enum.UserInputState.End, p1))
		task.wait(0.10)
		fireConns(conns, fakeInput(MB1, Enum.UserInputState.Begin, p2))
		task.wait(0.05)
		fireEvent(UIS.InputEnded, fakeInput(MB1, Enum.UserInputState.End, p2))
	else
		-- press, drag, release
		local mid = p1:Lerp(p2, 0.5)
		fireConns(conns, fakeInput(MB1, Enum.UserInputState.Begin, p1))
		task.wait(0.08)
		fireEvent(UIS.InputChanged, fakeInput(Enum.UserInputType.MouseMovement, Enum.UserInputState.Change, mid))
		task.wait(0.04)
		fireEvent(UIS.InputChanged, fakeInput(Enum.UserInputType.MouseMovement, Enum.UserInputState.Change, p2))
		task.wait(0.05)
		fireEvent(UIS.InputEnded, fakeInput(MB1, Enum.UserInputState.End, p2))
	end
	return true
end

local AUTO_DELAY = 0.45
local AUTO_MAX_TRIES = 5

-- runs while it is our turn with a stable board and a fresh best move
local function autoTry(board, fs, sig, best, aliveCheck)
	if not autoMove or not best then return end
	if not aliveCheck() then return end
	-- after our own move wait until the opponent has moved (or the board is new)
	if not autoState.oppSeen and autoState.postSig ~= nil and sig ~= autoState.postSig then
		autoState.oppSeen = true
	end
	if not autoState.oppSeen then return end
	local now = os.clock()
	if autoState.sig ~= sig then
		autoState.sig = sig
		autoState.tries = 0
		autoState.lastAt = now
		autoState.done = false
	end
	if autoState.done then return end
	if now - autoState.lastAt < AUTO_DELAY then return end
	if autoState.tries >= AUTO_MAX_TRIES then
		autoState.done = true
		setStatus("Auto-Zug blockiert - bitte Pfeil pruefen")
		dbgFlush()
		return
	end
	autoState.tries = autoState.tries + 1
	autoState.lastAt = os.clock()
	local fromSq, toSq = sqName(mFrom(best)), sqName(mTo(best))
	local promo = mPromo(best)
	if not sendMove(autoMethod, board, fromSq, toSq) then
		-- this method is not available here: use the next one right away
		autoMethod = autoMethod % #autoMethodNames + 1
		autoState.lastAt = -1e9
		return
	end
	if promo ~= 0 then
		-- a promotion picker needs one more click on the queen
		task.wait(0.35)
		local b2, c2 = scanBoard(board)
		if not (c2 >= 2 and boardSane(b2) and boardSig(b2) ~= sig) then
			pickQueen(fs)
		end
	end
	local timeout = 1.1
	if promo ~= 0 then timeout = 0.9 end
	local newSig = waitStableSig(board, sig, timeout)
	if newSig then
		autoInfo.sent = autoInfo.sent + 1
		autoState.postSig = newSig
		autoState.oppSeen = false
		autoState.sig = nil
		autoState.tries = 0
		autoState.lastAt = -1e9
		setStatus("Auto-Zug: " .. fromSq .. "-" .. toSq .. ((promo ~= 0) and "=D" or ""))
	else
		autoInfo.fails = autoInfo.fails + 1
		autoMethod = autoMethod % #autoMethodNames + 1
		if promo ~= 0 then setStatus("Auto-Zug: Umwandlung waehlen") end
	end
	dbgFlush()
end

local function diffBoard(prev, cur)
	local d = {}
	for i = 0, 63 do
		if prev[i] ~= cur[i] then d[#d + 1] = i end
	end
	return d
end

local function step(active)
	dbg.polls = dbg.polls + 1
	local aliveCheck = function() return isAlive() and (active and active() or true) end
	local board, stage, fs = findBoard()
	if not board or not stage then
		setStatus("Status: warte auf Partie...")
		setInfo("Tiefe: -")
		if arrowOn then arrowOn = false arrowList = {} renderArrows() end
		dbgFlush()
		return
	end
	local b, count = scanBoard(board)
	if count < 2 or not boardSane(b) then
		setStatus("Status: warte auf Partie...")
		setInfo("Tiefe: -")
		if arrowOn then arrowOn = false arrowList = {} renderArrows() end
		dbgFlush()
		return
	end
	local sig = boardSig(b)

	if sig ~= assState.sig then
		-- debounce: accept a new position only after it is stable for 2 polls
		if assState.candSig == sig then
			assState.candCount = assState.candCount + 1
		else
			assState.candSig = sig
			assState.candCount = 1
		end
		if assState.candCount < 2 and assState.sig ~= "" then
			dbgFlush()
			return
		end
		if assState.sig == "" then
			-- first snapshot: infer castling rights from home squares
			local c = 0
			if b[4] == 6 and b[7] == 4 then c = c + 1 end
			if b[4] == 6 and b[0] == 4 then c = c + 2 end
			if b[60] == 14 and b[63] == 12 then c = c + 4 end
			if b[60] == 14 and b[56] == 12 then c = c + 8 end
			assState.castle = c
			assState.ep = -1
		elseif sig == INITIAL_SIG then
			assState.castle = 15
			assState.ep = -1
		else
			-- update castling rights from home-square presence
			local c = assState.castle
			if hasBit(c, 1) and not (b[4] == 6 and b[7] == 4) then c = clearBit(c, 1) end
			if hasBit(c, 2) and not (b[4] == 6 and b[0] == 4) then c = clearBit(c, 2) end
			if hasBit(c, 4) and not (b[60] == 14 and b[63] == 12) then c = clearBit(c, 4) end
			if hasBit(c, 8) and not (b[60] == 14 and b[56] == 12) then c = clearBit(c, 8) end
			assState.castle = c
			-- en passant from a double pawn push in the last move
			assState.ep = -1
			if assState.prev then
				local d = diffBoard(assState.prev, b)
				if #d == 2 then
					local d1, d2 = d[1], d[2]
					local from, to
					if assState.prev[d1] ~= 0 and b[d1] == 0 and b[d2] == assState.prev[d1] then
						from, to = d1, d2
					elseif assState.prev[d2] ~= 0 and b[d2] == 0 and b[d1] == assState.prev[d2] then
						from, to = d2, d1
					end
					if from and pType(b[to]) == 1 and math.abs(to - from) == 16 then
						assState.ep = math.floor((from + to) / 2)
					end
				end
			end
		end
		assState.prev = b
		assState.sig = sig
		assState.candSig = nil
		assState.candCount = 0
		assState.needCompute = true
	end

	local colorText, turn, over = readHeading(stage)
	local ourSide
	if sideSetting == "Weiß" then ourSide = 0
	elseif sideSetting == "Schwarz" then ourSide = 1
	else ourSide = colorText or assState.color end
	if ourSide ~= assState.color then
		assState.color = ourSide
		assState.needCompute = true
	end
	dbg.side = ourSide
	dbg.turn = turn

	if over then
		setStatus("Status: Partie beendet")
		setInfo("Tiefe: -")
		if arrowOn or #arrowList > 0 then
			arrowOn = false
			arrowList = {}
			renderArrows()
		end
		dbgFlush()
		return
	end

	if turn == false then
		autoState.oppSeen = true
		setStatus("Status: Gegner ist am Zug...")
		setInfo("Tiefe: -")
		if arrowOn then arrowOn = false renderArrows() end
		dbgFlush()
		return
	end

	if not forceRecompute and not assState.needCompute and assState.doneSig == sig and assState.doneColor == ourSide then
		if not arrowOn then
			arrowOn = true
			renderArrows()
		else
			pcall(renderArrows)
		end
		if autoMove and assState.bestMove then
			autoTry(board, fs, sig, assState.bestMove, aliveCheck)
		end
		dbgFlush()
		return
	end
	forceRecompute = false
	assState.needCompute = false

	setStatus("Status: rechne...")
	dbgFlush()
	if arrowOn then arrowOn = false renderArrows() end
	local t0 = os.clock()
	local best, score, depth, lines, nodes = findBestMove(b, ourSide, assState.castle, assState.ep, thinkMs, 6, aliveCheck)
	local elapsed = math.floor((os.clock() - t0) * 1000)
	dbg.lastMs = elapsed
	dbg.lastDepth = depth or 0
	dbg.lastNodes = nodes or 0
	if not aliveCheck() then return end

	-- position changed while thinking? then do not draw stale arrows
	local bNow, countNow = scanBoard(board)
	if countNow >= 2 and boardSig(bNow) ~= sig then
		assState.needCompute = true
		dbg.computes = dbg.computes + 1
		dbgFlush()
		return
	end

	dbg.computes = dbg.computes + 1
	if best == nil then
		assState.doneSig = sig
		assState.doneColor = ourSide
		assState.lines = {}
		assState.bestMove = nil
		arrowOn = false
		arrowList = {}
		renderArrows()
		setStatus("Status: kein legaler Zug")
		setInfo("Tiefe: -")
		dbgFlush()
		return
	end
	assState.doneSig = sig
	assState.doneColor = ourSide
	assState.lines = lines or {}
	assState.bestMove = best
	assState.bestScore = score
	arrowList = buildArrowList(best, score, assState.lines, top3 and 3 or 1)
	arrowOn = true
	renderArrows()

	local fSq = sqName(mFrom(best))
	local tSq = sqName(mTo(best))
	local promo = mPromo(best)
	local promoLetter = ({ [5] = "D", [4] = "T", [3] = "L", [2] = "S" })[promo]
	local whiteScore = (ourSide == C_WHITE) and score or -score
	local info
	if math.abs(score) > MATE - 200 then
		info = (score > 0) and "  Matt!" or "  Matt droht"
	else
		info = string.format("  (%+.2f, T%d, %dms)", whiteScore / 100, depth, elapsed)
	end
	setStatus("Bester Zug: " .. fSq .. "-" .. tSq .. (promoLetter and ("=" .. promoLetter) or "") .. info)
	setInfo(string.format("Tiefe %d | %d Knoten | %d ms", depth or 0, dbg.lastNodes, elapsed))
	if autoMove then
		autoTry(board, fs, sig, best, aliveCheck)
	end
	dbgFlush()
end

Main:CreateToggle({
	Name = "Auto-Farm (Auto-Zug)",
	Description = "Spielt den besten Zug automatisch (Pfeil anzeigen muss an sein)",
	Default = false,
	Flag = "AutoMove",
	Callback = function(on)
		autoMove = on
		if not on then autoReset() end
		dbgFlush()
	end,
})

Main:CreateToggle({
	Name = "Pfeil anzeigen",
	Description = "Bester Zug, live berechnet",
	Default = true,
	Flag = "Arrow",
	Callback = function(on, active)
		if not on then
			arrowOn = false
			arrowList = {}
			hideArrows()
			setStatus("Status: aus")
			dbgFlush()
			return
		end
		setStatus("Status: starte...")
		while active() and isAlive() do
			local ok, err = pcall(step, active)
			if not ok then
				dbg.lastErr = tostring(err)
				setStatus("Fehler: " .. tostring(err):sub(1, 50))
				if dbgGui then pcall(function() dbgGui:SetAttribute("err", tostring(err)) end) end
			end
			task.wait(0.12)
		end
		arrowOn = false
		arrowList = {}
		hideArrows()
	end,
})

-- cleanup hook for re-runs
if getgenv then
	getgenv().ChessAssistCleanup = function()
		if getgenv().ChessAssistRun == runToken then
			getgenv().ChessAssistRun = nil
		end
		autoMove = false
		autoReset()
		arrowOn = false
		arrowList = {}
		hideArrows()
		if heartbeatConn then pcall(function() heartbeatConn:Disconnect() end) end
		if overlay and overlay.gui then pcall(function() overlay.gui:Destroy() end) end
		overlay = nil
		purgeOld()
	end
end

Window:LoadConfig()

-- powered by scriptnow.net
