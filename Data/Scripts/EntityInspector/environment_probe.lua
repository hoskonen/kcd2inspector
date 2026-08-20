EntityInspector = EntityInspector or {}
EntityInspector.EnvironmentProbe = EntityInspector.EnvironmentProbe or {}

local Probe = EntityInspector.EnvironmentProbe
local Debug = EntityInspector.Debug

Probe._originalStartLockPicking = Probe._originalStartLockPicking or nil
Probe._wrapped = Probe._wrapped or false
Probe._locationsCalled = Probe._locationsCalled or false
Probe._lastLocationName = Probe._lastLocationName or nil

local LOCATION_LIMIT = 32
local LOCATION_FIELD_LIMIT = 14
local LOCATION_PROBE_LIMIT = 33
local LOCATION_PROBE_MEMBER_LIMIT = 36
local LOCATION_PROBE_RELEVANT_LIMIT = 18
local AUDIO_KEY_LIMIT = 24
local ENTITY_RADIUS_DEFAULT = 50.0
local ENTITY_RADIUS_MAX = 150.0
local ENTITY_SUMMARY_LIMIT = 220
local ENTITY_DETAIL_LIMIT = 30
local ENTITY_RAW_LIMIT = 6
local ENTITY_SCALAR_LIMIT = 36
local ENTITY_CALLABLE_LIMIT = 36
local LOCKPICK_AUDIO_RADIUS = 5.0
local LOCKPICK_AUDIO_LIMIT = 16

local LOCATION_FIELDS = {
    "name", "Name", "id", "ID", "Id", "locationId", "LocationId",
    "type", "Type", "category", "Category", "center", "Center",
    "position", "Position", "pos", "Pos", "radius", "Radius",
    "bounds", "Bounds", "parent", "Parent", "active", "Active",
    "current", "Current", "IsActive", "IsCurrent",
}

local LOCATION_PROBE_TERMS = {
    "name", "id", "position", "center", "radius", "bounds", "area", "shape",
    "contains", "inside", "isinside", "ispointinside", "isinlocation",
    "active", "enabled", "entity", "entityid",
}

local LOCATION_POINT_METHODS = {
    "Contains", "contains", "IsInside", "isInside", "Inside", "inside",
    "IsPointInside", "isPointInside", "IsInLocation", "isInLocation",
}

local AUDIO_GLOBALS = {
    "AudioUtils", "Sound", "SoundSystem", "AudioSystem", "Music", "MusicManager",
    "Ambience", "AmbienceManager", "EnvironmentAudio", "Soundscape", "FMOD",
}

local AUDIO_FIELDS = {
    "ambience", "Ambience", "ambient", "Ambient", "environment", "Environment",
    "soundscape", "Soundscape", "audioState", "AudioState", "musicState", "MusicState",
    "locationMusicState", "LocationMusicState", "currentMusic", "CurrentMusic",
    "currentAmbience", "CurrentAmbience", "CurrentSoundscape", "GetCurrentAmbience",
    "GetAmbience", "GetCurrentSoundscape", "GetSoundscape", "GetMusicState",
    "GetLocationMusicState", "GetCurrentEnvironment", "GetEnvironment",
}

local ENTITY_PRIORITY_TERMS = {
    "audio", "sound", "ambient", "ambience", "environment", "volume", "area",
    "trigger", "water", "river", "stream", "forest", "vegetation", "location",
    "camp", "music", "weather",
}

local ENTITY_DETAIL_TERMS = {
    "audiotrigger", "triggername", "environment", "ambience", "ambient",
    "event", "switch", "state", "rtpc", "radius", "area", "volume",
    "enabled", "water",
}

local LOCKPICK_AUDIO_CLASSES = {
    AudioAreaAmbience = true,
    AudioAreaEntity = true,
    AudioAreaRandom = true,
}

local function pack(...)
    return { n = select("#", ...), ... }
end

local function unpackPacked(values)
    return unpack(values, 1, values.n)
end

local function valueText(value)
    if value == nil then return "nil" end
    if type(value) == "string" then return value end
    return tostring(value)
end

local function safeGet(object, key)
    if type(object) ~= "table" then return nil, "object-not-table" end
    local ok, value = pcall(function() return object[key] end)
    if ok then return value, nil end
    return nil, value
end

local function safePairs(value)
    local ok, iterator, state, first = pcall(pairs, value)
    if ok then return iterator, state, first end
    return nil, nil, nil, iterator
end

local function safeCall(object, name)
    if type(object) ~= "table" then return nil, "object-not-table" end
    local fn = safeGet(object, name)
    if type(fn) ~= "function" then return nil, "method-missing" end
    local ok, a, b, c = pcall(fn, object)
    if ok then return a, b, c end
    return nil, a
end

local function safeGlobalCall(object, name)
    if type(object) ~= "table" then return nil, "object-not-table" end
    local fn = safeGet(object, name)
    if type(fn) ~= "function" then return nil, "method-missing" end
    local ok, a, b, c = pcall(fn)
    if ok then return a, b, c end
    return nil, a
end

local function tryEntityName(entity)
    if type(entity) ~= "table" then return nil end
    if type(entity.GetName) == "function" then
        local ok, name = pcall(entity.GetName, entity)
        if ok and name ~= nil then return name end
    end
    return entity.name
end

local function playerEntity()
    local candidates = { "player", "g_localActor", "LocalPlayer" }
    for _, name in ipairs(candidates) do
        local value = rawget(_G, name)
        if type(value) == "table" then return value, name end
    end
    if type(System) == "table" and type(System.GetEntityByName) == "function" then
        for _, name in ipairs({ "Henry", "Dude", "player" }) do
            local ok, value = pcall(System.GetEntityByName, name)
            if ok and type(value) == "table" then return value, "System.GetEntityByName(" .. name .. ")" end
        end
    end
    if type(Game) == "table" and type(Game.GetPlayerId) == "function" and
            type(System) == "table" and type(System.GetEntity) == "function" then
        local okId, playerId = pcall(Game.GetPlayerId)
        if okId and playerId ~= nil then
            local okEntity, value = pcall(System.GetEntity, playerId)
            if okEntity and type(value) == "table" then return value, "System.GetEntity(Game.GetPlayerId())" end
        end
    end
    return nil, nil
end

local function positionOf(entity)
    if type(entity) ~= "table" then return nil end
    for _, name in ipairs({ "GetWorldPos", "GetPos" }) do
        if type(entity[name]) == "function" then
            local ok, pos = pcall(entity[name], entity)
            if ok and pos ~= nil then return pos, ":" .. name .. "()" end
        end
    end
    return entity.position or entity.pos, ".position/.pos"
end

local function vectorText(pos)
    if type(pos) ~= "table" then return valueText(pos) end
    return valueText(pos.x) .. "," .. valueText(pos.y) .. "," .. valueText(pos.z)
end

local function vectorDistance(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return nil end
    if type(a.x) ~= "number" or type(a.y) ~= "number" or type(a.z) ~= "number" then return nil end
    if type(b.x) ~= "number" or type(b.y) ~= "number" or type(b.z) ~= "number" then return nil end
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function scalarFingerprint(value)
    local t = type(value)
    if t == "nil" or t == "string" or t == "number" or t == "boolean" or t == "userdata" then
        return valueText(value)
    end
    if t == "table" then
        local rttrName = rawget(value, "__rttr_name")
        local cppName = rawget(value, "__cpp_name")
        local handle = rawget(value, "__rttr_handle")
        if rttrName ~= nil or cppName ~= nil or handle ~= nil then
            return Debug.Value(value)
        end
        if value.x ~= nil or value.y ~= nil or value.z ~= nil then
            return vectorText(value)
        end
    end
    return Debug.Value(value)
end

local function fieldOrCall(object, name)
    local value, err = safeGet(object, name)
    if value ~= nil and type(value) ~= "function" then
        return value, "." .. name, nil
    end
    if err ~= nil and err ~= "object-not-table" then return nil, "." .. name, err end

    value, err = safeCall(object, name)
    if value ~= nil then return value, ":" .. name .. "()", nil end
    if err ~= "method-missing" and err ~= "object-not-table" then
        return nil, ":" .. name .. "()", err
    end

    value, err = safeGlobalCall(object, name)
    if value ~= nil then return value, name .. "()", nil end
    return nil, name, err
end

local function firstLocationName(location)
    for _, name in ipairs({ "name", "Name", "GetName", "locationName", "LocationName" }) do
        local value = fieldOrCall(location, name)
        if value ~= nil and type(value) ~= "table" then return tostring(value) end
    end
    return nil
end

local function inspectTargetEntity(target)
    local entity = nil
    if type(target) == "table" then
        entity = target
    elseif target ~= nil and System and type(System.GetEntity) == "function" then
        local ok, value = pcall(System.GetEntity, target)
        if ok then entity = value end
    end

    local info = EntityInspector.Inspect.Entity(entity)
    local result = nil
    if info.entity ~= nil then
        local ok, inspected = pcall(function()
            return EntityInspector.Registry.Inspect(info)
        end)
        if ok then result = inspected end
    end

    return entity, info, result
end

local function logTarget(target)
    local entity, info, result = inspectTargetEntity(target)
    Debug.Log("env-probe target" ..
        " class=" .. valueText(info.entityClass) ..
        " cryEntityId=" .. valueText(info.cryEntityId) ..
        " entityUuid=" .. valueText(result and result.entityUuid) ..
        " entityName=" .. valueText(info.entityName or tryEntityName(entity)) ..
        " inventoryWuid=" .. valueText(result and result.inventoryWuid) ..
        " generatedInventory=" .. valueText(result and result.generatedInventory) ..
        " contextLabel=" .. valueText(result and result.chestContextLabel))
end

local function logPlayer()
    local entity, source = playerEntity()
    local pos, posSource = positionOf(entity)
    Debug.Log("env-probe player source=" .. valueText(source) ..
        " position=" .. vectorText(pos) ..
        " positionSource=" .. valueText(posSource))
end

local function logLocationFingerprint(prefix, location, index)
    local parts = {}
    local useful = 0
    local fieldCount = 0
    for _, field in ipairs(LOCATION_FIELDS) do
        fieldCount = fieldCount + 1
        if fieldCount > LOCATION_FIELD_LIMIT then break end
        local value, source, err = fieldOrCall(location, field)
        if value ~= nil then
            useful = useful + 1
            parts[#parts + 1] = field .. "=" .. scalarFingerprint(value) .. " source=" .. source
        elseif err ~= nil and err ~= "method-missing" and err ~= "object-not-table" then
            parts[#parts + 1] = field .. "=<error " .. tostring(err) .. ">"
        end
    end

    Debug.Log(prefix .. "[" .. tostring(index) .. "]" ..
        " luaType=" .. type(location) ..
        " rttr=" .. valueText(type(location) == "table" and rawget(location, "__rttr_name") or nil) ..
        " usefulFields=" .. tostring(useful) ..
        " " .. table.concat(parts, " "))
end


local function parseRadius(value)
    local radius = tonumber(value) or ENTITY_RADIUS_DEFAULT
    if radius <= 0 then radius = ENTITY_RADIUS_DEFAULT end
    if radius > ENTITY_RADIUS_MAX then radius = ENTITY_RADIUS_MAX end
    return radius
end

local function lowerText(value)
    return string.lower(tostring(value or ""))
end

local function containsAny(text, terms)
    local lower = lowerText(text)
    for _, term in ipairs(terms) do
        if string.find(lower, term, 1, true) then return true, term end
    end
    return false, nil
end

local function entityClass(entity)
    if type(entity) ~= "table" then return nil end
    local value = entity.class or entity.Class
    if value ~= nil then return value end
    if type(entity.GetClass) == "function" then
        local ok, className = pcall(entity.GetClass, entity)
        if ok then return className end
    end
    return nil
end

local function entityId(entity)
    if type(entity) ~= "table" then return nil end
    return entity.id or entity.Id or entity.entityId or entity.EntityId
end

local function scanScalarFields(entity, terms)
    if type(entity) ~= "table" then return false, nil end
    local iterator, state, key = safePairs(entity)
    if iterator == nil then return false, nil end
    local count = 0
    while true do
        key = iterator(state, key)
        if key == nil then break end
        count = count + 1
        if count > ENTITY_SCALAR_LIMIT then break end
        local ok, value = pcall(function() return entity[key] end)
        if ok then
            local keyHit, keyTerm = containsAny(key, terms)
            if keyHit then return true, "key:" .. tostring(key) .. ":" .. tostring(keyTerm) end
            local valueType = type(value)
            if valueType == "string" or valueType == "number" or valueType == "boolean" then
                local valueHit, valueTerm = containsAny(value, terms)
                if valueHit then return true, "value:" .. tostring(key) .. ":" .. tostring(valueTerm) end
            end
        end
    end
    return false, nil
end

local function scanNamedTableFields(entity, tableName, terms)
    local tableValue = safeGet(entity, tableName)
    if type(tableValue) ~= "table" then return false, nil end
    local hit, reason = scanScalarFields(tableValue, terms)
    if hit then return true, tostring(tableName) .. "." .. tostring(reason) end
    return false, nil
end

local function entityPriority(entity, className, name)
    local hit, term = containsAny(className, ENTITY_PRIORITY_TERMS)
    if hit then return true, "class:" .. tostring(term) end
    hit, term = containsAny(name, ENTITY_PRIORITY_TERMS)
    if hit then return true, "name:" .. tostring(term) end
    hit, term = scanScalarFields(entity, ENTITY_DETAIL_TERMS)
    if hit then return true, term end
    hit, term = scanNamedTableFields(entity, "Properties", ENTITY_DETAIL_TERMS)
    if hit then return true, term end
    return scanNamedTableFields(entity, "PropertiesInstance", ENTITY_DETAIL_TERMS)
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

    if entities == nil then
        return nil, err or "no entity enumeration API", provider
    end
    return entities, nil, provider
end

local function collectEntityFingerprints(center, radius)
    local entities, err, provider = collectNearbyEntities(center, radius)
    if entities == nil then return nil, err, provider end

    local iterator, state, key, pairsErr = safePairs(entities)
    if iterator == nil then return nil, pairsErr or "entities-not-iterable", provider end

    local fingerprints = {}
    local seen = {}
    local total = 0
    while true do
        key = iterator(state, key)
        if key == nil then break end
        local entity = entities[key]
        if type(entity) == "table" and not seen[entity] then
            seen[entity] = true
            local pos = positionOf(entity)
            local distance = vectorDistance(center, pos)
            if provider == "System.GetEntitiesInSphere" or distance == nil or distance <= radius then
                total = total + 1
                local className = entityClass(entity)
                local name = tryEntityName(entity)
                local priority, priorityReason = entityPriority(entity, className, name)
                fingerprints[#fingerprints + 1] = {
                    entity = entity,
                    distance = distance,
                    cryEntityId = entityId(entity),
                    className = className,
                    name = name,
                    position = pos,
                    priority = priority,
                    priorityReason = priorityReason,
                }
            end
        end
    end

    table.sort(fingerprints, function(a, b)
        if a.distance == nil and b.distance == nil then return tostring(a.name) < tostring(b.name) end
        if a.distance == nil then return false end
        if b.distance == nil then return true end
        return a.distance < b.distance
    end)

    return fingerprints, nil, provider, total
end

local function distanceText(distance)
    if type(distance) ~= "number" then return "nil" end
    return string.format("%.2f", distance)
end

local function logTopLevelScalars(label, entity)
    if type(entity) ~= "table" then
        Debug.Log(label .. " scalar-fields unavailable luaType=" .. type(entity))
        return
    end
    local iterator, state, key, err = safePairs(entity)
    if iterator == nil then
        Debug.Log(label .. " scalar-fields error=" .. valueText(err))
        return
    end
    local shown = 0
    local scanned = 0
    Debug.Log(label .. " scalar-fields begin")
    while true do
        key = iterator(state, key)
        if key == nil then break end
        scanned = scanned + 1
        if scanned > ENTITY_SCALAR_LIMIT then
            Debug.Log(label .. " scalar-fields truncated scannedLimit=" .. tostring(ENTITY_SCALAR_LIMIT))
            break
        end
        local ok, value = pcall(function() return entity[key] end)
        if ok then
            local valueType = type(value)
            if valueType == "nil" or valueType == "string" or valueType == "number" or
                    valueType == "boolean" or valueType == "userdata" then
                shown = shown + 1
                Debug.Log(label .. " scalar key=" .. tostring(key) ..
                    " type=" .. valueType ..
                    " value=" .. valueText(value))
            elseif valueType == "table" and (value.x ~= nil or value.y ~= nil or value.z ~= nil) then
                shown = shown + 1
                Debug.Log(label .. " scalar key=" .. tostring(key) ..
                    " type=vector-like value=" .. vectorText(value))
            end
        else
            Debug.Log(label .. " scalar key=" .. tostring(key) .. " error=" .. valueText(value))
        end
    end
    Debug.Log(label .. " scalar-fields end shown=" .. tostring(shown))
end

local function logCallableKeys(label, entity)
    if type(entity) ~= "table" then
        Debug.Log(label .. " callable-keys unavailable luaType=" .. type(entity))
        return
    end
    local iterator, state, key, err = safePairs(entity)
    if iterator == nil then
        Debug.Log(label .. " callable-keys error=" .. valueText(err))
        return
    end
    local keys = {}
    while true do
        key = iterator(state, key)
        if key == nil then break end
        local ok, value = pcall(function() return entity[key] end)
        if ok and type(value) == "function" then
            keys[#keys + 1] = tostring(key)
            if #keys >= ENTITY_CALLABLE_LIMIT then break end
        end
    end
    table.sort(keys)
    Debug.Log(label .. " callable-keys count=" .. tostring(#keys) ..
        " keys=" .. table.concat(keys, ","))
end

local function logEntityDetail(label, fingerprint, index)
    local entity = fingerprint.entity
    Debug.Log(label .. " detail[" .. tostring(index) .. "] begin" ..
        " distance=" .. distanceText(fingerprint.distance) ..
        " cryEntityId=" .. valueText(fingerprint.cryEntityId) ..
        " class=" .. valueText(fingerprint.className) ..
        " name=" .. valueText(fingerprint.name) ..
        " position=" .. vectorText(fingerprint.position) ..
        " priorityReason=" .. valueText(fingerprint.priorityReason))
    if type(entity) == "table" then
        Debug.DumpBounded(label .. " detail[" .. tostring(index) .. "].Properties",
            entity.Properties, 2, 20, 80)
        Debug.DumpBounded(label .. " detail[" .. tostring(index) .. "].PropertiesInstance",
            entity.PropertiesInstance, 2, 20, 80)
        logTopLevelScalars(label .. " detail[" .. tostring(index) .. "]", entity)
        logCallableKeys(label .. " detail[" .. tostring(index) .. "]", entity)
    end
    Debug.Log(label .. " detail[" .. tostring(index) .. "] end")
end
local function callRpgFunction(name, arg)
    if type(RPG) ~= "table" then return nil, "RPG table unavailable" end
    local fn = RPG[name]
    if type(fn) ~= "function" then return nil, "RPG." .. name .. " unavailable" end
    local ok, a, b = nil, nil, nil
    if arg == nil then
        ok, a, b = pcall(fn)
    else
        ok, a, b = pcall(fn, arg)
    end
    if ok then return a, b end
    return nil, a
end

function Probe.LogLocations(reason)
    Debug.Log("env-probe locations begin reason=" .. valueText(reason))
    local locations, err = callRpgFunction("GetLocations")
    if locations == nil then
        Debug.Log("env-probe locations blocked call=RPG.GetLocations error=" .. valueText(err))
        Debug.Log("env-probe locations end")
        return nil
    end

    Debug.Log("env-probe locations call=RPG.GetLocations luaType=" .. type(locations) ..
        " value=" .. Debug.Value(locations))
    if type(locations) ~= "table" then
        Debug.Log("env-probe locations end")
        return nil
    end

    local count = #locations
    local shown = count
    if shown > LOCATION_LIMIT then shown = LOCATION_LIMIT end
    Debug.Log("env-probe locations count=" .. tostring(count) ..
        " shown=" .. tostring(shown) ..
        " limit=" .. tostring(LOCATION_LIMIT))

    local discoveredName = nil
    for index = 1, shown do
        local location = locations[index]
        if discoveredName == nil then discoveredName = firstLocationName(location) end
        logLocationFingerprint("env-probe location", location, index)
    end

    if count > LOCATION_LIMIT then
        Debug.Log("env-probe locations truncated remaining=" .. tostring(count - LOCATION_LIMIT))
    end

    if discoveredName ~= nil then
        Probe._lastLocationName = discoveredName
        local byName, byNameErr = callRpgFunction("GetLocationByName", discoveredName)
        Debug.Log("env-probe location-by-name name=" .. valueText(discoveredName) ..
            " luaType=" .. type(byName) ..
            " value=" .. Debug.Value(byName) ..
            " error=" .. valueText(byNameErr))
        if byName ~= nil then logLocationFingerprint("env-probe location-by-name", byName, 1) end
    else
        Debug.Log("env-probe location-by-name skipped reason=no-name-discovered")
    end

    Debug.Log("env-probe locations end")
    return discoveredName
end

local function logAudioObject(label, object)
    if type(object) ~= "table" then
        Debug.Log("env-probe audio-object name=" .. label .. " luaType=" .. type(object) .. " value=" .. valueText(object))
        return
    end

    local keys = {}
    local count = 0
    for key, value in pairs(object) do
        local textKey = tostring(key)
        local lower = string.lower(textKey)
        if string.find(lower, "ambien") or string.find(lower, "ambient") or
                string.find(lower, "environment") or string.find(lower, "soundscape") or
                string.find(lower, "audio") or string.find(lower, "music") or
                string.find(lower, "fmod") or string.find(lower, "state") or
                string.find(lower, "event") then
            count = count + 1
            keys[#keys + 1] = textKey .. ":" .. type(value)
            if count >= AUDIO_KEY_LIMIT then break end
        end
    end
    table.sort(keys)
    Debug.Log("env-probe audio-object name=" .. label ..
        " luaType=table filteredKeyCount=" .. tostring(count) ..
        " keys=" .. table.concat(keys, ","))

    local fieldCount = 0
    for _, field in ipairs(AUDIO_FIELDS) do
        fieldCount = fieldCount + 1
        if fieldCount > AUDIO_KEY_LIMIT then break end
        local value, source, err = fieldOrCall(object, field)
        if value ~= nil or (err ~= nil and err ~= "method-missing" and err ~= "object-not-table") then
            Debug.Log("env-probe audio name=" .. label ..
                " identifier=" .. field ..
                " source=" .. valueText(source) ..
                " value=" .. scalarFingerprint(value) ..
                " error=" .. valueText(err))
        end
    end
end


local function readFromRoots(entity, names)
    local roots = {
        { label = "entity", value = entity },
        { label = "Properties", value = type(entity) == "table" and entity.Properties or nil },
        { label = "PropertiesInstance", value = type(entity) == "table" and entity.PropertiesInstance or nil },
    }
    for _, root in ipairs(roots) do
        if type(root.value) == "table" then
            for _, name in ipairs(names) do
                local value = safeGet(root.value, name)
                if value ~= nil then return value, root.label .. "." .. name end
            end
        end
    end
    return nil, nil
end

local function readNestedFromRoots(entity, paths)
    local roots = {
        { label = "entity", value = entity },
        { label = "Properties", value = type(entity) == "table" and entity.Properties or nil },
        { label = "PropertiesInstance", value = type(entity) == "table" and entity.PropertiesInstance or nil },
    }
    for _, root in ipairs(roots) do
        if type(root.value) == "table" then
            for _, path in ipairs(paths) do
                local value = root.value
                local ok = true
                for _, key in ipairs(path) do
                    if type(value) ~= "table" then ok = false break end
                    value = safeGet(value, key)
                    if value == nil then ok = false break end
                end
                if ok then return value, root.label .. "." .. table.concat(path, ".") end
            end
        end
    end
    return nil, nil
end

local function asNumber(value)
    if type(value) == "number" then return value end
    return tonumber(value)
end

local function audioActive(bIsPlaying, fFadeValue, nState)
    if bIsPlaying == true then return true end
    local fade = asNumber(fFadeValue)
    if fade ~= nil and fade > 0 then return true end
    local state = asNumber(nState)
    if state ~= nil and state > 0 then return true end
    if bIsPlaying == false or fade == 0 or state == 0 then return false end
    return nil
end

local function normalizeAudioArea(fingerprint)
    local entity = fingerprint.entity
    local bIsPlaying = readFromRoots(entity, { "bIsPlaying", "isPlaying", "IsPlaying" })
    local fFadeValue = readFromRoots(entity, { "fFadeValue", "fade", "Fade", "fadeValue" })
    local nState = readFromRoots(entity, { "nState", "state", "State" })
    local audioTriggerPlayTrigger = readNestedFromRoots(entity, {
        { "audioTrigger", "PlayTrigger" },
        { "audioTrigger", "playTrigger" },
        { "audioTrigger", "sPlayTrigger" },
        { "AudioTrigger", "PlayTrigger" },
        { "AudioTrigger", "playTrigger" },
    })
    local audioEnvironmentEnvironment = readNestedFromRoots(entity, {
        { "audioEnvironment", "Environment" },
        { "audioEnvironment", "environment" },
        { "AudioEnvironment", "Environment" },
        { "AudioEnvironment", "environment" },
    })

    if audioTriggerPlayTrigger == nil then
        audioTriggerPlayTrigger = readFromRoots(entity, {
            "audioTriggerPlayTrigger", "audioTrigger_PlayTrigger", "sPlayTrigger",
            "playTrigger", "PlayTrigger", "triggerName", "audioTrigger",
        })
    end
    if audioEnvironmentEnvironment == nil then
        audioEnvironmentEnvironment = readFromRoots(entity, {
            "audioEnvironmentEnvironment", "audioEnvironment_Environment",
            "sEnvironment", "environment", "Environment", "audioEnvironment",
        })
    end

    local fRtpcDistance = readFromRoots(entity, {
        "fRtpcDistance", "rtpcDistance", "RtpcDistance", "distanceRtpc",
    })

    return {
        className = fingerprint.className,
        name = fingerprint.name,
        distance = fingerprint.distance,
        bIsPlaying = bIsPlaying,
        fFadeValue = fFadeValue,
        nState = nState,
        active = audioActive(bIsPlaying, fFadeValue, nState),
        audioTriggerPlayTrigger = audioTriggerPlayTrigger,
        audioEnvironmentEnvironment = audioEnvironmentEnvironment,
        fRtpcDistance = fRtpcDistance,
    }
end

local function collectLockpickAudio(center)
    local fingerprints, err, provider = collectEntityFingerprints(center, LOCKPICK_AUDIO_RADIUS)
    if fingerprints == nil then return nil, err, provider end
    local audio = {}
    for _, fingerprint in ipairs(fingerprints) do
        if LOCKPICK_AUDIO_CLASSES[tostring(fingerprint.className)] then
            audio[#audio + 1] = normalizeAudioArea(fingerprint)
            if #audio >= LOCKPICK_AUDIO_LIMIT then break end
        end
    end
    return audio, nil, provider
end

local function tableKeysByType(value, wantType, limit)
    local result = {}
    if type(value) ~= "table" then return result, false, "not-table" end
    local iterator, state, key, err = safePairs(value)
    if iterator == nil then return result, false, err end
    local scanned = 0
    local truncated = false
    while true do
        key = iterator(state, key)
        if key == nil then break end
        scanned = scanned + 1
        if scanned > limit then truncated = true break end
        local ok, item = pcall(function() return value[key] end)
        if ok and (wantType == nil or type(item) == wantType) then
            result[#result + 1] = tostring(key) .. ":" .. type(item)
        end
    end
    table.sort(result)
    return result, truncated, nil
end

local function relevantLocationFields(location)
    local fields = {}
    local roots = {
        { label = "location", value = location },
        { label = "Properties", value = type(location) == "table" and location.Properties or nil },
        { label = "PropertiesInstance", value = type(location) == "table" and location.PropertiesInstance or nil },
    }
    for _, root in ipairs(roots) do
        if type(root.value) == "table" then
            local iterator, state, key = safePairs(root.value)
            local scanned = 0
            if iterator ~= nil then
                while true do
                    key = iterator(state, key)
                    if key == nil then break end
                    scanned = scanned + 1
                    if scanned > LOCATION_PROBE_MEMBER_LIMIT then break end
                    local keyHit = containsAny(key, LOCATION_PROBE_TERMS)
                    if keyHit then
                        local ok, value = pcall(function() return root.value[key] end)
                        fields[#fields + 1] = root.label .. "." .. tostring(key) .. "=" ..
                            (ok and scalarFingerprint(value) or ("<read-error " .. tostring(value) .. ">"))
                        if #fields >= LOCATION_PROBE_RELEVANT_LIMIT then return fields end
                    end
                end
            end
        end
    end
    return fields
end

local function callLocationPointMethod(location, methodName, playerPos)
    if type(location) ~= "table" then return nil, "not-table" end
    local fn = safeGet(location, methodName)
    if type(fn) ~= "function" then return nil, "missing" end

    local attempts = {
        { label = "self,pos", args = { location, playerPos } },
        { label = "self,x,y,z", args = { location, playerPos.x, playerPos.y, playerPos.z } },
        { label = "pos", args = { playerPos } },
        { label = "x,y,z", args = { playerPos.x, playerPos.y, playerPos.z } },
        { label = "self", args = { location } },
        { label = "noargs", args = {} },
    }
    local errors = {}
    for _, attempt in ipairs(attempts) do
        local ok, value = pcall(fn, unpack(attempt.args))
        if ok then
            return value, attempt.label
        end
        errors[#errors + 1] = attempt.label .. "=" .. tostring(value)
    end
    return nil, table.concat(errors, " | ")
end

local function locationGeometryCandidate(location)
    local center, centerSource = readFromRoots(location, {
        "center", "Center", "position", "Position", "pos", "Pos", "worldPosition", "WorldPosition",
    })
    local radius, radiusSource = readFromRoots(location, {
        "radius", "Radius", "fRadius", "range", "Range", "areaRadius", "AreaRadius",
    })
    if type(center) == "table" and asNumber(radius) ~= nil then
        return center, asNumber(radius), centerSource, radiusSource
    end
    return nil, nil, centerSource, radiusSource
end

local function testLocationGeometry(location, playerPos)
    local center, radius, centerSource, radiusSource = locationGeometryCandidate(location)
    if center == nil or radius == nil then
        return nil, "missing-center-or-radius centerSource=" .. valueText(centerSource) ..
            " radiusSource=" .. valueText(radiusSource)
    end
    local distance = vectorDistance(playerPos, center)
    if distance == nil then
        return nil, "center-not-vector center=" .. scalarFingerprint(center) ..
            " radius=" .. tostring(radius)
    end
    return distance <= radius,
        "field:center+radius centerSource=" .. valueText(centerSource) ..
        " radiusSource=" .. valueText(radiusSource) ..
        " center=" .. vectorText(center) ..
        " radius=" .. tostring(radius) ..
        " distance=" .. distanceText(distance)
end

local function locationEntityCandidate(location)
    local value, source = readFromRoots(location, {
        "entity", "Entity", "entityId", "EntityId", "idEntity", "areaEntity", "AreaEntity",
        "areaEntityId", "AreaEntityId", "locationEntity", "LocationEntity",
    })
    if value ~= nil then return value, source end
    return readNestedFromRoots(location, {
        { "area", "entity" }, { "area", "entityId" }, { "Area", "Entity" }, { "Area", "EntityId" },
        { "shape", "entity" }, { "shape", "entityId" }, { "Shape", "Entity" }, { "Shape", "EntityId" },
    })
end

local function resolveEntityCandidate(value)
    if type(value) == "table" then return value, "table" end
    if value ~= nil and type(System) == "table" and type(System.GetEntity) == "function" then
        local ok, entity = pcall(System.GetEntity, value)
        if ok and type(entity) == "table" then return entity, "System.GetEntity" end
    end
    return nil, nil
end

function Probe.LogLocationMembershipProbe(reason)
    Debug.Log("location-membership probe begin reason=" .. valueText(reason))
    local player, playerSource = playerEntity()
    local playerPos, playerPosSource = positionOf(player)
    Debug.Log("location-membership playerPosition=" .. vectorText(playerPos) ..
        " playerSource=" .. valueText(playerSource) ..
        " playerPositionSource=" .. valueText(playerPosSource))
    if type(playerPos) ~= "table" then
        Debug.Log("location-membership unresolved reason=no-player-position")
        Debug.Log("location-membership probe end")
        return
    end

    local locations, err = callRpgFunction("GetLocations")
    if type(locations) ~= "table" then
        Debug.Log("location-membership unresolved reason=RPG.GetLocations failed error=" .. valueText(err) ..
            " luaType=" .. type(locations))
        Debug.Log("location-membership probe end")
        return
    end

    local count = #locations
    local shown = count
    if shown > LOCATION_PROBE_LIMIT then shown = LOCATION_PROBE_LIMIT end
    Debug.Log("location-membership locations count=" .. tostring(count) ..
        " inspected=" .. tostring(shown) ..
        " limit=" .. tostring(LOCATION_PROBE_LIMIT))

    local foundLocation = nil
    local foundMethod = nil
    local inspectedNames = {}
    local methodAttempts = 0
    local entityRefs = 0

    for index = 1, shown do
        local location = locations[index]
        local name = firstLocationName(location)
        inspectedNames[#inspectedNames + 1] = valueText(name)
        local ordinaryKeys, ordinaryTruncated, ordinaryErr = tableKeysByType(location, nil, LOCATION_PROBE_MEMBER_LIMIT)
        local callableKeys, callableTruncated, callableErr = tableKeysByType(location, "function", LOCATION_PROBE_MEMBER_LIMIT)
        local mtKeys = {}
        local mtErr = nil
        local okMt, mt = pcall(getmetatable, location)
        if okMt and type(mt) == "table" then
            mtKeys, _, mtErr = tableKeysByType(mt, nil, LOCATION_PROBE_MEMBER_LIMIT)
        elseif not okMt then
            mtErr = mt
        end
        local relevant = relevantLocationFields(location)

        Debug.Log("location-membership location[" .. tostring(index) .. "]" ..
            " name=" .. valueText(name) ..
            " luaType=" .. type(location) ..
            " ordinaryKeys=" .. table.concat(ordinaryKeys, ",") ..
            " ordinaryTruncated=" .. tostring(ordinaryTruncated) ..
            " ordinaryErr=" .. valueText(ordinaryErr))
        Debug.Log("location-membership location[" .. tostring(index) .. "]" ..
            " callableKeys=" .. table.concat(callableKeys, ",") ..
            " callableTruncated=" .. tostring(callableTruncated) ..
            " callableErr=" .. valueText(callableErr))
        Debug.Log("location-membership location[" .. tostring(index) .. "]" ..
            " metatableKeys=" .. table.concat(mtKeys, ",") ..
            " metatableErr=" .. valueText(mtErr))
        Debug.Log("location-membership location[" .. tostring(index) .. "]" ..
            " relevantFields=" .. table.concat(relevant, " | "))

        local geometryResult, geometrySource = testLocationGeometry(location, playerPos)
        Debug.Log("location-membership location[" .. tostring(index) .. "] geometryTest=" ..
            valueText(geometryResult) ..
            " source=" .. valueText(geometrySource))
        if geometryResult == true and foundLocation == nil then
            foundLocation = name or ("index:" .. tostring(index))
            foundMethod = geometrySource
        end

        local entityValue, entitySource = locationEntityCandidate(location)
        if entityValue ~= nil then
            entityRefs = entityRefs + 1
            local entity, resolvedBy = resolveEntityCandidate(entityValue)
            local entityPos = positionOf(entity)
            Debug.Log("location-membership location[" .. tostring(index) .. "] entityRef=" ..
                scalarFingerprint(entityValue) ..
                " source=" .. valueText(entitySource) ..
                " resolvedBy=" .. valueText(resolvedBy) ..
                " entityName=" .. valueText(tryEntityName(entity)) ..
                " entityClass=" .. valueText(entityClass(entity)) ..
                " entityPosition=" .. vectorText(entityPos) ..
                " entityDistance=" .. distanceText(vectorDistance(playerPos, entityPos)))
        end

        for _, methodName in ipairs(LOCATION_POINT_METHODS) do
            local value, source = callLocationPointMethod(location, methodName, playerPos)
            if source ~= "missing" then
                methodAttempts = methodAttempts + 1
                Debug.Log("location-membership location[" .. tostring(index) .. "] method=" .. methodName ..
                    " source=" .. valueText(source) ..
                    " result=" .. scalarFingerprint(value))
                if value == true and foundLocation == nil then
                    foundLocation = name or ("index:" .. tostring(index))
                    foundMethod = methodName .. "(" .. tostring(source) .. ")"
                end
            end
        end
    end

    if count > LOCATION_PROBE_LIMIT then
        Debug.Log("location-membership locations truncated remaining=" .. tostring(count - LOCATION_PROBE_LIMIT))
    end

    if foundLocation ~= nil then
        Debug.Log("location-membership playerPosition=" .. vectorText(playerPos) ..
            " location=" .. valueText(foundLocation) ..
            " method=" .. valueText(foundMethod))
    else
        Debug.Log("location-membership unresolved reason=no containment method or center/radius geometry returned true; inspected=" ..
            tostring(shown) .. " locations; methodAttempts=" .. tostring(methodAttempts) ..
            "; entityRefs=" .. tostring(entityRefs) ..
            "; names=" .. table.concat(inspectedNames, ","))
    end
    Debug.Log("location-membership probe end")
end
local function resolveLocationKey()
    local name = nil
    local source = "unresolved"
    local entity = playerEntity()
    local pos = positionOf(entity)

    if type(RPG) == "table" then
        for _, candidate in ipairs({ "GetCurrentLocation", "GetCurrentRPGLocation", "GetNearestLocation", "GetLocation" }) do
            local fn = RPG[candidate]
            if type(fn) == "function" then
                local ok, value = pcall(fn)
                if ok and value ~= nil then
                    name = firstLocationName(value) or name or scalarFingerprint(value)
                    source = "RPG." .. candidate .. "()"
                    break
                end
                if pos ~= nil then
                    ok, value = pcall(fn, pos)
                    if ok and value ~= nil then
                        name = firstLocationName(value) or name or scalarFingerprint(value)
                        source = "RPG." .. candidate .. "(playerPosition)"
                        break
                    end
                end
            end
        end
    end

    return name, source, pos
end

local function logLocationKey(reason)
    local name, source, pos = resolveLocationKey()
    Debug.Log("env-probe location-key reason=" .. valueText(reason) ..
        " name=" .. valueText(name) ..
        " source=" .. valueText(source) ..
        " playerPosition=" .. vectorText(pos) ..
        " note=full-location-scan-via-ki_env_locations")
    return name, source, pos
end

function Probe.LogLocationKey(reason)
    Debug.Log("env-location begin reason=" .. valueText(reason))
    logLocationKey(reason)
    Debug.Log("env-location end")
end

function Probe.LogNearbyEntities(radiusArg)
    local radius = parseRadius(radiusArg)
    Debug.Log("env-entities begin radius=" .. tostring(radius) ..
        " radiusArg=" .. valueText(radiusArg) ..
        " maxRadius=" .. tostring(ENTITY_RADIUS_MAX))

    local player, playerSource = playerEntity()
    local center, centerSource = positionOf(player)
    Debug.Log("env-entities center source=" .. valueText(playerSource) ..
        " position=" .. vectorText(center) ..
        " positionSource=" .. valueText(centerSource))
    if type(center) ~= "table" then
        Debug.Log("env-entities blocked reason=no-player-position")
        Debug.Log("env-entities end")
        return
    end

    local fingerprints, err, provider, total = collectEntityFingerprints(center, radius)
    if fingerprints == nil then
        Debug.Log("env-entities blocked provider=" .. valueText(provider) ..
            " error=" .. valueText(err))
        Debug.Log("env-entities end")
        return
    end

    local shown = #fingerprints
    if shown > ENTITY_SUMMARY_LIMIT then shown = ENTITY_SUMMARY_LIMIT end
    Debug.Log("env-entities provider=" .. valueText(provider) ..
        " found=" .. tostring(#fingerprints) ..
        " total=" .. tostring(total) ..
        " shown=" .. tostring(shown) ..
        " summaryLimit=" .. tostring(ENTITY_SUMMARY_LIMIT))

    local detailed = 0
    for index = 1, shown do
        local item = fingerprints[index]
        Debug.Log("env-entities item[" .. tostring(index) .. "]" ..
            " distance=" .. distanceText(item.distance) ..
            " cryEntityId=" .. valueText(item.cryEntityId) ..
            " class=" .. valueText(item.className) ..
            " name=" .. valueText(item.name) ..
            " position=" .. vectorText(item.position) ..
            " priority=" .. tostring(item.priority == true) ..
            " priorityReason=" .. valueText(item.priorityReason))
        if item.priority and detailed < ENTITY_DETAIL_LIMIT then
            detailed = detailed + 1
            logEntityDetail("env-entities", item, index)
        end
    end

    if #fingerprints > ENTITY_SUMMARY_LIMIT then
        Debug.Log("env-entities truncated remaining=" .. tostring(#fingerprints - ENTITY_SUMMARY_LIMIT))
    end
    Debug.Log("env-entities prioritizedDetails=" .. tostring(detailed) ..
        " detailLimit=" .. tostring(ENTITY_DETAIL_LIMIT))
    Debug.Log("env-entities end")
end

function Probe.LogNearbyEntitiesRaw(fragmentArg)
    local fragment = tostring(fragmentArg or "")
    fragment = string.gsub(fragment, "^%s+", "")
    fragment = string.gsub(fragment, "%s+$", "")
    fragment = string.gsub(fragment, '^"(.*)"$', "%1")
    Debug.Log("env-entities-raw begin fragment=" .. string.format("%q", fragment) ..
        " radius=" .. tostring(ENTITY_RADIUS_DEFAULT))
    if fragment == "" then
        Debug.Log("env-entities-raw blocked reason=missing-fragment")
        Debug.Log("env-entities-raw end")
        return
    end

    local player, playerSource = playerEntity()
    local center, centerSource = positionOf(player)
    Debug.Log("env-entities-raw center source=" .. valueText(playerSource) ..
        " position=" .. vectorText(center) ..
        " positionSource=" .. valueText(centerSource))
    if type(center) ~= "table" then
        Debug.Log("env-entities-raw blocked reason=no-player-position")
        Debug.Log("env-entities-raw end")
        return
    end

    local fingerprints, err, provider = collectEntityFingerprints(center, ENTITY_RADIUS_DEFAULT)
    if fingerprints == nil then
        Debug.Log("env-entities-raw blocked provider=" .. valueText(provider) ..
            " error=" .. valueText(err))
        Debug.Log("env-entities-raw end")
        return
    end

    local shown = 0
    local matched = 0
    for index, item in ipairs(fingerprints) do
        local classHit = string.find(lowerText(item.className), lowerText(fragment), 1, true) ~= nil
        local nameHit = string.find(lowerText(item.name), lowerText(fragment), 1, true) ~= nil
        if classHit or nameHit then
            matched = matched + 1
            if shown < ENTITY_RAW_LIMIT then
                shown = shown + 1
                Debug.Log("env-entities-raw match[" .. tostring(shown) .. "] sourceIndex=" .. tostring(index) ..
                    " distance=" .. distanceText(item.distance) ..
                    " cryEntityId=" .. valueText(item.cryEntityId) ..
                    " class=" .. valueText(item.className) ..
                    " name=" .. valueText(item.name) ..
                    " position=" .. vectorText(item.position))
                Debug.DumpBounded("env-entities-raw match[" .. tostring(shown) .. "].entity",
                    item.entity, 3, 32, 120)
            end
        end
    end

    if matched > ENTITY_RAW_LIMIT then
        Debug.Log("env-entities-raw truncated remaining=" .. tostring(matched - ENTITY_RAW_LIMIT))
    end
    Debug.Log("env-entities-raw provider=" .. valueText(provider) ..
        " matched=" .. tostring(matched) ..
        " shown=" .. tostring(shown) ..
        " rawLimit=" .. tostring(ENTITY_RAW_LIMIT))
    Debug.Log("env-entities-raw end")
end

function Probe.LogAudio()
    Debug.Log("env-probe audio begin")
    for _, name in ipairs(AUDIO_GLOBALS) do
        logAudioObject(name, rawget(_G, name))
    end

    if type(wh) == "table" then
        logAudioObject("wh.soundmodule", wh.soundmodule)
        logAudioObject("wh.musicmodule", wh.musicmodule)
        logAudioObject("wh.shared", wh.shared)
    end
    if type(AudioUtils) == "table" and type(AudioUtils.LookupTriggerID) == "function" then
        for _, trigger in ipairs({ "ambience", "ambient", "location_music", "music_location", "soundscape" }) do
            local ok, value = pcall(AudioUtils.LookupTriggerID, trigger)
            Debug.Log("env-probe audio lookupTrigger name=" .. trigger ..
                " value=" .. valueText(ok and value or nil) ..
                " error=" .. valueText(ok and nil or value))
        end
    end

    Debug.Log("env-probe audio end")
end

local function scanNearbyAudioContext(prefix)
    local player = playerEntity()
    local playerPos = positionOf(player)
    if type(playerPos) ~= "table" then
        Debug.Log(prefix .. " count=0 reason=no-player-position")
        return nil
    end

    local audio, err = collectLockpickAudio(playerPos)
    if audio == nil then
        Debug.Log(prefix .. " count=0 reason=" .. valueText(err))
        return nil
    end

    Debug.Log(prefix .. " count=" .. tostring(#audio))
    for _, item in ipairs(audio) do
        Debug.Log(prefix ..
            " name=" .. valueText(item.name) ..
            " class=" .. valueText(item.className) ..
            " distance=" .. distanceText(item.distance) ..
            " active=" .. valueText(item.active) ..
            " trigger=" .. valueText(item.audioTriggerPlayTrigger))
    end
    return audio
end

function Probe.ScanNearbyAudioContext(prefix)
    return scanNearbyAudioContext(prefix or "nearby-audio")
end

function Probe.LogEnvironment(target, reason)
    scanNearbyAudioContext("lockpick-audio")
end

function Probe.Register()
    if Probe._wrapped then return true end
    local native = rawget(_G, "Minigame")
    if type(native) ~= "table" or type(native.StartLockPicking) ~= "function" then
        Debug.Log("env-probe hook unavailable global=Minigame.StartLockPicking type=" ..
            type(native == nil and nil or native.StartLockPicking))
        return false
    end

    Probe._originalStartLockPicking = Probe._originalStartLockPicking or native.StartLockPicking
    local original = Probe._originalStartLockPicking
    native.StartLockPicking = function(...)
        local args = pack(...)
        local okProbe, errProbe = pcall(function()
            Probe.LogEnvironment(args[1], "Minigame.StartLockPicking")
        end)
        if not okProbe then
            Debug.Log("env-probe hook-error error=" .. valueText(errProbe))
        end
        return original(unpackPacked(args))
    end

    Probe._wrapped = true
    Debug.Log("env-probe hook-bound source=Minigame.StartLockPicking")
    return true
end

function Probe.Reset(reason)
    local native = rawget(_G, "Minigame")
    if type(native) == "table" and Probe._originalStartLockPicking ~= nil then
        native.StartLockPicking = Probe._originalStartLockPicking
    end
    Probe._wrapped = false
    Probe._locationsCalled = false
    Debug.Log("env-probe reset reason=" .. valueText(reason))
end












