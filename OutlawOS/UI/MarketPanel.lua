----------------------------------------------------------------------
-- Guild OS - The Marketplace tab (ported from GuildOS_Unbroken 2.3.3 by Christian, used with his
-- agreement). Two halves: "Offering" (items and services members put up) and "Looking for"
-- (what members ask the guild for). The form on top is one line with suggestions under the item
-- field, then the filters and the search, then the switches; each entry is a two-line row. The data
-- and the sharing are in Modules/Market.lua, the item names in Modules/MarketItems.lua.
-- Popups for new posts and for answers to my posts are at the bottom of this file.
----------------------------------------------------------------------
local Market = GuildOS.Market
local L = GuildOS.L
local UI = GuildOS.UI
local C = GuildOS.Colors

local TAB_H, TAB_MIN_W, TAB_PAD = 28, 90, 22
local ROW_H = 34
local BTN_W, BTN_H, FIELD_H = 72, 20, 22
local ACT_MAX = 4
local REPAINT_EVERY = 15
local SUGGEST_ROWS, SUGGEST_H = 6, 19
local GOLD = { 0.85, 0.66, 0.31 }
local PRICE_W, NEAR_CAP, STALE_ALPHA = 96, 5, 0.6 -- price column; amber this close to the cap; dimmed stale posts
local startPriceEdit -- set by the panel: "Change price" on my own post opens the form on its price

local function Me() return UnitName("player") end

-- The item a shift-clicked link stands for: an item link as it is, a recipe link (the Tailoring window
-- sends enchant:ID or spell:ID) as the item that recipe makes. Nil for a link with no item behind it.
function Market.ItemFromLink(link)
    if type(link) ~= "string" then return nil end
    local id = tonumber(link:match("item:(%d+)"))
    if id then return id end
    local spell = tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
    if not spell then return nil end
    -- the open tradeskill window
    if GetNumTradeSkills and GetTradeSkillRecipeLink and GetTradeSkillItemLink then
        for i = 1, GetNumTradeSkills() do
            local rl = GetTradeSkillRecipeLink(i)
            if rl and tonumber(rl:match("enchant:(%d+)") or rl:match("spell:(%d+)")) == spell then
                local il = GetTradeSkillItemLink(i)
                local iid = il and tonumber(il:match("item:(%d+)"))
                if iid then return iid, spell, i end
            end
        end
    end
    -- the catalog knows what each recipe makes
    local cat = GuildOS.ProfCatalog
    local r = cat and cat.recipes and cat.recipes[spell]
    local out = r and cat.F and r[cat.F.out]
    if out and out > 0 then return out, spell end
    -- recipes the addon scanned from the guild
    for _, profs in pairs((GuildOS.db and GuildOS.db.recipes) or {}) do
        for _, recipes in pairs(profs) do
            for _, rec in ipairs(recipes) do
                if rec.spellId == spell and rec.itemId then return rec.itemId, spell end
            end
        end
    end
    return nil
end

local function TakeLink(link, panel, input, setItem)
    if not panel:IsVisible() or not IsShiftKeyDown() then return end
    local chat = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if chat and not input:HasFocus() then return end
    local id, recipeID, index = Market.ItemFromLink(link)
    if not id then return end
    local recipe
    if recipeID then
        local reagents, yield = GuildOS.CraftOrders:RecipeMaterials(recipeID, index)
        recipe = { rg = reagents, y = yield }
    end
    setItem(id, not recipe and link or nil, recipe)
end

-- One hook for the session, on both ways a shift-click reaches the chat line: the bags and most windows
-- call HandleModifiedItemClick, the Tailoring and other profession windows call ChatEdit_InsertLink.
local lastLink, lastAt
function Market.HookLinks()
    if Market.clickHooked then return end
    Market.clickHooked = true
    local function take(link)
        if not Market.takeLink or type(link) ~= "string" then return end
        local now = GetTime and GetTime() or 0
        if link == lastLink and lastAt and now - lastAt < 0.2 then return end   -- both hooks saw the same click
        lastLink, lastAt = link, now
        Market.takeLink(link)
    end
    if HandleModifiedItemClick then hooksecurefunc("HandleModifiedItemClick", take) end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", take) end
end

-- the filter buttons; "For me" only reads for requests; "Muted" lists the members I muted and the
-- items whose popups I turned off
local FILTERS = {
    { key = "all", label = "All" },
    { key = "forme", label = "For me", requests = true },
    { key = "items", label = "Items" },
    { key = "services", label = "Services" },
    { key = "mine", label = "Mine" },
    { key = "muted", label = "Muted" },
}

-- the sort cycle: newest first, cheapest first (no price last), members online first
local SORTS = { "new", "price", "online", "near" }
local SORT_LABEL = { new = "Sort: newest", price = "Sort: price", online = "Sort: online", near = "Sort: near me" }

local function isFilter(key)
    for _, f in ipairs(FILTERS) do if f.key == key then return true end end
    return false
end
local function isSort(key)
    for _, v in ipairs(SORTS) do if v == key then return true end end
    return false
end

-- the extra filters (type, service, level) and the stale-poster rule; the view is { cat, skill, level }
local function ExtraOK(o, view, filter, mine)
    local Plus = Market.Plus
    if not Plus or filter == "mine" or filter == "muted" or o.by == Me() or mine then return true end
    if Plus.Stale(o) then return false end
    return Plus.CatMatch(o, view.cat) and Plus.SkillMatch(o, view.skill) and Plus.LevelMatch(o, view.level)
end

local function Matches(o, filter, me, mine)
    local hidden = Market.IsMuted(o.by) or Market.ItemHidden(o)
    if filter == "muted" then return hidden end
    if Market.IsMuted(o.by) then return false end
    if filter == "all" then return true end
    if filter == "forme" then return Market.IsRequest(o) and not mine and o.by ~= me
        and (Market.Have(o) > 0 or Market.SeekForMe(o)) end
    if filter == "items" then return o.it ~= nil end
    if filter == "services" then return o.it == nil end
    if filter == "mine" then return o.by == me or mine end
    return true
end

-- the free text search: the name, the note and who posted it
local function Searched(o, q)
    if q == "" then return true end
    local s = (o.txt or "") .. " " .. (o.note or "") .. " " .. (o.by or "")
    return s:lower():find(q, 1, true) ~= nil
end

-- the buttons a row offers, at most ACT_MAX: { { label, fn }, ... }; fn takes the entry
local function Actions(o, me, mine)
    local out = {}
    local function add(label, fn) out[#out + 1] = { label, fn } end
    local seek = Market.IsRequest(o)
    if o.by == me then
        if Market.Age(o) > Market.OLD_AFTER then add(L["Renew"], Market.Renew) end
        add(L["Set price"], function(x) if startPriceEdit then startPriceEdit(x) end end)
        add(seek and L["Got it"] or L["Sold"], Market.Sold)
        add(L["Remove"], Market.Remove)
    else
        if seek and o.it and not mine and (Market.ICanCraft(o.it) or Market.Crafters(o.it)) then
            add(L["Craft it"], Market.OpenCrafts)
        end
        -- the same answer either way: "Want it" on an offer, "I have it" on a request
        local rsv = Market.Plus and Market.Plus.ReservedFor(o)
        if mine then add(seek and L["Not any more"] or L["Not wanted"], Market.Unwant)
        elseif rsv then add(L["Reserved"], function(x) Market.Want(x) end)
        else add(seek and L["I have it"] or L["Want it"], Market.Want) end
        add(L["Whisper"], Market.Whisper)
        if GuildOS:IsOfficer() then add(L["Take down"], Market.Moderate) end
    end
    return out
end

-- the names of the members who can make an item, for the tooltip and the row
local function CrafterNames(it)
    local list = Market.Crafters(it) or {}
    local out, seen = {}, {}
    for _, c in ipairs(list) do
        local who = Market.Short(c.playerName or c.playerKey)
        if who and not seen[who] then
            seen[who] = true
            out[#out + 1] = { who, c.class }
        end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
end

local function Tooltip(tt, o)
    local svc = not o.it and Market.ServiceOf(o.txt)
    if o.it then
        tt:SetHyperlink("item:" .. o.it)
    else
        tt:AddLine(svc and Market.ServiceName(svc) or o.txt, 0.5, 0.75, 1)
        tt:AddLine(svc and L["Done by guild members who have the skill."] or L["A service."], 0.7, 0.7, 0.7, true)
    end
    tt:AddLine(" ")
    local tag = Market.IsRequest(o) and L["Looking for"] or L["Offering"]
    tt:AddLine(tag .. "  " .. L["by %s"]:format(Market.WhoLabel(o.by)) .. "  ·  " .. GuildOS:TimeAgo(o.c), 1, 1, 1)
    if o.it and o.n > 1 then tt:AddLine(L["Quantity: %d"]:format(o.n), 1, 1, 1) end
    if o.pr then tt:AddLine(L["Price: %s"]:format(o.pr), GOLD[1], GOLD[2], GOLD[3]) end
    if o.note then tt:AddLine(o.note, 1, 1, 1, true) end
    if o.rg and o.it then
        tt:AddLine(" ")
        tt:AddLine(L["Materials to send"], GOLD[1], GOLD[2], GOLD[3])
        local crafts = math.ceil((o.n or 1) / (o.y or 1))
        for i = 1, #o.rg - 1, 2 do
            local id, count = o.rg[i], o.rg[i + 1] * crafts
            local name = GuildOS.Compat.GetItemInfo(id)
            tt:AddDoubleLine(name or ("Item #" .. id), tostring(count), 1, 1, 1, 1, 1, 1)
        end
    end
    local Plus = Market.Plus
    if Plus then
        local terms = Plus.TermText(o)
        if terms then tt:AddLine(L["Terms: %s"]:format(terms), 0.5, 0.75, 1) end
        if Plus.IsReserved(o) then tt:AddLine(L["Reserved for %s"]:format(o.rsv), 1, 0.6, 0.2) end
        local dnt = Plus.DNT(o.by)
        if dnt then tt:AddLine(L["Officers: do not trade (%s)"]:format(dnt), 1, 0.25, 0.25, true) end
        local thanks = Plus.Thanks(o.by)
        if thanks > 0 then tt:AddLine(L["Thanked %d times by the guild"]:format(thanks), 0.25, 1, 0.25) end
        if o.it then
            local line = Plus.PriceLine(o.it)
            if line ~= "" then tt:AddLine(line, 0.8, 0.8, 0.8, true) end
        end
        local zone = Plus.ZoneOf(o.by)
        if zone and o.by ~= Me() and Market.IsOnline(o.by) then tt:AddLine(L["In %s"]:format(zone), 0.6, 0.8, 1) end
    end
    local seek = Market.IsRequest(o)
    local have = seek and Market.Have(o) or 0
    if have > 0 then tt:AddLine(L["You have %d of it"]:format(have), 0.25, 1, 0.25) end
    -- who makes an item (from the Crafts tab)
    if o.it then
        local crafters = CrafterNames(o.it)
        if #crafters > 0 then
            tt:AddLine(" ")
            tt:AddLine(L["Made by guild members"], GOLD[1], GOLD[2], GOLD[3])
            for i, c in ipairs(crafters) do
                if i > 10 then break end
                tt:AddLine(Market.ColorName(c[1], c[2]), 1, 1, 1)
            end
        end
    end
    local wants, _, qty = Market.WantsOf(o)
    if #wants > 0 then
        tt:AddLine(" ")
        tt:AddLine(seek and L["Has it"] or L["Wanted by"], GOLD[1], GOLD[2], GOLD[3])
        for _, who in ipairs(wants) do
            local on = Market.IsOnline(who)
            local left = Market.ColorName(who) .. (qty[who] and ("  (" .. qty[who] .. ")") or "")
            tt:AddDoubleLine(left, on and L["Online"] or L["Offline"],
                1, 1, 1, on and 0.25 or 0.5, on and 1 or 0.5, on and 0.25 or 0.5)
        end
    end
    -- a request for a known service: who in the guild can do it, and at what rank
    if seek and svc then
        local people = Market.ServicePeople(svc)
        if #people > 0 then
            tt:AddLine(" ")
            tt:AddLine(L["Can do it"], GOLD[1], GOLD[2], GOLD[3])
            for i, p in ipairs(people) do
                if i > 10 then break end
                local left = Market.ColorName(p[1])
                if p.rank then left = left .. "  " .. p.rank .. "/" .. (p.max or "?") end
                tt:AddDoubleLine(left, p[2] and L["Online"] or L["Offline"],
                    1, 1, 1, p[2] and 0.25 or 0.5, p[2] and 1 or 0.5, p[2] and 0.25 or 0.5)
            end
        end
    end
    tt:AddLine(" ")
    tt:AddLine(o.by == Me() and L["Right-click: reserve, pin and more"] or L["Right-click: mute or unmute the member"], 0.6, 0.6, 0.6)
end

-- a row's two lines: the tag, the item or service, the quantity; then who, when, who wants it, and
-- "old" once the post is past its week. The price is a column of its own: the third value.
local function RowText(o, me, wants, mine, qty)
    local seek = Market.IsRequest(o)
    local tag = seek and ("|cffff9933" .. L["Looking for"] .. "|r") or ("|cff40c040" .. L["Offering"] .. "|r")
    local stale = Market.Age(o) > Market.OLD_AFTER
    local Plus = Market.Plus
    local pin = (Plus and o.pin) and ("|cffffd100" .. L["Pinned"] .. "|r  ") or ""
    local title = pin .. tag .. "  " .. Market.Label(o)

        .. (o.it and "" or ("  |cff888888" .. L["Service"] .. "|r"))
        .. (stale and ("  |cff888888" .. L["old"] .. "|r") or "")
    local meta = { L["by %s"]:format(Market.WhoLabel(o.by)), GuildOS:TimeAgo(o.c) }
    if #wants > 0 then
        local names = {}
        for j = 1, math.min(3, #wants) do
            names[j] = Market.ColorName(wants[j]) .. (qty[wants[j]] and (" " .. qty[wants[j]]) or "")
        end
        meta[#meta + 1] = (seek and L["%d have it: %s"] or L["%d want it: %s"]):format(#wants,
            table.concat(names, ", ") .. (#wants > 3 and " …" or ""))
    end
    if mine then meta[#meta + 1] = "|cff40ff40" .. (seek and L["You have it"] or L["You want it"]) .. "|r" end
    local have = (seek and o.by ~= me and not mine) and Market.Have(o) or 0
    if have > 0 then meta[#meta + 1] = "|cff40ff40" .. L["You have %d of it"]:format(have) .. "|r"
    elseif not mine and Market.SeekForMe(o) then meta[#meta + 1] = "|cff40ff40" .. L["You can do this"] .. "|r" end
    if Plus then
        local terms = Plus.TermText(o)
        if terms then meta[#meta + 1] = "|cff80c0ff" .. terms .. "|r" end
        if Plus.IsReserved(o) then
            local mineR = o.by == me or Market.Short(o.rsv) == me
            meta[#meta + 1] = "|cffff9933" .. (mineR and (o.by == me and L["Reserved for %s"]:format(o.rsv) or L["Reserved for you"])
                or L["Reserved"]) .. "|r"
        end
        if Plus.DNT(o.by) then meta[#meta + 1] = "|cffff4040" .. L["Do not trade"] .. "|r" end
        if o.by ~= me and Market.IsOnline(o.by) and Plus.Near(o.by) == 2 then meta[#meta + 1] = "|cff40ff40" .. L["same zone"] .. "|r" end
    end
    if o.note then meta[#meta + 1] = "|cffffffff\"" .. o.note .. "\"|r" end
    if o.rg then meta[#meta + 1] = "|cffd9a84f" .. L["Materials listed"] .. "|r" end
    local price = ""
    if o.prc and o.prc > 0 then price = GuildOS.GoldEsc() .. (Market.FormatPrice(o.prc) or o.pr or "") .. "|r"
    elseif o.pr then price = GuildOS.GoldEsc() .. o.pr .. "|r" end
    return title, table.concat(meta, "  ·  "), price
end

-- the one row a group of the same item gets: its name, how many posts, and who posted them
local function GroupText(grp)
    local first = grp.items[1].o
    local posters, seen = {}, {}
    for _, e in ipairs(grp.items) do
        if not seen[e.o.by] then seen[e.o.by] = true; posters[#posters + 1] = e.o.by end
    end
    local names = {}
    for j = 1, math.min(3, #posters) do names[j] = Market.ColorName(posters[j]) end
    local tag = Market.IsRequest(first) and ("|cffff9933" .. L["Looking for"] .. "|r")
        or ("|cff40c040" .. L["Offering"] .. "|r")
    local title = tag .. "  " .. Market.Label(first) .. "  |cffaaaaaa" .. L["%d posts"]:format(#grp.items) .. "|r"
    local meta = L["by %s"]:format(table.concat(names, ", ") .. (#posters > 3 and " …" or ""))
    return title, meta
end

function GuildOS:CreateMarketPanel(parent)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.CreateMarketPanelArt then
        return GuildOS:CreateMarketPanelArt(parent)
    end
    -- the view the tab was left in (sub-tab, filter, sort) is the view it comes back in
    local saved = (GuildOS.db and GuildOS.db.marketView) or {}
    local filter = isFilter(saved.filter) and saved.filter or "all"
    local sortMode = isSort(saved.sort) and saved.sort or "new"
    local search = ""
    local Plus = Market.Plus
    -- the extra filters: type, service, level (kept with the view)
    local view = { cat = saved.cat or "all", skill = saved.skill or "all", level = saved.level or "any" }
    local expanded = {} -- item key -> true, for the groups opened by a click
    local editing      -- my post whose price the form is changing, else nil
    local refresh
    parent.activeSub = saved.sub == "seek" and "seek" or "offer"

    local function saveView()
        if GuildOS.db then
            GuildOS.db.marketView = { sub = parent.activeSub, filter = filter, sort = sortMode,
                cat = view.cat, skill = view.skill, level = view.level }
        end
    end

    ------------------------------------------------------------------
    -- Sub-tabs (their labels carry the live count, see refresh)
    ------------------------------------------------------------------
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("TOPLEFT", 10, -8)
    bar:SetSize(400, TAB_H)
    UI:StyleSubTabBar(bar)
    local subTabs, subList = {}, {}
    local tabNames = { offer = L["Offering"], seek = L["Looking for"] }
    local tabShown = {}

    ------------------------------------------------------------------
    -- Line 1: the form. An item (dragged in, shift-clicked, typed, or picked from the suggestions) or
    -- a service, how many, a price, a note. Posted under the sub-tab it is on. The item takes about a
    -- third of the line, the note what is left. Under the price: what it reads as. Under the form: why
    -- a post was refused.
    ------------------------------------------------------------------
    local form = CreateFrame("Frame", nil, parent)
    form:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -UI.GAP)
    form:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -UI.GAP, -UI.GAP)
    form:SetHeight(FIELD_H)

    local itemBox = UI:CreateInput(form, 240, FIELD_H, { max = 100, placeholder = L["Item, link or service (drop an item here)"] })
    itemBox:SetPoint("LEFT", 0, 0)
    local qtyBox = UI:CreateInput(form, 40, FIELD_H, { numeric = true, max = 4, justify = "CENTER" })
    qtyBox:SetPoint("LEFT", itemBox, "RIGHT", 4, 0)
    qtyBox:SetText("1")
    UI:AddTooltip(qtyBox, L["Quantity"], { L["How many of the item you put up."] })
    local priceBox = UI:CreateInput(form, 110, FIELD_H, { max = 30, placeholder = L["Price (optional)"] })
    priceBox:SetPoint("LEFT", qtyBox, "RIGHT", 4, 0)
    UI:AddTooltip(priceBox, L["Price"], { L["Gold, silver, copper: 5g 20s 3c. A plain number is gold."] })
    local noteBox = UI:CreateInput(form, 160, FIELD_H, { max = 150, placeholder = L["Note (optional)"] })
    noteBox:SetPoint("LEFT", priceBox, "RIGHT", 4, 0)
    local postBtn = UI:CreateButton(form, L["Post"], 90, FIELD_H)
    UI:SetButtonVariant(postBtn, "primary")
    postBtn:SetPoint("RIGHT", 0, 0)
    noteBox:SetPoint("RIGHT", postBtn, "LEFT", -6, 0)
    form:SetScript("OnSizeChanged", function()
        local w = form:GetWidth() or 0
        if w > 0 then itemBox:SetWidth(math.max(200, math.floor(w * 0.36))) end
    end)

    local priceHint = UI:CreateText(form, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    priceHint:SetPoint("TOPLEFT", priceBox, "BOTTOMLEFT", 6, -3)
    local formMsg = UI:CreateText(form, "", 11, C.warn.r, C.warn.g, C.warn.b)
    formMsg:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -3)
    formMsg:SetPoint("RIGHT", priceBox, "LEFT", -10, 0)
    formMsg:SetHeight(2)
    formMsg:SetJustifyH("LEFT")
    formMsg:SetJustifyV("TOP")
    formMsg:SetWordWrap(true)

    -- the line under the form takes room only while it has something to say
    local function showMsg(msg)
        msg = msg or ""
        formMsg:SetText(msg)
        formMsg:SetHeight(msg == "" and 2 or (#msg > 120 and 28 or 15))
    end
    local function say(msg)
        formMsg:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
        showMsg(msg)
    end
    -- a plain line (prices, what a button did) in the dim colour; the next typing clears it like a warning
    local function tell(msg)
        formMsg:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b)
        showMsg(msg)
    end
    local layoutTools -- set with the tools row; the form calls it when the item changes
    local terms = 0 -- service terms for the next service post (0 = none)

    local function readPrice()
        local t = strtrim(priceBox:GetText() or "")
        if t == "" then priceHint:SetText("") return end
        local cu = Market.ParsePrice(t)
        if cu then
            priceHint:SetText(L["Reads as %s"]:format(Market.FormatPrice(cu)))
            priceHint:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            priceHint:SetText(L["Not a price"])
            priceHint:SetTextColor(C.warn.r, C.warn.g, C.warn.b)
        end
    end
    priceBox:HookScript("OnTextChanged", function(_, userInput)
        readPrice()
        if userInput then say("") end
    end)
    qtyBox:HookScript("OnTextChanged", function(_, userInput) if userInput then say("") end end)
    noteBox:HookScript("OnTextChanged", function(_, userInput) if userInput then say("") end end)

    local picked -- { id, text }: the item taken (dropped, shift-clicked, picked), while the field shows it

    local function SetItem(id, link, recipe)
        local name, l = GuildOS.Compat.GetItemInfo(id)
        link = link or l
        local previous = picked
        picked = { id = id, text = link or name or ("item:" .. id), recipe = recipe }
        if recipe and previous and previous.bagQuantity == qtyBox:GetText() then
            qtyBox:SetText("1")
        end
        itemBox.quiet = true
        itemBox:SetText(picked.text)
        itemBox.quiet = nil
        itemBox:ClearFocus()
        priceBox:SetFocus()
        if layoutTools then layoutTools() end
        if Plus then
            -- offering: the quantity is what is in my bags; the line under the form: what it sells for
            local cnt = not recipe and GetItemCount and GetItemCount(id) or 0
            local q = strtrim(qtyBox:GetText() or "")
            if parent.activeSub ~= "seek" and cnt > 1 and (q == "" or q == "1") then
                picked.bagQuantity = tostring(math.min(cnt, 1000))
                qtyBox:SetText(picked.bagQuantity)
            end
            local line, info = Plus.PriceLine(id)
            if line ~= "" then
                tell(line .. (info.suggest and ("   |cffd9a84f" .. L["Price it: %s"]:format(Market.FormatPrice(info.suggest)) .. "|r") or ""))
            end
        end
    end

    -- an item on the cursor (dragged from the bags) goes into the form
    local function TakeCursor()
        local kind, id, link = GetCursorInfo()
        if kind ~= "item" or not id then return false end
        ClearCursor()
        SetItem(id, link)
        return true
    end
    itemBox:SetScript("OnReceiveDrag", TakeCursor)
    itemBox:HookScript("OnMouseUp", function() TakeCursor() end)

    -- the suggestion list under the item field: services and items (with crafters), as I type
    local dd = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    dd:SetFrameStrata("DIALOG")
    dd:SetWidth(240)
    dd:SetPoint("TOPLEFT", itemBox, "BOTTOMLEFT", 0, -2)
    dd:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    dd:SetBackdropColor(C.bg.r, C.bg.g, C.bg.b, 1)
    dd:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 1)
    dd:SetFrameLevel(60)
    UI:StylePopup(dd, { noFade = true })
    dd:Hide()
    local ddRows = {}
    for i = 1, SUGGEST_ROWS do
        local b = UI:CreateButton(dd, "", 228, BTN_H)
        b:SetPoint("TOPLEFT", 6, -5 - (i - 1) * SUGGEST_H)
        b:Hide()
        ddRows[i] = b
    end

    local function pick(s)
        dd:Hide()
        if s.it then
            SetItem(s.it, nil)
        else
            picked = nil
            itemBox.quiet = true
            itemBox:SetText(s.name)
            itemBox.quiet = nil
            itemBox:ClearFocus()
            priceBox:SetFocus()
        end
    end

    local function suggest()
        local text = strtrim(itemBox:GetText() or "")
        if (picked and itemBox:GetText() == picked.text) or #text < 3 or not itemBox:HasFocus() then
            dd:Hide()
            return
        end
        local list = Market.Suggest(text, SUGGEST_ROWS)
        if #list == 0 then dd:Hide() return end
        local dw = itemBox:GetWidth() or 240
        dd:SetWidth(dw)
        for i, b in ipairs(ddRows) do
            local s = list[i]
            if s then
                local tail = (s.crafters and s.crafters > 0) and ("  |cff40ff40" .. L["%d can make it"]:format(s.crafters) .. "|r") or ""
                b.label:SetText(s.name .. tail)
                b:SetWidth(dw - 12)
                b:SetScript("OnClick", function() pick(s) end)
                b:Show()
            else
                b:Hide()
            end
        end
        dd:SetHeight(#list * SUGGEST_H + 10)
        dd:Show()
    end

    itemBox:HookScript("OnTextChanged", function(self, userInput)
        if self.quiet then return end
        if userInput then picked = nil; say(""); if layoutTools then layoutTools() end end
        suggest()
    end)
    itemBox:HookScript("OnEditFocusGained", suggest)
    itemBox:HookScript("OnEditFocusLost", function()
        C_Timer.After(0.2, function() if not dd:IsMouseOver() then dd:Hide() end end)
    end)

    -- shift-click an item while the tab is open: it goes into the form, unless a chat line is typed.
    -- One hook for the session; it calls the form of the window built last.
    Market.takeLink = function(link) TakeLink(link, parent, itemBox, SetItem) end
    Market.HookLinks()

    -- changing the price of one of my posts: the form takes that price, Save puts it on the post
    local function endEdit()
        editing = nil
        postBtn.label:SetText(L["Post"])
        priceBox:SetText("")
        say("")
    end
    startPriceEdit = function(o)
        if not o or o.by ~= Me() then return end
        editing = o
        postBtn.label:SetText(L["Save price"])
        priceBox:SetText(o.pr or "")
        priceBox:SetFocus()
        say(L["Changing the price of %s. Enter saves, Escape cancels."]:format(Market.Label(o)))
    end
    priceBox:HookScript("OnEscapePressed", function() if editing then endEdit() end end)

    local function Post()
        dd:Hide()
        if editing then
            local o, why = Market.SetPrice(editing, priceBox:GetText())
            if not o then say(why) return end
            endEdit()
            priceBox:ClearFocus()
            return
        end
        local still = picked and itemBox:GetText() == picked.text
        local o, why = Market.Create(itemBox:GetText(), qtyBox:GetText(), priceBox:GetText(), noteBox:GetText(),
            still and picked.id or nil, parent.activeSub == "seek", {
                tm = (not still and terms > 0) and terms or nil,
                recipe = still and picked.recipe,
            })
        if not o then say(why) return end
        -- the item stays in the form for the next post; the quantity goes back to one, price and note clear
        qtyBox:SetText("1")
        priceBox:SetText("")
        noteBox:SetText("")
        itemBox:ClearFocus(); priceBox:ClearFocus(); noteBox:ClearFocus(); qtyBox:ClearFocus()
        say("")
    end
    postBtn:SetScript("OnClick", Post)
    qtyBox:SetScript("OnEnterPressed", Post)
    priceBox:SetScript("OnEnterPressed", Post)
    noteBox:SetScript("OnEnterPressed", Post)
    itemBox:SetScript("OnEnterPressed", function() priceBox:SetFocus() end)
    itemBox:SetScript("OnTabPressed", function() qtyBox:SetFocus() end)
    qtyBox:SetScript("OnTabPressed", function() priceBox:SetFocus() end)
    priceBox:SetScript("OnTabPressed", function() noteBox:SetFocus() end)
    noteBox:SetScript("OnTabPressed", function() itemBox:SetFocus() end)

    ------------------------------------------------------------------
    -- Line 2: filters (a hidden one leaves no gap), the sort cycle
    ------------------------------------------------------------------
    local filterRow = CreateFrame("Frame", nil, parent)
    filterRow:SetPoint("TOPLEFT", formMsg, "BOTTOMLEFT", 0, -UI.GAP)
    filterRow:SetPoint("RIGHT", form, "RIGHT", 0, 0)
    filterRow:SetHeight(BTN_H)

    local filterBtns = {}
    local function mineLabel()
        return L["Mine"] .. "  " .. Market.MineCount() .. "/" .. Market.CAP
    end
    local function mutedCount()
        local p, n = Market.Prefs(), 0
        for _ in pairs(p.muted or {}) do n = n + 1 end
        for _ in pairs(p.hideItems or {}) do n = n + 1 end
        return n
    end
    -- the buttons that show take their places in turn, so a hidden one leaves no gap
    local function layoutFilters()
        local x = 0
        for _, f in ipairs(FILTERS) do
            local row = filterBtns[f.key]
            if row and (not row.requests or parent.activeSub == "seek") then
                row.btn:ClearAllPoints()
                row.btn:SetPoint("LEFT", x, 0)
                x = x + row.btn:GetWidth() + 4
            end
        end
    end
    local function paintFilters()
        -- my count goes amber five posts before the cap and red at it
        local over = Market.MineCount()
        local capCol = (over >= Market.CAP and C.danger) or (over >= Market.CAP - NEAR_CAP and C.warn) or nil
        for key, f in pairs(filterBtns) do
            local on = key == filter
            local col = (key == "mine" and capCol) or (on and C.gold) or C.text
            f.btn.baseLabelColor = { col.r, col.g, col.b }
            f.btn.label:SetTextColor(col.r, col.g, col.b)
            f.btn:SetShown(not f.requests or parent.activeSub == "seek")
        end
        if filterBtns.mine then filterBtns.mine.btn.label:SetText(mineLabel()) end
        if filterBtns.muted then
            local n = mutedCount()
            filterBtns.muted.btn.label:SetText(L["Muted"] .. (n > 0 and ("  " .. n) or ""))
        end
        layoutFilters()
    end

    for _, f in ipairs(FILTERS) do
        local b = UI:CreateButton(filterRow, L[f.label], 74, BTN_H)
        b:SetScript("OnClick", function()
            filter = f.key
            paintFilters()
            saveView()
            GuildOS:SafeCall(refresh)
        end)
        filterBtns[f.key] = { btn = b, requests = f.requests }
    end

    local sortBtn = UI:CreateButton(filterRow, L[SORT_LABEL[sortMode]], 120, BTN_H)
    sortBtn:SetPoint("RIGHT", 0, 0)
    sortBtn:SetScript("OnClick", function()
        local i = 1
        for k, v in ipairs(SORTS) do if v == sortMode then i = k end end
        sortMode = SORTS[i % #SORTS + 1]
        sortBtn.label:SetText(L[SORT_LABEL[sortMode]])
        saveView()
        GuildOS:SafeCall(refresh)
    end)

    ------------------------------------------------------------------
    -- Line 3: search (with a clear button), and the two switches (notify, popup)
    ------------------------------------------------------------------
    local searchRow = CreateFrame("Frame", nil, parent)
    searchRow:SetPoint("TOPLEFT", filterRow, "BOTTOMLEFT", 0, -UI.GAP)
    searchRow:SetPoint("TOPRIGHT", filterRow, "BOTTOMRIGHT", 0, -UI.GAP)
    searchRow:SetHeight(FIELD_H)

    local searchBox = UI:CreateInput(searchRow, 240, FIELD_H, { max = 60, placeholder = L["Search: name, note or who"] })
    searchBox:SetPoint("LEFT", 0, 0)
    local clearX = UI:CreateButton(searchRow, "x", 18, 18)
    clearX:SetPoint("RIGHT", searchBox, "RIGHT", -3, 0)
    clearX:Hide()
    -- every change to the search goes through the box, the variable, the × and the list together
    local function setSearch(text)
        searchBox:SetText(text or "")
        search = strtrim(text or ""):lower()
        clearX:SetShown(search ~= "")
        GuildOS:SafeCall(refresh)
    end
    searchBox:HookScript("OnTextChanged", function(self, userInput)
        search = strtrim(self:GetText() or ""):lower()
        clearX:SetShown(search ~= "")
        if userInput then GuildOS:SafeCall(refresh) end
    end)
    searchBox:HookScript("OnEscapePressed", function() setSearch("") end)
    clearX:SetScript("OnClick", function() setSearch(""); searchBox:ClearFocus() end)

    local function Check(label, tip, anchor)
        local c = UI:CreateCheckbox(searchRow, label, 18)
        if anchor then c:SetPoint("LEFT", anchor, "RIGHT", 10, 0)
        else c:SetPoint("LEFT", searchBox, "RIGHT", 14, 0) end
        UI:AddTooltip(c, label, { tip })
        return c
    end
    local notifyCheck = Check(L["Notify me"], L["Say it in chat when someone posts here, and play a sound."])
    local popupCheck = Check(L["Popup"], L["Show a small popup for a new post. Closes by itself."], notifyCheck)
    -- under the switches: which sub-tab they apply to
    local scopeCap = UI:CreateText(searchRow, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
    scopeCap:SetPoint("LEFT", popupCheck, "RIGHT", 70, 0)

    -- the notify switch is for the sub-tab on screen: offers and requests have one each
    local function notifyKey() return parent.activeSub == "seek" and "notifyRequests" or "notifyOffers" end
    notifyCheck.checkbox.onChanged = function(_, checked) Market.Prefs()[notifyKey()] = checked and true or false end
    popupCheck.checkbox.onChanged = function(_, checked) Market.Prefs().popup = checked and true or false end

    local function paintChecks()
        local p = Market.Prefs()
        notifyCheck.checkbox:SetChecked(p[notifyKey()] ~= false)
        popupCheck.checkbox:SetChecked(p.popup ~= false)
        scopeCap:SetText(parent.activeSub == "seek" and L["Applies to Looking for"] or L["Applies to Offering"])
    end

    -- one line above the list: what the right-click does
    -- the tools: templates, relist, bags, price help, saved searches, history, summary, options, and the
    -- type / service / level filters; the buttons flow onto as many lines as the window needs
    local toolsRow = CreateFrame("Frame", nil, parent)
    toolsRow:SetPoint("TOPLEFT", searchRow, "BOTTOMLEFT", 0, -UI.GAP)
    toolsRow:SetPoint("TOPRIGHT", searchRow, "BOTTOMRIGHT", 0, -UI.GAP)
    toolsRow:SetHeight(BTN_H)
    local toolBtns = {}
    -- every tool has a show() rule; the ones that do not apply right now leave no gap. Groups are
    -- separated by a spacer: [post tools] [view filters] [mine]
    layoutTools = function()
        if #toolBtns == 0 then return end
        local list, pendingSpacer = {}, false
        for _, b in ipairs(toolBtns) do
            if b.isSpacer then
                b:Hide()
                if #list > 0 then pendingSpacer = b end
            else
                local on = (not b.show) or b.show()
                b:SetShown(on)
                if on then
                    if pendingSpacer then list[#list + 1] = pendingSpacer; pendingSpacer = false end
                    list[#list + 1] = b
                end
            end
        end
        UI:FlowBar(toolsRow, list, { gap = 4, rowGap = 4, rowH = BTN_H })
    end
    local hint = UI:CreateText(parent, L["Right-click a post to mute its poster (yours: reserve, pin and more). Click a group to open it."], 10,
        C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetPoint("TOPLEFT", toolsRow, "BOTTOMLEFT", 0, -UI.GAP)

    ------------------------------------------------------------------
    -- The list
    ------------------------------------------------------------------
    local scroll, content = UI:CreateScrollFrame(parent, "GuildOSMarketScroll")
    scroll:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -UI.GAP)
    scroll:SetPoint("BOTTOMRIGHT", -(10 + UI.GAP - UI.SCROLL_GUTTER), 8)
    UI:BindScrollChildWidth(scroll, content)

    local empty = UI:CreateText(content, "", 11, C.textDim.r, C.textDim.g, C.textDim.b)
    empty:SetPoint("TOPLEFT", 8, -8)
    local emptyTitle = UI:CreateText(content, "", 14, GOLD[1], GOLD[2], GOLD[3])
    emptyTitle:SetPoint("TOPLEFT", 8, -14)
    empty:ClearAllPoints()
    empty:SetPoint("TOPLEFT", emptyTitle, "BOTTOMLEFT", 0, -6)
    local emptyBtn = UI:CreateButton(content, "", 150, BTN_H)
    emptyBtn:SetPoint("TOPLEFT", empty, "BOTTOMLEFT", 0, -10)
    emptyBtn:Hide()
    emptyBtn:SetScript("OnClick", function()
        if emptyBtn.mode == "post" then
            itemBox:SetFocus()
        elseif search ~= "" then setSearch("")
        else
            filter = "all"
            paintFilters()
            saveView()
            GuildOS:SafeCall(refresh)
        end
    end)

    local rows = {}
    local function RightClick(o)
        local me = Me()
        if filter == "muted" and Market.IsMuted(o.by) then return Market.ToggleMute(o.by) end
        if filter == "muted" and Market.ItemHidden(o) then return Market.ShowItem(o) end
        if o.by ~= me then Market.ToggleMute(o.by) return end
        if Plus then
            local seek = Market.IsRequest(o)
            local list = {}
            local function add(text, fn) list[#list + 1] = { text = text, fn = fn } end
            add(L["Reserve for a member..."], function()
                Plus.Prompt(L["Reserve for a member"], L["Who may take it? It stays reserved for two days."], Plus.IsReserved(o) and o.rsv or "",
                    function(name)
                        local ok, why = Plus.Reserve(o, name, 2)
                        if not ok then GuildOS:Print(why) end
                    end, 40)
            end)
            if Plus.IsReserved(o) then add(L["Clear the reservation"], function() Plus.ClearReserve(o) end) end
            if Plus.CanPin() then add(o.pin and L["Unpin"] or L["Pin to the top"], function() Plus.TogglePin(o) end) end
            add(L["Change price"], function() if startPriceEdit then startPriceEdit(o) end end)
            if Market.Age(o) > Market.OLD_AFTER then add(L["Renew"], function() Market.Renew(o) end) end
            add(seek and L["Got it"] or L["Sold"], function() Market.Sold(o) end)
            add(L["Remove"], function() Market.Remove(o) end)
            Plus.Menu(nil, list, 220)
        end
    end

    local function GetRow(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, content, "BackdropTemplate")
        row:SetHeight(ROW_H - 1)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        local bg = (i % 2 == 0) and C.row2 or C.row1
        row:SetBackdropColor(bg.r, bg.g, bg.b, bg.a or 1)
        row:EnableMouse(true)
        -- A plain Frame has no RegisterForClicks (calling it stopped the whole list from being built);
        -- OnMouseUp carries the button the same way.
        row:SetScript("OnMouseUp", function(self, button)
            if self.group and button == "LeftButton" then
                local k = self.group.key
                expanded[k] = (not expanded[k]) or nil
                GuildOS:SafeCall(refresh)
            elseif self.offer and button == "RightButton" then
                RightClick(self.offer)
            end
        end)
        row:SetScript("OnEnter", function(self)
            if not (self.group or self.offer) then return end
            self:SetBackdropColor(0.30, 0.22, 0.10, 1)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.group then
                GameTooltip:AddLine(Market.Label(self.group.items[1].o), 1, 1, 1)
                GameTooltip:AddLine(L["Several posts of this. Click to show them one by one."], 0.7, 0.7, 0.7, true)
            else
                Tooltip(GameTooltip, self.offer)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
            local b = self.base
            if b then self:SetBackdropColor(b.r, b.g, b.b, b.a or 1) end
        end)
        row.base = bg
        -- a thin colour bar at the left edge: green for an offer, orange for a request, gold when pinned
        row.accent = row:CreateTexture(nil, "OVERLAY")
        row.accent:SetPoint("TOPLEFT", 0, 0)
        row.accent:SetPoint("BOTTOMLEFT", 0, 0)
        row.accent:SetWidth(3)

        row.icon = UI:CreateIcon(row, 22)
        row.icon:SetPoint("LEFT", 4, 0)
        row.btns = {}
        local prev
        for k = 1, ACT_MAX do
            local b = UI:CreateButton(row, "", BTN_W, BTN_H)
            if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("RIGHT", -4, 0) end
            row.btns[k] = b
            prev = b
        end
        -- the price column sits just left of the action buttons, right-aligned
        row.price = UI:CreateText(row, "", 11, GOLD[1], GOLD[2], GOLD[3])
        row.price:SetJustifyH("RIGHT")
        row.price:SetWordWrap(false)
        row.price:SetWidth(PRICE_W)
        row.price:SetPoint("RIGHT", row.btns[ACT_MAX], "LEFT", -8, 0)

        local function text(size, y, col)
            local fs = UI:CreateText(row, "", size, col.r, col.g, col.b)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            -- Both ends pinned to the row's top edge with a set height. The old TOPLEFT + RIGHT pair gave the
            -- second line a negative height, and the list drew as empty dark bars.
            fs:SetHeight(size + 3)
            fs:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, y)
            fs:SetPoint("TOPRIGHT", row, "TOPRIGHT", -(ACT_MAX * (BTN_W + 4) + 12 + PRICE_W), -6 + y)
            return fs
        end
        row.title = text(11, 0, C.text)
        row.meta = text(10, -14, C.textDim)
        rows[i] = row
        return row
    end

    local function FillButton(btn, action, o)
        if not action then btn:Hide() return end
        btn.label:SetText(action[1])
        btn:SetWidth(BTN_W)
        btn:SetScript("OnClick", function() action[2](o) end)
        btn:Show()
    end

    -- the tab labels: "Offering  4", "Looking for  2" (live posts, not counting muted members or hidden items)
    local function paintTabCounts(live)
        local changed = false
        for key, name in pairs(tabNames) do
            local text = name .. "  " .. live[key]
            if tabShown[key] ~= text then
                tabShown[key] = text
                subTabs[key].label:SetText(text)
                subTabs[key]:SetWidth(math.max(TAB_MIN_W, math.ceil(subTabs[key].label:GetStringWidth()) + TAB_PAD))
                changed = true
            end
        end
        if changed then UI:FlowBar(bar, subList, { gap = 4, rowGap = 4, rowH = TAB_H }) end
    end

    local refreshInner
    refreshInner = function()
        if not parent:IsVisible() then return end
        paintChecks()
        paintFilters()
        layoutTools()
        local seekMode = parent.activeSub == "seek"
        local g, me = Market.G(), Me()
        local list, live = {}, { offer = 0, seek = 0 }
        for _, o in pairs(g and g.offers or {}) do
            if Market.Live(o) then
                local req = Market.IsRequest(o)
                if not Market.IsMuted(o.by) and not Market.ItemHidden(o) then
                    local k = req and "seek" or "offer"
                    live[k] = live[k] + 1
                end
                if (req and true or false) == seekMode then
                    local wants, mine, qty = Market.WantsOf(o)
                    if Matches(o, filter, me, mine) and Searched(o, search) and ExtraOK(o, view, filter, mine) then
                        list[#list + 1] = { o = o, w = wants, mine = mine, qty = qty }
                    end
                end
            end
        end
        paintTabCounts(live)
        table.sort(list, function(a, b)
            local pa, pb = a.o.pin and 1 or 0, b.o.pin and 1 or 0
            if pa ~= pb then return pa > pb end
            if sortMode == "near" and Plus then
                local na, nb = Plus.Near(a.o.by), Plus.Near(b.o.by)
                if na ~= nb then return na > nb end
            elseif sortMode == "price" then
                local pa, pb = a.o.prc, b.o.prc
                if (pa == nil) ~= (pb == nil) then return pa ~= nil end
                if pa and pb and pa ~= pb then return pa < pb end
            elseif sortMode == "online" then
                local oa, ob = Market.IsOnline(a.o.by), Market.IsOnline(b.o.by)
                if oa ~= ob then return oa end
            end
            return (a.o.c or 0) > (b.o.c or 0)
        end)

        -- the same item posted by several members is one row with a count; a click opens it
        local groups, order, rowsOut = {}, {}, {}
        for _, e in ipairs(list) do
            local k = Market.ItemKey(e.o)
            if not groups[k] then
                groups[k] = { key = k, items = {} }
                order[#order + 1] = groups[k]
            end
            table.insert(groups[k].items, e)
        end
        for _, grp in ipairs(order) do
            if #grp.items == 1 then
                rowsOut[#rowsOut + 1] = { e = grp.items[1] }
            else
                rowsOut[#rowsOut + 1] = { group = grp }
                if expanded[grp.key] then
                    for _, e in ipairs(grp.items) do rowsOut[#rowsOut + 1] = { e = e, child = true } end
                end
            end
        end

        for i, r in ipairs(rowsOut) do
            local row = GetRow(i)
            row.offer, row.group = nil, nil
            -- A row that cannot be painted says why on its own line, rather than showing an empty bar.
            local ok, err = pcall(function()
                row.icon:ClearAllPoints()
                row.icon:SetPoint("LEFT", r.child and 22 or 4, 0)
                if r.group then
                    local title, meta = GroupText(r.group)
                    row.group = r.group
                    row.icon.icon:SetTexture(Market.Icon(r.group.items[1].o))
                    row.title:SetText((expanded[r.group.key] and "-  " or "+  ") .. title)
                    row.meta:SetText(meta)
                    row.price:SetText("")
                    for _, b in ipairs(row.btns) do FillButton(b, nil) end
                    row:SetAlpha(1)
                    row.accent:SetColorTexture(0.55, 0.55, 0.55, 0.8)
                else
                    local e = r.e
                    row.offer = e.o
                    if e.o.pin then row.accent:SetColorTexture(1, 0.82, 0.2, 1)
                    elseif Market.IsRequest(e.o) then row.accent:SetColorTexture(1, 0.6, 0.2, 0.9)
                    else row.accent:SetColorTexture(0.25, 0.75, 0.25, 0.9) end
                    row.icon.icon:SetTexture(Market.Icon(e.o))
                    local title, meta, price = RowText(e.o, me, e.w, e.mine, e.qty)
                    row.title:SetText(title)
                    row.meta:SetText(meta)
                    row.price:SetText(price)
                    local acts = Actions(e.o, me, e.mine)
                    for k, b in ipairs(row.btns) do FillButton(b, acts[k], e.o) end
                    row:SetAlpha(Market.Age(e.o) > Market.OLD_AFTER and STALE_ALPHA or 1)
                end
            end)
            if not ok then
                row.title:SetText("|cffff5555" .. tostring(err) .. "|r")
                row.meta:SetText("")
                row.price:SetText("")
            end
            row:Show()
        end
        for i = #rowsOut + 1, #rows do rows[i]:Hide(); rows[i].offer = nil; rows[i].group = nil end

        local n = #rowsOut
        empty:SetShown(n == 0)
        emptyTitle:SetShown(n == 0)
        emptyBtn:SetShown(n == 0)
        if n == 0 then
            local msg, title
            local filtered = search ~= "" or filter ~= "all"
            if filter == "muted" then
                title = L["Nothing muted"]
                msg = L["Right-click a post to mute its poster, or use Mute this item on a popup."]
            elseif filtered then
                title = L["Nothing matches"]
                msg = L["Try a different filter or search."]
            elseif seekMode then
                title = L["No requests right now"]
                msg = L["Need an item or a service? Type it in the form above and press Post. Crafters and anyone who has it get a popup."]
            else
                title = L["No offers yet"]
                msg = L["Put up an item you can sell, or a service you do. Drop it from your bags into the form above, or shift-click it."]
            end
            emptyTitle:SetText(title)
            empty:SetWidth(math.max(300, (content:GetWidth() or 600) - 40))
            empty:SetJustifyH("LEFT")
            empty:SetWordWrap(true)
            empty:SetText(msg)
            emptyBtn.mode = filtered and "clear" or "post"
            emptyBtn.label:SetText(search ~= "" and L["Clear search"] or (filtered and L["Show all"]
                or (seekMode and L["Ask for something"] or L["Post my first item"])))
        end
        content:SetHeight(math.max(1, n * ROW_H))
    end
    -- A failure while building the list is shown in the list's own place, not swallowed.
    refresh = function()
        local ok, err = pcall(refreshInner)
        if not ok then
            Market.lastError = tostring(err)
            empty:SetText("|cffff5555" .. Market.lastError .. "|r")
            empty:Show()
            content:SetHeight(60)
        end
    end
    Market.uiRefresh = refresh

    -- /eko marketdebug: what the list looks like to the game, for a list that draws blank.
    Market.Debug = function()
        local function r(v) return v and string.format("%.0f", v) or "nil" end
        local function box(name, f)
            if not f then GuildOS:Print(name .. ": nil") return end
            GuildOS:Print(string.format("%s: w=%s h=%s top=%s bottom=%s left=%s shown=%s vis=%s alpha=%.1f lvl=%s",
                name, r(f:GetWidth()), r(f:GetHeight()), r(f:GetTop()), r(f:GetBottom()), r(f:GetLeft()),
                tostring(f:IsShown()), tostring(f:IsVisible()), f:GetEffectiveAlpha(), tostring(f:GetFrameLevel())))
        end
        GuildOS:Print(string.format("filter=%s search=[%s] sub=%s sort=%s lastError=%s", tostring(filter), tostring(search),
            tostring(parent.activeSub), tostring(sortMode), tostring(Market.lastError)))
        box("panel", parent); box("scroll", scroll); box("content", content)
        GuildOS:Print("rows built: " .. #rows .. ", scroll offset " .. r(scroll:GetVerticalScroll()) .. "/" .. r(scroll:GetVerticalScrollRange()))
        for i = 1, math.min(3, #rows) do
            local row = rows[i]
            box("row" .. i, row)
            GuildOS:Print("  title=[" .. tostring(row.title:GetText()) .. "] meta=[" .. tostring(row.meta:GetText()) .. "]")
            box("  title fs", row.title)
        end
        local g = Market.G()
        local n = 0
        for _ in pairs(g and g.offers or {}) do n = n + 1 end
        GuildOS:Print("offers in data: " .. n .. ", tab " .. tostring(parent.activeSub))
    end

    ------------------------------------------------------------------
    -- Sub-tabs: select, deep links, the rest
    ------------------------------------------------------------------
    local function selectSub(key)
        parent.activeSub = key == "seek" and "seek" or "offer"
        for k, btn in pairs(subTabs) do btn:SetActive(k == parent.activeSub) end
        if parent.activeSub == "offer" and filter == "forme" then filter = "all" end
        paintFilters()
        dd:Hide()
        scroll:SetVerticalScroll(0)
        saveView()
        GuildOS:SafeCall(refresh)
    end
    parent.SelectSub = selectSub

    for _, t in ipairs({ { key = "offer", label = tabNames.offer }, { key = "seek", label = tabNames.seek } }) do
        local btn = UI:CreateTab(bar, t.label, TAB_MIN_W, true)
        btn:SetWidth(math.max(TAB_MIN_W, math.ceil(btn.label:GetStringWidth()) + TAB_PAD))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        subTabs[t.key] = btn
        subList[#subList + 1] = btn
    end
    UI:FlowBar(bar, subList, { gap = 4, rowGap = 4, rowH = TAB_H })

    parent:SetScript("OnShow", function()
        -- a quantity is always a number: an empty box shows one again when the tab is opened
        if qtyBox:GetText() == "" then qtyBox:SetText("1") end
        selectSub(parent.activeSub or "offer")
    end)
    local since = 0
    parent:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < REPAINT_EVERY then return end
        since = 0
        GuildOS:SafeCall(refresh)
    end)

    -- item names arrive after the client has them: repaint once they do (debounced)
    local itemEv = CreateFrame("Frame")
    itemEv:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    local queued = false
    itemEv:SetScript("OnEvent", function()
        if queued or not parent:IsVisible() then return end
        queued = true
        C_Timer.After(0.5, function() queued = false; GuildOS:SafeCall(refresh) end)
    end)

    UI:MakeResponsive(parent, function(_, w)
        bar:SetWidth(math.max(TAB_MIN_W, w - 20))
        UI:FlowBar(bar, subList, { gap = 4, rowGap = 4, rowH = TAB_H })
        layoutTools()
        GuildOS:SafeCall(refresh)
    end)


    ------------------------------------------------------------------
    -- The tools row (Modules/MarketPlus.lua does the work)
    ------------------------------------------------------------------
    if Plus then
        -- a button as wide as its label needs (a floor keeps the row even)
        local function fit(b, minW)
            b:SetWidth(math.max(minW or 78, math.ceil(b.label:GetStringWidth() or 60) + 26))
        end
        local function tool(label, width, fn, show)
            local b = UI:CreateButton(toolsRow, label, width, BTN_H)
            b:SetScript("OnClick", function(self) GuildOS:SafeCall(fn, self) end)
            b.show = show
            fit(b, width and math.min(width, 96) or 78)
            toolBtns[#toolBtns + 1] = b
            return b
        end
        local function spacer()
            local f = CreateFrame("Frame", nil, toolsRow)
            f:SetSize(14, BTN_H)
            f.isSpacer = true
            toolBtns[#toolBtns + 1] = f
        end
        local function isService() return not (picked and itemBox:GetText() == picked.text) end

        -- the form as an entry, and an entry back into the form
        local function getForm()
            local still = picked and itemBox:GetText() == picked.text
            local text = strtrim(itemBox:GetText() or "")
            if still then text = text:match("|h%[(.-)%]|h") or text end
            return { txt = text, it = still and picked.id or nil, n = tonumber(qtyBox:GetText()) or 1,
                pr = strtrim(priceBox:GetText() or ""), note = strtrim(noteBox:GetText() or ""), tm = terms > 0 and terms or nil }
        end
        local termsBtn
        local function paintTerms()
            local name = terms > 0 and Plus.TERMS[terms] or L["none"]
            termsBtn.label:SetText(L["Terms: %s"]:format(name))
            termsBtn:SetWidth(math.max(120, math.ceil(termsBtn.label:GetStringWidth() or 90) + 26))
        end
        local function setForm(e)
            local want = e.seek and "seek" or "offer"
            if parent.activeSub ~= want then parent.SelectSub(want) end
            itemBox.quiet = true
            itemBox:SetText(e.txt or "")
            itemBox.quiet = nil
            picked = e.it and { id = e.it, text = e.txt or "" } or nil
            qtyBox:SetText(tostring(e.n or 1))
            priceBox:SetText(e.pr or "")
            noteBox:SetText(e.note or "")
            terms = (not e.it and e.tm) or 0
            paintTerms()
            itemBox:ClearFocus()
            dd:Hide()
            say("")
        end
        local function entryName(e)
            return (e.seek and (L["Looking for"] .. ": ") or "") .. (e.txt or "?") .. ((e.n and e.n > 1) and (" x" .. e.n) or "")
                .. ((e.pr and e.pr ~= "") and ("  -  " .. e.pr) or "")
        end

        tool(L["Templates"], 84, function(self)
            local list = { { text = L["Post templates"], head = true } }
            for i, e in ipairs(Plus.Templates()) do
                list[#list + 1] = { text = entryName(e), fn = function() setForm(e) end, remove = function() Plus.RemoveTemplate(i) end }
            end
            list[#list + 1] = { text = L["Save the form as a template"], fn = function()
                local form = getForm()
                local ok, why = Plus.SaveTemplate(form, parent.activeSub == "seek")
                if ok then tell(L["Template saved."]) else say(why) end
            end }
            Plus.Menu(self, list, 330)
        end)

        tool(L["Relist"], 70, function(self)
            local h = Plus.History()
            local list = { { text = L["Your recent posts (click to fill the form)"], head = true } }
            if #h == 0 then list[#list + 1] = { text = L["Nothing posted yet."], off = true } end
            for _, e in ipairs(h) do list[#list + 1] = { text = entryName(e), fn = function() setForm(e) end } end
            Plus.Menu(self, list, 330)
        end)

        tool(L["From my bags"], 100, function() Plus.ShowBags(function() GuildOS:SafeCall(refresh) end) end,
            function() return parent.activeSub ~= "seek" end)

        tool(L["Price it"], 76, function()
            local still = picked and itemBox:GetText() == picked.text
            if not still then say(L["Pick an item first: drop it, shift-click it or choose it from the list."]) return end
            local line, info = Plus.PriceLine(picked.id)
            if info.suggest then
                priceBox:SetText(Market.FormatPrice(info.suggest))
                tell(L["Price from the %s. %s"]:format(info.source, line))
            else
                say(L["No price known for it yet. Nobody sold it here and no auction addon has it."])
            end
        end, function() return not isService() end)

        termsBtn = tool("", 176, function()
            terms = (terms + 1) % (#Plus.TERMS + 1)
            paintTerms()
            if terms > 0 then tell(L["Terms show on the post when it is a service."]) end
        end, function() return strtrim(itemBox:GetText() or "") ~= "" and isService() end)
        UI:AddTooltip(termsBtn, L["Service terms"], { L["How a service is paid: per item, who brings the materials. Click to cycle."] })
        paintTerms()

        local function cycle(list, cur)
            for i, v in ipairs(list) do if v == cur then return list[i % #list + 1] end end
            return list[1]
        end
        local catKeys = {}
        for _, c in ipairs(Plus.CATS) do catKeys[#catKeys + 1] = c.key end
        local catLabel = {}
        for _, c in ipairs(Plus.CATS) do catLabel[c.key] = c.label end
        local typeBtn, skillBtn, levelBtn
        local function paintViews()
            typeBtn.label:SetText(L[catLabel[view.cat] or "Type: all"])
            skillBtn.label:SetText(Plus.SkillLabel(view.skill))
            levelBtn.label:SetText(L[Plus.LEVEL_LABEL[view.level] or "Level: any"])
            fit(typeBtn, 120); fit(skillBtn, 120); fit(levelBtn, 120)
            if layoutTools then layoutTools() end
            for b, on in pairs({ [typeBtn] = view.cat ~= "all", [skillBtn] = view.skill ~= "all", [levelBtn] = view.level ~= "any" }) do
                local col = on and C.gold or C.text
                b.baseLabelColor = { col.r, col.g, col.b }
                b.label:SetTextColor(col.r, col.g, col.b)
            end
        end
        spacer()
        typeBtn = tool("", 136, function() view.cat = cycle(catKeys, view.cat); paintViews(); saveView(); GuildOS:SafeCall(refresh) end,
            function() return filter ~= "services" end)
        skillBtn = tool("", 150, function() view.skill = cycle(Plus.SkillKeys(), view.skill); paintViews(); saveView(); GuildOS:SafeCall(refresh) end,
            function() return filter ~= "items" end)
        levelBtn = tool("", 136, function() view.level = cycle(Plus.LEVELS, view.level); paintViews(); saveView(); GuildOS:SafeCall(refresh) end,
            function() return filter ~= "services" end)
        UI:AddTooltip(levelBtn, L["Level"], { L["Hide items you cannot use yet: by the item's required level."] })
        paintViews()

        spacer()
        tool(L["Saved searches"], 110, function(self)
            local list = { { text = L["Saved searches (they alert you)"], head = true } }
            for i, q in ipairs(Plus.Saved()) do
                list[#list + 1] = { text = q, fn = function() setSearch(q) end, remove = function() Plus.RemoveSaved(i) end }
            end
            list[#list + 1] = { text = L["Save the current search"], fn = function()
                local ok, why = Plus.SaveSearch(search)
                if ok then tell(L["Saved. You get a chat line and a sound when a post matches it."]) else say(why) end
            end }
            Plus.Menu(self, list, 300)
        end)

        tool(L["Sales"], 70, function() Plus.ShowHistory() end)
        tool(L["Summary"], 76, function() GuildOS:ShowExportPopup(L["Marketplace summary"], Plus.Digest(), 400) end)

        tool(L["Options"], 76, function(self)
            local p = Market.Prefs()
            local list = { { text = L["Marketplace options"], head = true } }
            list[#list + 1] = { text = L["Whispers say what zone I am in"], check = p.whisperZone ~= false,
                fn = function() p.whisperZone = not (p.whisperZone ~= false) end }
            list[#list + 1] = { text = L["Show posts from members away 14+ days"], check = p.staleShow == true,
                fn = function() p.staleShow = not p.staleShow; GuildOS:SafeCall(refresh) end }
            list[#list + 1] = { text = (p.meet and p.meet ~= "") and (L["Meeting spot: %s"]:format(p.meet)) or L["Set a meeting spot for whispers..."],
                fn = function()
                    Plus.Prompt(L["Meeting spot"], L["Added to your whispers: I can meet at ... Leave empty to clear."], p.meet or "",
                        function(t) p.meet = t ~= "" and t or nil end, 60)
                end }
            if GuildOS:IsOfficer() then
                list[#list + 1] = { text = L["Officers"], head = true }
                list[#list + 1] = { text = L["Post limits per rank (listed in chat)"], fn = function() Plus.Command("cap list") end }
                list[#list + 1] = { text = L["Do-not-trade: add a member..."], fn = function()
                    Plus.Prompt(L["Do not trade"], L["Name and a reason, like: Bob scammed a trade"], "", function(t)
                        local who, why = t:match("^(%S+)%s*(.-)$")
                        if who then Plus.SetDNT(who, why) end
                    end, 80)
                end }
            end
            list[#list + 1] = { text = L["Do-not-trade list (listed in chat)"], fn = function() Plus.Command("dnt") end }
            Plus.Menu(self, list, 320)
        end)
    end

    selectSub(parent.activeSub)
end

----------------------------------------------------------------------
-- The art version (OutlawOS look): one page. The form on top with an Offer / Request switch, the
-- service chips, the rail (search, filters, type, service, level, sort, saved searches, notify), the
-- tools, and the two lists side by side with pages: Offering and Looking for.
----------------------------------------------------------------------
function GuildOS:CreateMarketPanelArt(parent)
    local Art, Plus = GuildOS.Art, Market.Plus
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, ROW = 38, RAIL = 224, DOT = "  \194\183  " }
    local saved = (GuildOS.db and GuildOS.db.marketView) or {}
    local S = {
        filter = isFilter(saved.filter) and saved.filter or "all",
        sort = isSort(saved.sort) and saved.sort or "new",
        search = "", terms = 0,
        view = { cat = saved.cat or "all", skill = saved.skill or "all", level = saved.level or "any" },
        expanded = {}, page = { offer = 1, seek = 1 },
    }
    parent.activeSub = saved.sub == "seek" and "seek" or "offer"
    local W, H = {}, {}
    local refresh

    local function saveView()
        if GuildOS.db then
            GuildOS.db.marketView = { sub = parent.activeSub, filter = S.filter, sort = S.sort,
                cat = S.view.cat, skill = S.view.skill, level = S.view.level }
        end
    end
    function H.T(p, size, col, kind, justify)
        local f = p:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(f, size, "", kind) else Art.RefFont(f, size) end
        if col then f:SetTextColor(col[1], col[2], col[3]) end
        f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
        f:SetShadowOffset(1, -1); f:SetShadowColor(0, 0, 0, 0.9)
        return f
    end
    function H.btn(p, w, h, tex, label, size, col)
        local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 15, col or K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 70, math.ceil(self.label:GetStringWidth() or 50) + 28)) end
        return b
    end
    function H.tip(f, title, body)
        f:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        f:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    function H.input(p, h, hintText, insetL, size)
        local b = CreateFrame("EditBox", nil, p); b:SetHeight(h); b:SetAutoFocus(false)
        b:SetTextInsets(insetL or 10, 8, 0, 0)
        local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("tv_input")); bg:SetAllPoints()
        Art.RefFont(b, size or 15); b:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        b.hint = H.T(b, size or 15, K.SOFT); b.hint:SetPoint("LEFT", (insetL or 10) + 2, 0); b.hint:SetText(hintText or "")
        b:HookScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
        b:SetScript("OnEscapePressed", b.ClearFocus)
        return b
    end
    function H.cap(p, text) local f = H.T(p, 13, K.SOFT); f:SetText(text); return f end
    -- "Type: weapons" reads as "Weapons" under its own caption
    function H.value(text)
        text = tostring(text or ""):match(":%s*(.+)$") or tostring(text or "")
        return (text:gsub("^%l", string.upper))
    end
    function H.check(p, label)
        local b = CreateFrame("Button", nil, p); b:SetSize(150, 24)
        b.box = b:CreateTexture(nil, "ARTWORK"); b.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up"); b.box:SetSize(24, 24); b.box:SetPoint("LEFT")
        b.tick = b:CreateTexture(nil, "OVERLAY"); b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); b.tick:SetSize(24, 24); b.tick:SetPoint("LEFT")
        b.label = H.T(b, 16, K.IVORY); b.label:SetPoint("LEFT", 30, 0); b.label:SetText(label)
        function b:SetChecked(on) self.tick:SetShown(on and true or false) end
        return b
    end

    ------------------------------------------------------------------ the form
    local top = Art.Ornate(parent, 24); top:SetPoint("TOPLEFT", 12, -8); top:SetPoint("TOPRIGHT", -12, -8); top:SetHeight(68)
    W.top = top
    W.offerB = H.btn(top, 100, 40, "ld_btn_gold", L["Offer"], 17); W.offerB:SetPoint("LEFT", 14, 0)
    W.reqB = H.btn(top, 100, 40, "ld_btn_dark", L["Request"], 17); W.reqB:SetPoint("LEFT", W.offerB, "RIGHT", 4, 0)
    H.tip(W.offerB, L["Offer"], L["Post puts up an item you sell or a service you do."])
    H.tip(W.reqB, L["Request"], L["Post asks the guild for an item or a service. Crafters and anyone who has it get a popup."])
    W.item = H.input(top, 40, L["Item, link or service..."], 12, 16)
    W.item:SetPoint("LEFT", W.reqB, "RIGHT", 14, 0); W.item:SetMaxLetters(100)
    W.post = H.btn(top, 116, 40, "ld_btn_gold", L["Post"], 19); W.post:SetPoint("RIGHT", -14, 0)
    W.qty = H.input(top, 26, "", 4, 14); W.qty:SetWidth(64); W.qty:SetMaxLetters(4); W.qty:SetNumeric(true); W.qty:SetJustifyH("CENTER")
    W.qty:SetPoint("BOTTOMLEFT", W.item, "BOTTOMRIGHT", 18, 0); W.qty:SetText("1")
    W.price = H.input(top, 26, "5g 20s", 10, 14); W.price:SetWidth(140); W.price:SetMaxLetters(30)
    W.price:SetPoint("LEFT", W.qty, "RIGHT", 14, 0)
    W.note = H.input(top, 26, "", 10, 14); W.note:SetMaxLetters(150)
    W.note:SetPoint("LEFT", W.price, "RIGHT", 14, 0); W.note:SetPoint("RIGHT", W.post, "LEFT", -14, 0)
    W.qtyCap = H.cap(top, L["Qty"]); W.qtyCap:SetPoint("BOTTOMLEFT", W.qty, "TOPLEFT", 2, 3)
    W.priceCap = H.cap(top, L["Price (optional)"]); W.priceCap:SetPoint("BOTTOMLEFT", W.price, "TOPLEFT", 2, 3)
    W.noteCap = H.cap(top, L["Note (optional)"]); W.noteCap:SetPoint("BOTTOMLEFT", W.note, "TOPLEFT", 2, 3)
    H.tip(W.price, L["Price"], L["Gold, silver, copper: 5g 20s 3c. A plain number is gold."])
    top:SetScript("OnSizeChanged", function(self)
        local w = self:GetWidth() or 0
        if w > 0 then W.item:SetWidth(math.max(200, math.floor(w * 0.30))) end
    end)

    ------------------------------------------------------------------ the rail
    local rail = Art.Ornate(parent, 26)
    rail:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); rail:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 12, 10); rail:SetWidth(K.RAIL)
    W.rail = rail
    function H.head(text, y)
        local t = H.T(rail, 16, K.GOLD, "caps"); t:SetPoint("TOPLEFT", 16, -y); t:SetText(text)
        local ln = rail:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.6); ln:SetHeight(1)
        ln:SetPoint("TOPLEFT", 14, -(y + 22)); ln:SetPoint("TOPRIGHT", -14, -(y + 22))
        return t
    end
    W.search = H.input(rail, 32, L["Search..."], 34, 15)
    W.search:SetPoint("TOPLEFT", 14, -14); W.search:SetPoint("TOPRIGHT", -14, -14); W.search:SetMaxLetters(60)
    local mag = W.search:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    mag:SetSize(16, 16); mag:SetPoint("LEFT", 11, -1); mag:SetVertexColor(0.98, 0.80, 0.42)
    H.tip(W.search, L["Search"], L["The name, the note or who posted it. Escape clears it."])

    H.head(L["Filters"], 54)
    W.filters = {}
    local fw = math.floor((K.RAIL - 36) / 2)
    for i, f in ipairs(FILTERS) do
        local b = H.btn(rail, fw, 26, "cr_tab_off", L[f.label], 14)
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        b:SetPoint("TOPLEFT", 14 + col * (fw + 8), -(84 + rowN * 30))
        b.key = f.key
        b:SetScript("OnClick", function()
            S.filter = f.key; S.page.offer, S.page.seek = 1, 1
            saveView(); refresh()
        end)
        W.filters[#W.filters + 1] = b
    end
    H.tip(W.filters[2], L["For me"], L["Requests you can fill: you have the item, or you can do the service."])
    H.tip(W.filters[6], L["Muted"], L["The members you muted and the items whose popups you turned off. Right-click one to unmute it."])

    -- type, service, level, sort: a caption and a cycling button each
    function H.cycler(label, y)
        local c = H.T(rail, 15, K.IVORY); c:SetPoint("TOPLEFT", 18, -(y + 5)); c:SetText(label)
        local b = H.btn(rail, 120, 26, "ld_btn_dark", "", 14)
        b:SetPoint("TOPLEFT", 84, -y); b:SetPoint("RIGHT", rail, "RIGHT", -14, 0)
        b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 10, 0); b.label:SetJustifyH("LEFT")
        local ar = b:CreateTexture(nil, "ARTWORK"); ar:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); ar:SetSize(14, 14); ar:SetPoint("RIGHT", -8, -3)
        b.caption = c
        return b
    end
    function H.cycle(list, cur)
        for i, v in ipairs(list) do if v == cur then return list[i % #list + 1] end end
        return list[1]
    end
    local y0 = 180
    if Plus then
        local catKeys, catLabel = {}, {}
        for _, c in ipairs(Plus.CATS) do catKeys[#catKeys + 1] = c.key; catLabel[c.key] = c.label end
        S.catKeys, S.catLabel = catKeys, catLabel
        W.typeB = H.cycler(L["Type"], y0)
        W.skillB = H.cycler(L["Service"], y0 + 30)
        W.levelB = H.cycler(L["Level"], y0 + 60)
        W.typeB:SetScript("OnClick", function() S.view.cat = H.cycle(catKeys, S.view.cat); saveView(); refresh() end)
        W.skillB:SetScript("OnClick", function() S.view.skill = H.cycle(Plus.SkillKeys(), S.view.skill); saveView(); refresh() end)
        W.levelB:SetScript("OnClick", function() S.view.level = H.cycle(Plus.LEVELS, S.view.level); saveView(); refresh() end)
        H.tip(W.typeB, L["Type"], L["Items of one kind. Click to cycle."])
        H.tip(W.skillB, L["Service"], L["Services of one kind. Click to cycle."])
        H.tip(W.levelB, L["Level"], L["Hide items you cannot use yet: by the item's required level."])
        y0 = y0 + 90
    end
    W.sortB = H.cycler(L["Sort by"], y0)
    W.sortB.caption:SetText(L["Sort"])
    W.sortB:SetScript("OnClick", function() S.sort = H.cycle(SORTS, S.sort); saveView(); refresh() end)
    y0 = y0 + 40

    W.saved = {}
    if Plus then
        H.head(L["Saved Searches"], y0)
        S.savedY = y0 + 30
        for i = 1, 6 do
            local b = CreateFrame("Button", nil, rail); b:SetHeight(26)
            b:SetPoint("TOPLEFT", 14, -(S.savedY + (i - 1) * 28)); b:SetPoint("RIGHT", rail, "RIGHT", -14, 0)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.92, 0.75, 0.08); hl:SetAllPoints()
            b.star = b:CreateTexture(nil, "ARTWORK"); b.star:SetTexture("Interface\\COMMON\\ReputationStar")
            b.star:SetTexCoord(0, 0.5, 0, 0.5); b.star:SetSize(18, 18); b.star:SetPoint("LEFT", 2, 0)
            b.label = H.T(b, 15, K.IVORY); b.label:SetPoint("LEFT", 26, 0); b.label:SetPoint("RIGHT", -4, 0)
            b:Hide()
            W.saved[i] = b
        end
    end

    W.notify = H.check(rail, L["Notify me"]); W.notify:SetPoint("BOTTOMLEFT", 18, 44)
    W.popup = H.check(rail, L["Popup"]); W.popup:SetPoint("BOTTOMLEFT", 18, 16)
    H.tip(W.notify, L["Notify me"], L["Say it in chat when someone posts here, and play a sound."])
    H.tip(W.popup, L["Popup"], L["Show a small popup for a new post. Closes by itself."])
    W.notify:SetScript("OnClick", function()
        local p = Market.Prefs()
        local on = not (p.notifyOffers ~= false or p.notifyRequests ~= false)
        p.notifyOffers, p.notifyRequests = on, on
        refresh()
    end)
    W.popup:SetScript("OnClick", function() local p = Market.Prefs(); p.popup = not (p.popup ~= false); refresh() end)

    ------------------------------------------------------------------ chips, tools, the message line
    W.chips = CreateFrame("Frame", nil, parent)
    W.chips:SetPoint("TOPLEFT", rail, "TOPRIGHT", 10, -2); W.chips:SetPoint("RIGHT", top, "RIGHT", 0, 0); W.chips:SetHeight(34)
    local cx = 0
    for _, s in ipairs(Market.SERVICES) do
        local b = H.btn(W.chips, 160, 34, "cr_tab_off", Market.ServiceName(s), 15)
        b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 38, 0)
        local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetTexture(s.icon); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92); ic:SetSize(22, 22); ic:SetPoint("LEFT", 9, 0)
        b:SetPoint("LEFT", cx, 0)
        b:SetWidth(math.max(140, math.ceil(b.label:GetStringWidth() or 90) + 56))
        cx = cx + b:GetWidth() + 6
        b:SetScript("OnClick", function()
            S.picked = nil
            W.item.quiet = true; W.item:SetText(Market.ServiceName(s)); W.item.quiet = nil
            W.item:ClearFocus(); W.price:SetFocus()
            H.say(""); refresh()
        end)
        H.tip(b, Market.ServiceName(s), L["Puts this service in the form. Offer: you do it. Request: you need it."])
    end

    W.tools = CreateFrame("Frame", nil, parent)
    W.tools:SetPoint("TOPLEFT", W.chips, "BOTTOMLEFT", 0, -6); W.tools:SetPoint("RIGHT", top, "RIGHT", 0, 0); W.tools:SetHeight(28)
    W.msg = H.T(W.tools, 14, K.SOFT); W.msg:SetPoint("LEFT", 2, 0); W.msg:SetWordWrap(true); W.msg:SetHeight(28)
    W.toolList = {}

    function H.showMsg(m, col)
        col = col or K.SOFT
        W.msg:SetTextColor(col[1], col[2], col[3]); W.msg:SetText(m or "")
    end
    function H.say(m) H.showMsg(m, { 1, 0.55, 0.25 }) end
    function H.tell(m) H.showMsg(m, K.SOFT) end

    ------------------------------------------------------------------ the two lists
    function H.card(key, title, icon)
        local c = Art.Ornate(parent, 28)
        local band = c:CreateTexture(nil, "ARTWORK"); band:SetTexture(Art.Tex("cr_head"))
        band:SetPoint("TOPLEFT", 6, -6); band:SetPoint("TOPRIGHT", -6, -6); band:SetHeight(34)
        local ic = c:CreateTexture(nil, "OVERLAY"); ic:SetTexture(icon); ic:SetSize(22, 22); ic:SetPoint("LEFT", band, "LEFT", 12, 0)
        c.title = H.T(c, 19, K.HEAD, "caps"); c.title:SetPoint("LEFT", ic, "RIGHT", 8, 0); c.title:SetText(title)
        c.area = CreateFrame("Frame", nil, c); c.area:SetPoint("TOPLEFT", 12, -46); c.area:SetPoint("BOTTOMRIGHT", -12, 42)
        c.area:EnableMouseWheel(true)
        c.area:SetScript("OnMouseWheel", function(_, d) S.page[key] = math.max(1, S.page[key] - d); refresh() end)
        c.showing = H.T(c, 14, K.SOFT); c.showing:SetPoint("BOTTOMLEFT", 20, 15)
        c.empty = H.T(c.area, 16, K.SOFT, nil, "CENTER"); c.empty:SetPoint("TOPLEFT", 20, -30); c.empty:SetPoint("TOPRIGHT", -20, -30)
        c.empty:SetWordWrap(true)
        c.emptyB = H.btn(c.area, 170, 30, "ld_btn_dark", "", 15); c.emptyB:SetPoint("TOP", c.empty, "BOTTOM", 0, -12); c.emptyB:Hide()
        c.rows, c.pager, c.key = {}, {}, key
        -- the pager: «, up to five pages, »
        for i = 1, 7 do
            local b = H.btn(c, 30, 26, i == 1 and "ld_btn_clear" or (i == 7 and "ld_btn_clear" or "ld_btn_dark"), "", 14)
            b:Hide(); c.pager[i] = b
        end
        return c
    end
    W.offer = H.card("offer", L["Offering"], "Interface\\Icons\\INV_Misc_Coin_01")
    W.seek = H.card("seek", L["Looking for"], "Interface\\Icons\\INV_Misc_Spyglass_03")
    W.offer:SetPoint("TOPLEFT", W.tools, "BOTTOMLEFT", 0, -8); W.offer:SetPoint("BOTTOM", parent, "BOTTOM", 0, 10)
    W.seek:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -(8 + 2 + 34 + 6 + 28 + 8)); W.seek:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 10)
    W.seek:SetPoint("LEFT", W.offer, "RIGHT", 10, 0)
    function H.splitCards()
        local w = (parent:GetWidth() or 0) - 12 - K.RAIL - 10 - 12 - 10
        if w > 0 then W.offer:SetWidth(math.floor(w / 2)) end
    end
    parent:HookScript("OnSizeChanged", H.splitCards)

    ------------------------------------------------------------------ the form's work
    function H.readPrice()
        local t = strtrim(W.price:GetText() or "")
        if t == "" then W.priceCap:SetText(L["Price (optional)"]); W.priceCap:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]) return end
        local cu = Market.ParsePrice(t)
        if cu then
            W.priceCap:SetText(L["Reads as %s"]:format(Market.FormatPrice(cu)))
            W.priceCap:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            W.priceCap:SetText(L["Not a price"]); W.priceCap:SetTextColor(1, 0.55, 0.25)
        end
    end
    W.price:HookScript("OnTextChanged", function(_, user) H.readPrice(); if user then H.say("") end end)
    W.qty:HookScript("OnTextChanged", function(_, user) if user then H.say("") end end)
    W.note:HookScript("OnTextChanged", function(_, user) if user then H.say("") end end)

    function H.still() return S.picked and W.item:GetText() == S.picked.text end
    function H.SetItem(id, link, recipe)
        local name, l = GuildOS.Compat.GetItemInfo(id)
        link = link or l
        local previous = S.picked
        S.picked = { id = id, text = link or name or ("item:" .. id), recipe = recipe }
        if recipe and previous and previous.bagQuantity == W.qty:GetText() then
            W.qty:SetText("1")
        end
        W.item.quiet = true; W.item:SetText(S.picked.text); W.item.quiet = nil
        W.item:ClearFocus(); W.price:SetFocus()
        if Plus then
            local cnt = not recipe and GetItemCount and GetItemCount(id) or 0
            local q = strtrim(W.qty:GetText() or "")
            if parent.activeSub ~= "seek" and cnt > 1 and (q == "" or q == "1") then
                S.picked.bagQuantity = tostring(math.min(cnt, 1000))
                W.qty:SetText(S.picked.bagQuantity)
            end
            local line, info = Plus.PriceLine(id)
            if line ~= "" then
                H.tell(line .. (info.suggest and ("   |cffd9a84f" .. L["Price it: %s"]:format(Market.FormatPrice(info.suggest)) .. "|r") or ""))
            end
        end
        if H.layoutTools then H.layoutTools() end
    end
    function H.TakeCursor()
        local kind, id, link = GetCursorInfo()
        if kind ~= "item" or not id then return false end
        ClearCursor(); H.SetItem(id, link)
        return true
    end
    W.item:SetScript("OnReceiveDrag", H.TakeCursor)
    W.item:HookScript("OnMouseUp", function() H.TakeCursor() end)

    -- the suggestion list under the item field
    local dd = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    dd:SetFrameStrata("DIALOG"); dd:SetWidth(300)
    dd:SetPoint("TOPLEFT", W.item, "BOTTOMLEFT", 0, -2)
    dd:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    dd:SetBackdropColor(0.02, 0.05, 0.09, 0.98); dd:SetBackdropBorderColor(0.75, 0.58, 0.32, 1)
    dd:SetFrameLevel(60); dd:Hide()
    W.dd, W.ddRows = dd, {}
    for i = 1, SUGGEST_ROWS do
        local b = CreateFrame("Button", nil, dd); b:SetHeight(22)
        b:SetPoint("TOPLEFT", 6, -5 - (i - 1) * 23); b:SetPoint("RIGHT", dd, "RIGHT", -6, 0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.92, 0.75, 0.10); hl:SetAllPoints()
        b.label = H.T(b, 14, K.IVORY); b.label:SetPoint("LEFT", 6, 0); b.label:SetPoint("RIGHT", -6, 0)
        b:Hide(); W.ddRows[i] = b
    end
    function H.pick(s)
        dd:Hide()
        if s.it then H.SetItem(s.it, nil)
        else
            S.picked = nil
            W.item.quiet = true; W.item:SetText(s.name); W.item.quiet = nil
            W.item:ClearFocus(); W.price:SetFocus()
            if H.layoutTools then H.layoutTools() end
        end
    end
    function H.suggest()
        local text = strtrim(W.item:GetText() or "")
        if H.still() or #text < 3 or not W.item:HasFocus() then dd:Hide() return end
        local list = Market.Suggest(text, SUGGEST_ROWS)
        if #list == 0 then dd:Hide() return end
        dd:SetWidth(W.item:GetWidth() or 300)
        for i, b in ipairs(W.ddRows) do
            local s = list[i]
            if s then
                local tail = (s.crafters and s.crafters > 0) and ("  |cff40ff40" .. L["%d can make it"]:format(s.crafters) .. "|r") or ""
                b.label:SetText(s.name .. tail)
                b:SetScript("OnClick", function() H.pick(s) end)
                b:Show()
            else b:Hide() end
        end
        dd:SetHeight(#list * 23 + 10); dd:Show()
    end
    W.item:HookScript("OnTextChanged", function(self, user)
        if self.quiet then return end
        if user then S.picked = nil; H.say(""); if H.layoutTools then H.layoutTools() end end
        H.suggest()
    end)
    W.item:HookScript("OnEditFocusGained", H.suggest)
    W.item:HookScript("OnEditFocusLost", function()
        C_Timer.After(0.2, function() if not dd:IsMouseOver() then dd:Hide() end end)
    end)

    Market.takeLink = function(link) TakeLink(link, parent, W.item, H.SetItem) end
    Market.HookLinks()

    function H.endEdit()
        S.editing = nil
        W.post.label:SetText(L["Post"]); W.price:SetText(""); H.say("")
    end
    startPriceEdit = function(o)
        if not o or o.by ~= Me() then return end
        S.editing = o
        W.post.label:SetText(L["Save"])
        W.price:SetText(o.pr or ""); W.price:SetFocus()
        H.say(L["Changing the price of %s. Enter saves, Escape cancels."]:format(Market.Label(o)))
    end
    W.price:HookScript("OnEscapePressed", function() if S.editing then H.endEdit() end end)

    function H.Post()
        dd:Hide()
        if S.editing then
            local o, why = Market.SetPrice(S.editing, W.price:GetText())
            if not o then H.say(why) return end
            H.endEdit(); W.price:ClearFocus()
            return
        end
        local still = H.still()
        local o, why = Market.Create(W.item:GetText(), W.qty:GetText(), W.price:GetText(), W.note:GetText(),
            still and S.picked.id or nil, parent.activeSub == "seek", {
                tm = (not still and S.terms > 0) and S.terms or nil,
                recipe = still and S.picked.recipe,
            })
        if not o then H.say(why) return end
        W.qty:SetText("1"); W.price:SetText(""); W.note:SetText("")
        W.item:ClearFocus(); W.price:ClearFocus(); W.note:ClearFocus(); W.qty:ClearFocus()
        H.tell(parent.activeSub == "seek" and L["Asked the guild."] or L["Posted."])
    end
    W.post:SetScript("OnClick", H.Post)
    W.qty:SetScript("OnEnterPressed", H.Post)
    W.price:SetScript("OnEnterPressed", H.Post)
    W.note:SetScript("OnEnterPressed", H.Post)
    W.item:SetScript("OnEnterPressed", function() W.price:SetFocus() end)
    W.item:SetScript("OnTabPressed", function() W.qty:SetFocus() end)
    W.qty:SetScript("OnTabPressed", function() W.price:SetFocus() end)
    W.price:SetScript("OnTabPressed", function() W.note:SetFocus() end)
    W.note:SetScript("OnTabPressed", function() W.item:SetFocus() end)

    function H.setMode(key)
        parent.activeSub = key == "seek" and "seek" or "offer"
        local seek = parent.activeSub == "seek"
        W.offerB:SetFace(seek and "ld_btn_dark" or "ld_btn_gold")
        W.reqB:SetFace(seek and "ld_btn_gold" or "ld_btn_dark")
        W.post.label:SetText(S.editing and L["Save"] or (seek and L["Ask"] or L["Post"]))
        dd:Hide()
        saveView()
        if H.layoutTools then H.layoutTools() end
    end
    parent.SelectSub = H.setMode
    W.offerB:SetScript("OnClick", function() H.setMode("offer") end)
    W.reqB:SetScript("OnClick", function() H.setMode("seek") end)

    -- search
    function H.setSearch(text)
        W.search:SetText(text or "")
        S.search = strtrim(text or ""):lower()
        S.page.offer, S.page.seek = 1, 1
        refresh()
    end
    W.search:HookScript("OnTextChanged", function(self, user)
        S.search = strtrim(self:GetText() or ""):lower()
        if user then S.page.offer, S.page.seek = 1, 1; refresh() end
    end)
    W.search:SetScript("OnEscapePressed", function(self) H.setSearch(""); self:ClearFocus() end)
    W.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    ------------------------------------------------------------------ tools
    function H.tool(label, fn, show, tipText)
        local b = H.btn(W.tools, 90, 28, "ld_btn_dark", label, 14)
        b:SetScript("OnClick", function(self) GuildOS:SafeCall(fn, self) end)
        b.show = show
        if tipText then H.tip(b, label, tipText) end
        W.toolList[#W.toolList + 1] = b
        return b
    end
    H.layoutTools = function()
        local prev
        for i = #W.toolList, 1, -1 do
            local b = W.toolList[i]
            local on = (not b.show) or b.show()
            b:SetShown(on)
            if on then
                b:Fit(70)
                b:ClearAllPoints()
                if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("RIGHT", W.tools, "RIGHT", 0, 0) end
                prev = b
            end
        end
        W.msg:ClearAllPoints(); W.msg:SetPoint("LEFT", W.tools, "LEFT", 2, 0)
        if prev then W.msg:SetPoint("RIGHT", prev, "LEFT", -12, 0) else W.msg:SetPoint("RIGHT", W.tools, "RIGHT", 0, 0) end
    end
    if Plus then
        local function isService() return not H.still() end
        local function getForm()
            local still = H.still()
            local text = strtrim(W.item:GetText() or "")
            if still then text = text:match("|h%[(.-)%]|h") or text end
            return { txt = text, it = still and S.picked.id or nil, n = tonumber(W.qty:GetText()) or 1,
                pr = strtrim(W.price:GetText() or ""), note = strtrim(W.note:GetText() or ""), tm = S.terms > 0 and S.terms or nil }
        end
        local function paintTerms()
            local name = S.terms > 0 and Plus.TERMS[S.terms] or L["none"]
            W.termsB.label:SetText(L["Terms: %s"]:format(name))
        end
        local function setForm(e)
            H.setMode(e.seek and "seek" or "offer")
            W.item.quiet = true; W.item:SetText(e.txt or ""); W.item.quiet = nil
            S.picked = e.it and { id = e.it, text = e.txt or "" } or nil
            W.qty:SetText(tostring(e.n or 1)); W.price:SetText(e.pr or ""); W.note:SetText(e.note or "")
            S.terms = (not e.it and e.tm) or 0
            paintTerms(); W.item:ClearFocus(); dd:Hide(); H.say(""); H.layoutTools()
        end
        local function entryName(e)
            return (e.seek and (L["Looking for"] .. ": ") or "") .. (e.txt or "?") .. ((e.n and e.n > 1) and (" x" .. e.n) or "")
                .. ((e.pr and e.pr ~= "") and ("  -  " .. e.pr) or "")
        end
        H.tool(L["Templates"], function(self)
            local list = { { text = L["Post templates"], head = true } }
            for i, e in ipairs(Plus.Templates()) do
                list[#list + 1] = { text = entryName(e), fn = function() setForm(e) end, remove = function() Plus.RemoveTemplate(i) end }
            end
            list[#list + 1] = { text = L["Save the form as a template"], fn = function()
                local ok, why = Plus.SaveTemplate(getForm(), parent.activeSub == "seek")
                if ok then H.tell(L["Template saved."]) else H.say(why) end
            end }
            Plus.Menu(self, list, 330)
        end, nil, L["Posts you saved, to fill the form in one click."])
        H.tool(L["Relist"], function(self)
            local h = Plus.History()
            local list = { { text = L["Your recent posts (click to fill the form)"], head = true } }
            if #h == 0 then list[#list + 1] = { text = L["Nothing posted yet."], off = true } end
            for _, e in ipairs(h) do list[#list + 1] = { text = entryName(e), fn = function() setForm(e) end } end
            Plus.Menu(self, list, 330)
        end, nil, L["Your recent posts: click one to fill the form."])
        H.tool(L["From my bags"], function() Plus.ShowBags(function() refresh() end) end,
            function() return parent.activeSub ~= "seek" end, L["Pick an item from your bags to put up."])
        H.tool(L["Price it"], function()
            if not H.still() then H.say(L["Pick an item first: drop it, shift-click it or choose it from the list."]) return end
            local line, info = Plus.PriceLine(S.picked.id)
            if info.suggest then
                W.price:SetText(Market.FormatPrice(info.suggest))
                H.tell(L["Price from the %s. %s"]:format(info.source, line))
            else
                H.say(L["No price known for it yet. Nobody sold it here and no auction addon has it."])
            end
        end, function() return not isService() end, L["Fills the price from past sales or an auction addon."])
        W.termsB = H.tool("", function()
            S.terms = (S.terms + 1) % (#Plus.TERMS + 1)
            paintTerms(); H.layoutTools()
            if S.terms > 0 then H.tell(L["Terms show on the post when it is a service."]) end
        end, function() return strtrim(W.item:GetText() or "") ~= "" and isService() end,
            L["How a service is paid: per item, who brings the materials. Click to cycle."])
        paintTerms()
        H.tool(L["Sales"], function() Plus.ShowHistory() end, nil, L["What sold, and to whom."])
        H.tool(L["Summary"], function() GuildOS:ShowExportPopup(L["Marketplace summary"], Plus.Digest(), 400) end, nil,
            L["The whole board as text, to copy."])
        H.tool(L["Options"], function(self)
            local p = Market.Prefs()
            local list = { { text = L["Marketplace options"], head = true } }
            list[#list + 1] = { text = L["Whispers say what zone I am in"], check = p.whisperZone ~= false,
                fn = function() p.whisperZone = not (p.whisperZone ~= false) end }
            list[#list + 1] = { text = L["Show posts from members away 14+ days"], check = p.staleShow == true,
                fn = function() p.staleShow = not p.staleShow; refresh() end }
            list[#list + 1] = { text = (p.meet and p.meet ~= "") and (L["Meeting spot: %s"]:format(p.meet)) or L["Set a meeting spot for whispers..."],
                fn = function()
                    Plus.Prompt(L["Meeting spot"], L["Added to your whispers: I can meet at ... Leave empty to clear."], p.meet or "",
                        function(t) p.meet = t ~= "" and t or nil end, 60)
                end }
            if GuildOS:IsOfficer() then
                list[#list + 1] = { text = L["Officers"], head = true }
                list[#list + 1] = { text = L["Post limits per rank (listed in chat)"], fn = function() Plus.Command("cap list") end }
                list[#list + 1] = { text = L["Do-not-trade: add a member..."], fn = function()
                    Plus.Prompt(L["Do not trade"], L["Name and a reason, like: Bob scammed a trade"], "", function(t)
                        local who, why = t:match("^(%S+)%s*(.-)$")
                        if who then Plus.SetDNT(who, why) end
                    end, 80)
                end }
            end
            list[#list + 1] = { text = L["Do-not-trade list (listed in chat)"], fn = function() Plus.Command("dnt") end }
            Plus.Menu(self, list, 320)
        end)
    end

    ------------------------------------------------------------------ rows
    -- the name in its quality colour, without the brackets; a service in blue
    function H.name(o)
        if o.it then
            local name, _, q = GuildOS.Compat.GetItemInfo(o.it)
            local col = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            return (col and col.hex or "|cffffffff") .. (name or o.txt or "?") .. "|r"
        end
        local s = Market.ServiceOf(o.txt)
        return "|cff80c0ff" .. (s and Market.ServiceName(s) or o.txt or "?") .. "|r"
    end
    function H.price(o)
        if o.prc and o.prc > 0 then return GuildOS.GoldEsc() .. (Market.FormatPrice(o.prc) or o.pr or "") .. "|r" end
        if o.pr then return GuildOS.GoldEsc() .. o.pr .. "|r" end
        return "|cff777777-|r"
    end
    -- the row's one button: Want it / I have it (or what fits), Sold / Got it on my own post; the rest on right-click
    function H.primary(o, me, mine)
        local acts = Actions(o, me, mine)
        if o.by == me then
            local want = Market.IsRequest(o) and L["Got it"] or L["Sold"]
            for _, a in ipairs(acts) do if a[1] == want then return a, acts end end
            return acts[1], acts
        end
        if acts[1] and acts[1][1] == L["Craft it"] and acts[2] then return acts[2], acts end
        return acts[1], acts
    end
    function H.menu(o)
        local me = Me()
        if S.filter == "muted" and Market.IsMuted(o.by) then return Market.ToggleMute(o.by) end
        if S.filter == "muted" and Market.ItemHidden(o) then return Market.ShowItem(o) end
        if not Plus then if o.by ~= me then Market.ToggleMute(o.by) end return end
        local list = { { text = Market.Label(o), head = true } }
        local function add(text, fn) list[#list + 1] = { text = text, fn = fn } end
        if o.by == me then
            add(L["Reserve for a member..."], function()
                Plus.Prompt(L["Reserve for a member"], L["Who may take it? It stays reserved for two days."], Plus.IsReserved(o) and o.rsv or "",
                    function(name)
                        local ok, why = Plus.Reserve(o, name, 2)
                        if not ok then GuildOS:Print(why) end
                    end, 40)
            end)
            if Plus.IsReserved(o) then add(L["Clear the reservation"], function() Plus.ClearReserve(o) end) end
            if Plus.CanPin() then add(o.pin and L["Unpin"] or L["Pin to the top"], function() Plus.TogglePin(o) end) end
            add(L["Change price"], function() startPriceEdit(o) end)
            if Market.Age(o) > Market.OLD_AFTER then add(L["Renew"], function() Market.Renew(o) end) end
            add(Market.IsRequest(o) and L["Got it"] or L["Sold"], function() Market.Sold(o) end)
            add(L["Remove"], function() Market.Remove(o) end)
        else
            local _, mine = Market.WantsOf(o)
            for _, a in ipairs(Actions(o, me, mine)) do add(a[1], function() a[2](o) end) end
            add(Market.IsMuted(o.by) and L["Unmute %s"]:format(Market.Short(o.by) or "?") or L["Mute %s"]:format(Market.Short(o.by) or "?"),
                function() Market.ToggleMute(o.by) end)
        end
        Plus.Menu(nil, list, 240)
    end
    function H.row(c, i)
        if c.rows[i] then return c.rows[i] end
        local r = CreateFrame("Button", nil, c.area); r:SetHeight(K.ROW - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW); r:SetPoint("RIGHT", c.area, "RIGHT", 0, 0)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        r.bg:SetColorTexture(1, 0.95, 0.85, (i % 2 == 0) and 0.035 or 0.0)
        local ln = r:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.22); ln:SetHeight(1)
        ln:SetPoint("BOTTOMLEFT", 0, -1); ln:SetPoint("BOTTOMRIGHT", 0, -1)
        local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.85, 0.55, 0.08); hl:SetAllPoints()
        r.accent = r:CreateTexture(nil, "ARTWORK"); r.accent:SetWidth(3); r.accent:SetPoint("TOPLEFT"); r.accent:SetPoint("BOTTOMLEFT")
        r.ib = r:CreateTexture(nil, "ARTWORK"); r.ib:SetColorTexture(0.75, 0.58, 0.32, 0.8); r.ib:SetSize(30, 30); r.ib:SetPoint("LEFT", 8, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK", nil, 2); r.icon:SetSize(28, 28); r.icon:SetPoint("CENTER", r.ib, "CENTER")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.pin = r:CreateTexture(nil, "OVERLAY"); r.pin:SetTexture("Interface\\COMMON\\ReputationStar"); r.pin:SetTexCoord(0, 0.5, 0, 0.5)
        r.pin:SetSize(14, 14); r.pin:SetPoint("LEFT", r.ib, "RIGHT", 4, 0)
        r.name = H.T(r, 16, K.IVORY); r.name:SetPoint("LEFT", r.ib, "RIGHT", 22, 0)
        r.c2 = H.T(r, 15, K.IVORY, nil, "RIGHT")
        r.c3 = H.T(r, 15, K.IVORY, nil, "LEFT")
        r.c4 = H.T(r, 14, K.IVORY, nil, "LEFT")
        r.act = H.btn(r, 94, 28, "ld_btn_dark", "", 15); r.act:SetPoint("RIGHT", -4, 0)
        r:SetScript("OnClick", function(self, button)
            if self.group and button == "LeftButton" then
                S.expanded[self.group.key] = (not S.expanded[self.group.key]) or nil
                refresh()
            elseif self.offer and button == "RightButton" then
                H.menu(self.offer)
            end
        end)
        r:SetScript("OnEnter", function(self)
            if not (self.group or self.offer) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.group then
                GameTooltip:AddLine(Market.Label(self.group.items[1].o), 1, 1, 1)
                GameTooltip:AddLine(L["Several posts of this. Click to show them one by one."], 0.7, 0.7, 0.7, true)
            else
                Tooltip(GameTooltip, self.offer)
            end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c.rows[i] = r
        return r
    end
    -- the columns, as parts of the list's width
    function H.columns(c, r)
        local w = (c.area:GetWidth() or 500) - 104
        local x0 = 64
        r.name:SetWidth(math.max(60, (c.key == "offer" and 0.38 or 0.44) * w - (r.child and 14 or 0)))
        r.c2:ClearAllPoints(); r.c3:ClearAllPoints(); r.c4:ClearAllPoints()
        if c.key == "offer" then
            r.c2:SetPoint("LEFT", x0 + 0.38 * w - 10, 0); r.c2:SetWidth(0.10 * w)          -- x20
            r.c3:SetPoint("LEFT", x0 + 0.48 * w, 0); r.c3:SetWidth(0.15 * w - 4)           -- price
            r.c4:SetPoint("LEFT", x0 + 0.63 * w, 0); r.c4:SetPoint("RIGHT", r.act, "LEFT", -8, 0) -- who · when
        else
            r.c2:SetPoint("LEFT", x0 + 0.44 * w, 0); r.c2:SetWidth(0.16 * w); r.c2:SetJustifyH("LEFT") -- qty or note
            r.c3:SetPoint("LEFT", x0 + 0.61 * w, 0); r.c3:SetPoint("RIGHT", r.act, "LEFT", -8, 0)       -- who · when
            r.c4:SetPoint("LEFT", r.c3, "LEFT"); r.c4:SetWidth(1)
        end
    end
    function H.paintRow(c, r, item, me)
        r.offer, r.group, r.child = nil, nil, item.child
        r.ib:ClearAllPoints(); r.ib:SetPoint("LEFT", item.child and 22 or 8, 0)
        H.columns(c, r)
        r.c4:SetText("")
        if item.group then
            local grp, first = item.group, item.group.items[1].o
            r.group = grp
            r.icon:SetTexture(Market.Icon(first))
            r.pin:Hide()
            r.accent:SetColorTexture(0.55, 0.55, 0.55, 0.8)
            r.name:SetText((S.expanded[grp.key] and "-  " or "+  ") .. H.name(first) .. "  |cffaaaaaa" .. L["%d posts"]:format(#grp.items) .. "|r")
            local posters, seen = {}, {}
            for _, e in ipairs(grp.items) do
                if not seen[e.o.by] then seen[e.o.by] = true; posters[#posters + 1] = Market.ColorName(e.o.by) end
                if #posters >= 3 then break end
            end
            r.c2:SetText(""); r.c3:SetText(c.key == "offer" and "" or table.concat(posters, ", "))
            if c.key == "offer" then r.c4:SetText(table.concat(posters, ", ")) end
            r.act.label:SetText(S.expanded[grp.key] and L["Close"] or L["Open"]); r.act:SetFace("ld_btn_clear")
            r.act:SetScript("OnClick", function() S.expanded[grp.key] = (not S.expanded[grp.key]) or nil; refresh() end)
            r:SetAlpha(1)
            return
        end
        local e = item.e
        local o = e.o
        r.offer = o
        local seek = Market.IsRequest(o)
        if o.pin then r.accent:SetColorTexture(1, 0.82, 0.2, 1)
        elseif seek then r.accent:SetColorTexture(1, 0.6, 0.2, 0.9)
        else r.accent:SetColorTexture(0.25, 0.75, 0.25, 0.9) end
        r.icon:SetTexture(Market.Icon(o))
        r.pin:SetShown(o.pin and true or false)
        local tag = ""
        if Plus and Plus.IsReserved(o) then tag = "  |cffff9933" .. L["Reserved"] .. "|r" end
        if Market.Age(o) > Market.OLD_AFTER then tag = tag .. "  |cff888888" .. L["old"] .. "|r" end
        if o.rg then tag = tag .. "  |cffd9a84f" .. L["Materials listed"] .. "|r" end
        r.name:SetText(H.name(o) .. tag)
        local who = Market.ColorName(o.by) .. "|cff9a9a9a" .. K.DOT .. GuildOS:TimeAgo(o.c) .. "|r"
        local wants = e.w or {}
        if o.by == me and #wants > 0 then
            who = "|cff40ff40" .. (seek and L["%d have it"] or L["%d want it"]):format(#wants) .. "|r" .. "|cff9a9a9a" .. K.DOT .. GuildOS:TimeAgo(o.c) .. "|r"
        end
        if c.key == "offer" then
            r.c2:SetText(o.it and ("|cffd8d0c0\195\151" .. (o.n or 1) .. "|r") or "|cff80c0ff" .. L["Service"] .. "|r")
            r.c3:SetText(H.price(o))
            r.c4:SetText(who)
        else
            local detail
            if o.it then detail = tostring(o.n or 1) else detail = o.note or "" end
            local have = (o.by ~= me and not e.mine) and Market.Have(o) or 0
            if have > 0 then detail = "|cff40ff40" .. L["You have %d"]:format(have) .. "|r"
            elseif not e.mine and o.by ~= me and Market.SeekForMe(o) then detail = "|cff40ff40" .. L["You can do this"] .. "|r" end
            r.c2:SetText(detail)
            r.c3:SetText(who)
        end
        local a = H.primary(o, me, e.mine)
        if a then
            r.act.label:SetText(a[1])
            r.act:SetFace(o.by == me and "ld_btn_clear" or "ld_btn_dark")
            r.act:SetScript("OnClick", function() GuildOS:SafeCall(a[2], o) end)
            r.act:Show()
        else r.act:Hide() end
        r:SetAlpha(Market.Age(o) > Market.OLD_AFTER and STALE_ALPHA or 1)
    end

    function H.pager(c, page, pages)
        local P = c.pager
        for _, b in ipairs(P) do b:Hide() end
        if pages <= 1 then return end
        local first = math.max(1, math.min(page - 2, pages - 4))
        local last = math.min(pages, first + 4)
        local prev
        local function place(b)
            b:ClearAllPoints()
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) end
            b:Show(); prev = b
        end
        local n = 2 + (last - first + 1)
        local w = n * 30 + (n - 1) * 4
        P[1].label:SetText("\194\171"); place(P[1]); P[1]:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -18 - (w - 30), 10)
        P[1]:SetScript("OnClick", function() S.page[c.key] = math.max(1, page - 1); refresh() end)
        for k = first, last do
            local b = P[2 + (k - first)]
            b.label:SetText(tostring(k))
            b:SetFace(k == page and "ld_btn_gold" or "ld_btn_dark")
            b:SetScript("OnClick", function() S.page[c.key] = k; refresh() end)
            place(b)
        end
        P[7].label:SetText("\194\187"); place(P[7])
        P[7]:SetScript("OnClick", function() S.page[c.key] = math.min(pages, page + 1); refresh() end)
    end

    ------------------------------------------------------------------ painting
    function H.paintRail()
        for _, b in ipairs(W.filters) do
            local on = b.key == S.filter
            b:SetFace(on and "cr_tab_on" or "cr_tab_off")
            local col = on and K.CREAM or K.IVORY
            b.label:SetTextColor(col[1], col[2], col[3])
            if b.key == "mine" then
                local n = Market.MineCount()
                local warn = (n >= Market.CAP and "|cffff4040") or (n >= Market.CAP - NEAR_CAP and "|cffffa040") or ""
                b.label:SetText(L["Mine"] .. "  " .. warn .. n .. "/" .. Market.CAP .. (warn ~= "" and "|r" or ""))
            elseif b.key == "muted" then
                local p, n = Market.Prefs(), 0
                for _ in pairs(p.muted or {}) do n = n + 1 end
                for _ in pairs(p.hideItems or {}) do n = n + 1 end
                b.label:SetText(L["Muted"] .. (n > 0 and ("  " .. n) or ""))
            end
        end
        if Plus then
            W.typeB.label:SetText(H.value(L[S.catLabel[S.view.cat] or "Type: all"]))
            W.skillB.label:SetText(H.value(Plus.SkillLabel(S.view.skill)))
            W.levelB.label:SetText(H.value(L[Plus.LEVEL_LABEL[S.view.level] or "Level: any"]))
            local off = { [W.typeB] = S.filter == "services", [W.skillB] = S.filter == "items", [W.levelB] = S.filter == "services" }
            local set = { [W.typeB] = S.view.cat ~= "all", [W.skillB] = S.view.skill ~= "all", [W.levelB] = S.view.level ~= "any" }
            for b, dim in pairs(off) do
                b:SetAlpha(dim and 0.4 or 1); b.caption:SetAlpha(dim and 0.4 or 1)
                local col = set[b] and K.GOLD or K.IVORY
                b.label:SetTextColor(col[1], col[2], col[3])
            end
            -- saved searches: as many as the rail has room for, and the row that saves the current one
            local list = Plus.Saved()
            local room = math.floor(((rail:GetHeight() or 600) - 84 - S.savedY) / 28)
            room = math.max(1, math.min(#W.saved, room))
            local shown = math.min(#list, room - 1)
            for i, b in ipairs(W.saved) do
                if i <= shown then
                    local q = list[i]
                    b.label:SetText(q); b.label:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); b.star:SetDesaturated(false)
                    b:SetScript("OnClick", function(_, button)
                        if button == "RightButton" then Plus.RemoveSaved(i); refresh() else H.setSearch(q) end
                    end)
                    H.savedTip(b, q)
                    b:Show()
                elseif i == shown + 1 then
                    b.label:SetText(L["Save this search"]); b.label:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]); b.star:SetDesaturated(true)
                    b:SetScript("OnClick", function()
                        local ok, why = Plus.SaveSearch(S.search)
                        if ok then H.tell(L["Saved. You get a chat line and a sound when a post matches it."]) else H.say(why) end
                        refresh()
                    end)
                    H.savedTip(b, nil)
                    b:Show()
                else b:Hide() end
            end
        end
        local sl = SORT_LABEL[S.sort] or "Sort: newest"
        W.sortB.label:SetText(H.value(L[sl]))
        local p = Market.Prefs()
        W.notify:SetChecked(p.notifyOffers ~= false or p.notifyRequests ~= false)
        W.popup:SetChecked(p.popup ~= false)
    end
    function H.savedTip(b, q)
        b.tipQ = q
        if b.tipped then return end
        b.tipped = true
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.tipQ then
                GameTooltip:SetText(self.tipQ, 1, 0.82, 0.2)
                GameTooltip:AddLine(L["Click: search for it. Right-click: delete it."], 1, 1, 1, true)
                GameTooltip:AddLine(L["A new post that matches gets a chat line and a sound."], 0.7, 0.7, 0.7, true)
            else
                GameTooltip:SetText(L["Save this search"], 1, 0.82, 0.2)
                GameTooltip:AddLine(L["Type a search above first. A new post that matches it gets a chat line and a sound."], 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    -- one list's rows: filtered, sorted, the same item from several members as one group row
    function H.collect(seekMode, me)
        local list = {}
        local flt = S.filter
        if flt == "forme" and not seekMode then flt = "all" end
        local g = Market.G()
        for _, o in pairs(g and g.offers or {}) do
            if Market.Live(o) and ((Market.IsRequest(o) and true or false) == seekMode) then
                local wants, mine, qty = Market.WantsOf(o)
                if Matches(o, flt, me, mine) and Searched(o, S.search) and ExtraOK(o, S.view, flt, mine) then
                    list[#list + 1] = { o = o, w = wants, mine = mine, qty = qty }
                end
            end
        end
        local mode = S.sort
        table.sort(list, function(a, b)
            local pa, pb = a.o.pin and 1 or 0, b.o.pin and 1 or 0
            if pa ~= pb then return pa > pb end
            if mode == "near" and Plus then
                local na, nb = Plus.Near(a.o.by), Plus.Near(b.o.by)
                if na ~= nb then return na > nb end
            elseif mode == "price" then
                local xa, xb = a.o.prc, b.o.prc
                if (xa == nil) ~= (xb == nil) then return xa ~= nil end
                if xa and xb and xa ~= xb then return xa < xb end
            elseif mode == "online" then
                local oa, ob = Market.IsOnline(a.o.by), Market.IsOnline(b.o.by)
                if oa ~= ob then return oa end
            end
            return (a.o.c or 0) > (b.o.c or 0)
        end)
        local groups, order, out = {}, {}, {}
        for _, e in ipairs(list) do
            local k = Market.ItemKey(e.o)
            if not groups[k] then groups[k] = { key = k, items = {} }; order[#order + 1] = groups[k] end
            table.insert(groups[k].items, e)
        end
        for _, grp in ipairs(order) do
            if #grp.items == 1 then out[#out + 1] = { e = grp.items[1] }
            else
                out[#out + 1] = { group = grp }
                if S.expanded[grp.key] then
                    for _, e in ipairs(grp.items) do out[#out + 1] = { e = e, child = true } end
                end
            end
        end
        return out, #list, flt
    end

    function H.paintList(c, seekMode, me)
        local rowsOut, posts, flt = H.collect(seekMode, me)
        c.title:SetText((seekMode and L["Looking for"] or L["Offering"]) .. " (" .. posts .. ")")
        local per = math.max(1, math.floor((c.area:GetHeight() or 400) / K.ROW))
        local pages = math.max(1, math.ceil(#rowsOut / per))
        local page = math.min(math.max(1, S.page[c.key]), pages)
        S.page[c.key] = page
        local first = (page - 1) * per
        local shown = 0
        for i = 1, per do
            local item = rowsOut[first + i]
            if item then
                local r = H.row(c, i)
                local ok, err = pcall(H.paintRow, c, r, item, me)
                if not ok then r.name:SetText("|cffff5555" .. tostring(err) .. "|r") end
                r:Show()
                shown = i
            elseif c.rows[i] then c.rows[i]:Hide(); c.rows[i].offer = nil; c.rows[i].group = nil end
        end
        for i = per + 1, #c.rows do c.rows[i]:Hide(); c.rows[i].offer = nil; c.rows[i].group = nil end
        if #rowsOut > 0 then
            c.showing:SetText(L["Showing %d-%d of %d"]:format(first + 1, first + shown, #rowsOut))
        else c.showing:SetText("") end
        H.pager(c, page, pages)

        local none = #rowsOut == 0
        c.empty:SetShown(none); c.emptyB:SetShown(none)
        if none then
            local filtered = S.search ~= "" or flt ~= "all" or S.view.cat ~= "all" or S.view.skill ~= "all" or S.view.level ~= "any"
            local msg
            if flt == "muted" then msg = L["Nothing muted. Right-click a post to mute its poster."]
            elseif filtered then msg = L["Nothing matches. Try a different filter or search."]
            elseif seekMode then msg = L["No requests right now. Need something? Switch the form to Request and post it."]
            else msg = L["No offers yet. Drop an item from your bags into the form, or shift-click it."] end
            c.empty:SetText(msg)
            c.emptyB.label:SetText(filtered and L["Show all"] or (seekMode and L["Ask for something"] or L["Post an item"]))
            c.emptyB:Fit(150)
            c.emptyB:SetScript("OnClick", function()
                if filtered then
                    S.filter = "all"; S.view.cat, S.view.skill, S.view.level = "all", "all", "any"
                    H.setSearch(""); saveView()
                else
                    H.setMode(seekMode and "seek" or "offer"); W.item:SetFocus()
                end
            end)
        end
    end

    local function paint()
        if not parent:IsVisible() then return end
        H.splitCards()
        H.paintRail()
        if H.layoutTools then H.layoutTools() end
        local me = Me()
        H.paintList(W.offer, false, me)
        H.paintList(W.seek, true, me)
    end
    refresh = function()
        local ok, err = pcall(paint)
        if not ok then
            Market.lastError = tostring(err)
            W.offer.empty:SetText("|cffff5555" .. Market.lastError .. "|r"); W.offer.empty:Show()
        end
    end
    Market.uiRefresh = refresh
    Market.Debug = function()
        GuildOS:Print(string.format("art market: filter=%s search=[%s] mode=%s sort=%s pages=%d/%d lastError=%s", tostring(S.filter),
            tostring(S.search), tostring(parent.activeSub), tostring(S.sort), S.page.offer, S.page.seek, tostring(Market.lastError)))
    end

    parent:SetScript("OnShow", function()
        if W.qty:GetText() == "" then W.qty:SetText("1") end
        H.setMode(parent.activeSub or "offer")
        refresh()
        C_Timer.After(0.05, refresh)
    end)
    local since = 0
    parent:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < REPAINT_EVERY then return end
        since = 0
        refresh()
    end)
    local itemEv = CreateFrame("Frame")
    itemEv:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    local queued = false
    itemEv:SetScript("OnEvent", function()
        if queued or not parent:IsVisible() then return end
        queued = true
        C_Timer.After(0.5, function() queued = false; refresh() end)
    end)
    UI:MakeResponsive(parent, function() refresh() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(parent, function() refresh() end) end

    H.setMode(parent.activeSub)
    H.readPrice()
    C_Timer.After(0.05, refresh)
end

----------------------------------------------------------------------
-- Popups. For a new post: "Show" opens the tab, the middle button takes it ("Want it" / "I have it"),
-- "Mute this item" stops the popups for this item, "Popup off" switches them all off. For an answer to my
-- post ("someone wants it"): the middle button is "Sold" or "Got it". Draggable; closes by itself
-- unless the mouse is on it. Nothing pops up in combat: the newest one waits until the fight is over.
----------------------------------------------------------------------
local SHOW_FOR, POP_W, POP_H = 25, 440, 82
local popup, current, currentKind, currentWant, hideAt, pending

local function savePos(f)
    local point, _, _, x, y = f:GetPoint()
    Market.Prefs().popupPos = { point, x, y }
end

local function buildPopup()
    local f = CreateFrame("Frame", "GuildOSMarketPopup", UIParent, "BackdropTemplate")
    f:SetSize(POP_W, POP_H)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    UI:StylePopup(f, { noFade = true })
    local pos = Market.Prefs().popupPos
    if pos then f:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
    else f:SetPoint("TOP", UIParent, "TOP", 0, -140) end

    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self) end)

    f.icon = UI:CreateIcon(f, 32)
    f.icon:SetPoint("TOPLEFT", 8, -8)
    f.icon:EnableMouse(true)
    f.icon:SetScript("OnEnter", function(self)
        if not current then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        Tooltip(GameTooltip, current)
        GameTooltip:Show()
    end)
    f.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.head = UI:CreateText(f, "", 11, GOLD[1], GOLD[2], GOLD[3])
    f.head:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.head:SetPoint("RIGHT", f, "RIGHT", -28, 0)
    f.head:SetJustifyH("LEFT")
    f.head:SetWordWrap(false)

    f.text = UI:CreateText(f, "", 11, C.text.r, C.text.g, C.text.b)
    f.text:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -3)
    f.text:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.text:SetJustifyH("LEFT")
    f.text:SetJustifyV("TOP")
    f.text:SetHeight(26)
    f.text:SetWordWrap(true)

    local close = UI:CreateButton(f, "x", 18, 18)
    close:SetPoint("TOPRIGHT", -5, -5)
    close:SetScript("OnClick", function() f:Hide() end)

    f.open = UI:CreateButton(f, L["Show"], 80, 20)
    f.open:SetPoint("BOTTOMRIGHT", -8, 8)
    f.open:SetScript("OnClick", function()
        local seek = current and Market.IsRequest(current)
        f:Hide()
        UI:OpenWindow("market", seek and "seek" or "offer")
    end)

    f.act = UI:CreateButton(f, "", 100, 20)
    UI:SetButtonVariant(f.act, "primary")
    f.act:SetScript("OnClick", function()
        local o = current
        local kind = currentKind
        f:Hide()
        local cur = o and Market.G() and Market.G().offers[o.id]
        if not cur then return end
        if kind == "want" then Market.Sold(cur) else Market.Want(cur) end
    end)

    f.hide = UI:CreateButton(f, L["Mute this item"], 110, 20)
    f.hide:SetScript("OnClick", function()
        local o = current
        f:Hide()
        if o then Market.HideItem(o) end
    end)

    f.off = UI:CreateButton(f, L["Popup off"], 100, 20)
    f.off:SetScript("OnClick", function()
        f:Hide()
        Market.Prefs().popup = false
        GuildOS:Print(L["Marketplace popups are off. Switch them on in the Marketplace tab."])
        Market.Changed()
    end)

    f:EnableMouse(true)
    -- closes by itself, but not while the mouse is on it
    f:SetScript("OnUpdate", function(self)
        if GetTime() >= hideAt and not self:IsMouseOver() then self:Hide() end
    end)
    f:SetScript("OnHide", function() current = nil; currentWant = nil end)
    f:Hide()
    return f
end

local function show(o, kind, w)
    popup = popup or buildPopup()
    current, currentKind, currentWant = o, kind, w
    local seek = Market.IsRequest(o)
    local mine = o.by == Me()
    popup.icon.icon:SetTexture(Market.Icon(o))

    if kind == "want" then
        local qty = w and w.q and (" (" .. w.q .. ")") or ""
        popup.head:SetText(seek and L["Someone has it"] or L["Someone wants it"])
        popup.text:SetText(Market.ColorName(w and w.who or "") .. ": " .. Market.Label(o) .. qty)
    else
        local have = seek and Market.Have(o) or 0
        local can = Market.SeekForMe(o)
        local why = ""
        if have > 0 then why = "  |cff40ff40" .. L["You have %d of it"]:format(have) .. "|r"
        elseif can then why = "  |cff40ff40" .. L["You can do this"] .. "|r" end
        popup.head:SetText((seek and L["New request"] or L["New offer"]) .. why)
        popup.text:SetText(Market.ColorName(o.by) .. ": " .. Market.Label(o)
            .. (o.pr and ("  |cffffd100" .. o.pr .. "|r") or "")
            .. (o.note and ("\n|cffaaaaaa\"" .. o.note .. "\"|r") or ""))
    end

    -- the buttons, right to left: Show, the middle one, Hide item, Popup off
    local showAct, showHide = kind == "want" or not mine, kind ~= "want" and not mine
    if kind == "want" then
        popup.act.label:SetText(seek and L["Got it"] or L["Sold"])
    else
        popup.act.label:SetText(seek and L["I have it"] or L["Want it"])
    end
    popup.act:SetShown(showAct)
    popup.hide:SetShown(showHide)
    local anchor = popup.open
    for _, b in ipairs({ popup.act, popup.hide, popup.off }) do
        b:ClearAllPoints()
        if b:IsShown() or b == popup.off then
            b:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
            anchor = b
        end
    end
    popup.off:ClearAllPoints()
    popup.off:SetPoint("RIGHT", anchor, "LEFT", -6, 0)

    hideAt = GetTime() + SHOW_FOR
    popup:Show()
end

function Market.ShowPopup(o, kind)
    if Market.Prefs().popup == false then return end
    if InCombatLockdown() then pending = { o = o, kind = kind } return end
    GuildOS:SafeCall(show, o, kind)
end

-- someone said they want my offer, or has my request: the popup with "Sold" on it
function Market.ShowWantPopup(o, w)
    if Market.Prefs().popup == false then return end
    if InCombatLockdown() then pending = { o = o, kind = "want", w = w } return end
    GuildOS:SafeCall(show, o, "want", w)
end

local combatEv = CreateFrame("Frame")
combatEv:RegisterEvent("PLAYER_REGEN_ENABLED")
combatEv:SetScript("OnEvent", function()
    if not pending then return end
    local p = pending
    pending = nil
    if Market.Prefs().popup ~= false then GuildOS:SafeCall(show, p.o, p.kind, p.w) end
end)
