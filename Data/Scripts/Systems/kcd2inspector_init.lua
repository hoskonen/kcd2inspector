local ok, err = pcall(function()
    Script.ReloadScript("Scripts/KCD2Inspector/KCD2Inspector.lua")
end)

local inspector = rawget(_G, "KCD2Inspector")

if not ok then
    System.LogAlways("[KCD2Inspector] category=startup event=reload-failed error=" .. tostring(err))
elseif inspector and type(inspector.Bootstrap) == "function" then
    inspector.Bootstrap()
else
    System.LogAlways("[KCD2Inspector] category=startup event=bootstrap-missing")
end

if inspector and type(inspector.BindLifecycleEvents) == "function" then
    inspector.BindLifecycleEvents()
else
    System.LogAlways("[KCD2Inspector] category=startup event=lifecycle-binder-missing")
end
