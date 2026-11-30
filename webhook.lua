-- webhook.lua — Discord webhook: periodic stats + test, driven by the Webhook tab flags
return function(req)
local S, A, Cfg = req("state"), req("actions"), req("config")
local HttpService = game:GetService("HttpService")
local plr = game:GetService("Players").LocalPlayer
local W = {}

-- resolve the executor's HTTP request function
local httpreq = (syn and syn.request) or (http and http.request) or http_request or request

local function post(url, body)
    if not (httpreq and url and url ~= "") then return false end
    local ok = pcall(httpreq, {
        Url = url, Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = HttpService:JSONEncode(body),
    })
    return ok
end

local function honeyStat()
    local ok, st = pcall(A.getStats)
    if ok and type(st) == "table" then return st.Honey or st.TotalHoney or st.honey end
end

local function short(n)
    n = tonumber(n); if not n then return nil end
    local u = { "", "K", "M", "B", "T" }; local i = 1
    while n >= 1000 and i < #u do n = n / 1000; i = i + 1 end
    return (i == 1 and tostring(math.floor(n)) or string.format("%.2f%s", n, u[i]))
end

function W.send(title, extraLines)
    local f = Cfg.flags
    local cur, cap = S.pollen()
    local honey = honeyStat()
    local lines = {}
    if honey then lines[#lines + 1] = "**Honey:** " .. (short(honey) or tostring(honey)) end
    if cur and cap then lines[#lines + 1] = ("**Pollen:** %s / %s"):format(short(cur) or cur, short(cap) or cap) end
    lines[#lines + 1] = "**Field:** " .. tostring(Cfg.field or "?")
    if extraLines then for _, l in ipairs(extraLines) do lines[#lines + 1] = l end end
    local content
    if f.wh_ping and f.wh_userid and f.wh_userid ~= "" then content = "<@" .. tostring(f.wh_userid) .. ">" end
    local color = tonumber((tostring(f.wh_color or "")):gsub("#", ""), 16) or 16755370
    return post(f.wh_url, {
        username = "KittySense",
        content = content,
        embeds = { {
            title = title or ("KittySense — " .. plr.Name),
            description = table.concat(lines, "\n"),
            color = color,
            footer = { text = "KittySense • " .. os.date("%X") },
        } },
    })
end

-- periodic stats sender
task.spawn(function()
    while true do
        if Cfg.flags.wh_send then W.send() end
        local mins = tonumber(Cfg.flags.wh_freq) or 30
        task.wait(math.max(60, mins * 60))
    end
end)

-- test button (UI sets wh_test = true)
task.spawn(function()
    while true do
        if Cfg.flags.wh_test then
            Cfg.flags.wh_test = false
            W.send("KittySense — Test Webhook", { "Webhook is working." })
        end
        task.wait(0.5)
    end
end)

-- event helper for other modules (quest/blender/badge complete, etc.)
function W.event(text) if Cfg.flags.wh_send then W.send(nil, { text }) end end

return W
end
