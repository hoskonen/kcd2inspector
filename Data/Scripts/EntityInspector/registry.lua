EntityInspector = EntityInspector or {}
EntityInspector.Registry = EntityInspector.Registry or {}

local Registry = EntityInspector.Registry
local Debug = EntityInspector.Debug

Registry.inspectors = Registry.inspectors or {}

local GROUP_FIELDS = {
    identity = {
        "cryEntityId",
        "inventoryWuid",
        "entityUuid",
        "entityName",
        "nativeInventoryBinding",
    },
    classification = {
        "sGeneratedInventory",
        "esChestContextLabel",
        "sWH_AI_EntityCategory",
        "model",
        "resourcePrefix",
        "chestArchetype",
    },
    state = {
        "bLocked",
        "bOpened",
        "interactive",
        "lockFanciness",
    },
}

local GROUP_ORDER = { "classification", "identity", "state" }

local function valueText(value)
    if value == nil then return "nil" end
    if type(value) == "string" then return value end
    return tostring(value)
end

local function addValue(values, key, value)
    if value == nil then
        values[key] = "nil"
    elseif type(value) == "string" then
        values[key] = value
    else
        values[key] = tostring(value)
    end
end

local function hasTable(entity, key)
    return type(entity) == "table" and type(entity[key]) == "table"
end

local function parseEntityName(name)
    local text = tostring(name or "")
    local bracketName = string.match(text, "%[(.-)%]")
    local core = bracketName or text
    local uuid = string.match(core, "([0-9a-fA-F]+%-[0-9a-fA-F]+%-[0-9a-fA-F]+%-[0-9a-fA-F]+%-[0-9a-fA-F]+)$")
    local stem = core
    if uuid ~= nil then
        stem = string.sub(core, 1, string.len(core) - string.len(uuid))
        stem = string.gsub(stem, "[_%-]$", "")
    end

    local resourcePrefix = nil
    local archetype = stem ~= "" and stem or nil
    local prefix, last = string.match(stem, "^(.+)_(Chest%.[^_]+)$")
    if prefix ~= nil then
        resourcePrefix = prefix
        archetype = last
    end

    return {
        entityUuid = uuid,
        nameStem = stem ~= "" and stem or nil,
        resourcePrefix = resourcePrefix,
        chestArchetype = archetype,
    }
end

function Registry.Register(definition)
    if type(definition) ~= "table" or definition.name == nil then return false end

    for index, item in ipairs(Registry.inspectors) do
        if item.name == definition.name then
            Registry.inspectors[index] = definition
            return true
        end
    end

    Registry.inspectors[#Registry.inspectors + 1] = definition
    return true
end

function Registry.RegisterDefaults()
    Registry.Register({
        name = "stash",
        priority = 100,
        matches = function(info)
            local entity = info and info.entity
            local className = tostring(info and info.entityClass or "")
            return className == "Stash" or hasTable(entity, "stash") or
                hasTable(entity, "lockBase") or hasTable(entity, "inventory")
        end,
        extract = function(info)
            local result = EntityInspector.Stash.Extract(info)
            local parsed = parseEntityName(result.entityName)
            result.inspectorName = "stash"
            result.kind = "stash"
            result.entityUuid = parsed.entityUuid
            result.nameStem = parsed.nameStem
            result.resourcePrefix = parsed.resourcePrefix
            result.chestArchetype = parsed.chestArchetype

            result.identity = result.identity or {}
            result.classification = result.classification or {}
            result.state = result.state or {}
            result.identity.entityUuid = result.entityUuid
            result.identity.entityName = result.entityName
            result.identity.cryEntityId = result.cryEntityId
            result.identity.inventoryWuid = result.inventoryWuid
            result.identity.nativeInventoryBinding = result.nativeInventoryBinding
            result.classification.sGeneratedInventory = result.generatedInventory
            result.classification.esChestContextLabel = result.chestContextLabel
            result.classification.sWH_AI_EntityCategory = result.aiEntityCategory
            result.classification.model = result.model
            result.classification.resourcePrefix = result.resourcePrefix
            result.classification.chestArchetype = result.chestArchetype
            result.state.bLocked = result.bLocked
            result.state.bOpened = result.bOpened
            result.state.interactive = result.interactive
            result.state.lockFanciness = result.lockFanciness

            result.values = {}
            result.valueGroups = GROUP_FIELDS
            for group, fields in pairs(GROUP_FIELDS) do
                for _, key in ipairs(fields) do
                    addValue(result.values, group .. "." .. key, result[group] and result[group][key])
                end
            end
            return result
        end,
        logSummary = function(result)
            EntityInspector.Stash.LogSummary(result)
            Debug.Log("stash-name resourcePrefix=" .. valueText(result.resourcePrefix) ..
                " chestArchetype=" .. valueText(result.chestArchetype) ..
                " entityUuid=" .. valueText(result.entityUuid) ..
                " nameStem=" .. valueText(result.nameStem))
        end,
        logRaw = function(result)
            EntityInspector.Stash.LogRawDiagnostics(result)
        end,
    })
end

local function sortInspectors()
    table.sort(Registry.inspectors, function(a, b)
        return tonumber(a.priority or 0) > tonumber(b.priority or 0)
    end)
end

function Registry.Select(info)
    Registry.RegisterDefaults()
    sortInspectors()

    for _, inspector in ipairs(Registry.inspectors) do
        local ok, matched = pcall(inspector.matches, info)
        if ok and matched then return inspector end
    end

    return {
        name = "generic",
        extract = EntityInspector.Generic.Extract,
        logSummary = EntityInspector.Generic.LogSummary,
        logRaw = EntityInspector.Generic.LogFingerprint,
    }
end

function Registry.Inspect(info)
    local inspector = Registry.Select(info)
    local result = inspector.extract(info)
    result.inspectorName = result.inspectorName or inspector.name
    result.kind = result.kind or inspector.name
    return result, inspector
end

function Registry.LogSummary(result, inspector)
    if inspector and type(inspector.logSummary) == "function" then
        inspector.logSummary(result)
        return
    end
    EntityInspector.Generic.LogSummary(result)
end

function Registry.LogRaw(result, inspector)
    if inspector and type(inspector.logRaw) == "function" then
        inspector.logRaw(result)
        return
    end
    EntityInspector.Generic.LogFingerprint(result)
end

local function collectValues(result)
    local values = {}
    if result == nil then return values end

    addValue(values, "inspectorName", result.inspectorName)
    addValue(values, "kind", result.kind)
    addValue(values, "entityName", result.entityName)
    addValue(values, "entityClass", result.entityClass)
    addValue(values, "cryEntityId", result.cryEntityId)

    if type(result.values) == "table" then
        for key, value in pairs(result.values) do
            addValue(values, key, value)
        end
    end

    return values
end

local function compareKey(aValues, bValues, key)
    if tostring(aValues[key]) ~= tostring(bValues[key]) then
        Debug.Log("inspect-diff key=" .. tostring(key) ..
            " a=" .. valueText(aValues[key]) ..
            " b=" .. valueText(bValues[key]))
        return true
    end
    return false
end

local function compareGroups(a, b, aValues, bValues)
    local differences = 0
    local grouped = {}
    local groups = a.valueGroups or b.valueGroups
    if type(groups) ~= "table" then return nil end

    for _, group in ipairs(GROUP_ORDER) do
        local fields = groups[group]
        if type(fields) == "table" then
            local groupDiffs = 0
            Debug.Log("inspect-compare-group begin group=" .. group)
            for _, field in ipairs(fields) do
                local key = group .. "." .. field
                grouped[key] = true
                if compareKey(aValues, bValues, key) then
                    groupDiffs = groupDiffs + 1
                    differences = differences + 1
                end
            end
            Debug.Log("inspect-compare-group end group=" .. group ..
                " differences=" .. tostring(groupDiffs))
        end
    end

    return differences, grouped
end

function Registry.Compare(a, b)
    if a == nil or b == nil then
        Debug.Log("inspect-compare missing a=" .. tostring(a ~= nil) ..
            " b=" .. tostring(b ~= nil))
        return
    end

    Debug.Log("inspect-compare begin aInspector=" .. valueText(a.inspectorName) ..
        " bInspector=" .. valueText(b.inspectorName))

    local av = collectValues(a)
    local bv = collectValues(b)
    local differences, grouped = compareGroups(a, b, av, bv)
    if differences == nil then
        differences = 0
        grouped = {}
    end

    local keys = {}
    local present = {}
    for key in pairs(av) do
        if not grouped[key] then
            present[key] = true
            keys[#keys + 1] = key
        end
    end
    for key in pairs(bv) do
        if not present[key] and not grouped[key] then keys[#keys + 1] = key end
    end

    table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)

    for _, key in ipairs(keys) do
        if compareKey(av, bv, key) then
            differences = differences + 1
        end
    end

    Debug.Log("inspect-compare end differences=" .. tostring(differences))
end