-- RaceLobby – Minimap-Button (ohne externe Bibliothek)
--   Linksklick: Lobby-Fenster   Rechtsklick: Kassenbuch   Shift+Linksklick: Abstandsliste
--   Ziehen: am Minimap-Rand verschieben (Position wird gespeichert)
--   /mirage minimap: Button ein-/ausblenden
local ADDON, ns = ...

local ICON = ns.T.MEDIA .. "logo"
local btn

local function updatePosition()
  local angle = math.rad(ns.db.settings.minimapAngle or 200)
  local radius = (Minimap:GetWidth() / 2) + 10
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function onDragUpdate()
  local mx, my = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  cx, cy = cx / scale, cy / scale
  ns.db.settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
  updatePosition()
end

local function build()
  if btn then return end
  btn = CreateFrame("Button", "RaceLobbyMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(34, 34)
  icon:SetPoint("CENTER")
  btn.icon = icon

  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture(ICON)
  hl:SetBlendMode("ADD")
  hl:SetAlpha(0.35)
  hl:SetAllPoints(icon)

  btn:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
      ns.ToggleLedger()
    elseif IsShiftKeyDown() then
      ns.ToggleBoard()
    else
      ns.ToggleUI()
    end
  end)
  btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", onDragUpdate) end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Mirage Raceway |cff998f85RaceLobby " .. ns.VERSION .. "|r", 1, 0.8, 0.26)
    local l = ns.lobby
    if l then
      local states = { LOBBY = "Lobby open", COUNTDOWN = "Countdown", RACING = "Race on", FINISHED = "Finished" }
      GameTooltip:AddLine(("%s – Host: %s"):format(states[l.state] or l.state, l.host or "?"), 1, 1, 1)
      if (ns.Pot(l) or 0) > 0 then GameTooltip:AddLine("Pot: " .. ns.MoneyText(ns.Pot(l)), 1, 0.82, 0) end
    else
      GameTooltip:AddLine("No lobby", 0.7, 0.7, 0.7)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: lobby window", 0.6, 0.8, 1)
    GameTooltip:AddLine("Right-click: ledger", 0.6, 0.8, 1)
    GameTooltip:AddLine("Shift+left-click: race field", 0.6, 0.8, 1)
    GameTooltip:AddLine("Drag: move", 0.6, 0.8, 1)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  updatePosition()
end

function ns.SetMinimapButton(show)
  ns.db.settings.minimapHide = not show
  if show then
    build()
    btn:Show()
  elseif btn then
    btn:Hide()
  end
end

function ns.ToggleMinimapButton()
  local show = ns.db.settings.minimapHide
  ns.SetMinimapButton(show)
  ns.Print("Minimap button %s.", show and "shown" or "hidden (bring it back with /mirage minimap)")
end

ns.On("PLAYER_LOGIN", function()
  if not ns.db.settings.minimapHide then ns.SetMinimapButton(true) end
end)
