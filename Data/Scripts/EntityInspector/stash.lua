EntityInspector = EntityInspector or {}
EntityInspector.Stash = EntityInspector.Stash or {}

local Stash = EntityInspector.Stash
local Debug = EntityInspector.Debug

local RAW_DUMP_DEPTH = 2
local RAW_DUMP_KEYS = 16
local RAW_DUMP_LINES = 120

local FIELD_SPECS = {
    { key = "generatedInventory", group = "classification", label = "sGeneratedInventory", names = { "sGeneratedInventory", "generatedInventory", "GeneratedInventory" } },
    { key = "chestContextLabel", group = "classification", label = "esChestContextLabel", names = { "esChestContextLabel", "chestContextLabel", "ChestContextLabel" } },
    { key = "aiEntityCategory", group = "classification", label = "sWH_AI_EntityCategory", names = { "sWH_AI_EntityCategory", "WH_AI_EntityCategory", "aiEntityCategory", "AIEntityCategory" } },
    { key = "lockFanciness", group = "state", label = "lockFanciness", names = { "lockFanciness", "LockFanciness", "eLockFanciness", "esLockFanciness", "sLockFanciness", "fanciness", "Fanciness" } },
    { key = "model", group = "classification", label = "model", names = { "model", "Model", "object_Model", "sModel", "fileModel", "fileModelPath" } },
    { key = "bLocked", group = "state", label = "bLocked", names = { "bLocked", "locked", "Locked", "isLocked", "IsLocked" } },
    { key = "bOpened", group = "state", label = "bOpened", names = { "bOpened", "opened", "Opened", "isOpened", "IsOpened", "open", "Open" } },
    { key = "interactive", group = "state", label = "interactive", names = { "interactive", "Interactive", "bInteractive", "isInteractive", "IsInteractive" } },
}

local ROOTS = {
    { label = "entity", path = {} },
    { label = "entity.Properties", path = { "Properties" } },
    { label = "entity.Properties.Database", path = { "Properties", "Database" } },
    { label = "entity.Properties.Lock", path = { "Properties", "Lock" } },
    { label = "entity.PropertiesInstance", path = { "PropertiesInstance" } },
    { label = "entity.stash", path = { "stash" } },
    { label = "entity.stash.Properties", path = { "stash", "Properties" } },
    { label = "entity.stash.PropertiesInstance", path = { "stash", "PropertiesInstance" } },
    { label = "entity.lockBase", path = { "lockBase" } },
    { label = "entity.lockBase.Properties", path = { "lockBase", "Properties" } },
    { label = "entity.lockBase.PropertiesInstance", path = { "lockBase", "PropertiesInstance" } },
    { label = "entity.inventory", path = { "inventory" } },
    { label = "entity.inventory.Properties", path = { "inventory", "Properties" } },
    { label = "entity.inventory.PropertiesInstance", path = { "inventory", "PropertiesInstance" } },
}

local RAW_TABLES = {
    "Properties",
    "PropertiesInstance",
    "stash",
    "lockBase",
    "inventory",
}

local function safeGet(root, key)
    if type(root) ~= "table" then return nil end

    local ok, value = pcall(function()
        return root[key]
    end)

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

local function safeCall(object, methodName)
    if type(object) ~= "table" then return nil end

    local method = safeGet(object, methodName)
    if type(method) ~= "function" then return nil end

    local ok, value = pcall(method, object)
    if ok then return value end
    return nil
end

local function valueText(value)
    if value == nil then return "nil" end
    if type(value) == "string" then return value end
    return tostring(value)
end

local function findNamedValue(entity, names)
    for _, root in ipairs(ROOTS) do
        local object = readPath(entity, root.path)
        if object ~= nil then
            for _, name in ipairs(names) do
                local value = safeGet(object, name)
                if value ~= nil then
                    return value, root.label .. "." .. name
                end

                value = safeCall(object, name)
                if value ~= nil then
                    return value, root.label .. ":" .. name .. "()"
                end
            end
        end
    end

    return nil, nil
end

local function addGroupValue(result, group, key, value)
    result[group] = result[group] or {}
    result[group][key] = value
end

local function entityInventoryWuid(entity)
    return safeGet(entity, "inventoryId"), "entity.inventoryId"
end

local function nativeInventoryBinding(entity)
    local inventory = safeGet(entity, "inventory")
    if type(inventory) ~= "table" then return nil, nil end
    return safeGet(inventory, "__this"), "entity.inventory.__this"
end

function Stash.Extract(info)
    info = info or {}
    local entity = info.entity
    local inventoryWuid, inventorySource = entityInventoryWuid(entity)
    local nativeBinding, nativeBindingSource = nativeInventoryBinding(entity)

    local result = {
        entity = entity,
        entityName = info.entityName,
        entityClass = info.entityClass,
        cryEntityId = info.cryEntityId,
        inventoryWuid = inventoryWuid,
        inventoryWuidSource = inventorySource,
        nativeInventoryBinding = nativeBinding,
        nativeInventoryBindingSource = nativeBindingSource,
        hitPosition = info.hitPosition,
        distance = info.distance,
        identity = {},
        classification = {},
        state = {},
        fields = {},
    }

    addGroupValue(result, "identity", "cryEntityId", result.cryEntityId)
    addGroupValue(result, "identity", "inventoryWuid", result.inventoryWuid)
    addGroupValue(result, "identity", "entityName", result.entityName)
    addGroupValue(result, "identity", "nativeInventoryBinding", result.nativeInventoryBinding)

    for _, spec in ipairs(FIELD_SPECS) do
        local value, source = findNamedValue(entity, spec.names)
        result[spec.key] = value
        addGroupValue(result, spec.group, spec.key, value)
        result.fields[spec.key] = {
            label = spec.label,
            group = spec.group,
            value = value,
            source = source,
        }
    end

    return result
end

function Stash.SummaryLine(stash)
    stash = stash or {}
    return "stash-summary" ..
        " name=" .. valueText(stash.entityName) ..
        " class=" .. valueText(stash.entityClass) ..
        " cryEntityId=" .. valueText(stash.cryEntityId) ..
        " inventoryWuid=" .. valueText(stash.inventoryWuid) ..
        " entityUuid=" .. valueText(stash.entityUuid) ..
        " nativeInventoryBinding=" .. valueText(stash.nativeInventoryBinding) ..
        " sGeneratedInventory=" .. valueText(stash.generatedInventory) ..
        " esChestContextLabel=" .. valueText(stash.chestContextLabel) ..
        " sWH_AI_EntityCategory=" .. valueText(stash.aiEntityCategory) ..
        " lockFanciness=" .. valueText(stash.lockFanciness) ..
        " model=" .. valueText(stash.model) ..
        " bLocked=" .. valueText(stash.bLocked) ..
        " bOpened=" .. valueText(stash.bOpened) ..
        " interactive=" .. valueText(stash.interactive)
end

function Stash.LogSummary(stash)
    Debug.Log(Stash.SummaryLine(stash))
    Debug.Log("stash-identity cryEntityId=" .. valueText(stash.cryEntityId) ..
        " inventoryWuid=" .. valueText(stash.inventoryWuid) ..
        " inventoryWuidSource=" .. valueText(stash.inventoryWuidSource) ..
        " entityUuid=" .. valueText(stash.entityUuid) ..
        " entityName=" .. valueText(stash.entityName) ..
        " nativeInventoryBinding=" .. valueText(stash.nativeInventoryBinding) ..
        " nativeInventoryBindingSource=" .. valueText(stash.nativeInventoryBindingSource) ..
        " note=nativeInventoryBinding-diagnostic-only")
    Debug.Log("stash-classification generatedInventory=" .. valueText(stash.generatedInventory) ..
        " context=" .. valueText(stash.chestContextLabel) ..
        " aiCategory=" .. valueText(stash.aiEntityCategory) ..
        " model=" .. valueText(stash.model) ..
        " prefix=" .. valueText(stash.resourcePrefix) ..
        " archetype=" .. valueText(stash.chestArchetype))
    Debug.Log("stash-state bLocked=" .. valueText(stash.bLocked) ..
        " bOpened=" .. valueText(stash.bOpened) ..
        " interactive=" .. valueText(stash.interactive) ..
        " lockFanciness=" .. valueText(stash.lockFanciness))

    for _, spec in ipairs(FIELD_SPECS) do
        local info = stash.fields and stash.fields[spec.key]
        if info and info.source ~= nil then
            Debug.Log("stash-field group=" .. spec.group ..
                " key=" .. spec.label ..
                " source=" .. info.source ..
                " value=" .. Debug.Value(info.value))
        end
    end
end

function Stash.LogRawDiagnostics(stash)
    local entity = stash and stash.entity
    if type(entity) ~= "table" then
        Debug.Log("stash-raw entity=nil")
        return
    end

    Debug.Log("stash-raw begin")
    for _, key in ipairs(RAW_TABLES) do
        local value = safeGet(entity, key)
        if value ~= nil then
            Debug.DumpBounded("stash-raw entity." .. key, value,
                RAW_DUMP_DEPTH, RAW_DUMP_KEYS, RAW_DUMP_LINES)
        else
            Debug.Log("stash-raw entity." .. key .. " = nil")
        end
    end
    Debug.Log("stash-raw end")
end

function Stash.Compare(a, b)
    if a == nil or b == nil then
        Debug.Log("stash-compare missing a=" .. tostring(a ~= nil) ..
            " b=" .. tostring(b ~= nil))
        return
    end

    EntityInspector.Registry.Compare(a, b)
end
local function isValidWuid(value)
    if value == nil then return false end
    if type(Framework) == "table" and type(Framework.IsValidWUID) == "function" then
        local ok, valid = pcall(Framework.IsValidWUID, value)
        return ok and valid == true
    end
    return true
end

local function xgenCall(name, ...)
    if type(XGenAIModule) ~= "table" then return nil, "XGenAIModule unavailable" end
    local fn = XGenAIModule[name]
    if type(fn) ~= "function" then return nil, "XGenAIModule." .. tostring(name) .. " unavailable" end
    local ok, value = pcall(fn, ...)
    if ok then return value, nil end
    return nil, value
end

local function firstLink(wuid, linkName)
    local links, err = xgenCall("FindLinks", wuid, linkName)
    if type(links) == "table" then return links[1], nil, links end
    return nil, err, links
end

local function allLinks(wuid, linkName)
    local links, err = xgenCall("FindLinks", wuid, linkName)
    if type(links) == "table" then return links, nil end
    return {}, err
end

local function npcInfo(npcWuid)
    if not isValidWuid(npcWuid) then
        return nil
    end

    local npcEntity = xgenCall("GetEntityByWUID", npcWuid)
    if type(npcEntity) ~= "table" then
        return { wuid = npcWuid, name = nil, socialClass = nil, factionID = nil }
    end

    local name = nil
    if type(npcEntity.this) == "table" then
        name = npcEntity.this.name
    end
    if name == nil and type(npcEntity.GetName) == "function" then
        local ok, value = pcall(npcEntity.GetName, npcEntity)
        if ok then name = value end
    end
    if name == nil then name = npcEntity.name end

    local socialClass = nil
    local factionID = nil
    local soul = npcEntity.soul
    if soul ~= nil then
        if type(soul.GetSocialClass) == "function" then
            local ok, value = pcall(soul.GetSocialClass, soul)
            if ok and type(value) == "table" then socialClass = value.Name end
        end
        if type(soul.GetFactionID) == "function" then
            local ok, value = pcall(soul.GetFactionID, soul)
            if ok then factionID = value end
        end
    end

    return {
        wuid = npcWuid,
        name = name,
        socialClass = socialClass,
        factionID = factionID,
    }
end

local function containsText(value, needle)
    return string.find(string.lower(tostring(value or "")), needle, 1, true) ~= nil
end

local function ownerEvidenceFlags(npcs)
    local flags = {
        socialClass = { bandit = false, ruffian = false, cuman = false },
        faction = { bandit = false, ruffian = false, cuman = false },
    }

    for _, npc in ipairs(npcs or {}) do
        local socialClass = npc and npc.socialClass
        local factionID = npc and npc.factionID

        if containsText(socialClass, "bandit") then flags.socialClass.bandit = true end
        if containsText(socialClass, "ruffian") then flags.socialClass.ruffian = true end
        if containsText(socialClass, "cuman") then flags.socialClass.cuman = true end

        if containsText(factionID, "bandit") then flags.faction.bandit = true end
        if containsText(factionID, "ruffian") then flags.faction.ruffian = true end
        if containsText(factionID, "cuman") then flags.faction.cuman = true end
    end

    return flags
end

function Stash.LogOwnerProbe(stash)
    stash = stash or {}
    local entity = stash.entity
    Debug.Log("stash-owner begin")
    Debug.Log("stash-owner classification sGeneratedInventory=" .. valueText(stash.generatedInventory) ..
        " esChestContextLabel=" .. valueText(stash.chestContextLabel))

    if type(entity) ~= "table" then
        Debug.Log("stash-owner blocked reason=selected-target-is-not-entity")
        Debug.Log("stash-owner end")
        return
    end

    local stashWuid, stashErr = xgenCall("GetMyWUID", entity)
    if not isValidWuid(stashWuid) then stashWuid = nil end

    local ownerWuid = nil
    local ownerErr = nil
    if stashWuid ~= nil then
        ownerWuid, ownerErr = xgenCall("GetOwner", stashWuid)
        if not isValidWuid(ownerWuid) then ownerWuid = nil end
    end

    local homeWuid = nil
    local homeErr = nil
    if stashWuid ~= nil and ownerWuid ~= nil then
        homeWuid, homeErr = firstLink(ownerWuid, "home")
        if not isValidWuid(homeWuid) then homeWuid = nil end
    end

    local mode = "none"
    local npcs = {}
    if homeWuid ~= nil then
        mode = "home"
        local inhabitants, inhabitantsErr = allLinks(homeWuid, "home_inhabitant")
        if inhabitantsErr ~= nil then
            Debug.Log("stash-owner homeInhabitants error=" .. valueText(inhabitantsErr))
        end
        for _, npcWuid in pairs(inhabitants) do
            local info = npcInfo(npcWuid)
            if info ~= nil then npcs[#npcs + 1] = info end
        end
    elseif ownerWuid ~= nil then
        mode = "direct-owner"
        local info = npcInfo(ownerWuid)
        if info ~= nil then npcs[#npcs + 1] = info end
    end

    local flags = ownerEvidenceFlags(npcs)
    Debug.Log("stash-owner stashWuid=" .. valueText(stashWuid) ..
        " ownerWuid=" .. valueText(ownerWuid) ..
        " homeWuid=" .. valueText(homeWuid) ..
        " ownerMode=" .. valueText(mode) ..
        " stashErr=" .. valueText(stashErr) ..
        " ownerErr=" .. valueText(ownerErr) ..
        " homeErr=" .. valueText(homeErr))
    Debug.Log("stash-owner ownerCount=" .. tostring(#npcs))
    Debug.Log("stash-owner socialClassFlags" ..
        " bandit=" .. tostring(flags.socialClass.bandit) ..
        " ruffian=" .. tostring(flags.socialClass.ruffian) ..
        " cuman=" .. tostring(flags.socialClass.cuman))
    Debug.Log("stash-owner factionFlags" ..
        " bandit=" .. tostring(flags.faction.bandit) ..
        " ruffian=" .. tostring(flags.faction.ruffian) ..
        " cuman=" .. tostring(flags.faction.cuman))

    for index, npc in ipairs(npcs) do
        Debug.Log("stash-owner npc[" .. tostring(index) .. "]" ..
            " name=" .. valueText(npc.name) ..
            " socialClass=" .. valueText(npc.socialClass) ..
            " factionID=" .. valueText(npc.factionID) ..
            " npcWuid=" .. valueText(npc.wuid))
    end

    Debug.Log("stash-owner end")
end



