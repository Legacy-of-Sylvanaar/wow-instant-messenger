local WIM = WIM;

-- imports
local _G = _G;
local CreateFrame = CreateFrame;
local math = math;
local table = table;
local pairs = pairs;
local string = string;
local unpack = unpack;

-- set namespace
setfenv(1, WIM);

local MinimapIcon = CreateModule("MinimapIcon", true);

db_defaults.minimap = {
    position = 200,
    rightClickNew = false,
    free = false,
    free_position = {
        point = "CENTER",
        x = 0,
        y = 0
    },
	openOnHover = false,
    -- Recent whispers: fill the launcher menu's Whispers section with recent
    -- conversations from saved history so they survive a reload or relog.
    -- The Whispers list rules (open windows and saved history together, by when you
    -- last chatted, either direction): the most recent `count` people are always listed;
    -- anyone further down only while you have chatted within `keepMinutes`, or while their
    -- window has unread messages or is on screen. 30 rows at most.
    recentWhispers = {
        enabled = true,      -- false = the menu lists open windows only, with no rules.
        count = 5,           -- always list this many of the most recent people.
        keepMinutes = 10,    -- beyond those, keep people you chatted with this recently.
        accountWide = true,  -- false = this character only, true = every character on the account.
    },
};

Notifications = {};	-- list of current notifications
local NotificationIndex = 1;	-- index for update messages
local Notification_Bowl = {};

local colorEnabled = "!000000";
local colorDisabled = "!c41f3b";
local IconColor = colorEnabled;
local icon;

-- borrowed from LibDBIcon-1.0
local minimapShapes = {
    ["ROUND"] = {true, true, true, true},
    ["SQUARE"] = {false, false, false, false},
    ["CORNER-TOPLEFT"] = {false, false, false, true},
    ["CORNER-TOPRIGHT"] = {false, false, true, false},
    ["CORNER-BOTTOMLEFT"] = {false, true, false, false},
    ["CORNER-BOTTOMRIGHT"] = {true, false, false, false},
    ["SIDE-LEFT"] = {false, true, false, true},
    ["SIDE-RIGHT"] = {true, false, true, false},
    ["SIDE-TOP"] = {false, false, true, true},
    ["SIDE-BOTTOM"] = {true, true, false, false},
    ["TRICORNER-TOPLEFT"] = {false, true, true, true},
    ["TRICORNER-TOPRIGHT"] = {true, false, true, true},
    ["TRICORNER-BOTTOMLEFT"] = {true, true, false, true},
    ["TRICORNER-BOTTOMRIGHT"] = {true, true, true, false},
}

local buildTypeTint = {
	release = nil, -- release is the unmodified texture.
	beta = {111, 247, 255, 1},
	alpha = {255, 162, 94, 1},
	dev = nil,
}

local function getNotificationTable(tag)
    local emptyNote;
    for i=1, #Notification_Bowl do
        if(Notification_Bowl[i].tag == "") then
            emptyNote = Notification_Bowl[i];
        end
        if(Notification_Bowl[i].tag == tag) then
            return Notification_Bowl[i];
        end
    end
    if(not emptyNote) then
        local note = {tag=tag};
        table.insert(Notification_Bowl, note);
        return note;
    else
        return emptyNote;
    end
end

local function pushNote(tag, color, num, desc)
    if(tag) then
        if(tag == "") then
            return;
        else
            local note = getNotificationTable(tag);
            note.color, note.text, note.desc = color, num, (desc or "");
            if(not note.index) then
                table.insert(Notifications, note);
                note.index = #Notifications;
            end
        end
        if(WIM.MinimapIcon) then
            WIM.MinimapIcon.flash:Show();
        end
    end
end

local function popNote(tag)
    for i=1, #Notifications do
        if(Notifications[i].tag == tag) then
            local note = Notifications[i];
            table.remove(Notifications, i);
            for key, _ in pairs(note) do
                note[key] = nil;
            end
            return;
        end
    end
end

----------------------------------------------
--          Minimap Icon Creation           --
----------------------------------------------

-- hover = true when opened by mousing over the button (closes like a tooltip);
-- false for a click, which keeps it open until the cursor has been away a moment.
local function showMenu(parent, hover)
    if(Menu:IsShown() and hover) then
        return; -- already open; a hover must not downgrade a click-pinned menu.
    end
    -- hang off the button's corner, growing toward the screen center from
    -- whichever quadrant the button sits in.
    Menu:AnchorTo(parent);
    Menu:ShowFor(parent, hover);
end


local function getFreePoints(x, y)
    local scale = _G.UIParent:GetEffectiveScale();
    local width = _G.UIParent:GetWidth()*scale;
    local height = _G.UIParent:GetHeight()*scale;
    local point;

    -- set limits to cursor position. We want to stay on the screen.
    x = math.min(width, math.max(x, 0));
    y = math.min(height, math.max(y, 0));

    --determine TOP or BOTTOM
    if(y > height/2) then
        point = "TOP";
        y = y - height;
    else
        point = "BOTTOM";
    end

    --determine LEFT or RIGHT
    if(x < width/2) then
        point = point.."LEFT";
    else
        point = point.."RIGHT";
        x = x - width;
    end

    return point, x, y;
end


local function createMinimapIcon()
    local icon = CreateFrame('Button', 'WIM3MinimapButton');
    icon.Load = function(self)
        self:SetFrameStrata('MEDIUM');
	self:SetWidth(31); self:SetHeight(31);
	self:SetFrameLevel(8);
        self:SetMovable(true);
	self:RegisterForClicks('LeftButtonUp', "RightButtonUp", "MiddleButtonUp");
	self:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight');

	local overlay = self:CreateTexture(nil, 'OVERLAY');
	overlay:SetWidth(53); overlay:SetHeight(53);
	overlay:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder');
	overlay:SetPoint('TOPLEFT');

	-- apply tint depending on build type.
	local tint = buildTypeTint[BUILD_TYPE or '?'];

	if(tint) then
		local r, g, b, a = unpack(tint);
	    overlay:SetVertexColor(r / 255, g / 255, b / 255, a);
	end

	local bg = self:CreateTexture(nil, 'BACKGROUND');
	bg:SetWidth(20); bg:SetHeight(20);
	bg:SetTexture('Interface\\CharacterFrame\\TempPortraitAlphaMask');
	bg:SetPoint("TOPLEFT", 6, -6)
	self.backGround = bg;

	local text = self:CreateFontString(nil, "BACKGROUND");
	text:SetFont("Fonts\\SKURRI.ttf", 16);
	text:SetAllPoints(bg);
	text:SetText("");
	self.text = text;

	local ticon = self:CreateTexture(nil, 'BORDER');
	ticon:SetWidth(20); ticon:SetHeight(20);
	ticon:SetTexture('Interface\\AddOns\\'..addonTocName..'\\Skins\\Default\\minimap');
	ticon:SetTexCoord(0.05, 0.95, 0.05, 0.95);
	ticon:SetPoint("TOPLEFT", 6, -5)
	self.icon = ticon;

	local flash = CreateFrame("Frame", "WIM3MinimapButtonFlash", self);
	flash:SetFrameStrata('MEDIUM');
	flash:SetParent(self);
	flash:SetAllPoints(self);
	flash:Show();
	flash.texture = flash:CreateTexture(nil, "BORDER");
	flash.texture:SetTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight');
	flash.OnUpdate = function(self, elapsed)
			    self.timeElapsed = (self.timeElapsed or 0) + elapsed;
			    while(self.timeElapsed > 1) do
				local minimap = self:GetParent();
				if(NotificationIndex > #Notifications or not Notifications[NotificationIndex]) then
				    minimap.icon:Show();
				    minimap.backGround:SetGradient("VERTICAL", utils.color.getGradientFromColor(IconColor));
				    minimap.text:Hide();
				    NotificationIndex = 0; -- will be incremented at end of loop
				else
				    minimap:SetText(Notifications[NotificationIndex].text);
				    minimap.backGround:SetGradient("VERTICAL", utils.color.getGradientFromColor(Notifications[NotificationIndex].color));
				    minimap.text:Show();
				    minimap.icon:Hide();
				end
				self.timeElapsed = 0;
				NotificationIndex = NotificationIndex + 1
			    end
			    if(#Notifications == 0) then
				NotificationIndex = 1;
				self.timeElapsed = 0;
				local minimap = self:GetParent();
				minimap.text:Hide();
				minimap.icon:Show();
				minimap.backGround:SetGradient("VERTICAL", utils.color.getGradientFromColor(IconColor));
				flash:Hide();
			    end
			end
	flash:SetScript("OnUpdate", flash.OnUpdate);
        icon.flash = flash;


	self:SetScript('OnEnter', self.OnEnter);
	self:SetScript('OnLeave', self.OnLeave);
	self:SetScript('OnClick', self.OnClick);
	self:SetScript('OnDragStart', self.OnDragStart);
	self:SetScript('OnDragStop', self.OnDragStop);
	self:SetScript('OnMouseDown', self.OnMouseDown);
	self:SetScript('OnMouseUp', self.OnMouseUp);
    end
    icon.SetText = function(self, text)
	text = text or "";
	local font, _, _ = icon.text:GetFont();
	if(string.len(text) == 1) then
	    icon.text:SetFont(font, 16);
	elseif(string.len(text) == 2) then
	    icon.text:SetFont(font, 14);
	else
	    icon.text:SetFont(font, 12);
	end
	icon.text:SetText(text);
    end
    icon.OnClick = function(self, button)
        if(button == "LeftButton") then
			local buildInfo = GetCurrentBuildInfo();
			if buildInfo.beta and _G.IsControlKeyDown() then
				ReportBug();
				return;
			end

			if (Menu:IsShown()) then
				Menu:Hide();
			else
				showMenu(self, false);
			end
        elseif(button == "MiddleButton") then
            if(_G.IsShiftKeyDown()) then
                Menu:Hide();
                ShowOptions();
            end
        else
            if(db.minimap.rightClickNew) then
                if(_G.IsShiftKeyDown()) then
                    -- display tools menu
                    PopContextMenu("MENU_MINIMAP", "WIM3MinimapButton");
                else
                    ShowAllUnreadWindows();
                end
            else
                if(_G.IsShiftKeyDown()) then
                    ShowAllUnreadWindows();
                else
                    -- display tools menu
                    PopContextMenu("MENU_MINIMAP", "WIM3MinimapButton");
                end
            end
        end
    end
    icon.OnMouseDown = function(self)
        self.icon:SetTexCoord(0, 1, 0, 1);
    end
    icon.OnMouseUp = function(self)
        self.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95);
    end
    icon.OnEnter = function(self)
        if(db.minimap.openOnHover and not self.dragging) then
            showMenu(self, true);
        end

		if (BUILD_TYPE ~= "release") then
			local buildInfo = GetCurrentBuildInfo();

			local version, identifier;
			if(buildInfo.alpha) then
				version = "WIM Alpha";
				identifier = buildInfo.alpha;
			else
				version = "WIM v"..buildInfo.version;
				identifier = buildInfo.beta and "Beta "..buildInfo.beta or "";
			end

			_G.GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT");
			-- _G.GameTooltip:AddLine(version);

			if(buildInfo.alpha) then
				_G.GameTooltip:AddDoubleLine(version, identifier, 1, 1, 1, .5, .5, .5);
				_G.GameTooltip:AddLine(L["This is an early development build. Expect bugs, missing features, and instability."], nil, nil, nil, true);
			elseif(buildInfo.beta) then
				_G.GameTooltip:AddDoubleLine(version, identifier, 1, 1, 1, .5, .5, .5);
				_G.GameTooltip:AddLine(L["This is a beta version. You may encounter bugs or unfinished features."], nil, nil, nil, true);
				_G.GameTooltip:AddLine(" ");
				_G.GameTooltip:AddDoubleLine(L["Leave Feedback"], "Ctrl + Click", 1, 1, 1, 0.25, 0.65, 1);
			end

			_G.GameTooltip:Show();
		end
    end
    icon.OnLeave = function(self)
		_G.GameTooltip:Hide();
    end
    icon.OnDragStart = function(self)
        self.dragging = true;
        if(Menu) then Menu:Hide(); end -- it is anchored to the button and would be dragged along.
		self:LockHighlight();
		self.icon:SetTexCoord(0, 1, 0, 1);
        self:SetScript('OnUpdate', self.OnUpdate);
		_G.GameTooltip:Hide();
    end
    icon.OnDragStop = function(self)
        self.dragging = nil;
		self:SetScript('OnUpdate', nil);
		self.icon:SetTexCoord(0.05, 0.95, 0.05, 0.95);
		self:UnlockHighlight();
    end
    icon.OnUpdate = function(self)
        local mx, my = _G.Minimap:GetCenter();
		local px, py = _G.GetCursorPosition();

        if(db.minimap.free) then
			local scale = _G.UIParent:GetEffectiveScale();
            local free = db.minimap.free_position;
            free.point, free.x, free.y = getFreePoints(px, py);
        else
			local scale = _G.Minimap:GetEffectiveScale();
            px, py = px / scale, py / scale;
            db.minimap.position = math.deg(math.atan2(py - my, px - mx)) % 360;
        end
		self:UpdatePosition();
    end
    icon.UpdatePosition = function(self)
        if(db.minimap.free) then
            local free = db.minimap.free_position;
            self:SetFrameStrata("DIALOG");
            self:SetParent(_G.UIParent);
            self:ClearAllPoints();
            local scale = _G.UIParent:GetEffectiveScale();
            self:SetPoint("CENTER", _G.UIParent, free.point, free.x/scale, free.y/scale)
        else
            self:SetFrameStrata(_G.Minimap:GetFrameStrata());
            self:SetParent(_G.Minimap);
            self:SetFrameLevel(8);
            local angle = math.rad(db.minimap.position or math.random(0, 360));
            local x, y, q = math.cos(angle), math.sin(angle), 1
            if x < 0 then q = q + 1 end
		    if y > 0 then q = q + 2 end
            local minimapShape = _G.GetMinimapShape and _G.GetMinimapShape() or 'ROUND';
            -- borrowed from LibDBIcon-1.0
            local quadTable = minimapShapes[minimapShape]
            local w = (_G.Minimap:GetWidth() / 2) + 5
            local h = (_G.Minimap:GetHeight() / 2) + 5
            if quadTable[q] then
                x, y = x*w, y*h
            else
                local diagRadiusW = math.sqrt(2*(w)^2)-10
                local diagRadiusH = math.sqrt(2*(h)^2)-10
                x = math.max(-w, math.min(x*diagRadiusW, w))
                y = math.max(-h, math.min(y*diagRadiusH, h))
            end
            -- end borrow

            self:ClearAllPoints();
            self:SetPoint('CENTER', _G.Minimap, "CENTER", x, y);
            local free = db.minimap.free_position;
            local scale = self:GetEffectiveScale();
            free.point, free.x, free.y = getFreePoints((self:GetLeft() + self:GetWidth()/2)*scale, (self:GetTop() - self:GetHeight()/2)*scale);
        end
    end
    icon:Load();

    -- left-drag moves the button; a click without moving still opens the menu.
    icon:RegisterForDrag('LeftButton');


    dPrint("MinimapIcon Created...");
    return icon;
end


function MinimapIcon:OnEnableWIM()
    IconColor = colorEnabled;
    if(WIM.MinimapIcon) then
        WIM.MinimapIcon.icon:SetAlpha(1);
        WIM.MinimapIcon.flash:Show();
    end
    local menu = GetContextMenu("ENABLE_DISABLE_WIM");
    menu.text = L["Disable"].." WIM";
    dPrint("enable event received");
end

function MinimapIcon:OnDisableWIM()
    IconColor = colorDisabled;
    if(WIM.MinimapIcon) then
        WIM.MinimapIcon.icon:SetAlpha(.75);
        WIM.MinimapIcon.flash:Show();
    end
    local menu = GetContextMenu("ENABLE_DISABLE_WIM");
    menu.text = L["Enable"].." WIM";
    dPrint("disable event received");
end

function MinimapIcon:OnEnable()
	MinimapIcon:RegisterEvent("PLAYER_LOGIN");

    if(icon) then
        -- display icon
        icon:Show();
        icon:UpdatePosition();
    else
        -- create icon
        icon = createMinimapIcon();
        MinimapIcon:OnEnable();
    end

    WIM.MinimapIcon = icon;

	if(WIM.db.enabled) then
        MinimapIcon:OnEnableWIM();
    else
        MinimapIcon:OnDisableWIM();
    end
end

function MinimapIcon:OnDisable()
    if(db.modules.MinimapIcon.enabled) then
        return;
    end
    if(icon) then
        icon:Hide();
    end
    WIM.MinimapIcon = nil;
end

function MinimapIcon:PLAYER_LOGIN()
	if (icon) then
		icon:UpdatePosition();
	end
end


--------------------------------------
--      Right Click Menu            --
--------------------------------------
local info = {};
info.text = "MENU_MINIMAP";
local minimapMenu = AddContextMenu(info.text, info);
    --show unread messages
    info = {};
    info.text = L["Show All Windows"];
    info.func = function() ShowAllWindows(); end;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("SHOW_ALL_WINDOWS", info));
    --show unread messages
    info = {};
    info.text = L["Hide All Windows"];
    info.func = function() HideAllWindows(); end;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("HIDE_ALL_WINDOWS", info));
    --show unread messages
    info = {};
    info.text = L["Show Unread Messages"];
    info.func = function() ShowAllUnreadWindows(); end;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("SHOW_UNREAD_MESSAGES", info));
    -- add space
    info = GetContextMenu("MENU_SPACE") or {};
    info.text = "";
    info.isTitle = true;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("MENU_SPACE", info));
    -- history viewer
    info = {};
    info.text = L["History Viewer"];
    info.func = function() ShowHistoryViewer() end;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("HISTORY_VIEWER", info));
    -- options
    info = {};
    info.text = L["Options"];
    info.func = ShowOptions;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("OPTIONS", info));
    -- add space
    info = GetContextMenu("MENU_SPACE") or {};
    info.text = "";
    info.isTitle = true;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("MENU_SPACE", info));
    --enable disable WIM
    info = {};
    info.text = L["Enable"].." WIM";
    info.func = function() SetEnabled(not db.enabled); end;
    info.notCheckable = true;
    minimapMenu:AddSubItem(AddContextMenu("ENABLE_DISABLE_WIM", info));

--------------------------------------
--      Global Extensions to WIM    --
--------------------------------------

function MinimapPushAlert(tag, color, numText, description)
    pushNote(tag, color, numText, description);
end

function MinimapPopAlert(tag)
    popNote(tag);
end

