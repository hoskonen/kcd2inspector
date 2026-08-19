EntityInspector = EntityInspector or {}
EntityInspector.Targeting = EntityInspector.Targeting or {}

local Targeting = EntityInspector.Targeting
local Debug = EntityInspector.Debug

local RAY_LENGTH = 10.0
local MAX_HITS = 10
local ENT_ALL = ent_all or 287

local function isVec3(value)
    return type(value) == "table" and
        type(value.x) == "number" and
        type(value.y) == "number" and
        type(value.z) == "number"
end

local function add(a, b, scale)
    scale = scale or 1
    return {
        x = (a.x or 0) + (b.x or 0) * scale,
        y = (a.y or 0) + (b.y or 0) * scale,
        z = (a.z or 0) + (b.z or 0) * scale,
    }
end

local function scale(v, amount)
    return {
        x = (v.x or 0) * amount,
        y = (v.y or 0) * amount,
        z = (v.z or 0) * amount,
    }
end

local function length(v)
    return math.sqrt((v.x or 0) * (v.x or 0) +
        (v.y or 0) * (v.y or 0) +
        (v.z or 0) * (v.z or 0))
end

local function normalize(v)
    local len = length(v)
    if len <= 0 then return nil end

    return {
        x = (v.x or 0) / len,
        y = (v.y or 0) / len,
        z = (v.z or 0) / len,
    }
end

local function anglesToForward(angles)
    if not isVec3(angles) then return nil end

    local pitch = tonumber(angles.x) or 0
    local yaw = tonumber(angles.z) or tonumber(angles.y) or 0

    local cp = math.cos(pitch)
    return normalize({
        x = cp * math.cos(yaw),
        y = cp * math.sin(yaw),
        z = -math.sin(pitch),
    })
end

local function call(label, fn)
    local ok, a, b, c = pcall(fn)
    if ok then
        return a, b, c
    end

    Debug.Log("provider-failed name=" .. label .. " error=" .. tostring(a))
    return nil
end

local cameraProviders = {
    {
        name = "System.GetViewCamera",
        get = function()
            if type(System) ~= "table" or
                    type(System.GetViewCamera) ~= "function" then
                return nil
            end

            local camera = System.GetViewCamera()
            if type(camera) ~= "table" then return nil end

            local origin = nil
            if type(camera.GetWorldPos) == "function" then
                origin = camera:GetWorldPos()
            elseif type(camera.GetPos) == "function" then
                origin = camera:GetPos()
            elseif type(camera.GetPosition) == "function" then
                origin = camera:GetPosition()
            end

            local direction = nil
            if type(camera.GetDirectionVector) == "function" then
                direction = camera:GetDirectionVector()
            elseif type(camera.GetViewdir) == "function" then
                direction = camera:GetViewdir()
            elseif type(camera.GetAngles) == "function" then
                direction = anglesToForward(camera:GetAngles())
            end

            if isVec3(origin) and isVec3(direction) then
                return origin, normalize(direction)
            end

            return nil
        end,
    },
    {
        name = "System.GetViewCameraPosDir",
        get = function()
            if type(System) ~= "table" then return nil end

            local origin = nil
            local direction = nil

            if type(System.GetViewCameraPos) == "function" then
                origin = System.GetViewCameraPos()
            end
            if type(System.GetViewCameraDir) == "function" then
                direction = System.GetViewCameraDir()
            elseif type(System.GetViewCameraDirection) == "function" then
                direction = System.GetViewCameraDirection()
            end

            if isVec3(origin) and isVec3(direction) then
                return origin, normalize(direction)
            end

            return nil
        end,
    },
    {
        name = "player.entity",
        get = function()
            if type(player) ~= "table" then return nil end

            local entity = player
            if type(player.entity) == "table" then
                entity = player.entity
            end

            local origin = nil
            if type(entity.GetWorldPos) == "function" then
                origin = entity:GetWorldPos()
            elseif type(entity.GetPos) == "function" then
                origin = entity:GetPos()
            end

            local direction = nil
            if type(entity.GetDirectionVector) == "function" then
                direction = entity:GetDirectionVector()
            elseif type(entity.GetAngles) == "function" then
                direction = anglesToForward(entity:GetAngles())
            end

            if isVec3(origin) and isVec3(direction) then
                origin = add(origin, { x = 0, y = 0, z = 1.65 })
                return origin, normalize(direction)
            end

            return nil
        end,
    },
}

function Targeting.GetViewRay()
    for _, provider in ipairs(cameraProviders) do
        local origin, direction = call(provider.name, provider.get)
        if isVec3(origin) and isVec3(direction) then
            Debug.Log("camera-provider name=" .. provider.name)
            return origin, normalize(direction), provider.name
        end
    end

    return nil, nil, nil
end

local function returnTypes(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        parts[#parts + 1] = tostring(i) .. ":" .. type(value)
    end
    return table.concat(parts, ",")
end

local function resultCount(result, returnedCount)
    if type(returnedCount) == "number" then
        return returnedCount
    end
    if type(result) ~= "table" then
        return 0
    end
    return #result
end

local function hitAt(result, index)
    if type(result) ~= "table" then return nil end
    if type(result[index]) == "table" then return result[index] end
    if index == 1 then return result end
    return nil
end

local function extractEntity(hit)
    if type(hit) ~= "table" then return nil end

    local candidates = {
        hit.entity,
        hit.ent,
        hit.Entity,
        hit.pEntity,
        hit.hitEntity,
        hit.target,
    }

    for _, candidate in ipairs(candidates) do
        if type(candidate) == "table" then
            return candidate
        end
    end

    return nil
end

local function entityId(entity)
    if type(entity) == "table" then
        return entity.id
    end
    return nil
end

local function playerId()
    if type(player) == "table" then
        return player.id
    end
    return nil
end

local function isPlayerHit(hit)
    local id = playerId()
    if id == nil then return false end

    local entity = extractEntity(hit)
    if entityId(entity) == id then
        return true
    end

    if type(hit) == "table" then
        return hit.entityId == id or hit.entity_id == id or hit.id == id
    end

    return false
end

local function extractPosition(hit)
    if type(hit) ~= "table" then return nil end

    local candidates = {
        hit.pos,
        hit.position,
        hit.pt,
        hit.point,
        hit.hitPosition,
    }

    for _, candidate in ipairs(candidates) do
        if isVec3(candidate) then
            return candidate
        end
    end

    return nil
end

local function extractDistance(hit, origin, hitPosition)
    if type(hit) == "table" then
        local dist = tonumber(hit.dist or hit.distance)
        if dist ~= nil then return dist end
    end

    if isVec3(origin) and isVec3(hitPosition) then
        return length({
            x = hitPosition.x - origin.x,
            y = hitPosition.y - origin.y,
            z = hitPosition.z - origin.z,
        })
    end

    return nil
end

local function extractSurface(hit)
    if type(hit) ~= "table" then return nil end
    return hit.surface or hit.surface_idx or hit.surfaceId or hit.surfaceType or
        hit.material or hit.materialId
end

local function entityText(hit)
    local entity = extractEntity(hit)
    if type(entity) == "table" then
        local name = entity.name
        if type(entity.GetName) == "function" then
            local ok, result = pcall(entity.GetName, entity)
            if ok and result ~= nil then name = result end
        end

        return tostring(name or entity) .. "#" .. tostring(entity.id)
    end

    if type(hit) == "table" then
        return tostring(hit.entity or hit.ent or hit.Entity or hit.pEntity or
            hit.hitEntity or hit.target or hit.entityId or hit.entity_id or hit.id)
    end

    return "nil"
end

local function logHits(providerName, result, returnedCount)
    local count = resultCount(result, returnedCount)
    Debug.Log("raycast-result provider=" .. providerName ..
        " hitCount=" .. tostring(count))

    if count == 0 and type(result) == "table" then
        Debug.Log("raycast-hit[1] dist=" .. tostring(extractDistance(result)) ..
            " surface=" .. tostring(extractSurface(result)) ..
            " entity=" .. entityText(result) ..
            " pos=" .. EntityInspector.Formatter.Vec3(extractPosition(result)))
        return
    end

    for i = 1, count do
        local hit = hitAt(result, i)
        if hit ~= nil then
            Debug.Log("raycast-hit[" .. tostring(i) .. "] dist=" ..
                tostring(extractDistance(hit)) ..
                " surface=" .. tostring(extractSurface(hit)) ..
                " entity=" .. entityText(hit) ..
                " pos=" .. EntityInspector.Formatter.Vec3(extractPosition(hit)))
        end
    end
end

local function selectedHitCount(result, returnedCount)
    return resultCount(result, returnedCount)
end

local function firstUsefulHit(result, returnedCount)
    local count = resultCount(result, returnedCount)

    if count == 0 and type(result) == "table" then
        if not isPlayerHit(result) then return result end
        return nil
    end

    for i = 1, count do
        local hit = hitAt(result, i)
        if type(hit) == "table" and not isPlayerHit(hit) then
            return hit
        end
    end

    return nil
end

local function packFullHitData(count, hitData)
    if type(hitData) == "table" and next(hitData) ~= nil then
        return hitData, count
    end
    return nil, count
end

local raycastProviders = {
    {
        name = "Physics.RayWorldIntersection(origin,scaledDir,maxHits,ent_all,player.id,nil,hitData)",
        cast = function(origin, scaledDir)
            local hitData = {}
            local count = Physics.RayWorldIntersection(
                origin,
                scaledDir,
                MAX_HITS,
                ENT_ALL,
                playerId(),
                nil,
                hitData
            )
            return packFullHitData(count, hitData)
        end,
    },
    {
        name = "Physics.RayWorldIntersection(origin,scaledDir,ent_all,0,player.id,nil,hitData)",
        cast = function(origin, scaledDir)
            local hitData = {}
            local count = Physics.RayWorldIntersection(
                origin,
                scaledDir,
                ENT_ALL,
                0,
                playerId(),
                nil,
                hitData
            )
            return packFullHitData(count, hitData)
        end,
    },
    {
        name = "Physics.RayWorldIntersection(origin,scaledDir,maxHits,ent_all)",
        cast = function(origin, scaledDir)
            return Physics.RayWorldIntersection(origin, scaledDir, MAX_HITS, ENT_ALL)
        end,
    },
    {
        name = "Physics.RayWorldIntersection(origin,scaledDir)",
        cast = function(origin, scaledDir)
            return Physics.RayWorldIntersection(origin, scaledDir)
        end,
    },
}

function Targeting.Raycast(origin, direction)
    if type(Physics) ~= "table" or
            type(Physics.RayWorldIntersection) ~= "function" then
        return nil, "Physics.RayWorldIntersection unavailable"
    end

    local scaledDir = scale(direction, RAY_LENGTH)
    Debug.Log("ray scaledDir=" .. EntityInspector.Formatter.Vec3(scaledDir) ..
        " length=" .. tostring(RAY_LENGTH) ..
        " maxHits=" .. tostring(MAX_HITS) ..
        " ent_all=" .. tostring(ENT_ALL) ..
        " skipPlayerId=" .. tostring(playerId()))

    for _, provider in ipairs(raycastProviders) do
        local ok, result, returnedCount, c, d = pcall(provider.cast, origin, scaledDir)
        if ok then
            Debug.Log("raycast-return name=" .. provider.name ..
                " types=" .. returnTypes(result, returnedCount, c, d))

            if type(result) == "table" then
                logHits(provider.name, result, returnedCount)

                local hit = firstUsefulHit(result, returnedCount)
                if hit ~= nil then
                    Debug.Log("raycast-selected provider=" .. provider.name ..
                        " hitCount=" .. tostring(selectedHitCount(result, returnedCount)))
                    return hit, nil, provider.name, result
                end

                Debug.Log("raycast-provider-no-useful-hit name=" .. provider.name)
            end
        else
            Debug.Log("raycast-failed name=" .. provider.name ..
                " error=" .. tostring(result))
        end
    end

    return nil, "no raycast provider returned a non-player table hit"
end

function Targeting.GetTarget()
    local origin, direction, cameraProvider = Targeting.GetViewRay()
    if not isVec3(origin) or not isVec3(direction) then
        return nil, "no camera/view ray provider succeeded"
    end

    Debug.Log("ray origin=" .. EntityInspector.Formatter.Vec3(origin) ..
        " direction=" .. EntityInspector.Formatter.Vec3(direction))

    local hit, err, raycastProvider, rawResult = Targeting.Raycast(origin, direction)
    if hit == nil then
        return nil, err
    end

    Debug.DumpTable("rawHit", hit, 32)

    local hitPosition = extractPosition(hit)
    return {
        entity = extractEntity(hit),
        hitPosition = hitPosition,
        distance = extractDistance(hit, origin, hitPosition),
        rawHit = hit,
        rawResult = rawResult,
        origin = origin,
        direction = direction,
        cameraProvider = cameraProvider,
        raycastProvider = raycastProvider,
    }
end