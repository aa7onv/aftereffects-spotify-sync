#Requires AutoHotkey v2.0
#SingleInstance Force

DllCall("ole32\CoInitializeEx", "ptr", 0, "uint", 0x2)

AE_EXE := "AfterFX.exe"
configPath := A_ScriptDir "\config.ini"

; --- Load or create config ---
if !FileExist(configPath) {
    IniWrite("Spotify.exe", configPath, "Settings", "TargetExe")
    IniWrite("Spotify", configPath, "Settings", "TargetLabel")
}
TARGET_EXE := IniRead(configPath, "Settings", "TargetExe", "Spotify.exe")
TARGET_LABEL := IniRead(configPath, "Settings", "TargetLabel", "Spotify")

; --- Common presets people can pick without typing ---
PRESETS := Map(
    "Spotify",  "Spotify.exe",
    "Chrome",   "chrome.exe",
    "Firefox",  "firefox.exe",
    "Edge",     "msedge.exe",
    "OperaGX",  "opera.exe",
    "VLC",      "vlc.exe"
)

; --- Tray menu for switching target at runtime ---
TraySetIcon("*")
A_TrayMenu.Delete()
for label, exe in PRESETS
    A_TrayMenu.Add(label, SetTarget)
A_TrayMenu.Add()
A_TrayMenu.Add("Custom...", SetCustomTarget)
A_TrayMenu.Add()
A_TrayMenu.Add("Exit", (*) => ExitApp())
A_TrayMenu.Default := "Custom..."
UpdateTrayTip()

SetTarget(itemLabel, *) {
    global TARGET_EXE, TARGET_LABEL, configPath
    TARGET_EXE := PRESETS[itemLabel]
    TARGET_LABEL := itemLabel
    IniWrite(TARGET_EXE, configPath, "Settings", "TargetExe")
    IniWrite(TARGET_LABEL, configPath, "Settings", "TargetLabel")
    UpdateTrayTip()
}

SetCustomTarget(*) {
    global TARGET_EXE, TARGET_LABEL, configPath
    result := InputBox("Enter the process name (e.g. spotify.exe, chrome.exe):", "Custom target", "w300 h120", TARGET_EXE)
    if result.Result = "OK" && result.Value != "" {
        TARGET_EXE := Trim(result.Value)
        TARGET_LABEL := TARGET_EXE
        IniWrite(TARGET_EXE, configPath, "Settings", "TargetExe")
        IniWrite(TARGET_LABEL, configPath, "Settings", "TargetLabel")
        UpdateTrayTip()
    }
}

UpdateTrayTip() {
    global TARGET_LABEL
    A_IconTip := "AE Audio Ducker → " TARGET_LABEL
}

; --- Main loop (unchanged logic, just uses TARGET_EXE now) ---
aeWasPlaying := false
weSetPause := false
SetTimer(CheckLoop, 250)

CheckLoop() {
    global aeWasPlaying, weSetPause, TARGET_EXE

    aePid := ProcessExist(AE_EXE)
    aePlaying := aePid ? IsProcessAudioActive(aePid) : false

    if (aePlaying && !aeWasPlaying) {
        tgtPid := ProcessExist(TARGET_EXE)
        if (tgtPid && IsProcessAudioActive(tgtPid)) {
            MediaCmd(TARGET_EXE, 47)
            weSetPause := true
        }
    } else if (!aePlaying && aeWasPlaying) {
        if (weSetPause) {
            MediaCmd(TARGET_EXE, 46)
            weSetPause := false
        }
    }
    aeWasPlaying := aePlaying
}

MediaCmd(exe, cmd) {
    if WinExist("ahk_exe " exe)
        PostMessage(0x319, 0, cmd << 16, , "ahk_exe " exe)
}

GUID(str) {
    buf := Buffer(16, 0)
    DllCall("ole32\CLSIDFromString", "wstr", str, "ptr", buf)
    return buf
}

IsProcessAudioActive(pid) {
    static CLSID_MMDeviceEnumerator := GUID("{BCDE0395-E52F-467C-8E3D-C4579291692E}")
    static IID_IMMDeviceEnumerator   := GUID("{A95664D2-9614-4F35-A746-DE8DB63617E6}")
    static IID_IAudioSessionManager2 := GUID("{77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F}")
    static IID_IAudioSessionControl2 := GUID("{BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D}")

    if !pid
        return false

    playing := false
    enumerator := device := sessMgr := sessEnum := sessCtl := sessCtl2 := 0

    if DllCall("ole32\CoCreateInstance", "ptr", CLSID_MMDeviceEnumerator, "ptr", 0,
        "uint", 1, "ptr", IID_IMMDeviceEnumerator, "ptr*", &enumerator, "uint") != 0
        return false

    if ComCall(4, enumerator, "uint", 0, "uint", 1, "ptr*", &device) != 0 {
        ObjRelease(enumerator)
        return false
    }
    ObjRelease(enumerator)

    if ComCall(3, device, "ptr", IID_IAudioSessionManager2, "uint", 23, "ptr", 0, "ptr*", &sessMgr) != 0 {
        ObjRelease(device)
        return false
    }
    ObjRelease(device)

    if ComCall(5, sessMgr, "ptr*", &sessEnum) != 0 {
        ObjRelease(sessMgr)
        return false
    }
    ObjRelease(sessMgr)

    count := 0
    ComCall(3, sessEnum, "int*", &count)

    loop count {
        i := A_Index - 1
        if ComCall(4, sessEnum, "int", i, "ptr*", &sessCtl) != 0
            continue

        if ComCall(0, sessCtl, "ptr", IID_IAudioSessionControl2, "ptr*", &sessCtl2) = 0 {
            procId := 0
            if ComCall(14, sessCtl2, "uint*", &procId) = 0 && procId = pid {
                state := 0
                if ComCall(3, sessCtl2, "int*", &state) = 0 && state = 1
                    playing := true
            }
            ObjRelease(sessCtl2)
        }
        ObjRelease(sessCtl)
        if playing
            break
    }
    ObjRelease(sessEnum)
    return playing
}
