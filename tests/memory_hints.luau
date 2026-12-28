local model=require("../memory_hints")().new()
local a,b,ta,tb,board={},{},{},{},{}
local faceA={image="apple"}
local slots={{slot=a,tile=ta,up=false,face=faceA},{slot=b,tile=tb,up=false,face={image="ticket"}}}
assert(next(model.observe(board,slots,10))==nil,"client-readable hidden faces must stay hidden")
slots[1].up=true; slots[1].visible=false
model.observe(board,slots,10)
slots[1].up=false; slots[1].visible=true
assert(next(model.observe(board,slots,10))==nil,"an invisible tile is not an observed flip")
slots[1].up=true
assert(next(model.observe(board,slots,10))==nil,"the game already displays the face-up card")
slots[1].up=false; faceA.image="back"
local hints=model.observe(board,slots,9)
assert(hints[a].image=="apple" and hints[b]==nil,"remember the observed face, never its hidden replacement")
slots[2].up=true
model.observe(board,slots,9)
slots[2].up=false
hints=model.observe(board,slots,8)
assert(hints[a].image=="apple" and hints[b].image=="ticket")
slots[1].tile={}
hints=model.observe(board,slots,8)
assert(hints[a]==nil and hints[b],"a replaced tile cannot reuse an old face")
assert(next(model.observe(board,slots,10))==nil,"reset when a new round restores chances")
slots[1].up=true; slots[1].face={image="gumdrops"}
model.observe(board,slots,10)
slots[1].up=false
assert(model.observe(board,slots,9)[a])
assert(next(model.observe({},slots,9))==nil,"board identity isolates games")
model.clear()
assert(next(model.seen)==nil and model.board==nil)
print("Memory hints passed: observed cards only, immutable snapshots, tile/board/round resets and clear")
