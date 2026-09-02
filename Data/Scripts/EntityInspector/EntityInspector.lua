EntityInspector = EntityInspector or {}
EntityInspector._lifecycleBindGeneration =
    tonumber(EntityInspector._lifecycleBindGeneration) or 0

Script.ReloadScript("Scripts/EntityInspector/debug.lua")
Script.ReloadScript("Scripts/EntityInspector/formatter.lua")
Script.ReloadScript("Scripts/EntityInspector/inspect.lua")
Script.ReloadScript("Scripts/EntityInspector/targeting.lua")
Script.ReloadScript("Scripts/EntityInspector/stash.lua")
Script.ReloadScript("Scripts/EntityInspector/generic.lua")
Script.ReloadScript("Scripts/EntityInspector/model.lua")
Script.ReloadScript("Scripts/EntityInspector/preview.lua")
Script.ReloadScript("Scripts/EntityInspector/registry.lua")
Script.ReloadScript("Scripts/EntityInspector/rttr.lua")
Script.ReloadScript("Scripts/EntityInspector/inventory.lua")
Script.ReloadScript("Scripts/EntityInspector/environment_probe.lua")
Script.ReloadScript("Scripts/EntityInspector/commands.lua")

local Debug = EntityInspector.Debug

function EntityInspector.OnGameplayStarted()
    Debug.Log("Initialized on ongameplaystarted")
    EntityInspector.Commands.Register()
    EntityInspector.EnvironmentProbe.Register()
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

            Debug.Log("listener bind failed: " .. tostring(result))
        end

        if tries < maxTries and Script and type(Script.SetTimer) == "function" then
            Script.SetTimer(delayMs, attempt)
            return false
        end

        Debug.Log("listener unavailable")
        return false
    end

    attempt()
    return EntityInspector._lifecycleBound == true
end

function EntityInspector.Bootstrap()
    EntityInspector._booted = true
    EntityInspector.Commands.Register()
    EntityInspector.EnvironmentProbe.Register()
end
