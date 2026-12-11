; Caps Lock → Hyper (Ctrl+Shift+Alt+Win), the same as Karabiner on the Mac.
; Hold Caps Lock and press another key to send Hyper+key. Caps Lock on its
; own does nothing.
;
; install.sh copies this file next to a portable AutoHotkey in
; %LOCALAPPDATA%\Programs\AutoHotkey, adds a "Hyper key" shortcut to the
; Windows Startup folder and starts it. Edit it here and rerun install.sh
; to update it.
;
; Windows also uses Hyper+D/L/N/O/P/T/W/X/Y to open Office apps, OneDrive
; and LinkedIn, so avoid binding those letters.

#Requires AutoHotkey v2.0
#SingleInstance Force

SetCapsLockState "AlwaysOff"

*CapsLock:: {
    if GetKeyState("LWin")      ; key repeat while held: already down
        return
    Send "{Blind}{LCtrl down}{LShift down}{LAlt down}{LWin down}"
}

*CapsLock up:: {
    ; vkE8 is an unassigned key. Tapping it before Win comes up stops
    ; Windows from opening the Start menu when Caps Lock is tapped alone.
    Send "{Blind}{vkE8}{LWin up}{LAlt up}{LShift up}{LCtrl up}"
}
