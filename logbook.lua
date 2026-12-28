-- A bounded local console; never sends messages to a remote service.
return function()
local B={}
function B.new(limit)
    local book={entries={},limit=math.max(1,math.floor(tonumber(limit) or 100))}
    function book.append(kind,message,stamp)
        kind=kind=="Errors" and "Errors" or kind=="Warnings" and "Warnings" or "Info"
        book.entries[#book.entries+1]={kind=kind,message=tostring(message):sub(1,600),stamp=stamp or ""}
        while #book.entries>book.limit do table.remove(book.entries,1) end
    end
    function book.lines(filter)
        local lines={}
        for _,entry in ipairs(book.entries) do
            if not filter or filter=="All" or filter==entry.kind then
                lines[#lines+1]=entry.stamp.." ["..entry.kind.."] "..entry.message
            end
        end
        return lines
    end
    function book.clear() table.clear(book.entries) end
    return book
end
return B
end
