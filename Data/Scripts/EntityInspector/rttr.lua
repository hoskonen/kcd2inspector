EntityInspector = EntityInspector or {}
EntityInspector.RTTRInspect = EntityInspector.RTTRInspect or {}

local RTTRInspect = EntityInspector.RTTRInspect
local Debug = EntityInspector.Debug

local MEMBER_LIMIT = 64

local function safeRawGet(value, key)
    if type(value) ~= "table" then return nil end
    local ok, result = pcall(rawget, value, key)
    if ok then return result end
    return nil
end

local function safePairs(value)
    local ok, iterator, state, first = pcall(pairs, value)
    if ok then return iterator, state, first end
    return nil, nil, nil
end

local function safeIndex(value, key)
    local ok, result = pcall(function()
        return value[key]
    end)
    if ok then return result end
    return nil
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

local function classTable(object)
    if type(object) ~= "table" then return nil end
    local mt = getmetatable(object)
    if type(mt) == "table" and type(mt.__index) == "table" then
        return mt.__index
    end
    return nil
end

local function rttrTypeText(object)
    local class = classTable(object)
    local objectRttrName = safeRawGet(object, "__rttr_name")
    local classRttrName = safeRawGet(class, "__rttr_name")
    local cppName = safeRawGet(class, "__cpp_name") or safeRawGet(object, "__cpp_name")
    local generatedClass = safeRawGet(class, "__rttr_generated_class")
    local handle = safeRawGet(object, "__rttr_handle")

    if objectRttrName == nil and classRttrName == nil and
            cppName == nil and generatedClass == nil and handle == nil then
        return "nil"
    end

    return "rttrName=" .. tostring(objectRttrName or classRttrName) ..
        ",cppName=" .. tostring(cppName) ..
        ",generatedClass=" .. tostring(generatedClass) ..
        ",handle=" .. tostring(handle)
end

local function isRttrWrapper(object)
    return rttrTypeText(object) ~= "nil"
end

local function inventoryClass()
    return wh and wh.entitymodule and wh.entitymodule.Inventory
end

local function logCandidate(source, value)
    local Inventory = inventoryClass()
    local wrapped = nil
    local inventoryResult = "unavailable"
    local wrapperResult = rttrTypeText(value)
    local err = nil

    if type(Inventory) == "table" and type(Inventory.of) == "function" then
        local ok, result, resultErr = pcall(Inventory.of, value)
        if ok then
            wrapped = result
            inventoryResult = Debug.Value(result)
            err = resultErr
            if wrapped ~= nil then
                wrapperResult = rttrTypeText(wrapped)
            end
        else
            inventoryResult = "nil"
            err = result
        end
    else
        err = "wh.entitymodule.Inventory.of unavailable"
    end

    Debug.Log("rttr-candidate candidateSource=" .. tostring(source) ..
        " luaType=" .. type(value) ..
        " value=" .. Debug.Value(value) ..
        " Inventory.of result=" .. tostring(inventoryResult) ..
        " RTTR wrapper/type result=" .. tostring(wrapperResult) ..
        " error=" .. tostring(err))

    if wrapped ~= nil then return wrapped end
    if isRttrWrapper(value) then return value end
    return nil
end

local function inventoryCandidateWrapper(object, path)
    local lowerPath = string.lower(tostring(path or ""))
    if string.find(lowerPath, "inventory", 1, true) == nil then return nil, false end
    if type(object) ~= "table" then return nil, false end

    local thisValue = safeRawGet(object, "__this")
    if thisValue == nil then return nil, false end

    Debug.Log("rttr-candidates begin path=" .. tostring(path) ..
        " mode=inventory-like-with-__this")

    local tableWrapper = logCandidate("table", object)
    local thisWrapper = logCandidate("__this", thisValue)

    Debug.Log("rttr-candidates end selected=" ..
        tostring(tableWrapper ~= nil and "table" or
            (thisWrapper ~= nil and "__this" or "nil")))

    return tableWrapper or thisWrapper, true
end

local function logMembers(label, object)
    local keys, truncated = sortedKeys(object, MEMBER_LIMIT)
    local props = 0
    local methods = 0

    for _, key in ipairs(keys) do
        if string.sub(tostring(key), 1, 2) ~= "__" then
            local value = safeIndex(object, key)
            if type(value) == "function" then
                methods = methods + 1
                Debug.Log("rttr-method source=" .. label .. " name=" .. tostring(key))
            else
                props = props + 1
                Debug.Log("rttr-property source=" .. label ..
                    " name=" .. tostring(key) ..
                    " type=" .. type(value) ..
                    " value=" .. Debug.Value(value))
            end
        end
    end

    Debug.Log("rttr-members source=" .. label ..
        " properties=" .. tostring(props) ..
        " methods=" .. tostring(methods) ..
        " truncated=" .. tostring(truncated == true))
end

function RTTRInspect.LogPath(entity, path)
    if type(RTTR) ~= "table" then
        Debug.Log("rttr unavailable reason=RTTR-table-missing")
        return
    end

    local object, resolved, err = EntityInspector.Generic.ResolvePath(entity, path)
    if err ~= nil then
        Debug.Log("rttr path=" .. tostring(path) ..
            " resolved=" .. tostring(resolved) ..
            " error=" .. tostring(err))
        return
    end

    local candidate, candidateMode = inventoryCandidateWrapper(object, resolved)
    if candidateMode and candidate ~= nil then
        object = candidate
    end

    local class = classTable(object)
    local objectRttrName = safeRawGet(object, "__rttr_name")
    local objectHandle = safeRawGet(object, "__rttr_handle")
    local classRttrName = safeRawGet(class, "__rttr_name")
    local cppName = safeRawGet(class, "__cpp_name") or safeRawGet(object, "__cpp_name")
    local generatedClass = safeRawGet(class, "__rttr_generated_class")

    Debug.Log("rttr path=" .. tostring(resolved) ..
        " luaType=" .. type(object) ..
        " rttrName=" .. tostring(objectRttrName or classRttrName) ..
        " cppName=" .. tostring(cppName) ..
        " generatedClass=" .. tostring(generatedClass) ..
        " handle=" .. tostring(objectHandle))

    if objectRttrName == nil and classRttrName == nil and cppName == nil then
        Debug.Log("rttr note=selected-path-is-not-a-LuaUtils-RTTR-wrapper")
        return
    end

    if type(class) == "table" then
        logMembers("class", class)
    else
        logMembers("object", object)
    end
end