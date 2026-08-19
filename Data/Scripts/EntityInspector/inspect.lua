EntityInspector = EntityInspector or {}
EntityInspector.Inspect = EntityInspector.Inspect or {}

local Inspect = EntityInspector.Inspect

local function call(entity, name)
    if type(entity) ~= "table" or type(entity[name]) ~= "function" then
        return nil
    end

    local ok, value = pcall(function()
        return entity[name](entity)
    end)

    if ok then
        return value
    end

    return nil
end

function Inspect.Entity(entity)
    if type(entity) ~= "table" then
        return {
            entity = entity,
        }
    end

    return {
        entity = entity,
        cryEntityId = entity.id,
        entityName = call(entity, "GetName") or entity.name,
        entityClass = entity.class or entity.className or entity.__class,
        entityPosition = call(entity, "GetWorldPos") or call(entity, "GetPos"),
    }
end

function Inspect.Target(target)
    target = target or {}

    local info = Inspect.Entity(target.entity)
    info.hitPosition = target.hitPosition
    info.distance = target.distance
    info.rawHit = target.rawHit
    info.origin = target.origin
    info.direction = target.direction
    info.cameraProvider = target.cameraProvider
    info.raycastProvider = target.raycastProvider

    return info
end