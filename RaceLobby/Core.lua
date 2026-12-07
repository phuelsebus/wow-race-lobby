-- RaceLobby – Kern: Namespace, Hilfsfunktionen, Positionen, Events, Slash-Befehle
local ADDON, ns = ...

ns.VERSION = "0.3.0"
ns.PROTO = 5             -- Protokollversion; Clients mit anderer Version werden ignoriert
ns.PREFIX = "RaceLobby1"     -- Addon-Nachrichten-Präfix (max. 16 Zeichen)
ns.handlers = {}             -- Nachrichtentyp -> function(sender, ...)

------------------------------------------------------------------------
-- Ausgabe & Strings
------------------------------------------------------------------------
local CHAT_PREFIX = "|cffff8f29Mirage Raceway:|r "

function ns.Print(fmt, ...)
  local msg
  if select("#", ...) > 0 then msg = fmt:format(...) else msg = tostring(fmt) end
  DEFAULT_CHAT_FRAME:AddMessage(CHAT_PREFIX .. msg)
end

function ns.ShortName(name)
  return name and Ambiguate(name, "none") or nil
end

-- Eigener vollständiger Name. Auf WoW Forever liefert UnitName u. U. nur den Vornamen,
-- deshalb lernen wir den echten Namen aus dem Echo unserer eigenen Addon-Nachrichten (Race.lua).
function ns.MyName()
  return ns.selfName or GetUnitName("player", true) or UnitName("player")
end

-- Entfernt die Trennzeichen des Protokolls und kürzt (ohne UTF-8-Zeichen zu zerschneiden).
function ns.Clean(s, maxLen)
  s = (tostring(s or ""):gsub("[|~;]", "/"))
  if maxLen and #s > maxLen then
    s = (s:sub(1, maxLen):gsub("[\192-\255][\128-\191]*$", ""))
  end
  return s
end

function ns.FormatTime(ms)
  if not ms then return "-" end
  local s = ms / 1000
  return ("%d:%04.1f"):format(math.floor(s / 60), s % 60)
end

------------------------------------------------------------------------
-- Positionen (Weltkoordinaten sind in Yards)
------------------------------------------------------------------------
function ns.WorldPos(mapID, x, y)
  if not mapID or mapID == 0 then return end
  local ok, inst, vec = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
  if not ok or not inst or not vec then return end
  local wx, wy = vec:GetXY()
  return inst, wx, wy
end

-- Liefert { mapID, x, y, inst, wx, wy } oder nil (z. B. in Instanzen)
function ns.PlayerPos()
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID then return end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player")
  if not pos then return end
  local x, y = pos:GetXY()
  if not x or (x == 0 and y == 0) then return end
  local inst, wx, wy = ns.WorldPos(mapID, x, y)
  if not inst then return end
  return { mapID = mapID, x = x, y = y, inst = inst, wx = wx, wy = wy }
end

function ns.Dist(instA, ax, ay, instB, bx, by)
  if not instA or instA ~= instB then return nil end
  local dx, dy = ax - bx, ay - by
  return math.sqrt(dx * dx + dy * dy)
end

-- Für den Pfeil: Richtung "Osten" und "Süden" der Zonenkarte in Weltkoordinaten bestimmen.
-- So müssen wir die Achsen-Konvention der Weltkoordinaten nicht kennen.
local axisCache = {}
local function mapAxes(mapID)
  local c = axisCache[mapID]
  if c ~= nil then return c end
  local i0, x0, y0 = ns.WorldPos(mapID, 0.5, 0.5)
  local i1, xe, ye = ns.WorldPos(mapID, 0.6, 0.5)
  local i2, xs, ys = ns.WorldPos(mapID, 0.5, 0.6)
  c = false
  if i0 and i1 and i2 then
    local ex, ey, sx, sy = xe - x0, ye - y0, xs - x0, ys - y0
    local el, sl = math.sqrt(ex * ex + ey * ey), math.sqrt(sx * sx + sy * sy)
    if el > 0 and sl > 0 then c = { ex / el, ey / el, sx / sl, sy / sl } end
  end
  axisCache[mapID] = c
  return c
end

-- Winkel zum Ziel relativ zur Blickrichtung (Bogenmaß, gegen den Uhrzeigersinn) – passt zu Texture:SetRotation
function ns.RelativeAngle(p, twx, twy)
  local a = mapAxes(p.mapID)
  local facing = GetPlayerFacing and GetPlayerFacing()
  if not a or not facing then return end
  local dx, dy = twx - p.wx, twy - p.wy
  local east = dx * a[1] + dy * a[2]
  local north = -(dx * a[3] + dy * a[4])
  local target = math.atan2(-east, north) -- 0 = Norden, positiv = nach Westen (wie GetPlayerFacing)
  return target - facing
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local listeners = {}

function ns.On(event, fn)
  if not listeners[event] then
    listeners[event] = {}
    eventFrame:RegisterEvent(event)
  end
  table.insert(listeners[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(listeners[event]) do fn(...) end
end)

local DEFAULTS = {
  settings = { diff = 2, range = 2, markRadius = 30 },
  recorded = {},  -- per /mirage mark gespeicherte Ziele
  ledger = {},    -- Kassenbuch: { id, date, race, from, to, amount (Kupfer), settled }
}

local function applyDefaults(db, def)
  for k, v in pairs(def) do
    if type(v) == "table" then
      if type(db[k]) ~= "table" then db[k] = {} end
      applyDefaults(db[k], v)
    elseif db[k] == nil then
      db[k] = v
    end
  end
end

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  RaceLobbyDB = RaceLobbyDB or {}
  applyDefaults(RaceLobbyDB, DEFAULTS)
  ns.db = RaceLobbyDB
  -- Altlasten früherer Versionen (Prüf-Werkzeuge, Auto-Sammler, nie angezeigte Historie)
  local db = RaceLobbyDB
  db.auto, db.verified, db.areaDump, db.history = nil, nil, nil, nil
  db.settings.autoRecord, db.settings.minSamples = nil, nil
  C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX)
end)

------------------------------------------------------------------------
-- Slash-Befehle
------------------------------------------------------------------------
local HELP = {
  "/mirage (short: /mr, or /raceway) – open/close the window",
  "/mirage create | join | leave | ready | invite Name",
  "/mirage roll [1-3] (difficulty: Easy/Medium/Hard) | range 1-3 (Near/Medium/Far) | start | abort | next   (host)",
  "/mirage mark [1-3] [Name] | unmark Name | list | export   (record destinations, 1-3 = difficulty)",
  "/mirage stake Gold   (host: fixed stake, 0 = free)",
  "/mirage bet Gold   (place a bet) | ledger   (ledger) | board   (race field) | minimap   (button on/off)",
}

SLASH_RACELOBBY1 = "/mirage"
SLASH_RACELOBBY2 = "/raceway"
SLASH_RACELOBBY3 = "/race"        -- old command, kept so existing macros keep working
SLASH_RACELOBBY4 = "/racelobby"
SLASH_RACELOBBY5 = "/mr"
SlashCmdList.RACELOBBY = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then ns.ToggleUI()
  elseif cmd == "create" or cmd == "host" then ns.CreateLobby()
  elseif cmd == "join" then ns.JoinLobby()
  elseif cmd == "leave" or cmd == "close" then ns.LeaveLobby()
  elseif cmd == "ready" then ns.ToggleReady()
  elseif cmd == "invite" then ns.Invite(rest)
  elseif cmd == "roll" then ns.RollDestination(tonumber(rest))
  elseif cmd == "range" then ns.SetRange(tonumber(rest))
  elseif cmd == "start" then ns.StartRace()
  elseif cmd == "abort" then ns.AbortRace()
  elseif cmd == "next" then ns.NewRound()
  elseif cmd == "mark" then ns.Mark(rest)
  elseif cmd == "unmark" then ns.Unmark(rest)
  elseif cmd == "list" then ns.ListMarks()
  elseif cmd == "export" then ns.Export()
  elseif cmd == "board" then ns.ToggleBoard()
  elseif cmd == "minimap" then ns.ToggleMinimapButton()
  elseif cmd == "bet" then ns.PlaceBet(rest)
  elseif cmd == "stake" then ns.SetStake(rest)
  elseif cmd == "ledger" or cmd == "kasse" then ns.ToggleLedger()
  else
    for _, line in ipairs(HELP) do ns.Print(line) end
  end
end
