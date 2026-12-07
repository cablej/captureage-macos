-- CaptureAge for Mac: installs/launches CaptureAge inside the AoE2 Wine bottle
-- and handles aoe2de:// links. All real work is done by captureage-macos.sh.

property termsURL : "https://captureage.com/terms"

on openReadme()
	do shell script "open " & quoted form of (POSIX path of (path to me) & "Contents/Resources/README.md")
end openReadme

on scriptPath()
	return POSIX path of (path to me) & "Contents/Resources/captureage-macos.sh"
end scriptPath

on sh(args)
	return do shell script "export CA_FROM_APP=1 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; " & quoted form of my scriptPath() & " " & args
end sh

on hasWine()
	try
		my sh("doctor 2>/dev/null | grep -q '^aoe2: */'")
		return true
	on error
		return false
	end try
end hasWine

on isInstalled()
	try
		my sh("installed")
		return true
	on error
		return false
	end try
end isInstalled

on runInTerminal(args)
	set cmd to "export CA_FROM_APP=1 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; " & quoted form of my scriptPath() & " " & args & "; echo; echo 'You can close this window.'"
	tell application "Terminal"
		activate
		do script cmd
	end tell
end runInTerminal

on run
	if not my hasWine() then
		set r to display dialog "No Wine bottle with Age of Empires II was found." & return & return & "Free Setup downloads Wine (about 250 MB) and installs Windows Steam. You then log in to Steam and install AoE2: DE. Needs an Apple Silicon Mac with macOS 14 or later." & return & return & "Already use CrossOver or another Wine app? Install Steam + AoE2 there instead and open this app again." buttons {"Open README", "Quit", "Free Setup"} default button 3 with title "CaptureAge for Mac" with icon caution
		if button returned of r is "Open README" then my openReadme()
		if button returned of r is "Free Setup" then my runInTerminal("setup")
		return
	end if
	if not my isInstalled() then
		set r to display dialog "CaptureAge is not installed in your AoE2 bottle yet." & return & return & "By installing you accept the CaptureAge terms and conditions:" & return & termsURL buttons {"View Terms", "Cancel", "Accept & Install"} default button 3 with title "CaptureAge for Mac"
		if button returned of r is "View Terms" then
			open location termsURL
			return
		end if
		if button returned of r is "Accept & Install" then my runInTerminal("install --yes")
		return
	end if
	do shell script "export CA_FROM_APP=1 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; " & quoted form of my scriptPath() & " run > \"$HOME/Library/Logs/captureage-macos.log\" 2>&1 &"
end run

on open location theURL
	if theURL starts with "aoe2de:" then
		do shell script "export CA_FROM_APP=1 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; " & quoted form of my scriptPath() & " url " & quoted form of theURL & " >> \"$HOME/Library/Logs/captureage-macos.log\" 2>&1 &"
	end if
end open location
