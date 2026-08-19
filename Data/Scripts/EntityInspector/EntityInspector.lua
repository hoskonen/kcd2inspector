EntityInspector = EntityInspector or {}
EntityInspector._lifecycleBindGeneration =
    tonumber(EntityInspector._lifecycleBindGeneration) or 0

local MOD = "EntityInspector"

local function log(message)
    System.LogAlways("[" .. MOD .. "] " .. tostring(message))
end

function EntityInspector.OnGameplayStarted()
    log("Initialized on ongameplaystarted")
end

function EntityInspector.BindLifecycleEvents(maxTries, delayMs)
    if EntityInspector._lifecycleBound then
        return true
    end

    maxTries = tonumber(maxTries) or 50
    delayMs = tonumber(delayMs) or 100

    EntityInspector._lifecycleBindGeneration =
        EntityInspector._lifecycleBindGeneration + 1
    local bindGeneration = EntityInspector._lifecycleBindGeneration
    local tries = 0

    local function attempt()
        if EntityInspector._lifecycleBound or
                bindGeneration ~= EntityInspector._lifecycleBindGeneration then
            return
        end

        tries = tries + 1
        local available = UIAction and
            type(UIAction.RegisterEventSystemListener) == "function"

        if available then
            local ok, result = pcall(
                UIAction.RegisterEventSystemListener,
                EntityInspector,
                "System",
                "OnGameplayStarted",
                "OnGameplayStarted"
            )

            if ok then
                EntityInspector._lifecycleBound = true
                return true
            end

            log("listener bind failed: " .. tostring(result))
        end

        if tries < maxTries and Script and type(Script.SetTimer) == "function" then
            Script.SetTimer(delayMs, attempt)
            return false
        end

        log("listener unavailable")
        return false
    end

    attempt()
    return EntityInspector._lifecycleBound == true
end

function EntityInspector.Bootstrap()
    EntityInspector._booted = true
end
