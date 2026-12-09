-- Mac IT Toolkit
-- A double-click app for the macOS scripts in this repository:
--   Remove Microsoft Defender, Remove AnyDesk, Clear app caches.
-- Each task first shows a preview of exactly what it will remove (the script's --dry-run),
-- then runs only after you confirm. Admin rights are asked by macOS only for the removal tasks.
-- The scripts are bundled inside the app (Contents/Resources/scripts).
-- Author: Mohammed AlAttar - https://github.com/mozalattar

property appTitle : "Mac IT Toolkit"

on run
	set tasks to {"Remove Microsoft Defender for Endpoint", "Remove AnyDesk (app, services and every user's settings)", "Clear my app caches (frees disk space)"}
	set picked to choose from list tasks with title appTitle with prompt "What would you like to do? A preview is shown before anything changes." OK button name "Continue" cancel button name "Quit"
	if picked is false then return
	set picked to item 1 of picked

	if picked starts with "Remove Microsoft Defender" then
		set scriptName to "uninstall_defender.sh"
		set needsAdmin to true
		set runFlags to " --yes --no-restart"
		set doneNote to "Restart the Mac to unload Defender's system extensions."
	else if picked starts with "Remove AnyDesk" then
		set scriptName to "uninstall_anydesk.sh"
		set needsAdmin to true
		set runFlags to " --yes"
		set doneNote to ""
	else
		set scriptName to "clear_caches.sh"
		set needsAdmin to false
		set runFlags to " --yes --no-restart"
		set doneNote to "Apps rebuild their caches automatically. A restart gives every app a fresh start."
	end if

	set scriptPath to POSIX path of (path to resource scriptName in directory "scripts")
	set baseCommand to "/bin/bash " & quoted form of scriptPath

	-- 1. Preview: nothing is changed
	try
		set preview to my runCommand(baseCommand & " --dry-run", needsAdmin)
	on error errText
		display dialog "The preview could not run:" & return & return & my tailText(errText, 1200) with title appTitle buttons {"OK"} default button 1 with icon stop
		return
	end try
	set answer to button returned of (display dialog "Preview (nothing has changed yet):" & return & return & my tailText(preview, 1500) with title appTitle buttons {"Cancel", "Run now"} default button "Run now" cancel button "Cancel" with icon caution)
	if answer is not "Run now" then return

	-- 2. Run
	try
		set output to my runCommand(baseCommand & runFlags, needsAdmin)
	on error errText
		display dialog "Something went wrong:" & return & return & my tailText(errText, 1200) with title appTitle buttons {"OK"} default button 1 with icon stop
		return
	end try
	set message to "Done." & return & return & my tailText(output, 1200)
	if doneNote is not "" then set message to message & return & return & doneNote
	display dialog message with title appTitle buttons {"OK"} default button 1 with icon note
end run

on runCommand(cmd, needsAdmin)
	if needsAdmin then
		return do shell script cmd & " 2>&1" with administrator privileges
	else
		return do shell script cmd & " 2>&1"
	end if
end runCommand

-- Keep dialogs readable: show the last part of long output
on tailText(t, maxLength)
	set t to t as text
	if (length of t) > maxLength then
		return "..." & (text ((length of t) - maxLength + 1) thru -1 of t)
	end if
	return t
end tailText
