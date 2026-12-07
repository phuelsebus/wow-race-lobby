-- RaceLobby – Lobby- und Rennlogik
-- Der Host ist die einzige verbindliche Quelle (Teilnehmer, Ziel, Regeln, Platzierungen).
-- Alle Nachrichten gehen an die ganze Gruppe; Clients übernehmen nur Host-Nachrichten.
--
-- Protokoll (Felder mit "|" getrennt):
--   HOST   id|proto|nonce|state          Lobby-Ankündigung + Heartbeat (Host)
--   JOIN   id|nonce|level                Beitritt (Spieler)
--   LEAVE  id                            Austritt (Spieler)
--   READY  id|0/1                        Bereit (Spieler)
--   RULES  id|mount|taxi|arrow|secret|stufe|reichweite|festeinsatz  Regeln (Host), Einsatz in Kupfer
--   DEST   id|mapID|x|y|radius|name|dist|quiet  Ziel, x/y in 1/10000 (Host); mapID 0 = kein Ziel
--   HIDDEN id|dist                       Ziel ausgewürfelt, aber geheim bis zum Start (Host)
--   ROSTER id|seq|teil|anzahl|daten      Teilnehmerliste in Stücken (Host)
--   START  id|sekunden|inst|wx|wy|blizz  Countdown + Startpunkt; blizz=1: WoW-Countdown (Host)
--   FINISH id|ms                         Ziel erreicht (Spieler)
--   VIOL   id|grund                      Regelverstoß / Aufgabe (Spieler)
--   PLACE  id|F/D|rang|ms|name|grund     Ankunft / Disqualifikation für alle anzeigen (Host)
--   BET    id|kupfer                     Einsatz setzen (Spieler); steht danach im ROSTER
--   DIST   id|yards                      eigene Entfernung zum Ziel, alle 2-3 s (Spieler)
--   SETTLE eintragID                     Schuld beglichen (Schuldner oder Gläubiger, Ledger.lua)
--   END    id|rennnummer                 Rennen beendet; Rennnummer für die Kassenbuch-IDs (Host)
--   ABORT  id                            Rennen abgebrochen (Host)
--   CLOSE  id                            Lobby geschlossen (Host)
local ADDON, ns = ...
local H = ns.handlers

local COUNTDOWN = 10
local RACE_TIMEOUT = 15 * 60
local START_RADIUS = 50       -- Yards um den Startpunkt des Hosts
local FALSESTART_YARDS = 3
local HEARTBEAT = 10
local HOST_TIMEOUT = 45
local CHUNK = 200

-- Ruhestein, Astraler Rückruf, Magier-Teleports, Teleport: Mondlichtung
local BANNED_SPELLS = {
  [8690] = true, [556] = true,
  [3561] = true, [3562] = true, [3563] = true, [3565] = true, [3566] = true, [3567] = true,
  [18960] = true,
}

local myNonce = tostring(math.random(100000, 999999))
local me = {}                 -- eigener Rennzustand: racing, goAt, startPos, dist, finished, dq
ns.me = me
ns.ignored = {}               -- Lobby-IDs, die wir verlassen haben
local rosterSeq, rosterPending, raceSeq = 0, false, 0
local warned = {}
local tick = CreateFrame("Frame") -- Renn-Ticker, siehe unten
tick:Hide()

------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------
local function newLobby(id, host, isHost)
  return {
    id = id, host = host, isHost = isHost, state = "LOBBY",
    players = {}, rules = { mount = true, taxi = false, arrow = true, secret = true },
    diff = ns.db.settings.diff, range = ns.db.settings.range, lastHost = GetTime(), rosterParts = {},
    stake = 0, -- fester Einsatz in Kupfer (0 = frei, alle gehen auf den höchsten Einsatz mit)
  }
end

local function fromHost(id, sender)
  local l = ns.lobby
  return l and l.id == id and l.host == sender
end

local function isHostOf(id)
  local l = ns.lobby
  return l and l.isHost and l.id == id
end

function ns.AmIn()
  local l = ns.lobby
  return l and l.players[ns.MyName()] ~= nil or false
end

local function stopRace()
  wipe(me)
  ns.HideRaceFrames()
  ns.HideBoard()
end

local function clearLobby(msg)
  if msg then ns.Print(msg) end
  ns.lobby = nil
  stopRace()
  ns.UpdateUI()
end

-- Goldbetrag aus einer Eingabe ("10", "10,5" -> 10); nil bei ungültiger Eingabe
local function parseGold(input)
  local gold = tonumber((tostring(input or ""):gsub(",", ".")))
  return gold and math.floor(gold)
end

local ORDER = { F = 1, R = 2, J = 3, D = 4, X = 5 }
function ns.SortedPlayers(l)
  local list = {}
  for name, p in pairs(l.players) do list[#list + 1] = { name = name, p = p } end
  table.sort(list, function(a, b)
    local oa, ob = ORDER[a.p.status] or 9, ORDER[b.p.status] or 9
    if oa ~= ob then return oa < ob end
    if a.p.status == "F" and a.p.rank ~= b.p.rank then return (a.p.rank or 0) < (b.p.rank or 0) end
    return a.name < b.name
  end)
  return list
end

------------------------------------------------------------------------
-- Host: Senden
------------------------------------------------------------------------
local function sendHeartbeat()
  local l = ns.lobby
  ns.Send("HOST", l.id, ns.PROTO, myNonce, l.state)
end

local function sendRules()
  local l = ns.lobby
  local r = l.rules
  ns.Send("RULES", l.id, r.mount and 1 or 0, r.taxi and 1 or 0, r.arrow and 1 or 0, r.secret and 1 or 0,
    l.diff or 2, l.range or 2, l.stake or 0)
end

-- quiet = true: Ziel vollständig senden, aber nicht anzeigen (geheimes Ziel kurz vor dem Start)
local function sendDest(quiet)
  local l = ns.lobby
  local d = l.dest
  if not d then ns.Send("DEST", l.id, 0) return end
  if l.rules.secret and l.state == "LOBBY" and not quiet then
    ns.Send("HIDDEN", l.id, math.floor(d.dist or 0))
    return
  end
  ns.Send("DEST", l.id, d.mapID, math.floor(d.x * 10000 + 0.5), math.floor(d.y * 10000 + 0.5),
    d.radius, ns.Clean(d.name, 60), math.floor(d.dist or 0), quiet and 1 or 0)
end

-- Kann der Host den eingebauten WoW-Countdown (/cd) für die ganze Gruppe starten?
local function canBlizzCountdown()
  if not (C_PartyInfo and C_PartyInfo.DoCountdown) or not IsInGroup() then return false end
  return UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player")) or false
end

local function sendRoster()
  local l = ns.lobby
  if not (l and l.isHost) then return end
  rosterSeq = rosterSeq % 999 + 1
  local chunks, cur = {}, ""
  for name, p in pairs(l.players) do
    local e = table.concat({ ns.Clean(name), p.ready and 1 or 0, p.level or 0, p.status or "J",
      p.ms or 0, p.rank or 0, p.reason or "", p.bet or 0 }, "~")
    if cur ~= "" and #cur + #e + 1 > CHUNK then
      chunks[#chunks + 1] = cur
      cur = e
    else
      cur = (cur == "") and e or (cur .. ";" .. e)
    end
  end
  chunks[#chunks + 1] = cur
  for i, c in ipairs(chunks) do ns.Send("ROSTER", l.id, rosterSeq, i, #chunks, c) end
end

-- Mehrere Änderungen kurz hintereinander werden zu einer Roster-Nachricht zusammengefasst
function ns.HostRosterChanged()
  ns.UpdateUI()
  if rosterPending then return end
  rosterPending = true
  C_Timer.After(0.5, function()
    rosterPending = false
    sendRoster()
  end)
end

local function syncAll()
  sendHeartbeat()
  sendRules()
  sendDest()
  ns.HostRosterChanged()
end

-- clearBets: bei einer neuen Runde werden auch die Einsätze zurückgesetzt (nicht beim Abbruch)
local function resetPlayers(l, clearBets)
  for _, p in pairs(l.players) do
    p.status, p.ready, p.ms, p.rank, p.reason = "J", false, nil, nil, nil
    if clearBets then p.bet = 0 end
  end
end

local function endRace()
  local l = ns.lobby
  if not (l and l.isHost) then return end
  l.state = "FINISHED"
  for _, p in pairs(l.players) do
    if p.status == "R" then p.status = "X" end
  end
  ns.Send("END", l.id, raceSeq) -- Rennnummer: Teil der Kassenbuch-IDs
  ns.HostRosterChanged()
end

local function checkDone()
  local l = ns.lobby
  if not (l and l.isHost) then return end
  if l.state ~= "RACING" and l.state ~= "COUNTDOWN" then return end
  for _, p in pairs(l.players) do
    if p.status == "R" then return end
  end
  endRace()
end

------------------------------------------------------------------------
-- Host: Aktionen
------------------------------------------------------------------------
function ns.CreateLobby()
  if ns.lobby and (ns.lobby.isHost or ns.AmIn()) then
    ns.Print("You are already in a lobby (/mirage leave).")
    return
  end
  ns.lobby = newLobby(tostring(math.random(10000, 99999)), ns.MyName(), true)
  sendHeartbeat()
  sendRules()
  ns.JoinLobby()
  ns.Print("Lobby created. Group members with the addon can join now.")
  ns.ShowUI()
end

-- Stufe (1 Leicht, 2 Mittel, 3 Schwer) und Reichweite (1 Nah, 2 Mittel, 3 Weit)
local function clamp3(v) return math.max(1, math.min(3, math.floor(tonumber(v) or 2))) end

local function setTrack(key, v)
  local l = ns.lobby
  if not (l and l.isHost and l.state == "LOBBY") then return end
  l[key] = clamp3(v)
  ns.db.settings[key] = l[key]
  sendRules()
  ns.UpdateUI()
end

function ns.SetDiff(diff) setTrack("diff", diff) end
function ns.SetRange(range) setTrack("range", range) end

function ns.SetRule(key, value)
  local l = ns.lobby
  if not (l and l.isHost and l.state == "LOBBY") then return end
  l.rules[key] = value and true or false
  sendRules()
  if key == "secret" and l.dest then
    l.destRevealed = not l.rules.secret
    sendDest()
  end
  ns.UpdateUI()
end

function ns.RollDestination(diff)
  local l = ns.lobby
  if not (l and l.isHost) then ns.Print("Only the host can roll a destination.") return end
  if l.state ~= "LOBBY" then return end
  if diff then ns.SetDiff(diff) end
  local p = ns.PlayerPos()
  if not p then ns.Print("Your position is unknown (instance?).") return end
  local d, inRange = ns.PickDestination(p, l.diff, l.range, l.dest and l.dest.key)
  if not d then
    ns.Print("No %s destination known on this continent. Add your own with /mirage mark.",
      ns.DIFF_NAMES[l.diff])
    return
  end
  if not inRange then
    ns.Print("No %s destination within range %s – picking one of the nearest.",
      ns.DIFF_NAMES[l.diff], ns.RANGE_NAMES[l.range])
  end
  l.dest = { key = d.key, mapID = d.mapID, x = d.x, y = d.y, radius = d.radius, name = d.name, area = d.area,
    dist = d.dist, inst = d.inst, wx = d.wx, wy = d.wy }
  l.destRevealed = not l.rules.secret
  for _, pl in pairs(l.players) do pl.ready = false end
  sendDest()
  ns.HostRosterChanged()
end

function ns.StartRace()
  local l = ns.lobby
  if not (l and l.isHost) then ns.Print("Only the host can start.") return end
  if l.state ~= "LOBBY" then ns.Print("A race is already running.") return end
  if not l.dest then ns.Print("Roll a destination first.") return end
  local waiting = {}
  for name, p in pairs(l.players) do
    if not p.ready and name ~= l.host then waiting[#waiting + 1] = name end
  end
  if #waiting > 0 then ns.Print("Not ready yet: %s", table.concat(waiting, ", ")) return end
  local matched, missing, maxBet = ns.BetsMatched(l)
  if not matched then
    ns.Print("Everyone has to bet %s. Not called yet: %s", ns.MoneyText(maxBet), table.concat(missing, ", "))
    return
  end
  local pos = ns.PlayerPos()
  if not pos then ns.Print("Your position is unknown.") return end

  raceSeq = raceSeq + 1
  local seq = raceSeq
  l.state, l.finishCount = "COUNTDOWN", 0
  for _, p in pairs(l.players) do
    p.status, p.ms, p.rank, p.reason = "R", nil, nil, nil
  end
  sendDest(true) -- jetzt erst das (evtl. geheime) Ziel vollständig verschicken, ohne es anzuzeigen
  ns.Send("START", l.id, COUNTDOWN, pos.inst, math.floor(pos.wx), math.floor(pos.wy),
    canBlizzCountdown() and 1 or 0)
  ns.HostRosterChanged()

  C_Timer.After(COUNTDOWN, function()
    if ns.lobby == l and raceSeq == seq and l.state == "COUNTDOWN" then
      l.state = "RACING"
      ns.UpdateUI()
    end
  end)
  C_Timer.After(COUNTDOWN + RACE_TIMEOUT, function()
    if ns.lobby == l and raceSeq == seq and l.state == "RACING" then
      ns.Print("Time limit reached.")
      endRace()
    end
  end)
end

function ns.AbortRace()
  local l = ns.lobby
  if not (l and l.isHost) then return end
  if l.state ~= "COUNTDOWN" and l.state ~= "RACING" then return end
  raceSeq = raceSeq + 1
  l.state = "LOBBY"
  resetPlayers(l)
  ns.Send("ABORT", l.id)
  sendHeartbeat()
  ns.HostRosterChanged()
end

function ns.NewRound()
  local l = ns.lobby
  if not (l and l.isHost and l.state == "FINISHED") then return end
  l.state, l.dest, l.destRevealed = "LOBBY", nil, nil
  resetPlayers(l, true)
  sendHeartbeat()
  sendDest()
  ns.HostRosterChanged()
end

------------------------------------------------------------------------
-- Spieler: Aktionen
------------------------------------------------------------------------
function ns.JoinLobby()
  local l = ns.lobby
  if not l then ns.Print("No lobby found.") return end
  if l.state ~= "LOBBY" then ns.Print("The race is already running.") return end
  ns.Send("JOIN", l.id, myNonce, UnitLevel("player"))
end

function ns.LeaveLobby()
  local l = ns.lobby
  if not l then return end
  if l.isHost then
    ns.Send("CLOSE", l.id)
  else
    ns.Send("LEAVE", l.id)
    ns.ignored[l.id] = true
  end
  clearLobby("Left the lobby.")
end

function ns.ToggleReady()
  local l = ns.lobby
  if not (l and l.state == "LOBBY" and ns.AmIn()) then return end
  local p = l.players[ns.MyName()]
  ns.Send("READY", l.id, p.ready and 0 or 1)
end

function ns.Violation(reason)
  local l = ns.lobby
  if not (l and me.racing) then return end
  me.racing, me.dq = false, reason
  ns.Send("VIOL", l.id, ns.Clean(reason, 30))
  ns.Print("|cffff4040Disqualified:|r %s", reason)
  ns.HideHUD()
  ns.UpdateUI()
end

function ns.GiveUp() ns.Violation("Gave up") end

function ns.Invite(name)
  name = name and name:match("^%s*(.-)%s*$")
  if not name or name == "" then ns.Print("Name missing: /mirage invite Name") return end
  if C_PartyInfo and C_PartyInfo.InviteUnit then
    C_PartyInfo.InviteUnit(name)
  elseif InviteUnit then
    InviteUnit(name)
  end
  ns.Print("Invite sent to %s.", name)
end

function ns.PrintResults()
  local l = ns.lobby
  if not l then return end
  local list = ns.SortedPlayers(l)
  ns.Print("Result – %s:", l.dest and ns.DestName(l.dest) or "?")
  for _, e in ipairs(list) do
    local p = e.p
    if p.status == "F" then
      ns.Print("  %d. %s  %s", p.rank or 0, e.name, ns.FormatTime(p.ms))
    elseif p.status == "D" then
      ns.Print("  DQ  %s (%s)", e.name, p.reason or "?")
    else
      ns.Print("  --  %s (did not finish)", e.name)
    end
  end
  ns.RecordPayout(l)
end

-- Einsatz in Gold setzen. Maximal so viel, wie der Charakter gerade besitzt.
function ns.PlaceBet(input)
  local l = ns.lobby
  if not (l and l.state == "LOBBY" and ns.AmIn()) then ns.Print("Bets are only possible in the lobby.") return end
  local gold = parseGold(input)
  if not gold or gold < 0 then ns.Print("Please enter an amount of gold, e.g. 10.") return end
  local copper, have = gold * 10000, GetMoney()
  if (l.stake or 0) > 0 and copper ~= l.stake and copper ~= 0 then
    ns.Print("The host set a fixed stake of %s – only that amount is allowed.", ns.MoneyText(l.stake))
    return
  end
  if copper > have then
    ns.Print("You only have %s – you can bet at most %d gold.", ns.MoneyText(have), math.floor(have / 10000))
    return
  end
  ns.Send("BET", l.id, copper)
end

-- Host: festen Einsatz für alle festlegen (Gold); 0 = wieder freie Einsätze
function ns.SetStake(input)
  local l = ns.lobby
  if not (l and l.isHost and l.state == "LOBBY") then ns.Print("Only the host can set the stake.") return end
  local copper = math.max(0, parseGold(input) or 0) * 10000
  if copper > GetMoney() then
    ns.Print("You only have %s – as a racer you must be able to pay the stake yourself.", ns.MoneyText(GetMoney()))
    return
  end
  if copper == (l.stake or 0) then return end
  l.stake = copper
  if copper > 0 then
    -- neuer fester Betrag: alle müssen ihn neu annehmen, der Host hat ihn automatisch gesetzt
    for name, p in pairs(l.players) do
      p.bet = (name == l.host) and copper or 0
      p.ready = false
    end
    ns.Print("Fixed stake: |cffffd100%s|r. All racers have to accept it.", ns.MoneyText(copper))
  else
    ns.Print("Fixed stake removed – bets are free again.")
  end
  sendRules()
  ns.HostRosterChanged()
end

------------------------------------------------------------------------
-- Nachrichten
------------------------------------------------------------------------
H.HOST = function(sender, id, proto, nonce, state)
  local l = ns.lobby
  if nonce == myNonce then -- Echo unserer eigenen Nachricht: so lernen wir unseren vollen Namen
    ns.selfName = sender
    if l and l.isHost and l.id == id then l.host = sender end
    return
  end
  if ns.ignored[id] then return end
  if tonumber(proto) ~= ns.PROTO then
    if not warned[sender] then
      warned[sender] = true
      ns.Print("%s uses a different RaceLobby version (protocol %s, yours %d).", sender, tostring(proto), ns.PROTO)
    end
    return
  end
  if l and l.id ~= id then
    if l.isHost or ns.AmIn() then return end -- wir sind schon in einer anderen Lobby
    l = nil
  end
  if not l then
    l = newLobby(id, sender, false)
    ns.lobby = l
    ns.Print("|cffffd100%s|r created a race lobby: /mirage join (or /mirage for the window).", sender)
    ns.UpdateUI()
  end
  l.lastHost = GetTime()
  if state and state ~= l.state then
    if state == "LOBBY" then
      if l.state == "FINISHED" then l.dest = nil end -- neue Runde
      l.state = "LOBBY"
      stopRace()
    elseif state == "FINISHED" then
      l.state = "FINISHED"
    elseif l.state == "LOBBY" and not ns.AmIn() then
      l.state = state -- Zuschauer, die später dazukommen
    end
    ns.UpdateUI()
  end
end

H.JOIN = function(sender, id, nonce, level)
  if nonce == myNonce then ns.selfName = sender end
  local l = ns.lobby
  if not (isHostOf(id) and l.state == "LOBBY") then return end
  local p = l.players[sender] or { status = "J", ready = false, bet = 0 }
  p.level = tonumber(level) or 0
  if not l.players[sender] then
    l.players[sender] = p
    if sender ~= l.host then ns.Print("%s joined.", sender) end
  end
  syncAll()
end

H.BET = function(sender, id, copper)
  local l = ns.lobby
  if not (isHostOf(id) and l.state == "LOBBY" and l.players[sender]) then return end
  copper = math.max(0, math.floor(tonumber(copper) or 0))
  if (l.stake or 0) > 0 and copper ~= 0 and copper ~= l.stake then return end -- nur der feste Betrag
  l.players[sender].bet = copper
  ns.Print("%s bets %s. Pot: %s", sender, ns.MoneyText(copper), ns.MoneyText(ns.Pot(l)))
  ns.HostRosterChanged()
  ns.CheckRaise(l)
end

H.LEAVE = function(sender, id)
  local l = ns.lobby
  if not (isHostOf(id) and l.players[sender]) then return end
  l.players[sender] = nil
  ns.Print("%s left the lobby.", sender)
  ns.HostRosterChanged()
  checkDone()
end

H.READY = function(sender, id, flag)
  local l = ns.lobby
  if not (isHostOf(id) and l.state == "LOBBY" and l.players[sender]) then return end
  l.players[sender].ready = (flag == "1")
  ns.HostRosterChanged()
end

H.FINISH = function(sender, id, ms)
  local l = ns.lobby
  if not isHostOf(id) then return end
  local p = l.players[sender]
  if not p or p.status ~= "R" then return end
  if l.state ~= "RACING" and l.state ~= "COUNTDOWN" then return end
  l.finishCount = (l.finishCount or 0) + 1
  p.status, p.rank, p.ms = "F", l.finishCount, tonumber(ms)
  ns.Send("PLACE", l.id, "F", p.rank, p.ms or 0, ns.Clean(sender), "")
  ns.HostRosterChanged()
  checkDone()
end

H.VIOL = function(sender, id, reason)
  local l = ns.lobby
  if not isHostOf(id) then return end
  local p = l.players[sender]
  if not p or p.status ~= "R" then return end
  p.status, p.reason = "D", reason
  ns.Send("PLACE", l.id, "D", 0, 0, ns.Clean(sender), ns.Clean(reason, 30))
  ns.HostRosterChanged()
  checkDone()
end

H.RULES = function(sender, id, mount, taxi, arrow, secret, diff, range, stake)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  local r = l.rules
  r.mount, r.taxi, r.arrow, r.secret = mount == "1", taxi == "1", arrow == "1", secret == "1"
  l.diff, l.range = tonumber(diff) or l.diff, tonumber(range) or l.range
  stake = tonumber(stake) or 0
  if stake ~= (l.stake or 0) and not l.isHost and ns.AmIn() then
    if stake > 0 then
      local afford = stake <= GetMoney() and "" or " |cffff4040You do not have enough gold – please leave the lobby.|r"
      ns.Print("The host set a fixed stake of |cffffd100%s|r. Click \"Accept\".%s",
        ns.MoneyText(stake), afford)
    else
      ns.Print("The host removed the fixed stake – bets are free again.")
    end
  end
  l.stake = stake
  ns.UpdateUI()
end

H.HIDDEN = function(sender, id, dist)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  ns.Print("Destination rolled: |cffffd100secret|r (approx. %d yards) – revealed at the start.", tonumber(dist) or 0)
  if l.isHost then ns.UpdateUI() return end -- der Host kennt das echte Ziel schon
  l.dest = { hidden = true, name = "???", dist = tonumber(dist) }
  l.destRevealed = false
  ns.UpdateUI()
end

H.PLACE = function(sender, id, kind, rank, ms, name, reason)
  if not fromHost(id, sender) then return end
  if kind == "F" then
    rank = tonumber(rank) or 0
    local color = rank == 1 and "|cffffd100" or (rank <= 3 and "|cffe0e0e0" or "|cffb0b0b0")
    ns.Announce(("%s#%d %s|r finished – %s"):format(color, rank, name or "?", ns.FormatTime(tonumber(ms))),
      rank == 1)
  elseif kind == "D" and name ~= ns.MyName() then -- eigene DQ wurde schon lokal gemeldet
    ns.Print("%s disqualified: %s", name or "?", reason or "?")
  end
end

H.DEST = function(sender, id, mapID, x, y, radius, name, dist, quiet)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  mapID = tonumber(mapID)
  if not mapID or mapID == 0 then
    l.dest = nil
    ns.UpdateUI()
    return
  end
  local d = { mapID = mapID, x = tonumber(x) / 10000, y = tonumber(y) / 10000,
    radius = tonumber(radius) or 30, name = name or "?", dist = tonumber(dist) }
  d.key = l.dest and l.isHost and l.dest.key or (mapID .. ":" .. d.name)
  d.inst, d.wx, d.wy = ns.WorldPos(d.mapID, d.x, d.y)
  l.dest = d
  if quiet ~= "1" then
    l.destRevealed = true
    ns.Print("Destination: |cffffd100%s|r (approx. %d yards)", ns.DestName(d), d.dist or 0)
  end
  ns.UpdateUI()
end

H.ROSTER = function(sender, id, seq, part, total, data)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  part, total = tonumber(part), tonumber(total)
  if not part or not total then return end
  if l.rosterSeq ~= seq then
    l.rosterSeq = seq
    l.rosterParts = {}
  end
  l.rosterParts[part] = data or ""
  for k = 1, total do
    if not l.rosterParts[k] then return end
  end
  if not l.isHost then -- der Host behält seine eigene, verbindliche Liste
    local players = {}
    for k = 1, total do
      for entry in l.rosterParts[k]:gmatch("[^;]+") do
        local name, ready, level, status, ms, rank, reason, bet = strsplit("~", entry)
        players[name] = {
          ready = ready == "1", level = tonumber(level), status = status, bet = tonumber(bet) or 0,
          ms = tonumber(ms) ~= 0 and tonumber(ms) or nil,
          rank = tonumber(rank) ~= 0 and tonumber(rank) or nil,
          reason = reason ~= "" and reason or nil,
        }
      end
    end
    l.players = players
    ns.CheckRaise(l)
  end
  l.rosterParts = {}
  if l.state == "FINISHED" and not l.resultsPrinted then
    l.resultsPrinted = true
    ns.PrintResults()
  end
  ns.UpdateUI()
end

H.START = function(sender, id, secs, inst, wx, wy, blizz)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  secs = tonumber(secs) or COUNTDOWN
  l.state = "COUNTDOWN"
  l.resultsPrinted = nil
  l.dists = {}
  if l.rules.secret then l.destRevealed = false end
  -- Der Host startet den WoW-Countdown erst beim Echo, also zeitgleich mit den anderen Clients
  if l.isHost and blizz == "1" then pcall(C_PartyInfo.DoCountdown, secs) end
  if not ns.AmIn() then ns.UpdateUI() return end
  wipe(me)
  me.goAt = GetTime() + secs
  me.racing = true
  tick:Show()
  me.startPos = ns.PlayerPos()
  local mine = l.players[ns.MyName()]
  if mine and (mine.bet or 0) > GetMoney() then
    ns.Print("|cffff4040Warning:|r You have less gold than your bet (%s).", ns.MoneyText(mine.bet))
  end
  ns.HideUI()
  ns.ShowCountdown(me.goAt, blizz == "1")
  ns.UpdateUI()
  local sp = me.startPos
  if not sp then ns.Violation("Position unknown") return end
  local d = ns.Dist(sp.inst, sp.wx, sp.wy, tonumber(inst), tonumber(wx), tonumber(wy))
  if not d or d > START_RADIUS then ns.Violation("Not at the start") end
end

H.END = function(sender, id, raceNo)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  l.state = "FINISHED"
  l.raceNo = tonumber(raceNo) or 0
  me.racing = false
  ns.HideRaceFrames() -- die Abstandsliste bleibt mit dem Endergebnis stehen
  ns.UpdateBoard()
  ns.UpdateUI()
end

H.ABORT = function(sender, id)
  if not fromHost(id, sender) then return end
  local l = ns.lobby
  l.state = "LOBBY"
  stopRace()
  ns.Print("The host aborted the race.")
  ns.UpdateUI()
end

H.CLOSE = function(sender, id)
  if not fromHost(id, sender) then return end
  clearLobby("The host closed the lobby.")
end

------------------------------------------------------------------------
-- Renn-Ticker (alle 0,1 s); läuft nur, solange man selbst im Rennen ist
------------------------------------------------------------------------
local acc = 0
tick:SetScript("OnUpdate", function(self, elapsed)
  acc = acc + elapsed
  if acc < 0.1 then return end
  acc = 0
  local l = ns.lobby
  if not (l and me.racing) then self:Hide() return end
  local now = GetTime()
  local p = ns.PlayerPos()

  if now < me.goAt then -- Countdown: Fehlstart erkennen
    local sp = me.startPos
    if p and sp then
      local moved = ns.Dist(p.inst, p.wx, p.wy, sp.inst, sp.wx, sp.wy)
      if not moved or moved > FALSESTART_YARDS then ns.Violation("False start") end
    end
    return
  end

  if not me.started then
    me.started = true
    if l.state == "COUNTDOWN" then l.state = "RACING" end
    ns.ShowBoard()
    l.destRevealed = true
    ns.ShowHUD()
    if l.dest then
      ns.Announce(("GO! Destination: |cffffd100%s|r (approx. %d yards)"):format(ns.DestName(l.dest), l.dest.dist or 0), true)
    end
    ns.UpdateUI()
  end

  if not l.rules.taxi and UnitOnTaxi("player") then return ns.Violation("Used a flight path") end
  if not l.rules.mount and IsMounted() then return ns.Violation("Used a mount") end

  local d = l.dest
  me.dist = nil
  if p and d and d.inst and p.inst == d.inst then
    me.dist = ns.Dist(p.inst, p.wx, p.wy, d.inst, d.wx, d.wy)
    -- Ziel erreicht: im Zielradius ODER in der gleichnamigen Subzone/Zone
    -- (fängt ungenaue Schätzkoordinaten der Datenbank ab)
    local arrived = me.dist <= d.radius or ns.AtDestinationByName(d)
    if arrived and not UnitIsDeadOrGhost("player") then
      me.racing, me.finished = false, true
      local ms = math.floor((now - me.goAt) * 1000)
      ns.Send("FINISH", l.id, ms) -- die Ankunftsmeldung (PLACE) kommt vom Host für alle
      if SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK) end
      ns.UpdateHUD(p)
      C_Timer.After(4, function() if not me.racing then ns.HideHUD() end end)
      ns.UpdateUI()
      return
    end
  end
  -- eigene Entfernung regelmäßig an die Gruppe melden (für die Abstandsliste)
  local interval = IsInRaid() and 3 or 2
  if now - (me.lastDistSent or 0) >= interval then
    me.lastDistSent = now
    ns.Send("DIST", l.id, me.dist and math.floor(me.dist) or -1)
  end
  ns.UpdateHUD(p)
end)

-- DIST id|yards: Entfernung eines Teilnehmers zum Ziel (-1 = unbekannt, z. B. anderer Kontinent)
H.DIST = function(sender, id, yards)
  local l = ns.lobby
  if not (l and l.id == id and l.players[sender]) then return end
  l.dists = l.dists or {}
  l.dists[sender] = { yards = tonumber(yards), t = GetTime() }
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
  if unit == "player" and me.racing and BANNED_SPELLS[spellID] then
    ns.Violation("Teleport/Hearthstone")
  end
end)

ns.On("GROUP_ROSTER_UPDATE", function()
  local l = ns.lobby
  if l and not l.isHost and not IsInGroup() then clearLobby("Left the group – lobby closed.") end
end)

-- Heartbeat des Hosts / Timeout beim Client
C_Timer.NewTicker(HEARTBEAT, function()
  local l = ns.lobby
  if not l then return end
  if l.isHost then
    sendHeartbeat()
  elseif GetTime() - l.lastHost > HOST_TIMEOUT then
    clearLobby("Host no longer reachable – lobby closed.")
  end
end)
