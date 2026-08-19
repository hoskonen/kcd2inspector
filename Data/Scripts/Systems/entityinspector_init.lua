local ok, err = pcall(function()
    Script.ReloadScript("Scripts/EntityInspector/EntityInspector.lua")
end)

local inspector = rawget(_G, "EntityInspector")

if not ok then
    System.LogAlways("[EntityInspector] category=startup event=reload-failed error=" .. tostring(err))
elseif inspector and type(inspector.Bootstrap) == "function" then
    inspector.Bootstrap()
else
    System.LogAlways("[EntityInspector] category=startup event=bootstrap-missing")
end

if inspector and type(inspector.BindLifecycleEvents) == "function" then
    inspector.BindLifecycleEvents()
else
    System.LogAlways("[EntityInspector] category=startup event=lifecycle-binder-missing")
end
