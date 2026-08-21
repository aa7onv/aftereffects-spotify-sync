#Requires AutoHotkey v2.0
#SingleInstance Force

DllCall("ole32\CoInitializeEx", "ptr", 0, "uint", 0x2)  ; COINIT_APARTMENTTHREADED

AE_EXE := "AfterFX.exe"
SPOTIFY_EXE := "Spotify.exe"

wasPlaying := false
SetTimer(CheckLoop, 250)

CheckLoop() {
    global wasPlaying
    playing := AE_IsPlayingAudio()
    if (playing && !wasPlaying)
        MediaCmd(SPOTIFY_EXE, 47)   ; APPCOMMAND_MEDIA_PAUSE
    else if (!playing && wasPlaying)
        MediaCmd(SPOTIFY_EXE, 46)   ; APPCOMMAND_MEDIA_PLAY
    wasPlaying := playing
}

MediaCmd(exe, cmd) {
    if WinExist("ahk_exe " exe)
        PostMessage(0x319, 0, (cmd | 0xF000) << 16, , "ahk_exe " exe)
}

GUID(str) {
    buf := Buffer(16, 0)
    DllCall("ole32\CLSIDFromString", "wstr", str, "ptr", buf)
    return buf
}

AE_IsPlayingAudio() {
    static CLSID_MMDeviceEnumerator := GUID("{BCDE0395-E52F-467C-8E3D-C4579291692E}")
    static IID_IMMDeviceEnumerator   := GUID("{A95664D2-9614-4F35-A746-DE8DB63617E6}")
    static IID_IAudioSessionManager2 := GUID("{77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F}")
    static IID_IAudioSessionControl2 := GUID("{BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D}")

    pid := ProcessExist(AE_EXE)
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
            ComCall(14, sessCtl2, "uint*", &procId)
            if (procId = pid) {
                state := 0
                ComCall(3, sessCtl2, "int*", &state)  ; 1 = Active
                if (state = 1)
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
