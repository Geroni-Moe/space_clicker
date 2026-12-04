-- Player structures: the anchored home bases that run industry.
--   aseprite --batch --script art/scripts/structures.lua
--
-- Four tiers, each built with forge.lua's lit parts: a Control Tower (Small)
-- inside a shield bubble, then the Bastion, Citadel and Starhold: a hub with
-- a docking ring and spires that grow with the size class. Every tier is
-- exported once per damage state (structure_<tier>_<damage>.png): each point
-- of damage opens another burning breach, and the last state is the wreck.
-- Sheets have 4 frames: navigation lights blink, the core pulses, fires and
-- sparks flicker and the shield shimmers. Writes art/previews/structures.png.

local px = dofile("art/lib/px.lua")
local P = dofile("art/lib/palette.lua")
local F = dofile("art/lib/forge.lua")
local M = dofile("art/lib/materials.lua")

local O = P.outline
local HULL = M.chrome
local PLATE = P.steel
local FRAME = { "#0f121a", "#1a1f2b", "#2a3140", "#3d4658", "#566175", "#76839a" }
local GOLD = M.gold
local WINDOW = { "#7a5a22", "#ffd98a" }
local NAV = M.cyan
local BEACON = P.red
local CORE = M.azure
local FIRE = P.fire
local SMOKE = P.smoke
local FRAMES = 4
-- damage points each tier can take (economy.rs STRUCTURES)
local MAX_DAMAGE = { 2, 3, 4, 5 }

-- ---------------------------------------------------------------------------
-- Builder helpers (structure space: x right, y down, centred designs)
-- ---------------------------------------------------------------------------

local function new(w, h)
  local s = F.new(w, h, nil, 0)
  s.lights, s.breaches = {}, {}
  s.cx, s.cy = w / 2, h / 2
  return s
end

--- Mirror a polygon left-right about the structure's centre line.
local function mx(s, pts)
  local out = {}
  for i = #pts, 1, -1 do out[#out + 1] = { s.w - pts[i][1], pts[i][2] } end
  return out
end

--- Polygon plus its left-right mirror; m also mirrors top-bottom.
local function sym(s, mk, pts, m)
  mk:poly(pts, m)
  mk:poly(mx(s, pts), m)
end

--- Regular polygon (octagon by default) around a point.
local function ngon(cx, cy, rx, ry, n, rot)
  local pts = {}
  n = n or 8
  rot = rot or math.pi / n
  for i = 0, n - 1 do
    local a = rot + i / n * math.pi * 2
    pts[#pts + 1] = { cx + math.cos(a) * rx, cy + math.sin(a) * ry }
  end
  return pts
end

--- Light kinds: window (steady, may flicker when damaged), nav (blinks),
--- beacon (short flash), core (pulses).
local function light(s, x, y, r, ramp, kind)
  s.lights[#s.lights + 1] = { x = x, y = y, r = r, ramp = ramp, kind = kind }
end

local function windows(s, x0, x1, y, step)
  for x = x0, x1, step or 2 do light(s, x, y, 0.5, WINDOW, "window") end
end

--- Half of an edge-on ring (back = upper half, drawn behind the hub).
local function ringHalf(s, ramp, cx, cy, rx, ry, thick, back, gaps)
  s:part(ramp, { bevel = 1, tone = back and -0.12 or 0 }, function(m)
    m:ellipse(cx, cy, rx, ry)
    m:ellipse(cx, cy, rx - thick, ry - thick * 0.55, false, true)
    if back then m:rect(0, cy, s.w, s.h, false, true) else m:rect(0, 0, s.w, cy, false, true) end
    for _, g in ipairs(gaps or {}) do m:rect(g[1], 0, g[2], s.h, false, true) end
  end)
end

--- Damage, in the order it lands. bite = a chunk torn off the silhouette.
local function breach(s, x, y, r, bite)
  s.breaches[#s.breaches + 1] = { x = x, y = y, r = r, bite = bite }
end

-- ---------------------------------------------------------------------------
-- Tier 1: Control Tower (Small). A spire on a flared anchor, battery pods on
-- outriggers, a sensor dome and a shield bubble around it all.
-- ---------------------------------------------------------------------------

local function tower()
  local s = new(72, 88)
  local cx = s.cx
  s.bubble = { x = cx, y = 46, rx = 35, ry = 44 }
  -- anchor legs
  s:part(FRAME, { bevel = 1 }, function(m)
    sym(s, m, { { cx - 6, 70 }, { cx - 17, 84 }, { cx - 13, 85 }, { cx - 2, 74 } })
  end)
  -- outrigger truss and battery pods
  s:part(FRAME, { bevel = 1 }, function(m) m:bar(cx - 25, 41, cx + 25, 41, 1.5) end)
  for _, side in ipairs({ -1, 1 }) do
    local px0 = cx + side * 24
    s:part(PLATE, { bevel = 1 }, function(m) m:rect(px0 - 5, 33, 10, 15) end)
    s:part(HULL, { bevel = 1, shadow = 0 }, function(m) m:rect(px0 - 4, 30, 3, 4); m:rect(px0 + 1, 30, 3, 4) end)
    s:rect(px0 - 3, 37, 6, 1, O)
    light(s, px0 + side * 3, 44, 0.8, BEACON, "beacon")
  end
  -- flared base
  s:part(PLATE, { bevel = 2 }, function(m) m:poly({ { cx - 11, 62 }, { cx + 11, 62 }, { cx + 16, 73 }, { cx - 16, 73 } }) end)
  s:part(GOLD, { bevel = 1, shadow = 0 }, function(m) m:rect(cx - 15, 71, 30, 1.5) end)
  -- main column
  s:part(HULL, { round = true, radius = 5 }, function(m) m:rect(cx - 6, 16, 12, 50) end)
  -- equator disc
  s:part(HULL, { bevel = 2 }, function(m) m:ellipse(cx, 46, 19, 4.5) end)
  s:part(FRAME, { bevel = 1, shadow = 0 }, function(m) m:rect(cx - 18, 46, 36, 1.2) end)
  for x = cx - 15, cx + 14, 5 do light(s, x, 44, 0.5, NAV, "window") end
  -- sensor dome and mast
  s:part(HULL, { round = true }, function(m) m:ellipse(cx, 17, 8, 6) end)
  s:part(NAV, { round = true, shadow = 0 }, function(m) m:ellipse(cx - 2, 15, 3, 2) end)
  s:vline(cx, 2, 11, HULL[4])
  s:hline(cx - 3, cx + 3, 7, HULL[3])
  light(s, cx, 1, 1, BEACON, "beacon")
  light(s, cx - 3, 7, 0.6, NAV, "nav")
  light(s, cx + 3, 7, 0.6, NAV, "nav")
  -- windows up the column
  for y = 24, 60, 4 do
    if y < 42 or y > 50 then light(s, cx - 2, y, 0.5, WINDOW, "window"); light(s, cx + 1, y, 0.5, WINDOW, "window") end
  end
  light(s, cx, 67, 1.5, CORE, "core")
  breach(s, cx + 2, 56, 5)
  breach(s, cx + 22, 38, 7, true)
  return s
end

-- ---------------------------------------------------------------------------
-- Tier 2: Bastion (Medium). Octagonal hub in a docking ring, a long spire
-- above and below, outrigger arms with hangar pods.
-- ---------------------------------------------------------------------------

local function hub(s, cx, cy, r, inner)
  s:part(HULL, { bevel = 3 }, function(m) m:poly(ngon(cx, cy, r, r * 0.92)) end)
  s:part(PLATE, { bevel = 2, shadow = 1 }, function(m) m:poly(ngon(cx, cy, inner, inner * 0.92)) end)
  s:part(FRAME, { bevel = 1, shadow = 0 }, function(m) m:rect(cx - inner * 0.55, cy - 2, inner * 1.1, 4) end)
  light(s, cx, cy, inner * 0.35, CORE, "core")
end

--- Tapered spire from the hub to a tip, mirrored below.
local function spire(s, cx, base, tip, halfw, ramp)
  s:part(ramp or HULL, { bevel = 2 }, function(m)
    m:poly({ { cx - halfw, base }, { cx - 1, tip }, { cx + 1, tip }, { cx + halfw, base } }, true)
  end)
  light(s, cx, tip + 1, 1, NAV, "nav")
  light(s, cx, s.h - tip - 2, 1, NAV, "nav")
end

local function bastion()
  local s = new(124, 96)
  local cx, cy = s.cx, s.cy
  ringHalf(s, FRAME, cx, cy, 54, 11, 4, true)
  spire(s, cx, cy - 12, 1, 6)
  -- arms and pods
  s:part(PLATE, { bevel = 2 }, function(m) sym(s, m, { { cx - 14, cy - 4 }, { 12, cy - 2.5 }, { 12, cy + 2.5 }, { cx - 14, cy + 4 } }) end)
  for _, side in ipairs({ -1, 1 }) do
    local x = side < 0 and 3 or s.w - 15
    s:part(HULL, { bevel = 2 }, function(m) m:rect(x, cy - 8, 12, 16) end)
    s:rect(x + 3, cy - 1, 6, 2, O)
    s:part(CORE, { flat = 3, shadow = 0 }, function(m) m:rect(x + 4, cy - 0.5, 4, 1) end)
    windows(s, x + 2, x + 9, cy - 5, 2)
    light(s, side < 0 and x + 1 or x + 10, cy + 6, 0.8, BEACON, "beacon")
  end
  hub(s, cx, cy, 19, 11)
  windows(s, cx - 10, cx + 10, cy - 15, 3)
  windows(s, cx - 10, cx + 10, cy + 14, 3)
  s:part(GOLD, { bevel = 1, shadow = 0 }, function(m) m:rect(cx - 6, cy - 19, 12, 1.5); m:rect(cx - 6, cy + 17.5, 12, 1.5) end)
  ringHalf(s, PLATE, cx, cy, 54, 11, 4, false)
  for x = cx - 44, cx + 44, 11 do light(s, x, cy + 8, 0.5, NAV, "window") end
  breach(s, cx + 9, cy - 8, 5)
  breach(s, 26, cy, 5)
  breach(s, cx, 12, 7, true)
  return s
end

-- ---------------------------------------------------------------------------
-- Tier 3: Citadel (Large). A tiered hub with four diagonal spires, a crowned
-- spire above and below, twin hangar pods on each arm, and a wide ring.
-- ---------------------------------------------------------------------------

local function citadel()
  local s = new(156, 120)
  local cx, cy = s.cx, s.cy
  ringHalf(s, FRAME, cx, cy, 72, 14, 5, true)
  -- diagonal spires behind everything else
  s:part(PLATE, { bevel = 2, tone = -0.05 }, function(m)
    sym(s, m, { { cx - 14, cy - 10 }, { cx - 48, cy - 44 }, { cx - 45, cy - 46 }, { cx - 8, cy - 15 } }, true)
  end)
  for _, p in ipairs({ { cx - 46, cy - 45 }, { cx + 46, cy - 45 }, { cx - 46, s.h - (cy - 45) }, { cx + 46, s.h - (cy - 45) } }) do
    light(s, p[1], p[2], 1, NAV, "nav")
  end
  spire(s, cx, cy - 16, 1, 8)
  -- spire collars
  s:part(GOLD, { bevel = 1 }, function(m) m:rect(cx - 6, 22, 12, 3, true) end)
  -- arms with twin pods
  s:part(PLATE, { bevel = 2 }, function(m) sym(s, m, { { cx - 18, cy - 5 }, { 14, cy - 3 }, { 14, cy + 3 }, { cx - 18, cy + 5 } }) end)
  for _, side in ipairs({ -1, 1 }) do
    for _, dy in ipairs({ -11, 11 }) do
      local x = side < 0 and 3 or s.w - 17
      s:part(HULL, { bevel = 2 }, function(m) m:rect(x, cy + dy - 8, 14, 15) end)
      s:rect(x + 3, cy + dy - 1, 8, 2, O)
      s:part(CORE, { flat = 3, shadow = 0 }, function(m) m:rect(x + 4, cy + dy - 0.5, 6, 1) end)
      windows(s, x + 2, x + 11, cy + dy - 5, 3)
    end
    light(s, side < 0 and 2 or s.w - 3, cy, 1, BEACON, "beacon")
  end
  hub(s, cx, cy, 25, 15)
  s:part(HULL, { bevel = 2, shadow = 1 }, function(m) m:poly(ngon(cx, cy, 9, 8)) end)
  light(s, cx, cy, 4, CORE, "core")
  windows(s, cx - 14, cx + 14, cy - 20, 3)
  windows(s, cx - 14, cx + 14, cy + 19, 3)
  windows(s, cx - 20, cx - 17, cy - 6, 3)
  windows(s, cx + 17, cx + 20, cy - 6, 3)
  s:part(GOLD, { bevel = 1, shadow = 0 }, function(m) m:rect(cx - 8, cy - 25, 16, 1.5); m:rect(cx - 8, cy + 23.5, 16, 1.5) end)
  ringHalf(s, PLATE, cx, cy, 72, 14, 5, false)
  for x = cx - 60, cx + 60, 12 do light(s, x, cy + 10, 0.5, NAV, "window") end
  breach(s, cx - 12, cy - 13, 6)
  breach(s, cx + 34, cy - 1, 5)
  breach(s, cx + 14, cy + 16, 6)
  breach(s, cx - 44, cy - 42, 9, true)
  return s
end

-- ---------------------------------------------------------------------------
-- Tier 4: Starhold (Very Large). A cathedral core of stacked tiers, mega
-- spires crowned in gold, a broken outer ring and a blazing docking aperture.
-- ---------------------------------------------------------------------------

local function starhold()
  local s = new(200, 150)
  local cx, cy = s.cx, s.cy
  ringHalf(s, FRAME, cx, cy, 96, 18, 6, true, { { cx - 52, 6 }, { cx + 46, 6 } })
  -- diagonal spires
  s:part(PLATE, { bevel = 2, tone = -0.05 }, function(m)
    sym(s, m, { { cx - 18, cy - 12 }, { cx - 66, cy - 58 }, { cx - 62, cy - 61 }, { cx - 10, cy - 20 } }, true)
  end)
  for _, p in ipairs({ { cx - 64, cy - 60 }, { cx + 64, cy - 60 }, { cx - 64, s.h - (cy - 60) }, { cx + 64, s.h - (cy - 60) } }) do
    light(s, p[1], p[2], 1.2, NAV, "nav")
  end
  -- mega spire: tiered base, shaft and needle, mirrored below
  s:part(HULL, { bevel = 2 }, function(m)
    m:poly({ { cx - 16, cy - 24 }, { cx - 9, cy - 44 }, { cx + 9, cy - 44 }, { cx + 16, cy - 24 } }, true)
    m:poly({ { cx - 6, cy - 44 }, { cx - 2, 2 }, { cx + 2, 2 }, { cx + 6, cy - 44 } }, true)
  end)
  s:part(GOLD, { bevel = 1 }, function(m) m:rect(cx - 10, cy - 46, 20, 3, true); m:rect(cx - 5, 26, 10, 2, true) end)
  light(s, cx, 2, 1.2, NAV, "nav")
  light(s, cx, s.h - 3, 1.2, NAV, "nav")
  windows(s, cx - 6, cx + 6, cy - 32, 3)
  windows(s, cx - 6, cx + 6, cy + 31, 3)
  -- arms with twin pod clusters
  s:part(PLATE, { bevel = 2 }, function(m) sym(s, m, { { cx - 24, cy - 6 }, { 14, cy - 4 }, { 14, cy + 4 }, { cx - 24, cy + 6 } }) end)
  for _, side in ipairs({ -1, 1 }) do
    for _, px0 in ipairs({ 3, 30 }) do
      local x = side < 0 and px0 or s.w - px0 - 16
      for _, dy in ipairs({ -12, 12 }) do
        s:part(HULL, { bevel = 2 }, function(m) m:rect(x, cy + dy - 9, 16, 17) end)
        s:rect(x + 3, cy + dy - 1, 10, 2, O)
        s:part(CORE, { flat = 3, shadow = 0 }, function(m) m:rect(x + 4, cy + dy - 0.5, 8, 1) end)
        windows(s, x + 2, x + 13, cy + dy - 6, 3)
      end
    end
    light(s, side < 0 and 2 or s.w - 3, cy, 1.2, BEACON, "beacon")
  end
  -- stacked core
  s:part(PLATE, { bevel = 3 }, function(m) m:poly(ngon(cx, cy, 36, 30)) end)
  hub(s, cx, cy, 27, 18)
  s:part(GOLD, { bevel = 2, shadow = 1 }, function(m) m:poly(ngon(cx, cy, 12, 11)) end)
  s:part(FRAME, { bevel = 1, shadow = 0 }, function(m) m:poly(ngon(cx, cy, 8, 7)) end)
  light(s, cx, cy, 6, CORE, "core")
  windows(s, cx - 24, cx + 24, cy - 26, 3)
  windows(s, cx - 24, cx + 24, cy + 25, 3)
  windows(s, cx - 31, cx - 26, cy - 8, 2)
  windows(s, cx + 26, cx + 31, cy - 8, 2)
  ringHalf(s, PLATE, cx, cy, 96, 18, 6, false, { { cx - 60, 6 }, { cx + 40, 6 } })
  for x = cx - 84, cx + 84, 12 do light(s, x, cy + 14, 0.5, NAV, "window") end
  breach(s, cx + 16, cy - 17, 6)
  breach(s, cx - 42, cy - 2, 6)
  breach(s, cx - 12, cy + 21, 7)
  breach(s, cx + 62, cy - 12, 7)
  breach(s, cx, 16, 10, true)
  return s
end

-- ---------------------------------------------------------------------------
-- Rendering: lights, shield, damage, fire
-- ---------------------------------------------------------------------------

local function inBreach(s, active, x, y, k)
  for _, b in ipairs(active) do
    if (x - b.x) ^ 2 + (y - b.y) ^ 2 <= (b.r * k) ^ 2 then return true end
  end
  return false
end

local function glow(img, s, g, r)
  local R = g.ramp
  local cx, cy = g.x + s.ox + 0.5, g.y + s.oy + 0.5
  for y = math.floor(cy - r - 1), math.ceil(cy + r + 1) do
    for x = math.floor(cx - r - 1), math.ceil(cx + r + 1) do
      local d = math.sqrt((x + 0.5 - cx) ^ 2 + (y + 0.5 - cy) ^ 2) / math.max(0.5, r)
      if d <= 1 then
        local t = 1 - d
        local i = math.max(1, math.min(#R, math.floor(t * #R + 0.5)))
        if t > 0.2 or (not px.opaque(img, x, y) and (x + y) % 2 == 0) then px.set(img, x, y, R[i]) end
      end
    end
  end
end

local function lit(g, f, damage, i)
  if g.kind == "nav" then return f <= 2 end
  if g.kind == "beacon" then return f == 1 end
  -- a damaged station's power stutters: some windows flicker
  if g.kind == "window" and damage >= 1 then
    local flaky = (i * 7 + damage * 3) % (8 - math.min(damage, 4)) == 0
    return not (flaky and f >= 3)
  end
  return true
end

local function mul(p, k)
  local pc = app.pixelColor
  return pc.rgba(math.floor(pc.rgbaR(p) * k), math.floor(pc.rgbaG(p) * k), math.floor(pc.rgbaB(p) * k), pc.rgbaA(p))
end

--- Shield bubble: a shimmering rim on the empty space around the tower. Each
--- damage point knocks a gap into it; it stutters when hurt.
local function bubble(img, s, damage, f)
  local b = s.bubble
  local gaps = { { 0.15, 0.75 }, { 3.6, 4.3 }, { 2.1, 2.6 } }
  if damage >= 1 and f == 4 then return end
  local sweep = (f - 1) / FRAMES * math.pi * 2
  for y = 0, img.height - 1 do
    for x = 0, img.width - 1 do
      if not px.opaque(img, x, y) then
        local dx, dy = (x + 0.5 - (b.x + s.ox)) / b.rx, (y + 0.5 - (b.y + s.oy)) / b.ry
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= 1 and d > 0.86 then
          local a = math.atan(-dy, dx) % (math.pi * 2)
          local broken = false
          for i = 1, damage do
            local g = gaps[i]
            if g and a >= g[1] and a <= g[2] then broken = true end
          end
          if not broken then
            local hot = math.abs(((a - sweep) % (math.pi * 2)) - math.pi) > math.pi * 0.8
            if d > 0.965 then px.set(img, x, y, hot and "#dcfcffe0" or "#8af0ffa8")
            elseif (math.floor(a * 18) + math.floor(d * 40)) % 3 == 0 and (x + y) % 2 == 0 then px.set(img, x, y, "#40d0e670") end
          end
        end
      end
    end
  end
end

--- Burn a breach into the finished hull: a torn hole with glowing girders
--- and an ember rim, blast streaks raking the plating around it, or (bite) a
--- chunk ripped clean off with debris drifting from it.
local function scar(img, s, b, seed)
  local bx, by = b.x + s.ox, b.y + s.oy
  local reach = b.r * 3.2
  local rnd = px.rng(seed)
  local rays = {}
  for i = 1, 7 do rays[i] = { a = rnd() * math.pi * 2, w = 0.18 + rnd() * 0.2 } end
  local removed = {}
  for y = math.floor(by - reach), math.ceil(by + reach) do
    for x = math.floor(bx - reach), math.ceil(bx + reach) do
      if px.opaque(img, x, y) then
        local dx, dy = x + 0.5 - bx, y + 0.5 - by
        local d = math.sqrt(dx * dx + dy * dy)
        local n = px.fbm(x, y, seed, 3, 2)
        local rr = b.r * (0.65 + 0.6 * n)
        if d < rr then
          if b.bite then
            removed[#removed + 1] = { x, y }
          elseif (x + y * 2) % 5 == 0 or (x - y) % 7 == 0 then
            -- exposed frame glowing with heat
            px.set(img, x, y, d < rr * 0.5 and FIRE[5] or FIRE[3])
          else
            px.set(img, x, y, (x * 3 + y) % 4 == 0 and "#2a0f0a" or "#0d0708")
          end
        elseif d < rr + 2 and not b.bite then
          px.set(img, x, y, d < rr + 1 and (n > 0.45 and FIRE[5] or FIRE[4]) or (n > 0.5 and FIRE[3] or FIRE[2]))
        elseif d < reach then
          -- scorch, heaviest along the blast streaks
          local a = math.atan(dy, dx)
          local streak = 0
          for _, r in ipairs(rays) do
            local da = math.abs((a - r.a + math.pi) % (math.pi * 2) - math.pi)
            if da < r.w then streak = math.max(streak, 1 - da / r.w) end
          end
          local t = d / reach
          local k = 0.35 + 0.55 * t + 0.15 * n - 0.35 * streak * (1 - t)
          if k < 0.97 and px.bayer(x, y) < 1.2 - k then px.set(img, x, y, mul(img:getPixel(x, y), math.max(0.25, k))) end
        end
      end
    end
  end
  for _, p in ipairs(removed) do px.set(img, p[1], p[2], nil) end
  -- torn edges: outline where hull now meets space, embers along them
  for _, p in ipairs(removed) do
    for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local x, y = p[1] + o[1], p[2] + o[2]
      if px.opaque(img, x, y) and img:getPixel(x, y) ~= px.c(O) then
        px.set(img, x, y, rnd(1, 3) == 1 and FIRE[4] or O)
      end
    end
  end
  if b.bite then
    -- wreckage tumbling away from the wound
    for i = 1, 6 do
      local a = rnd() * math.pi * 2
      local d = b.r * (1.3 + rnd() * 1.2)
      local x, y = math.floor(bx + math.cos(a) * d), math.floor(by + math.sin(a) * d)
      if not px.opaque(img, x, y) then
        px.set(img, x, y, i % 3 == 0 and FIRE[4] or HULL[3])
        if i % 2 == 0 and not px.opaque(img, x + 1, y) then px.set(img, x + 1, y, HULL[2]) end
        if i % 3 == 1 and not px.opaque(img, x, y + 1) then px.set(img, x, y + 1, O) end
      end
    end
  end
end

--- Flames licking up out of a breach, a plume of smoke and thrown sparks,
--- different each frame.
local function fire(img, s, b, f, seed)
  local rnd = px.rng(seed * 13 + f * 101)
  local bx, by = math.floor(b.x + s.ox), math.floor(b.y + s.oy)
  local half = math.floor(b.r * 0.7)
  for x = bx - half, bx + half do
    if rnd(1, 3) > 1 then
      local edge = 1 - math.abs(x - bx) / (half + 1)
      local h = math.floor(b.r * 0.9 * edge) + rnd(0, 2) + ((x + f) % 2)
      for k = 0, h - 1 do
        local t = k / math.max(1, h)
        local col = t < 0.25 and FIRE[6] or (t < 0.6 and FIRE[5] or FIRE[4])
        local sway = (f + k + x) % 4 == 0 and 1 or 0
        px.set(img, x + sway, by - math.floor(b.r * 0.4) - k, col)
      end
    end
  end
  -- smoke rising and leaning away, drawn where it shows against space
  local top = by - math.floor(b.r * 0.4) - math.floor(b.r)
  for k = 0, math.floor(b.r * 1.6) do
    local y = top - k - (f - 1)
    local w = 1 + math.floor(k / 3)
    local x0 = bx + math.floor(k * 0.4) + (k + f) % 2 - math.floor(w / 2)
    for x = x0, x0 + w - 1 do
      if not px.opaque(img, x, y) and (x + y + f) % 2 == 0 then
        px.set(img, x, y, SMOKE[math.max(1, #SMOKE - math.floor(k / 3))] .. (k < 4 and "e0" or "90"))
      end
    end
  end
  for i = 1, 2 do
    local a = rnd() * math.pi * 2
    local d = b.r + 1 + rnd(0, 4)
    px.set(img, bx + math.floor(math.cos(a) * d), by + math.floor(math.sin(a) * d), i == 1 and FIRE[6] or FIRE[5])
  end
end

--- All frames of a structure with `damage` points taken (max = wreck).
local function render(s, damage, maxDamage)
  local wreck = damage >= maxDamage
  local base = px.copy(s.img)
  if wreck then
    for y = 0, base.height - 1 do
      for x = 0, base.width - 1 do
        local p = base:getPixel(x, y)
        if app.pixelColor.rgbaA(p) > 0 then base:drawPixel(x, y, mul(p, 0.62)) end
      end
    end
  end
  local active = {}
  for i = 1, math.min(damage, #s.breaches) do active[#active + 1] = s.breaches[i] end
  for i, b in ipairs(active) do scar(base, s, b, i * 977 + #s.breaches) end
  local frames = {}
  for f = 1, FRAMES do
    local img = px.copy(base)
    if s.bubble and not wreck then bubble(img, s, damage, f) end
    if not wreck then
      for i, g in ipairs(s.lights) do
        if lit(g, f, damage, i) and (g.kind == "core" or not inBreach(s, active, g.x, g.y, 3.4)) then
          local r = g.r
          if g.kind == "core" then r = r + ((f == 2 or f == 3) and 0.6 or 0) end
          if g.kind == "nav" or g.kind == "beacon" then r = r + 0.6 end
          glow(img, s, g, r)
        end
      end
    end
    for i, b in ipairs(active) do
      -- the wreck smoulders: only some of its fires still burn
      if not wreck or i % 2 == 1 then fire(img, s, b, f, i) end
    end
    frames[f] = img
  end
  return frames
end

-- ---------------------------------------------------------------------------
-- Export and contact sheet
-- ---------------------------------------------------------------------------

local builds = { tower, bastion, citadel, starhold }
local rows = {}
for tier, build in ipairs(builds) do
  local s = build()
  px.outline(s.img, O)
  local row = {}
  for damage = 0, MAX_DAMAGE[tier] do
    local frames = render(s, damage, MAX_DAMAGE[tier])
    px.export(frames, "structure_" .. tier .. "_" .. damage, { duration = 0.18 })
    row[#row + 1] = frames[1]
  end
  rows[#rows + 1] = row
end

local K, pad = 2, 12
local W, H = 0, pad
for _, row in ipairs(rows) do
  local w, h = pad, 0
  for _, img in ipairs(row) do w = w + img.width * K + pad; h = math.max(h, img.height * K) end
  W, H = math.max(W, w), H + h + pad
end
local sheet = px.image(W, H)
px.rect(sheet, 0, 0, W, H, P.space[2])
local y = pad
for _, row in ipairs(rows) do
  local x, h = pad, 0
  for _, img in ipairs(row) do h = math.max(h, img.height * K) end
  for _, img in ipairs(row) do
    px.stamp(sheet, px.scale(img, K), x, y + math.floor((h - img.height * K) / 2))
    x = x + img.width * K + pad
  end
  y = y + h + pad
end
local spr = Sprite(W, H, ColorMode.RGB)
spr.cels[1].image = sheet
spr:saveCopyAs("art/previews/structures.png")
spr:close()
