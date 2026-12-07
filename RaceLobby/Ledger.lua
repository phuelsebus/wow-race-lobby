-- RaceLobby – Einsätze und Kassenbuch
-- Das Addon bewegt kein Gold. Nach einem Rennen wird nur notiert, wer wem wie viel schuldet:
-- Jeder Spieler mit Einsatz schuldet dem Gewinner seinen Einsatz. Gewinner ist der bestplatzierte
-- Spieler, der selbst etwas gesetzt hat. Kommt niemand mit Einsatz ins Ziel, schuldet niemand etwas.
-- Alle Clients berechnen die Einträge aus derselben Endergebnis-Liste, deshalb sind die IDs überall
-- gleich und "beglichen" kann per Addon-Nachricht (SETTLE) abgeglichen werden.
local ADDON, ns = ...
local H = ns.handlers

function ns.MoneyText(copper)
  copper = math.floor(copper or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end

function ns.Pot(l)
  local sum = 0
  for _, p in pairs(l.players) do sum = sum + (p.bet or 0) end
  return sum
end

-- Regel: Alle Teilnehmer müssen genau den höchsten Einsatz setzen, bevor gestartet werden kann.
local function maxBet(l)
  local max = 0
  for _, p in pairs(l.players) do max = math.max(max, p.bet or 0) end
  return max
end

-- Pflichteinsatz: der feste Einsatz des Hosts, sonst der höchste Einsatz
function ns.RequiredBet(l)
  if (l.stake or 0) > 0 then return l.stake end
  return maxBet(l)
end

-- Rückgabe: alle gleich?, Liste der Spieler mit falschem Einsatz, Pflichteinsatz
function ns.BetsMatched(l)
  local max, missing = ns.RequiredBet(l), {}
  if max > 0 then
    for name, p in pairs(l.players) do
      if (p.bet or 0) ~= max then missing[#missing + 1] = name end
    end
  end
  table.sort(missing)
  return #missing == 0, missing, max
end

-- Hinweis, wenn jemand erhöht hat und der eigene Einsatz darunter liegt
function ns.CheckRaise(l)
  if l.state ~= "LOBBY" then return end
  if (l.stake or 0) > 0 then l.lastMaxBet = l.stake return end -- fester Einsatz: Hinweis kommt aus RULES
  local max = maxBet(l)
  local mine = l.players[ns.MyName()]
  if max > (l.lastMaxBet or 0) and mine and (mine.bet or 0) < max then
    local afford = max <= GetMoney() and "" or " |cffff4040(you do not have enough gold)|r"
    ns.Print("Bet raised to |cffffd100%s|r – click \"Call\" or leave the lobby.%s",
      ns.MoneyText(max), afford)
  end
  l.lastMaxBet = max
end

-- Auf den höchsten Einsatz erhöhen, wenn genug Gold da ist
function ns.CallBet()
  local l = ns.lobby
  if not l then return end
  local max = ns.RequiredBet(l)
  if max <= 0 then return end
  if max > GetMoney() then
    ns.Print("You only have %s – not enough for %s. You will have to leave the lobby.",
      ns.MoneyText(GetMoney()), ns.MoneyText(max))
    return
  end
  ns.PlaceBet(math.floor(max / 10000))
end

local function findEntry(id)
  for _, e in ipairs(ns.db.ledger) do
    if e.id == id then return e end
  end
end

-- Wird einmal pro Rennen aufgerufen, sobald das Endergebnis da ist (Race.lua: PrintResults)
function ns.RecordPayout(l)
  local pot = ns.Pot(l)
  if pot <= 0 then return end
  local winner, best
  for name, p in pairs(l.players) do
    if p.status == "F" and (p.bet or 0) > 0 and p.rank and (not best or p.rank < best) then
      winner, best = name, p.rank
    end
  end
  if not winner then
    ns.Announce("Nobody with a bet finished – no payout, nobody owes anything.")
    return
  end

  local raceKey = l.id .. ":" .. (l.raceNo or 0)
  local raceName = l.dest and ns.DestName(l.dest) or "?"
  for name, p in pairs(l.players) do
    if name ~= winner and (p.bet or 0) > 0 then
      local id = raceKey .. ":" .. name
      if not findEntry(id) then
        table.insert(ns.db.ledger, { id = id, date = date("%Y-%m-%d %H:%M"), race = raceName,
          from = name, to = winner, amount = p.bet, settled = false })
      end
    end
  end

  ns.Announce(("The pot of %s goes to %s!"):format(ns.MoneyText(pot), winner), true)
  local me = ns.MyName()
  local mine = l.players[me]
  if me == winner then
    ns.Print("You win %s (%s of it your own bet). Open claims: /mirage ledger",
      ns.MoneyText(pot), ns.MoneyText(mine and mine.bet or 0))
  elseif mine and (mine.bet or 0) > 0 then
    ns.Print("You owe %s |cffffd100%s|r. Ledger: /mirage ledger", winner, ns.MoneyText(mine.bet))
  end
  ns.UpdateLedger()
end

function ns.SettleEntry(id)
  local e = findEntry(id)
  if not e or e.settled then return end
  e.settled, e.settledDate = true, date("%Y-%m-%d %H:%M")
  if ns.GroupChannel() then ns.Send("SETTLE", id) end -- die andere Seite bekommt es mit, wenn sie in der Gruppe ist
  ns.UpdateLedger()
end

H.SETTLE = function(sender, id)
  local e = findEntry(id)
  if not e or e.settled then return end
  if sender ~= e.from and sender ~= e.to then return end -- nur Beteiligte dürfen abhaken
  e.settled, e.settledDate = true, date("%Y-%m-%d %H:%M")
  if sender ~= ns.MyName() then
    ns.Print("Ledger: %s to %s (%s) was marked as settled by %s.", e.from, e.to,
      ns.MoneyText(e.amount), sender)
  end
  ns.UpdateLedger()
end

------------------------------------------------------------------------
-- Ledger window: two summary tiles (owed to you / you owe), then one card per open entry
------------------------------------------------------------------------
local ROWS = 8
local ROW_H = 42
local WIDTH = 480
local lf
local rows = {}

local function tile(parent, label, color, point, x, y)
  local T = ns.T
  local t = T.Frame(parent)
  t:SetSize((WIDTH - 38) / 2, 60)
  t:SetPoint(point, x, y)
  T.Panel(t, T.C.card, { color[1], color[2], color[3], 0.25 }, 9)
  local bar = t:CreateTexture(nil, "ARTWORK")
  bar:SetColorTexture(color[1], color[2], color[3], 1)
  bar:SetPoint("TOPLEFT", 8, -12)
  bar:SetPoint("BOTTOMLEFT", 8, 12)
  bar:SetWidth(3)
  t.label = T.Text(t, 10, { head = true, color = color })
  t.label:SetPoint("TOPLEFT", 20, -12)
  t.label:SetText(label)
  t.value = T.Text(t, 20, { head = true })
  t.value:SetPoint("TOPLEFT", 20, -28)
  return t
end

local function build()
  if lf then return end
  local T, C = ns.T, ns.T.C
  lf = T.Window("RaceLobbyLedger", WIDTH, 400, { strata = "DIALOG", title = "LEDGER",
    subtitle = "Mirage Raceway  ·  Bookmaker's office", top = -120 })
  local top = lf.top

  lf.summary = T.Text(lf, 12, { color = C.muted })
  lf.summary:SetPoint("TOPLEFT", lf.logoRight, top - 12)
  lf.tileIn = tile(lf, "OWED TO YOU", C.green, "TOPLEFT", 14, top - 40)
  lf.tileOut = tile(lf, "YOU OWE", C.red, "TOPRIGHT", -14, top - 40)
  T.Section(lf, "OPEN ENTRIES", 14, top - 114)

  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, lf)
    row:SetPoint("TOPLEFT", 14, top - 132 - (i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", -14, top - 132 - (i - 1) * ROW_H)
    row:SetHeight(ROW_H - 5)
    T.Panel(row, { 1, 1, 1, 0.035 }, { 1, 1, 1, 0.05 }, 8)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetTexture(T.MEDIA .. "circle")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 8, 0)
    row.sign = T.Text(row, 15, { head = true, justify = "CENTER", color = { 0.08, 0.07, 0.08 } })
    row.sign:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
    row.main = T.Text(row, 13)
    row.main:SetPoint("TOPLEFT", 42, -5)
    row.main:SetPoint("RIGHT", -104, 0)
    row.sub = T.Text(row, 11, { color = C.muted })
    row.sub:SetPoint("TOPLEFT", 42, -21)
    row.sub:SetPoint("RIGHT", -104, 0)
    row.btn = T.Button(row, "Settled", 88, 24, "success")
    row.btn:SetPoint("RIGHT", -7, 0)
    rows[i] = row
  end
  lf.empty = T.Text(lf, 13, { color = C.muted, justify = "CENTER" })
  lf.empty:SetPoint("TOP", 0, top - 146)
  lf.empty:SetText("All square – no open entries.")
  lf.more = T.Text(lf, 11, { color = C.muted, wrap = true })
  lf.more:SetPoint("BOTTOMLEFT", 16, 14)
  lf.more:SetPoint("RIGHT", -16, 0)
  lf:SetScript("OnShow", function() ns.UpdateLedger() end)
  lf:Hide()
end

function ns.UpdateLedger()
  if not lf or not lf:IsShown() then return end
  local C, HEX = ns.T.C, ns.T.HEX
  local me = ns.MyName()
  local open, plus, minus = {}, 0, 0
  for i = #ns.db.ledger, 1, -1 do -- newest first
    local e = ns.db.ledger[i]
    if not e.settled and (e.from == me or e.to == me) then
      open[#open + 1] = e
      if e.to == me then plus = plus + e.amount else minus = minus + e.amount end
    end
  end
  lf.summary:SetText(#open == 0 and "Nothing outstanding" or
    (#open == 1 and "1 open entry" or (#open .. " open entries")))
  lf.tileIn.value:SetText((plus > 0 and HEX.green or HEX.muted) .. ns.MoneyText(plus) .. "|r")
  lf.tileOut.value:SetText((minus > 0 and HEX.red or HEX.muted) .. ns.MoneyText(minus) .. "|r")
  lf.empty:SetShown(#open == 0)

  for i = 1, ROWS do
    local row, e = rows[i], open[i]
    if e then
      local incoming = e.to == me
      local c = incoming and C.green or C.red
      row.icon:SetVertexColor(c[1], c[2], c[3])
      row.sign:SetText(incoming and "+" or "-")
      if incoming then
        row.main:SetText(("%s owes you %s%s|r"):format(e.from, HEX.green, ns.MoneyText(e.amount)))
      else
        row.main:SetText(("You owe %s %s%s|r"):format(e.to, HEX.red, ns.MoneyText(e.amount)))
      end
      row.sub:SetText(("Race to %s  ·  %s"):format(e.race or "?", e.date or ""))
      row.btn:SetScript("OnClick", function() ns.SettleEntry(e.id) end)
      row:Show()
    else
      row:Hide()
    end
  end
  lf.more:SetText(#open > ROWS and ("+%d more open entries"):format(#open - ROWS) or
    "Hand the gold over by trade or mail, then click \"Settled\".")
  lf:SetHeight(-lf.top + 132 + math.max(1, math.min(#open, ROWS)) * ROW_H + 40)
end

function ns.ToggleLedger()
  build()
  lf:SetShown(not lf:IsShown())
end
