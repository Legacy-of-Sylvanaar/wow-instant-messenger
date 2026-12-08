local WIM = WIM;
local utils = WIM.utils;

utils.compat = {}

--------------------------------------
--     Compatibility Functions      --
--------------------------------------

function utils.compat.GetMouseTopFocus()
	-- Interface 11.0+
	if (GetMouseFoci) then
		return GetMouseFoci()[1]

		-- Legacy method
	else
		return GetMouseFocus()
	end
end


---------------------------------------
--- Questie Compatibility Functions ---
---------------------------------------

-- returns true if the link was handled, false otherwise
function utils.compat.Questie_OnHyperlinkClick(link, button)
	if(Questie and Questie.started and IsShiftKeyDown() and ChatEdit_GetActiveWindow() and button == "LeftButton") then
		local QuestieLink = QuestieLoader:CreateModule("QuestieLink");

		local linkType, questId, _ = string.split(":", link)
        if linkType and linkType == "questie" and questId then
            Questie.Debug(Questie.DEBUG_DEVELOP, "[QuestieTooltips:OnHyperlinkClick] [From WIM] Relinking Quest Link to chat:", link)
            questId = tonumber(questId)

            local questLink = QuestieLink.GetQuestLinkStringById(questId)
            if questLink then
                ChatEdit_InsertLink(questLink)
				return true;
            end
        end
	end

	return false;
end
