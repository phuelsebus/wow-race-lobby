-- RaceLobby – Zielorte und Zufallsauswahl
-- Quellen: eigene Ziele (/mirage mark, RaceLobbyDB.recorded) vor der Datenbank in
-- DestinationData.lua. Ziele im Umkreis von 80 Yards werden zusammengefasst.
-- Die Datenbank-Ziele samt Weltposition werden einmal berechnet und dann wiederverwendet.
local ADDON, ns = ...

ns.DIFF_NAMES = { "Easy", "Medium", "Hard" }
ns.RANGE_NAMES = { "Near", "Medium", "Far" }
ns.RANGES = { 1500, 4000, math.huge }   -- maximale Entfernung in Yards je Reichweite
ns.DIFF_RADIUS = { 80, 60, 45 }          -- Standard-Zielradius je Stufe

local MIN_DIST = 150
local MERGE_YARDS = 80

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- Vergleichsschlüssel für Ortsnamen: klein geschrieben, ohne Leerzeichen am Rand
-- (manche Subzonen heißen im Spiel z. B. "Talonbranch Glade " mit Leerzeichen am Ende)
function ns.NameKey(s) return trim(tostring(s or "")):lower() end

-- Ortsname in der Sprache des Spiel-Clients: Datenbank-Ziele tragen eine Area-ID
-- (ns.DEST_AREA), das Spiel liefert den Namen dazu in jeder Client-Sprache.
-- d.name bleibt der englische Schlüssel. Das Ergebnis wird am Ziel zwischengespeichert.
function ns.DestName(d)
  if not d then return "?" end
  if not d.lname then
    local id = d.area or ns.DEST_AREA[d.name or ""]
    local n = id and C_Map.GetAreaInfo(id)
    d.lname = (n and n ~= "" and trim(n)) or d.name or "?"
  end
  return d.lname
end

-- Englischer und lokalisierter Vergleichsschlüssel eines Ziels (zwischengespeichert)
local function keysOf(d)
  if not d.keys then d.keys = { ns.NameKey(d.name), ns.NameKey(ns.DestName(d)) } end
  return d.keys
end

local function near(list, d)
  for _, o in ipairs(list) do
    local dist = ns.Dist(o.inst, o.wx, o.wy, d.inst, d.wx, d.wy)
    if dist and dist < MERGE_YARDS then return o end
  end
end

local seeds, cache

local function buildSeeds()
  seeds = {}
  for i, s in ipairs(ns.DEST_DATA) do
    local d = { key = "seed:" .. i, mapID = s[1], x = s[2] / 100, y = s[3] / 100, diff = s[4], name = s[5],
      area = ns.DEST_AREA[s[5]], radius = s[6] or ns.DIFF_RADIUS[s[4]] }
    d.inst, d.wx, d.wy = ns.WorldPos(d.mapID, d.x, d.y)
    if d.inst and not near(seeds, d) then seeds[#seeds + 1] = d end
  end
end

-- Nach Änderungen an den eigenen Zielen neu zusammenstellen
function ns.ResetDestinations() cache = nil end

-- Alle bekannten Ziele mit Weltposition (inst, wx, wy) und Stufe (diff)
function ns.AllDestinations()
  if cache then return cache end
  if not seeds then buildSeeds() end
  -- eigene Ziele; ohne eigene Stufe übernehmen sie die Stufe eines Datenbank-Ziels in der Nähe
  local marks = {}
  for key, r in pairs(ns.db.recorded) do
    local d = { key = "mark:" .. key, mapID = r.mapID, x = r.x, y = r.y, radius = r.radius or 30,
      name = r.name, diff = r.diff }
    d.inst, d.wx, d.wy = ns.WorldPos(d.mapID, d.x, d.y)
    if d.inst and not near(marks, d) then
      if not d.diff then
        local s = near(seeds, d)
        d.diff = s and s.diff or 3
      end
      marks[#marks + 1] = d
    end
  end
  cache = marks
  for _, d in ipairs(seeds) do
    if not near(marks, d) then cache[#cache + 1] = d end
  end
  return cache
end

local function currentPlaceKeys()
  return ns.NameKey(GetSubZoneText()), ns.NameKey(GetZoneText()), ns.NameKey(GetMinimapZoneText())
end

local function isPlace(d, a, b, c)
  local k = keysOf(d)
  for i = 1, 2 do
    local n = k[i]
    if n ~= "" and (n == a or n == b or n == c) then return true end
  end
  return false
end

-- Zufälliges Ziel der gewünschten Stufe auf dem eigenen Kontinent.
-- Rückgabe: ziel, inReichweite (false = nächstbestes Ziel außerhalb der Reichweite)
function ns.PickDestination(p, diff, range, excludeKey)
  local maxDist = ns.RANGES[range] or ns.RANGES[2]
  local a, b, c = currentPlaceKeys()
  local inRange, outside = {}, {}
  for _, d in ipairs(ns.AllDestinations()) do
    if d.diff == diff and d.inst == p.inst and d.key ~= excludeKey then
      local dist = ns.Dist(p.inst, p.wx, p.wy, d.inst, d.wx, d.wy)
      if dist and dist > MIN_DIST and not isPlace(d, a, b, c) then
        d.dist = dist
        if dist <= maxDist then inRange[#inRange + 1] = d else outside[#outside + 1] = d end
      end
    end
  end
  if #inRange > 0 then return inRange[math.random(#inRange)], true end
  if #outside == 0 then return nil end
  table.sort(outside, function(x, y) return x.dist < y.dist end)
  -- eines der drei nächstgelegenen, damit es nicht immer dasselbe Ziel ist
  return outside[math.random(math.min(3, #outside))], false
end

-- Steht der Spieler gerade in der Subzone/Zone, die so heißt wie das Ziel?
-- (fängt ungenaue Koordinaten ab)
function ns.AtDestinationByName(d)
  if not d or not d.name or d.hidden then return false end
  return isPlace(d, currentPlaceKeys())
end
