-- Loads the newest tds_ornaments.lua (asks GitHub for the latest commit, so raw's 5-minute cache can't serve an old copy)
local sha
pcall(function() sha = game:GetService("HttpService"):JSONDecode(game:HttpGet("https://api.github.com/repos/Lukaaasloll/fekallovers/commits/main")).sha end)
loadstring(game:HttpGet("https://raw.githubusercontent.com/Lukaaasloll/fekallovers/" .. (sha or "main") .. "/tds_ornaments.lua"))()
