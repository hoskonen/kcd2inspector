EntityInspector = EntityInspector or {}
EntityInspector.Generic = EntityInspector.Generic or {}

local Generic = EntityInspector.Generic
local Debug = EntityInspector.Debug

local TOP_KEY_LIMIT = 48
local CALLABLE_KEY_LIMIT = 48
local FIND_DEPTH = 4
local FIND_KEYS = 32
local FIND_LINES = 80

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

local function sortedKeys(value, maxKeys)
    local iterator, state, key = safePairs(value)
    local keys = {}
    local count = 0

    if iterator == nil then return keys, false end

    while true do
        key = iterator(state, key)
        if key == nil then break end

        count = count + 1
        if count > maxKeys then
            return keys, true
        end

        keys[#keys + 1] = key
    end

    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)

    return keys, false
end

local function compactValue(value)
    local valueType = type(value)
    if valueType == "nil" then return "nil" end
    if valueType == "string" then return string.format("%q", value) end
    if valueType == "number" or valueType == "boolean" then return tostring(value) end
    return valueType
end

local function splitPath(path)
    local parts = {}
    for part in string.gmatch(tostring(path or ""), "[^%.]+") do
        if part ~= "" then parts[#parts + 1] = part end
    end
    return parts
end

local function resolvePath(entity, path)
    local parts = splitPath(path)
    if #parts == 0 then return entity, "entity" end

    local index = 1
    if parts[1] == "entity" then index = 2 end

    local value = entity
    local resolved = "entity"
    for i = index, #parts do
        local key = parts[i]
        local nextValue, ok = safeGet(value, key)
        resolved = resolved .. "." .. key
        if not ok then return nil, resolved, "read-error" end
        if nextValue == nil then return nil, resolved, "nil" end
        value = nextValue
    end

    return value, resolved, nil
end

local function addNormalized(result, key, value)
    result.values[key] = compactValue(value)
end

function Generic.ResolvePath(entity, path)
    return resolvePath(entity, path)
end

function Generic.SafeGet(root, key)
    return safeGet(root, key)
end

function Generic.Extract(info, path)
    info = info or {}
    local entity = info.entity or info.entity
    local target, resolvedPath, err = resolvePath(entity, path)
    if err ~= nil then
        target = nil
    end

    local result = {
        inspectorName = "generic",
        kind = "generic",
        entity = entity,
        target = target,
        path = resolvedPath,
        pathError = err,
        entityName = info.entityName,
        entityClass = info.entityClass,
        cryEntityId = info.cryEntityId,
        hitPosition = info.hitPosition,
        distance = info.distance,
        fields = {},
        values = {},
    }

    addNormalized(result, "entityName", result.entityName)
    addNormalized(result, "entityClass", result.entityClass)
    addNormalized(result, "cryEntityId", result.cryEntityId)
    addNormalized(result, "path", result.path)
    addNormalized(result, "pathType", type(target))

    if err ~= nil then return result end

    local keys, truncated = sortedKeys(target, TOP_KEY_LIMIT)
    for _, key in ipairs(keys) do
        local value = safeGet(target, key)
        local item = {
            key = tostring(key),
            valueType = type(value),
            value = value,
            compact = compactValue(value),
            callable = type(value) == "function",
        }
        result.fields[#result.fields + 1] = item
        addNormalized(result, "top." .. tostring(key), item.compact)
    end
    result.topLevelTruncated = truncated

    return result
end

function Generic.LogSummary(result)
    result = result or {}
    Debug.Log("generic-summary path=" .. tostring(result.path) ..
        " pathError=" .. tostring(result.pathError) ..
        " pathType=" .. type(result.target) ..
        " name=" .. compactValue(result.entityName) ..
        " class=" .. compactValue(result.entityClass) ..
        " cryEntityId=" .. compactValue(result.cryEntityId) ..
        " topKeys=" .. tostring(#(result.fields or {})) ..
        " truncated=" .. tostring(result.topLevelTruncated == true))
end

function Generic.LogFingerprint(result)
    local fields = result and result.fields or {}
    Debug.Log("generic-fingerprint begin path=" .. tostring(result and result.path))
    if result and result.pathError ~= nil then
        Debug.Log("generic-fingerprint error=" .. tostring(result.pathError))
    end
    for _, item in ipairs(fields) do
        Debug.Log("generic-field path=" .. tostring(result.path) ..
            " key=" .. tostring(item.key) ..
            " type=" .. tostring(item.valueType) ..
            " callable=" .. tostring(item.callable == true) ..
            " value=" .. tostring(item.compact))
    end
    if result and result.topLevelTruncated then
        Debug.Log("generic-fingerprint truncated maxKeys=" .. tostring(TOP_KEY_LIMIT))
    end
    Debug.Log("generic-fingerprint end")
end

function Generic.LogCallableKeys(value, path)
    local keys, truncated = sortedKeys(value, CALLABLE_KEY_LIMIT)
    local count = 0
    Debug.Log("generic-callables begin path=" .. tostring(path or "entity"))
    for _, key in ipairs(keys) do
        local item = safeGet(value, key)
        if type(item) == "function" then
            count = count + 1
            Debug.Log("generic-callable path=" .. tostring(path or "entity") ..
                " key=" .. tostring(key))
        end
    end
    Debug.Log("generic-callables end count=" .. tostring(count) ..
        " truncated=" .. tostring(truncated == true))
end

function Generic.LogPath(entity, path, maxDepth)
    local value, resolved, err = resolvePath(entity, path)
    if err ~= nil then
        Debug.Log("generic-get path=" .. tostring(path) ..
            " resolved=" .. tostring(resolved) ..
            " error=" .. tostring(err))
        return nil, resolved, err
    end

    Debug.Log("generic-get path=" .. tostring(path) ..
        " resolved=" .. tostring(resolved) ..
        " type=" .. type(value) ..
        " value=" .. Debug.Value(value))

    if type(value) == "table" then
        Debug.DumpBounded("generic-get-dump " .. resolved, value,
            tonumber(maxDepth) or 1, 24, 60)
    end

    return value, resolved, nil
end

local function containsTerm(value, term)
    if term == nil or term == "" then return false end
    return string.find(string.lower(tostring(value)), term, 1, true) ~= nil
end

local function findRecursive(ctx, path, value, depth)
    if ctx.lines >= ctx.maxLines then return end

    if containsTerm(path, ctx.term) or
            (type(value) ~= "table" and containsTerm(value, ctx.term)) then
        ctx.lines = ctx.lines + 1
        Debug.Log("generic-find path=" .. path ..
            " type=" .. type(value) ..
            " value=" .. Debug.Value(value))
    end

    if type(value) ~= "table" or depth >= ctx.maxDepth then return end
    if ctx.seen[value] then return end
    ctx.seen[value] = true

    local keys, truncated = sortedKeys(value, ctx.maxKeys)
    for _, key in ipairs(keys) do
        if ctx.lines >= ctx.maxLines then break end
        local child = safeGet(value, key)
        findRecursive(ctx, path .. "." .. tostring(key), child, depth + 1)
    end

    if truncated and ctx.lines < ctx.maxLines then
        ctx.lines = ctx.lines + 1
        Debug.Log("generic-find path=" .. path ..
            " truncated maxKeys=" .. tostring(ctx.maxKeys))
    end

    ctx.seen[value] = nil
end

function Generic.Find(entity, term, path)
    term = string.lower(tostring(term or ""))
    if term == "" then
        Debug.Log("generic-find missing term")
        return
    end

    local value, resolved, err = resolvePath(entity, path)
    if err ~= nil then
        Debug.Log("generic-find path=" .. tostring(path) ..
            " resolved=" .. tostring(resolved) ..
            " error=" .. tostring(err))
        return
    end

    local ctx = {
        term = term,
        lines = 0,
        maxLines = FIND_LINES,
        maxDepth = FIND_DEPTH,
        maxKeys = FIND_KEYS,
        seen = {},
    }

    Debug.Log("generic-find begin path=" .. tostring(resolved) ..
        " term=" .. term ..
        " maxDepth=" .. tostring(FIND_DEPTH) ..
        " maxKeys=" .. tostring(FIND_KEYS) ..
        " maxLines=" .. tostring(FIND_LINES))
    findRecursive(ctx, resolved, value, 0)
    Debug.Log("generic-find end matches=" .. tostring(ctx.lines))
end