KCD2Inspector = KCD2Inspector or {}
KCD2Inspector._lifecycleBindGeneration =
    tonumber(KCD2Inspector._lifecycleBindGeneration) or 0

local MOD = "KCD2Inspector"

local function log(message)
    System.LogAlways("[" .. MOD .. "] " .. tostring(message))
end

function KCD2Inspector.OnGameplayStarted()
    log("Initialized on ongameplaystarted")
end

function KCD2Inspector.BindLifecycleEvents(maxTries, delayMs)
    if KCD2Inspector._lifecycleBound then
        return true
    end

    maxTries = tonumber(maxTries) or 50
    delayMs = tonumber(delayMs) or 100

    KCD2Inspector._lifecycleBindGeneration =
        KCD2Inspector._lifecycleBindGeneration + 1
    local bindGeneration = KCD2Inspector._lifecycleBindGeneration
    local tries = 0

    local function attempt()
        if KCD2Inspector._lifecycleBound or
                bindGeneration ~= KCD2Inspector._lifecycleBindGeneration then
            return
        end

        tries = tries + 1
        local available = UIAction and
            type(UIAction.RegisterEventSystemListener) == "function"

        if available then
            local ok, result = pcall(
                UIAction.RegisterEventSystemListener,
                KCD2Inspector,
                "System",
                "OnGameplayStarted",
                "OnGameplayStarted"
            )

            if ok then
                KCD2Inspector._lifecycleBound = true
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
    return KCD2Inspector._lifecycleBound == true
end

function KCD2Inspector.Bootstrap()
    KCD2Inspector._booted = true
end
