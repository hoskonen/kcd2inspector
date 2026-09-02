EntityInspector = EntityInspector or {}
EntityInspector.Commands = EntityInspector.Commands or {}

local Commands = EntityInspector.Commands
local Debug = EntityInspector.Debug

local COMMANDS = {
    { name = "ki_help", desc = "List Entity Inspector commands" },
    { name = "ki_status", desc = "Show Entity Inspector diagnostic status" },
    { name = "ki_inspect", desc = "Raycast forward and print selected inspector summary" },
    { name = "ki_model", desc = "Raycast forward and print model path candidates for selected entity" },
    { name = "ki_hit_model", desc = "Raycast forward and inspect model candidates on the raw hit object" },
    { name = "ki_model_near [radius] [term]", desc = "List nearby loaded entities with model candidates" },
    { name = "ki_model_misc [radius] [term]", desc = "List nearby prop-like entities with asset model paths, filtering utility actors/triggers" },
    { name = "ki_preview_model <model> [material]", desc = "Spawn a temporary BasicEntity preview for a model path" },
    { name = "ki_preview_clear", desc = "Remove temporary model preview entities spawned by Entity Inspector" },
    { name = "ki_raw [path]", desc = "Bounded inspection of selected entity or nested path" },
    { name = "ki_keys [path]", desc = "Bounded top-level fingerprint and callables for entity/path" },
    { name = "ki_get <path>", desc = "Read an entity path such as inventory or Properties.Database" },
    { name = "ki_find [path] <term>", desc = "Recursively search bounded entity/path fields" },
    { name = "ki_rttr <path>", desc = "Narrow LuaUtils RTTR type/member report for selected path" },
    { name = "ki_identity", desc = "Log CryEntityId, inventory WUID, entity name, and parsed UUID" },
    { name = "ki_inventory", desc = "Read-only bounded Stash inventory-content diagnostic" },
    { name = "ki_item [index]", desc = "Bounded read-only diagnostic for one enumerated Stash item" },
    { name = "ki_env_locations", desc = "Controlled RPG.GetLocations/GetLocationByName environment diagnostic" },
    { name = "ki_env_audio", desc = "Controlled ambience/audio/music environment diagnostic" },
    { name = "ki_env_location", desc = "Log only current resolved location key and player position" },
    { name = "ki_env_location_probe", desc = "Research whether RPG.GetLocations objects can test player position membership" },
    { name = "ki_env_near_audio", desc = "Compact 5m AudioArea scan around player" },
    { name = "ki_env_entities [radius]", desc = "Scan nearby loaded entities for environment/audio/location context" },
    { name = "ki_env_entities_raw <fragment>", desc = "Bounded raw dump for nearby entities matching class/name fragment" },
    { name = "ki_stash_owner", desc = "Read-only vanilla XGenAI stash owner/home/NPC diagnostic" },
    { name = "ki_stash", desc = "Compatibility alias for compact stash/selected inspector summary" },
    { name = "ki_stash_raw", desc = "Compatibility alias for bounded raw diagnostics" },
    { name = "ki_cmp_a", desc = "Capture current target as comparison A" },
    { name = "ki_cmp_b", desc = "Capture current target as comparison B and compare" },
    { name = "ki_cmp", desc = "Compare captured A and B normalized data" },
}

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

local function commandLine(value)
    local text = tostring(value or "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    text = string.gsub(text, '^"(.*)"$', "%1")
    return text
end

local function firstToken(line)
    local text = commandLine(line)
    local first, rest = string.match(text, "^(%S+)%s*(.-)%s*$")
    return first or "", rest or ""
end

local function loggedCommandLine(command, value)
    local normalized = commandLine(value)
    Debug.Log("command=" .. tostring(command) ..
        " rawArg=" .. string.format("%q", tostring(value)) ..
        " normalizedArg=" .. string.format("%q", normalized))
    return normalized
end

local function selectedInfo(label)
    Debug.Log(label .. " begin")

    local target, err = EntityInspector.Targeting.GetTarget()
    if target == nil then
        Debug.Log(label .. " failed reason=" .. tostring(err))
        return nil
    end

    local info = EntityInspector.Inspect.Target(target)
    EntityInspector.lastTarget = info
    Debug.Log(EntityInspector.Formatter.TargetLine(info))

    if info.entity == nil then
        Debug.Log(label .. " note=ray hit contains no resolved entity")
        Debug.Log(label .. " end")
        return nil
    end

    return info
end

local function inspectSelected(label, includeRaw)
    local info = selectedInfo(label)
    if info == nil then return nil end

    local result, inspector = EntityInspector.Registry.Inspect(info)
    EntityInspector.lastInspection = result
    EntityInspector.lastStash = result.kind == "stash" and result or EntityInspector.lastStash

    Debug.Log("inspector-selected name=" .. tostring(result.inspectorName) ..
        " kind=" .. tostring(result.kind))
    EntityInspector.Registry.LogSummary(result, inspector)

    if includeRaw then
        EntityInspector.Registry.LogRaw(result, inspector)
    end

    Debug.Log(label .. " end")
    return result
end

local function targetPath(entity, path)
    local value, resolved, err = EntityInspector.Generic.ResolvePath(entity, path)
    if err ~= nil then
        Debug.Log("path-target path=" .. tostring(path) ..
            " resolved=" .. tostring(resolved) ..
            " error=" .. tostring(err))
        return nil, resolved, err
    end
    return value, resolved, nil
end

function Commands.Help()
    Debug.Log("help begin")
    for _, command in ipairs(COMMANDS) do
        Debug.Log("help " .. command.name .. " - " .. command.desc)
    end
    Debug.Log("help end")
end

function Commands.Status()
    Debug.Log("status version=0.1 booted=" ..
        tostring(EntityInspector._booted == true) ..
        " lifecycleBound=" .. tostring(EntityInspector._lifecycleBound == true) ..
        " commandApi=" .. tostring(type(System) == "table" and type(System.AddCCommand) == "function") ..
        " luaUtils={" .. luaUtilsStatus() .. "}" ..
        " lastTarget=" .. tostring(EntityInspector.lastTarget ~= nil) ..
        " lastInspection=" .. tostring(EntityInspector.lastInspection ~= nil) ..
        " compareA=" .. tostring(EntityInspector.compareA ~= nil) ..
        " compareB=" .. tostring(EntityInspector.compareB ~= nil))
end

function Commands.Inspect()
    inspectSelected("inspect", false)
end

function Commands.Model()
    local info = selectedInfo("model")
    if info == nil then return end
    EntityInspector.ModelInspect.Log(info)
    Debug.Log("model command end")
end

function Commands.HitModel()
    local info = selectedInfo("hit-model")
    if info == nil then return end
    EntityInspector.ModelInspect.LogHit(info)
    Debug.Log("hit-model command end")
end

function Commands.ModelNear(line)
    local cleanLine = loggedCommandLine("ki_model_near", line)
    EntityInspector.ModelInspect.LogNearby(cleanLine)
end

function Commands.ModelMisc(line)
    local cleanLine = loggedCommandLine("ki_model_misc", line)
    EntityInspector.ModelInspect.LogMiscNearby(cleanLine)
end

function Commands.PreviewModel(line)
    local cleanLine = loggedCommandLine("ki_preview_model", line)
    EntityInspector.Preview.Spawn(cleanLine)
end

function Commands.PreviewClear()
    Debug.Log("command=ki_preview_clear rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.Preview.Clear()
end

function Commands.Raw(path)
    local cleanPath = loggedCommandLine("ki_raw", path)
    local info = selectedInfo("raw-inspect")
    if info == nil then return end
    EntityInspector.Generic.LogPath(info.entity, cleanPath, 2)
    Debug.Log("raw-inspect end")
end

function Commands.Keys(path)
    local cleanPath = loggedCommandLine("ki_keys", path)
    local info = selectedInfo("keys-inspect")
    if info == nil then return end

    local result = EntityInspector.Generic.Extract(info, cleanPath)
    EntityInspector.Generic.LogFingerprint(result)
    if result.pathError == nil then
        EntityInspector.Generic.LogCallableKeys(result.target, result.path)
    end
    Debug.Log("keys-inspect end")
end

function Commands.GetPath(path)
    local cleanPath = loggedCommandLine("ki_get", path)
    local info = selectedInfo("get")
    if info == nil then return end
    EntityInspector.Generic.LogPath(info.entity, cleanPath)
    Debug.Log("get end")
end

function Commands.Find(line)
    local cleanLine = loggedCommandLine("ki_find", line)
    local info = selectedInfo("find")
    if info == nil then return end

    local token, rest = firstToken(cleanLine)
    local path = nil
    local term = cleanLine
    if rest ~= "" then
        local value, resolved, err = EntityInspector.Generic.ResolvePath(info.entity, token)
        if err == nil and value ~= nil and type(value) == "table" then
            path = token
            term = rest
            Debug.Log("find path-selected=" .. tostring(resolved))
        end
    end

    EntityInspector.Generic.Find(info.entity, term, path)
    Debug.Log("find end")
end

function Commands.RTTR(path)
    local cleanPath = loggedCommandLine("ki_rttr", path)
    local info = selectedInfo("rttr")
    if info == nil then return end
    EntityInspector.RTTRInspect.LogPath(info.entity, cleanPath)
    Debug.Log("rttr end")
end

function Commands.Identity()
    local result = inspectSelected("identity", false)
    if result == nil then return end
    Debug.Log("identity cryEntityId=" .. tostring(result.cryEntityId) ..
        " inventoryWuid=" .. tostring(result.inventoryWuid) ..
        " entityUuid=" .. tostring(result.entityUuid) ..
        " entityName=" .. tostring(result.entityName) ..
        " nameStem=" .. tostring(result.nameStem) ..
        " resourcePrefix=" .. tostring(result.resourcePrefix) ..
        " chestArchetype=" .. tostring(result.chestArchetype))
end


function Commands.Inventory()
    local result = inspectSelected("inventory", false)
    if result == nil then return end
    EntityInspector.InventoryInspect.Log(result)
end

function Commands.Item(line)
    local cleanLine = loggedCommandLine("ki_item", line)
    local result = inspectSelected("item-probe", false)
    if result == nil then return end
    EntityInspector.InventoryInspect.ProbeItem(result, cleanLine)
end
function Commands.EnvironmentLocations()
    Debug.Log("command=ki_env_locations rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.EnvironmentProbe.LogLocations("command=ki_env_locations")
end

function Commands.EnvironmentAudio()
    Debug.Log("command=ki_env_audio rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.EnvironmentProbe.LogAudio()
end

function Commands.EnvironmentLocation()
    Debug.Log("command=ki_env_location rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.EnvironmentProbe.LogLocationKey("command=ki_env_location")
end

function Commands.EnvironmentLocationProbe()
    Debug.Log("command=ki_env_location_probe rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.EnvironmentProbe.LogLocationMembershipProbe("command=ki_env_location_probe")
end

function Commands.EnvironmentNearAudio()
    Debug.Log("command=ki_env_near_audio rawArg=\"\" normalizedArg=\"\"")
    EntityInspector.EnvironmentProbe.ScanNearbyAudioContext("nearby-audio")
end

function Commands.EnvironmentEntities(line)
    local cleanLine = loggedCommandLine("ki_env_entities", line)
    EntityInspector.EnvironmentProbe.LogNearbyEntities(cleanLine)
end

function Commands.EnvironmentEntitiesRaw(line)
    local cleanLine = loggedCommandLine("ki_env_entities_raw", line)
    EntityInspector.EnvironmentProbe.LogNearbyEntitiesRaw(cleanLine)
end
function Commands.StashOwner()
    local info = selectedInfo("stash-owner")
    if info == nil then return end
    local result = EntityInspector.Registry.Inspect(info)
    EntityInspector.lastInspection = result
    EntityInspector.lastStash = result.kind == "stash" and result or EntityInspector.lastStash
    EntityInspector.Stash.LogOwnerProbe(result)
    Debug.Log("stash-owner command end")
end

function Commands.Stash()
    inspectSelected("stash", false)
end

function Commands.StashRaw()
    inspectSelected("stash-raw-inspect", true)
end

function Commands.CompareA()
    local result = inspectSelected("compare-a", false)
    if result ~= nil then
        EntityInspector.compareA = result
        Debug.Log("inspect-compare marked=a inspector=" .. tostring(result.inspectorName))
    end
end

function Commands.CompareB()
    local result = inspectSelected("compare-b", false)
    if result ~= nil then
        EntityInspector.compareB = result
        Debug.Log("inspect-compare marked=b inspector=" .. tostring(result.inspectorName))
        EntityInspector.Registry.Compare(EntityInspector.compareA, result)
    end
end

function Commands.Compare()
    EntityInspector.Registry.Compare(EntityInspector.compareA, EntityInspector.compareB)
end

local function registerCommand(name, callback, description)
    System.AddCCommand(name, callback, description)
end

function Commands.Register()
    if EntityInspector._commandsRegistered then
        return true
    end

    if type(System) ~= "table" or type(System.AddCCommand) ~= "function" then
        Debug.Log("commands unavailable")
        return false
    end

    registerCommand("ki_help", "EntityInspector.Commands.Help()", "List Entity Inspector commands")
    registerCommand("ki_status", "EntityInspector.Commands.Status()", "Show Entity Inspector diagnostic status")
    registerCommand("ki_inspect", "EntityInspector.Commands.Inspect()", "Raycast forward and print selected inspector summary")
    registerCommand("ki_model", "EntityInspector.Commands.Model()", "Raycast forward and print model path candidates for selected entity")
    registerCommand("ki_hit_model", "EntityInspector.Commands.HitModel()", "Raycast forward and inspect model candidates on the raw hit object")
    registerCommand("ki_model_near", "EntityInspector.Commands.ModelNear([[%line]])", "List nearby loaded entities with model candidates")
    registerCommand("ki_model_misc", "EntityInspector.Commands.ModelMisc([[%line]])", "List nearby prop-like entities with asset model paths, filtering utility actors/triggers")
    registerCommand("ki_preview_model", "EntityInspector.Commands.PreviewModel([[%line]])", "Spawn a temporary BasicEntity preview for a model path")
    registerCommand("ki_preview_clear", "EntityInspector.Commands.PreviewClear()", "Remove temporary model preview entities spawned by Entity Inspector")
    registerCommand("ki_raw", "EntityInspector.Commands.Raw([[%line]])", "Bounded inspection of selected entity/path")
    registerCommand("ki_keys", "EntityInspector.Commands.Keys([[%line]])", "List fields/callables for selected entity/path")
    registerCommand("ki_get", "EntityInspector.Commands.GetPath([[%line]])", "Read an entity path, for example: ki_get Properties.foo")
    registerCommand("ki_find", "EntityInspector.Commands.Find([[%line]])", "Recursively search bounded entity/path fields")
    registerCommand("ki_rttr", "EntityInspector.Commands.RTTR([[%line]])", "Narrow LuaUtils RTTR type/member report for selected path")
    registerCommand("ki_identity", "EntityInspector.Commands.Identity()", "Log target identity fields for save/reload stability checks")
    registerCommand("ki_inventory", "EntityInspector.Commands.Inventory()", "Read-only bounded Stash inventory-content diagnostic")
    registerCommand("ki_item", "EntityInspector.Commands.Item([[%line]])", "Bounded read-only diagnostic for one enumerated Stash item")
    registerCommand("ki_env_locations", "EntityInspector.Commands.EnvironmentLocations()", "Controlled RPG.GetLocations/GetLocationByName environment diagnostic")
    registerCommand("ki_env_audio", "EntityInspector.Commands.EnvironmentAudio()", "Controlled ambience/audio/music environment diagnostic")
    registerCommand("ki_env_location", "EntityInspector.Commands.EnvironmentLocation()", "Log only current resolved location key and player position")
    registerCommand("ki_env_location_probe", "EntityInspector.Commands.EnvironmentLocationProbe()", "Research whether RPG.GetLocations objects can test player position membership")
    registerCommand("ki_env_near_audio", "EntityInspector.Commands.EnvironmentNearAudio()", "Compact 5m AudioArea scan around player")
    registerCommand("ki_env_entities", "EntityInspector.Commands.EnvironmentEntities([[%line]])", "Scan nearby loaded entities for environment/audio/location context")
    registerCommand("ki_env_entities_raw", "EntityInspector.Commands.EnvironmentEntitiesRaw([[%line]])", "Bounded raw dump for nearby entities matching class/name fragment")
    registerCommand("ki_stash_owner", "EntityInspector.Commands.StashOwner()", "Read-only vanilla XGenAI stash owner/home/NPC diagnostic")
    registerCommand("ki_stash", "EntityInspector.Commands.Stash()", "Compatibility alias for compact stash summary")
    registerCommand("ki_stash_raw", "EntityInspector.Commands.StashRaw()", "Compatibility alias for bounded stash raw diagnostics")
    registerCommand("ki_cmp_a", "EntityInspector.Commands.CompareA()", "Capture current target as comparison A")
    registerCommand("ki_cmp_b", "EntityInspector.Commands.CompareB()", "Capture current target as comparison B and compare")
    registerCommand("ki_cmp", "EntityInspector.Commands.Compare()", "Compare captured A and B normalized data")

    EntityInspector._commandsRegistered = true
    Debug.Log("commands registered names=ki_help,ki_status,ki_inspect,ki_model,ki_hit_model,ki_model_near,ki_model_misc,ki_preview_model,ki_preview_clear,ki_raw,ki_keys,ki_get,ki_find,ki_rttr,ki_identity,ki_inventory,ki_item,ki_env_locations,ki_env_audio,ki_env_location,ki_env_location_probe,ki_env_near_audio,ki_env_entities,ki_env_entities_raw,ki_stash_owner,ki_stash,ki_stash_raw,ki_cmp_a,ki_cmp_b,ki_cmp")
    return true
end
