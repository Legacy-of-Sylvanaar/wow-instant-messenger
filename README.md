# wow-instant-messenger
WIM (WoW Instant Messenger) is a World of Warcraft addon which brings an instant messenger feel to communication in game.

## Features
* Whispers in their own windows.
* Chat in their own windows.
* Tabbed windows
* Highly configurable.
* History
* Copy and paste as:
  * Raw Text
  * BBCode
  * Advanced, intellectual window behaviors & animations.
  * Skins
  * Emoticons
  * Clickable web URLS for easy viewing. No more retyping a long url a friend sends you.
  * Customizable sound options.
  * Expose - great way to clear your screen of windows when you are in combat.

## Reporting a Bug
Please report bugs through GitHub Issues instead of posting errors in the comments. This helps us track and resolve reported problems.

Open WIM's options with `/wim`, then click **Show GitHub Link** in the main category.

![WIM - Report a Bug](https://raw.githubusercontent.com/Legacy-of-Sylvanaar/wow-instant-messenger/master/docs/images/report-a-bug.jpg)

The link includes information about your WIM version and World of Warcraft client, making it easier to diagnose the issue.

## Known Issues
* Addons can not process messages while chat is in lock down. To get around this, WIM logs all events, then rebuilds and processes them once you have exited lock down. During this time, chat is routed as normal to the default chat frame so you don't miss anything. Unfortunately, `/r` and similar keybindings to reply during this time MAY NOT work. Allowing the default chat frame to handle these events cause severe tainting issues and breaks everything.
* Community Chat is now supported. It comes with limitations though because the sender name and message are protected and can not be read by addons or saved.
	* No filtering
	* No History

## Addon Compatibility: (Always make sure you are running the latest versions.)
* Prat
* DBM
