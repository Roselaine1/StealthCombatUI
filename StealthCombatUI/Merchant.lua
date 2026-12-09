-- StealthCombatUI — Merchant
-- At a vendor: sell gray items and repair your gear, then tell you what it came to.

local _, ns = ...
ns.Define("Merchant", function() -- runs only while this module is on (see Core.lua, MODULES)

local selling -- ticker while junk is being sold one item at a time

local function JunkInBags()
    local list, value = {}, 0
    if not (C_Container and C_Container.GetContainerNumSlots) then return list, value end
    local poor = (Enum and Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local link = info and C_Container.GetContainerItemLink(bag, slot)
            local protected = link and ns.IsProtectedItem and ns.IsProtectedItem(link, bag, slot)
            if info and info.quality == poor and not info.hasNoValue and not info.isLocked and not protected then
                local sell = select(11, C_Item.GetItemInfo(info.itemID)) or 0
                value = value + sell * (info.stackCount or 1)
                table.insert(list, { bag, slot })
            end
        end
    end
    return list, value
end

local function SellJunk()
    local list, value = JunkInBags()
    if #list == 0 then return end
    -- One item every 0.2s: the server drops sales that arrive faster.
    local i = 0
    selling = C_Timer.NewTicker(0.2, function(ticker)
        i = i + 1
        local entry = list[i]
        if not entry or not (MerchantFrame and MerchantFrame:IsShown()) then
            ticker:Cancel(); selling = nil
            if i > 1 then ns.Print(("Sold %d junk item%s for %s."):format(i - 1, i > 2 and "s" or "", ns.Money(value))) end
            return
        end
        C_Container.UseContainerItem(entry[1], entry[2])
    end)
end

local function Repair()
    if not (CanMerchantRepair and CanMerchantRepair()) then return end
    local cost, canRepair = GetRepairAllCost()
    if not canRepair or not cost or cost <= 0 then return end
    local useGuild = ns.db.merchant.guildRepair and CanGuildBankRepair and CanGuildBankRepair()
        and (GetGuildBankWithdrawMoney() == -1 or GetGuildBankWithdrawMoney() >= cost)
    if not useGuild and GetMoney() < cost then
        ns.Print("Not enough gold to repair (" .. ns.Money(cost) .. ").") return
    end
    RepairAllItems(useGuild and true or false)
    ns.Print("Repaired for " .. ns.Money(cost) .. (useGuild and " (guild bank)." or "."))
end

ns.On("MERCHANT_SHOW", function()
    local m = ns.db.merchant
    if m.repair then pcall(Repair) end
    if m.sellJunk then pcall(SellJunk) end
end)

ns.On("MERCHANT_CLOSED", function()
    if selling then selling:Cancel(); selling = nil end
end)

ns.Command("vendor", function(rest)
    local sub, m = string.lower(rest or ""), ns.db.merchant
    if sub == "junk" then
        m.sellJunk = not m.sellJunk
        ns.Print("Sell gray items at vendors: " .. ns.OnOff(m.sellJunk) .. ".")
    elseif sub == "repair" then
        m.repair = not m.repair
        ns.Print("Repair at vendors: " .. ns.OnOff(m.repair) .. ".")
    elseif sub == "guild" then
        m.guildRepair = not m.guildRepair
        ns.Print("Use guild bank for repairs when allowed: " .. ns.OnOff(m.guildRepair) .. ".")
    else
        ns.Print("Usage: /stealthui vendor junk||repair||guild")
    end
end, "junk||repair||guild — vendor conveniences", 65)
end)
