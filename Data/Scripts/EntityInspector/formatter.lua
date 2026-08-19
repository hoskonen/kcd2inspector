EntityInspector = EntityInspector or {}
EntityInspector.Formatter = EntityInspector.Formatter or {}

local Formatter = EntityInspector.Formatter

local function valueOrNil(value)
    if value == nil then return "nil" end
    return tostring(value)
end

function Formatter.Vec3(value)
    if type(value) ~= "table" then
        return valueOrNil(value)
    end

    return string.format(
        "%.3f,%.3f,%.3f",
        tonumber(value.x) or 0,
        tonumber(value.y) or 0,
        tonumber(value.z) or 0
    )
end

function Formatter.TargetLine(info)
    info = info or {}
    return string.format(
        "target name=%s class=%s cryEntityId=%s distance=%s hit=%s",
        valueOrNil(info.entityName),
        valueOrNil(info.entityClass),
        valueOrNil(info.cryEntityId),
        valueOrNil(info.distance),
        Formatter.Vec3(info.hitPosition)
    )
end