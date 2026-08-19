EntityInspector = EntityInspector or {}
EntityInspector.Debug = EntityInspector.Debug or {}

local Debug = EntityInspector.Debug
local PREFIX = "[EntityInspector]"

function Debug.Log(message)
    System.LogAlways(PREFIX .. " " .. tostring(message))
end

function Debug.Safe(label, fn)
    local ok, a, b, c, d = pcall(fn)
    if ok then
        return true, a, b, c, d
    end

    Debug.Log("error label=" .. tostring(label) .. " message=" .. tostring(a))
    return false, nil, a
end

function Debug.Value(value)
    local valueType = type(value)
    if valueType == "nil" then return "nil" end
    if valueType == "string" then return string.format("%q", value) end
    if valueType == "number" or valueType == "boolean" then return tostring(value) end

    if valueType == "table" then
        local rttrName = rawget(value, "__rttr_name")
        local cppName = rawget(value, "__cpp_name")
        local handle = rawget(value, "__rttr_handle")

        if rttrName ~= nil or cppName ~= nil or handle ~= nil then
            return string.format(
                "table(rttr=%s cpp=%s handle=%s)",
                tostring(rttrName),
                tostring(cppName),
                tostring(handle)
            )
        end
    end

    return valueType .. "(" .. tostring(value) .. ")"
end

function Debug.DumpTable(label, value, maxEntries)
    maxEntries = tonumber(maxEntries) or 24

    if type(value) ~= "table" then
        Debug.Log(label .. " = " .. Debug.Value(value))
        return
    end

    Debug.Log(label .. " type=table")

    local count = 0
    for key, item in pairs(value) do
        count = count + 1
        if count > maxEntries then
            Debug.Log(label .. " ... truncated")
            return
        end

        Debug.Log(label .. "." .. tostring(key) .. " = " .. Debug.Value(item))
    end
end

local function safePairs(value)
    local ok, iterator, state, first = pcall(pairs, value)
    if ok then
        return iterator, state, first
    end

    Debug.Log("dump pairs failed error=" .. tostring(iterator))
    return nil, nil, nil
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

local function logBounded(ctx, message)
    if ctx.lines >= ctx.maxLines then
        if not ctx.truncatedByLines then
            Debug.Log(ctx.rootLabel .. " ... truncated maxLines=" ..
                tostring(ctx.maxLines))
            ctx.truncatedByLines = true
        end
        return false
    end

    ctx.lines = ctx.lines + 1
    Debug.Log(message)
    return true
end

local function dumpBounded(label, value, depth, maxDepth, maxKeys, seen, ctx)
    if not logBounded(ctx, label .. " = " .. Debug.Value(value)) then
        return
    end

    if type(value) ~= "table" then return end
    if depth >= maxDepth then return end

    seen = seen or {}
    if seen[value] then
        logBounded(ctx, label .. " = <cycle>")
        return
    end
    seen[value] = true

    local keys, truncated = sortedKeys(value, maxKeys)
    for _, key in ipairs(keys) do
        if ctx.lines >= ctx.maxLines then break end

        local ok, item = pcall(function()
            return value[key]
        end)

        if ok then
            dumpBounded(label .. "." .. tostring(key), item,
                depth + 1, maxDepth, maxKeys, seen, ctx)
        else
            logBounded(ctx, label .. "." .. tostring(key) ..
                " = <read-error " .. tostring(item) .. ">")
        end
    end

    if truncated then
        logBounded(ctx, label .. " ... truncated maxKeys=" .. tostring(maxKeys))
    end

    seen[value] = nil
end

function Debug.DumpBounded(label, value, maxDepth, maxKeys, maxLines)
    local ctx = {
        rootLabel = label,
        lines = 0,
        maxLines = tonumber(maxLines) or 120,
        truncatedByLines = false,
    }

    dumpBounded(label, value, 0, tonumber(maxDepth) or 2,
        tonumber(maxKeys) or 16, {}, ctx)
end