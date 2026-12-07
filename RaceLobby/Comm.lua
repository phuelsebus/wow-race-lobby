-- RaceLobby – Kommunikation über Addon-Nachrichten (PARTY/RAID)
-- Ohne Gruppe werden Nachrichten lokal zugestellt (Solo-Testmodus).
local ADDON, ns = ...

local SEND_INTERVAL = 0.1   -- Abstand zwischen zwei Nachrichten (Drosselung)
local MAX_LEN = 250

local queue, busy = {}, false

function ns.GroupChannel()
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
  return nil -- explizit, sonst liefert die Funktion gar keinen Wert und tostring(...) wirft einen Fehler
end

function ns.Dispatch(msg, sender)
  local parts = { strsplit("|", msg) }
  local handler = ns.handlers[parts[1]]
  if handler then handler(ns.ShortName(sender), unpack(parts, 2)) end
end

local function pump()
  local msg = table.remove(queue, 1)
  if not msg then busy = false return end
  local channel = ns.GroupChannel()
  if channel then
    C_ChatInfo.SendAddonMessage(ns.PREFIX, msg, channel)
  else
    ns.Dispatch(msg, ns.MyName())
  end
  C_Timer.After(SEND_INTERVAL, pump)
end

-- ns.Send("TYP", feld1, feld2, ...) – Felder werden mit "|" verbunden
function ns.Send(...)
  local fields = { ... }
  for i = 1, #fields do fields[i] = tostring(fields[i]) end
  local msg = table.concat(fields, "|")
  if #msg > MAX_LEN then msg = msg:sub(1, MAX_LEN) end
  queue[#queue + 1] = msg
  if not busy then
    busy = true
    pump()
  end
end

ns.On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
  if prefix ~= ns.PREFIX then return end
  -- nur Gruppenkanäle: Flüsternachrichten von Fremden werden ignoriert
  if channel ~= "PARTY" and channel ~= "RAID" then return end
  ns.Dispatch(msg, sender)
end)
