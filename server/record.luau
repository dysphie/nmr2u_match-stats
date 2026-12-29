local STEP = 2
local PART = 3000
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local THROWN = { "grenade", "molotov", "pipebomb", "dynamite", "bottle", "flare" }

local people, order, events = {}, {}, {}
local began, over
local area

local function Two(n)
    n = math.clamp(math.round(n), 0, 4095)
    local a, b = n // 64 + 1, n % 64 + 1
    return DIGITS:sub(a, a) .. DIGITS:sub(b, b)
end
local function One(n)
    n = math.clamp(math.round(n), 0, 63) + 1
    return DIGITS:sub(n, n)
end
local function Spot(at)
    local x, y, n = at.x - area.x, at.y - area.y, area.north
    local up, right = x * n.x + y * n.y, y * n.x - x * n.y
    return Two((up / area.size + 0.5) * 4095) .. Two((right / area.size + 0.5) * 4095)
end
local function Now()
    return if began then (over or GetTime()) - began else 0
end
local function Begin()
    if began then
        return
    end
    began = GetTime()
    local v = FindActor("KMapVolume")
    if v and not GetShared("all.map.name") then
        local b = v:GetBounds()
        local w = FindActor("WorldSettings")
        local s = w and w:Get("MapSettings")
        local n = s and s.NorthDirection or Vector(1, 0, 0)
        area = {
            x = b.origin.x, y = b.origin.y, size = math.max(b.size.x, b.size.y), map = GetMap(),
            north = if n:Length2D() > 0 then Vector(n.x, n.y, 0):Normalize() else Vector(1, 0, 0),
        }
    else
        local p = GetPlayers()[1]
        local at = if p and p:IsValid() then p:GetOrigin() else Vector()
        area = { x = at.x, y = at.y, size = 80000, north = Vector(1, 0, 0) }
    end
end
local function Person(p)
    local r = people[p.steamid]
    if not r then
        r = {
            name = p.name,
            taken = 0, downs = 0, deaths = 0, walked = 0, supplies = 0, streak = 0, best = 0,
            guns = {}, bag = {}, kinds = {}, types = {},
            path = {}, dead = {}, log = {}, told = {},
            shots = {}, wait = {},
        }
        people[p.steamid] = r
        table.insert(order, r)
    end
    return r
end
local function Event(kind, who, text)
    if #events < 100 then
        table.insert(events, { t = math.round(Now()), kind = kind, who = who, text = text })
    end
end
local function Index(r)
    return table.find(order, r)
end

local known = {}
local function Look(w)
    if not w then
        return { name = "Fists" }
    end
    local class = w:GetClass()
    if not known[class] then
        local d = w:Get("ItemDescriptor")
        local id = d and string.gsub(d:GetName(), "^ID_", "") or class
        local title = GetItemTitle(id)
        local k = { name = if title and title ~= "" then title else string.gsub(class, "^BP_(.-)_C$", "%1") }
        local ok, gun = pcall(w.Call, w, "GetIsFirearm")
        k.gun = ok and gun == true
        for _, t in THROWN do
            k.thrown = k.thrown or string.find(string.lower(id .. class), t, 1, true) ~= nil
        end
        k.gun = k.gun and not k.thrown
        local brush = d and d:Get("IconBrush")
        local art = brush and brush.ResourceObject
        if art then
            k.icon = string.match(art:GetPath(), "^[^.]+")
            k.wide = brush.ImageSize.X / math.max(brush.ImageSize.Y, 1)
        end
        known[class] = k
    end
    return known[class]
end
local function Gun(r, k)
    local g = r.guns[k.name]
    if not g then
        g = { name = k.name, shots = 0, hits = 0, heads = 0, kills = 0, skulls = 0, damage = 0, gun = k.gun, icon = k.icon, wide = k.wide, told = {} }
        r.guns[k.name] = g
        table.insert(r.bag, g)
    end
    return g
end

-- a hit can come a frame before its own shot, so decide a bit later which weapon did it
local function Settle(r, all)
    local now = GetTime()
    while r.wait[1] and (all or now - r.wait[1].t > 0.25) do
        local h = table.remove(r.wait, 1)
        local k = h.look
        local fired, late
        if k.gun then
            for _, s in r.shots do
                late = late or h.kill and s.look == k
                if math.abs(s.t - h.t) < 0.2 and s.look == k and (not s.hit or math.abs(s.hit - h.t) < 0.005) then
                    fired = s
                    break
                end
            end
        end
        if r.threw and h.t - r.threw.t < 12 and not fired and (k.gun or k.thrown) then
            k = r.threw.look
        elseif k.gun and not fired and not late then
            k = { name = "Other" }
        end
        local g = Gun(r, k)
        g.damage += h.damage
        if h.kill then
            g.kills += 1
            g.skulls += if h.head then 1 else 0
        end
        if fired and not fired.hit then
            fired.hit = h.t
            g.hits += 1
        elseif not k.gun and not h.kill then
            g.hits += 1
        end
        if h.head and not h.kill and fired and not fired.head then
            fired.head = true
            g.heads += 1
        end
    end
    while r.shots[1] and now - r.shots[1].t > 2 do
        table.remove(r.shots, 1)
    end
end

local function Fresh(from, key, most)
    local told = from.told
    local n = math.clamp(math.round(from[key]) - (told[key] or 0), 0, most)
    told[key] = (told[key] or 0) + n
    return n
end
-- what changed since the last time, 10 letters a line: the time, which weapon, how much
local function Log(r, now)
    local at = Two(math.ceil(now / STEP))
    for i, g in r.bag do
        local shots, hits, heads = Fresh(g, "shots", 63), Fresh(g, "hits", 63), Fresh(g, "heads", 63)
        local kills, skulls, damage = Fresh(g, "kills", 63), Fresh(g, "skulls", 63), Fresh(g, "damage", 4095)
        if i < 60 and shots + hits + heads + kills + skulls + damage > 0 then
            table.insert(r.log, at .. One(i) .. One(shots) .. One(hits) .. One(heads) .. One(kills) .. One(skulls) .. Two(damage))
        end
    end
    local taken, downs, deaths, walked = Fresh(r, "taken", 4095), Fresh(r, "downs", 63), Fresh(r, "deaths", 63), Fresh(r, "walked", 63)
    if taken + downs + deaths + walked > 0 or r.told.supplies ~= r.supplies then
        r.told.supplies = r.supplies
        table.insert(r.log, at .. "0" .. Two(taken) .. One(downs) .. One(deaths) .. One(walked) .. Two(r.supplies))
    end
    if r.told.best ~= r.best then
        r.told.best = r.best
        table.insert(r.log, at .. "-" .. Two(r.best) .. "00000")
    end
    for i, k in r.types do
        local n = Fresh(k, "count", 63)
        if n > 0 and i < 64 then
            table.insert(r.log, at .. "_" .. One(i) .. One(n) .. "00000")
        end
    end
end

On("player_shoot", function(e)
    if over then
        return
    end
    Begin()
    local r, k = Person(e.player), Look(e.player:GetWeapon())
    if k.gun then
        Gun(r, k).shots += 1
        table.insert(r.shots, { t = GetTime(), look = k })
    end
end)
On("player_weapon", function(e)
    local r, k = Person(e.player), Look(e.player:GetWeapon())
    if r.held and r.held.thrown and r.held ~= k then
        r.threw = { t = GetTime(), look = r.held }
    end
    r.held = k
end)
On("zombie_hurt", function(e)
    if over or not e.attacker or not IsPlayer(e.attacker) then
        return
    end
    Begin()
    local r = Person(e.attacker)
    local damage = math.clamp(e.damage, 0, math.max(e.victim:GetHealth(), 0))
    if #r.wait < 200 then
        table.insert(r.wait, { t = GetTime(), look = Look(e.attacker:GetWeapon()), damage = damage, head = e.headshot })
    end
end)
On("zombie_death", function(e)
    if over or not e.attacker or not IsPlayer(e.attacker) then
        return
    end
    Begin()
    local r = Person(e.attacker)
    local at = e.victim:GetOrigin()
    local k = Look(e.attacker:GetWeapon())
    r.streak += 1
    r.best = math.max(r.best, r.streak)
    local kind = r.kinds[e.victim.type]
    if not kind then
        kind = { name = e.victim.type, count = 0, told = {} }
        r.kinds[kind.name] = kind
        table.insert(r.types, kind)
    end
    kind.count += 1
    table.insert(r.dead, Two(Now()) .. Spot(at))
    table.insert(r.wait, { t = GetTime(), look = k, damage = 0, kill = true, head = e.headshot })
end)
On("player_hurt", function(e)
    if over then
        return
    end
    Begin()
    local r = Person(e.player)
    r.taken += math.clamp(e.damage, 0, math.max(e.player:GetHealth(), 0))
    r.streak = 0
end)
On("player_down", function(e)
    if e.value and not over then
        local r = Person(e.player)
        r.downs += 1
        Event("down", Index(r))
    end
end)
On("step_end", function(e)
    if e.value == "done" and e.step and e.step.title ~= "" and not over then
        Event("step", nil, e.step.title)
    end
end)

local queue, sent, due = {}, {}, {}
local function Later(id, text)
    queue[id] = queue[id] or {}
    table.insert(queue[id], text)
end
local number = 0
local function Report(p)
    if not began or (queue[p.id] and #queue[p.id] > 0) then
        return
    end
    number += 1
    local list = {}
    for i, r in order do
        Settle(r, over ~= nil)
        Log(r, Now())
        local guns, kinds = {}, {}
        for n, g in r.bag do
            guns[n] = { n = n, name = g.name, gun = g.gun, icon = g.icon, wide = g.wide, damage = math.round(g.damage) }
        end
        table.sort(guns, function(a, b)
            return a.damage > b.damage
        end)
        for n, k in r.types do
            kinds[n] = k.name
        end
        list[i] = { name = r.name, state = r.state, start = r.start or 0, guns = guns, kinds = kinds }
    end
    local text = ToJson({
        area = { map = area.map }, step = STEP, time = math.round(Now()), over = over ~= nil,
        you = Index(Person(p)), people = list, events = events,
    })
    local parts = math.ceil(#text / PART)
    for i = 1, parts do
        Later(p.id, `r|{number}|{i}|{parts}|{text:sub((i - 1) * PART + 1, i * PART)}`)
    end
    local mine = sent[p.id] or {}
    sent[p.id] = mine
    for i, r in order do
        local s = mine[i] or { 0, 0, 0 }
        mine[i] = s
        for j, what in { r.path, r.dead, r.log } do
            while s[j] < #what do
                local last = math.min(s[j] + 300, #what)
                Later(p.id, `{string.sub("pkl", j, j)}|{i}|{s[j]}||{table.concat(what, "", s[j] + 1, last)}`)
                s[j] = last
            end
        end
    end
end
Every(0.1, function()
    for id, l in queue do
        local p = GetPlayer(id)
        if not p then
            queue[id] = nil
        elseif l[1] then
            p:Send(table.remove(l, 1))
        end
    end
end)

local function Out(p)
    return over or p:IsExtracted() or not p:IsAlive() and not p:IsDowned()
end
local ticks = 0
local built = GetShared("all.map.name")
Every(0.5, function()
    if GetShared("all.map.name") ~= built then
        built = GetShared("all.map.name")
        people, order, events, sent, due = {}, {}, {}, {}, {}
        began, over = nil, nil
        Begin()
    end
    if not began then
        return
    end
    ticks += 1
    for _, p in GetPlayers() do
        local r = Person(p)
        Settle(r)
        local out = p:IsExtracted()
        local alive = not out and p:IsValid() and p:IsAlive()
        if not over then
            if alive then
                local at = p:GetOrigin()
                local d = if r.at then (at - r.at):Length2D() / 100 else 0
                if d < 15 then
                    r.walked += d
                end
                r.at = at
                r.supplies = p:GetSupplies()
            else
                r.at = nil
            end
            local state = if out then "out" elseif alive then nil else "dead"
            if r.seen and r.state ~= state and state then
                Event(state, Index(r))
                if state == "dead" then
                    r.deaths += 1
                end
            end
            r.seen = r.seen or alive
            r.state = state
            if ticks % (STEP * 2) == 0 then
                r.start = r.start or math.round(Now())
                table.insert(r.path, if alive then Spot(r.at) else "    ")
                Log(r, Now())
            end
        end
        -- a bit every minute, so there is little left to send at the end
        local done, now = Out(p) and r.seen, GetTime()
        if done and not r.done then
            due[p.id] = nil
        end
        r.done = done
        if not due[p.id] or now > due[p.id] and not r.final then
            due[p.id] = now + if done then 20 else 60
            r.final = over ~= nil
            Report(p)
        end
    end
end)
On("match_state", function(e)
    if e.value == "InProgress" then
        Begin()
    elseif e.value == "WaitingPostMatch" and began and not over then
        over = GetTime()
        due = {}
    end
end)
On("player_spawn", function(e)
    Person(e.player)
    if GetMatchState() == "InProgress" then
        Begin()
    end
end)
On("player_disconnect", function(e)
    sent[e.player.id], queue[e.player.id], due[e.player.id] = nil, nil, nil
    local r = people[e.player.steamid]
    if r then
        r.seen, r.at, r.state = nil, nil, "left"
    end
end)
local asked = {}
On("client_message", function(e)
    if e.text == "report" and GetTime() > (asked[e.player.id] or 0) then
        asked[e.player.id] = GetTime() + 4
        Report(e.player)
    end
end)
