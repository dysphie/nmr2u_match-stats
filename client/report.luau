local PAPER = "/Game/Textures/UI/MapScreen/"
local MAPS = {
    broadway = "Broadway/Broadway_MapScreen",
    bunker = "Bunker/Bunker_MapScreen",
    camp = "CampBlood/CampBlood_MapScreen",
    flooded = "Flooded/Flooded_MapScreen",
    hospital = "Hospital/Hospital_MapScreen",
    lighthouse = "Lighthouse/Lighthouse_MapScreen",
    night = "NOTLD/NOTLD_MapScreen",
    pottsville = "Pottsville_MapScreen",
    power = "PowerPlant_MapScreen",
    lewiston = "Waldoboro_MapScreen",
    waldoboro = "Waldoboro_MapScreen",
}
local ICON = "/Game/UI/Icons/"
local SKULL = ICON .. "Common/T_UI_Skull_Icn"
local EXIT = ICON .. "Common/T_UI_EarlyExtraction_Icn"
local DISC = "/Game/UI/Shared/Materials/Common/MI_UI_PlayerMapMarker_Backdrop"
local STAIN = "/Game/UI/Shared/Materials/ZombieHover/MI_UI_Background_ZombieHover"
local LINE = "/Game/UI/Game/ToastNotifications/Materials/MI_UI_DividerLine"
local HEAD = "/Game/UI/Popups/MI_UI_PopUpHeaderBG"
local BODY = "/Game/UI/Popups/MI_UI_ScoreboardBG"
local TILE = "/Game/UI/Game/EndGame/MI_UI_Tile_KeyStat"
local INK = { "1c56b8", "c4261a", "1d7d3c", "7b2da6", "cf6a08", "0d7d85", "c22f78", "3a3a3a" }
local RED, DARK, WHITE, GREY = "d01c10", "040607", "ffffff", "9aa0a0"
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local VALUE = {}
for i = 1, 64 do
    VALUE[DIGITS:byte(i)] = i - 1
end
local CHAR = 11.2
local LOOP, REST = 45, 5

local report
local paths, kills, logs = {}, {}, {}
local parts = {}
local page, full = false, false
local chosen
local clock, last = 0, GetTime()
local pc
local wide = 1920

local function Two(text, at)
    local a, b = VALUE[text:byte(at)], VALUE[text:byte(at + 1)]
    return if a and b then a * 64 + b else nil
end
On("message", function(e)
    local kind, a, b, c, data = string.match(e.text, "^(%a)|(%d+)|(%d+)|(%d*)|(.*)$")
    a, b = tonumber(a), tonumber(b)
    if kind == "r" then
        if parts.id ~= a then
            parts = { id = a }
        end
        parts[b] = data
        for i = 1, tonumber(c) do
            if not parts[i] then
                return
            end
        end
        report = FromJson(table.concat(parts))
        chosen = chosen or report.you
    elseif kind == "p" then
        paths[a] = if b > 0 then paths[a] or {} else {}
        for i = 0, #data // 4 - 1 do
            local x, y = Two(data, i * 4 + 1), Two(data, i * 4 + 3)
            paths[a][b + i + 1] = if x and y then { x / 4095, y / 4095 } else false
        end
    elseif kind == "k" then
        kills[a] = if b > 0 then kills[a] or {} else {}
        for i = 0, #data // 6 - 1 do
            local t, x, y = Two(data, i * 6 + 1), Two(data, i * 6 + 3), Two(data, i * 6 + 5)
            kills[a][b + i + 1] = { x / 4095, y / 4095, t }
        end
    elseif kind == "l" then
        logs[a] = if b > 0 then logs[a] or {} else {}
        for i = 0, #data // 10 - 1 do
            logs[a][b + i + 1] = data:sub(i * 10 + 1, i * 10 + 10)
        end
    end
end)

-- the game stacks things in the order they were made, so each layout gets its own
local layer = "a"
local shown, new, fresh = {}, {}, false
local function Put(name, text, x, y, size, color)
    name = layer .. name
    local key = string.format("%s|%.4f|%.4f|%.2f|%s", text, x, y, size, color)
    if shown[name] ~= key then
        fresh = fresh or not shown[name]
        SetHudText(name, text, x, y, size, color)
    end
    new[name] = key
end
local function Box(name, x, y, w, h, color, opacity, art)
    Put(name, string.format("\1%.1f %.1f %.2f %s", w, h, opacity or 1, art or ""), (x + w / 2) / wide, (y + h / 2) / 1080, 1, color)
end
-- side: 0.5 starts at x, 0 is centred there, -0.5 ends there
local function Text(name, text, x, y, size, color, side)
    text = tostring(text)
    if text ~= "" then
        Put(name, text, (x + (utf8.len(text) or #text) * CHAR * size * (side or 0.5)) / wide, y / 1080, size, color)
    end
end
local function Sweep()
    for name in shown do
        if not new[name] then
            RemoveHud(name)
        end
    end
    shown, new, fresh = new, {}, false
end

-- the screen holds about 1000 things, so the oldest dots go first
local ROOM = { d = 300, e = 200, k = 60 }
local trail, filled, lines = {}, {}, {}
local flip = "a"
local function Wipe()
    for name in trail do
        RemoveHud(name)
    end
    trail, filled, lines = {}, {}, {}
end
local function Dot(kind, i, x, y, size, color, opacity, m)
    local cell = if kind == "d" then 5 else 8
    local name = `{layer}3{kind}{i}.{x // cell}.{y // cell}`
    if trail[name] then
        return
    end
    trail[name] = true
    local l = lines[kind] or { first = 1, last = 0 }
    lines[kind] = l
    l.last += 1
    l[l.last] = name
    if l.last - l.first >= ROOM[kind] then
        local old = l[l.first]
        l[l.first] = nil
        l.first += 1
        trail[old] = nil
        RemoveHud(old)
    end
    SetHudImage(name, DISC, x / wide, y / 1080, size, size, color, opacity)
    flip = if flip == "a" then "b" else "a"
end

local function Clock(t)
    return string.format("%d:%02d", t // 60, t % 60)
end
local function Percent(a, b)
    return if b > 0 then `{math.round(a / b * 100)}%` else "-"
end
local function Short(text, n)
    return if (utf8.len(text) or 0) > n then text:sub(1, utf8.offset(text, n) - 1) .. "." else text
end
local function Thousands(n)
    return if n >= 10000 then string.format("%.1fk", n / 1000) else tostring(n)
end

local view
local function View()
    local a = report.area
    if a.map then
        return { x = 0, y = 0, size = 1 }
    end
    local lx, ly, hx, hy = 1, 1, 0, 0
    for _, l in paths do
        for _, s in l do
            if s then
                lx, ly, hx, hy = math.min(lx, s[1]), math.min(ly, s[2]), math.max(hx, s[1]), math.max(hy, s[2])
            end
        end
    end
    local size = math.max(hx - lx, hy - ly, 0.05) * 1.15
    return { x = (lx + hx - size) / 2, y = (ly + hy - size) / 2, size = size }
end
local function Place(s, m)
    return m.x + (s[2] - view.y) / view.size * m.size, m.y + (1 - (s[1] - view.x) / view.size) * m.size
end
local function Where(i, t)
    local l, who = paths[i], report.people[i]
    if not l then
        return nil
    end
    local at = (t - who.start) / report.step + 1
    local n = math.floor(at)
    local a, b = l[n], l[n + 1]
    if n > #l then
        a = l[#l]
    end
    if not a then
        return nil
    end
    if not b then
        return a
    end
    local part = at - n
    return { a[1] + (b[1] - a[1]) * part, a[2] + (b[2] - a[2]) * part }
end

local function Map(m, t)
    local a = report.area
    local art
    for word, path in MAPS do
        if a.map and string.find(string.lower(a.map), word, 1, true) then
            art = PAPER .. path
        end
    end
    Box("1map", m.x, m.y, m.size, m.size, if art then "c8c8c8" else "15191a", if art then 1 else 0.9, art)
    local bold = m.size / 880
    for i, who in report.people do
        local mine = i == chosen
        local l, ink = paths[i] or {}, INK[(i - 1) % #INK + 1]
        local n = math.min(math.floor((t - who.start) / report.step) + 1, #l)
        for j = math.max(filled[i] or 1, 1), n - 1 do
            local p, q = l[j], l[j + 1]
            if p and q then
                local x0, y0 = Place(p, m)
                local x1, y1 = Place(q, m)
                local gap = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
                if gap < m.size / 8 then
                    for k = 0, gap, if mine then 6 else 10 do
                        local part = if gap > 0 then k / gap else 0
                        Dot(if mine then "d" else "e", i, x0 + (x1 - x0) * part, y0 + (y1 - y0) * part, math.max((if mine then 8 else 7) * bold, 5), ink, if mine then 1 else 0.85)
                    end
                end
            end
        end
        filled[i] = math.max(n, 1)
        if mine then
            for _, k in kills[i] or {} do
                if k[3] <= t then
                    local x, y = Place(k, m)
                    Dot("k", i, x, y, 11 * bold, "5a0000", 1)
                end
            end
        end
    end
    for n, e in report.events do
        if e.t <= t and e.who and e.kind ~= "down" then
            local s
            for back = 0, 4 do
                s = s or Where(e.who, e.t - back * report.step)
            end
            if s then
                local x, y = Place(s, m)
                Box("4e" .. flip .. n, x - 15, y - 15, 30, 30, "000000", 1, DISC)
                Box("5e" .. flip .. n, x - 9, y - 9, 18, 18, if e.kind == "dead" then "ff5040" else "4fc26e", 1, if e.kind == "dead" then SKULL else EXIT)
            end
        end
    end
    for i, who in report.people do
        local s = Where(i, t)
        if s then
            local x, y = Place(s, m)
            local r = if i == chosen then 13 else 10
            Box(`5{flip}{i}a`, x - r - 3, y - r - 3, r * 2 + 6, r * 2 + 6, if i == chosen then WHITE else "000000", 1, DISC)
            Box(`6{flip}{i}b`, x - r, y - r, r * 2, r * 2, INK[(i - 1) % #INK + 1], 1, DISC)
            local name = Short(who.name, 14)
            local w = (utf8.len(name) or #name) * CHAR * 0.62 + 12
            local at = math.clamp(x, m.x + w / 2, m.x + m.size - w / 2)
            local up = if y - r - 26 < m.y then y + r + 16 else y - r - 15
            Box(`5{flip}{i}c`, at - w / 2, up - 10, w, 20, DARK, 0.8)
            Text(`6{flip}{i}`, name, at, up, 0.62, WHITE, 0)
        end
    end
end
local function Timeline(m, t)
    local y = m.y + m.size + 22
    local w = m.size - 130
    Box("2bar", m.x, y - 2, w, 4, WHITE, 0.25)
    Box("3bar", m.x, y - 2, math.max(w * t / math.max(report.time, 1), 1), 4, RED)
    for n, e in report.events do
        local x = m.x + w * math.min(e.t / math.max(report.time, 1), 1)
        if e.kind == "dead" or e.kind == "out" then
            Box("4t" .. n, x - 10, y - 10, 20, 20, DARK, 1, DISC)
            Box("5t" .. n, x - 8, y - 8, 16, 16, if e.kind == "dead" then "ff5040" else "4fc26e", 1, if e.kind == "dead" then SKULL else EXIT)
        else
            Box("4t" .. n, x - 1, y - 7, 3, 14, if e.kind == "step" then GREY else RED)
        end
    end
    Box("6knob", m.x + w * t / math.max(report.time, 1) - 8, y - 8, 16, 16, WHITE, 1, DISC)
    Text("4clock", `{Clock(t)} / {Clock(report.time)}`, m.x + m.size, y, 0.8, WHITE, -0.5)
    return { x = m.x, y = y - 14, w = w, h = 28 }
end

local function One(text, at)
    return VALUE[text:byte(at)] or 0
end
local function State(i, t)
    local who = report.people[i]
    if t >= report.time then
        return who.state
    end
    local last
    for _, e in report.events do
        if e.who == i and e.t <= t and (e.kind == "dead" or e.kind == "out") then
            last = e
        end
    end
    local n = math.floor((t - who.start) / report.step) + 1
    local back = last and paths[i] and paths[i][n] and who.start + (n - 1) * report.step > last.t
    return if last and not back then last.kind else nil
end
-- adds the log up to t. going back starts over
local sums = {}
local function Sum(i, t)
    local who, l = report.people[i], logs[i] or {}
    local s = sums[i]
    if not s or t < s.t or s.log ~= l then
        s = { n = 0, log = l, guns = {}, kinds = {}, taken = 0, downs = 0, deaths = 0, walked = 0, supplies = 0, best = 0 }
        sums[i] = s
    end
    s.t = t
    while l[s.n + 1] do
        local e = l[s.n + 1]
        if Two(e, 1) * report.step > t and t < report.time then
            break
        end
        s.n += 1
        local kind = e:sub(3, 3)
        if kind == "0" then
            s.taken += Two(e, 4)
            s.downs += One(e, 6)
            s.deaths += One(e, 7)
            s.walked += One(e, 8)
            s.supplies = Two(e, 9)
        elseif kind == "-" then
            s.best = Two(e, 4)
        elseif kind == "_" then
            s.kinds[One(e, 4)] = (s.kinds[One(e, 4)] or 0) + One(e, 5)
        else
            local g = s.guns[One(e, 3)] or { shots = 0, hits = 0, heads = 0, kills = 0, skulls = 0, damage = 0 }
            s.guns[One(e, 3)] = g
            g.shots += One(e, 4)
            g.hits += One(e, 5)
            g.heads += One(e, 6)
            g.kills += One(e, 7)
            g.skulls += One(e, 8)
            g.damage += Two(e, 9)
        end
    end
    local p = {
        name = who.name, state = State(i, t), taken = s.taken, downs = s.downs, deaths = s.deaths, walked = s.walked,
        supplies = s.supplies, best = s.best, kills = 0, heads = 0, damage = 0, shots = 0, hits = 0, guns = {}, kinds = {},
    }
    for n, w in who.guns do
        local g = s.guns[w.n]
        local hits = if g then g.hits else 0
        if g then
            hits = if w.gun then math.min(hits, g.shots) else hits
            p.kills += g.kills
            p.heads += g.skulls
            p.damage += g.damage
            if w.gun then
                p.shots += g.shots
                p.hits += hits
            end
        end
        p.guns[n] = {
            name = w.name, gun = w.gun, icon = w.icon, wide = w.wide, dim = not g, hits = hits,
            shots = if g then g.shots else 0, heads = if g then g.heads else 0, kills = if g then g.kills else 0, damage = if g then g.damage else 0,
        }
    end
    for n, name in who.kinds do
        p.kinds[n] = { name, s.kinds[n] or 0 }
    end
    return p
end

local COLUMNS = {
    { "KILLS", 345, function(p)
        return p.kills
    end },
    { "HEAD", 440, function(p)
        return Percent(p.heads, p.kills)
    end },
    { "ACC", 535, function(p)
        return Percent(p.hits, p.shots)
    end },
    { "DAMAGE", 650, function(p)
        return Thousands(p.damage)
    end },
    { "TAKEN", 755, function(p)
        return Thousands(p.taken)
    end },
    { "DOWNS", 850, function(p)
        return p.downs
    end },
}
local GUNS = {
    { "SHOTS", 385, function(g)
        return if g.gun then g.shots else "-"
    end },
    { "HITS", 465, function(g)
        return g.hits
    end },
    { "ACC", 545, function(g)
        return if g.gun then Percent(g.hits, g.shots) else "-"
    end },
    { "HEAD", 630, function(g)
        return if g.gun then Percent(g.heads, g.hits) else "-"
    end },
    { "KILLS", 725, function(g)
        return g.kills
    end },
    { "DAMAGE", 850, function(g)
        return Thousands(g.damage)
    end },
}
local HIGH = 38
local function Table(id, title, columns, list, x, y, w, tall, pick, name)
    Box(`1{id}head`, x, y, w, HIGH, WHITE, 1, HEAD)
    Box(`1{id}body`, x, y + HIGH, w, #list * tall + 8, WHITE, 1, BODY)
    Text(`4{id}title`, title, x + 16, y + HIGH / 2, 0.8, WHITE)
    for c, col in columns do
        Text(`4{id}h{c}`, col[1], x + col[2], y + HIGH / 2, 0.7, "d8c8c4", -0.5)
    end
    for i, row in list do
        local at = y + HIGH + 4 + (i - 0.5) * tall
        name(row, i, at)
        for c, col in columns do
            Text(`4{id}{i}c{c}`, col[3](row), x + col[2], at, 0.85, if row.dim then "5c6060" else WHITE, -0.5)
        end
        if i == pick then
            Box(`2{id}pick`, x, at - tall / 2, w, tall, WHITE, 0.8, STAIN)
        end
    end
    return y + HIGH + #list * tall + 8
end
local function Tile(id, x, y, w, h, icon, color, value, label, wide)
    local size = h * 0.56
    Box("1tile" .. id, x, y, w, h, WHITE, 1, TILE)
    if icon then
        local across = size * (wide or 1)
        Box("3tile" .. id, x + 10 + (math.max(size, across) - across) / 2, y + (h - size) / 2, across, size, color, 1, icon)
    end
    local at = x + 20 + size * math.max(wide or 1, 1)
    Text("4tile" .. id, value, at, y + h * 0.4, if #tostring(value) > 7 then 0.8 else 1.15, WHITE)
    Text("4what" .. id, label, at, y + h * 0.72, 0.55, GREY)
end
local BLOOD = "c8281c"
local rows = {}
local function Details(x, w, t)
    local people = {}
    for i in report.people do
        people[i] = Sum(i, t)
    end
    local who = people[chosen]
    Text("4title", string.upper(report.area.map or GetMap()), x, 84, 1.7, WHITE)
    Box("3line", x, 112, w, 3, WHITE, 0.6, LINE)
    rows = {}
    local y = 130
    local bottom = Table("p", "PLAYERS", COLUMNS, people, x, y, w, 36, chosen, function(p, i, at)
        Box("3ink" .. i, x + 14, at - 10, 20, 20, INK[(i - 1) % #INK + 1], 1, DISC)
        Text("4name" .. i, Short(p.name, 16), x + 44, at, 0.85, if p.state == "dead" then GREY else WHITE)
        if p.state == "dead" or p.state == "out" then
            Box("3state" .. i, x + 236, at - 10, 20, 20, if p.state == "dead" then BLOOD else "4fc26e", 1, if p.state == "dead" then SKULL else EXIT)
        end
        rows[i] = { x = x, y = at - 18, w = w, h = 36 }
    end)
    y = bottom + 14
    local tiles = {
        { "Common/T_UI_Skull_Icn", who.best, "IN A ROW" },
        { "Common/T_UI_Danger_Icn", Thousands(who.damage), "DAMAGE" },
        { "CharacterStats/MI_UI_Stat_DistanceTravelled_Icn", if who.walked >= 1000 then string.format("%.1f km", who.walked / 1000) else `{who.walked} m`, "WALKED" },
        { "CharacterStats/MI_UI_Stat_Supplies_Icn", who.supplies, "SUPPLIES" },
        { "Common/T_UI_Zombified_Icn", who.deaths, "DEATHS" },
    }
    local each = (w - 4 * 10) / #tiles
    for i, tile in tiles do
        Tile(i, x + (i - 1) * (each + 10), y, each, 76, ICON .. tile[1], if string.find(tile[1], "MI_", 1, true) then WHITE else BLOOD, tile[2], tile[3])
    end
    y += 90
    local guns = {}
    for i = 1, math.min(#who.guns, (960 - y - HIGH) // 50) do
        guns[i] = who.guns[i]
    end
    y = if #guns == 0 then y - 20 else Table("g", "WEAPONS", GUNS, guns, x, y, w, 50, 0, function(g, i, at)
        local across = math.min(40 * (g.wide or 1), 88)
        if g.icon then
            Box("3gun" .. i, x + 58 - across / 2, at - across / (g.wide or 1) / 2, across, across / (g.wide or 1), WHITE, if g.dim then 0.3 else 1, g.icon)
        end
        Text("4gun" .. i, Short(g.name, 20), x + 114, at, 0.8, if g.dim then "5c6060" else WHITE)
    end)
    local at = x + 16
    for i, k in who.kinds do
        local name = string.upper(k[1])
        Text("4kind" .. i, name, at, y + 22, 0.7, GREY)
        at += (#name + 1) * CHAR * 0.7
        Text("4many" .. i, k[2], at, y + 22, 0.8, WHITE)
        at += 6 * CHAR * 0.8
    end
end
-- fills the gap next to the small map
local function Yours(x, y, w, h, t)
    if not report.people[report.you] then
        return
    end
    local who = Sum(report.you, t)
    local best = who.guns[1]
    local list = {
        { "Common/T_UI_Skull_Icn", who.kills, "KILLS" },
        { "Difficulties/T_UI_Difficulties_Hell_HeadshotsOnly", Percent(who.heads, who.kills), "HEADSHOTS" },
        { "Ammo/T_UI_Ammo_Pistol_Icn", Percent(who.hits, who.shots), "ACCURACY" },
        { "Common/T_UI_Danger_Icn", Thousands(who.damage), "DAMAGE" },
    }
    local each = (h - 4 * 10) / 5
    for i, l in list do
        Tile(i, x, y + (i - 1) * (each + 10), w, each, ICON .. l[1], BLOOD, l[2], l[3])
    end
    if best then
        Tile(5, x, y + 4 * (each + 10), w, each, best.icon, WHITE, Short(best.name, 10), if best.kills == 1 then "1 KILL" else `{best.kills} KILLS`, best.wide)
    end
end

local function Inside(b, x, y)
    return b and x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h
end
local function Pick(i)
    if i ~= chosen and report.people[i] then
        chosen = i
        Wipe()
    end
end
local bar
local mode
local function Draw(small)
    local now = GetTime()
    local dt = math.min(now - last, 0.2)
    last = now
    local screen = GetScreenSize()
    wide = if screen.y > 0 then 1080 * screen.x / screen.y else 1920
    chosen = chosen or 1
    if mode ~= small then
        mode = small
        layer = if small then "a" else "b"
        clock = report.time
        Wipe()
    end
    view = View()
    local m = if small then { x = wide - 860, y = 348, size = 505 } else { x = wide - 60 - 880, y = 70, size = 880 }
    local mouse = pc and pc:IsValid() and pc:Call("GetMousePosition")
    local held
    if mouse and mouse.result then
        local x, y = mouse.LocationX / screen.x * wide, mouse.LocationY / screen.y * 1080
        for i, r in rows do
            if not small and Inside(r, x, y) then
                Pick(i)
            end
        end
        if Inside(bar, x, y) then
            held = (x - bar.x) / bar.w * report.time
        end
    end
    local before = clock
    local speed = math.max(report.time / LOOP, 1)
    clock = held or clock + dt * speed
    if clock > report.time + REST * speed then
        clock = 0
    end
    if clock < before then
        Wipe()
    end
    local t = math.min(clock, report.time)
    if small then
        Yours(m.x + m.size + 14, m.y, 221, m.size, t)
    else
        Box("0back", 0, 0, wide, 1080, DARK, 0.96)
        Details(60, wide - 60 - 880 - 100, t)
    end
    Map(m, t)
    bar = Timeline(m, t)
    Sweep()
end
local function Clear()
    if mode ~= nil then
        mode = nil
        Wipe()
        Sweep()
        rows, bar = {}, nil
        SetHudText("keep", " ", 0, 0, 0.3)
    end
end

local function Active(w)
    return w ~= nil and w:IsValid() and w:Get("bIsActive") == true
end
local onEnd = false
Every(0.2, function()
    if not pc or not pc:IsValid() then
        pc = nil
        for _, c in FindActors("PlayerController") do
            if c:Call("IsLocalController") then
                pc = c
            end
        end
    end
    if pc and mode == nil then
        SetHudText("keep", " ", 0, 0, 0.3)
    end
    local hud = pc and pc:Get("MyHUD")
    local ending = hud and hud:Get("MatchEndWidget")
    local splash = hud and Active(hud:Get("DeathScreenWidget"))
    onEnd = Active(ending) and not splash
    if splash or onEnd then
        page = false
    end
    full = onEnd and ending:Get("bIsUIHidden") == true
end)
Every(0.05, function()
    if report and (onEnd or page) then
        Draw(onEnd and not full)
    else
        Clear()
    end
end)
local function Toggle()
    page = not page
    if page then
        SendToServer("report")
    end
end
AddCommand("stats", Toggle, "Match stats")
BindKey("F7", function(down)
    if down then
        Toggle()
    end
end)
for key, way in { Up = -1, Down = 1 } do
    BindKey(key, function(down)
        if down and page and report then
            Pick((chosen - 1 + way) % #report.people + 1)
        end
    end)
end
Every(5, function()
    if page and not onEnd then
        SendToServer("report")
    end
end)
