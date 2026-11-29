-- ProfessionProfit: the Profit tab's look - colours, the Inter font, rounded
-- shapes and the flat widgets (buttons, chips, toggles, inputs) it uses
-- instead of Blizzard's templates.
--
-- Shapes and icons are white textures in Media\ (made by Tools/make-media.py)
-- tinted with SetVertexColor. Rounded rectangles are nine-sliced where the
-- client can (SetTextureSliceMargins) and plain rectangles where it can't.
-- Inter is under the SIL Open Font License (Media\Inter-OFL.txt).

local ADDON, ns = ...
local S = {}
ns.S = S

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
S.MEDIA = MEDIA

------------------------------------------------------------------------------
-- Colours
------------------------------------------------------------------------------

local function rgb(hex, a)
  return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a or 1 }
end
-- c laid over base at t (0-1), as one opaque colour: borders are drawn as a
-- ring behind a box's fill, so a translucent border colour would show the
-- wrong thing through it.
local function mix(base, c, t)
  return { base[1] + (c[1] - base[1]) * t, base[2] + (c[2] - base[2]) * t, base[3] + (c[3] - base[3]) * t, 1 }
end
local function alpha(c, a) return { c[1], c[2], c[3], a } end
S.rgb, S.mix, S.alpha = rgb, mix, alpha

local WHITE_C = { 1, 1, 1, 1 }
local C = {
  win = rgb("0F1013"), side = rgb("121316"), raised = rgb("16181C"), raised2 = rgb("1E2025"), hover2 = rgb("26282E"),
  pop = rgb("202227"), tab = rgb("141519"), toast = rgb("2A2C32"),
  text = rgb("F2F0EB"), text2 = rgb("C4C1BA"), text3 = rgb("A9A69F"), disabled = rgb("7C7A75"),
  accent = rgb("E7A64C"), onAccent = rgb("17120A"),
  pos = rgb("5CC98A"), neg = rgb("F0806E"), blue = rgb("6AA6F8"), warn = rgb("E7B04C"),
  orange = rgb("F59050"), yellow = rgb("EBD452"), green = rgb("6CCB78"), grey = rgb("ADAAA4"),
  barGreen = rgb("56B565"), barGrey = rgb("45464B"), reagents = rgb("6E6F75"), cut = rgb("46474D"), thumb = rgb("34363C"),
  gold = rgb("E2BE58"), silver = rgb("B9C0C8"), copper = rgb("CF8D5B"),
  specHave = rgb("D2CEC6"), specMiss = rgb("F39A8A"),
  hairline = { 1, 1, 1, 0.09 },
}
-- The window's outline: as distinct as a button's border.
C.line = mix(C.win, WHITE_C, 0.16)
C.raisedBorder = mix(C.raised, WHITE_C, 0.09)
C.raisedBorder2 = mix(C.raised, WHITE_C, 0.13)
C.raised2Border = mix(C.raised2, WHITE_C, 0.13)
C.popBorder = mix(C.pop, WHITE_C, 0.12)
S.C = C

-- "|cffrrggbb" for each colour, for colour codes inside text.
local H = {}
for name, c in pairs(C) do
  H[name] = ("|cff%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
S.H = H

local function tint(t, c)
  if not t then return end
  if c then
    t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    t:Show()
  else
    t:Hide()
  end
end
S.tint = tint

local function textColor(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
S.textColor = textColor

------------------------------------------------------------------------------
-- Fonts: one Font object per weight and size, shared. Source Sans 3; the
-- other two families in Media\ are for the font picker in the settings menu
-- (PriceSource.lua), commented out for now. Each is scaled to Inter's
-- x-height, so a size looks the same in all of them (the layout was made
-- for Inter).
------------------------------------------------------------------------------

local FAMILIES = {
  carlito = { name = "Carlito", hint = "like Calibri", scale = 1.12, files = {
    regular = "Carlito-Regular.ttf", medium = "Carlito-Regular.ttf", semibold = "Carlito-Bold.ttf",
    bold = "Carlito-Bold.ttf", italic = "Carlito-Italic.ttf" } },
  sourcesans = { name = "Source Sans 3", hint = "humanist", scale = 1.1, files = {
    regular = "SourceSans3-Regular.ttf", medium = "SourceSans3-Medium.ttf", semibold = "SourceSans3-Semibold.ttf",
    bold = "SourceSans3-Bold.ttf", italic = "SourceSans3-MediumIt.ttf" } },
  inter = { name = "Inter", hint = "the first one", scale = 1, files = {
    regular = "Inter-Regular.ttf", medium = "Inter-Medium.ttf", semibold = "Inter-SemiBold.ttf",
    bold = "Inter-Bold.ttf", italic = "Inter-MediumItalic.ttf" } },
}
S.FONT_FAMILIES, S.FONT_ORDER, S.DEFAULT_FONT = FAMILIES, { "carlito", "sourcesans", "inter" }, "sourcesans"

local family
function S.fontFamily()
  if not family then
    -- With the font picker back: the saved choice (db.font), read when the
    -- first text is made, so a change applies after a reload.
    -- local key = ProfessionProfitDB and ProfessionProfitDB.font
    -- family = FAMILIES[key] and key or S.DEFAULT_FONT
    family = S.DEFAULT_FONT
  end
  return family
end

-- A font file the client can't read (added while the game was running: new
-- files need a restart) falls back to Inter, then to the game's own font.
local function setFont(f, key, weight, size)
  local fam = FAMILIES[key]
  local ok = f:SetFont(MEDIA .. fam.files[weight], size * fam.scale, "")
  if ok == false and key ~= "inter" then ok = f:SetFont(MEDIA .. FAMILIES.inter.files[weight], size, "") end
  if ok == false then f:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "") end
  if f.SetShadowOffset then f:SetShadowOffset(0, 0) end
end

local fonts = {}
function S.font(size, weight)
  weight = weight or "medium"
  local key = weight .. size
  local f = fonts[key]
  if not f then
    f = CreateFont((("ProfessionProfitFont_%s_%s"):format(weight, size):gsub("%.", "_")))
    setFont(f, S.fontFamily(), weight, size)
    fonts[key] = f
  end
  return f
end

-- A family's own medium weight whatever the chosen one (the font menu shows
-- each name in its font).
local previews = {}
function S.previewFont(key, size)
  local name = ("ProfessionProfitFontPreview_%s_%s"):format(key, size)
  if not previews[name] then
    previews[name] = CreateFont(name)
    setFont(previews[name], key, "medium", size)
  end
  return previews[name]
end

-- A single-line text, left-aligned unless justify says otherwise.
function S.text(parent, size, weight, color, layer, justify)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFontObject(S.font(size, weight))
  textColor(fs, color or C.text)
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- A text's full width, ignoring any width it's been squeezed into. The
-- client can answer nonsense (NaN, or huge) for a text it can't lay out yet
-- (no anchors, or a parent without a size); a width built on that sends a
-- box off the screen, so fall back to an estimate from the text's length.
function S.textWidth(fs)
  local fn = fs.GetUnboundedStringWidth or fs.GetStringWidth
  local w = fn(fs)
  if type(w) == "number" and w == w and w >= 0 and w < 2000 then return w end
  local text = (fs:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local size = fs.GetFont and select(2, fs:GetFont()) or 11
  return #text * (size or 11) * 0.56
end

------------------------------------------------------------------------------
-- Shapes
------------------------------------------------------------------------------

-- Corner radius -> texture (made by Tools/make-media.py); the slice margin is the radius.
local ROUND = { { 3, "r3" }, { 4, "r4" }, { 5, "r5" }, { 6, "r6" }, { 7, "r7" }, { 8, "r8" }, { 10, "r10" }, { 12, "r12" }, { 14, "r14" } }

local function setShape(t, radius)
  if radius and radius > 0 and t.SetTextureSliceMargins then
    local r, file = ROUND[1][1], ROUND[1][2]
    for _, e in ipairs(ROUND) do
      if e[1] <= radius then r, file = e[1], e[2] end
    end
    t:SetTexture(MEDIA .. file .. ".tga")
    t:SetTextureSliceMargins(r, r, r, r)
    if t.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
      t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
  else
    t:SetTexture(WHITE)
  end
end

-- A rounded rectangle (radius 0: a plain one) in a colour.
function S.shape(parent, radius, color, layer, sublevel)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
  setShape(t, radius)
  if color then tint(t, color) end
  return t
end

-- A plain rectangle.
function S.rect(parent, color, layer, sublevel)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
  t:SetTexture(WHITE)
  tint(t, color)
  return t
end

function S.circle(parent, size, color, layer, sublevel)
  local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
  t:SetTexture(MEDIA .. "circle.tga")
  t:SetSize(size, size)
  tint(t, color)
  return t
end

-- Colour a (white) texture top to bottom (colours as { r, g, b, a }); one
-- colour halfway between where the client has neither gradient call.
function S.setGradient(t, top, bottom)
  local ok = false
  if t.SetGradient and CreateColor then
    ok = pcall(t.SetGradient, t, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], bottom[4] or 1),
      CreateColor(top[1], top[2], top[3], top[4] or 1))
  end
  if not ok and t.SetGradientAlpha then
    ok = pcall(t.SetGradientAlpha, t, "VERTICAL", bottom[1], bottom[2], bottom[3], bottom[4] or 1,
      top[1], top[2], top[3], top[4] or 1)
  end
  if not ok then
    local m = mix(top, bottom, 0.5)
    m[4] = ((top[4] or 1) + (bottom[4] or 1)) / 2
    tint(t, m)
  end
end

-- A texture with a top-to-bottom gradient.
function S.vgradient(parent, top, bottom, layer, sublevel)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
  t:SetTexture(WHITE)
  S.setGradient(t, top, bottom)
  return t
end

-- A soft round glow (Media/glow.tga) centred cx, cy in from frame's corner
-- ("TOPLEFT" or "BOTTOMRIGHT"), rx by ry in radius, cut off at the frame's
-- edges so it never spills outside. Re-fits when the frame changes size.
function S.glow(frame, corner, cx, cy, rx, ry, color, layer, sublevel)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
  t:SetTexture(MEDIA .. "glow.tga")
  tint(t, color)
  local function fit()
    local fw, fh = frame:GetWidth() or 0, frame:GetHeight() or 0
    local w = math.max(math.min(cx + rx, fw - 2), 1)
    local h = math.max(math.min(cy + ry, fh - 2), 1)
    t:ClearAllPoints()
    t:SetSize(w, h)
    -- Across the texture, u = 0.5 + (x - cx) / (2 rx), x in from the corner.
    local u0, u1 = 0.5 - cx / (2 * rx), 0.5 + (w - cx) / (2 * rx)
    local v0, v1 = 0.5 - cy / (2 * ry), 0.5 + (h - cy) / (2 * ry)
    if corner == "BOTTOMRIGHT" then
      t:SetPoint("BOTTOMRIGHT", -1, 1)
      t:SetTexCoord(1 - u1, 1 - u0, 1 - v1, 1 - v0)
    else
      t:SetPoint("TOPLEFT", 1, -1)
      t:SetTexCoord(u0, u1, v0, v1)
    end
  end
  frame:HookScript("OnSizeChanged", fit)
  frame:HookScript("OnShow", fit)
  fit()
  return t
end

function S.icon(parent, name, size, color, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(MEDIA .. "icon-" .. name .. ".tga")
  t:SetSize(size, size)
  tint(t, color or C.text2)
  return t
end

-- A mask (Media\<file>.tga) covering region, for textures to AddMaskTexture
-- (rounded bar ends, the profession icon's corners). nil where the client
-- has no masks: things stay square there.
function S.mask(frame, file, region)
  if not frame.CreateMaskTexture then return nil end
  local m = frame:CreateMaskTexture()
  if not m then return nil end
  m:SetTexture(MEDIA .. file .. ".tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(region or frame)
  return m
end
function S.applyMask(t, mask)
  if mask and t.AddMaskTexture then t:AddMaskTexture(mask) end
end

-- A one-pixel line (as thin as the screen allows at any UI scale). One pixel
-- in UI units depends on the scale the line is drawn at, and that changes:
-- the window moves between hosts, and Daylight UI parks the game's window at
-- a tiny scale, where "one pixel" once came out hundreds of units tall (the
-- lines turned into see-through sheets over the screen). So it's never more
-- than a few units, and S.fixLines() redoes every line (the panel calls it
-- whenever it shows; UI scale changes too).
local lines = {}
local function fixLine(t)
  local size = 1
  local scale = t.GetEffectiveScale and t:GetEffectiveScale()
  if PixelUtil and PixelUtil.GetNearestPixelSize and type(scale) == "number" and scale > 0 then
    local ok, s = pcall(PixelUtil.GetNearestPixelSize, 1, scale, 1)
    if ok and type(s) == "number" and s > 0 and s <= 3 then size = s end
  end
  if t.ppHorizontal then t:SetHeight(size) else t:SetWidth(size) end
end
local function onePixel(t, horizontal)
  t.ppHorizontal = horizontal
  lines[#lines + 1] = t
  fixLine(t)
end
function S.fixLines()
  for _, t in ipairs(lines) do fixLine(t) end
end
local scaleWatch = CreateFrame("Frame")
pcall(scaleWatch.RegisterEvent, scaleWatch, "UI_SCALE_CHANGED")
pcall(scaleWatch.RegisterEvent, scaleWatch, "DISPLAY_SIZE_CHANGED")
scaleWatch:SetScript("OnEvent", function() S.fixLines() end)
function S.hline(parent, layer)
  local t = S.rect(parent, C.hairline, layer or "BORDER")
  onePixel(t, true)
  return t
end
function S.vline(parent, layer)
  local t = S.rect(parent, C.hairline, layer or "BORDER")
  onePixel(t, false)
  return t
end

-- A box on a frame: a fill, and a one-unit border drawn as a ring behind it.
-- Either can be nil (no fill: ghost; no border). Recolour with S.boxColors.
-- Rounded boxes with a fill also get a faint light line along the inside of
-- their top edge (as if lit from above).
function S.box(frame, radius, fill, border, layer)
  layer = layer or "BACKGROUND"
  local b = S.shape(frame, radius, nil, layer, 0)
  b:SetAllPoints()
  local f = S.shape(frame, math.max(radius - 1, 0), nil, layer, 1)
  f:SetPoint("TOPLEFT", 1, -1)
  f:SetPoint("BOTTOMRIGHT", -1, 1)
  frame.boxBorder, frame.boxFill = b, f
  if radius > 0 then
    local bevel = S.rect(frame, { 1, 1, 1, 0.05 }, layer, 2)
    bevel:SetPoint("TOPLEFT", radius, -1)
    bevel:SetPoint("TOPRIGHT", -radius, -1)
    onePixel(bevel, true)
    frame.boxBevel = bevel
  end
  S.boxColors(frame, fill, border)
  return frame
end
function S.boxColors(frame, fill, border)
  -- Without a border the fill takes the whole box.
  tint(frame.boxBorder, border)
  tint(frame.boxFill, fill)
  if fill and not border then
    frame.boxBorder:Show()
    tint(frame.boxBorder, fill)
  end
  if frame.boxBevel then frame.boxBevel:SetShown(fill ~= nil) end
end

------------------------------------------------------------------------------
-- Money: "12g 34s", "56s 7c", "1,234g" with the units in their colours
-- (no sign: the number's green or red says profit or loss).
------------------------------------------------------------------------------

local GOLD, SILVER, COPPER = H.gold .. "g|r", H.silver .. "s|r", H.copper .. "c|r"

local function thousands(n)
  local s = tostring(n)
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

function S.money(copper)
  if copper == nil then return "\226\128\148" end -- em dash
  local n = math.floor(math.abs(copper) + 0.5)
  local g, s, c = math.floor(n / 10000), math.floor(n / 100) % 100, n % 100
  if g >= 1000 then return thousands(g) .. GOLD end
  if g > 0 then return g .. GOLD .. (s > 0 and (" " .. s .. SILVER) or "") end
  if s > 0 then return s .. SILVER .. (c > 0 and (" " .. c .. COPPER) or "") end
  return c .. COPPER
end
S.DASH = "\226\128\148"
S.DOT = "\194\183" -- middle dot

------------------------------------------------------------------------------
-- Tooltips: hooked (not set), so a widget's own enter / leave styling stays.
------------------------------------------------------------------------------

function S.tooltip(frame, build, anchor)
  frame:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, anchor or "ANCHOR_BOTTOM")
    build(self)
    GameTooltip:Show()
  end)
  frame:HookScript("OnLeave", GameTooltip_Hide)
  if frame.SetMotionScriptsWhileDisabled then frame:SetMotionScriptsWhileDisabled(true) end
end

------------------------------------------------------------------------------
-- Buttons: primary (accent), secondary (raised), ghost (text only).
------------------------------------------------------------------------------

local KIND = {
  primary = { fill = C.accent, text = C.onAccent, hl = 0.12 },
  secondary = { fill = C.raised2, border = C.raised2Border, text = C.text, hl = 0.05 },
  ghost = { text = C.text2, hl = 0.05, active = { fill = C.raised, text = C.text } },
  -- Toolbar buttons (Filters): boxed like the search box and chips; accent when on.
  tool = { fill = C.raised, border = C.raisedBorder, text = C.text2, hl = 0.04,
    active = { fill = mix(C.raised, C.accent, 0.14), border = mix(C.raised, C.accent, 0.5), text = C.accent } },
}

local function styleButton(b)
  local k = KIND[b.kind]
  local fill, border, text = k.fill, k.border, k.text
  if b.active and k.active then fill, border, text = k.active.fill, k.active.border or border, k.active.text end
  if not b:IsEnabled() then
    text = C.disabled
    if b.kind ~= "ghost" then fill, border = C.raised, C.raisedBorder end
  end
  S.boxColors(b, fill, border)
  textColor(b.label, text)
  if b.iconTex then tint(b.iconTex, text) end
end

local function fitButton(b)
  local w = S.textWidth(b.label) + b.padding * 2
  if b.iconTex then w = w + b.iconTex:GetWidth() + 5 end
  if b.extraWidth then w = w + b.extraWidth end
  b:SetWidth(math.max(math.floor(w + 0.5), b.minWidth or 0))
end

-- opts: height (28), icon (an icon name), minWidth, padding (12), size (font, 11).
function S.button(parent, kind, text, opts)
  opts = opts or {}
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(opts.height or 28)
  b.kind, b.padding, b.minWidth = kind, opts.padding or 12, opts.minWidth
  S.box(b, opts.radius or 6)
  local hl = S.shape(b, opts.radius or 6, alpha(WHITE_C, KIND[kind].hl), "HIGHLIGHT")
  hl:SetAllPoints()
  local fs = S.text(b, opts.size or 11, "semibold", nil, "OVERLAY", "CENTER")
  b:SetFontString(fs)
  b.label = fs
  if opts.icon then
    b.iconTex = S.icon(b, opts.icon, opts.iconSize or 14)
    fs:SetPoint("CENTER", (b.iconTex:GetWidth() + 5) / 2, 0)
    b.iconTex:SetPoint("RIGHT", fs, "LEFT", -5, 0)
  else
    fs:SetPoint("CENTER")
  end
  -- SetText re-fits the width (callers like Scan.lua set the text).
  local setText = b.SetText
  b.SetText = function(self, t)
    setText(self, t)
    if not self.fixedWidth then fitButton(self) end
  end
  b.Fit = fitButton
  b.Restyle = styleButton
  b.SetActive = function(self, on)
    self.active = on and true or nil
    styleButton(self)
  end
  b:HookScript("OnEnable", styleButton)
  b:HookScript("OnDisable", styleButton)
  if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
  b:SetText(text or "")
  if opts.width then b:SetWidth(opts.width) b.fixedWidth = true end
  styleButton(b)
  return b
end

-- A square icon-only button (ghost): close, settings.
function S.iconButton(parent, icon, size, iconSize)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 28, size or 28)
  local hl = S.shape(b, 6, C.raised, "HIGHLIGHT")
  hl:SetAllPoints()
  b.icon = S.icon(b, icon, iconSize or 16, C.text3, "OVERLAY")
  b.icon:SetPoint("CENTER")
  b:HookScript("OnEnter", function(self) tint(self.icon, C.text) end)
  b:HookScript("OnLeave", function(self) tint(self.icon, C.text3) end)
  return b
end

------------------------------------------------------------------------------
-- Toggles
------------------------------------------------------------------------------

-- A pill that toggles (Profitable, Skill-ups...): a check mark and the accent
-- colour when on. onChange(on) after a click.
function S.chip(parent, text, onChange)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(28)
  S.box(b, 7)
  local hl = S.shape(b, 7, alpha(WHITE_C, 0.04), "HIGHLIGHT")
  hl:SetAllPoints()
  b.check = S.icon(b, "check", 12, C.accent, "OVERLAY")
  b.check:SetPoint("LEFT", 10, 0)
  -- Anchored, and the chip given a width, before the label is ever measured:
  -- a chip placed by its right edge whose width came out wrong would move
  -- its own label and never measure it right again.
  b:SetWidth(60)
  b.label = S.text(b, 11, "medium")
  b.label:SetPoint("LEFT", 12, 0)
  b.label:SetText(text)
  function b:SetChecked(on)
    self.checked = on and true or false
    local x = self.checked and 27 or 12
    local w = S.textWidth(self.label)
    self.label:SetPoint("LEFT", x, 0)
    self:SetWidth(math.floor(w + x + 12 + 0.5))
    if self.checked then
      S.boxColors(self, mix(C.raised, C.accent, 0.14), mix(C.raised, C.accent, 0.5))
      textColor(self.label, C.accent)
      self.check:Show()
    else
      S.boxColors(self, C.raised, C.raisedBorder)
      textColor(self.label, C.text2)
      self.check:Hide()
    end
  end
  function b:GetChecked() return self.checked end
  b:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  b:SetChecked(false)
  return b
end

-- A small square checkbox with a label; the whole line is clickable.
-- onChange(checked) after a click.
function S.checkbox(parent, label, onChange)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(24)
  b.boxFrame = CreateFrame("Frame", nil, b)
  b.boxFrame:SetSize(14, 14)
  b.boxFrame:SetPoint("LEFT", 0, 0)
  S.box(b.boxFrame, 4)
  b.check = S.icon(b.boxFrame, "check", 12, C.onAccent, "OVERLAY")
  b.check:SetPoint("CENTER")
  b.label = S.text(b, 11, "medium", C.text)
  b.label:SetPoint("LEFT", b.boxFrame, "RIGHT", 9, 0)
  b.label:SetText(label)
  b:SetWidth(math.floor(S.textWidth(b.label) + 24 + 0.5))
  function b:SetChecked(on)
    self.checked = on and true or false
    if self.checked then
      S.boxColors(self.boxFrame, C.accent, nil)
      self.check:Show()
    else
      S.boxColors(self.boxFrame, C.raised, mix(C.pop, WHITE_C, 0.28))
      self.check:Hide()
    end
  end
  function b:GetChecked() return self.checked end
  b:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  b:SetChecked(false)
  return b
end

-- An on / off switch with its label on the right. onChange(on).
function S.switch(parent, label, onChange)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(24)
  b.track = CreateFrame("Frame", nil, b)
  b.track:SetSize(28, 16)
  b.track:SetPoint("LEFT")
  S.box(b.track, 8)
  b.knob = S.circle(b.track, 10, C.grey, "OVERLAY")
  b.label = S.text(b, 11, "medium", C.text2)
  b.label:SetPoint("LEFT", b.track, "RIGHT", 8, 0)
  b.label:SetText(label)
  b:SetWidth(math.floor(S.textWidth(b.label) + 36 + 0.5))
  local hl = S.shape(b.track, 8, alpha(WHITE_C, 0.05), "HIGHLIGHT")
  hl:SetAllPoints()
  function b:SetChecked(on)
    self.checked = on and true or false
    self.knob:ClearAllPoints()
    if self.checked then
      self.knob:SetPoint("RIGHT", -3, 0)
      S.boxColors(self.track, mix(C.win, C.accent, 0.35), mix(C.win, C.accent, 0.45))
      tint(self.knob, C.accent)
    else
      self.knob:SetPoint("LEFT", 3, 0)
      S.boxColors(self.track, C.raised2, C.raised2Border)
      tint(self.knob, rgb("8E8B85"))
    end
  end
  function b:GetChecked() return self.checked end
  b:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  b:SetChecked(false)
  return b
end

-- A segmented control: items = { { value, label }, ... }; onPick(value).
-- seg:SetValue(v) marks one, seg:SetCount(v, n) shows a count after its label.
function S.segmented(parent, items, onPick)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(28)
  S.box(f, 7, C.raised, C.raisedBorder)
  f.buttons = {}
  local function layout()
    local x = 3
    for _, b in ipairs(f.buttons) do
      local w = S.textWidth(b.label) + 20
      if b.count:IsShown() and b.count:GetText() ~= "" then
        b.count:ClearAllPoints()
        b.count:SetPoint("LEFT", b.label, "RIGHT", 5, 0)
        w = w + S.textWidth(b.count) + 5
      end
      b:SetWidth(math.floor(w + 0.5))
      b:ClearAllPoints()
      b:SetPoint("LEFT", x, 0)
      x = x + b:GetWidth() + 2
    end
    f:SetWidth(x + 1)
  end
  for i, item in ipairs(items) do
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(22)
    S.box(b, 5)
    b.value = item[1]
    b.label = S.text(b, 11, "medium")
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetText(item[2])
    b.count = S.text(b, 10, "medium", C.text3)
    b:SetScript("OnClick", function(self)
      f:SetValue(self.value)
      if onPick then onPick(self.value) end
    end)
    f.buttons[i] = b
  end
  function f:SetValue(v)
    self.value = v
    for _, b in ipairs(self.buttons) do
      local on = b.value == v
      if on then
        S.boxColors(b, C.raised2, C.raised2Border)
        textColor(b.label, C.text)
      else
        S.boxColors(b, nil, nil)
        textColor(b.label, C.text2)
      end
    end
  end
  function f:SetCount(v, n)
    for _, b in ipairs(self.buttons) do
      if b.value == v then b.count:SetText(n and tostring(n) or "") end
    end
    layout()
  end
  layout()
  return f
end

------------------------------------------------------------------------------
-- Inputs
------------------------------------------------------------------------------

-- A text box with a box around it. opts: width, height (26), justify,
-- numeric, maxLetters, size (font). The returned EditBox has .frame (the box).
function S.input(parent, opts)
  opts = opts or {}
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(opts.width or 46, opts.height or 26)
  S.box(frame, 6, C.raised, C.raisedBorder2)
  local e = CreateFrame("EditBox", nil, frame)
  e:SetPoint("TOPLEFT", 7, 0)
  e:SetPoint("BOTTOMRIGHT", -7, 0)
  e:SetAutoFocus(false)
  e:SetFontObject(S.font(opts.size or 11, "medium"))
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetJustifyH(opts.justify or "RIGHT")
  if opts.numeric then e:SetNumeric(true) end
  if opts.maxLetters then e:SetMaxLetters(opts.maxLetters) end
  -- opts.hint: grey text while the box is empty and not being typed in.
  local hint, focused
  if opts.hint then
    hint = S.text(frame, opts.size or 11, "medium", C.disabled, "OVERLAY", opts.justify or "RIGHT")
    hint:SetPoint("LEFT", e, "LEFT", 0, 0)
    hint:SetPoint("RIGHT", e, "RIGHT", 0, 0)
    hint:SetText(opts.hint)
  end
  local function showHint()
    if hint then hint:SetShown((e:GetText() or "") == "" and not focused) end
  end
  e:HookScript("OnTextChanged", showHint)
  e:HookScript("OnEditFocusGained", function()
    focused = true
    S.boxColors(frame, C.raised, C.accent)
    showHint()
  end)
  e:HookScript("OnEditFocusLost", function()
    focused = nil
    S.boxColors(frame, C.raised, C.raisedBorder2)
    showHint()
  end)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  showHint()
  e.frame = frame
  return e
end

-- The search box: magnifier, grey hint, clear button. Returns the EditBox
-- (its .frame is the box to place).
function S.searchBox(parent, width, hint)
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetSize(width, 28)
  S.box(frame, 7, C.raised, C.raisedBorder)
  local glass = S.icon(frame, "search", 14, C.text3)
  glass:SetPoint("LEFT", 9, 0)
  local e = CreateFrame("EditBox", nil, frame)
  e:SetPoint("TOPLEFT", 29, 0)
  e:SetPoint("BOTTOMRIGHT", -26, 0)
  e:SetAutoFocus(false)
  e:SetFontObject(S.font(11, "medium"))
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  -- Pinned at both ends: a hint longer than the box ends in "..." instead
  -- of running over what's next to it.
  e.Instructions = S.text(frame, 11, "medium", C.text3)
  e.Instructions:SetPoint("LEFT", e, "LEFT", 0, 0)
  e.Instructions:SetPoint("RIGHT", e, "RIGHT", 0, 0)
  e.Instructions:SetText(hint or "")
  local clear = CreateFrame("Button", nil, frame)
  clear:SetSize(20, 20)
  clear:SetPoint("RIGHT", -4, 0)
  local hl = S.shape(clear, 5, C.raised2, "HIGHLIGHT")
  hl:SetAllPoints()
  local x = S.icon(clear, "close", 11, C.text3, "OVERLAY")
  x:SetPoint("CENTER")
  clear:SetScript("OnClick", function() e:SetText("") e:ClearFocus() end)
  local function update()
    local empty = (e:GetText() or "") == ""
    e.Instructions:SetShown(empty)
    clear:SetShown(not empty)
  end
  e:HookScript("OnTextChanged", update)
  e:HookScript("OnEditFocusGained", function() S.boxColors(frame, C.raised, C.accent) end)
  e:HookScript("OnEditFocusLost", function() S.boxColors(frame, C.raised, C.raisedBorder) end)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  update()
  e.frame = frame
  return e
end

-- A number stepper: [-  3  +]. onChange(n).
function S.stepper(parent, min, max, onChange)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(82, 28)
  S.box(f, 7, C.raised, C.raisedBorder2)
  f.min, f.max, f.value = min or 1, max or 99, min or 1
  f.text = S.text(f, 11, "semibold", C.text, "OVERLAY", "CENTER")
  f.text:SetPoint("CENTER")
  local function step(delta)
    local mult = IsShiftKeyDown and IsShiftKeyDown() and 5 or 1
    f:SetValue(f.value + delta * mult)
    if onChange then onChange(f.value) end
  end
  local function arrow(icon, point, delta)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(26, 28)
    b:SetPoint(point)
    b.icon = S.icon(b, icon, 12, C.text2, "OVERLAY")
    b.icon:SetPoint("CENTER")
    b:HookScript("OnEnter", function(self) tint(self.icon, C.text) end)
    b:HookScript("OnLeave", function(self) tint(self.icon, C.text2) end)
    b:SetScript("OnClick", function() step(delta) end)
    return b
  end
  f.minus = arrow("minus", "LEFT", -1)
  f.plus = arrow("plus", "RIGHT", 1)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta) step(delta > 0 and 1 or -1) end)
  function f:SetValue(n)
    self.value = math.max(self.min, math.min(self.max, math.floor(tonumber(n) or self.min)))
    self.text:SetText(tostring(self.value))
  end
  function f:GetValue() return self.value end
  f:SetValue(f.value)
  return f
end

-- A small count bubble: badge:SetCount(n) shows it (hidden for 0 / nil).
function S.badge(parent, fill, text)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(16)
  S.box(f, 8, fill or C.accent)
  f.text = S.text(f, 9, "bold", text or C.onAccent, "OVERLAY", "CENTER")
  f.text:SetPoint("CENTER", 0, 0)
  function f:SetCount(n)
    if not n or n == 0 then self:Hide() return end
    self.text:SetText(tostring(n))
    self:SetWidth(math.max(16, math.floor(S.textWidth(self.text) + 10 + 0.5)))
    self:Show()
  end
  f:Hide()
  return f
end

------------------------------------------------------------------------------
-- Panels
------------------------------------------------------------------------------

-- A floating panel (popovers, menus): rounded, bordered, with a soft shadow.
function S.panel(frame, fill, border, radius)
  radius = radius or 10
  local shadow = S.shape(frame, 14, { 0, 0, 0, 0.45 }, "BACKGROUND", -8)
  shadow:SetPoint("TOPLEFT", -6, 4)
  shadow:SetPoint("BOTTOMRIGHT", 6, -10)
  S.box(frame, radius, fill or C.pop, border or C.popBorder)
  return frame
end

-- A caption: small, upper-case, muted ("INCLUDE", "SKILL-UP").
function S.caption(parent, text, color)
  local fs = S.text(parent, 10, "semibold", color or C.text3)
  fs:SetText(text and text:upper() or "")
  return fs
end
