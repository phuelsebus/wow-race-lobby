-- RaceLobby – eigene Ziele
--   /mirage mark [1-3] [Name]  speichert die aktuelle Position als Ziel (Name = Subzone, wenn leer)
--   /mirage unmark Name | list | export
local ADDON, ns = ...

local function round4(v) return math.floor(v * 10000 + 0.5) / 10000 end

function ns.Mark(arg)
  if IsInInstance() then ns.Print("There are no destinations inside instances.") return end
  local p = ns.PlayerPos()
  if not p then ns.Print("Position unknown.") return end
  local diff, name = (arg or ""):match("^([123])%s*(.*)$")
  if not diff then name = arg end
  diff = tonumber(diff)
  if not name or name == "" then
    name = GetSubZoneText()
    if not name or name == "" then name = GetZoneText() end
  end
  name = ns.Clean(name, 60)
  local radius = ns.db.settings.markRadius
  ns.db.recorded[p.mapID .. ":" .. name] = {
    mapID = p.mapID, x = round4(p.x), y = round4(p.y), radius = radius,
    name = name, zone = GetZoneText(), date = date("%Y-%m-%d"), diff = diff,
  }
  ns.ResetDestinations()
  ns.Print("Destination saved: |cffffd100%s|r (%s %.1f / %.1f, radius %d, difficulty %s)", name, GetZoneText(),
    p.x * 100, p.y * 100, radius, diff and ns.DIFF_NAMES[diff] or "automatic")
end

function ns.Unmark(name)
  name = name and name:lower() or ""
  if name == "" then ns.Print("/mirage unmark Name") return end
  local n = 0
  for key, r in pairs(ns.db.recorded) do
    if r.name:lower() == name then
      ns.db.recorded[key] = nil
      n = n + 1
    end
  end
  if n > 0 then ns.ResetDestinations() end
  ns.Print("%d destination(s) removed.", n)
end

function ns.ListMarks()
  local n = 0
  for _, r in pairs(ns.db.recorded) do
    n = n + 1
    ns.Print("  %s – %s %.1f / %.1f", r.name, r.zone or r.mapID, r.x * 100, r.y * 100)
  end
  local count = { 0, 0, 0 }
  for _, d in ipairs(ns.AllDestinations()) do count[d.diff] = count[d.diff] + 1 end
  ns.Print("%d own destinations, %d in the database.", n, #ns.DEST_DATA)
  ns.Print("Usable destinations: Easy %d, Medium %d, Hard %d", count[1], count[2], count[3])
end

-- Export im Format von DestinationData.lua
function ns.Export()
  local lines = { "-- RaceLobby Export " .. date("%Y-%m-%d %H:%M") .. " (" .. GetLocale() .. ")",
    "-- Format as in DestinationData.lua: { uiMapID, x %, y %, difficulty, name, radius }" }
  for _, r in pairs(ns.db.recorded) do
    lines[#lines + 1] = ("{ %d, %.1f, %.1f, %d, %q, %d }, -- %s"):format(
      r.mapID, r.x * 100, r.y * 100, r.diff or 3, r.name, r.radius or 30, r.zone or "")
  end
  ns.ShowCopy("Export – Ctrl+A, Ctrl+C", table.concat(lines, "\n"))
end
