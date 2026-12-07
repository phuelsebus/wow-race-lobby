-- RaceLobby – Race field: semi-transparent, draggable list of all racers and their distance
-- to the destination. Every client reports its own distance (DIST, Race.lua). Finished racers
-- come first (place + time), then runners by distance, then disqualified ones. Each row has a
-- progress bar (share of the start distance already covered). Position is saved.
local ADDON, ns = ...

local ROWS = 15
local ROW_H = 25
local WIDTH = 244
local BAR_W = WIDTH - 2 * 8 - 30 - 8
local STALE = 10   -- seconds without a report => value turns grey
local MEDAL = { { 1, 0.82, 0.2 }, { 0.82, 0.84, 0.9 }, { 0.88, 0.57, 0.35 } }

local board
local rows = {}

local function savePos()
  local point, _, relPoint, x, y = board:GetPoint(1)
  ns.db.settings.boardPos = { point, relPoint, x, y }
end

local function build()
  if board then return end
  local T, C = ns.T, ns.T.C
  board = T.Frame(UIParent, "RaceLobbyBoard")
  board:SetSize(WIDTH, 60)
  board:SetFrameStrata("MEDIUM")
  T.Shadow(board, 12, { 0, 0, 0, 0.4 })
  T.Panel(board, { 0.055, 0.05, 0.062, 0.72 }, { 1, 1, 1, 0.09 }, 10)
  T.Movable(board, savePos)

  local pos = ns.db.settings.boardPos
  if pos then
    board:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    board:SetPoint("RIGHT", UIParent, "RIGHT", -60, 120)
  end

  local logo = board:CreateTexture(nil, "ARTWORK")
  logo:SetTexture(T.MEDIA .. "logo")
  logo:SetSize(30, 30)
  logo:SetPoint("TOPLEFT", 6, -5)
  board.title = T.Text(board, 12, { head = true, color = C.gold })
  board.title:SetPoint("TOPLEFT", 42, -9)
  board.title:SetText("RACE FIELD")
  board.dest = T.Text(board, 11, { color = C.muted })
  board.dest:SetPoint("TOPLEFT", 42, -24)
  board.dest:SetPoint("RIGHT", -28, 0)
  local close = T.CloseButton(board, function() board:Hide() end, 16)
  close:SetPoint("TOPRIGHT", -7, -8)
  local flag = T.Checker(board, 4, 0.75)
  flag:SetPoint("TOPLEFT", 8, -40)
  flag:SetPoint("TOPRIGHT", -8, -40)
  flag:Fit(WIDTH - 16)

  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, board)
    row:SetPoint("TOPLEFT", 8, -50 - (i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", -8, -50 - (i - 1) * ROW_H)
    row:SetHeight(ROW_H - 3)
    T.Panel(row, { 1, 1, 1, 0.04 }, { 1, 1, 1, 0 }, 6)
    row.badge = row:CreateTexture(nil, "ARTWORK")
    row.badge:SetTexture(T.MEDIA .. "circle")
    row.badge:SetSize(18, 18)
    row.badge:SetPoint("LEFT", 5, 0)
    row.num = T.Text(row, 10, { head = true, justify = "CENTER", color = { 0.1, 0.08, 0.08 } })
    row.num:SetPoint("CENTER", row.badge, "CENTER", 0.5, 0)
    row.name = T.Text(row, 12)
    row.name:SetPoint("TOPLEFT", 30, -3)
    row.name:SetWidth(120)
    row.value = T.Text(row, 12, { justify = "RIGHT" })
    row.value:SetPoint("TOPRIGHT", -8, -3)
    row.track = row:CreateTexture(nil, "ARTWORK")
    row.track:SetColorTexture(1, 1, 1, 0.08)
    row.track:SetPoint("BOTTOMLEFT", 30, 4)
    row.track:SetSize(BAR_W, 3)
    row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.fill:SetPoint("BOTTOMLEFT", row.track, "BOTTOMLEFT")
    row.fill:SetHeight(3)
    rows[i] = row
  end

  local acc = 0
  board:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.5 then return end
    acc = 0
    ns.UpdateBoard()
  end)
  board:Hide()
end

-- A racer's distance: our own live, the others from their DIST reports
local function distanceOf(l, name)
  if name == ns.MyName() and ns.me.dist then return ns.me.dist, false end
  local d = l.dists and l.dists[name]
  if not d or not d.yards or d.yards < 0 then return nil, true end
  return d.yards, GetTime() - d.t > STALE
end

function ns.UpdateBoard()
  if not board or not board:IsShown() then return end
  local l = ns.lobby
  if not l then board:Hide() return end

  local finished, running, out = {}, {}, {}
  for name, p in pairs(l.players) do
    local e = { name = name, p = p }
    if p.status == "F" then
      finished[#finished + 1] = e
    elseif p.status == "D" or p.status == "X" then
      out[#out + 1] = e
    else
      e.dist, e.stale = distanceOf(l, name)
      running[#running + 1] = e
    end
  end
  table.sort(finished, function(a, b) return (a.p.rank or 99) < (b.p.rank or 99) end)
  table.sort(running, function(a, b)
    if a.dist and b.dist then return a.dist < b.dist end
    if a.dist or b.dist then return a.dist ~= nil end
    return a.name < b.name
  end)
  table.sort(out, function(a, b) return a.name < b.name end)

  local list = {}
  for _, e in ipairs(finished) do list[#list + 1] = e end
  for _, e in ipairs(running) do list[#list + 1] = e end
  for _, e in ipairs(out) do list[#list + 1] = e end

  local T, C, HEX = ns.T, ns.T.C, ns.T.HEX
  local me = ns.MyName()
  local start = l.dest and l.dest.dist or 0
  board.dest:SetText(l.dest and (l.destRevealed and ns.DestName(l.dest) or "Destination secret") or "No destination yet")
  local shown = math.min(#list, ROWS)
  for i = 1, ROWS do
    local row, e = rows[i], list[i]
    if e then
      local p, mine = e.p, e.name == me
      local m = MEDAL[i]
      if p.status == "D" or p.status == "X" then m = { 0.45, 0.42, 0.40 } end
      row.badge:SetVertexColor(m and m[1] or 0.6, m and m[2] or 0.57, m and m[3] or 0.53)
      row.num:SetText(i)
      row.name:SetText(mine and (HEX.green .. e.name .. "|r") or e.name)
      if mine then
        T.Panel(row, { C.green[1], C.green[2], C.green[3], 0.12 }, { C.green[1], C.green[2], C.green[3], 0.25 })
      else
        T.Panel(row, { 1, 1, 1, 0.04 }, { 1, 1, 1, 0 })
      end
      local pct, color = 0, C.accent
      if p.status == "F" then
        row.value:SetText(HEX.gold .. ns.FormatTime(p.ms) .. "|r")
        pct, color = 1, C.green
      elseif p.status == "D" then
        row.value:SetText(HEX.red .. "DQ|r")
      elseif p.status == "X" then
        row.value:SetText(HEX.muted .. "DNF|r")
      elseif e.dist then
        row.value:SetText(("%s%d|r %syd|r"):format(e.stale and HEX.muted or HEX.text, e.dist, HEX.muted))
        if start > 0 then pct = math.max(0, math.min(1, 1 - e.dist / start)) end
        if e.stale then color = C.muted end
      else
        row.value:SetText(HEX.muted .. "?|r")
      end
      row.fill:SetColorTexture(color[1], color[2], color[3], 1)
      row.fill:SetWidth(math.max(1, BAR_W * pct))
      row.fill:SetShown(pct > 0)
      row:Show()
    else
      row:Hide()
    end
  end
  board:SetHeight(56 + math.max(shown, 1) * ROW_H)
end

function ns.ShowBoard()
  build()
  board:Show()
  ns.UpdateBoard()
end

function ns.HideBoard()
  if board then board:Hide() end
end

function ns.ToggleBoard()
  build()
  if board:IsShown() then board:Hide() else ns.ShowBoard() end
end
