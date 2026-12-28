local build=require("../config")
local function load(name,id,files,options)
    local env=options or {}
    local api={
        getgenv=function() return env end,
        isfile=function(path) return files[path]~=nil end,
        readfile=function(path) assert(files[path]); return files[path] end,
        writefile=function(path,value) files[path]=value end,
        game={GetService=function(_,service)
            if service=="Players" then return {LocalPlayer={Name=name,UserId=id}} end
            assert(service=="HttpService")
            return {JSONDecode=function(_,text) return {field=text,flags={}} end}
        end},
    }
    setfenv(build,setmetatable(api,{__index=getfenv()}))
    return build(),env
end
local files={["Pollenix_main.txt"]="1",["KittySense_default.json"]="main field",
    ["KittySense_acct_Alt.json"]="alt field"}
local cfg,env=load("Main",1,files)
assert(cfg.field=="main field" and files["Astra_acct_Main.json"]=="main field")
assert(env.AstraAcctTag=="" and env.PollenixCfgFile==env.AstraCfgFile)
cfg,env=load("Alt",2,files)
assert(cfg.field=="alt field" and env.AstraAcctTag=="_Alt")
cfg,env=load("NewAlt",3,files)
assert(cfg.field=="Pine Tree Forest" and files["Astra_acct_NewAlt.json"]==nil,"never copy main defaults to another account")
files["Astra_acct_Main.json"]="new settings"
cfg=load("Main",1,files)
assert(cfg.field=="new settings" and files["KittySense_default.json"]=="main field")
cfg,env=load("Main",1,{}, {PollenixAlt=true})
assert(env.AstraAcctTag=="_Main","standalone config honors the legacy alt option")
print("Config migration passed: per-account settings, defaults, legacy aliases and existing Astra settings")
