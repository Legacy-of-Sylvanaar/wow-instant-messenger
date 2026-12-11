local WIM = WIM;
local utils = WIM.utils;
local type = type;
local tostring = tostring;
local select = select;
local pairs = pairs;
local table_insert = table.insert;
local table_remove = table.remove;
local loadstring = loadstring or load;   -- `load` is the 5.2+ name; WoW keeps both
local setfenv = setfenv;
local pcall = pcall;
local format = string.format;
local find = string.find;
local gsub = string.gsub;
local concat = table.concat;
local floor = math.floor;

--------------------------------------
--          Table Functions         --
--------------------------------------

utils.table = {}

-- Simple shallow copy for copying defaults
function utils.table.copyTable(src, dest)
	if type(dest) ~= type(src) and type(src) == "table" then dest = {} end
	if type(src) == "table" then
		for k, v in pairs(src) do
			if type(v) == "table" then
				-- try to index the key first so that the metatable creates the defaults, if set, and use that table
				v = utils.table.copyTable(v, dest[k])
			end
			dest[k] = v
		end
	end
	return dest or src
end

function utils.table.inheritTable(src, dest, ...)
	if (type(src) == "table") then
		if (type(dest) ~= "table") then dest = {}; end
		for k, v in pairs(src) do
			local ignoredKey = false;
			for i = 1, select("#", ...) do
				if (tostring(k) == tostring(select(i, ...))) then
					ignoredKey = true;
					break;
				end
			end
			if (not ignoredKey) then
				if (type(v) == "table") then
					dest[k] = utils.table.inheritTable(v, dest[k], ...);
				else
					if (dest[k] == nil) then
						dest[k] = v
					end
				end
			end
		end
		return dest;
	else
		if (dest == nil) then
			return src;
		else
			return dest;
		end
	end
end

-- a simple function to add an item to a table checking for duplicates.
-- this is ok, since the table is never too large to slow things down.
function utils.table.addToTableUnique(tbl, item, prioritize)
	for i = 1, #tbl do
		if (tbl[i] == item) then
			return false;
		end
	end
	if (prioritize) then
		table_insert(tbl, 1, item);
	else
		table_insert(tbl, item);
	end
	return true;
end

-- remove item from table. Return true if removed, false otherwise.
function utils.table.removeFromTable(tbl, item)
	for i = 1, #tbl do
		if (tbl[i] == item) then
			table_remove(tbl, i);
			return true;
		end
	end
	return false;
end

function utils.table.isInTable(tbl, val)
	for i = 1, #tbl do
		if (tbl[i] == val) then
			return true;
		end
	end
	return false;
end

function utils.table.packTable(...)
	local tbl = { ... };
	tbl.n = select('#', ...);
	return tbl;
end

function utils.table.spread(...)
	local result = {};
	for i = 1, select("#", ...) do
		local tbl = select(i, ...);
		if (type(tbl) == "table") then
			for k, v in pairs(tbl) do
				result[k] = v;
			end
		end
	end
	return result;
end


--------------------------------------
--    Table Serializer Functions    --
--------------------------------------

-- ---------------------------------------------------------------------------
-- blob serializer - by Mojo-OG
--
-- WHY THIS EXISTS
--
-- (For reference: WoW only loads the SavedVariablesPerCharacter file of the character
-- you are currently logged into. There is no API to read another character's
-- per-character file. That means a pure per-character history store makes
-- cross-character history viewing impossible -- which is exactly the
-- regression this module exists to undo.
--
-- Anything that must be visible from every character has to live in an
-- ACCOUNT-WIDE SavedVariables file. But account-wide storage is what blew up
-- in the first place: Lua 5.1's per-chunk constant table caps at
-- MAXARG_Bx == 2^18 - 1 == 262,143 unique constants, and a full account's
-- history of native Lua tables sails past that at around 25MB.
--
-- The approach this module implements: the constant-table limit counts the
-- NUMBER of unique constants, not their SIZE. A single 10MB string literal
-- is exactly ONE constant. So instead of storing each character's history
-- as a native nested table (hundreds of thousands of constants), it is
-- stored as a single serialized string:
--
--     WIM3_HistoryArchive["Moon Guard"]["Bob"] = {
--         blob = "return {[\"Alice\"]={...}}",   -- ONE constant
--         updated = 1714000000,
--     }
--
-- An account with 200 characters then costs roughly 250 constants in
-- total, well below the limit. The account-wide file can grow to any size
-- the filesystem tolerates without tripping the parser.
--
-- Reading a blob back uses loadstring(), which compiles the blob as its own
-- chunk. Each character therefore keeps a full, independent 262,143
-- constant budget, exactly like the per-character file did.
--
-- FORMAT NOTES
--
-- The blob is plain Lua source of the form `return { ... }`. It is not
-- pretty-printed: no newlines and no indentation, because WoW writes the
-- blob into a SavedVariables file and escapes the string again. Every byte
-- added here is paid for twice.
--
-- String escaping uses string.format("%q", s). In Lua 5.1 that escapes exactly
-- the characters that matter for a double-quoted literal -- '"', '\', newline,
-- carriage return and NUL -- and passes everything else through untouched,
-- including UTF-8 and WoW's own |c / |H / |T markup. It is implemented in C, so
-- it is dramatically faster than escaping by hand in Lua.
-- ---------------------------------------------------------------------------


-- Chunked string builder.
--
-- Appending several million fragments to one table and calling
-- table.concat once at the end works, but holds every fragment in memory
-- at the same time. Collapsing the buffer every N appends is O(n^2). This
-- two-level buffer keeps it O(n): small fragments accumulate in `chunk`,
-- and every FLUSH_AT fragments the chunk is collapsed into a single string
-- appended to `parts`.
local FLUSH_AT = 4096;

local function newBuffer()
    return { parts = {}, chunk = {}, n = 0 };
end

local function bufAdd(buf, s)
    local n = buf.n + 1;
    buf.chunk[n] = s;
    buf.n = n;
    if (n >= FLUSH_AT) then
        buf.parts[#buf.parts + 1] = concat(buf.chunk);
        buf.chunk = {};
        buf.n = 0;
    end
end

local function bufFinish(buf)
    if (buf.n > 0) then
        -- concat only the populated prefix of the chunk table
        local tail = {};
        for i = 1, buf.n do tail[i] = buf.chunk[i]; end
        buf.parts[#buf.parts + 1] = concat(tail);
    end
    return concat(buf.parts);
end


-- Quote a string as a Lua short-string literal.
--
-- string.format("%q") does most of the work in C, but Lua 5.1's
-- implementation has two problems that need patching:
--
--   1. It does not escape carriage returns. The 5.1 lexer treats a raw \r
--      inside a short string literal as a line break, so the literal never
--      closes and the whole blob fails to compile with "unfinished string
--      near ...". One stray \r in one chat message would make an entire
--      character's archived history unreadable. (Lua 5.2 fixed this; WoW
--      is still on 5.1.)
--
--   2. It escapes a newline as a backslash followed by a real newline.
--      That is valid Lua, but it makes the blob multi-line for no benefit
--      and costs an extra byte per newline, paid twice because WoW escapes
--      the blob again when writing the SavedVariables file.
--
-- Both fix-ups are guarded by a plain-text find(), so the common case (no
-- \r, no \n) costs nothing beyond the C-level %q call.
local function quoteString(s)
    local q = format("%q", s);
    if (find(s, "\r", 1, true)) then
        q = gsub(q, "\r", "\\r");
    end
    if (find(s, "\n", 1, true)) then
        -- collapse  backslash + real newline  ->  \n
        q = gsub(q, "\\\n", "\\n");
    end
    return q;
end


-- Serialize a single value into the buffer.
--
-- Only the value types WIM's history actually contains are supported:
-- string, number, boolean, and table. Anything else (function, userdata)
-- is written as nil instead of aborting the whole serialization. Losing
-- one stray field is far better than losing a character's entire history.
local function serializeValue(v, buf)
    local t = type(v);
    if (t == "string") then
        bufAdd(buf, quoteString(v));
    elseif (t == "number") then
        -- tostring() round-trips both integers and floats through the Lua
        -- lexer correctly. Integers come out without a decimal point, which
        -- keeps the blob compact.
        bufAdd(buf, tostring(v));
    elseif (t == "boolean") then
        bufAdd(buf, v and "true" or "false");
    elseif (t == "table") then
        bufAdd(buf, "{");

        -- Array part first, without explicit keys. This is both smaller and
        -- faster to compile than [1]=..,[2]=..
        local arrayLen = #v;
        for i = 1, arrayLen do
            serializeValue(v[i], buf);
            bufAdd(buf, ",");
        end

        -- Hash part: everything that is not part of the contiguous 1..#v run.
        for k, val in pairs(v) do
            local skip = false;
            if (type(k) == "number" and k >= 1 and k <= arrayLen and floor(k) == k) then
                skip = true;    -- already emitted in the array part above
            end
            if (not skip) then
                local kt = type(k);
                if (kt == "string") then
                    bufAdd(buf, "[");
                    bufAdd(buf, quoteString(k));
                    bufAdd(buf, "]=");
                    serializeValue(val, buf);
                    bufAdd(buf, ",");
                elseif (kt == "number") then
                    bufAdd(buf, "[");
                    bufAdd(buf, tostring(k));
                    bufAdd(buf, "]=");
                    serializeValue(val, buf);
                    bufAdd(buf, ",");
                end
                -- boolean/table keys are silently dropped; WIM never uses them
            end
        end

        bufAdd(buf, "}");
    else
        bufAdd(buf, "nil");
    end
end


-- Serialize table into a self-contained Lua chunk.
function utils.table.serialize (tbl)
	if (type(tbl) ~= "table") then
        return "return {}";
    end

    local buf = newBuffer();
    bufAdd(buf, "return ");
    serializeValue(tbl, buf);
    return bufFinish(buf);
end


local loadstringIndex = 0;

-- Decode a blob produced by serialize back into a table.
--
-- Returns (table, nil) on success or (nil, errorMessage) on failure. Every
-- failure mode is caught:
--   * loadstring() can fail to compile the blob, most importantly with
--     "constant table overflow" if one character somehow exceeded 262,143
--     unique constants, the error this architecture exists to avoid.
--   * the compiled chunk can fail when run (unlikely for data-only source,
--     but possible for a blob truncated by a partial disk write).
--   * the chunk can return a non-table.
function utils.table.deserializeBlob (blob)
	if (type(blob) ~= "string" or blob == "") then
        return nil, "blob is empty or not a string";
    end

    loadstringIndex = loadstringIndex + 1;
    local chunk, compileErr = loadstring(blob, "WIM-blob-" .. tostring(loadstringIndex));
    if (not chunk) then
        return nil, "compile failed: " .. tostring(compileErr);
    end

    -- Run the chunk in an empty environment. The blob is data-only, but
    -- this is the one place in WIM that executes a string, so the chunk
    -- must not reach any global even if a file was edited by hand.
    if (setfenv) then
        setfenv(chunk, {});
    end

    local ok, result = pcall(chunk);

    if (not ok) then
        return nil, "execution failed: " .. tostring(result);
    end

	if (type(result) ~= "table") then
        return nil, "blob did not return a table";
    end

	return result, nil;
end
