EntityInspector = EntityInspector or {}
EntityInspector.Preview = EntityInspector.Preview or {}

local Preview = EntityInspector.Preview
local Debug = EntityInspector.Debug

local DEFAULT_DISTANCE = 3.0
local DEFAULT_DROP = 0.8
local MAX_PREVIEWS = 12
local PREVIEW_CLASS = "BasicEntity"
local PREVIEW_NAME_PREFIX = "EntityInspectorPreview_"

Preview.entities = Preview.entities or {}
Preview.counter = tonumber(Preview.counter) or 0

local function isVec3(value)
    return type(value) == "table" and
        type(value.x) == "number" and
        type(value.y) == "number" and
        type(value.z) == "number"
end

local function add(a, b, scale)
    scale = tonumber(scale) or 1
    return {
        x = (a.x or 0) + (b.x or 0) * scale,
        y = (a.y or 0) + (b.y or 0) * scale,
        z = (a.z or 0) + (b.z or 0) * scale,
    }
end

local function normalizePath(path, isModel)
    local text = tostring(path or "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    text = string.gsub(text, '^"(.*)"$', "%1")
    text = string.gsub(text, "\\", "/")
    text = string.gsub(text, "^Data/", "")

    if isModel and text ~= "" then
        local lower = string.lower(text)
        if string.find(lower, "^objects/") == nil then
            text = "objects/" .. text
        end
    end

    return text
end

local function splitArgs(line)
    local args = {}
    local text = tostring(line or "")
    for quoted in string.gmatch(text, '"([^"]+)"') do
        args[#args + 1] = quoted
        text = string.gsub(text, '"' .. quoted .. '"', " ", 1)
    end
    for token in string.gmatch(text, "%S+") do
        args[#args + 1] = token
    end
    return args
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

local function positionOf(entity)
    if type(entity) ~= "table" then return nil end
    for _, name in ipairs({ "GetWorldPos", "GetPos" }) do
        if type(entity[name]) == "function" then
            local ok, pos = pcall(entity[name], entity)
            if ok and isVec3(pos) then return pos end
        end
    end
    if isVec3(entity.position) then return entity.position end
    if isVec3(entity.pos) then return entity.pos end
    return nil
end

local function playerYaw(entity)
    if type(entity) ~= "table" or type(entity.GetAngles) ~= "function" then return 0 end
    local ok, angles = pcall(entity.GetAngles, entity)
    if ok and type(angles) == "table" then
        return tonumber(angles.z) or tonumber(angles.y) or 0
    end
    return 0
end

local function previewPosition()
    local origin, direction = EntityInspector.Targeting.GetViewRay()
    if isVec3(origin) and isVec3(direction) then
        local pos = add(origin, direction, DEFAULT_DISTANCE)
        pos.z = pos.z - DEFAULT_DROP
        return pos, "camera-ray"
    end

    local entity = playerEntity()
    local playerPos = positionOf(entity)
    if not isVec3(playerPos) then return nil, "player-position-unavailable" end
    local yaw = playerYaw(entity)
    return {
        x = playerPos.x + math.cos(yaw) * DEFAULT_DISTANCE,
        y = playerPos.y + math.sin(yaw) * DEFAULT_DISTANCE,
        z = playerPos.z + 0.2,
    }, "player-forward"
end

local function clearDeadHandles()
    local kept = {}
    for _, entity in ipairs(Preview.entities) do
        if type(entity) == "table" and entity.id ~= nil then
            kept[#kept + 1] = entity
        end
    end
    Preview.entities = kept
end

function Preview.Clear()
    local removed = 0
    local failed = 0
    if type(System) ~= "table" or type(System.RemoveEntity) ~= "function" then
        Debug.Log("preview-clear blocked reason=System.RemoveEntity-unavailable")
        return
    end

    for _, entity in ipairs(Preview.entities or {}) do
        local id = type(entity) == "table" and entity.id or entity
        if id ~= nil then
            local ok, err = pcall(System.RemoveEntity, id)
            if ok then
                removed = removed + 1
            else
                failed = failed + 1
                Debug.Log("preview-clear failed id=" .. tostring(id) ..
                    " error=" .. tostring(err))
            end
        end
    end
    Preview.entities = {}
    Debug.Log("preview-clear removed=" .. tostring(removed) ..
        " failed=" .. tostring(failed))
end

function Preview.Spawn(line)
    Debug.Log("preview begin")
    if type(System) ~= "table" or type(System.SpawnEntity) ~= "function" then
        Debug.Log("preview blocked reason=System.SpawnEntity-unavailable")
        Debug.Log("preview end")
        return
    end

    local args = splitArgs(line)
    local model = normalizePath(args[1], true)
    local material = normalizePath(args[2], false)
    if model == "" then
        Debug.Log("preview blocked reason=model-path-required")
        Debug.Log("preview usage=ki_preview_model objects/path/model.cgf [objects/path/material.mtl]")
        Debug.Log("preview end")
        return
    end

    if #(Preview.entities or {}) >= MAX_PREVIEWS then
        Preview.Clear()
    else
        clearDeadHandles()
    end

    local pos, posSource = previewPosition()
    if not isVec3(pos) then
        Debug.Log("preview blocked reason=" .. tostring(posSource))
        Debug.Log("preview end")
        return
    end

    Preview.counter = Preview.counter + 1
    local name = PREVIEW_NAME_PREFIX .. tostring(Preview.counter)
    local params = {
        class = PREVIEW_CLASS,
        name = name,
        position = pos,
        properties = {
            object_Model = model,
            bCanTriggerAreas = false,
            bMissionCritical = false,
            bSaved_by_game = false,
            bSerialize = 0,
            MultiplayerOptions = {
                bNetworked = false,
            },
            Physics = {
                bPhysicalize = false,
                bRigidBody = false,
                bPushableByPlayers = false,
                Density = -1,
                Mass = -1,
            },
        },
    }

    local ok, entityOrErr = pcall(System.SpawnEntity, params)
    if not ok then
        Debug.Log("preview spawn-error model=" .. tostring(model) ..
            " error=" .. tostring(entityOrErr))
        Debug.Log("preview end")
        return
    end

    local entity = entityOrErr
    if type(entity) ~= "table" then
        Debug.Log("preview spawn-failed model=" .. tostring(model) ..
            " result=" .. tostring(entity))
        Debug.Log("preview end")
        return
    end

    if type(entity.SetAngles) == "function" then
        local p = playerEntity()
        local okAngles, err = pcall(entity.SetAngles, entity, {
            x = 0,
            y = 0,
            z = playerYaw(p),
        })
        if not okAngles then
            Debug.Log("preview set-angles-error error=" .. tostring(err))
        end
    end

    if material ~= "" and type(entity.SetMaterial) == "function" then
        local okMaterial, err = pcall(entity.SetMaterial, entity, material)
        Debug.Log("preview material path=" .. tostring(material) ..
            " applied=" .. tostring(okMaterial == true) ..
            " error=" .. tostring(okMaterial and nil or err))
    elseif material ~= "" then
        Debug.Log("preview material path=" .. tostring(material) ..
            " applied=false error=SetMaterial-unavailable")
    end

    Preview.entities[#Preview.entities + 1] = entity
    Debug.Log("preview spawned id=" .. tostring(entity.id) ..
        " name=" .. tostring(name) ..
        " class=" .. PREVIEW_CLASS ..
        " model=" .. tostring(model) ..
        " position=" .. EntityInspector.Formatter.Vec3(pos) ..
        " positionSource=" .. tostring(posSource) ..
        " activePreviews=" .. tostring(#Preview.entities))
    Debug.Log("preview end")
end