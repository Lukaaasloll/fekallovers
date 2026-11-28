return function(req)
    local Players = game:GetService("Players")
    local plr = Players.LocalPlayer
    local S = {}
    function S.position() local c=plr.Character; local h=c and c:FindFirstChild("HumanoidRootPart"); return h and h.Position end
    local function num(s) return tonumber(((tostring(s)):gsub("[^%d]",""))) end
    -- přesná cesta k pollen baru (z reference); fallback = scan GUI
    function S.pollen()
        local ok, cur, cap = pcall(function()
            local t = plr.PlayerGui.ScreenGui.MeterHUD.PollenMeter.Bar.TextLabel.Text
            local a, b = t:match("([^/]+)/([^/]+)")
            return num(a), num(b)
        end)
        if ok and cur and cap and cap > 0 then return cur, cap end
        -- fallback
        local fc, fm
        for _, d in ipairs(plr.PlayerGui:GetDescendants()) do
            if d:IsA("TextLabel") then
                local a,b = d.Text:match("([%d%.,]+)%s*/%s*([%d%.,]+)")
                if a and b then local ca,cb=num(a),num(b)
                    if ca and cb and cb>0 and cb>=ca and (not fm or cb>fm) then fc,fm=ca,cb end end
            end
        end
        return fc, fm
    end
    function S.bagFull(th) local c,m=S.pollen(); if not(c and m) then return false end return c>=m*(th or 0.97), c, m end
    return S
end
