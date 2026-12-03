local WIM = WIM;
local utils = WIM.utils;

local interfaceVersion = select(4, GetBuildInfo());

WIM.isModernApi = interfaceVersion >= 90001; -- Still needed for non synced invite API and for classID checks
WIM.isForever = interfaceVersion >= 16000 and interfaceVersion < 20000

utils.client = utils.client or {};

function utils.client.GetInterfaceVersion ()
    return interfaceVersion;
end;

function utils.client.GetTags ()
	local tags = {};

	local projectID = WOW_PROJECT_ID;

	-- Determine client type based on project ID and interface version
	-- Forever
	if (WIM.isForever or projectID == WOW_PROJECT_CAMELOT) then
		table.insert(tags, "Forever");

	-- Retail
	elseif (projectID == WOW_PROJECT_MAINLINE) then
		table.insert(tags, "Retail");

	-- Classic Era
	elseif (projectID == WOW_PROJECT_CLASSIC) then
		table.insert(tags, "Classic");

	-- Classic Progression
	elseif (projectID >= WOW_PROJECT_BURNING_CRUSADE_CLASSIC) then

		table.insert(tags, "Classic+");
	end

	-- rulesets
	local rules = C_GameRules;
	local gameRules = Enum and Enum.GameRule;

	if (type(rules) == "table" and type(rules.IsGameRuleActive) == "function" and type(gameRules) == "table") then
		if (gameRules.HardcoreRuleset ~= nil and rules.IsGameRuleActive(gameRules.HardcoreRuleset)) then
			table.insert(tags, "Hardcore");
		elseif (gameRules.PvPRuleset ~= nil and rules.IsGameRuleActive(gameRules.PvPRuleset)) then
			if (gameRules.RoleplayRuleset ~= nil and rules.IsGameRuleActive(gameRules.RoleplayRuleset)) then
				table.insert(tags, "RP-Pvp");
			else
				table.insert(tags, "PvP");
			end
		else
			if (gameRules.RoleplayRuleset ~= nil and rules.IsGameRuleActive(gameRules.RoleplayRuleset)) then
				table.insert(tags, "RP");
			end
		end
	end

	-- PTR
	if (IsTestBuild()) then
		table.insert(tags, "PTR");
	end


	return tags;
end
