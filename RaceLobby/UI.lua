-- RaceLobby – Oberfläche im "Mirage Raceway"-Design: Lobby-Fenster, Countdown, Renn-HUD, Kopierfenster
local ADDON, ns = ...
local T = ns.T
local C, HEX = T.C, T.HEX

local ICON_READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local ICON_WAIT = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t"
local ROWS = 9
local ROW_H = 22
local WIDTH, HEIGHT = 430, 760
local STATE = {
  LOBBY     = { "LOBBY OPEN", C.green },
  COUNTDOWN = { "COUNTDOWN", C.accent },
  RACING    = { "RACE ON", C.accent },
  FINISHED  = { "FINISHED", C.gold },
}

local function playSound(kit)
  if SOUNDKIT and SOUNDKIT[kit] then pcall(PlaySound, SOUNDKIT[kit]) end
end

------------------------------------------------------------------------
-- Lobby-Fenster
------------------------------------------------------------------------
local f
local rows, actions, checks = {}, {}, {}

local function build()
  if f then return end
  f = T.Window("RaceLobbyFrame", WIDTH, HEIGHT, {
    title = "MIRAGE RACEWAY",
    subtitle = "RaceLobby " .. ns.VERSION .. "  ·  Goblin Racing League",
    top = -100,
  })
  f:Hide()
  local top = f.top

  -- Statuszeile rechts neben dem Logo, ganz rechts das Kassenbuch
  f.pill = T.Pill(f)
  f.pill:SetPoint("TOPLEFT", f.logoRight, top - 10)
  f.host = T.Text(f, 12, { color = C.muted })
  f.host:SetPoint("LEFT", f.pill, "RIGHT", 10, 0)

  -- Zielkarte
  local card = T.Frame(f)
  card:SetPoint("TOPLEFT", 14, top - 42)
  card:SetPoint("TOPRIGHT", -14, top - 42)
  card:SetHeight(72)
  T.Panel(card, C.card, { 1, 1, 1, 0.06 }, 9)
  local bar = card:CreateTexture(nil, "ARTWORK")
  bar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
  bar:SetPoint("TOPLEFT", 8, -12)
  bar:SetPoint("BOTTOMLEFT", 8, 12)
  bar:SetWidth(3)
  f.destLabel = T.Text(card, 10, { head = true, color = C.accent })
  f.destLabel:SetPoint("TOPLEFT", 20, -11)
  f.destLabel:SetText("DESTINATION")
  f.dest = T.Text(card, 18, { head = true, color = C.gold })
  f.dest:SetPoint("TOPLEFT", 20, -26)
  f.dest:SetPoint("RIGHT", -100, 0)
  f.destInfo = T.Text(card, 12, { color = C.muted })
  f.destInfo:SetPoint("TOPLEFT", 20, -51)
  f.destInfo:SetPoint("RIGHT", -12, 0)
  f.diffBadge = T.Pill(card)
  f.diffBadge:SetPoint("TOPRIGHT", -10, -10)
  f.rules = T.Text(f, 11, { color = C.muted })
  f.rules:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 4, -7)
  f.rules:SetPoint("RIGHT", card, "RIGHT")

  -- Strecke (nur Host in der Lobby)
  local setup = CreateFrame("Frame", nil, f)
  setup:SetPoint("TOPLEFT", 0, top - 140)
  setup:SetPoint("TOPRIGHT", 0, top - 140)
  setup:SetHeight(110)
  f.setup = setup
  T.Section(setup, "TRACK", 14, 0)
  local function rowLabel(label, y)
    local fs = T.Text(setup, 12, { color = C.muted })
    fs:SetPoint("TOPLEFT", 14, y)
    fs:SetText(label)
  end
  rowLabel("Difficulty", -26)
  rowLabel("Range", -58)
  f.diffSeg = T.Segmented(setup, ns.DIFF_NAMES, 192, 28, function(i) ns.SetDiff(i) end, { C.green, C.accent, C.red })
  f.diffSeg:SetPoint("TOPLEFT", 92, -18)
  f.rangeSeg = T.Segmented(setup, ns.RANGE_NAMES, 192, 28, function(i) ns.SetRange(i) end, { C.purple, C.purple, C.purple })
  f.rangeSeg:SetPoint("TOPLEFT", 92, -50)
  local function tip(frame, title, text)
    frame:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(title, 1, 0.8, 0.26)
      GameTooltip:AddLine(text, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end

  -- Destination card: the roll button and the "keep secret" switch belong together,
  -- so they share one framed box
  local rollBox = T.Frame(setup)
  rollBox:SetSize(128, 92)
  rollBox:SetPoint("TOPRIGHT", -14, -16)
  T.Panel(rollBox, C.card, { C.accent[1], C.accent[2], C.accent[3], 0.35 }, 9)
  f.roll = T.Button(rollBox, "ROLL\nDESTINATION", 112, 50, "primary", function() ns.RollDestination() end)
  f.roll.label:SetWordWrap(true)
  f.roll:SetPoint("TOP", 0, -8)
  tip(f.roll, "Roll destination", "Picks a random destination for the chosen difficulty and range. Click again to re-roll.")

  local ruleDefs = { { "mount", "Mount" }, { "taxi", "Flights" }, { "arrow", "Arrow" }, { "secret", "Keep secret" } }
  local ruleTips = {
    "Racers may use mounts. Off = mounting disqualifies.",
    "Racers may use flight paths. Off = taking a flight disqualifies.",
    "Show the direction arrow on the race HUD.",
    "Racers only see the distance of the rolled destination – its name is revealed at GO.",
  }
  for i, r in ipairs(ruleDefs) do
    local cb = T.Toggle(i == 4 and rollBox or setup, r[2], function(self) ns.SetRule(self.key, self:GetChecked()) end)
    if i == 4 then
      cb:SetPoint("BOTTOMLEFT", 10, 10)
    else
      cb:SetPoint("TOPLEFT", 16 + (i - 1) * 92, -92)
    end
    cb.key = r[1]
    tip(cb, r[2], ruleTips[i])
    checks[i] = cb
  end

  -- Fahrerliste (rutscht nach oben, wenn der Strecken-Abschnitt ausgeblendet ist)
  local list = CreateFrame("Frame", nil, f)
  list:SetSize(WIDTH, 24 + ROWS * ROW_H)
  f.list = list
  f.listHead = T.Section(list, "RACERS", 14, 0)
  f.listCount = T.Text(list, 11, { color = C.muted, justify = "RIGHT" })
  f.listCount:SetPoint("TOPRIGHT", -14, 0)
  f.listHead.line:SetPoint("RIGHT", f.listCount, "LEFT", -8, 0)
  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, list)
    row:SetPoint("TOPLEFT", 14, -18 - (i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", -14, -18 - (i - 1) * ROW_H)
    row:SetHeight(ROW_H - 3)
    T.Panel(row, { 1, 1, 1, 0.03 }, { 1, 1, 1, 0 }, 6)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetPoint("TOPLEFT", 4, -4)
    row.mark:SetPoint("BOTTOMLEFT", 4, 4)
    row.mark:SetWidth(3)
    row.mark:SetColorTexture(C.green[1], C.green[2], C.green[3], 1)
    row.left = T.Text(row, 13)
    row.left:SetPoint("LEFT", 14, 0)
    row.bet = T.Text(row, 12, { justify = "RIGHT" })
    row.bet:SetPoint("RIGHT", -124, 0)
    row.right = T.Text(row, 12, { justify = "RIGHT" })
    row.right:SetPoint("RIGHT", -10, 0)
    rows[i] = row
  end
  f.more = T.Text(list, 12, { color = C.muted })
  f.more:SetPoint("TOPLEFT", 24, -22)
  ns.On("PLAYER_MONEY", function() ns.UpdateUI() end)

  -- Einsatz-Karte
  local betCard = T.Frame(f)
  betCard:SetPoint("BOTTOMLEFT", 14, 100)
  betCard:SetPoint("BOTTOMRIGHT", -14, 100)
  betCard:SetHeight(74)
  T.Panel(betCard, C.card, { 1, 1, 1, 0.06 }, 9)
  f.betCard = betCard
  f.pot = T.Text(betCard, 15, { head = true, color = C.text })
  f.pot:SetPoint("TOPLEFT", 14, -11)
  f.pot:SetPoint("RIGHT", -130, 0)
  f.money = T.Text(betCard, 11, { color = C.muted, justify = "RIGHT" })
  f.money:SetPoint("TOPRIGHT", -14, -13)
  f.betLabel = T.Text(betCard, 12, { color = C.muted })
  f.betLabel:SetPoint("BOTTOMLEFT", 14, 17)
  f.bet = T.Input(betCard, 74, 26)
  f.bet:SetPoint("BOTTOMLEFT", 104, 10)
  f.bet:SetNumeric(true)
  f.bet:SetMaxLetters(7)
  f.bet:SetPlaceholder("Gold")
  local function isStakeHost()
    local l = ns.lobby
    return l and l.isHost and (l.stake or 0) > 0
  end
  local function doBet()
    if isStakeHost() then ns.SetStake(f.bet:GetText()) else ns.PlaceBet(f.bet:GetText()) end
    f.bet:ClearFocus()
  end
  f.bet:SetScript("OnEnterPressed", doBet)
  f.bet:HookScript("OnTextChanged", function(self, userInput)
    if not userInput then return end
    local max = math.floor(GetMoney() / 10000)
    local v = tonumber(self:GetText())
    if v and v > max then self:SetText(tostring(max)) end -- nie mehr als vorhanden eintippen
  end)
  f.betBtn = T.Button(betCard, "Bet", 72, 26, "ghost", doBet)
  f.betBtn:SetPoint("LEFT", f.bet, "RIGHT", 6, 0)
  f.betCall = T.Button(betCard, "Call", 140, 26, "primary", function() ns.CallBet() end)
  f.betCall:SetPoint("BOTTOMRIGHT", -10, 10)

  -- Host: fester Einsatz für alle (Schalter an = Betrag aus dem Feld bzw. eigener Einsatz)
  f.stakeCheck = T.Toggle(betCard, "Fixed for all", function(self)
    local l = ns.lobby
    if not l then return end
    if self:GetChecked() then
      local amount = tonumber(f.bet:GetText())
      if not amount or amount <= 0 then
        local mine = l.players[ns.MyName()]
        amount = mine and math.floor((mine.bet or 0) / 10000) or 0
      end
      if amount <= 0 then
        ns.Print("Enter an amount first, then switch on \"Fixed for all\".")
      else
        ns.SetStake(amount)
      end
    else
      ns.SetStake(0)
    end
    ns.UpdateUI()
  end)
  f.stakeCheck:SetPoint("LEFT", f.betBtn, "RIGHT", 14, 0)

  -- Einladen
  f.invite = T.Input(f, 284, 28)
  f.invite:SetPoint("BOTTOMLEFT", 14, 62)
  f.invite:SetPlaceholder("Name to invite ...")
  local function doInvite()
    ns.Invite(f.invite:GetText())
    f.invite:SetText("")
    f.invite:ClearFocus()
  end
  f.invite:SetScript("OnEnterPressed", doInvite)
  f.inviteBtn = T.Button(f, "Invite", 104, 28, "ghost", doInvite)
  f.inviteBtn:SetPoint("LEFT", f.invite, "RIGHT", 6, 0)

  -- Aktionen
  local foot = T.Line(f)
  foot:SetPoint("BOTTOMLEFT", 1, 52)
  foot:SetPoint("BOTTOMRIGHT", -1, 52)
  for i = 1, 2 do
    local b = T.Button(f, "", 132, 32, "ghost")
    b:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 138, 12)
    actions[i] = b
  end
  f.ledgerBtn = T.Button(f, "Ledger", 120, 32, "ghost", function() ns.ToggleLedger() end)
  f.ledgerBtn:SetPoint("BOTTOMRIGHT", -14, 12)

  f:SetScript("OnShow", function() ns.UpdateUI() end)
end

-- list = { { Text, Funktion, aktiv?, Art } }
local function setActions(list)
  for i = 1, 2 do
    local b, a = actions[i], list[i]
    if a then
      b:SetText(a[1])
      b:SetScript("OnClick", a[2])
      b:SetKind(a[4] or (i == 1 and "primary" or "ghost"))
      b:SetEnabled(a[3] ~= false)
      b:Show()
    else
      b:Hide()
    end
  end
end

local function yn(v) return v and (HEX.green .. "on|r") or (HEX.red .. "off|r") end

local function statusText(l, name, p)
  if l.state == "LOBBY" then
    if name == l.host then return HEX.accent .. "HOST|r" end
    return p.ready and (ICON_READY .. " " .. HEX.green .. "ready|r") or (ICON_WAIT .. " " .. HEX.muted .. "waiting|r")
  end
  if p.status == "F" then
    local medal = ({ "|cffffd100", "|cffd9d9e6", "|cffe0915a" })[p.rank or 0] or HEX.text
    return ("%s#%d|r  %s"):format(medal, p.rank or 0, ns.FormatTime(p.ms))
  end
  if p.status == "D" then return HEX.red .. "DQ|r " .. HEX.muted .. (p.reason or "") .. "|r" end
  if p.status == "X" then return HEX.muted .. "did not finish|r" end
  if p.status == "R" then return HEX.gold .. "racing ...|r" end
  return ""
end

function ns.UpdateUI()
  if not f or not f:IsShown() then return end
  local l = ns.lobby
  local isHost = l and l.isHost
  local editable = isHost and l.state == "LOBBY"

  if not l then
    f.pill:Set("NO LOBBY", C.muted)
    f.host:SetText("")
    f.dest:SetText("Ready for the starting line?")
    f.destInfo:SetText(IsInGroup() and "Create a lobby – group members with the addon can join."
      or "Invite players to your group. Without a group it runs as a solo test.")
    f.diffBadge:Hide()
    f.rules:SetText("")
  else
    local st = STATE[l.state] or { l.state, C.muted }
    f.pill:Set(st[1], st[2])
    f.host:SetText("Host: " .. HEX.text .. (l.host or "?") .. "|r" .. (isHost and " (you)" or ""))
    local d = l.dest
    f.diffBadge:Set((ns.DIFF_NAMES[l.diff or 2] or "?"):upper(), ({ C.green, C.gold, C.red })[l.diff or 2] or C.gold)
    f.diffBadge:Show()
    if not d then
      f.dest:SetText(HEX.muted .. "not rolled yet|r")
      f.destInfo:SetText(editable and "Pick difficulty and range, then \"Roll destination\"." or "The host is about to roll a destination.")
    else
      f.dest:SetText(l.destRevealed and ns.DestName(d) or "??? (secret)")
      f.destInfo:SetText(("approx. %d yards as the crow flies%s"):format(d.dist or 0,
        l.destRevealed and "" or "  ·  revealed at the start"))
    end
    f.rules:SetText(("Mount %s   Flights %s   Arrow %s   Secret %s"):format(yn(l.rules.mount),
      yn(l.rules.taxi), yn(l.rules.arrow), yn(l.rules.secret)))
  end

  local show = editable and true or false
  f.setup:SetShown(show)
  f.list:ClearAllPoints()
  f.list:SetPoint("TOPLEFT", 0, f.top - (show and 262 or 146))
  f.diffSeg:SetSelected(l and l.diff)
  f.rangeSeg:SetSelected(l and l.range)
  for _, cb in ipairs(checks) do
    if l then cb:SetChecked(l.rules[cb.key]) end
  end

  local list = l and ns.SortedPlayers(l) or {}
  local maxBet = l and ns.RequiredBet(l) or 0 -- fester Einsatz oder höchster Einsatz
  local matched = not l or ns.BetsMatched(l)
  local myName = ns.MyName()
  f.listCount:SetText(l and (#list .. (#list == 1 and " racer" or " racers")) or "")
  for i = 1, ROWS do
    local row, e = rows[i], list[i]
    if e then
      local mine = e.name == myName
      if mine then
        T.Panel(row, { C.green[1], C.green[2], C.green[3], 0.12 }, { C.green[1], C.green[2], C.green[3], 0.25 })
      else
        T.Panel(row, { 1, 1, 1, i % 2 == 1 and 0.045 or 0.02 }, { 1, 1, 1, 0 })
      end
      row.mark:SetShown(mine)
      row.left:SetText(("%s%s|r  %s%d|r"):format(mine and HEX.green or HEX.text, e.name, HEX.muted, e.p.level or 0))
      if maxBet > 0 then -- grün = mitgegangen, rot = Einsatz zu niedrig
        local ok = (e.p.bet or 0) == maxBet
        row.bet:SetText((ok and HEX.green or HEX.red) .. ns.MoneyText(e.p.bet or 0) .. "|r")
      else
        row.bet:SetText("")
      end
      row.right:SetText(statusText(l, e.name, e.p))
      row:Show()
    else
      row:Hide()
    end
  end
  if not l then
    f.more:SetText("No racers on the grid yet.")
    f.more:SetPoint("TOPLEFT", 24, -22)
  else
    f.more:SetText(#list > ROWS and ("+%d more"):format(#list - ROWS) or "")
    f.more:SetPoint("TOPLEFT", 24, -22 - math.min(#list, ROWS) * ROW_H)
  end

  local inLobby = ns.AmIn()

  -- Einsatz-Karte
  local canBet = l and inLobby and l.state == "LOBBY" or false
  f.betCard:SetShown(l and true or false)

  -- Fensterhöhe an die Fahrerzahl anpassen (keine leere Fläche unter der Liste)
  local shownRows = math.max(1, math.min(#list, ROWS))
  local listH = 18 + shownRows * ROW_H + ((not l or #list > ROWS) and 20 or 4)
  local bottomH = l and 182 or 100
  f:SetHeight(-f.top + (show and 262 or 146) + listH + bottomH)
  if l then
    local fixed = (l.stake or 0) > 0
    if maxBet == 0 then
      f.pot:SetText("POT  " .. HEX.gold .. ns.MoneyText(0) .. "|r  " .. HEX.muted .. "no bets|r")
    else
      f.pot:SetText(("POT  %s%s|r  %s%s each%s|r%s"):format(HEX.gold, ns.MoneyText(ns.Pot(l)), HEX.muted,
        ns.MoneyText(maxBet), fixed and ", fixed" or "",
        matched and "" or ("  " .. HEX.red .. (fixed and "not everyone accepted" or "not everyone called") .. "|r")))
    end
  end
  local mine = l and l.players[myName]
  local fixed = l and (l.stake or 0) > 0 or false
  local needsCall = canBet and maxBet > 0 and mine and (mine.bet or 0) ~= maxBet or false
  if isHost then
    -- Host: Betrag eingeben; mit Haken "Fixed for all" wird er zum festen Einsatz
    f.betLabel:SetText(fixed and "Fixed stake" or "Bet (gold)")
    f.betBtn:SetText(fixed and "Change" or "Bet")
    f.betLabel:SetShown(canBet)
    f.bet:SetShown(canBet)
    f.betBtn:SetShown(canBet)
    f.stakeCheck:SetShown(canBet)
    f.stakeCheck:SetChecked(fixed)
    f.betCall:Hide()
  elseif fixed then
    -- Spieler bei festem Einsatz: nur annehmen (oder die Lobby verlassen)
    f.betLabel:SetText(("Fixed stake: %s%s|r"):format(HEX.gold, ns.MoneyText(maxBet)))
    f.betLabel:SetShown(canBet)
    f.bet:Hide()
    f.betBtn:Hide()
    f.stakeCheck:Hide()
    f.betCall:SetShown(needsCall)
    f.betCall:SetText("Accept")
    f.betCall:SetEnabled(maxBet <= GetMoney())
  else
    f.betLabel:SetText("Bet (gold)")
    f.betBtn:SetText("Bet")
    f.betLabel:SetShown(canBet)
    f.bet:SetShown(canBet)
    f.betBtn:SetShown(canBet)
    f.stakeCheck:Hide()
    f.betCall:SetShown(needsCall)
    f.betCall:SetText(("Call %s"):format(ns.MoneyText(maxBet)))
    f.betCall:SetEnabled(maxBet <= GetMoney())
  end
  f.money:SetShown(canBet)
  f.money:SetText(("Your gold: %s%s|r"):format(HEX.text, ns.MoneyText(GetMoney())))

  if not l then
    setActions({ { "Create lobby", ns.CreateLobby } })
  elseif isHost then
    if l.state == "LOBBY" then
      setActions({ { "START", ns.StartRace, l.dest ~= nil and matched }, { "Close lobby", ns.LeaveLobby, true, "danger" } })
    elseif l.state == "FINISHED" then
      setActions({ { "New round", ns.NewRound }, { "Close lobby", ns.LeaveLobby, true, "danger" } })
    else
      setActions({ { "Abort", ns.AbortRace, true, "danger" }, { "Give up", ns.GiveUp, ns.me.racing and true or false } })
    end
  elseif not inLobby then
    setActions({ { "Join", ns.JoinLobby, l.state == "LOBBY" }, { "Ignore", ns.LeaveLobby } })
  elseif l.state == "LOBBY" then
    local p = l.players[myName]
    setActions({ { p and p.ready and "Not ready" or "Ready", ns.ToggleReady, true, p and p.ready and "ghost" or "primary" },
      { "Leave", ns.LeaveLobby, true, "danger" } })
  elseif l.state == "FINISHED" then
    setActions({ { "Leave", ns.LeaveLobby, true, "danger" } })
  else
    setActions({ { "Give up", ns.GiveUp, ns.me.racing and true or false, "danger" } })
  end
end

function ns.ShowUI()
  build()
  f:Show()
end

function ns.ToggleUI()
  build()
  f:SetShown(not f:IsShown())
end

function ns.HideUI()
  if f then f:Hide() end
end

-- Große Bildschirmmeldung im Stil einer Schlachtzugswarnung – nur lokal, braucht also
-- keine Leiter-/Assistentenrechte und schreibt nichts in den Gruppenchat.
function ns.Announce(msg, loud)
  if RaidNotice_AddMessage and RaidWarningFrame then
    local info = ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.28, b = 0 }
    RaidNotice_AddMessage(RaidWarningFrame, msg, info)
  else
    UIErrorsFrame:AddMessage(msg, 1, 0.82, 0)
  end
  ns.Print(msg)
  playSound(loud and "RAID_WARNING" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
end

------------------------------------------------------------------------
-- Countdown in the style of motorsport start lights: five lamps turn red one by one
-- during the last five seconds, then all go green at GO and the destination is revealed.
-- If the WoW countdown (/cd) is running, its numbers stay on screen and we only show the lamps.
------------------------------------------------------------------------
local cd
local LAMPS = 5
local LAMP_OFF = { 0.20, 0.18, 0.21 }

local function setLamp(lamp, c, glow)
  lamp.core:SetVertexColor(c[1], c[2], c[3])
  lamp.glow:SetVertexColor(c[1], c[2], c[3], glow and 0.4 or 0)
end

local function buildCountdown()
  cd = CreateFrame("Frame", nil, UIParent)
  cd:SetSize(320, 196)
  cd:SetPoint("CENTER", 0, 120)
  cd:SetFrameStrata("HIGH")
  cd.inner = CreateFrame("Frame", nil, cd)
  cd.inner:SetAllPoints()
  T.Shadow(cd.inner, 18, { 0, 0, 0, 0.6 })
  T.Panel(cd.inner, { 0.06, 0.055, 0.068, 0.9 }, { C.accent[1], C.accent[2], C.accent[3], 0.35 }, 12)
  local flag = T.Checker(cd.inner, 6, 0.9)
  flag:SetPoint("TOPLEFT", 12, -1)
  flag:SetPoint("TOPRIGHT", -12, -1)
  flag:Fit(296)
  local logo = cd.inner:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(T.MEDIA .. "logo")
  logo:SetSize(34, 34)
  logo:SetPoint("TOPLEFT", 10, -12)
  cd.label = T.Text(cd.inner, 12, { head = true, color = C.gold })
  cd.label:SetPoint("TOPLEFT", 50, -16)
  cd.label:SetText("MIRAGE RACEWAY")
  cd.sub = T.Text(cd.inner, 11, { color = C.muted })
  cd.sub:SetPoint("TOPLEFT", 50, -31)
  cd.num = CreateFrame("Frame", nil, cd.inner) -- own frame so the number can be scaled
  cd.num:SetSize(240, 76)
  cd.num:SetPoint("CENTER", 0, 8)
  cd.text = cd.num:CreateFontString(nil, "OVERLAY")
  T.SetFont(cd.text, true, 64, "THICKOUTLINE")
  cd.text:SetPoint("CENTER")
  cd.dest = T.Text(cd.inner, 16, { head = true, flags = "OUTLINE", color = C.gold, justify = "CENTER" })
  cd.dest:SetPoint("TOP", cd.num, "BOTTOM", 0, 2)
  cd.lamps = {}
  local gap = 54          -- glow (44) + 10 px space, so the halos never touch
  for i = 1, LAMPS do
    local lamp = CreateFrame("Frame", nil, cd.inner)
    lamp:SetSize(30, 30)
    lamp:SetPoint("BOTTOM", (i - (LAMPS + 1) / 2) * gap, 16)
    lamp.glow = lamp:CreateTexture(nil, "BACKGROUND")
    lamp.glow:SetTexture(T.MEDIA .. "circle")
    lamp.glow:SetBlendMode("ADD")
    lamp.glow:SetSize(44, 44)
    lamp.glow:SetPoint("CENTER")
    local socket = lamp:CreateTexture(nil, "ARTWORK", nil, 1)
    socket:SetTexture(T.MEDIA .. "circle")
    socket:SetVertexColor(0.02, 0.02, 0.03)
    socket:SetAllPoints()
    lamp.core = lamp:CreateTexture(nil, "ARTWORK", nil, 2)
    lamp.core:SetTexture(T.MEDIA .. "circle")
    lamp.core:SetPoint("TOPLEFT", 3, -3)
    lamp.core:SetPoint("BOTTOMRIGHT", -3, 3)
    cd.lamps[i] = lamp
  end

  cd:SetScript("OnUpdate", function(self)
    local now = GetTime()
    local left = self.goAt - now
    if left > 0 then
      local n = math.ceil(left)
      if n ~= self.last then
        self.last, self.popAt = n, now
        if self.blizz then
          self.text:SetText("")
          self.sub:SetText("Get ready ...")
        else
          self.text:SetText(n)
          self.sub:SetText("Starting in")
          if n <= 3 then self.text:SetTextColor(1, 0.36, 0.18) else self.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
          playSound(n <= 3 and "RAID_WARNING" or "IG_MAINMENU_OPTION_CHECKBOX_ON")
        end
        for i = 1, LAMPS do -- lamp i lights up at LAMPS+1-i seconds left
          local on = n <= LAMPS and i <= LAMPS + 1 - n
          setLamp(self.lamps[i], on and { 1, 0.16, 0.12 } or LAMP_OFF, on)
        end
      end
    elseif left > -3 then
      if self.last ~= 0 then
        self.last, self.popAt = 0, now
        self.text:SetText("GO!")
        self.text:SetTextColor(C.green[1], C.green[2], C.green[3])
        self.sub:SetText("Race on!")
        local l = ns.lobby
        self.dest:SetText(l and l.dest and ns.DestName(l.dest) or "")
        for i = 1, LAMPS do setLamp(self.lamps[i], { 0.35, 1, 0.3 }, true) end
      end
    else
      self:Hide()
      return
    end
    -- short zoom after every change, fade out at the end
    local t = math.min(1, (now - (self.popAt or now)) / 0.25)
    self.num:SetScale(1 + 0.4 * (1 - t) * (1 - t))
    self.inner:SetAlpha(left < -2.3 and math.max(0, (3 + left) / 0.7) or 1)
  end)
end

-- blizz = true: the WoW countdown (/cd) is already running, so we show no numbers of our own
function ns.ShowCountdown(goAt, blizz)
  if not cd then buildCountdown() end
  cd.goAt, cd.last, cd.popAt, cd.blizz = goAt, nil, nil, blizz and true or false
  cd.num:SetScale(1)
  cd.text:SetText("")
  cd.dest:SetText("")
  cd.inner:SetAlpha(1)
  for i = 1, LAMPS do setLamp(cd.lamps[i], LAMP_OFF, false) end
  if not blizz then playSound("READY_CHECK") end
  cd:Show()
end

------------------------------------------------------------------------
-- Race HUD: compass with arrow, destination, distance, time, live position, progress bar
------------------------------------------------------------------------
local hud

local function thousands(n)
  local s = tostring(math.floor(n))
  while true do
    local r, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    s = r
    if k == 0 then return s end
  end
end

local function buildHUD()
  if hud then return end
  hud = T.Frame(UIParent, "RaceLobbyHUD")
  hud:SetSize(318, 92)
  hud:SetPoint("TOP", 0, -110)
  hud:SetFrameStrata("MEDIUM")
  T.Shadow(hud, 14, { 0, 0, 0, 0.55 })
  T.Panel(hud, { 0.05, 0.045, 0.055, 0.88 }, { 1, 1, 1, 0.10 }, 12)
  T.Movable(hud)
  local flag = T.Checker(hud, 4, 0.8)
  flag:SetPoint("TOPLEFT", 12, -1)
  flag:SetPoint("TOPRIGHT", -12, -1)
  flag:Fit(294)

  -- compass
  local dial = CreateFrame("Frame", nil, hud)
  dial:SetSize(66, 66)
  dial:SetPoint("LEFT", 12, -2)
  local rim = dial:CreateTexture(nil, "ARTWORK", nil, 0)
  rim:SetTexture(T.MEDIA .. "circle")
  rim:SetVertexColor(C.accent[1] * 0.55, C.accent[2] * 0.55, C.accent[3] * 0.55)
  rim:SetAllPoints()
  local face = dial:CreateTexture(nil, "ARTWORK", nil, 1)
  face:SetTexture(T.MEDIA .. "circle")
  face:SetVertexColor(0.09, 0.08, 0.1)
  face:SetPoint("TOPLEFT", 3, -3)
  face:SetPoint("BOTTOMRIGHT", -3, 3)
  hud.arrow = dial:CreateTexture(nil, "ARTWORK", nil, 3)
  hud.arrow:SetSize(42, 42)
  hud.arrow:SetPoint("CENTER")
  hud.arrow:SetTexture(T.MEDIA .. "arrow")
  hud.arrow:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
  hud.dial, hud.flag = dial, flag

  local x = 92
  local lbl = T.Text(hud, 9, { head = true, color = C.accent })
  hud.lbl = lbl
  lbl:SetPoint("TOPLEFT", x, -12)
  lbl:SetText("DESTINATION")
  hud.name = T.Text(hud, 14, { head = true, color = C.gold })
  hud.name:SetPoint("TOPLEFT", x, -24)
  hud.name:SetPoint("RIGHT", -78, 0)
  hud.dist = T.Text(hud, 24, { head = true, color = C.text })
  hud.dist:SetPoint("TOPLEFT", x, -42)
  hud.unit = T.Text(hud, 12, { color = C.muted })
  hud.unit:SetPoint("BOTTOMLEFT", hud.dist, "BOTTOMRIGHT", 4, 3)

  local tl = T.Text(hud, 9, { head = true, color = C.accent, justify = "RIGHT" })
  tl:SetPoint("TOPRIGHT", -14, -12)
  tl:SetText("TIME")
  hud.time = T.Text(hud, 14, { head = true, color = C.text, justify = "RIGHT" })
  hud.time:SetPoint("TOPRIGHT", -14, -24)
  local pl = T.Text(hud, 9, { head = true, color = C.accent, justify = "RIGHT" })
  pl:SetPoint("TOPRIGHT", -14, -44)
  pl:SetText("POS")
  hud.pos = T.Text(hud, 14, { head = true, color = C.text, justify = "RIGHT" })
  hud.pos:SetPoint("TOPRIGHT", -14, -56)

  hud.track = hud:CreateTexture(nil, "ARTWORK")
  hud.track:SetColorTexture(1, 1, 1, 0.08)
  hud.track:SetPoint("BOTTOMLEFT", x, 12)
  hud.track:SetPoint("BOTTOMRIGHT", -14, 12)
  hud.track:SetHeight(4)
  hud.fill = hud:CreateTexture(nil, "ARTWORK", nil, 1)
  hud.fill:SetPoint("TOPLEFT", hud.track, "TOPLEFT")
  hud.fill:SetPoint("BOTTOMLEFT", hud.track, "BOTTOMLEFT")
  hud:Hide()
end

-- Without the arrow rule the compass is left out entirely and the panel gets narrower
local function setHUDCompass(show)
  if hud.compass == show then return end
  hud.compass = show
  local x = show and 92 or 16
  local w = show and 318 or 242
  hud:SetWidth(w)
  hud.flag:Fit(w - 24)
  hud.dial:SetShown(show)
  hud.lbl:SetPoint("TOPLEFT", x, -12)
  hud.name:SetPoint("TOPLEFT", x, -24)
  hud.dist:SetPoint("TOPLEFT", x, -42)
  hud.track:SetPoint("BOTTOMLEFT", x, 12)
end

function ns.ShowHUD()
  buildHUD()
  hud:Show()
end

function ns.HideHUD()
  if hud then hud:Hide() end
end

-- live position: finished racers first, then everyone closer than us
local function livePosition(l, myDist)
  local me = ns.MyName()
  local total, ahead = 0, 0
  for name, p in pairs(l.players) do
    total = total + 1
    if name ~= me then
      if p.status == "F" then
        ahead = ahead + 1
      elseif p.status ~= "D" and p.status ~= "X" and myDist then
        local d = l.dists and l.dists[name]
        if d and d.yards and d.yards >= 0 and d.yards < myDist then ahead = ahead + 1 end
      end
    end
  end
  return ahead + 1, total
end

function ns.UpdateHUD(p)
  if not hud or not hud:IsShown() then return end
  local l = ns.lobby
  local d = l and l.dest
  local me = ns.me
  if not d then return end
  hud.name:SetText(ns.DestName(d))
  if me.goAt then hud.time:SetText(ns.FormatTime(math.max(0, (GetTime() - me.goAt) * 1000))) end

  local pct, color = 0, C.accent
  hud.unit:SetText("")
  if me.finished then
    hud.dist:SetText(HEX.green .. "FINISHED!|r")
    pct, color = 1, C.green
  elseif me.dist then
    hud.dist:SetText(thousands(me.dist))
    hud.unit:SetText("yards")
    if (d.dist or 0) > 0 then pct = math.max(0, math.min(1, 1 - me.dist / d.dist)) end
  elseif p and d.inst and p.inst ~= d.inst then
    hud.dist:SetText(HEX.muted .. "other continent|r")
  else
    hud.dist:SetText(HEX.muted .. "unknown|r")
  end
  hud.fill:SetColorTexture(color[1], color[2], color[3], 1)
  hud.fill:SetWidth(math.max(1, hud.track:GetWidth() * pct))
  hud.fill:SetShown(pct > 0)

  local mine = l.players[ns.MyName()]
  if mine and mine.status == "F" and mine.rank then
    local _, total = livePosition(l, nil)
    hud.pos:SetText(("%s%d|r%s/%d|r"):format(HEX.gold, mine.rank, HEX.muted, total))
  else
    local pos, total = livePosition(l, me.dist)
    hud.pos:SetText(("%d%s/%d|r"):format(pos, HEX.muted, total))
  end

  setHUDCompass(l.rules.arrow and true or false)
  local angle = l.rules.arrow and not me.finished and p and d.wx and p.inst == d.inst and ns.RelativeAngle(p, d.wx, d.wy)
  if angle then
    hud.arrow:SetRotation(angle)
    hud.arrow:Show()
  else
    hud.arrow:Hide()
  end
end

function ns.HideRaceFrames()
  ns.HideHUD()
  if cd then cd:Hide() end
end

------------------------------------------------------------------------
-- Kopierfenster (Export)
------------------------------------------------------------------------
local copy

function ns.ShowCopy(title, body)
  if not copy then
    copy = T.Window("RaceLobbyCopyFrame", 560, 400, { compact = true, strata = "DIALOG" })
    local box = T.Frame(copy)
    box:SetPoint("TOPLEFT", 10, copy.top - 6)
    box:SetPoint("BOTTOMRIGHT", -10, 10)
    T.Panel(box, { 0.03, 0.028, 0.035, 1 }, { 1, 1, 1, 0.1 })
    local sf = CreateFrame("ScrollFrame", "RaceLobbyCopyScroll", box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -28, 8)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    T.SetFont(eb, false, 13)
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetWidth(500)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() copy:Hide() end)
    sf:SetScrollChild(eb)
    copy.eb = eb
  end
  copy.title:SetText(title)
  copy.eb:SetText(body)
  copy:Show()
  copy.eb:SetFocus()
  copy.eb:HighlightText()
end
