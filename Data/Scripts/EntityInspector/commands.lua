EntityInspector = EntityInspector or {}
EntityInspector.Commands = EntityInspector.Commands or {}

local Commands = EntityInspector.Commands
local Debug = EntityInspector.Debug

local STASH_DUMP_DEPTH = 2
local STASH_DUMP_KEYS = 16
local STASH_DUMP_LINES = 120

local function hasTable(name)
    return type(rawget(_G, name)) == "table"
end

local function luaUtilsStatus()
    return string.format(
        "RTTR=%s SKALD=%s wh=%s Skald=%s ItemManager=%s EquipmentManager=%s",
        tostring(hasTable("RTTR")),
        tostring(hasTable("SKALD")),
        tostring(hasTable("wh")),
        tostring(hasTable("Skald")),
        tostring(hasTable("ItemManager")),
        tostring(hasTable("EquipmentManager"))
    )
end

local function readPath(root, path)
    local value = root
    for _, key in ipairs(path) do
        if type(value) ~= "table" then
            return nil
        end

        local ok, nextValue = pcall(function()
            return value[key]
        end)
        if not ok then
            return nil
        end

        value = nextValue
        if value == nil then return nil end
    end

    return value
end

local function firstValue(entity, key)
    local roots = {
        { "entity", entity },
        { "entity.Properties", readPath(entity, { "Properties" }) },
        { "entity.PropertiesInstance", readPath(entity, { "PropertiesInstance" }) },
        { "entity.stash", readPath(entity, { "stash" }) },
        { "entity.lockBase", readPath(entity, { "lockBase" }) },
        { "entity.inventory", readPath(entity, { "inventory" }) },
    }

    for _, root in ipairs(roots) do
        local value = readPath(root[2], { key })
        if value ~= nil then
            return value, root[1] .. "." .. key
        end
    end

    return nil, nil
end

local function logExplicitValue(entity, key)
    local value, path = firstValue(entity, key)
    if value ~= nil then
        Debug.Log("stash-value key=" .. key ..
            " path=" .. tostring(path) ..
            " value=" .. Debug.Value(value))
    else
        Debug.Log("stash-value key=" .. key .. " value=nil")
    end

    return value
end

local function dumpNamedTable(entity, key)
    local value = readPath(entity, { key })
    if value ~= nil then
        Debug.DumpBounded("stash-dump entity." .. key, value,
            STASH_DUMP_DEPTH, STASH_DUMP_KEYS, STASH_DUMP_LINES)
    else
        Debug.Log("stash-dump entity." .. key .. " = nil")
    end
end

local function logStashDiagnostics(info)
    local entity = info and info.entity
    if type(entity) ~= "table" then return end

    Debug.Log("stash-diagnostics begin")
    Debug.Log("id-domains cryEntityId=" .. tostring(info.cryEntityId) ..
        " inventoryId=" .. tostring(firstValue(entity, "inventoryId")) ..
        " inventoryIdDomain=inventory-or-WUID-not-CryEntityId")

    logExplicitValue(entity, "class")
    logExplicitValue(entity, "bLocked")
    logExplicitValue(entity, "bOpened")
    logExplicitValue(entity, "interactive")
    logExplicitValue(entity, "inventoryId")
    logExplicitValue(entity, "beingUsedByPlayer")
    logExplicitValue(entity, "beingUsedByNPC")

    dumpNamedTable(entity, "Properties")
    dumpNamedTable(entity, "PropertiesInstance")
    dumpNamedTable(entity, "stash")
    dumpNamedTable(entity, "lockBase")
    dumpNamedTable(entity, "inventory")

    Debug.Log("stash-diagnostics end")
end

function Commands.Status()
    Debug.Log("status version=0.1 booted=" ..
        tostring(EntityInspector._booted == true) ..
        " lifecycleBound=" .. tostring(EntityInspector._lifecycleBound == true) ..
        " commandApi=" .. tostring(type(System) == "table" and type(System.AddCCommand) == "function") ..
        " luaUtils={" .. luaUtilsStatus() .. "}" ..
        " lastTarget=" .. tostring(EntityInspector.lastTarget ~= nil))
end

function Commands.Inspect()
    Debug.Log("inspect begin")

    local target, err = EntityInspector.Targeting.GetTarget()
    if target == nil then
        Debug.Log("inspect failed reason=" .. tostring(err))
        return
    end

    local info = EntityInspector.Inspect.Target(target)
    EntityInspector.lastTarget = info

    Debug.Log(EntityInspector.Formatter.TargetLine(info))

    if info.entity == nil then
        Debug.Log("inspect note=ray hit contains no resolved entity")
    else
        Debug.DumpTable("entity", info.entity, 32)
        logStashDiagnostics(info)
    end

    Debug.Log("inspect end")
end

function Commands.Register()
    if EntityInspector._commandsRegistered then
        return true
    end

    if type(System) ~= "table" or type(System.AddCCommand) ~= "function" then
        Debug.Log("commands unavailable")
        return false
    end

    System.AddCCommand(
        "ki_status",
        "EntityInspector.Commands.Status()",
        "Show Entity Inspector diagnostic status"
    )
    System.AddCCommand(
        "ki_inspect",
        "EntityInspector.Commands.Inspect()",
        "Raycast forward and dump target diagnostics"
    )

    EntityInspector._commandsRegistered = true
    Debug.Log("commands registered names=ki_status,ki_inspect")
    return true
end