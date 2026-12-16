local WIM = WIM;
local CallModuleFunctionAll = WIM.CallModuleFunctionAll;

local PlayerCache = WIM.CreateModule("PlayerCache", true);

local CACHE_TTL_MINOR = 60 * 60; -- 1 hour in seconds
local CACHE_TTL_MAJOR = 60 * 60 * 24 * 7; -- 1 week in seconds
local CACHE_TIMER_INTERVAL = 60; -- 1 minute in seconds

-- get player info from tooltip
local function getPlayerInfoFromTooltip(tooltip)
    local _, unit = tooltip:GetUnit()

	if WIM.IsSecretValue(unit) then
		return nil
	end

    -- STAGE 1: Strict NPC & Hostility Filters
    -- Must exist, must be a player, must be controlled by a human, and must be friendly
    if not unit
       or not UnitIsPlayer(unit)
       or not UnitPlayerControlled(unit)
       or not UnitIsFriend("player", unit) then
        return nil
    end

    -- STAGE 2: Data Extraction (Locale-Agnostic)
    local name, realm = UnitName(unit)
    local fullName = name
    if realm and realm ~= "" then
		if WIM.isForever then
			fullName = name .. " " .. realm
		else
			fullName = name .. "-" .. realm:gsub("%s+", "")
		end
    end

    -- 2nd return is the locale-independent token (e.g., "WARRIOR", "MAGE")
    local _, classFile = UnitClass(unit)
    local level = UnitLevel(unit)
    local guildName = GetGuildInfo(unit)
    local race = UnitRace(unit)

    return {
        name = fullName,
        class = classFile,
        level = level,
        guild = guildName,
		race = race
    }
end

-- hook tooltips on both the modern and classic clients
local function hookTooltips()
	if TooltipDataProcessor and Enum and Enum.TooltipDataType then
		-- Modern / Retail Client
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
			local data = getPlayerInfoFromTooltip(tooltip)
			if data then
				PlayerCache:CachePlayerInfo(data.name, data);
			 end
		end)
	else
		-- Classic / Legacy Client
		local function OnClassicTooltip(tooltip)
			local data = getPlayerInfoFromTooltip(tooltip)
			if data then
				PlayerCache:CachePlayerInfo(data.name, data);
			end
		end

		if GameTooltip:GetScript("OnTooltipSetUnit") then
			GameTooltip:HookScript("OnTooltipSetUnit", OnClassicTooltip)
		else
			GameTooltip:SetScript("OnTooltipSetUnit", OnClassicTooltip)
		end
	end
end


function PlayerCache:OnInitialized()
	-- generate player cache table
	WIM.env.cache.playerCache = WIM.env.cache.playerCache or {};

	-- deserialize cache data
	self.cache = WIM.utils.table.deserializeBlob(WIM.env.cache.playerCache[WIM.env.realm]) or {};

	-- clean cache and set up periodic cleaning
	self:CleanCache();
	C_Timer.NewTicker(CACHE_TIMER_INTERVAL, function()
		self:CleanCache();
	end);

	-- set hooks
	hookTooltips();

	-- Register chat events to collect player info from chat messages
	self:RegisterEvent("CHAT_MSG_CHANNEL");
	self:RegisterEvent("CHAT_MSG_SAY");
	self:RegisterEvent("CHAT_MSG_YELL");
	self:RegisterEvent("CHAT_MSG_WHISPER");
	self:RegisterEvent("WHO_LIST_UPDATE");
	self:RegisterEvent("PLAYER_LOGOUT");
end

function PlayerCache:CachePlayerInfo(player, info)
	local level, class, race, guild = info.level, info.class, info.race, info.guild;

	local _level, _class, _race, _guild;

	player = Ambiguate(player, "none");

	if (self.cache[player]) then
		-- update existing cache entry
		_level = self.cache[player][1]
		_class = self.cache[player][2]
		_race = self.cache[player][3]
		_guild = self.cache[player][4]

		self.cache[player][1] = level or _level
		self.cache[player][2] = class or _class
		self.cache[player][3] = race or _race
		self.cache[player][4] = guild or _guild
		self.cache[player].ttl = math.max(self.cache[player].ttl or 0, time() + CACHE_TTL_MINOR)
	else
		self.cache[player] = {
			level or nil,
			class or nil,
			race or nil,
			guild or nil,
			ttl = time() + CACHE_TTL_MINOR
		};
	end

	-- if any of the player info has changed, notify other modules
	if level ~= _level or class ~= _class or race ~= _race or guild ~= _guild then
		CallModuleFunctionAll("OnPlayerInfoCached", player, info);
	end
end

function PlayerCache:GetPlayerInfo(player)
	if not self.cache[player] then
		return nil;
	end

	return {
		level = self.cache[player][1],
		class = self.cache[player][2],
		race = self.cache[player][3],
		guild = self.cache[player][4]
	};
end

function PlayerCache:TouchMinor(player)
	if self.cache[player] then
		self.cache[player].ttl = time() + CACHE_TTL_MINOR
	end
end

function PlayerCache:TouchMajor(player)
	if self.cache[player] then
		self.cache[player].ttl = time() + CACHE_TTL_MAJOR
	end
end

function PlayerCache:CleanCache()
	for player, data in pairs(self.cache) do
		if data.ttl and data.ttl < time() then
			self.cache[player] = nil
			WIM.dPrint("Removed expired cache for player: " .. player);
		end
	end
end

-- listen to chat message events to collect player info from chat messages
local function chatMessageHandler(self, ...)
	local _, player = ...;
	local guid = select(12, ...);

	if WIM.HasAnySecretValues(...) or not guid then
		return;
	end

	local _, class, race, _, _, _, _, level = GetPlayerInfoByGUID(guid);

	self:CachePlayerInfo(player, {
		level = level,
		class = class,
		race = race
	});
end

PlayerCache.CHAT_MSG_CHANNEL = chatMessageHandler;
PlayerCache.CHAT_MSG_SAY = chatMessageHandler;
PlayerCache.CHAT_MSG_YELL = chatMessageHandler;
PlayerCache.CHAT_MSG_WHISPER = chatMessageHandler;

-- listen to WHO_LIST_UPDATE event to collect player info from who list
function PlayerCache:WHO_LIST_UPDATE()
	local num = C_FriendList.GetNumWhoResults();
	for i = 1, num do
		local info = C_FriendList.GetWhoInfo(i);

		if info.fullName then
			self:CachePlayerInfo(info.fullName, {
				level = info.level,
				class = info.filename,
				race = info.raceStr,
				guild = info.fullGuildName
			});
		end
	end
end;

function PlayerCache:PLAYER_LOGOUT()
	-- serialize cache data and save
	WIM.env.cache.playerCache[WIM.env.realm] = WIM.utils.table.serialize(self.cache);
end

-- This module will always remain running.
PlayerCache.canDisable = false;
PlayerCache:Enable();
