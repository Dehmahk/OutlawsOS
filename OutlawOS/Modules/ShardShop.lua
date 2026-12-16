----------------------------------------------------------------------
-- OutlawOS - Shard shop window (2.04.00)
-- Everything you can take with Shards in one list, with a sort (cheapest, rarest, name), a filter (a Style slot or Frames) and an
-- "affordable only" switch. Click a line, then click it again (it says "Sure?") to take it. Opens with /outlawos marks shards and
-- from the Shard shop button on the Crates page.
----------------------------------------------------------------------
local SS = {}
GuildOS.ShardShop = SS

local RANK = { common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }
local RCOL = { common = "b0b0b8", uncommon = "4ccc66", rare = "5a99ff", epic = "b86bff", legendary = "ff9926" }
SS.sort, SS.filter, SS.afford = "cost", "All", false
local SORTS = { "cost", "rarity", "name" }
local SORT_LABEL = { cost = "Cheapest first", rarity = "Rarest first", name = "A to Z" }

local function M() return GuildOS.Marks end

-- { key, name, group, rarity, cost } for everything not owned that Shards can buy.
function SS:Items()
    local m = M()
    local a = m:Calc().fam[m:MyFam() or ""]
    local out = {}
    for _, sl in ipairs(m.OPT_SLOTS) do
        for _, o in ipairs(sl.list) do
            local id = sl.key .. ":" .. o[1]
            local cost = m:ShardCost("opt:" .. id)
            if cost and not (a and a.opts[id]) then
                out[#out + 1] = { key = "opt:" .. id, name = o[2], group = sl.label, rarity = m.KeyRarity(id), cost = cost }
            end
        end
    end
    for _, fr in ipairs(m.FRAMES) do
        local cost = m:ShardCost("frame:" .. fr[1])
        if cost and not (a and a.frames[fr[1]]) then
            out[#out + 1] = { key = "frame:" .. fr[1], name = fr[2] .. " frame", group = "Frames", rarity = "rare", cost = cost }
        end
    end
    return out
end

function SS:Groups()
    local m, g, seen = M(), { "All" }, {}
    for _, sl in ipairs(m.OPT_SLOTS) do if not seen[sl.label] then seen[sl.label] = true; g[#g + 1] = sl.label end end
    g[#g + 1] = "Frames"
    return g
end

-- The list as shown: filtered, then sorted.
function SS:List()
    local shards = M():Shards()
    local out = {}
    for _, it in ipairs(self:Items()) do
        if (self.filter == "All" or it.group == self.filter) and (not self.afford or it.cost <= shards) then out[#out + 1] = it end
    end
    local s = self.sort
    table.sort(out, function(x, y)
        if s == "rarity" then
            if RANK[x.rarity] ~= RANK[y.rarity] then return RANK[x.rarity] > RANK[y.rarity] end
            if x.cost ~= y.cost then return x.cost > y.cost end
        elseif s == "cost" then
            if x.cost ~= y.cost then return x.cost < y.cost end
        end
        return x.name < y.name
    end)
    return out, shards
end

function SS:Take(it)
    local ok, r = M():BuyWithShards(it.key)
    GuildOS:Print(ok and ("|cff73d973Shard shop:|r you took " .. tostring(r) .. ".") or ("|cffff6060Shard shop:|r " .. tostring(r)))
    if ok and M().onChange then pcall(M().onChange) end
    self:Layout()
end

local ROW_H = 24

function SS:Show()
    local f = self.frame
    if not f then
        f = CreateFrame("Frame", "OutlawOSShardShop", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        self.frame = f
        f:SetSize(620, 540); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
            f:SetBackdropColor(0.05, 0.04, 0.08, 0.96); f:SetBackdropBorderColor(0.85, 0.7, 0.3, 1)
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSShardShop") end
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 16, -14)
        f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.sub:SetPoint("TOPLEFT", 16, -38)
        local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", -2, -2)
        local function mk(label, w, anchorX, fn)
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(w, 22); b:SetPoint("TOPLEFT", anchorX, -60); b:SetText(label); b:SetScript("OnClick", fn)
            return b
        end
        f.bSort = mk("Sort", 150, 16, function()
            for i, k in ipairs(SORTS) do if k == SS.sort then SS.sort = SORTS[(i % #SORTS) + 1]; break end end
            SS:Layout()
        end)
        f.bFilter = mk("Filter", 190, 174, function()
            local g = SS:Groups()
            for i, k in ipairs(g) do if k == SS.filter then SS.filter = g[(i % #g) + 1]; break end end
            SS:Layout()
        end)
        f.bAfford = mk("Affordable only", 160, 372, function() SS.afford = not SS.afford; SS:Layout() end)
        local sf = CreateFrame("ScrollFrame", "OutlawOSShardShopScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -92); sf:SetPoint("BOTTOMRIGHT", -30, 12)
        local content = CreateFrame("Frame", nil, sf); content:SetSize(570, 10); sf:SetScrollChild(content)
        f.content, f.pool = content, {}
    end
    f:Show()
    self:Layout()
end

function SS:Layout()
    local f = self.frame
    if not f then return end
    local list, shards = self:List()
    f.title:SetText("Shard shop")
    f.sub:SetText("You have " .. shards .. " Shards. Click a line, then click it again to take it.")
    f.bSort:SetText("Sort: " .. SORT_LABEL[self.sort])
    f.bFilter:SetText("Show: " .. self.filter)
    f.bAfford:SetText(self.afford and "Affordable only: on" or "Affordable only: off")
    for i, it in ipairs(list) do
        local b = f.pool[i]
        if not b then
            b = CreateFrame("Button", nil, f.content)
            b:SetHeight(ROW_H)
            b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b.name:SetPoint("LEFT", 6, 0); b.name:SetWidth(240); b.name:SetJustifyH("LEFT")
            b.grp = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.grp:SetPoint("LEFT", 252, 0); b.grp:SetWidth(150); b.grp:SetJustifyH("LEFT")
            b.cost = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b.cost:SetPoint("RIGHT", -8, 0); b.cost:SetJustifyH("RIGHT")
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
            b:SetScript("OnClick", function(self2)
                local e = self2.entry
                if not e then return end
                if self2.armed == e.key and (GetTime and GetTime() or 0) - (self2.armedAt or 0) < 4 then
                    self2.armed = nil
                    SS:Take(e)
                else
                    self2.armed, self2.armedAt = e.key, GetTime and GetTime() or 0
                    self2.cost:SetText("|cffffd070Sure?|r")
                    if C_Timer and C_Timer.After then C_Timer.After(4, function() if self2.armed == e.key then self2.armed = nil; SS:Layout() end end) end
                end
            end)
            f.pool[i] = b
        end
        b.entry, b.armed = it, nil
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * ROW_H)
        b:SetPoint("TOPRIGHT", f.content, "TOPRIGHT", 0, -(i - 1) * ROW_H)
        b.name:SetText("|cff" .. (RCOL[it.rarity] or "ffffff") .. it.name .. "|r")
        b.grp:SetText(it.group)
        b.cost:SetText((it.cost <= shards and "|cff73d973" or "|cffff8060") .. it.cost .. " Shards|r")
        b:Show()
    end
    for i = #list + 1, #f.pool do f.pool[i]:Hide() end
    f.content:SetHeight(math.max(#list * ROW_H, 10))
end
