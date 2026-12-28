-- Compatibility entry point for older loaders; new code uses astra.lua.
return function(req)
    return req("astra")
end
