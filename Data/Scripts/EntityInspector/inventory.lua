EntityInspector = EntityInspector or {}
EntityInspector.InventoryInspect = EntityInspector.InventoryInspect or {}

local InventoryInspect = EntityInspector.InventoryInspect
local Debug = EntityInspector.Debug

local ITEM_LIMIT = 20
local ITEM_PROBE_LIMIT = 32

local function valueText(value)
    if value == nil then return "nil" end
    if type(value) == "string" then return value end
    return tostring(value)
end

local function safeRawGet(value, key)
    if type(value) ~= "table" then return nil end
    local ok, result = pcall(rawget, value, key)
    if ok then return result end
    return nil
end

local function safeGet(value, key)
    if type(value) ~= "table" then return nil end
    local ok, result = pcall(function()
        return value[key]
    end)
    if ok then return result end
    return nil
end

local function safeCall(object, methodName)
    if type(object) ~= "table" then return nil, "object-not-table" end
    local method = safeGet(object, methodName)
    if type(method) ~= "function" then return nil, "method-missing" end

    local ok, value, err = pcall(method, object)
    if ok then return value, err end
    return nil, value
end

local function firstFieldOrCall(object, names)
    if type(object) ~= "table" then return nil, nil, "object-not-table" end
    for _, name in ipairs(names) do
        local value = safeGet(object, name)
        if value ~= nil and type(value) ~= "function" then
            return value, "." .. name, nil
        end

        local callValue, callErr = safeCall(object, name)
        if callValue ~= nil then return callValue, ":" .. name .. "()", nil end
        if callErr ~= "method-missing" and callErr ~= "object-not-table" then
            return nil, ":" .. name .. "()", callErr
        end
    end
    return nil, nil, "missing"
end

local function safeRttrGetProperty(object, propertyName)
    if type(RTTR) ~= "table" or type(RTTR.GetProperty) ~= "function" then
        return nil, "RTTR.GetProperty unavailable"
    end
    if type(object) ~= "table" then return nil, "object-not-table" end

    local handle = safeRawGet(object, "__rttr_handle")
    local rttrName = safeRawGet(object, "__rttr_name")
    if handle == nil or rttrName == nil then return nil, "missing-rttr-handle-or-name" end

    local ok, value, err = pcall(RTTR.GetProperty, handle, rttrName, propertyName)
    if ok then return value, err end
    return nil, value
end

local function safeRttrCallMethod(object, methodName)
    if type(RTTR) ~= "table" or type(RTTR.CallMethod) ~= "function" then
        return nil, "RTTR.CallMethod unavailable"
    end
    if type(object) ~= "table" then return nil, "object-not-table" end

    local handle = safeRawGet(object, "__rttr_handle")
    local rttrName = safeRawGet(object, "__rttr_name")
    if handle == nil or rttrName == nil then return nil, "missing-rttr-handle-or-name" end

    local ok, value, err = pcall(RTTR.CallMethod, handle, rttrName, methodName)
    if ok then return value, err end
    return nil, value
end

local function firstRttrProperty(object, names)
    for _, name in ipairs(names) do
        local value, err = safeRttrGetProperty(object, name)
        if value ~= nil then return value, "RTTR.GetProperty(" .. name .. ")", nil end
        if err ~= nil then
            return nil, "RTTR.GetProperty(" .. name .. ")", err
        end
    end
    return nil, nil, "missing"
end

local function itemClassName(itemClass)
    if type(itemClass) ~= "table" then return nil, nil end
    local name, source = firstFieldOrCall(itemClass, { "Name", "name" })
    return name, source
end

local function itemClassId(itemClass)
    if type(itemClass) ~= "table" then return nil, nil end
    local id, source = firstFieldOrCall(itemClass, { "Id", "id", "Guid", "GUID" })
    return id, source
end

local function ownerValue(item)
    return firstFieldOrCall(item, {
        "Owner",
        "owner",
        "OwnerWuid",
        "ownerWuid",
        "OwnerWUID",
        "GetOwner",
        "GetOwnerWuid",
        "GetOwnerWUID",
    })
end

local function stolenFromValue(item)
    return firstFieldOrCall(item, {
        "StolenFrom",
        "stolenFrom",
        "StolenFromOwner",
        "stolenFromOwner",
        "StolenFromOwnerWuid",
        "StolenFromOwnerWUID",
        "OriginalOwner",
        "originalOwner",
        "OriginalOwnerWuid",
        "OriginalOwnerWUID",
        "GetStolenFrom",
        "GetStolenFromOwner",
        "GetOriginalOwner",
    })
end

local function itemWuidValue(item)
    return firstFieldOrCall(item, {
        "WUID",
        "Wuid",
        "wuid",
        "ItemWUID",
        "ItemWuid",
        "itemWuid",
        "ItemId",
        "itemId",
        "Id",
        "id",
        "GetWUID",
        "GetWuid",
        "GetItemWUID",
        "GetItemWuid",
        "GetItemId",
        "GetId",
    })
end

local function parentInventoryValue(item)
    return firstFieldOrCall(item, {
        "Inventory",
        "inventory",
        "ParentInventory",
        "parentInventory",
        "OwnerInventory",
        "ownerInventory",
        "Parent",
        "parent",
        "GetInventory",
        "GetParentInventory",
        "GetOwnerInventory",
        "GetParent",
    })
end

local function extractItem(item)
    local data = {}
    data.rttrHandle = safeRawGet(item, "__rttr_handle")
    data.rttrType = safeRawGet(item, "__rttr_name")

    data.itemWuid, data.itemWuidSource, data.itemWuidError = itemWuidValue(item)
    data.ownerWuid, data.ownerSource, data.ownerError = ownerValue(item)
    data.stolenFromOwnerWuid, data.stolenFromOwnerSource, data.stolenFromOwnerError = stolenFromValue(item)
    data.parentInventory, data.parentInventorySource, data.parentInventoryError = parentInventoryValue(item)

    data.amount = firstFieldOrCall(item, { "Amount", "amount" })
    data.itemType = firstFieldOrCall(item, { "Type", "type" })
    data.itemClass, data.itemClassSource, data.itemClassError = firstFieldOrCall(item, { "ItemClass", "itemClass", "Class", "class" })
    data.className, data.classNameSource = itemClassName(data.itemClass)
    data.classId, data.classIdSource = itemClassId(data.itemClass)
    data.itemName = firstFieldOrCall(item, { "Name", "name" })

    return data
end

local function logItem(index, item)
    local data = extractItem(item)

    Debug.Log("stash-inventory item[" .. tostring(index) .. "]" ..
        " rttrHandle=" .. valueText(data.rttrHandle) ..
        " id=" .. valueText(data.rttrHandle) ..
        " idDomain=item-rttr-handle" ..
        " itemRttrType=" .. valueText(data.rttrType) ..
        " itemWuid=" .. valueText(data.itemWuid) ..
        " itemWuidSource=" .. valueText(data.itemWuidSource) ..
        " itemWuidError=" .. valueText(data.itemWuidError) ..
        " classId=" .. valueText(data.classId) ..
        " classIdSource=" .. valueText(data.classIdSource) ..
        " className=" .. valueText(data.className or data.itemName) ..
        " classNameSource=" .. valueText(data.classNameSource or data.itemClassSource) ..
        " amount=" .. valueText(data.amount) ..
        " ownerWuid=" .. valueText(data.ownerWuid) ..
        " ownerSource=" .. valueText(data.ownerSource) ..
        " ownerError=" .. valueText(data.ownerError) ..
        " stolenFromOwnerWuid=" .. valueText(data.stolenFromOwnerWuid) ..
        " stolenFromOwnerSource=" .. valueText(data.stolenFromOwnerSource) ..
        " stolenFromOwnerError=" .. valueText(data.stolenFromOwnerError) ..
        " type=" .. valueText(data.itemType) ..
        " itemClassError=" .. valueText(data.itemClassError))
end

local function inventoryClass()
    return wh and wh.entitymodule and wh.entitymodule.Inventory
end

local function resolveInventory(inventoryWuid)
    if type(RTTR) ~= "table" then
        return nil, "RTTR table unavailable"
    end

    local Inventory = inventoryClass()
    if type(Inventory) ~= "table" then
        return nil, "wh.entitymodule.Inventory table unavailable"
    end
    if type(Inventory.of) ~= "function" then
        return nil, "wh.entitymodule.Inventory.of unavailable"
    end

    local ok, inventory, err = pcall(Inventory.of, inventoryWuid)
    if not ok then return nil, inventory end
    if inventory == nil then return nil, err end
    return inventory, nil
end

local function enumerateItems(stash)
    if stash == nil or stash.kind ~= "stash" then
        return nil, nil, "target-not-stash"
    end

    local inventoryWuid = stash.inventoryWuid
    if inventoryWuid == nil then
        return nil, nil, "missing-entity.inventoryId"
    end

    local inventory, err = resolveInventory(inventoryWuid)
    if inventory == nil then
        return nil, nil, "Inventory.of: " .. valueText(err)
    end

    local items, itemsErr = safeCall(inventory, "Items")
    if items == nil then
        return inventory, nil, "Inventory.Items: " .. valueText(itemsErr)
    end
    if type(items) ~= "table" then
        return inventory, nil, "Inventory.Items non-table-result: " .. Debug.Value(items)
    end

    return inventory, items, nil
end

function InventoryInspect.Log(stash)
    if stash == nil or stash.kind ~= "stash" then
        Debug.Log("stash-inventory unavailable reason=target-not-stash")
        return
    end

    local inventoryWuid = stash.inventoryWuid
    Debug.Log("stash-inventory begin inventoryWuid=" .. valueText(inventoryWuid) ..
        " inventoryWuidSource=" .. valueText(stash.inventoryWuidSource) ..
        " nativeInventoryBinding=" .. valueText(stash.nativeInventoryBinding) ..
        " nativeInventoryBindingNote=diagnostic-only")

    if inventoryWuid == nil then
        Debug.Log("stash-inventory blocked reason=missing-entity.inventoryId")
        Debug.Log("stash-inventory end")
        return
    end

    local inventory, items, err = enumerateItems(stash)
    if err ~= nil then
        Debug.Log("stash-inventory blocked stage=" .. valueText(err) ..
            " inventoryWuid=" .. valueText(inventoryWuid))
        Debug.Log("stash-inventory end")
        return
    end

    Debug.Log("stash-inventory wrapper rttrName=" .. valueText(safeRawGet(inventory, "__rttr_name")) ..
        " handle=" .. valueText(safeRawGet(inventory, "__rttr_handle")))
    Debug.Log("stash-inventory item-identity-note item.rttrHandle/id is an RTTR wrapper handle; itemWuid is logged only when an accessor returns a candidate WUID")

    local itemCount = #items
    local limit = itemCount
    if limit > ITEM_LIMIT then limit = ITEM_LIMIT end

    Debug.Log("stash-inventory inventoryWuid=" .. valueText(inventoryWuid) ..
        " itemCount=" .. tostring(itemCount) ..
        " shown=" .. tostring(limit) ..
        " itemLimit=" .. tostring(ITEM_LIMIT))

    for index = 1, limit do
        logItem(index, items[index])
    end

    if itemCount > ITEM_LIMIT then
        Debug.Log("stash-inventory truncated remaining=" .. tostring(itemCount - ITEM_LIMIT))
    end

    Debug.Log("stash-inventory end")
end

local ITEM_PROBE_FIELDS = {
    "WUID", "Wuid", "wuid", "ItemWUID", "ItemWuid", "itemWuid", "ItemId", "itemId", "Id", "id",
    "Owner", "owner", "OwnerWuid", "ownerWuid", "OwnerWUID",
    "StolenFrom", "stolenFrom", "StolenFromOwner", "stolenFromOwner", "StolenFromOwnerWuid", "StolenFromOwnerWUID",
    "OriginalOwner", "originalOwner", "OriginalOwnerWuid", "OriginalOwnerWUID",
    "Inventory", "inventory", "ParentInventory", "parentInventory", "OwnerInventory", "ownerInventory", "Parent", "parent",
    "ItemClass", "itemClass",
}

local ITEM_PROBE_METHODS = {
    "GetWUID", "GetWuid", "GetItemWUID", "GetItemWuid", "GetItemId", "GetId",
    "GetOwner", "GetOwnerWuid", "GetOwnerWUID",
    "GetStolenFrom", "GetStolenFromOwner", "GetOriginalOwner",
    "GetInventory", "GetParentInventory", "GetOwnerInventory", "GetParent",
    "ItemClass", "Amount", "Name", "Type",
}

local function probeField(item, name)
    local value = safeGet(item, name)
    if value ~= nil and type(value) ~= "function" then
        return value, "." .. name, nil
    end

    local rttrValue, rttrErr = safeRttrGetProperty(item, name)
    if rttrValue ~= nil then return rttrValue, "RTTR.GetProperty(" .. name .. ")", nil end
    return nil, "RTTR.GetProperty(" .. name .. ")", rttrErr or "nil"
end

local function probeMethod(item, name)
    local value, err = safeCall(item, name)
    if value ~= nil then return value, ":" .. name .. "()", nil end
    if err ~= "method-missing" and err ~= "object-not-table" then
        return nil, ":" .. name .. "()", err
    end

    local rttrValue, rttrErr = safeRttrCallMethod(item, name)
    if rttrValue ~= nil then return rttrValue, "RTTR.CallMethod(" .. name .. ")", nil end
    return nil, "RTTR.CallMethod(" .. name .. ")", rttrErr or err
end

local function logProbeList(item, label, names, probeFn)
    local count = 0
    Debug.Log("stash-inventory-item-probe " .. label .. " begin limit=" .. tostring(ITEM_PROBE_LIMIT))
    for _, name in ipairs(names) do
        count = count + 1
        if count > ITEM_PROBE_LIMIT then
            Debug.Log("stash-inventory-item-probe " .. label .. " truncated remaining=" .. tostring(#names - ITEM_PROBE_LIMIT))
            break
        end

        local value, source, err = probeFn(item, name)
        Debug.Log("stash-inventory-item-probe " .. label .. " name=" .. tostring(name) ..
            " source=" .. valueText(source) ..
            " value=" .. valueText(value) ..
            " error=" .. valueText(err))
    end
    Debug.Log("stash-inventory-item-probe " .. label .. " end")
end

function InventoryInspect.ProbeItem(stash, index)
    local itemIndex = tonumber(index) or 1
    if itemIndex < 1 then itemIndex = 1 end

    local inventoryWuid = stash and stash.inventoryWuid or nil
    Debug.Log("stash-inventory-item-probe begin inventoryWuid=" .. valueText(inventoryWuid) ..
        " requestedIndex=" .. tostring(index) ..
        " selectedIndex=" .. tostring(itemIndex))

    local inventory, items, err = enumerateItems(stash)
    if err ~= nil then
        Debug.Log("stash-inventory-item-probe blocked reason=" .. valueText(err))
        Debug.Log("stash-inventory-item-probe end")
        return
    end

    local itemCount = #items
    local item = items[itemIndex]
    Debug.Log("stash-inventory-item-probe inventoryRttrType=" .. valueText(safeRawGet(inventory, "__rttr_name")) ..
        " itemCount=" .. tostring(itemCount))

    if item == nil then
        Debug.Log("stash-inventory-item-probe blocked reason=item-index-out-of-range")
        Debug.Log("stash-inventory-item-probe end")
        return
    end

    local data = extractItem(item)
    Debug.Log("stash-inventory-item-probe selected" ..
        " index=" .. tostring(itemIndex) ..
        " rttrHandle=" .. valueText(data.rttrHandle) ..
        " rttrType=" .. valueText(data.rttrType) ..
        " itemWuid=" .. valueText(data.itemWuid) ..
        " itemWuidSource=" .. valueText(data.itemWuidSource) ..
        " classId=" .. valueText(data.classId) ..
        " className=" .. valueText(data.className or data.itemName) ..
        " amount=" .. valueText(data.amount) ..
        " ownerWuid=" .. valueText(data.ownerWuid) ..
        " stolenFromOwnerWuid=" .. valueText(data.stolenFromOwnerWuid))
    Debug.Log("stash-inventory-item-probe generated-api-note Item.lua generated methods found: Amount, Category, Condition, CurrentStackPrice, CurrentUnitPrice, ItemClass, MaxQuality, Name, NewStackPrice, NewUnitPrice, Quality, Subtype, Type; no generated WUID/Owner/Inventory accessors were found")

    logProbeList(item, "fields", ITEM_PROBE_FIELDS, probeField)
    logProbeList(item, "methods", ITEM_PROBE_METHODS, probeMethod)
    Debug.Log("stash-inventory-item-probe end")
end
