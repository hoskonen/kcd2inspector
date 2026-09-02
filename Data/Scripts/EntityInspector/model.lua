EntityInspector = EntityInspector or {}
EntityInspector.ModelInspect = EntityInspector.ModelInspect or {}

local ModelInspect = EntityInspector.ModelInspect
local Debug = EntityInspector.Debug

local MAX_CANDIDATES = 24
local MAX_SCAN_KEYS = 48
local MAX_DEPTH = 3

local ROOTS = {
    { label = "entity", path = {} },
    { label = "entity.Properties", path = { "Properties" } },
    { label = "entity.PropertiesInstance", path = { "PropertiesInstance" } },
    { label = "entity.Properties.Database", path = { "Properties", "Database" } },
    { label = "entity.Properties.Render", path = { "Properties", "Render" } },
    { label = "entity.Properties.Physics", path = { "Properties", "Physics" } },
    { label = "entity.Properties.object", path = { "Properties", "object" } },
}

local DIRECT_NAMES = {
    "object_Model",
    "object_ModelDestroyed",
    "object_ModelFrozen",
    "Model",
    "model",
    "sModel",
    "fileModel",
    "fileModelPath",
    "modelPath",
    "geometry",
    "Geometry",
    "mesh",
    "Mesh",
}

local METHOD_NAMES = {
    "GetModel",
    "GetModelPath",
    "GetGeometry",
}

local function safePairs(value)
    local ok, iterator, state, first = pcall(pairs, value)
    if ok then return iterator, state, first end
    return nil, nil, nil
end

local function safeGet(root, key)
    if type(root) ~= "table" then return nil, false end
    local ok, value = pcall(function()
        return root[key]
    end)
    if ok then return value, true end
    return nil, false
end

local function safeCall(object, methodName)
    if type(object) ~= "table" then return nil end
    local method = safeGet(object, methodName)
    if type(method) ~= "function" then return nil end
    local ok, value = pcall(method, object)
    if ok then return value end
    return nil
end

local function readPath(root, path)
    local value = root
    for _, key in ipairs(path) do
        value = safeGet(value, key)
        if value == nil then return nil end
    end
    return value
end

local function sortedKeys(value, maxKeys)
    local iterator, state, key = safePairs(value)
    local keys = {}
    local count = 0
    if iterator == nil then return keys, false end

    while true do
        key = iterator(state, key)
        if key == nil then break end
        count = count + 1
        if count > maxKeys then return keys, true end
        keys[#keys + 1] = key
    end

    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys, false
end

local function isModelishKey(key)
    local text = string.lower(tostring(key or ""))
    return string.find(text, "model", 1, true) ~= nil or
        string.find(text, "mesh", 1, true) ~= nil or
        string.find(text, "geometry", 1, true) ~= nil or
        string.find(text, "geom", 1, true) ~= nil
end

local function looksLikeAssetPath(value)
    if type(value) ~= "string" then return false end
    local text = string.lower(value)
    return string.find(text, ".cgf", 1, true) ~= nil or
        string.find(text, ".cga", 1, true) ~= nil or
        string.find(text, ".chr", 1, true) ~= nil or
        string.find(text, ".skin", 1, true) ~= nil or
        string.find(text, "objects/", 1, true) ~= nil or
        string.find(text, "objects\\", 1, true) ~= nil
end

local function addCandidate(ctx, source, value, note)
    if value == nil then return end
    if ctx.seen[source] then return end
    if #ctx.candidates >= MAX_CANDIDATES then
        ctx.truncated = true
        return
    end

    ctx.seen[source] = true
    ctx.candidates[#ctx.candidates + 1] = {
        source = source,
        value = value,
        note = note,
        pathLike = looksLikeAssetPath(value),
    }
end

local function scanModelKeys(ctx, path, value, depth)
    if type(value) ~= "table" or depth >= MAX_DEPTH then return end
    if ctx.visited[value] then return end
    ctx.visited[value] = true

    local keys, truncated = sortedKeys(value, MAX_SCAN_KEYS)
    if truncated then ctx.scanTruncated = true end

    for _, key in ipairs(keys) do
        local child = safeGet(value, key)
        local childPath = path .. "." .. tostring(key)
        if isModelishKey(key) then
            addCandidate(ctx, childPath, child, "key-match")
        end
        if type(child) == "table" and depth + 1 < MAX_DEPTH then
            scanModelKeys(ctx, childPath, child, depth + 1)
        end
    end

    ctx.visited[value] = nil
end

local function valueText(value)
    if value == nil then return "nil" end
    if type(value) == "string" then return string.format("%q", value) end
    return Debug.Value(value)
end

local function chooseCandidate(candidates)
    local fallback = nil
    for _, candidate in ipairs(candidates) do
        if fallback == nil and type(candidate.value) == "string" then
            fallback = candidate
        end
        if candidate.pathLike then
            return candidate
        end
    end
    return fallback or candidates[1]
end

function ModelInspect.Collect(entity)
    local ctx = {
        candidates = {},
        seen = {},
        visited = {},
        truncated = false,
        scanTruncated = false,
    }

    for _, root in ipairs(ROOTS) do
        local object = readPath(entity, root.path)
        if object ~= nil then
            for _, name in ipairs(DIRECT_NAMES) do
                local value = safeGet(object, name)
                addCandidate(ctx, root.label .. "." .. name, value, "direct")
            end
            for _, name in ipairs(METHOD_NAMES) do
                local value = safeCall(object, name)
                addCandidate(ctx, root.label .. ":" .. name .. "()", value, "method")
            end
            scanModelKeys(ctx, root.label, object, 0)
        end
    end

    ctx.selected = chooseCandidate(ctx.candidates)
    return ctx
end

function ModelInspect.Log(info)
    info = info or {}
    local entity = info.entity
    Debug.Log("model begin")
    if type(entity) ~= "table" then
        Debug.Log("model blocked reason=selected-target-is-not-entity")
        Debug.Log("model end")
        return
    end

    local result = ModelInspect.Collect(entity)
    Debug.Log("model entity=" .. tostring(info.entityName) ..
        " class=" .. tostring(info.entityClass) ..
        " cryEntityId=" .. tostring(info.cryEntityId) ..
        " candidates=" .. tostring(#result.candidates))

    if result.selected ~= nil then
        Debug.Log("model selected source=" .. tostring(result.selected.source) ..
            " value=" .. valueText(result.selected.value))
    else
        Debug.Log("model selected=nil")
    end

    for index, candidate in ipairs(result.candidates) do
        Debug.Log("model-candidate[" .. tostring(index) .. "]" ..
            " source=" .. tostring(candidate.source) ..
            " type=" .. type(candidate.value) ..
            " pathLike=" .. tostring(candidate.pathLike == true) ..
            " note=" .. tostring(candidate.note) ..
            " value=" .. valueText(candidate.value))
    end

    if result.truncated then
        Debug.Log("model truncated maxCandidates=" .. tostring(MAX_CANDIDATES))
    end
    if result.scanTruncated then
        Debug.Log("model scanTruncated maxKeys=" .. tostring(MAX_SCAN_KEYS))
    end
    Debug.Log("model end")
end
local NEAR_RADIUS_DEFAULT = 15.0
local NEAR_RADIUS_MAX = 50.0
local NEAR_RESULT_LIMIT = 40

local HIT_MODEL_FIELDS = {
    "entity",
    "ent",
    "Entity",
    "pEntity",
    "hitEntity",
    "target",
    "renderNode",
    "render_node",
    "pRenderNode",
    "physEnt",
    "physicalEntity",
    "pCollider",
    "foreignData",
}

local function vectorDistance(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return nil end
    if type(a.x) ~= "number" or type(a.y) ~= "number" or type(a.z) ~= "number" then return nil end
    if type(b.x) ~= "number" or type(b.y) ~= "number" or type(b.z) ~= "number" then return nil end
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function distanceText(distance)
    if type(distance) ~= "number" then return "nil" end
    return string.format("%.2f", distance)
end

local function positionOf(entity)
    if type(entity) ~= "table" then return nil end
    for _, name in ipairs({ "GetWorldPos", "GetPos" }) do
        if type(entity[name]) == "function" then
            local ok, pos = pcall(entity[name], entity)
            if ok and type(pos) == "table" then return pos end
        end
    end
    return entity.position or entity.pos
end

local function entityName(entity)
    if type(entity) ~= "table" then return nil end
    if type(entity.GetName) == "function" then
        local ok, name = pcall(entity.GetName, entity)
        if ok and name ~= nil then return name end
    end
    return entity.name or entity.Name
end

local function entityClass(entity)
    if type(entity) ~= "table" then return nil end
    if type(entity.GetClass) == "function" then
        local ok, className = pcall(entity.GetClass, entity)
        if ok and className ~= nil then return className end
    end
    return entity.class or entity.Class or entity.className or entity.__class
end

local function entityId(entity)
    if type(entity) ~= "table" then return nil end
    return entity.id or entity.Id or entity.entityId or entity.EntityId
end

local function playerEntity()
    if type(player) == "table" then
        if type(player.entity) == "table" then return player.entity end
        return player
    end
    if type(System) == "table" and type(Game) == "table" and
            type(Game.GetPlayerId) == "function" and
            type(System.GetEntity) == "function" then
        local okId, id = pcall(Game.GetPlayerId)
        if okId and id ~= nil then
            local okEntity, entity = pcall(System.GetEntity, id)
            if okEntity and type(entity) == "table" then return entity end
        end
    end
    return nil
end

local function parseNearArgs(line)
    local text = tostring(line or "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    text = string.gsub(text, '^"(.*)"$', "%1")

    local radiusText, term = string.match(text, "^(%S+)%s*(.-)%s*$")
    local radius = tonumber(radiusText)
    if radius == nil then
        radius = NEAR_RADIUS_DEFAULT
        term = text
    end
    if radius <= 0 then radius = NEAR_RADIUS_DEFAULT end
    if radius > NEAR_RADIUS_MAX then radius = NEAR_RADIUS_MAX end
    if term == nil or term == "" then term = nil end
    return radius, term
end

local function collectNearbyEntities(center, radius)
    if type(System) ~= "table" then return nil, "System unavailable", nil end

    local provider = nil
    local entities = nil
    local err = nil
    if type(System.GetEntitiesInSphere) == "function" then
        local ok, result = pcall(System.GetEntitiesInSphere, center, radius)
        if ok then
            provider = "System.GetEntitiesInSphere"
            entities = result
        else
            err = result
        end
    end

    if entities == nil and type(System.GetEntities) == "function" then
        local ok, result = pcall(System.GetEntities)
        if ok then
            provider = "System.GetEntities"
            entities = result
        else
            err = result
        end
    end

    if entities == nil then return nil, err or "no entity enumeration API", provider end
    return entities, nil, provider
end

local function collectFromObject(ctx, label, object)
    if type(object) ~= "table" then return end
    for _, name in ipairs(DIRECT_NAMES) do
        local value = safeGet(object, name)
        addCandidate(ctx, label .. "." .. name, value, "direct")
    end
    for _, name in ipairs(METHOD_NAMES) do
        local value = safeCall(object, name)
        addCandidate(ctx, label .. ":" .. name .. "()", value, "method")
    end
    scanModelKeys(ctx, label, object, 0)
end

function ModelInspect.CollectFromObject(label, object)
    local ctx = {
        candidates = {},
        seen = {},
        visited = {},
        truncated = false,
        scanTruncated = false,
    }
    collectFromObject(ctx, label or "object", object)
    ctx.selected = chooseCandidate(ctx.candidates)
    return ctx
end

function ModelInspect.CollectFromHit(hit)
    local ctx = {
        candidates = {},
        seen = {},
        visited = {},
        truncated = false,
        scanTruncated = false,
    }

    collectFromObject(ctx, "hit", hit)
    if type(hit) == "table" then
        for _, field in ipairs(HIT_MODEL_FIELDS) do
            local value = safeGet(hit, field)
            if type(value) == "table" then
                collectFromObject(ctx, "hit." .. field, value)
            elseif value ~= nil then
                addCandidate(ctx, "hit." .. field, value, "hit-field")
            end
        end
    end

    ctx.selected = chooseCandidate(ctx.candidates)
    return ctx
end

function ModelInspect.LogHit(info)
    info = info or {}
    local hit = info.rawHit
    Debug.Log("hit-model begin")
    if type(hit) ~= "table" then
        Debug.Log("hit-model blocked reason=raw-hit-is-not-table")
        Debug.Log("hit-model end")
        return
    end

    Debug.Log("hit-model hit distance=" .. tostring(info.distance) ..
        " surface=" .. tostring(hit.surface or hit.surface_idx or hit.surfaceId or hit.material or hit.materialId) ..
        " entity=" .. tostring(info.entityName) ..
        " class=" .. tostring(info.entityClass) ..
        " cryEntityId=" .. tostring(info.cryEntityId) ..
        " raycastProvider=" .. tostring(info.raycastProvider))
    Debug.DumpBounded("hit-model rawHit", hit, 2, 24, 80)

    local result = ModelInspect.CollectFromHit(hit)
    Debug.Log("hit-model candidates=" .. tostring(#result.candidates))
    if result.selected ~= nil then
        Debug.Log("hit-model selected source=" .. tostring(result.selected.source) ..
            " value=" .. valueText(result.selected.value))
    else
        Debug.Log("hit-model selected=nil")
    end

    for index, candidate in ipairs(result.candidates) do
        Debug.Log("hit-model-candidate[" .. tostring(index) .. "]" ..
            " source=" .. tostring(candidate.source) ..
            " type=" .. type(candidate.value) ..
            " pathLike=" .. tostring(candidate.pathLike == true) ..
            " note=" .. tostring(candidate.note) ..
            " value=" .. valueText(candidate.value))
    end

    if result.truncated then
        Debug.Log("hit-model truncated maxCandidates=" .. tostring(MAX_CANDIDATES))
    end
    if result.scanTruncated then
        Debug.Log("hit-model scanTruncated maxKeys=" .. tostring(MAX_SCAN_KEYS))
    end
    Debug.Log("hit-model end")
end

local function matchesTerm(term, ...)
    if term == nil or term == "" then return true end
    local needle = string.lower(tostring(term))
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if value ~= nil and string.find(string.lower(tostring(value)), needle, 1, true) then
            return true
        end
    end
    return false
end
local MISC_EXCLUDED_CLASS_FRAGMENTS = {
    "player",
    "npc",
    "npc_female",
    "animdoor",
    "bedtrigger",
    "trigger",
    "area",
    "audioarea",
    "sound",
    "ambient",
    "ambience",
    "music",
    "volume",
    "navigation",
    "nav",
    "ai",
    "smartobject",
    "spawn",
    "marker",
    "waypoint",
}

local MISC_EXCLUDED_NAME_FRAGMENTS = {
    "bedtrigger",
    "trigger",
    "_trg",
    "area",
    "audioarea",
    "_aaa",
    "sound",
    "ambient",
    "ambience",
    "music",
    "volume",
    "navigation",
    "navmesh",
    "waypoint",
    "marker",
    "spawn",
    "player",
}

local function containsFragment(value, fragments)
    local text = string.lower(tostring(value or ""))
    for _, fragment in ipairs(fragments) do
        if string.find(text, fragment, 1, true) then return true, fragment end
    end
    return false, nil
end

local function miscExclusionReason(name, className)
    local hit, fragment = containsFragment(className, MISC_EXCLUDED_CLASS_FRAGMENTS)
    if hit then return "class:" .. tostring(fragment) end
    hit, fragment = containsFragment(name, MISC_EXCLUDED_NAME_FRAGMENTS)
    if hit then return "name:" .. tostring(fragment) end
    return nil
end

local function logNearbyModels(line, logPrefix, miscOnly)
    local radius, term = parseNearArgs(line)
    Debug.Log(logPrefix .. " begin radius=" .. tostring(radius) ..
        " term=" .. tostring(term) ..
        " miscOnly=" .. tostring(miscOnly == true))

    local playerEnt = playerEntity()
    local center = positionOf(playerEnt)
    if type(center) ~= "table" then
        Debug.Log(logPrefix .. " blocked reason=player-position-unavailable")
        Debug.Log(logPrefix .. " end")
        return
    end

    local entities, err, provider = collectNearbyEntities(center, radius)
    if entities == nil then
        Debug.Log(logPrefix .. " blocked provider=" .. tostring(provider) ..
            " reason=" .. tostring(err))
        Debug.Log(logPrefix .. " end")
        return
    end

    local iterator, state, key = safePairs(entities)
    if iterator == nil then
        Debug.Log(logPrefix .. " blocked provider=" .. tostring(provider) ..
            " reason=entities-not-iterable")
        Debug.Log(logPrefix .. " end")
        return
    end

    local rows = {}
    local seen = {}
    local scanned = 0
    local excluded = 0
    local noModel = 0
    while true do
        key = iterator(state, key)
        if key == nil then break end
        local entity = entities[key]
        if type(entity) == "table" and not seen[entity] then
            seen[entity] = true
            local pos = positionOf(entity)
            local distance = vectorDistance(center, pos)
            if provider == "System.GetEntitiesInSphere" or distance == nil or distance <= radius then
                scanned = scanned + 1
                local info = {
                    name = entityName(entity),
                    className = entityClass(entity),
                    cryEntityId = entityId(entity),
                    distance = distance,
                }
                local exclusionReason = miscOnly and miscExclusionReason(info.name, info.className) or nil
                if exclusionReason ~= nil then
                    excluded = excluded + 1
                else
                    local model = ModelInspect.Collect(entity)
                    local selected = model.selected
                    local modelValue = selected and selected.value or nil
                    local modelSource = selected and selected.source or nil
                    local usableModel = selected ~= nil and (not miscOnly or selected.pathLike == true)
                    if not usableModel then
                        noModel = noModel + 1
                    elseif matchesTerm(term, info.name, info.className, modelValue, modelSource) then
                        rows[#rows + 1] = {
                            name = info.name,
                            className = info.className,
                            cryEntityId = info.cryEntityId,
                            distance = distance,
                            model = modelValue,
                            source = modelSource,
                            pathLike = selected.pathLike,
                        }
                    end
                end
            end
        end
    end

    table.sort(rows, function(a, b)
        if a.distance == nil and b.distance == nil then return tostring(a.name) < tostring(b.name) end
        if a.distance == nil then return false end
        if b.distance == nil then return true end
        return a.distance < b.distance
    end)

    Debug.Log(logPrefix .. " provider=" .. tostring(provider) ..
        " scanned=" .. tostring(scanned) ..
        " matched=" .. tostring(#rows) ..
        " excluded=" .. tostring(excluded) ..
        " noUsableModel=" .. tostring(noModel) ..
        " limit=" .. tostring(NEAR_RESULT_LIMIT))

    local limit = math.min(#rows, NEAR_RESULT_LIMIT)
    for index = 1, limit do
        local row = rows[index]
        Debug.Log(logPrefix .. "[" .. tostring(index) .. "]" ..
            " distance=" .. distanceText(row.distance) ..
            " name=" .. tostring(row.name) ..
            " class=" .. tostring(row.className) ..
            " cryEntityId=" .. tostring(row.cryEntityId) ..
            " modelSource=" .. tostring(row.source) ..
            " pathLike=" .. tostring(row.pathLike == true) ..
            " model=" .. valueText(row.model))
    end
    if #rows > limit then
        Debug.Log(logPrefix .. " truncated remaining=" .. tostring(#rows - limit))
    end
    Debug.Log(logPrefix .. " end")
end

function ModelInspect.LogNearby(line)
    logNearbyModels(line, "model-near", false)
end

function ModelInspect.LogMiscNearby(line)
    logNearbyModels(line, "model-misc", true)
end
