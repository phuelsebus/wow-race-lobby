-- RaceLobby – "Mirage Raceway"-Design: Farben, Schriften und Bausteine.
-- Flächen sind abgerundete 9-Slice-Texturen (Media/round*.tga), dazu weiche Schatten,
-- Schein um Hauptknöpfe, Segment-Auswahl und Kippschalter.
local ADDON, ns = ...

local T = {}
ns.T = T

T.MEDIA = "Interface\\AddOns\\RaceLobby\\Media\\"
T.FONT_HEAD = T.MEDIA .. "RussoOne-Regular.ttf" -- Russo One (SIL Open Font License, Media/RussoOne-OFL.txt)
T.FONT_HEAD_FALLBACK = "Fonts\\FRIZQT__.TTF"
T.FONT_BODY = "Fonts\\ARIALN.TTF"

T.C = {
  bg      = { 0.075, 0.068, 0.082, 0.97 },
  card    = { 0.125, 0.115, 0.135, 1 },
  field   = { 0.050, 0.046, 0.058, 1 },
  accent  = { 1.0, 0.56, 0.16 },   -- Wüstenorange
  gold    = { 1.0, 0.80, 0.26 },
  green   = { 0.45, 0.86, 0.32 },   -- Goblin-Grün
  purple  = { 0.62, 0.36, 0.92 },
  red     = { 1.0, 0.32, 0.30 },
  text    = { 0.94, 0.91, 0.86 },
  muted   = { 0.58, 0.55, 0.52 },
}
T.HEX = {
  accent = "|cffff8f29", gold = "|cffffcc42", green = "|cff73db52", red = "|cffff5250",
  muted = "|cff948c85", text = "|cfff0e8db", purple = "|cff9e5ceb",
}

local C = T.C
local function rgba(c, a) return c[1], c[2], c[3], a or c[4] or 1 end

------------------------------------------------------------------------
-- 9-Slice: eine 64x64-Textur, Ecken = k * 64 Texel, auf dem Bildschirm c Pixel groß.
-- out = so weit ragt die Fläche über den Rahmen hinaus (für Schatten/Schein).
------------------------------------------------------------------------
local SLICE = {}
SLICE.__index = SLICE
function SLICE:SetColor(r, g, b, a) for _, t in ipairs(self) do t:SetVertexColor(r, g, b, a or 1) end end
function SLICE:SetShown(on) for _, t in ipairs(self) do t:SetShown(on) end end
function SLICE:Show() self:SetShown(true) end
function SLICE:Hide() self:SetShown(false) end

function T.Slice(frame, file, c, layer, sub, out, k)
  k, out = k or 0.25, out or 0
  local s = setmetatable({}, SLICE)
  local tc = {
    { 0, k, 0, k }, { k, 1 - k, 0, k }, { 1 - k, 1, 0, k },
    { 0, k, k, 1 - k }, { k, 1 - k, k, 1 - k }, { 1 - k, 1, k, 1 - k },
    { 0, k, 1 - k, 1 }, { k, 1 - k, 1 - k, 1 }, { 1 - k, 1, 1 - k, 1 },
  }
  for i = 1, 9 do
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(T.MEDIA .. file)
    t:SetTexCoord(unpack(tc[i]))
    s[i] = t
  end
  s[1]:SetPoint("TOPLEFT", -out, out)
  s[3]:SetPoint("TOPRIGHT", out, out)
  s[7]:SetPoint("BOTTOMLEFT", -out, -out)
  s[9]:SetPoint("BOTTOMRIGHT", out, -out)
  for _, i in ipairs({ 1, 3, 7, 9 }) do s[i]:SetSize(c, c) end
  s[2]:SetPoint("TOPLEFT", s[1], "TOPRIGHT")
  s[2]:SetPoint("BOTTOMRIGHT", s[3], "BOTTOMLEFT")
  s[8]:SetPoint("TOPLEFT", s[7], "TOPRIGHT")
  s[8]:SetPoint("BOTTOMRIGHT", s[9], "BOTTOMLEFT")
  s[4]:SetPoint("TOPLEFT", s[1], "BOTTOMLEFT")
  s[4]:SetPoint("BOTTOMRIGHT", s[7], "TOPRIGHT")
  s[6]:SetPoint("TOPLEFT", s[3], "BOTTOMLEFT")
  s[6]:SetPoint("BOTTOMRIGHT", s[9], "TOPRIGHT")
  s[5]:SetPoint("TOPLEFT", s[1], "BOTTOMRIGHT")
  s[5]:SetPoint("BOTTOMRIGHT", s[9], "TOPLEFT")
  return s
end

-- Weicher Schatten (bzw. farbiger Schein) um einen Rahmen
function T.Shadow(frame, spread, color, layer, sub)
  local sh = T.Slice(frame, "shadow", 24 * (spread or 16) / 16, layer or "BACKGROUND", sub or -8, spread or 16, 0.375)
  sh:SetColor(rgba(color or { 0, 0, 0, 0.6 }))
  return sh
end

-- Abgerundete Fläche mit feiner Kante. Erneuter Aufruf ändert nur die Farben.
function T.Panel(frame, bg, border, radius)
  if not frame.__bg then
    local r = radius or 8
    frame.__bg = T.Slice(frame, "round", r, "BACKGROUND", -6)
    frame.__line = T.Slice(frame, "roundline", r, "BACKGROUND", -5)
  end
  frame.__bg:SetColor(rgba(bg or C.bg))
  frame.__line:SetColor(rgba(border or { 1, 1, 1, 0.06 }))
  return frame
end

function T.Frame(parent, name)
  return CreateFrame("Frame", name, parent or UIParent)
end

-- Everything uses Russo One. Body text is set one point smaller because the font runs wide.
-- If the bundled font can't be loaded, fall back to Friz Quadrata / Arial Narrow.
function T.SetFont(obj, head, size, flags)
  flags = flags or ""
  if head then
    if obj:SetFont(T.FONT_HEAD, size, flags) then return end
    obj:SetFont(T.FONT_HEAD_FALLBACK, size, flags)
  else
    if obj:SetFont(T.FONT_HEAD, math.max(9, size - 1), flags) then return end
    obj:SetFont(T.FONT_BODY, size, flags)
  end
end

-- Load the bundled font once right away: WoW loads a custom font file on first use, and
-- text set on a font string before that can stay empty.
do
  local warm = CreateFrame("Frame", nil, UIParent)
  warm:SetSize(1, 1)
  warm:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
  warm:SetAlpha(0)
  for _, size in ipairs({ 10, 12, 14, 18, 64 }) do
    local fs = warm:CreateFontString(nil, "OVERLAY")
    fs:SetFont(T.FONT_HEAD, size, "")
    fs:SetPoint("TOPLEFT")
    fs:SetText("Mirage Raceway 0123456789")
  end
end

function T.Text(parent, size, opts)
  opts = opts or {}
  local fs = parent:CreateFontString(nil, opts.layer or "OVERLAY")
  T.SetFont(fs, opts.head, size or 12, opts.flags or "")
  if not opts.flags or opts.flags == "" then
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetShadowOffset(1, -1)
  end
  fs:SetTextColor(rgba(opts.color or C.text))
  fs:SetJustifyH(opts.justify or "LEFT")
  fs:SetWordWrap(opts.wrap or false)
  return fs
end

-- Zielflaggen-Streifen; Fit(breite) hält die Karos quadratisch
function T.Checker(parent, height, alpha)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(T.MEDIA .. "checker")
  t:SetHeight(height or 10)
  t:SetAlpha(alpha or 1)
  t.Fit = function(self, width)
    local h = self:GetHeight()
    self:SetTexCoord(0, math.min(1, width * (8 / (h / 2)) / 1024), 0, 1)
  end
  return t
end

function T.Line(parent, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetColorTexture(1, 1, 1, 0.07)
  t:SetHeight(1)
  return t
end

function T.Movable(frame, onStop)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if onStop then onStop(self) end
  end)
  frame:SetClampedToScreen(true)
end

-- Runder Schließen-Knopf
function T.CloseButton(parent, onClick, size)
  size = size or 22
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  local bg = T.Slice(b, "round", size / 2, "BACKGROUND", 0)
  bg:SetColor(0, 0, 0, 0.45)
  local x = T.Text(b, size * 0.55, { head = true, justify = "CENTER" })
  x:SetPoint("CENTER", 0.5, 0)
  x:SetText("X")
  b:SetScript("OnEnter", function() bg:SetColor(C.red[1] * 0.85, C.red[2] * 0.85, C.red[3] * 0.85, 1) end)
  b:SetScript("OnLeave", function() bg:SetColor(0, 0, 0, 0.45) end)
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  return b
end

------------------------------------------------------------------------
-- Knöpfe: kind = "primary" (orange, mit Schein), "ghost" (dunkel), "danger" (rot)
------------------------------------------------------------------------
local KINDS = {
  primary = { base = { 1.0, 0.54, 0.14 }, hover = { 1.0, 0.66, 0.26 }, text = { 1, 1, 1 }, glow = 0.30 },
  ghost   = { base = { 0.25, 0.235, 0.265 }, hover = { 0.33, 0.31, 0.35 }, text = C.text },
  danger  = { base = { 0.66, 0.18, 0.16 }, hover = { 0.82, 0.24, 0.20 }, text = { 1, 0.92, 0.90 } },
  success = { base = { 0.36, 0.70, 0.24 }, hover = { 0.44, 0.82, 0.30 }, text = { 1, 1, 1 }, glow = 0.25 },
}

local function paint(b)
  local k = KINDS[b.kind] or KINDS.ghost
  if not b:IsEnabled() then
    b.bg:SetColor(0.17, 0.16, 0.18, 1)
    b.line:SetColor(1, 1, 1, 0.03)
    b.glow:SetColor(0, 0, 0, 0)
    b.label:SetTextColor(0.44, 0.42, 0.40)
    return
  end
  local c = b.hover and k.hover or k.base
  b.bg:SetColor(c[1], c[2], c[3], 1)
  b.line:SetColor(1, 1, 1, b.hover and 0.20 or 0.10)
  local g = k.glow or 0
  b.glow:SetColor(c[1], c[2], c[3], b.hover and math.max(g, 0.2) * 1.6 or g)
  b.label:SetTextColor(k.text[1], k.text[2], k.text[3])
end

function T.Button(parent, label, width, height, kind, onClick)
  local b = CreateFrame("Button", nil, parent)
  width, height = width or 100, height or 26
  b:SetSize(width, height)
  local r = math.min(7, height / 2)
  b.glow = T.Shadow(b, 10, { 0, 0, 0, 0 }, "BACKGROUND", -7)
  b.bg = T.Slice(b, "roundgrad", r, "BACKGROUND", -6)
  b.line = T.Slice(b, "roundline", r, "BACKGROUND", -5)
  b.kind = kind or "ghost"
  b.label = T.Text(b, height >= 30 and 13 or 12, { head = true, justify = "CENTER" })
  b.label:SetPoint("LEFT", 6, 0)
  b.label:SetPoint("RIGHT", -6, 0)
  b:SetFontString(b.label)
  b:SetText(label or "")
  b:HookScript("OnShow", function(self) -- redraw the label once the font is surely loaded
    local t = self:GetText()
    if t and t ~= "" then self:SetText("") self:SetText(t) end
  end)
  b:SetPushedTextOffset(0, -1)
  b:HookScript("OnEnter", function(self) self.hover = true paint(self) end)
  b:HookScript("OnLeave", function(self) self.hover = false paint(self) end)
  b:HookScript("OnEnable", paint)
  b:HookScript("OnDisable", paint)
  function b:SetKind(k) self.kind = k paint(self) end
  if onClick then b:SetScript("OnClick", onClick) end
  paint(b)
  return b
end

------------------------------------------------------------------------
-- Segment-Auswahl (z. B. Leicht | Mittel | Schwer); colors[i] färbt die Markierung
------------------------------------------------------------------------
function T.Segmented(parent, labels, width, height, onSelect, colors)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(width, height)
  local track = T.Slice(s, "round", 8, "BACKGROUND", -6)
  track:SetColor(rgba(C.field))
  local line = T.Slice(s, "roundline", 8, "BACKGROUND", -5)
  line:SetColor(1, 1, 1, 0.07)
  local ind = CreateFrame("Frame", nil, s)
  ind.bg = T.Slice(ind, "roundgrad", 6, "BACKGROUND", -4)
  ind.glow = T.Shadow(ind, 8, { 0, 0, 0, 0 }, "BACKGROUND", -5)
  s.buttons = {}
  local segW = (width - 4) / #labels
  for i, text in ipairs(labels) do
    local b = CreateFrame("Button", nil, s)
    b:SetSize(segW, height - 4)
    b:SetPoint("LEFT", 2 + (i - 1) * segW, 0)
    b.label = T.Text(b, 12, { head = true, justify = "CENTER" })
    b.label:SetAllPoints()
    b.label:SetText(text)
    b:SetScript("OnClick", function() if onSelect then onSelect(i) end end)
    b:SetScript("OnEnter", function(self) if s.selected ~= i then self.label:SetTextColor(rgba(C.text)) end end)
    b:SetScript("OnLeave", function(self) if s.selected ~= i then self.label:SetTextColor(rgba(C.muted)) end end)
    s.buttons[i] = b
  end
  function s:SetSelected(i)
    self.selected = i
    for j, b in ipairs(self.buttons) do
      b.label:SetTextColor(rgba(j == i and { 1, 1, 1 } or C.muted))
    end
    local b = self.buttons[i]
    if not b then ind:Hide() return end
    local c = colors and colors[i] or C.accent
    ind:ClearAllPoints()
    ind:SetAllPoints(b)
    ind.bg:SetColor(c[1], c[2], c[3], 1)
    ind.glow:SetColor(c[1], c[2], c[3], 0.25)
    ind:Show()
  end
  s:SetSelected(nil)
  return s
end

------------------------------------------------------------------------
-- Kippschalter mit Text (Klick auf den Text zählt mit); API wie CheckButton
------------------------------------------------------------------------
function T.Toggle(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(30, 16)
  b.track = T.Slice(b, "round", 8, "BACKGROUND", -6)
  b.knob = b:CreateTexture(nil, "ARTWORK")
  b.knob:SetTexture(T.MEDIA .. "circle")
  b.knob:SetSize(16, 16)
  b.label = T.Text(b, 12)
  b.label:SetPoint("LEFT", b, "RIGHT", 7, 0)
  b.label:SetText(label or "")
  local function hit(self) self:SetHitRectInsets(0, -(self.label:GetStringWidth() + 10), -3, -3) end
  hit(b)
  b:HookScript("OnShow", function(self)
    local t = self.label:GetText()
    self.label:SetText("")
    self.label:SetText(t)
    hit(self)
  end)
  local function refresh(self)
    self.knob:ClearAllPoints()
    if self.checked then
      self.track:SetColor(C.green[1] * 0.85, C.green[2] * 0.85, C.green[3] * 0.85, 1)
      self.knob:SetPoint("RIGHT", 1, 0)
      self.label:SetTextColor(rgba(C.text))
    else
      self.track:SetColor(self.hover and 0.34 or 0.26, self.hover and 0.32 or 0.245, self.hover and 0.36 or 0.28, 1)
      self.knob:SetPoint("LEFT", -1, 0)
      self.label:SetTextColor(rgba(C.muted))
    end
  end
  function b:SetChecked(on) self.checked = on and true or false refresh(self) end
  function b:GetChecked() return self.checked end
  b:SetScript("OnEnter", function(self) self.hover = true refresh(self) end)
  b:SetScript("OnLeave", function(self) self.hover = false refresh(self) end)
  b:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onClick then onClick(self) end
  end)
  b:SetChecked(false)
  return b
end

------------------------------------------------------------------------
-- Eingabefeld mit Platzhalter
------------------------------------------------------------------------
function T.Input(parent, width, height)
  local eb = CreateFrame("EditBox", nil, parent)
  eb:SetSize(width or 120, height or 26)
  local bg = T.Slice(eb, "round", 6, "BACKGROUND", -6)
  bg:SetColor(rgba(C.field))
  local line = T.Slice(eb, "roundline", 6, "BACKGROUND", -5)
  line:SetColor(1, 1, 1, 0.10)
  T.SetFont(eb, false, 13)
  eb:SetTextColor(rgba(C.text))
  eb:SetTextInsets(10, 10, 0, 0)
  eb:SetAutoFocus(false)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb.placeholder = T.Text(eb, 12, { color = { 0.42, 0.40, 0.38 } })
  eb.placeholder:SetPoint("LEFT", 10, 0)
  local function ph(self) self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus()) end
  eb:HookScript("OnTextChanged", ph)
  eb:HookScript("OnEditFocusGained", function(self) line:SetColor(C.accent[1], C.accent[2], C.accent[3], 0.9) ph(self) end)
  eb:HookScript("OnEditFocusLost", function(self) line:SetColor(1, 1, 1, 0.10) ph(self) end)
  function eb:SetPlaceholder(s) self.placeholder:SetText(s) ph(self) end
  return eb
end

-- Abschnittsüberschrift: kleiner orangefarbener Text + feine Linie bis zum Rand
function T.Section(parent, label, x, y, rightInset)
  local fs = T.Text(parent, 11, { head = true, color = C.accent })
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetText(label)
  local line = T.Line(parent)
  line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
  line:SetPoint("RIGHT", parent, "RIGHT", -(rightInset or x), 0)
  fs.line = line
  return fs
end

-- Abgerundetes Etikett (z. B. Lobby-Status)
function T.Pill(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetHeight(20)
  p.bg = T.Slice(p, "round", 10, "BACKGROUND", -4)
  p.line = T.Slice(p, "roundline", 10, "BACKGROUND", -3)
  p.dot = p:CreateTexture(nil, "ARTWORK")
  p.dot:SetTexture(T.MEDIA .. "circle")
  p.dot:SetSize(8, 8)
  p.dot:SetPoint("LEFT", 8, 0)
  p.text = T.Text(p, 11, { head = true })
  p.text:SetPoint("LEFT", p.dot, "RIGHT", 5, 0)
  function p:Set(label, color)
    self.text:SetText(label)
    self.text:SetTextColor(color[1], color[2], color[3])
    self.dot:SetVertexColor(color[1], color[2], color[3])
    self.bg:SetColor(color[1] * 0.2, color[2] * 0.2, color[3] * 0.2, 0.95)
    self.line:SetColor(color[1], color[2], color[3], 0.55)
    self:SetWidth(self.text:GetStringWidth() + 30)
  end
  return p
end

------------------------------------------------------------------------
-- Fenster: abgerundet mit Schatten. Normal mit Kopfbanner (Sonnenuntergang über den
-- Tausend Nadeln) und Goblin-Logo, das über die Bannerkante ragt; compact = schmaler Kopf.
-- opts.top = y: oben am Bildschirm verankert, damit das Fenster beim Wachsen nach unten wächst.
-- Rückgabe: Fenster; .top = y, ab dem der Inhalt beginnt; .logoRight = x rechts vom Logo
------------------------------------------------------------------------
function T.Window(name, width, height, opts)
  opts = opts or {}
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(width, height)
  f:SetFrameStrata(opts.strata or "MEDIUM")
  f:SetToplevel(true)
  T.Shadow(f, 18, { 0, 0, 0, 0.75 })
  T.Panel(f, C.bg, { 1, 1, 1, 0.08 }, 11)
  if opts.top then
    f:SetPoint("TOP", UIParent, "TOP", 0, opts.top)
    T.Movable(f, function(self) -- nach dem Ziehen an der Oberkante verankert lassen
      local x, y = self:GetLeft(), self:GetTop()
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end)
  else
    f:SetPoint("CENTER")
    T.Movable(f)
  end
  if name then tinsert(UISpecialFrames, name) end

  local headH
  if opts.compact then
    headH = 36
    local band = CreateFrame("Frame", nil, f)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(headH)
    local top = T.Slice(band, "roundgrad", 10, "BACKGROUND", 1)
    top:SetColor(0.24, 0.13, 0.15, 1)
    local bottom = band:CreateTexture(nil, "BACKGROUND", nil, 2)
    bottom:SetColorTexture(0.24 * 0.78, 0.13 * 0.78, 0.15 * 0.78, 1)
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(10)
    f.head = band
  else
    headH = math.floor((width - 2) * 96 / 512 + 0.5)
    local head = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    head:SetTexture(T.MEDIA .. "banner")
    head:SetTexCoord(0, 1, 0, 0.75)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(headH)
    local shade = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetTexture(T.MEDIA .. "gradient")
    shade:SetTexCoord(0, 1, 1, 0) -- unten dunkel, oben klar
    shade:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT")
    shade:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT")
    shade:SetHeight(headH * 0.75)
    shade:SetVertexColor(0.04, 0.03, 0.05, 0.85)
    f.head = head
  end

  local stripe = T.Checker(f, opts.compact and 4 or 6, 0.9)
  stripe:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT")
  stripe:SetPoint("TOPRIGHT", f.head, "BOTTOMRIGHT")
  stripe:Fit(width - 2)

  f.title = T.Text(f, opts.compact and 13 or 20, { head = true, flags = "OUTLINE", color = C.gold })
  f.title:SetText(opts.title or "")
  f.subtitle = T.Text(f, 11, { flags = "OUTLINE", color = { 1, 0.88, 0.74 } })
  f.subtitle:SetText(opts.subtitle or "")
  f.logoRight = 14
  if opts.compact then
    f.title:SetPoint("LEFT", f.head, "LEFT", 14, 0)
    f.subtitle:SetPoint("LEFT", f.title, "RIGHT", 10, -1)
  else
    -- Logo ragt über die Bannerkante in den Inhalt
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(96, 96)
    holder:SetPoint("TOPLEFT", 10, -(headH - 54))
    holder:SetFrameLevel(f:GetFrameLevel() + 5)
    local logo = holder:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(T.MEDIA .. "logo")
    logo:SetAllPoints()
    f.logo = holder
    f.logoRight = 116
    f.title:SetPoint("BOTTOMLEFT", f.head, "BOTTOMLEFT", 112, 24)
    f.subtitle:SetPoint("BOTTOMLEFT", f.head, "BOTTOMLEFT", 113, 9)
  end

  f.close = T.CloseButton(f, function() f:Hide() end)
  f.close:SetPoint("TOPRIGHT", -8, -8)
  f.close:SetFrameLevel(f:GetFrameLevel() + 6)

  f.top = -(headH + 1 + (opts.compact and 4 or 6))
  return f
end
