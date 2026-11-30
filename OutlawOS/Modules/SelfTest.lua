----------------------------------------------------------------------
-- Guild OS - SelfTest
-- In-client assertion harness for pure/deterministic logic. Cases are
-- registered by modules at Initialize; nothing runs until /outlawos selftest.
-- Ships tiny; matches the existing /outlawos debug diagnostic pattern.
----------------------------------------------------------------------
local SelfTest = {}
GuildOS.SelfTest = SelfTest

SelfTest.cases = {}

-- fn() must return (okBool, msg). msg is shown only on failure.
function SelfTest:Register(name, fn)
    self.cases[#self.cases + 1] = { name = name, fn = fn }
end

-- Runs every case and returns the results instead of printing: { { name, ok, msg }, ... }, passCount, failCount.
function SelfTest:Collect()
    local results, pass, fail = {}, 0, 0
    for _, c in ipairs(self.cases) do
        local ranOk, ok, msg = pcall(c.fn)
        if not ranOk then ok, msg = false, tostring(ok) end
        if ok then pass = pass + 1 else fail = fail + 1 end
        results[#results + 1] = { name = c.name, ok = ok and true or false, msg = (not ok) and msg or nil }
    end
    return results, pass, fail
end

function SelfTest:Run()
    local pass, fail = 0, 0
    for _, c in ipairs(self.cases) do
        local ranOk, ok, msg = pcall(c.fn)
        if not ranOk then
            fail = fail + 1
            GuildOS:Print("|cffFF4444ERROR|r " .. c.name .. " — " .. tostring(ok))
        elseif ok then
            pass = pass + 1
        else
            fail = fail + 1
            GuildOS:Print("|cffFF4444FAIL|r " .. c.name .. (msg and (" — " .. msg) or ""))
        end
    end
    GuildOS:Print(string.format(
        "SelfTest: |cff4CFF4C%d passed|r, %s%d failed|r (%d total)",
        pass, fail > 0 and "|cffFF4444" or "|cff888888", fail, #self.cases))
    return fail == 0
end
