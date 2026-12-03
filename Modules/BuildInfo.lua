--imports
local WIM = WIM;
local string = string;
local tonumber = tonumber;

--set namespace
setfenv(1, WIM);

-- Build identifier, used to verify which copy is installed. The
-- packager replaces the keyword below with the source commit's short
-- hash at release time, so diagnostics (the snapshot tool, bug
-- reports) can state which build produced them. A copy run straight
-- from the source tree keeps the keyword and reports as "dev".
local hash = "@project-abbreviated-hash@";

-- test build types
-- hash = "3.19.6" -- release
-- hash = "3.19.5-beta" -- beta #.#.#-beta(-#|#)?
-- hash = "3.19.5-1-abcdefgh" -- alpha #.#.#-#-<commit>

-- returns type, version, identifier(beta:# or alpha:commit)
local function parseBuildId (buildId)
	if not buildId or buildId == "dev" then
		return "dev", "dev", nil;
	end

	do -- beta
		local version, iteration = string.match(buildId, "^(%d+%.%d+%.?%d*)%-beta%-?(%d*)");
		if version then
			return "beta", version, tonumber(iteration) or 1;
		end
	end

	do -- alpha
		local version, commit = string.match(buildId, "^(%d+%.%d+%.?%d*)%-%d+%-(%w%w%w%w+)");
		if commit then
			return "alpha", version, commit;
		end
	end

	return "release", buildId, nil;
end

local buildType, buildVersion, buildIdentifier = parseBuildId(hash);

BUILD_ID = buildType == "dev" and "dev" or hash;
BUILD_TYPE = buildType;

-- Expose build information to other modules
function WIM.GetCurrentBuildInfo()
	return {
		id = BUILD_ID,
		type = BUILD_TYPE,
		version = buildVersion,
		beta = buildType == "beta" and buildIdentifier or nil,
		alpha = buildType == "alpha" and buildIdentifier or nil,
	}
end
