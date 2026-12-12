#Requires AutoHotkey v2.0
#SingleInstance Force
;@Ahk2Exe-SetVersion 5.8.0.0
;@Ahk2Exe-SetName 경험치미터기 (미터기 전용)
;@Ahk2Exe-SetDescription 바람의나라 경험치 미터기 (넘락 없음)
;@Ahk2Exe-SetCompanyName 퀘몽
;@Ahk2Exe-SetCopyright 제작: 퀘몽
;@Ahk2Exe-SetMainIcon icon.ico
CoordMode "Mouse", "Screen"
METER_ONLY := true
NoSend(*) => 0
if !A_IsCompiled && FileExist(A_ScriptDir "\icon.ico")
    TraySetIcon A_ScriptDir "\icon.ico"

; ==========================================================
;  경험치미터기 (미터기 전용 공개 소스, AutoHotkey v2) — 키를 누르는 기능은 없어요
;  모두의 사냥터 순위 코드와 업데이트 서버 주소(server.ahk)는 빠져 있어서, 소스로 실행하면 미터기만 동작해요
;  [경험치 미터기] 게임 창 오른쪽 아래의 경험치·체력·마력을 자동으로 읽어서
;                  시간당·분당·초당 경험치, 다음 승급까지 남은 시간, 사냥터별 기록을 보여줍니다.
;  Ctrl+Shift+M : 큰 창 ↔ 미니 바     Ctrl+Alt+Q : 종료
; ==========================================================
GameExe   := "msw.exe"

; ---------- 저장된 설정 불러오기 ----------
IniFile := A_ScriptDir "\경험치미터기.ini"
if !FileExist(IniFile) && FileExist(A_ScriptDir "\바람도우미.ini")   ; 예전 이름(바람도우미) 설정 가져오기
    try FileCopy A_ScriptDir "\바람도우미.ini", IniFile
; ---------- 단축키 (설정 창에서 바꿀 수 있음) ----------
MiniKey     := "^+m"     ; 큰 창 ↔ 미니 바
ExitKey     := "^!q"     ; 도우미 종료
MStartKey   := ""        ; 측정 시작 (기본은 없음, 설정 창에서 정함)
MStopKey    := ""        ; 측정 종료
KeyNames := [["큰 창 ↔ 미니 바", "MiniKey", "화면전환"], ["미터기 종료", "ExitKey", "종료"]
           , ["측정 시작", "MStartKey", "측정시작"], ["측정 종료", "MStopKey", "측정종료"]]
for kn in KeyNames
    %kn[2]% := IniRead(IniFile, "단축키", kn[3], %kn[2]%)

; ================= 설정 창 =================
OpenSettings(*) {
    global SetGui, NewKeys
    global MiniKey, ExitKey, MStartKey, MStopKey
    try SetGui.Destroy()
    NewKeys := Map()
    for kn in KeyNames
        NewKeys[kn[2]] := %kn[2]%
    SetGui := Gui("+AlwaysOnTop", "경험치미터기(제작:퀘몽) 설정")
    SetGui.SetFont("s10", "맑은 고딕")
    chatEdit := "", targetEdit := ""
    shareChk := {Value: ""}
    netChk := SetGui.AddCheckbox("y+10 w380" (NetOff ? " Checked" : ""), "인터넷 연결 끄기 (미터기만 혼자 쓰기)")
    SetGui.SetFont("s9 c666666")
    SetGui.AddText("y+2 w380", "체크하면 순위·이름표·업데이트를 받지 않고, 기록도 안 보내요.`n※ 체크 안 해도 제작자는 내 IP를 볼 수 없어요. (사용법.txt 참고)")
    SetGui.SetFont("s10 c000000")
    autoChk := SetGui.AddCheckbox("y+10 w380" (AutoStopMin ? " Checked" : ""), "경험치가 " (AutoStopMin || 3) "분 동안 안 오르면 측정 자동 종료")
    SetGui.SetFont("s9 c666666")
    SetGui.AddText("y+2 w380", "멈춘 결과는 마지막으로 경험치가 오른 때까지만 계산해요. (쉰 시간 빼고)")
    SetGui.SetFont("s10 c000000")
    startChk := SetGui.AddCheckbox("y+10 w380" (AutoStart ? " Checked" : ""), "경험치가 오르기 시작하면 측정 자동 시작")
    SetGui.SetFont("s9 c666666")
    SetGui.AddText("y+2 w380", "켜거나 [측정 시작]을 누른 뒤 경험치가 처음 오를 때부터 시간을 세요.`n자동 종료로 멈춘 뒤 다시 오르면 새로 재요. ([측정 종료]를 누른 건 그대로)")
    SetGui.SetFont("s10 c000000")

    SetGui.SetFont("s10 bold")
    SetGui.AddText("y+16", "단축키")
    SetGui.SetFont("s9 norm c666666")
    SetGui.AddText("y+2 w380", "[바꾸기]를 누른 뒤 원하는 키를 누르세요. Ctrl·Shift·Alt 조합도 돼요. (Esc: 취소)`n[지우기]를 누르면 그 기능은 단축키 없이 버튼으로만 써요.")
    SetGui.SetFont("s10 norm c000000")
    for kn in KeyNames {
        SetGui.AddText("xm y+8 w150 h26 0x200", kn[1])
        e := SetGui.AddEdit("x+4 yp w110 h26 ReadOnly Center", KeyDisp(NewKeys[kn[2]]))
        SetGui.AddButton("x+6 yp w60 h26", "바꾸기").OnEvent("Click", CaptureKey.Bind(kn[2], e))
        SetGui.AddButton("x+4 yp w48 h26", "지우기").OnEvent("Click", ClearKey.Bind(kn[2], e))
    }
    SetGui.AddButton("xm y+10 w380 h26", "단축키 기본값으로").OnEvent("Click", ResetKeys)
    saveBtn := SetGui.AddButton("xm y+16 w120 Default", "저장")
    saveBtn.OnEvent("Click", (*) => SaveSettings("", "", "", true, shareChk.Value, netChk.Value, autoChk.Value, startChk.Value))
    SetGui.AddButton("x+8 w120", "취소").OnEvent("Click", (*) => SetGui.Destroy())
    SetGui.Show()
}

CaptureKey(name, edit, *) {
    SetGui.Opt("+OwnDialogs")                      ; 알림창이 설정 창 뒤에 숨지 않게
    old := edit.Value
    edit.Value := "키를 누르세요…"
    Suspend true                                   ; 누르는 동안 도우미 단축키 잠시 멈춤
    ih := InputHook("L0 T8")
    ih.KeyOpt("{All}", "E")
    ih.KeyOpt("{LCtrl}{RCtrl}{LShift}{RShift}{LAlt}{RAlt}{LWin}{RWin}", "-E")
    ih.Start(), ih.Wait()
    Suspend false
    key := ih.EndKey
    if ih.EndReason != "EndKey" || key = "Escape" || key = "" {
        edit.Value := old
        return
    }
    if key = "Escape"
        key := "Esc"
    mods := (GetKeyState("Ctrl") ? "^" : "") (GetKeyState("Shift") ? "+" : "") (GetKeyState("Alt") ? "!" : "") (GetKeyState("LWin") || GetKeyState("RWin") ? "#" : "")
    full := mods key
    for other, v in NewKeys
        if other != name && v = full && !(name ~= "ChuldooKey|GameChulKey" && other ~= "ChuldooKey|GameChulKey") {
            MsgBox KeyDisp(full) " 키는 이미 다른 기능에 쓰고 있어요.", "단축키", "Icon!"
            edit.Value := old
            return
        }
    NewKeys[name] := full
    edit.Value := KeyDisp(full)
}

ClearKey(name, edit, *) {
    NewKeys[name] := ""
    edit.Value := KeyDisp("")
}

ResetKeys(*) {
    global NewKeys
    def := Map("MiniKey", "^+m", "ExitKey", "^!q", "MStartKey", "", "MStopKey", "")
    for k, v in def
        NewKeys[k] := v
    SaveSettings("", "", "", false)
    OpenSettings()
}

SaveSettings(chatText, target, wait, close := true, share := "", net := "", autoStop := "", startOpt := "") {
    global ShareOn, NetOff, UpdHash, AutoStopMin, LastGainT, AutoStart, WaitGain
    if startOpt != "" {
        AutoStart := startOpt ? 1 : 0
        IniWrite AutoStart, IniFile, "측정", "자동시작"
        if !AutoStart
            WaitGain := false
    }
    if autoStop != "" {
        AutoStopMin := autoStop ? (AutoStopMin || 3) : 0
        IniWrite AutoStopMin, IniFile, "측정", "자동종료분"
        LastGainT := A_TickCount
    }
    netChanged := net != "" && net != NetOff
    if net != "" && net {                  ; 끄는 거면 먼저 막아서 아래에서 아무것도 안 보내게
        NetOff := 1
        IniWrite 1, IniFile, "공유", "인터넷끄기"
    }
    if netChanged {
        if net {                           ; 인터넷 끔: 업데이트 알림·순위 표시 지움
            UpdHash := "", UpdShow(false)
            MiniRankLoad()
        } else {                           ; 다시 켬: 바로 받아 옴
            NetOff := 0
            IniWrite 0, IniFile, "공유", "인터넷끄기"
            LoadNames(), MiniRankLoad(), UpdCheck()
        }
    }
    global MiniKey, ExitKey, MStartKey, MStopKey
    ; 단축키
    for kn in KeyNames {
        v := NewKeys[kn[2]]
        %kn[2]% := v
        IniWrite v, IniFile, "단축키", kn[3]
    }
    try SetGui.Opt("+OwnDialogs")
    try RegisterKeys()
    catch as e
        MsgBox "단축키를 등록하지 못했어요: " e.Message, "단축키", "Icon!"
    if close {
        SetGui.Destroy()
        Tip("설정 저장됨")
    }
}


Tip(msg) {
    ToolTip msg
    SetTimer () => ToolTip(), -1200
}


; ================= 단축키 등록 =================
; 측정 시작·종료 키는 게임 창에서만 작동하고, 게임 밖에서는 원래 기능 그대로예요.
RegKeys := []
RegisterKeys() {
    global RegKeys
    for r in RegKeys {                      ; 예전 키 끄기
        if r[1]
            HotIfWinActive "ahk_exe " GameExe
        else
            HotIfWinActive
        try Hotkey r[2], "Off"
    }
    RegKeys := []
    ; 비워 둔(지운) 키는 등록하지 않음
    HotIfWinActive "ahk_exe " GameExe
    if MStartKey != ""                     ; 측정 시작·종료는 게임 창에서만 (재는 중 시작은 두 번 눌러야 함)
        RegKeys.Push([1, "$" MStartKey]),   Hotkey("$" MStartKey, MeasureStart, "On")
    if MStopKey != ""
        RegKeys.Push([1, "$" MStopKey]),    Hotkey("$" MStopKey, MeasureStop, "On")
    HotIfWinActive
    if MiniKey != ""
        RegKeys.Push([0, MiniKey]),         Hotkey(MiniKey, (*) => SwitchMode(!MiniMode), "On")
    if ExitKey != ""
        RegKeys.Push([0, ExitKey]),         Hotkey(ExitKey, (*) => SafeExit(false), "On")
}
; "^+m" → "Ctrl+Shift+M" 처럼 보기 좋게
KeyDisp(k) {
    out := ""
    while RegExMatch(k, "^[\^+!#]", &m) {
        out .= Map("^", "Ctrl+", "+", "Shift+", "!", "Alt+", "#", "Win+")[m[0]]
        k := SubStr(k, 2)
    }
    if k = "" && out = ""
        return "(없음)"
    return out (StrLen(k) = 1 ? StrUpper(k) : k)
}


; ---------- 메뉴 열기 ----------
; 포커스를 안 뺏는 창(+E0x08000000)에서 연 메뉴는 Windows가 앞에 두지 않아서,
; 게임이 앞에 있으면 항목을 눌러도 안 먹고 그냥 닫힐 때가 있음 (제보: 메뉴 "미니 바로 작게"가 안 됨)
; → 메뉴를 여는 동안만 도우미 창을 앞으로 가져오고, 닫히면 원래 창(게임)으로 돌려줌
MenuKeep := ""
ShowMenu(m, g := "") {
    global MenuKeep
    ; ★ 메뉴를 전역에 붙잡아 둠: 고른 항목의 신호(WM_COMMAND)는 Show가 끝난 뒤에 처리되는데,
    ;   그때 지역 변수 메뉴가 이미 지워져 있으면 항목을 못 찾아서 아무 일도 안 일어났음 (≡ 메뉴 전체가 안 되던 원인)
    MenuKeep := m
    g := IsObject(g) ? TopGui(g) : MiniMode ? Mini : FullHost
    prev := WinExist("A")
    try g.Opt("-E0x08000000")
    try WinActivate "ahk_id " g.Hwnd
    m.Show()
    try g.Opt("+E0x08000000")        ; 메뉴 동작이 창을 다시 만들었으면 g는 없어졌을 수 있음
    if prev && prev != g.Hwnd
        SetTimer () => MenuBackTo(prev), -200
}
MenuBackTo(prev) {
    a := WinExist("A")
    ; 메뉴로 연 설정 창·알림 창이 앞에 있으면 그대로 둠
    if a && WinGetPID(a) = DllCall("GetCurrentProcessId") && a != FullHost.Hwnd && a != Mini.Hwnd && !(IsObject(Pad) && a = Pad.Hwnd)
        return
    if WinExist("ahk_id " prev)
        try WinActivate "ahk_id " prev
}
; ================= 종료 =================
SafeExit(ask := true, *) {
    if ask {
        OwnDlg()
        if MsgBox("경험치미터기를 종료할까요?", "경험치미터기 종료", "YesNo Icon? 0x40000") != "Yes"
            return
    }
    ExitApp
}



; #################### 경험치 미터기 ####################


; ==========================================================
;  바람의나라 경험치 미터기 (AutoHotkey v2)
;  게임 화면의 경험치 숫자를 몇 초마다 읽어서(게임 글꼴 모양 비교 방식)
;  실시간으로 획득량 · 시간당 경험치 · 목표까지 남은 시간을 보여줍니다.
;
;  기본: 게임 창 오른쪽 아래 상태창에서 경험치 줄을 자동으로 찾아 읽음 (설정 필요 없음)
;  아래 체력·마력 막대 숫자도 읽어서, 가득 찼을 때 값(=총체력·총마력)으로 다음 승급까지 남은 경험치를 자동 계산
;  [영역] : 직접 드래그해서 범위를 정하고 싶을 때   [자동] : 다시 자동 모드로
;  Ctrl+Alt+M : 미터기 종료
; ==========================================================

Interval  := 3          ; 몇 초마다 읽을지
RecentMin := 1          ; 초당·분당 속도를 최근 몇 분 기준으로 볼지
MaxJump   := 200000000        ; 한 번 읽을 때 이보다 크게 오르면 잘못 읽은 걸로 보고 무시 (2억)

OcrMode := "", OcrLastImg := 0
OcrExp := "", OcrMap := "", OcrStat := "", OcrStatNew := false, OcrN := 0, OcrMapR := [0, 0, 0, 0], OcrCli := [0, 0, 0, 0]
OcrDebug := Integer(IniRead(IniFile, "디버그", "그림", 0))   ; 1 = 읽은 화면을 %TEMP%\expm_*_raw.png로 저장
ExpLog := Integer(IniRead(IniFile, "디버그", "경험치기록", 0)) ; 1 = 읽을 때마다 %TEMP%\expm_exp.txt 에 한 줄 (뻥튀기 원인 찾기, 2026-12-09)
OcrFake  := IniRead(IniFile, "디버그", "경험치그림", "")      ; 시험용: 화면 대신 이 그림에서 경험치를 읽음
loop files A_Temp "\expm_*.*"                                 ; 예전 버전(PowerShell 방식)이 남긴 임시 파일 정리
    if A_LoopFileName != "expm_lock.txt"                          ; 넘락 기록(시험용)은 다시 켜도 남김
        try FileDelete A_LoopFileFullPath

RX := Integer(IniRead(IniFile, "영역", "x", 0)), RY := Integer(IniRead(IniFile, "영역", "y", 0))
RW := Integer(IniRead(IniFile, "영역", "w", 0)), RH := Integer(IniRead(IniFile, "영역", "h", 0))
GoalLeft0 := Number(IniRead(IniFile, "목표", "남은", 0))
GoalName  := IniRead(IniFile, "목표", "이름", "목표")
AutoMode  := Integer(IniRead(IniFile, "영역", "자동", 1))
RegClient := StrSplit(IniRead(IniFile, "영역", "창", ""), ",")
RegClient := RegClient.Length = 4 ? RegClient : ""
; ---------- 모두의 사냥터 순위 (구글 시트로 기록 보내기) ----------
; 서버(구글 시트 Apps Script 웹 앱) 주소는 server.ahk 에 따로 둠 — 공개 소스에는 그 파일이 없어서
; 순위·업데이트 없이 미터기만 돌아요. (server.ahk 한 줄: ShareUrlDef := "https://script.google.com/macros/s/…/exec")
ShareUrlDef := ""
#Include *i server.ahk
ShareUrl  := IniRead(IniFile, "공유", "주소", ShareUrlDef)
NetOff    := Integer(IniRead(IniFile, "공유", "인터넷끄기", 0)) ; 1 = 인터넷에 아예 안 붙음 (순위·이름표·업데이트·보내기 모두 멈춤)
Party     := Integer(IniRead(IniFile, "공유", "파티", 0))
ServerAlias := Map()        ; 시트 '이름고침' 표 (틀린 이름 → 바른 이름). ini [공유이름]에 저장해 두고 켤 때 씀
try {
    for line in StrSplit(IniRead(IniFile, "공유이름"), "`n")
        if (p := InStr(line, "="))
            ServerAlias[SubStr(line, 1, p - 1)] := SubStr(line, p + 1)
}
; 시트 '바른이름' 목록 (2026-12-09). 읽은 사냥터 이름을 가장 비슷한 바른 이름으로 바꿀 때 씀. ini [공유바른이름] 목록=이름|이름…
ServerCanon := []
try {
    for s in StrSplit(IniRead(IniFile, "공유바른이름", "목록", ""), "|")
        if s != ""
            ServerCanon.Push(s)
}
CanonMemo := Map()
ShareVer := "5.8"
DefGame  := "바람의나라 Re:리파인"
CurGame  := IniRead(IniFile, "공유", "게임", DefGame)   ; 게임 창 제목에서 읽은 게임 이름 (ReadGame)
CurMap := "알 수 없음", PendMap := ""
MapStat := Map()                       ; 사냥터 이름 → [경험치, 초]
MapDirty := Map()                      ; 바뀐 뒤 아직 ini에 안 쓴 사냥터 (SaveMapStats는 이것만 씀)
LastTickT := 0
Job       := IniRead(IniFile, "캐릭터", "직업", "도사")
TierFix   := IniRead(IniFile, "캐릭터", "차수", "")     ; "" = 총체력·총마력으로 자동, 아니면 직접 고른 차수 이름
CurHP     := Integer(IniRead(IniFile, "캐릭터", "체력", 0))
CurMP     := Integer(IniRead(IniFile, "캐릭터", "마력", 0))
; 목표 체력·마력 (최고 차수 뒤에도 남은 경험치를 계산, 0 = 안 정함, 최대 1억)
GoalHP    := Integer(IniRead(IniFile, "목표", "체력", 0))
GoalMP    := Integer(IniRead(IniFile, "목표", "마력", 0))
; 승급 기준 (도감): [이름, 체력, 마력]
; 차수별 승급 기준: [명칭, 기준 체력, 기준 마력, 승급 필요 경험치(억)] — 바람의나라 리파인 도감 (2026-12-06 서버 자료)
;   승급 필요 경험치 = 바로 앞 차수 기준에서 이번 차수 기준까지. 1~3차는 '체력 50 = 1,000만, 마력 25 = 1,000만'과 똑같고,
;   4차는 그보다 훨씬 많이 들어서(예: 전사 검성 1,600억이 아니라 7,200억) 도감 숫자를 그대로 씀
Tiers := Map(
    "도사",   [["도인", 25000, 25000, 150], ["명인", 80000, 70000, 290], ["진인", 250000, 250000, 1060], ["진선", 600000, 750000, 4900]],
    "주술사", [["술사", 30000, 20000, 140], ["현사", 90000, 60000, 280], ["현인", 140000, 230000, 780], ["현자", 600000, 830000, 7400]],
    "전사",   [["검객", 70000, 0, 140], ["검제", 200000, 0, 260], ["검황", 600000, 0, 800], ["검성", 1400000, 0, 7200]],
    "도적",   [["자객", 65000, 0, 130], ["진검", 220000, 0, 310], ["귀검", 600000, 0, 760], ["태성", 1400000, 0, 7200]])   ; 1 = 게임 창 오른쪽 아래 상태창을 자동으로 봄

StartT := A_TickCount, Gain := 0, LastExp := "", Paused := false, PauseT := 0, GainAtGoal := 0, ExpManual := false
LastGainT := A_TickCount                                       ; 마지막으로 경험치가 오른 때
AutoStopMin := Integer(IniRead(IniFile, "측정", "자동종료분", 3)) ; 이 분 동안 안 오르면 측정 자동 종료 (0 = 안 함)
; 측정 자동 시작 (5.2): 켜거나 [측정 시작]을 누른 뒤 경험치가 처음 오를 때부터 시간을 셈(WaitGain),
;   자동 종료로 멈춘 뒤 경험치가 다시 오르면 새로 재기 시작. [측정 종료]를 직접 누른 건 결과를 보려는 거라 그대로 둠.
AutoStart := Integer(IniRead(IniFile, "측정", "자동시작", 1))
WaitGain := AutoStart ? true : false
PausedBy := ""                         ; "auto" = 자동 종료로 멈춤, "manual" = [측정 종료]를 눌러 멈춤
Hist := [[A_TickCount, 0]]   ; [틱, 누적획득]
if !Tiers.Has(Job)           ; ini의 직업 값이 이상하면 도사로 (메뉴에서 오류 나지 않게)
    Job := "도사"

; ================= 화면 (시안 A·C: 다크 미터기 ↔ 미니 바) =================
; 두 창이 같은 정보를 보여 주고 [작게] / [크게] 또는 Ctrl+Shift+M 으로 바꿔요.
; +E0x08000000 : 클릭해도 게임 포커스를 뺏지 않음
ACC      := IniRead(IniFile, "화면", "강조색", "7EE07A")
C_WIN    := "14161A", C_HEAD := "0D0F12", C_LINE := "262A31", C_CARD := "1B1E23"
C_KEY    := "1D2026", C_KEYTXT := "C4C9D1", C_ONTXT := "0D0F12"
C_SUB    := "8A919C", C_TXT := "E6E8EB", C_BTN := "1B1E23", C_BTNTXT := "D5D9DF"
MiniMode := Integer(IniRead(IniFile, "화면", "미니", 0))
NoDrag   := Map()            ; 눌렀을 때 창을 끌지 않을 컨트롤(버튼)
SparkVals := [0, 0, 0, 0, 0, 0, 0, 0]

TT(g, x, y, w, h, text, font := "s9", color := "", bg := "", opt := "", face := "맑은 고딕") {
    ; 글자 품질을 늘 적어 줌: 안 적으면 앞서 아이콘 버튼이 쓴 q3(다듬기 없음)가 그대로 남아서 모든 글자가 자글자글해짐
    if !RegExMatch(font, "\bq\d")
        font .= " q5"
    g.SetFont(ScaleFont(font) " c" (color = "" ? C_TXT : color), face)
    t := g.AddText(Format("x{} y{} w{} h{} {} {}", SC(x), SC(y), SC(w), SC(h), bg = "" ? "BackgroundTrans" : "Background" bg, opt), text)
    return t
}
Btn(g, x, y, w, h, text, fn, bg := "", fg := "", font := "s9 bold") {
    t := TT(g, x, y, w, h, text, font, fg = "" ? C_BTNTXT : fg, bg = "" ? C_BTN : bg, "Center 0x200")
    t.OnEvent("Click", fn)
    NoDrag[t.Hwnd] := 1
    BtnFn[t.Hwnd] := [t, fn]
    return t
}
; 글자(Text) 버튼은 더블클릭하면 Windows가 글자를 클립보드에 복사해 버림 (예: "측정 종료")
; → 더블클릭 메시지를 막고, 대신 한 번 더 누른 것으로 처리
BtnFn := Map()
; ─ □ × 창 버튼 세 개 (Windows 창처럼: 평소엔 바탕과 같은 색, 마우스를 올리면 음영)
; isMini = 지금 작은 화면인지(지금 화면 버튼은 흐린 글자), bg = 그 창 바탕색
WinBtnInfo := Map()          ; hwnd → [컨트롤, 평소 바탕, 평소 글자, 올렸을 때 바탕, 올렸을 때 글자] (아이콘 버튼 모두)
WinBtnHover := 0
; 버튼은 두 개: [화면 바꾸기] + [✕ 종료]
;   큰 화면일 때 = 겹친 창 모양(작게, Windows '이전 크기로' 아이콘)  /  작은 화면일 때 = 네모 하나(크게, '최대화' 아이콘)
;   (─ 모양은 '최소화'로 착각할 수 있어서 안 씀) — 글꼴 Segoe MDL2 Assets (Windows 10·11 기본)
WinBtns(g, x, y, w, h, isMini, bg) {
    IconBtn(g, x,     y, w, h, isMini ? 0xE922 : 0xE923, (*) => SwitchMode(isMini ? 0 : 1), bg, , , isMini ? "크게" : "작게")
    IconBtn(g, x + w, y, w, h, 0xE8BB, (*) => SafeExit(true), bg, "C42B1C", , "끄기")      ; ✕ (Windows 닫기 아이콘)
}
; 아이콘 버튼 하나 (Segoe MDL2 Assets 글꼴, Windows 10·11 기본)
;   모두 10px(s7.5). 선 아이콘은 번짐 없는 1px 선(q3), 톱니바퀴처럼 촘촘한 건 회색 번짐(q4)으로 해야 크기가 고르게 보임
IconBtn(g, x, y, w, h, cp, fn, bg, hoverBg := "2C3037", q := "q3", tip := "") {
    b := Btn(g, x, y, w, h, Chr(cp), fn, bg, "B8BEC7", "s7.5 " q)
    b.SetFont(, "Segoe MDL2 Assets")
    WinBtnInfo[b.Hwnd] := [b, bg, "B8BEC7", hoverBg, "FFFFFF", tip]     ; 6칸 = 글자 아이콘
    return b
}
; 그림 아이콘 버튼 (톱니바퀴 두 개 = 설정). 평소·마우스 올림 그림을 미리 그려 두고 바꿔 끼움
GearBtn(g, x, y, w, h, fn, bg, tip := "") {
    hn := GearIcon(SC(w), SC(h), bg, "B8BEC7", 15 * Z)
    hh := GearIcon(SC(w), SC(h), "2C3037", "FFFFFF", 15 * Z)
    GearBmps.Push(hn, hh)
    p := g.AddPicture(Format("x{} y{} w{} h{}", SC(x), SC(y), SC(w), SC(h)), "HBITMAP:*" hn)
    p.OnEvent("Click", fn)
    NoDrag[p.Hwnd] := 1
    BtnFn[p.Hwnd] := [p, fn]
    WinBtnInfo[p.Hwnd] := [p, bg, "", "", "", tip, [hn, hh]]
    return p
}
; 톱니바퀴 두 개(큰 것 왼쪽 아래 + 작은 것 오른쪽 위)를 GDI+로 4배 크게 그린 뒤 줄여서 매끈하게 → HBITMAP
GearIcon(w, h, bg, fg, size := 15) {
    static tok := 0
    if !tok {
        DllCall("LoadLibrary", "str", "gdiplus", "ptr")
        si := Buffer(24, 0), NumPut("uint", 1, si)
        DllCall("gdiplus\GdiplusStartup", "ptr*", &tok, "ptr", si, "ptr", 0)
    }
    k := A_ScreenDPI / 96                       ; 화면 배율만큼 실제 픽셀로 그림
    pw := Round(w * k), ph := Round(h * k)
    S := 4, BW := pw * S, BH := ph * S
    cb := 0xFF000000 | Integer("0x" bg), cf := 0xFF000000 | Integer("0x" fg)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", BW, "int", BH, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &big := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", big, "ptr*", &gr := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "ptr", gr, "int", 4)
    DllCall("gdiplus\GdipGraphicsClear", "ptr", gr, "uint", cb)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", cf, "ptr*", &bf := 0)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", cb, "ptr*", &bb := 0)
    u := size * k * S, ox := (BW - u) / 2, oy := (BH - u) / 2
    gears := [[0.38, 0.62, 0.38, 8, 0.0], [0.79, 0.24, 0.23, 6, 0.26]]   ; 가운데 x·y, 바깥 반지름, 톱니 수, 돌림
    for gg in gears
        GearShape(gr, bf, ox + u * gg[1], oy + u * gg[2], u * gg[3], gg[4], gg[5])
    for gg in gears                              ; 가운데 구멍 (바탕색)
        r := u * gg[3] * 0.36, DllCall("gdiplus\GdipFillEllipse", "ptr", gr, "ptr", bb, "float", ox + u * gg[1] - r, "float", oy + u * gg[2] - r, "float", 2 * r, "float", 2 * r)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", bf), DllCall("gdiplus\GdipDeleteBrush", "ptr", bb)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", gr)
    ; 줄이기
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", pw, "int", ph, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &sm := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", sm, "ptr*", &g2 := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g2, "int", 7)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g2, "int", 4)
    DllCall("gdiplus\GdipDrawImageRectI", "ptr", g2, "ptr", big, "int", 0, "int", 0, "int", pw, "int", ph)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g2)
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "ptr", sm, "ptr*", &hbm := 0, "uint", cb)
    DllCall("gdiplus\GdipDisposeImage", "ptr", sm), DllCall("gdiplus\GdipDisposeImage", "ptr", big)
    return hbm
}
GearShape(gr, br, cx, cy, ro, n, rot) {
    ri := ro * 0.72                              ; 톱니 뿌리 반지름
    step := 2 * 3.14159265 / n, ho := step * 0.22, hi := step * 0.32
    pts := Buffer(n * 4 * 8)
    loop n {
        a := rot + (A_Index - 1) * step, o := (A_Index - 1) * 32
        for j, pr in [[ri, a - hi], [ro, a - ho], [ro, a + ho], [ri, a + hi]]
            NumPut("float", cx + Cos(pr[2]) * pr[1], "float", cy + Sin(pr[2]) * pr[1], pts, o + (j - 1) * 8)
    }
    DllCall("gdiplus\GdipFillPolygon", "ptr", gr, "ptr", br, "ptr", pts, "int", n * 4, "int", 0)
    r := ri * 1.02
    DllCall("gdiplus\GdipFillEllipse", "ptr", gr, "ptr", br, "float", cx - r, "float", cy - r, "float", 2 * r, "float", 2 * r)
}
; 마우스를 0.5초 올려 두면 버튼 이름을 작게 보여 줌
WinBtnTip() {
    if WinBtnHover && WinBtnInfo.Has(WinBtnHover) && WinBtnInfo[WinBtnHover][6] != ""
        ToolTip WinBtnInfo[WinBtnHover][6], , , 3
}
; 마우스가 창 버튼 위에 오면 음영, 벗어나면 원래대로
OnMessage(0x200, WinBtnMove)
WinBtnMove(wParam, lParam, msg, hwnd) {
    global WinBtnHover
    if !WinBtnInfo.Has(hwnd) || WinBtnHover = hwnd
        return
    WinBtnLeave()
    WinBtnHover := hwnd
    i := WinBtnInfo[hwnd]
    WinBtnLook(i, true)
    SetTimer WinBtnCheck, 50
    SetTimer WinBtnTip, -500
}
WinBtnCheck() {
    MouseGetPos , , , &c, 2
    if c != WinBtnHover
        WinBtnLeave()
}
WinBtnLeave() {
    global WinBtnHover
    SetTimer WinBtnCheck, 0
    SetTimer WinBtnTip, 0
    ToolTip , , , 3
    if WinBtnHover && WinBtnInfo.Has(WinBtnHover)
        WinBtnLook(WinBtnInfo[WinBtnHover], false)
    WinBtnHover := 0
}
; 버튼 모양 바꾸기: 글자 아이콘은 색만, 그림 아이콘은 그림을 바꿔 끼움
WinBtnLook(i, hover) {
    if i.Length >= 7
        i[1].Value := "HBITMAP:*" i[7][hover ? 2 : 1]
    else
        hover ? Paint(i[1], i[4], i[5]) : Paint(i[1], i[2], i[3])
}
OnMessage(0x203, BtnDblClick)
BtnDblClick(wParam, lParam, msg, hwnd) {
    if !BtnFn.Has(hwnd)
        return
    b := BtnFn[hwnd]
    if b[1].Visible && b[1].Enabled
        SetTimer () => b[2](b[1], ""), -1
    return 0
}

; ---------- 큰 창 (A · 다크 미터기) ----------
; 큰 창은 BuildUI()로 만들고, 크기를 바꾸거나 분리·합치기를 하면 Rebuild()로 다시 만들어요 (재던 측정은 그대로).
;   ZM = 큰 창(합친 창, 또는 분리했을 때 미터기 창) 크기 %, ZP = 분리한 키패드 창 크기 %
;   SplitMode = 키패드와 미터기를 따로 띄우기, Folded = 아래 상세 정보(사냥터·순위·경험치 줄) 접기
ZM        := Integer(IniRead(IniFile, "화면", "크기", 100))
ZP        := Integer(IniRead(IniFile, "화면", "키패드크기", 100))
SplitMode := Integer(IniRead(IniFile, "화면", "분리", 0))
if METER_ONLY
    SplitMode := 1               ; 미터기 전용: 키패드는 숨긴 창에만 만들고 안 띄움 (미터기 창 = 분리했을 때 모양)
Folded    := Integer(IniRead(IniFile, "화면", "접기", 0))
; 항상 위 (기본 켬). 끄면 보통 창처럼 게임 창 뒤로 갈 수 있고, 작업 표시줄에 나타남(눌러서 다시 앞으로)
OnTop     := Integer(IniRead(IniFile, "화면", "항상위", 1))
; ⚠ +ToolWindow는 쓰지 않음: OBS '윈도우 캡처' 목록에서 빠져서 방송에 못 띄움(2026-12-08). 그래서 항상 위여도 작업 표시줄에 나옴(E0x40000)
WinOpt() => (OnTop ? "+AlwaysOnTop" : "-AlwaysOnTop") " +E0x40000 -Caption +E0x08000000 +Border"
Z := 1                      ; 지금 만드는 창의 배율 (TT·Btn이 좌표·글자 크기에 곱함)
Pad := ""                    ; 분리했을 때 키패드 창
GearBmps := []
FW := 420
FH_OPEN := 904, FH_FOLD := 638          ; 합친 창 높이 (펼침 / 접음)
FH_OPEN -= 148                       ; 순위 칸이 없어서 그만큼 짧게
M_DY := 390 - 56                         ; 분리하면 미터기 부분이 이만큼 위로 올라감
SC(v) => Max(v > 0 ? 1 : 0, Round(v * Z))
ScaleFont(f) {
    if Z = 1 || !RegExMatch(f, "\bs(\d+(?:\.\d+)?)", &m)
        return f
    return StrReplace(f, m[0], "s" Round(m[1] * Z * 2) / 2, , , 1)
}
FullHost := "", Full := ""
; 창 번호로 쓸 진짜 바깥 창 (큰 창은 바깥 창 FullHost 안에 Full이 들어 있음)
TopGui(g) => (IsObject(FullHost) && IsObject(Full) && g = Full) ? FullHost : g
; 큰 창 보이기 (바깥 창 + 안쪽 내용 같은 크기)
ShowFull(opt := "") {
    w := Round(FW * ZM / 100), h := Round(FullH() * ZM / 100)
    FullHost.Show(opt " w" w " h" h " NoActivate")
    Full.Show("x0 y0 w" w " h" h " NoActivate")
}
FullH() => (Folded ? (SplitMode ? FH_FOLD - M_DY : FH_FOLD) : (SplitMode ? FH_OPEN - M_DY : FH_OPEN)) - (METER_ONLY ? 38 : 0)

BuildUI() {
    global
    ; ===== 큰 창 (합친 창 / 분리했을 때는 미터기 창) =====
    Z := ZM / 100
    ; 바깥 창(FullHost)은 처음 한 번만 만들고 계속 씀 → 크기를 바꿔도 창 번호가 그대로라 OBS 윈도우 캡처가 놓치지 않음(2026-12-08)
    ;   안쪽 내용(Full)만 그 안의 자식 창으로 다시 만듦
    if !IsObject(FullHost) {
        FullHost := Gui(WinOpt(), "경험치미터기(제작:퀘몽)")
        FullHost.BackColor := C_WIN
    } else
        FullHost.Opt(WinOpt())                       ; 항상 위가 바뀌었을 수 있음
    Full := Gui("-Caption -Border +Parent" FullHost.Hwnd)
    Full.BackColor := C_WIN
    ; 위쪽 줄: 모두 높이 40 안에서 가운데 줄 맞춤
    ;   경험치미터기 (제작:퀘몽)   [NEW] [항상 위] [설정] [메뉴] [작게] [✕ 끄기]
    TT(Full, 16, 0, 106, 40, "경험치미터기", "s11 bold", , , "0x200")
    TT(Full, 122, 0, 70, 40, "(제작:퀘몽)", "s8", C_SUB, , "0x200")
    UpdBadge := Btn(Full, 194, 11, 42, 18, "NEW", UpdClick, "FFE08A", "1A1A1A", "s7 bold")   ; 새 버전이면 반짝 (누르면 업데이트)
    UpdBadge.Visible := false
    PinBtn(Full, 240, 0, 36, 40, C_WIN)                                               ; 핀 = 항상 위 켜고 끄기
    GearBtn(Full, 276, 0, 36, 40, OpenSettings, C_WIN, "설정")                       ; 톱니바퀴 두 개 = 설정
    IconBtn(Full, 312, 0, 36, 40, 0xE700, MainMenu, C_WIN, , , "메뉴")              ; ≡ = 메뉴
    WinBtns(Full, 348, 0, 36, 40, false, C_WIN)                                      ; 작게 / ✕ 끄기
    TT(Full, 0, 44, FW, 1, "", , , C_LINE)
    Pad := ""
    MeterSection(Full, -M_DY)
    ; ===== 작은 창 (미니 오버레이 바) — 크기는 그대로 =====
    Z := 1
    Mini := Gui(WinOpt(), "경험치미터기 미니")
    Mini.BackColor := "0C0E12"
    MX := -230
    ; 순서: 넘락 키 | 측정 시작·종료 | 시간당 | 분당·초당 | 승급까지·사냥터 | 크게
    StartBtnM := Btn(Mini, 240 + MX, 4, 56, 23, "측정 시작", MeasureStart, , , "s7 bold")
    StopBtnM  := Btn(Mini, 240 + MX, 29, 56, 23, "측정 종료", MeasureStop, , , "s7 bold")
    StartBtns := [StartBtnF, StartBtnM], StopBtns := [StopBtnF, StopBtnM]
    MX += 62                           ; 측정 버튼 칸만큼 뒤쪽을 더 밀기
    MiniW := 880 + MX
    TT(Mini, 240 + MX, 8, 1, 40, "", , , "2A2E35")
    TT(Mini, 250 + MX, 6, 110, 14, "시간당", "s7", C_SUB)
    mRate := TT(Mini, 250 + MX, 20, 120, 28, "—", "s15 bold", ACC, , , "Segoe UI")
    TT(Mini, 372 + MX, 8, 1, 40, "", , , "2A2E35")
    mMin := TT(Mini, 382 + MX, 10, 140, 16, "분당 —", "s9")
    mSec := TT(Mini, 382 + MX, 30, 140, 16, "초당 —", "s9")
    TT(Mini, 524 + MX, 8, 1, 40, "", , , "2A2E35")
    mEta := TT(Mini, 534 + MX, 10, 130, 16, "—", "s8", C_SUB)
    mMap := TT(Mini, 664 + MX, 10, 86, 16, "", "s8", C_SUB, , "Right -Wrap")
    mBar := Mini.AddProgress(Format("x{} y34 w216 h6 Range0-100 c{} Background2A2E35", 534 + MX, ACC), 0)
    TT(Mini, 756 + MX, 8, 1, 40, "", , , "2A2E35")
    PinBtn(Mini, 760 + MX, 0, 40, 32, "0C0E12")
    TT(Mini, 760 + MX, 33, 40, 18, "고정", "s7", "5E6570", , "Center")
    WinBtns(Mini, 800 + MX, 0, 40, 32, true, "0C0E12")
    TT(Mini, 800 + MX, 33, 40, 18, "크게", "s7", "5E6570", , "Center")
    TT(Mini, 840 + MX, 33, 40, 18, "종료", "s7", "5E6570", , "Center")
}
; 핀 버튼: 항상 위가 켜져 있으면 꽉 찬 핀(강조색), 꺼져 있으면 빈 핀(흐린 색)
PinBtn(g, x, y, w, h, bg) {
    b := IconBtn(g, x, y, w, h, OnTop ? 0xE840 : 0xE718, ToggleOnTop, bg, , , OnTop ? "항상 위 고정: 켜짐 (누르면 끄기)" : "항상 위 고정: 꺼짐 (누르면 켜기)")
    if OnTop
        Paint(b, bg, ACC), WinBtnInfo[b.Hwnd][3] := ACC
    return b
}
ToggleOnTop(*) {
    global OnTop
    OnTop := !OnTop
    IniWrite OnTop, IniFile, "화면", "항상위"
    ; ⚠ 바로 Rebuild()하면 지금 눌린 핀 버튼의 창을 버튼 처리 중에 지워서 'Invalid memory read/write'로 꺼졌음(2026-12-08, 작은 창)
    ;   → 크기 바꾸기처럼 버튼 처리가 끝난 뒤 다시 만듦
    SetTimer Rebuild, -10
    msg := OnTop ? "항상 위 켬 · 게임 창 위에 늘 보여요 (OBS 윈도우 캡처로도 잡혀요)" : "항상 위 끔 · 게임을 누르면 뒤로 가요 (작업 표시줄에서 다시 앞으로)"
    SetTimer () => Tip(msg), -80
}
; 항상 위가 꺼져 있을 때 도우미 창을 맨 앞으로 (포커스는 안 뺏음)
RaiseWin(hwnd) {
    if OnTop
        return
    ; 그냥 맨 앞(HWND_TOP)은 게임이 앞에 있으면 안 먹혀서, 잠깐 '항상 위'로 올렸다가 바로 풀면 보통 창들 중 맨 앞에 남음
    DllCall("SetWindowPos", "ptr", hwnd, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
    DllCall("SetWindowPos", "ptr", hwnd, "ptr", -2, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
}


; 경험치 미터기 부분 (합친 창 기준 y390부터. 분리하면 d만큼 위로)
MeterSection(g, d) {
    global
    TT(g, 16, 390 + d, 90, 16, "경험치 미터기", "s8 bold", C_SUB)
    vTime := TT(g, 106, 390 + d, 150, 16, "경과 —", "s8", C_SUB, , "Right")
    StartBtnF := Btn(g, 264, 387 + d, 70, 22, "측정 시작", MeasureStart, , , "s8")
    StopBtnF  := Btn(g, 338, 387 + d, 66, 22, "측정 종료", MeasureStop, , , "s8")
    TT(g, 16, 412 + d, 200, 16, "시간당", "s8", C_SUB)
    vRate := TT(g, 16, 426 + d, 290, 48, "측정 중…", "s26 bold", ACC, , , "Segoe UI")
    Spark := []
    loop 8
        Spark.Push(g.AddProgress(Format("x{} y{} w{} h{} Vertical Range0-100 c{} Background{}", SC(324 + (A_Index - 1) * 10), SC(426 + d), SC(7), SC(44), A_Index = 8 ? ACC : "4D7F50", C_CARD), 0))
    vMin  := Card(g, 16, 482 + d, "1분당")
    vSec  := Card(g, 146, 482 + d, "초당")
    vGain := Card(g, 276, 482 + d, "이번 세션")
    ; [도사 진인 ▾] 직업·차수 버튼: 누르면 직업·차수 설정 창 (도감의 승급 기준표)
    JobBtn := Btn(g, 16, 539 + d, 100, 22, "", JobDialog, "2A3E2C", ACC, "s8 bold")
    vLeft := TT(g, 122, 540 + d, 100, 20, "다음 승급까지", "s9 bold")
    vEta  := TT(g, 222, 540 + d, 182, 20, "—", "s9", C_SUB, , "Right")
    vBar  := g.AddProgress(Format("x{} y{} w{} h{} Range0-100 c{} Background23272D", SC(16), SC(564 + d), SC(388), SC(8), ACC), 0)
    ; ---- 상세 정보 접기/펼치기 줄 (여기 아래가 상세 정보) ----
    vFold := Btn(g, 16, 578 + d, 388, 20, "", (*) => ToggleFold(), C_WIN, "6B7380", "s8")
    FoldLabel()
    TT(g, 16, 604 + d, 250, 20, "  현재 사냥터", "s8", C_SUB, C_CARD, "0x200")
    vMap := TT(g, 16, 624 + d, 250, 28, "  알 수 없음", "s11 bold", , C_CARD, "0x200")
    Btn(g, 272, 604 + d, 132, 48, "사냥터별 기록", ShowRecords, "2A3E2C", ACC)
    d -= 148                              ; 순위 칸(148px)이 없으니 아래 줄을 올림
    ; 경험치·총체력/총마력을 못 읽을 때 바로 직접 넣는 [수정] 버튼
    vExp     := TT(g, 16, 808 + d, 150, 16, "현재 경험치 —", "s8", C_SUB)
    Btn(g, 168, 806 + d, 36, 19, "수정", SetExp, , , "s7")
    vStat    := TT(g, 208, 808 + d, 154, 16, "체력/마력 —", "s8", C_SUB, , "Right")
    Btn(g, 366, 806 + d, 38, 19, "수정", SetStat, , , "s7")
    vRaw     := TT(g, 16, 826 + d, 388, 16, "읽은 글자: (게임 창을 찾는 중…)", "s7", "5E6570")
    vStatDbg := TT(g, 16, 842 + d, 388, 16, "상태창: 읽는 중…", "s7", "5E6570")
}
Card(g, x, y, label) {
    TT(g, x, y, 124, 20, "  " label, "s8", C_SUB, C_CARD, "0x200")
    return TT(g, x, y + 20, 124, 26, "  —", "s11 bold", , C_CARD, "0x200", "Segoe UI")
}
BuildUI()
JobBtnRefresh()

; ---------- 상세 정보 접기 / 펼치기 ----------
FoldLabel() => vFold.Text := Folded ? "▾  상세 정보 펼치기 (사냥터 · 순위 · 경험치)" : "▴  상세 정보 접기"
ToggleFold() {
    global Folded
    Folded := !Folded
    IniWrite Folded, IniFile, "화면", "접기"
    FoldLabel()
    if !MiniMode
        ShowFull()
}

; ---------- 분리 / 합치기, 크기 바꾸기 → 창을 다시 만듦 ----------
SetZoom(which, v, *) {
    global ZM, ZP
    v := Min(130, Max(70, Round(v / 10) * 10))
    if which = "pad"
        ZP := v, IniWrite(v, IniFile, "화면", "키패드크기")
    else
        ZM := v, IniWrite(v, IniFile, "화면", "크기")
    SetTimer Rebuild, -10
    SetTimer () => ZoomHint((which = "pad" ? "키패드 " : "") "크기 " v "%  (Ctrl + 휠 ▲ 키우기 / ▼ 줄이기)", 1500), -60
}
; 지금 보이는 창 바로 아래(또는 위)에 안내를 잠깐 띄움
ZoomHint(msg, ms := 6000) {
    if MiniMode
        return
    CoordMode "ToolTip", "Screen"
    FullHost.GetPos(&x, &y, , &h)
    ty := y + h + 6 > A_ScreenHeight - 40 ? y - 30 : y + h + 6
    ToolTip msg, x, ty, 4
    SetTimer () => ToolTip(, , , 4), -ms
}
; Ctrl + 마우스 휠: 마우스 아래 창의 크기를 10%씩
OnMessage(0x20A, ZoomWheel)
ZoomWheel(wParam, lParam, msg, hwnd) {
    if !GetKeyState("Ctrl")
        return
    root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
    up := (wParam >> 16) & 0x8000 ? -1 : 1
    if IsObject(Pad) && root = Pad.Hwnd
        SetZoom("pad", ZP + up * 10)
    else if root = FullHost.Hwnd
        SetZoom("full", ZM + up * 10)
    else
        return
    return 0
}
; 화면에 보이는 글자·막대를 기억했다가 새로 만든 창에 그대로 옮김
UiTextCtrls() => [vTime, vRate, vMin, vSec, vGain, vLeft, vEta, vMap, vExp, vStat, vRaw, vStatDbg, mRate, mMin, mSec, mEta, mMap]
Rebuild() {
    global NoDrag, BtnFn, WinBtnInfo, GearBmps
    SavePos()
    texts := [], rows := []
    for c in UiTextCtrls()
        texts.Push(c.Text)
    bar := vBar.Value, badge := UpdBadge.Visible
    WinBtnLeave()
    for g in [Full, Pad, Mini]                    ; 바깥 창 FullHost는 남겨 둠 (OBS가 같은 창을 계속 찍게)
        try g.Destroy()
    for h in GearBmps
        DllCall("DeleteObject", "ptr", h)
    NoDrag := Map(), BtnFn := Map(), WinBtnInfo := Map(), GearBmps := []
    BuildUI()
    for i, c in UiTextCtrls()
        c.Text := texts[i]
    vBar.Value := bar, mBar.Value := bar
    UpdBadge.Visible := badge
    mx := 0
    for x in SparkVals
        mx := Max(mx, x)
    for i, x in SparkVals
        Spark[i].Value := mx > 0 ? Round(x / mx * 100) : 0
    RefreshPad(), PaintMeasure(), JobBtnRefresh()
    ShowWin()
}

; 창 끌어서 옮기기 (버튼이 아닌 곳을 누르고 드래그)
OnMessage(0x201, DragWin)
DragWin(wParam, lParam, msg, hwnd) {
    root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
    if !OnTop && (root = FullHost.Hwnd || root = Mini.Hwnd || (IsObject(Pad) && root = Pad.Hwnd))
        RaiseWin(root)                   ; 항상 위가 꺼져 있으면 누른 창을 앞으로
    if NoDrag.Has(hwnd)
        return
    if root = FullHost.Hwnd || root = Mini.Hwnd || (IsObject(Pad) && root = Pad.Hwnd)
        PostMessage 0xA1, 2, , , "ahk_id " root
}
; 끌기를 마치면(WM_EXITSIZEMOVE) 위치 저장
OnMessage(0x232, (wParam, lParam, msg, hwnd) => (hwnd = FullHost.Hwnd || hwnd = Mini.Hwnd || (IsObject(Pad) && hwnd = Pad.Hwnd)) ? SavePos() : "")
SavePos() {
    ; 보이는 창만 저장 (한 번도 안 띄운 창의 엉뚱한 위치가 저장되지 않게)
    try {
        if DllCall("IsWindowVisible", "ptr", FullHost.Hwnd)
            FullHost.GetPos(&x, &y), IniWrite(x, IniFile, "화면", "큰창x"), IniWrite(y, IniFile, "화면", "큰창y")
        if DllCall("IsWindowVisible", "ptr", Mini.Hwnd)
            Mini.GetPos(&x, &y), IniWrite(x, IniFile, "화면", "작은창x"), IniWrite(y, IniFile, "화면", "작은창y")
        if IsObject(Pad) && DllCall("IsWindowVisible", "ptr", Pad.Hwnd)
            Pad.GetPos(&x, &y), IniWrite(x, IniFile, "화면", "키패드창x"), IniWrite(y, IniFile, "화면", "키패드창y")
    }
}
SwitchMode(toMini) {
    global MiniMode
    SavePos()
    MiniMode := toMini
    IniWrite toMini, IniFile, "화면", "미니"
    ShowWin()
}
ShowWin() {
    if MiniMode {
        FullHost.Hide()
        try Pad.Hide()
        Mini.Show(Format("x{} y{} w{} h56 NoActivate", IniRead(IniFile, "화면", "작은창x", 20), IniRead(IniFile, "화면", "작은창y", 20), MiniW))
        WinSetTransparent 225, Mini
        RaiseWin(Mini.Hwnd)
        return
    }
    Mini.Hide()
    fx := IniRead(IniFile, "화면", "큰창x", 20), fy := IniRead(IniFile, "화면", "큰창y", 20)
    ShowFull("x" fx " y" fy)
    if IsObject(Pad) && !METER_ONLY {
        ; 처음 분리하면 미터기 창 바로 아래에 둠
        FullHost.GetPos(, , , &fh)
        px := IniRead(IniFile, "화면", "키패드창x", fx), py := IniRead(IniFile, "화면", "키패드창y", fy + fh + 6)
        Pad.Show(Format("x{} y{} w{} h{} NoActivate", px, py, Round(FW * ZP / 100), Round(358 * ZP / 100)))
        RaiseWin(Pad.Hwnd)
    }
    RaiseWin(FullHost.Hwnd)
}
; 이 다음에 뜨는 입력창·알림창을 지금 보이는 도우미 창 위에 띄움 (항상 위 창 뒤에 숨지 않게)
OwnDlg() => (MiniMode ? Mini : FullHost).Opt("+OwnDialogs")
MainMenu(*) {
    m := Menu()
    m.Add("직업 / 목표 설정…", JobMenu)
    m.Add("측정 시작 (처음부터)", MeasureStart)
    m.Add(Paused ? "이어서 측정" : "측정 종료", Paused ? TogglePause : MeasureStop)
    m.Add()
    m.Add(UpdHash != "" ? "★ 새 버전으로 업데이트…" : "업데이트 확인", UpdHash != "" ? UpdClick : (*) => UpdCheck(true))
    m.Add()
    m.Add("경험치 자동 찾기", (*) => (SetAuto(1), Tip("게임 창 오른쪽 아래 상태창을 자동으로 봐요")))
    m.Add("경험치 영역 직접 지정", SelectRegion)
    m.Add("경험치를 못 읽어요 (진단 파일 저장)", ExpDiag)
    m.Add()
    cm := Menu()
    for name, hex in Map("초록", "7EE07A", "하늘", "5EC8FF", "주황", "FFB547", "분홍", "FF7A9C")
        cm.Add(name, SetAccent.Bind(hex))
    m.Add("강조색", cm)
    ; 화면 크기 (Ctrl + 마우스 휠로도 바꿀 수 있어요)
    for which, label in Map("full", "화면 크기") {
        zm := Menu(), cur := which = "pad" ? ZP : ZM
        loop 7 {
            v := 60 + A_Index * 10
            zm.Add(v "%" (v = 100 ? " (기본)" : ""), SetZoom.Bind(which, v))
            if v = cur
                zm.Check(v "%" (v = 100 ? " (기본)" : ""))
        }
        m.Add(label " (Ctrl+휠)", zm)
    }
    m.Add("상세 정보 접기", (*) => ToggleFold())
    if Folded
        m.Check("상세 정보 접기")
    m.Add("항상 위에 두기", ToggleOnTop)
    if OnTop
        m.Check("항상 위에 두기")
    m.Add("미니 바로 작게 (" KeyDisp(MiniKey) ")", (*) => SwitchMode(1))
    m.Add()
    m.Add("종료 (" KeyDisp(ExitKey) ")", (*) => SafeExit(true))
    ShowMenu(m)
}
SetAccent(hex, *) {
    IniWrite hex, IniFile, "화면", "강조색"
    OwnDlg()
    if MsgBox("강조색을 바꾸려면 미터기를 다시 켜야 해요. 지금 다시 켤까요?", "강조색", "YesNo") = "Yes"
        Reload
}
UpdateSpark() {                       ; 1분마다 분당 경험치를 막대로 쌓음
    h0 := Hist[1], hr := (A_TickCount - h0[1]) / 3600000
    v := hr > 0.005 && !Paused ? (Gain - h0[2]) / hr / 60 : 0
    SparkVals.RemoveAt(1), SparkVals.Push(v)
    mx := 0
    for x in SparkVals
        mx := Max(mx, x)
    for i, x in SparkVals
        Spark[i].Value := mx > 0 ? Round(x / mx * 100) : 0
}
SetTimer UpdateSpark, 60000
FmtS(n) {                             ; 짧게: 52.4억 / 8,733만
    if n = "" || n < 0
        return "—"
    if n >= 1000000000000000                 ; 1,000조 넘음 (목표 1억 같은 아주 큰 값)
        return Comma(Round(n / 1000000000000)) "조"
    if n >= 1000000000000                    ; 1조 = 1만 억
        return Format("{:.1f}조", n / 1000000000000)
    if n >= 100000000
        return Format("{:.1f}억", n / 100000000)
    if n >= 10000 {
        m := Round(n / 10000), s := ""
        return (m >= 1000 ? (m // 1000) "," Format("{:03d}", Mod(m, 1000)) : m) "만"
    }
    return Format("{:d}", Round(n))
}

RefreshPad() => 0
Paint(ctrl, bg, fg) {
    ctrl.Opt("+Background" bg)
    ctrl.SetFont("c" fg)
    ctrl.Redraw()
}

RegisterKeys()
RefreshPad()
ShowWin()
; 지난번에 켰을 때와 차수가 다르면(꺼져 있는 동안 승급) 순위 보기도 새 차수로
LastTier := IniRead(IniFile, "캐릭터", "지난차수", "")
if LastTier = ""
    LastTier := CurTier()
TierCheck()
; 처음 몇 번은 'Ctrl + 마우스 휠로 크기 바꾸기'를 알려 줌 (5번 켤 때까지)
ZoomHintN := Integer(IniRead(IniFile, "화면", "크기안내", 0))
if ZoomHintN < 5 {
    IniWrite ZoomHintN + 1, IniFile, "화면", "크기안내"
    SetTimer () => ZoomHint("💡 창 위에서 Ctrl + 마우스 휠 ▲▼ 로 크기를 키우고 줄일 수 있어요"), -2500
}

; ================= 경험치 진단 (2026-12-09) =================
; 경험치를 못 읽는 사람이 누르면 바탕화면에 폴더를 만들어
;   본그림.png(미터기가 읽는 칸) · 게임화면.png(게임 창 전체) · 진단.txt(창 크기·찍기 방식·읽은 결과·못 읽은 이유)를 저장
ExpDiag(*) {
    static busy := false
    if busy
        return
    busy := true
    try {
        dir := A_Desktop "\경험치미터기_진단_" FormatTime(, "yyyyMMdd_HHmmss")
        DirCreate dir
        L := []
        L.Push("경험치미터기 " ShareVer (METER_ONLY ? " (미터기 전용)" : "") " · " FormatTime(, "yyyy-MM-dd HH:mm:ss"))
        L.Push("윈도우 " A_OSVersion " · 화면 배율 " Round(A_ScreenDPI / 96 * 100) "% · 화면 " A_ScreenWidth "x" A_ScreenHeight " · 모니터 " MonitorGetCount() "개")
        hw := WinExist("ahk_exe " GameExe)
        if !hw {
            L.Push("게임 창(" GameExe ")을 못 찾았어요 → 게임을 켠 뒤 다시 눌러 주세요")
        } else {
            WinGetPos &wx, &wy, &ww, &wh, hw
            WinGetClientPos &cx, &cy, &cw, &ch, hw
            L.Push(Format("게임 창: 위치 {},{} 크기 {}x{} · 게임 화면 {},{} {}x{}{}", wx, wy, ww, wh, cx, cy, cw, ch, DllCall("IsIconic", "ptr", hw) ? " · 최소화됨" : ""))
            try L.Push("게임 창 제목: " WinGetTitle(hw))
            ; 게임 창 전체 그림
            g := Img_CaptureGame(wx, wy, ww, wh)
            if IsObject(g) {
                Img_SavePng(g, dir "\게임화면.png")
                L.Push("찍기: 게임 창 직접 찍기(PrintWindow) 됨")
            } else {
                L.Push("찍기: 게임 창 직접 찍기 " (g = 0 ? "실패(검은 그림)" : "안 됨(창 밖·최소화)") " → 보이는 화면을 찍음 (위에 다른 창이 있으면 그 창이 찍혀요)")
                try Img_SavePng(Img_CaptureScreen(wx, wy, ww, wh), dir "\게임화면.png")
            }
        }
        L.Push(Format("읽는 칸: {},{} 크기 {}x{} · {}", RX, RY, RW, RH, AutoMode ? "자동(게임 창 오른쪽 아래 28%)" : "직접 지정"))
        if RW > 0 && RH > 0 {
            img := Img_Capture(RX, RY, RW, RH)
            Img_SavePng(img, dir "\본그림.png")
            ; 초록 점·크림색 점 세기
            ng := 0, nc := 0, p := img.ptr
            loop img.h {
                row := p + (A_Index - 1) * img.stride
                loop img.w {
                    v := NumGet(row, (A_Index - 1) * 4, "UInt")
                    r := (v >> 16) & 255, gg := (v >> 8) & 255, b := v & 255
                    if gg >= 90 && gg > r + 20 && gg > b
                        ng++
                    else if r >= 200 && gg >= 180 && gg <= r + 8 && b < gg - 25 && b >= 100
                        nc++
                }
            }
            L.Push("초록 점 " ng "개 · 크림색 점 " nc "개")
            rg := Rec_Read(img)
            L.Push("초록 숫자(상태 숫자: 그림)로 읽음: " (rg = "" ? "(못 읽음)" : rg))
            rt := Rec_ReadText(img)
            L.Push("크림색 글자(상태 숫자: 글자)로 읽음: " (rt = "" ? "(못 읽음)" : rt))
            L.Push("  " RecTextInfo)
            if rg = "" && rt = "" {
                why := ng < 50 && nc < 50 ? "칸 안에 숫자 색(초록·크림색)이 거의 없어요 → 칸이 숫자 자리를 벗어났거나(게임 UI 크기·위치, 화면 배율), 다른 창이 덮었거나, 화면 색(밝기·HDR·색 보정)이 달라요"
                    : ng >= 50 ? "초록 점은 있는데 숫자로 못 읽었어요 → 글자 크기가 예상과 다르거나(게임 UI 크기) 경험치 줄 모양이 달라요"
                    : "크림색 점은 있는데 체력·마력 막대 자리를 못 찾았어요"
                L.Push("못 읽은 이유(짐작): " why)
            }
        } else
            L.Push("읽는 칸이 정해지지 않았어요")
        L.Push("마지막으로 읽은 글자: " OcrExp " (방식 " OcrMode ")")
        L.Push("현재 경험치 " (LastExp = "" ? "-" : LastExp) " · 총체력/총마력 " CurHP " / " CurMP)
        txt := ""
        for s in L
            txt .= s "`r`n"
        FileAppend txt, dir "\진단.txt", "UTF-8"
        Run 'explorer.exe "' dir '"'
        Tip("진단 파일을 바탕화면 폴더에 저장했어요. 폴더 안 파일 3개를 보내 주세요")
    } catch as e
        Tip("진단 저장 중 오류: " e.Message)
    busy := false
}

; ================= 영역 지정 =================
; ================= 드래그로 영역 지정 =================
SelectRegion(*) {
    global RX, RY, RW, RH
    KeyWait "LButton"                  ; [영역] 버튼을 누른 클릭이 끝날 때까지 기다림
    Sleep 100
    vx := SysGet(76), vy := SysGet(77), vw := SysGet(78), vh := SysGet(79)
    ov := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale")
    ov.BackColor := "000000"
    ov.Show(Format("x{} y{} w{} h{} NA", vx, vy, vw, vh))
    WinSetTransparent 70, ov
    box := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x20")
    box.BackColor := "33FF88"
    ToolTip "경험치 숫자를 마우스로 드래그해서 감싸세요  (Esc: 취소)"
    while !GetKeyState("LButton", "P") {
        if GetKeyState("Esc", "P") {
            ov.Destroy(), box.Destroy(), ToolTip()
            return
        }
        Sleep 10
    }
    MouseGetPos &x1, &y1
    x := x1, y := y1, w := 0, h := 0
    shown := false
    while GetKeyState("LButton", "P") {
        MouseGetPos &x2, &y2
        x := Min(x1, x2), y := Min(y1, y2), w := Abs(x2 - x1), h := Abs(y2 - y1)
        if w > 2 && h > 2 {
            box.Show(Format("x{} y{} w{} h{} NA", x, y, w, h))
            if !shown
                WinSetTransparent 110, box
            shown := true
        }
        ToolTip w " x " h
        Sleep 15
    }
    ov.Destroy(), box.Destroy(), ToolTip()
    if w < 10 || h < 5 {
        ToolTip "영역이 너무 작아요. [영역]을 다시 눌러 주세요."
        SetTimer () => ToolTip(), -2000
        return
    }
    SetAuto(0)
    RX := x, RY := y, RW := w, RH := h
    IniWrite RX, IniFile, "영역", "x"
    IniWrite RY, IniFile, "영역", "y"
    IniWrite RW, IniFile, "영역", "w"
    IniWrite RH, IniFile, "영역", "h"
    SaveRegClient()
    ToolTip "영역 저장 완료! (" w " x " h ")"
    SetTimer () => ToolTip(), -1500
    StartOcr()
}

; ================= 화면 글자 읽기 =================
; 화면 글자 읽기는 bnr_ocr.ahk (v3.5부터 PowerShell 없이 미터기 안에서 직접 읽음)
; StartOcr: 게임 창 위치·크기로 읽을 칸들을 정해 둠 → OcrRun이 Tick마다 읽음
StartOcr() {
    global OcrMapR, OcrCli, OcrExp, OcrMap, OcrStat, OcrN
    OcrMapR := [0, 0, 0, 0], OcrCli := [0, 0, 0, 0]
    OcrExp := "", OcrMap := "", OcrStat := "", OcrN := 0
    if RW <= 0
        return
    if WinExist("ahk_exe " GameExe) {
        WinGetClientPos &cx, &cy, &cw, &ch
        OcrMapR := [cx + Round(cw * 0.305), cy, Round(cw * 0.15), Round(ch * 0.05)]   ; 맵 이름 배너 (양쪽 장식 빼고 글자 부분만)
        OcrCli := [cx, cy, cw, ch]                                                      ; 상태창 칸 계산용
    }
}
StopOcr() {
    global OcrExp := "", OcrMap := "", OcrStat := ""
}
; 3초마다: 경험치는 매번, 맵 이름은 4번에 1번, 상태창은 2번에 1번 읽음
OcrRun() {
    global OcrExp, OcrMap, OcrStat, OcrN, OcrStatNew
    if RW <= 0
        return
    dbg := OcrDebug ? A_Temp "\expm_" : ""
    try {
        ; [디버그] 경험치그림=파일 이면 화면 대신 그 그림을 읽음 (시험용)
        img := OcrFake != "" && FileExist(OcrFake) ? Img_FromFile(OcrFake) : Img_Capture(RX, RY, RW, RH)
        if dbg != ""
            Img_SavePng(img, dbg "exp_raw.png")
        OcrExp := Rec_Read(img)
        global OcrMode := "초록"
        if OcrExp = "" {                          ; 게임 설정 "상태 숫자: 글자"면 크림색 글자 (2026-12-09)
            OcrExp := Rec_ReadText(img)
            OcrMode := OcrExp != "" ? "글자" : "못 찾음"
        }
        global OcrLastImg := img
    } catch as e
        OcrExp := "ERR " e.Message
    r := OcrMapR
    if r[3] > 0 && Mod(OcrN, 4) = 0 {
        try OcrMap := Map_Read(r[1], r[2], r[3], r[4], dbg != "" ? dbg "map_raw.png" : "")
        catch as e
            OcrMap := "NO|오류 " e.Message
    }
    c := OcrCli
    if c[3] > 0 && Mod(OcrN, 2) = 1 {
        try OcrStat := Stat_Read(c[1], c[2], c[3], c[4], dbg != "" ? dbg "stat_raw.png" : "")
        catch as e
            OcrStat := "ERR|" e.Message
        OcrStatNew := true
    }
    OcrN++
}
; ================= 총체력·총마력 (상태창이 열려 있을 때 자동 갱신) =================
Comma(n) => RegExReplace(n, "\d(?=(\d{3})+$)", "$0,")      ; 80900 → 80,900
; 게임 오른쪽 상태창의 총체력·총마력 칸을 읽음. 같은 값이 2번 연속 나와야 믿음.
ReadStat() {
    global CurHP, CurMP, OcrStatNew
    static pend := ""
    if OcrStat = "" || !OcrStatNew        ; 새로 읽은 게 없으면(상태창은 2번에 1번 읽음) 건너뜀
        return
    OcrStatNew := false
    txt := Trim(OcrStat)
    parts := StrSplit(txt, "|")
    if parts.Length < 3 || parts[1] != "STAT" || !RegExMatch(parts[2], "^\d{4,7}$") || !RegExMatch(parts[3], "^\d{2,7}$") {
        vStatDbg.Text := CurHP > 0
            ? "상태창: 저장된 값 사용 중 (바뀌면 오른쪽 상태창 탭을 한 번 열어 주세요)"
            : "상태창: 오른쪽 상태창 탭을 한 번만 열어 주세요. 한 번 읽으면 기억해요"
        pend := ""
        return
    }
    hp := Integer(parts[2]), mp := Integer(parts[3])
    if txt != pend {
        pend := txt
        return
    }
    vStatDbg.Text := "상태창: 총체력 " Comma(hp) " / 총마력 " Comma(mp)
    if hp != CurHP || mp != CurMP {
        old := CurTier()
        CurHP := hp, CurMP := mp
        IniWrite hp, IniFile, "캐릭터", "체력"
        IniWrite mp, IniFile, "캐릭터", "마력"
        if TierCheck()                      ; 차수가 바뀌면(승급) 순위도 새로
            MiniRankLoad()
    }
}
; ================= 사냥터 이름 & 사냥터별 기록 =================
ReadMap() {
    global CurMap, PendMap
    txt := OcrMap
    if !InStr(txt, "MAP|")
        return
    ; 윈도우 글자 인식이 한글 한 글자를 한자로 읽을 때가 있음 ("흉노족1" → "占노족1") → 그 자리를 ?로 두고
    ;   바른 이름 목록에서 그 자리만 다른 이름이 하나뿐이면 그걸로 (전엔 한자를 지워서 "노족1"이 됐음, 2026-12-12)
    name := RegExReplace(SubStr(txt, InStr(txt, "MAP|") + 4), "[\x{3400}-\x{9FFF}\x{F900}-\x{FAFF}]", "?")
    name := Trim(RegExReplace(name, "[^가-힣0-9\-?]"), "-")
    if InStr(name, "?") {
        p := SplitMap(name), hit := ""
        if StrLen(p[1]) >= 2 && StrLen(StrReplace(p[1], "?")) >= 1 {
            pat := "^" RegExReplace(p[1], "\?", "[가-힣]") "$"
            for c in ServerCanon
                if RegExMatch(c, pat) {
                    if hit != "" {                  ; 둘 이상이면 정하지 않음
                        hit := ""
                        break
                    }
                    hit := c
                }
        }
        if hit = ""
            return                                  ; 모르는 글자가 섞인 이름은 버림 (다음 읽기를 기다림)
        name := hit p[2]
    }
    if StrLen(name) < 2 || StrLen(name) > 16      ; 너무 짧거나 긴 건 잘못 읽은 것
        return
    ; 사냥터 이름 모양: 한글 2자 이상 + (끝에 짧은 층·방 번호). 숫자로 시작하거나 숫자가 길게 섞이면 다른 글자를 잘못 읽은 것
    if !RegExMatch(name, "^[가-힣]{2,}[\d\-]{0,6}층?$")
        return
    name := FixMapName(name)                       ; [이름 고치기]로 고친 이름
    if name = PendMap && name != CurMap {
        SaveMapStats()
        CurMap := name
    }
    PendMap := name
    vMap.Text := "  " CurMap (Party ? "  · 파티" : ""), mMap.Text := CurMap
}
; "범만비일세작의집2-8" → ["범만비일세작의집", "2-8"]  (끝의 층·방 번호를 뗌)
SplitMap(name) {
    RegExMatch(name, "^(.+?)([\d\-]+층?)?$", &m)
    return [m[1], m[2]]
}
; 고쳐 둔 이름 적용: 통째로 고친 게 있으면 그걸, 없으면 앞부분(방 번호 뺀)을 고쳐서 번호를 다시 붙임
;   [사냥터이름] 표는 한 번 읽어 기억해 둠(NameFixTbl) — 예전엔 부를 때마다 ini를 2번씩 읽었음. 표를 고치면 NameFixTbl := ""
NameFixTbl := ""
FixMapName(name) {
    global NameFixTbl
    if !IsObject(NameFixTbl) {
        NameFixTbl := Map()
        try for line in StrSplit(IniRead(IniFile, "사냥터이름"), "`n")
            if (i := InStr(line, "=")) > 1
                NameFixTbl[SubStr(line, 1, i - 1)] := SubStr(line, i + 1)
    }
    if NameFixTbl.Has(name) && NameFixTbl[name] != ""
        return NameFixTbl[name]
    p := SplitMap(name)
    if NameFixTbl.Has(p[1]) && NameFixTbl[p[1]] != ""
        return NameFixTbl[p[1]] p[2]
    if ServerAlias.Has(p[1])                       ; 시트의 '이름고침' 표 (모두 함께 쓰는 고침)
        return ServerAlias[p[1]] p[2]
    if (c := CanonName(p[1])) != ""                ; 시트의 '바른이름' 목록에서 가장 비슷한 이름 (흡노족 → 흉노족)
        return c p[2]
    ; 예전 방식(방 번호까지 통째로)으로 고쳐 둔 것에서 앞부분 고침을 찾아 씀
    for k, v in NameFixTbl {
        f := SplitMap(k), t := SplitMap(v)
        if f[1] = p[1] && f[2] != "" && f[2] = t[2] && t[1] != p[1] {
            try IniWrite t[1], IniFile, "사냥터이름", p[1]      ; 다음부터는 바로 찾게 저장
            NameFixTbl[p[1]] := t[1]
            return t[1] p[2]
        }
    }
    return name
}
; 도삭산은 1000층까지, 100층마다 난이도가 바뀜 → 100층 묶음 이름 (도삭산841층 → 도삭산801-900층). 도삭산 층이 아니면 ""
DosakBand(name) {
    if !RegExMatch(name, "^도삭산0*(\d{1,4})층?$", &m)
        return ""
    f := Integer(m[1])
    if f < 1 || f > 1000
        return ""
    lo := (f - 1) // 100 * 100 + 1
    return "도삭산" lo "-" (lo + 99) "층"
}
; 바른 이름 목록에서 가장 비슷한 이름 (서버 Code.gs matcher_와 같은 규칙: 자모로 나눠 고쳐 쓰기 거리,
; 바른 이름 자모 수의 1/3(최소 3)까지, 가장 가까운 게 하나일 때만) → 바른 이름 또는 ""
CanonName(base) {
    global CanonMemo
    if CanonMemo.Has(base)
        return CanonMemo[base]
    res := ""
    if ServerCanon.Length && StrLen(base) >= 2 {
        for c in ServerCanon
            if c = base {
                res := c
                break
            }
        if res = "" {
            j := Jamo(base), best := 99, second := 99, bl := StrLen(base)
            static jm := Map()                       ; 바른 이름의 자모는 한 번만 나눔
            for c in ServerCanon {
                if !jm.Has(c)
                    jm[c] := Jamo(c)
                cj := jm[c], cl := StrLen(c)
                ; 두 글자 이름은 한 군데만, 세 글자 이름은 읽은 글자도 세 글자 이상일 때만, 나머지는 자모 수 1/3 (최소 3)
                thr := cl <= 2 ? (bl = 2 ? 1 : -1) : (cl = 3 && bl < 3) ? -1 : Max(3, Round(cj.Length * 0.34))
                if thr < 0 || Abs(cj.Length - j.Length) > thr
                    continue
                d := JamoDist(j, cj)
                if d > thr
                    continue
                if d < best
                    second := best, best := d, res := c
                else if d < second
                    second := d
            }
            if best >= second
                res := ""
        }
    }
    CanonMemo[base] := res
    return res
}
Jamo(s) {                                          ; "흉" → [ㅎ, ㅠ, ㅇ] 번호
    out := []
    loop parse s {
        c := Ord(A_LoopField) - 0xAC00
        if c >= 0 && c < 11172 {
            out.Push(1000 + c // 588, 2000 + Mod(c, 588) // 28)
            if Mod(c, 28)
                out.Push(3000 + Mod(c, 28))
        } else
            out.Push(Ord(A_LoopField))
    }
    return out
}
JamoDist(a, b) {                                   ; 고쳐 쓰기 거리
    prev := []
    loop b.Length + 1
        prev.Push(A_Index - 1)
    for i, x in a {
        cur := [i]
        for jj, y in b
            cur.Push(Min(prev[jj + 1] + 1, cur[jj] + 1, prev[jj] + (x = y ? 0 : 1)))
        prev := cur
    }
    return prev[b.Length + 1]
}
AddMapStat(name, gain, sec) {
    global MapStat
    if !MapStat.Has(name)
        MapStat[name] := [0, 0]
    MapStat[name][1] += gain, MapStat[name][2] += sec
    MapDirty[name] := 1
    static lastSave := 0
    if A_TickCount - lastSave > 30000 {
        SaveMapStats()
        lastSave := A_TickCount
    }
}
LoadMapStats() {
    global MapStat
    try sec := IniRead(IniFile, "사냥터기록")
    catch
        return
    for line in StrSplit(sec, "`n") {
        if !(p := InStr(line, "="))
            continue
        v := StrSplit(SubStr(line, p + 1), "|")
        if v.Length < 2
            continue
        name := SubStr(line, 1, p - 1), fixed := FixMapName(name)
        if fixed != name {                     ; 고쳐 둔 이름이 있으면 옮겨 합침
            try IniDelete IniFile, "사냥터기록", name
            MapDirty[fixed] := 1
        }
        if MapStat.Has(fixed)
            MapStat[fixed][1] += Number(v[1]), MapStat[fixed][2] += Number(v[2])
        else
            MapStat[fixed] := [Number(v[1]), Number(v[2])]
    }
    SaveMapStats()
}
; 바뀐 사냥터만 씀 (2026-12-10): 예전엔 기록 900여 곳을 30초마다·맵을 옮길 때마다 한 줄씩 모두 다시 써서
;   한 번에 13~16초 동안 미터기가 멈췄음 → 그동안 넘락 끄기·켜기, 버튼이 늦게 먹었음
SaveMapStats() {
    global MapDirty
    if !MapDirty.Count
        return
    dirty := MapDirty, MapDirty := Map()
    for name in dirty
        if MapStat.Has(name) && MapStat[name][2] >= 1
            try IniWrite Round(MapStat[name][1]) "|" Round(MapStat[name][2]), IniFile, "사냥터기록", name
}
ShowRecords(*) {
    global RecGui, RecLV, RecMerge
    SaveMapStats()
    try RecGui.Destroy()
    RecGui := Gui("+AlwaysOnTop", "사냥터별 기록")
    RecGui.SetFont("s10", "맑은 고딕")
    RecMerge := RecGui.AddCheckbox("Checked", "같은 사냥터의 층·번호 합치기 (예: 도삭산841층 + 842층 → 도삭산)")
    RecMerge.OnEvent("Click", (*) => FillRecords())
    RecLV := RecGui.AddListView("w560 r14 Grid", ["사냥터", "획득 경험치", "사냥 시간", "시간당 경험치"])
    RecGui.AddButton("w120", "새로고침").OnEvent("Click", (*) => FillRecords())
    RecGui.AddButton("x+8 w120", "이름 고치기").OnEvent("Click", RenameMap)
    RecGui.AddButton("x+8 w100", "골라 지우기").OnEvent("Click", DeleteRecord)
    RecGui.AddButton("x+8 w100", "모두 지우기").OnEvent("Click", ClearRecords)
    RecLV.OnEvent("ContextMenu", RecMenu)       ; 줄에서 오른쪽 클릭 → 이름 고치기 / 지우기
    RecGui.SetFont("s9 c666666")
    RecGui.AddText("xm w560", "지울 줄을 눌러서 고른 뒤 [골라 지우기] (Ctrl·Shift로 여러 줄 고르기, 오른쪽 클릭으로도 지울 수 있어요)")
    FillRecords()
    RecGui.Show()
}
FillRecords() {
    SaveMapStats()
    agg := Map()
    for name, v in MapStat {
        key := MapKey(name)
        if key = ""
            key := name
        if !agg.Has(key)
            agg[key] := [0, 0]
        agg[key][1] += v[1], agg[key][2] += v[2]
    }
    rows := []
    for k, v in agg
        if v[2] >= 30
            rows.Push([k, v[1], v[2], v[1] / v[2] * 3600])
    ; 시간당 경험치 높은 순 정렬
    loop rows.Length - 1 {
        i := A_Index
        loop rows.Length - i
            if rows[A_Index][4] < rows[A_Index + 1][4] {
                t := rows[A_Index], rows[A_Index] := rows[A_Index + 1], rows[A_Index + 1] := t
            }
    }
    RecLV.Delete()
    for r in rows
        RecLV.Add(, r[1], Fmt(r[2]), FmtH(r[3] / 3600), Fmt(r[4]))
    loop 4
        RecLV.ModifyCol(A_Index, "AutoHdr")
}
; 합치기를 켜면 끝의 층·번호(예: 001층, 2-1)를 떼고 묶음
MapKey(name) {
    if !RecMerge.Value
        return name
    if (k := DosakBand(name)) != ""
        return k
    k := RegExReplace(name, "[\d\-]+층?$")
    return k = "" ? name : k
}
; 글자 인식이 늘 똑같이 틀리는 이름을 바르게 고침 → 다음부터 자동으로 고친 이름으로 기록
RenameMap(*) {
    global MapStat, CurMap, PendMap
    RecGui.Opt("+OwnDialogs")          ; 입력창이 기록 창 뒤에 숨지 않게
    row := RecLV.GetNext(0, "F")
    if !row {
        MsgBox "고칠 사냥터를 목록에서 먼저 눌러 주세요.", "이름 고치기", "Icon!"
        return
    }
    old := RecLV.GetText(row, 1)
    r := InputBox("'" old "'의 바른 이름을 적어 주세요.", "이름 고치기", "w320 h130", old)
    newName := Trim(r.Value)
    if r.Result != "OK" || newName = "" || newName = old
        return
    moves := Map()
    for name in MapStat
        if MapKey(name) = old
            moves[name] := newName SubStr(name, StrLen(old) + 1)
    for from, to in moves {
        v := MapStat[from]
        MapStat.Delete(from)
        if MapStat.Has(to)
            MapStat[to][1] += v[1], MapStat[to][2] += v[2]
        else
            MapStat[to] := v
        MapDirty[to] := 1
        if MapDirty.Has(from)
            MapDirty.Delete(from)
        try IniDelete IniFile, "사냥터기록", from
        ; 예전에 고쳐 둔 이름도 새 이름으로 이어지게
        try {
            for line in StrSplit(IniRead(IniFile, "사냥터이름"), "`n")
                if (p := InStr(line, "=")) && SubStr(line, p + 1) = from
                    IniWrite to, IniFile, "사냥터이름", SubStr(line, 1, p - 1)
        }
        IniWrite to, IniFile, "사냥터이름", from
        f := SplitMap(from), t := SplitMap(to)              ; 앞부분도 저장 → 처음 가는 방도 자동으로 고침
        if f[2] = t[2] && f[1] != t[1]
            IniWrite t[1], IniFile, "사냥터이름", f[1]
        if CurMap = from
            CurMap := to, vMap.Text := "  " to, mMap.Text := to
        if PendMap = from
            PendMap := to
    }
    global NameFixTbl := ""              ; 이름 고침 표가 바뀜 → 다음에 다시 읽음
    FillRecords()
}
RecMenu(lv, row, *) {
    if !row
        return
    m := Menu()
    m.Add("이름 고치기", RenameMap)
    m.Add("이 기록 지우기", DeleteRecord)
    global MenuKeep := m       ; 메뉴가 지워지기 전에 고른 항목이 실행되게 (ShowMenu 참고)
    m.Show()
}
; 고른 사냥터 줄만 지움 (합치기를 켜 두었으면 그 사냥터의 모든 층·번호가 같이 지워짐)
DeleteRecord(*) {
    global MapStat
    RecGui.Opt("+OwnDialogs")
    keys := [], row := 0
    while row := RecLV.GetNext(row)
        keys.Push(RecLV.GetText(row, 1))
    if !keys.Length {
        MsgBox "지울 사냥터를 목록에서 먼저 눌러 주세요.", "골라 지우기", "Icon!"
        return
    }
    list := ""
    for k in keys
        list .= (A_Index > 1 ? ", " : "") k
    if MsgBox("'" list "' 기록을 지울까요?" (RecMerge.Value ? "`n(층·번호 합치기가 켜져 있어서 모든 층·번호가 같이 지워져요)" : ""), "골라 지우기", "YesNo Icon?") != "Yes"
        return
    dels := []
    for name in MapStat
        for k in keys
            if MapKey(name) = k {
                dels.Push(name)
                break
            }
    for name in dels {
        MapStat.Delete(name)
        if MapDirty.Has(name)
            MapDirty.Delete(name)
        try IniDelete IniFile, "사냥터기록", name
    }
    FillRecords()
}
ClearRecords(*) {
    global MapStat
    RecGui.Opt("+OwnDialogs")
    if MsgBox("사냥터별 기록을 모두 지울까요?", "기록 지우기", "YesNo Icon?") != "Yes"
        return
    global MapDirty := Map()
    MapStat := Map()
    try IniDelete IniFile, "사냥터기록"
    FillRecords()
}

; ---- 체력·마력 구간별 필요 경험치 (5.2, 사용자가 구한 '대무백' 체/마 구간표)
;   [구간 끝, 몇 당, 경험치(억)] — 예: [400000, 50, 0.1] = 40만까지는 체력 50당 1천만
;   비격(도사·주술사) / 격수(전사·도적). 이 표로 계산한 차수별 승급 경험치가 리파인 도감 16칸과 모두 같음 (scratch bands_check.ahk)
;   표 끝을 넘으면 마지막 구간 값으로 셈
Bands(mage, mp) {
    static hm := [[400000,50,0.1],[500000,50,0.2],[600000,50,0.5],[700000,50,1],[800000,50,2],[900000,50,3],[1000000,50,4],[1100000,50,6],[1200000,50,9],[1250000,50,12],[1300000,50,20],[1400000,50,40]]
    static mm := [[600000,25,0.1],[700000,25,0.2],[800000,25,0.5],[900000,25,1],[1000000,25,2],[1100000,25,3],[1200000,25,4],[1400000,25,6],[1550000,25,9],[1600000,25,20],[1650000,15,20],[1700000,10,20],[1750000,5,20],[1800000,3,20],[1900000,1,20],[2000000,1,25]]
    static hf := [[800000,50,0.1],[1000000,50,0.2],[1200000,50,0.5],[1500000,50,1],[1700000,50,2],[2000000,50,3],[2200000,50,4],[2300000,50,6],[2400000,50,9],[2500000,50,20],[2600000,50,40],[2700000,50,100]]
    static mf := [[100000,25,0.1],[150000,25,0.2],[200000,25,0.5],[250000,25,1],[300000,25,1.5],[400000,25,2],[450000,25,4],[500000,25,6],[550000,25,10],[600000,25,20],[650000,15,20],[700000,10,20],[750000,5,20]]
    return mage ? (mp ? mm : hm) : (mp ? mf : hf)
}
; from → to 까지 올리는 데 드는 경험치 (원 단위)
StatCost(from, to, bands) {
    if to <= from
        return 0
    total := 0, lo := 0
    for b in bands {
        a := Max(from, lo), z := Min(to, b[1])
        if z > a
            total += (z - a) / b[2] * b[3]
        lo := b[1]
    }
    if to > lo {                                   ; 표 끝을 넘음 → 마지막 구간 값으로
        b := bands[bands.Length]
        total += (to - Max(from, lo)) / b[2] * b[3]
    }
    return Ceil(total * 100000000)
}
TierCost(job, h0, m0, h1, m1) {
    mage := job = "도사" || job = "주술사"
    return StatCost(h0, h1, Bands(mage, false)) + StatCost(m0, m1, Bands(mage, true))
}
; 다음 차수까지 필요한 경험치 (위 구간표로 정확히 계산)
;   돌려주는 값: [다음 차수 이름, 필요한 경험치, 어림인지(이제 늘 false)]
;   목표 체력·마력을 정해 두면 그걸 먼저 씀: ["목표", 필요 경험치, false] (다 채우면 ["목표 달성", 0, false])
;   표 끝(비격 체력 140만·마력 200만, 격수 체력 270만·마력 75만)을 넘는 양은 마지막 구간 값으로 셈
NextTier() {
    if CurHP <= 0 || !Tiers.Has(Job)
        return ""
    if GoalHP > 0 || GoalMP > 0 {
        h1 := Max(CurHP, GoalHP), m1 := Max(CurMP, GoalMP)
        return [h1 = CurHP && m1 = CurMP ? "목표 달성" : "목표", TierCost(Job, CurHP, CurMP, h1, m1), false]
    }
    for t in Tiers[Job]
        if CurHP < t[2] || CurMP < t[3]
            return [t[1], TierCost(Job, CurHP, CurMP, Max(CurHP, t[2]), Max(CurMP, t[3])), false]
    return ["최고 차수", 0, false]
}
; ================= 자동 영역 (게임 창 오른쪽 아래) =================
SetAuto(v) {
    global AutoMode
    AutoMode := v
    IniWrite v, IniFile, "영역", "자동"
    if v
        AutoRegion(true)
}
AutoRegion(force := false) {
    global RX, RY, RW, RH
    if !WinExist("ahk_exe " GameExe) {         ; 메이플스토리 월드가 꺼져 있으면 켜질 때까지 기다림
        vRaw.Text := "메이플스토리 월드 창을 찾는 중… (게임을 실행해 주세요)"
        return
    }
    global RegClient
    lc := RegClient                          ; 지난번 게임 화면(클라이언트) 위치·크기
    WinGetPos &wx, &wy, &ww, &wh
    if ww < 400 || wh < 300                  ; 최소화 등
        return
    WinGetClientPos &cx, &cy, &cw, &ch
    moved := IsObject(lc) && (Abs(cx - lc[1]) > 4 || Abs(cy - lc[2]) > 4 || Abs(cw - lc[3]) > 4 || Abs(ch - lc[4]) > 4)
    if AutoMode {
        nx := wx + Round(ww * 0.72), ny := wy + Round(wh * 0.72), nw := Round(ww * 0.28), nh := Round(wh * 0.28)
        if force || moved || Abs(nx - RX) > 4 || Abs(ny - RY) > 4 || Abs(nw - RW) > 4 || Abs(nh - RH) > 4 {
            RX := nx, RY := ny, RW := nw, RH := nh
            RegClient := [cx, cy, cw, ch]
            StartOcr()
        }
    } else if moved || force {
        ; 직접 지정한 영역: 게임 창이 옮겨지거나 크기(해상도)가 바뀌면 같은 비율로 따라감
        if IsObject(lc) && RW > 0 {
            k := cw / lc[3], k2 := ch / lc[4]
            RX := cx + Round((RX - lc[1]) * k), RY := cy + Round((RY - lc[2]) * k2), RW := Round(RW * k), RH := Round(RH * k2)
            IniWrite RX, IniFile, "영역", "x"
            IniWrite RY, IniFile, "영역", "y"
            IniWrite RW, IniFile, "영역", "w"
            IniWrite RH, IniFile, "영역", "h"
        }
        SaveRegClient(cx, cy, cw, ch)
        StartOcr()
    } else if !IsObject(lc)
        SaveRegClient(cx, cy, cw, ch)
}
; 직접 지정한 영역을 정할 때의 게임 화면 위치·크기 (창을 옮기거나 해상도를 바꾸면 이걸 기준으로 따라감)
SaveRegClient(cx := "", cy := "", cw := "", ch := "") {
    global RegClient
    if cx = "" {
        if !WinExist("ahk_exe " GameExe)
            return
        WinGetClientPos &cx, &cy, &cw, &ch
    }
    RegClient := [cx, cy, cw, ch]
    IniWrite cx "," cy "," cw "," ch, IniFile, "영역", "창"
}

; ================= 숫자 해석 =================
ExpLogLine(exp, what) {                ; [디버그] 경험치기록=1 일 때만
    if !ExpLog
        return
    try FileAppend FormatTime(, "HH:mm:ss") " 읽음[" StrSplit(OcrExp, "|")[1] "] " OcrMode " → " Fmt(exp) " (기준 " Fmt(LastExp) ") " what
        . " · 모은 " Fmt(Gain) "`n", A_Temp "\expm_exp.txt", "UTF-8"
}
ParseExp(t) {
    t := RegExReplace(t, "[역익엌억]", "억")
    t := RegExReplace(t, "[민안만]", "만")
    t := RegExReplace(t, "[^0-9억만조]")          ; 숫자·억·만·조 말고는 모두 지움 (보이지 않는 문자 포함)
    if t = ""
        return ""
    if RegExMatch(t, "^\d+$")
        return Number(t)
    jo := RegExMatch(t, "(\d+)조", &a) ? Number(a[1]) : 0
    eok := RegExMatch(t, "(\d+)억", &b) ? Number(b[1]) : 0
    man := RegExMatch(t, "(\d+)만", &c) ? Number(c[1]) : 0
    rest := RegExMatch(t, "만(\d+)$", &d) ? Number(d[1]) : 0   ; 1억 미만일 때 "470만6398"
    if !(jo || eok || man)
        return ""
    return jo * 1000000000000 + eok * 100000000 + man * 10000 + rest
}

Fmt(n) {
    if n = "" || n < 0
        return "—"
    n := Round(n), eok := n // 100000000, man := Mod(n, 100000000) // 10000
    if n < 10000
        return Format("{:d}", n)
    return eok ? eok "억 " Format("{:d}", man) "만" : Format("{:d}", man) "만"
}
FmtH(h) {
    if h = "" || h < 0
        return "—"
    return h >= 24 ? Floor(h / 24) "일 " Round(Mod(h, 24)) "시간" : Floor(h) "시간 " Round(Mod(h, 1) * 60) "분"
}

; ================= 매 틱 =================
LoadMapStats()
OnExit (*) => SaveMapStats()
SetTimer Tick, Interval * 1000
if AutoMode
    AutoRegion(true)
else
    StartOcr()

; 메이플스토리 월드 창 제목 "MapleStory Worlds-바람의나라 Re:리파인" → "바람의나라 Re:리파인"
; 게임마다 경험치 배율이 달라서 순위·기록을 게임별로 나눔. 로비처럼 이름이 없으면 그대로 둠.
ReadGame() {
    global CurGame
    for hw in WinGetList("ahk_exe " GameExe) {
        t := WinGetTitle(hw)
        if !RegExMatch(t, "i)^MapleStory\s*Worlds\s*-\s*(.+)$", &m)
            continue
        g := SubStr(Trim(RegExReplace(m[1], "[^가-힣A-Za-z0-9 :.\-]")), 1, 30)
        if g != "" && g != CurGame {
            ShareFlush()                 ; 앞 게임에서 모은 기록은 앞 게임 이름으로 먼저 보냄
            CurGame := g
            IniWrite g, IniFile, "공유", "게임"
            MiniRankLoad()
        }
        return
    }
}
Tick() {
    global LastExp, Gain, StartT, Hist, LastTickT, ExpManual, LastGainT, WaitGain
    static pend := ""                ; 아직 확인 안 된 이상한 경험치 값 (아래 참고)
    AutoRegion()                   ; 자동이면 영역을 찾고, 직접 지정이면 창 이동·해상도 변경을 따라감
    CheckAutoStop()                  ; 경험치가 몇 분째 안 오르면 측정 자동 종료
    ReadGame()                       ; 게임 창 제목에서 게임 이름 (Re:리파인 / 리파인 / 클래식 …)
    OcrRun()                      ; 화면에서 경험치(매번)·맵 이름·상태창을 읽음
    ReadMap()
    ReadStat()
    if RW <= 0 {
        vRaw.Text := "읽은 글자: ([영역]을 눌러 경험치 숫자를 드래그하세요)"
        return
    }
    raw := Trim(OcrExp)
    if SubStr(raw, 1, 4) = "ERR " {                 ; 읽다가 오류 (오류 글 속 숫자를 경험치로 착각하지 않게)
        vRaw.Text := "읽은 글자: (오류) " SubStr(raw, 5)
        return
    }
    parts := StrSplit(raw, "|")
    vRaw.Text := "읽은 글자: " (raw = "" ? "(빈칸 — 숫자를 못 찾았어요)" : parts[1])
    exp := ParseExp(parts.Length ? parts[1] : "")
    if exp = ""
        return
    ; 글자 모드에서 1억이 넘었는데 '억'이 없으면 앞자리를 못 읽은 것 (51억1188만 → 1188만). 기준을 내려 버리면
    ; 다음에 바르게 읽을 때 51억을 한꺼번에 얻은 걸로 셌음 → 초당 7천만 뻥튀기 (2026-12-09)
    if OcrMode = "글자" && LastExp != "" && LastExp >= 100000000 && !InStr(parts[1], "억") {
        ExpLogLine(exp, "억 빠짐 → 버림")
        return
    }
    vExp.Text := "현재 경험치 " Fmt(exp)
    if ExpManual {                         ; 직접 넣은 뒤 처음 읽은 값은 기준으로만 씀 (차이를 얻은 경험치로 세지 않음)
        ExpManual := false
        LastTickT := A_TickCount
        LastExp := exp
        Show()
        return
    }
    if Paused {
        ; 자동 종료로 멈춘 뒤 경험치가 다시 오르면 → 새로 재기 시작 (오른 양도 새 측정에 넣음)
        d := LastExp = "" ? 0 : exp - LastExp
        if !(AutoStart && PausedBy = "auto" && d > 0 && d < MaxJump) {
            LastTickT := A_TickCount
            return LastExp := exp
        }
        prev := LastExp, pt := LastTickT
        ResetSession()
        SetPaused(false, false)
        LastExp := prev, LastTickT := pt
        Tip("경험치가 올라서 측정을 새로 시작해요")
    }
    if LastExp = "" {
        pend := ""
        LastTickT := A_TickCount
        LastExp := exp, StartT := A_TickCount
        Hist := [[A_TickCount, 0]]
        Show()
        return
    }
    d := exp - LastExp
    ; 1000억이 넘으면 게임이 "1257억226만"과 "1257억"(만 자리 안 보임)을 번갈아 보여 줌 → 억까지만 보인 값이 조금 낮으면
    ;   내려간 게 아니라 만 자리가 가려진 것 → 기준을 내리지 않음 (내렸다가 다시 오르면 그만큼 또 세서 뻥튀기, 2026-12-12)
    if d < 0 && d > -100000000 && RegExMatch(parts[1], "억$") {
        ExpLogLine(exp, "만 자리 안 보임 → 기준 그대로")
        return
    }
    ; 이상한 값(한 번에 2억 넘게 오름 / 내려감)은 바로 믿지 않고, 다음에 읽은 값이 비슷하면 진짜로 봄 (2026-12-08)
    ;   예전엔 2억 넘게 오르면 통째로 버려서, 못 읽은 틈이 생기거나 한꺼번에 많이 잡으면 얻은 경험치가 빠졌음
    if d < 0 || d >= MaxJump {
        if pend = "" || Abs(exp - pend) >= MaxJump {    ; 처음 본 이상한 값 → 다음 읽기를 기다림 (기준 LastExp는 그대로)
            pend := exp
            ExpLogLine(exp, "이상한 값 → 다음 읽기 기다림")
            return
        }
    }
    pend := ""
    if d >= 1000 * 100000000                 ; 1,000억 넘게 오른 건 그래도 잘못 읽은 걸로 봄 (기준만 옮김)
        d := 0
    ; 크게 내려간 걸 '경험치를 씀'으로 믿었는데, 한 번에 원래 근처로 돌아오면 그 사이가 잘못 읽은 것 → 원래 값보다 오른 만큼만 (2026-12-09)
    static preDrop := "", preDropT := 0
    if preDrop != "" && A_TickCount - preDropT > 1800000
        preDrop := ""
    if d <= -MaxJump
        preDrop := LastExp, preDropT := A_TickCount
    else if d >= MaxJump && preDrop != "" && exp >= preDrop - MaxJump {
        ExpLogLine(exp, "내렸다가 돌아옴 → " Fmt(d) " 대신 " Fmt(Max(0, exp - preDrop)))
        d := Max(0, exp - preDrop), preDrop := ""
    }
    got := d > 0 ? d : 0                     ; 경험치가 오른 만큼만 더함 (확인된 내림 = 경험치를 쓴 것 → 기준만 옮김)
    ExpLogLine(exp, "+" Fmt(got))
    if WaitGain {
        if got <= 0 {                       ; 아직 경험치가 안 오름 → 시계를 계속 지금으로 (기다린 시간은 안 셈)
            LastExp := exp, LastTickT := A_TickCount, StartT := A_TickCount
            Hist := [[A_TickCount, 0]]
            Show()
            return
        }
        WaitGain := false                   ; 처음 오름: 바로 앞에 읽은 때부터 시간을 셈
        StartT := LastTickT, Hist := [[LastTickT, 0]], LastGainT := A_TickCount
    }
    Gain += got
    if got > 0
        LastGainT := A_TickCount
    LastExp := exp
    dt := Min((A_TickCount - LastTickT) / 1000, Interval * 3)   ; 사냥터별 시간·경험치 누적
    LastTickT := A_TickCount
    AddMapStat(CurMap, got, dt)
    Hist.Push([A_TickCount, Gain])
    while Hist.Length > 2 && (A_TickCount - Hist[2][1]) > RecentMin * 60000
        Hist.RemoveAt(1)
    Show()
}

Show() {
    JobBtnRefresh()
    now := Paused ? PauseT : A_TickCount          ; 일시정지 중엔 시간이 멈춤
    hrs := (now - StartT) / 3600000
    rate := hrs > 0.01 ? Gain / hrs : ""
    h0 := Hist[1], hr := (now - h0[1]) / 3600000
    recent := hr > 0.005 ? (Gain - h0[2]) / hr : ""
    wait := WaitGain && !Paused && Gain = 0
    vRate.Text := rate = "" ? (Paused ? "—" : wait ? "사냥 대기 중" : "측정 중…") : FmtS(rate)
    mRate.Text := rate = "" ? (Paused ? "—" : wait ? "대기 중" : "측정 중") : FmtS(rate)
    vSec.Text := "  " (recent = "" ? "—" : FmtS(recent / 3600))
    vMin.Text := "  " (recent = "" ? "—" : FmtS(recent / 60))
    mSec.Text := "초당  " (recent = "" ? "—" : FmtS(recent / 3600))
    mMin.Text := "분당  " (recent = "" ? "—" : FmtS(recent / 60))
    vGain.Text := "  " FmtS(Gain)
    vTime.Text := (Paused ? "측정 종료 · " : "경과 ") FmtH(hrs)
    vStat.Text := CurHP > 0 ? "체력/마력 " Comma(CurHP) " / " Comma(CurMP) : "총체력을 못 읽었어요 →"
    nt := NextTier(), name := "", left := ""
    if nt != "" && LastExp != ""
        name := nt[1], left := Max(0, nt[2] - LastExp)
    else if GoalLeft0 > 0
        name := GoalName, left := Max(0, GoalLeft0 - (Gain - GainAtGoal))
    if left = ""
        return
    if name = "최고 차수" {                 ; 최고 차수인데 목표를 안 정함 → 정하라고 알려 줌
        vLeft.Text := "최고 차수 달성"
        vEta.Text := "← 눌러서 목표 체력·마력 정하기"
        mEta.Text := "최고 차수 · 목표를 정해 주세요"
        vBar.Value := 100, mBar.Value := 100
        return
    }
    done := name = "목표 달성" ? "목표 달성!" : "승급 가능!"
    eta := left = 0 ? done : (rate = "" || rate <= 0 ? "—" : "약 " FmtH(left / rate))
    vLeft.Text := name = "목표 달성" ? "목표" : name "까지"
    vEta.Text := "남은 " (nt != "" && nt.Length >= 3 && nt[3] ? "약 " : "") FmtS(left) " · " eta
    mEta.Text := name = "목표 달성" ? done : name "까지 " (left = 0 ? done : (rate = "" || rate <= 0 ? FmtS(left) : FmtH(left / rate)))
    pct := left = 0 ? 100 : (Gain > 0 ? Round(Gain / (Gain + left) * 100) : 0)   ; 이번 세션에서 목표까지 간 비율
    vBar.Value := pct, mBar.Value := pct
}


CurTier() {                            ; 지금 차수 (도사 체력 80,900/마력 116,250 → 명인)
    if TierFix != "" && Tiers.Has(Job)     ; 직접 고른 차수가 있으면 그걸 씀
        for t in Tiers[Job]
            if t[1] = TierFix
                return TierFix
    if TierFix = "입문"
        return "입문"
    name := ""
    if Tiers.Has(Job)
        for t in Tiers[Job]
            if CurHP >= t[2] && CurMP >= t[3]
                name := t[1]
    return name = "" ? "입문" : name
}
ShareFlush(*) => 0                   ; 순위(기록 보내기·이름표 받기)는 공개 소스에 없어요
LoadNames(*) => 0
MiniRankLoad(*) => 0

; ================= 자동 업데이트 =================
; 시트 서버(?update=1)가 알려 주는 새 exe 지문(SHA-256)이 내 exe와 다르면 [NEW]를 반짝임.
; 누르면 ?file=1로 받아서 지문을 확인한 뒤, 내 exe를 .old로 옮기고 새 파일로 바꿔 다시 켬. (설정·기록 ini는 그대로)
UpdHash := "", UpdNotes := "", UpdReq := "", UpdManual := false
UpdOff := Integer(IniRead(IniFile, "업데이트", "끄기", 0))    ; 1 = 업데이트 확인 안 함 (사용자가 이 컴퓨터에서 고친 exe만 씀, 2026-12-08)
try FileDelete A_ScriptFullPath ".old"                ; 지난 업데이트 때 남은 옛 파일 정리
SetTimer () => (FileExist(A_ScriptFullPath ".old") ? FileDelete(A_ScriptFullPath ".old") : 0), -20000
UpdCheck(manual := false) {
    global UpdReq, UpdManual
    if UpdOff {
        if manual
            Tip("업데이트 확인을 꺼 뒀어요 (경험치미터기.ini [업데이트] 끄기=0이면 다시 켜져요)")
        return
    }
    if NetOff {
        if manual
            Tip("[설정]에서 '인터넷 연결 끄기'를 풀어야 확인할 수 있어요")
        return
    }
    if ShareUrl = "" || IsObject(UpdReq)
        return
    if !A_IsCompiled {                                 ; .ahk로 돌릴 땐 확인하지 않음
        if manual
            Tip("exe로 실행할 때만 업데이트를 확인해요")
        return
    }
    UpdManual := manual
    try {
        UpdReq := ComObject("WinHttp.WinHttpRequest.5.1")
        UpdReq.Open("GET", ShareUrl "?update=1" (METER_ONLY ? "&kind=meter" : ""), true)
        UpdReq.SetTimeouts(5000, 5000, 15000, 30000)
        UpdReq.Send()
        SetTimer UpdCheckDone, 1000
    } catch
        UpdReq := ""
}
UpdCheckDone() {
    global UpdReq, UpdHash, UpdNotes
    try {
        if !UpdReq.WaitForResponse(0)
            return
        txt := RespText(UpdReq), st := UpdReq.Status
    } catch {
        SetTimer UpdCheckDone, 0
        UpdReq := ""
        return
    }
    SetTimer UpdCheckDone, 0
    UpdReq := ""
    l := StrSplit(StrReplace(txt, "`r"), "`n")
    ; 미터기 전용은 "ok update meter"만 믿음 (예전 서버는 kind를 몰라서 넘락판 정보를 줌 → 그걸로 바뀌면 안 됨)
    if st != 200 || l.Length < 3 || l[1] != (METER_ONLY ? "ok update meter" : "ok update") || !RegExMatch(l[2], "^[0-9a-f]{64}$") {
        if UpdManual
            Tip("업데이트 정보를 받지 못했어요")
        return
    }
    if l[2] = MyHash() {
        UpdHash := "", UpdShow(false)
        if UpdManual
            Tip("지금이 최신 버전이에요")
        return
    }
    UpdHash := l[2], UpdNotes := l.Length >= 4 ? Trim(l[4]) : ""
    UpdShow(true)
    if UpdManual
        UpdClick()
}
MyHash() {
    static h := ""
    if h = "" {
        b := FileRead(A_ScriptFullPath, "RAW")
        h := Sha256(b, b.Size)
    }
    return h
}
UpdShow(on) {
    UpdBadge.Visible := on
    SetTimer UpdBlink, on ? 600 : 0
}
UpdBlink() {                                           ; 금색 ↔ 어두운 금색으로 깜빡임
    static s := false
    s := !s
    s ? Paint(UpdBadge, "FFE08A", "1A1A1A") : Paint(UpdBadge, "4A4128", "FFE08A")
}
UpdClick(*) {
    global UpdHash                     ; 아래에서 바꾸므로 꼭 전역 선언 (5.1~5.3은 이게 빠져서 [NEW]를 누르면 오류가 났음)
    if UpdHash = ""
        return
    OwnDlg()
    if MsgBox("새 버전이 있어요." (UpdNotes != "" ? "`n`n" UpdNotes : "") "`n`n지금 업데이트할까요?`n(미터기가 잠깐 꺼졌다가 다시 켜져요. 설정과 기록은 그대로예요)"
            , "경험치미터기 업데이트", "YesNo Iconi") != "Yes"
        return
    ToolTip "새 버전을 받는 중…"
    try {
        req := ComObject("WinHttp.WinHttpRequest.5.1")
        req.Open("GET", ShareUrl "?file=1" (METER_ONLY ? "&kind=meter" : ""), false)
        req.SetTimeouts(5000, 5000, 15000, 90000)
        req.Send()
        txt := RespText(req)
    } catch as e {
        ToolTip()
        OwnDlg()
        MsgBox "새 버전을 받지 못했어요.`n" e.Message, "업데이트", "Icon!"
        return
    }
    ToolTip()
    if SubStr(txt, 1, 8) != "ok file`n" {
        OwnDlg()
        MsgBox "새 버전을 받지 못했어요. (서버 응답이 달라요)", "업데이트", "Icon!"
        return
    }
    buf := B64Dec(SubStr(txt, 9))
    got := Sha256(buf, buf.Size)
    if got != UpdHash {                               ; 받은 파일이 [NEW] 때 들은 것과 다름
        ; [NEW]가 뜬 뒤에 서버 버전이 바뀌었을 수 있음 → 지금 서버 지문을 한 번 더 물어봄
        now := UpdHashNow()
        if now != "" && now = MyHash() {              ; 그 사이 이미 최신이 됨
            UpdHash := "", UpdShow(false)
            Tip("지금이 최신 버전이에요")
            return
        }
        if now = "" || now != got {                   ; 정말 다른 파일 → 멈춤
            OwnDlg()
            MsgBox "받은 파일이 달라서 업데이트를 멈췄어요. 잠시 뒤 다시 해 주세요.", "업데이트", "Icon!"
            return
        }
        UpdHash := now                                ; 새 지문과 받은 파일이 같음 → 그대로 진행
    }
    me := A_ScriptFullPath, newF := me ".new", oldF := me ".old"
    try {
        try FileDelete newF
        f := FileOpen(newF, "w"), f.RawWrite(buf), f.Close()
        try FileDelete oldF
        FileMove me, oldF                              ; 실행 중인 exe도 이름은 바꿀 수 있음
        FileMove newF, me
    } catch as e {
        if !FileExist(me) && FileExist(oldF)
            try FileMove oldF, me
        OwnDlg()
        MsgBox "파일을 바꾸지 못했어요. (폴더에 쓰기 권한이 있는지 확인해 주세요)`n" e.Message, "업데이트", "Icon!"
        return
    }
    Run '"' me '"'
    ExitApp
}
UpdHashNow() {                                         ; 지금 서버가 알려 주는 지문 (못 받으면 "")
    try {
        req := ComObject("WinHttp.WinHttpRequest.5.1")
        req.Open("GET", ShareUrl "?update=1" (METER_ONLY ? "&kind=meter" : ""), false)
        req.SetTimeouts(5000, 5000, 15000, 30000)
        req.Send()
        if req.Status != 200
            return ""
        l := StrSplit(StrReplace(RespText(req), "`r"), "`n")
    } catch
        return ""
    if l.Length < 2 || l[1] != (METER_ONLY ? "ok update meter" : "ok update") || !RegExMatch(l[2], "^[0-9a-f]{64}$")
        return ""
    return l[2]
}
Sha256(buf, size) {
    hAlg := 0, hash := Buffer(32)
    DllCall("bcrypt\BCryptOpenAlgorithmProvider", "ptr*", &hAlg, "wstr", "SHA256", "ptr", 0, "uint", 0)
    DllCall("bcrypt\BCryptHash", "ptr", hAlg, "ptr", 0, "uint", 0, "ptr", buf, "uint", size, "ptr", hash, "uint", 32)
    DllCall("bcrypt\BCryptCloseAlgorithmProvider", "ptr", hAlg, "uint", 0)
    hex := ""
    loop 32
        hex .= Format("{:02x}", NumGet(hash, A_Index - 1, "UChar"))
    return hex
}
B64Dec(s) {
    n := 0
    DllCall("crypt32\CryptStringToBinaryW", "str", s, "uint", 0, "uint", 1, "ptr", 0, "uint*", &n, "ptr", 0, "ptr", 0)
    buf := Buffer(n)
    DllCall("crypt32\CryptStringToBinaryW", "str", s, "uint", 0, "uint", 1, "ptr", buf, "uint*", &n, "ptr", 0, "ptr", 0)
    return buf
}
SetTimer () => UpdCheck(), -15000                      ; 켜고 15초 뒤
SetTimer () => UpdCheck(), 10800000                    ; 그 뒤 3시간마다
LoadNames()
; 글자 ↔ 바이트 (구글로 보낼 때 UTF-8)
Utf8Bytes(s) {
    n := StrPut(s, "UTF-8") - 1
    buf := Buffer(n + 1), StrPut(s, buf, "UTF-8")
    arr := ComObjArray(0x11, Max(n, 1))
    DllCall("RtlMoveMemory", "ptr", NumGet(ComObjValue(arr) + 8 + A_PtrSize, "ptr"), "ptr", buf, "ptr", n)
    return arr
}
RespText(req) {
    body := req.ResponseBody
    if !IsObject(body)
        return ""
    return StrGet(NumGet(ComObjValue(body) + 8 + A_PtrSize, "ptr"), body.MaxIndex() + 1, "UTF-8")
}
UriEnc(s) {
    buf := Buffer(StrPut(s, "UTF-8")), StrPut(s, buf, "UTF-8"), out := ""
    loop buf.Size - 1 {
        b := NumGet(buf, A_Index - 1, "UChar")
        out .= (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) ? Chr(b) : Format("%{:02X}", b)
    }
    return out
}


; ================= 버튼 =================
JobMenu(*) {
    m := Menu()
    for j in ["도사", "주술사", "전사", "도적"]
        m.Add(j (j = Job ? "  ✓" : ""), PickJob.Bind(j))
    m.Add()
    m.Add("차수 (순위에 쓰임)", TierSubMenu())
    m.Add("총체력·총마력 직접 입력…", SetStat)
    m.Add("목표 경험치 직접 입력…", SetGoal)
    ShowMenu(m)
}
; 차수 고르기: 자동(총체력·총마력으로 계산) 또는 직접
TierSubMenu() {
    m := Menu()
    auto := "자동 (총체력·총마력으로)"
    if TierFix = ""
        auto .= " → 지금 " CurTier()
    m.Add(auto, (*) => PickTier(""))
    if TierFix = ""
        m.Check(auto)
    m.Add()
    names := ["입문"]
    if Tiers.Has(Job)
        for t in Tiers[Job]
            names.Push(t[1])
    for i, nm in names {
        label := (i = 1 ? "입문" : (i - 1) "차 " nm)
        m.Add(label, ((v, *) => PickTier(v)).Bind(nm))
        if TierFix = nm
            m.Check(label)
    }
    return m
}
; 내 차수가 바뀌었는지(승급) 확인. 순위를 '내 직업·지난 차수'로 골라 두었으면 새 차수로 같이 넘김
;   (예: 도사 명인을 골라 둔 채 진인이 되면 순위도 도사 진인으로)
TierCheck() {
    global LastTier, RvTier
    now := CurTier(), old := LastTier
    if now = old
        return false
    LastTier := now
    IniWrite now, IniFile, "캐릭터", "지난차수"
    return true
}
PickTier(v) {
    global TierFix
    TierFix := v
    IniWrite v, IniFile, "캐릭터", "차수"
    Tip("내 차수: " (v = "" ? "자동 (" CurTier() ")" : CurTier()))
    TierCheck()
    Show()
    MiniRankLoad()
}
; 직업·차수 버튼 글자 (예: "도사 진인 ▾")
JobBtnRefresh() {
    try JobBtn.Text := Job " " CurTier() " ▾"
}
; 경험치를 '1,060억'처럼
FmtEok(v) => Comma(Round(v / 100000000)) "억"
; ---------- 직업 · 차수 설정 창 (바람의나라 리파인 도감의 승급 기준) ----------
; 승급 필요 경험치 = 바로 앞 차수 기준에서 이번 차수 기준까지 (체력 50 = 1,000만, 마력 25 = 1,000만)
JobDialog(*) {
    global JobGui
    try JobGui.Destroy()
    JobGui := Gui("+AlwaysOnTop", "직업 · 차수 설정")
    JobGui.SetFont("s10", "맑은 고딕")
    JobGui.AddText("w560", "① 내 직업을 누르세요")
    for i, j in ["도사", "주술사", "전사", "도적"] {
        b := JobGui.AddButton((i = 1 ? "xm" : "x+8") " w134 h36", (j = Job ? "● " : "") j)
        b.OnEvent("Click", JobDlgPick.Bind(j))
    }
    JobGui.AddText("xm y+16 w560", "② " Job " 승급 기준  (바람의나라 리파인 도감 · 2026년 12월 6일 서버 자료)")
    lv := JobGui.AddListView("xm w560 r5 -Multi NoSortHdr Grid", ["차수", "명칭", "기준 체력", "기준 마력", "승급 필요 경험치", "0부터 누적"])
    cur := CurTier(), cum := 0
    lv.Add(, "입문" (cur = "입문" ? "  ◀ 지금" : ""), "입문", "", "", "", "")
    for i, t in Tiers[Job] {
        cum += t[4]
        lv.Add(, i "차" (cur = t[1] ? "  ◀ 지금" : ""), t[1], Comma(t[2]), t[3] > 0 ? Comma(t[3]) : "—", Comma(t[4]) "억", Comma(cum) "억")
    }
    loop 6
        lv.ModifyCol(A_Index, A_Index <= 2 ? 80 : "AutoHdr")
    lv.ModifyCol(1, 90)
    JobGui.SetFont("s9")
    JobGui.AddText("xm w560 c666666", "남은 경험치는 체력·마력 구간표로 계산해요. (예: 도사·주술사 체력 40만까지 50당 1천만, 40~50만 2천만…)`n이 표로 계산한 승급 경험치가 리파인 도감 값과 모두 같아요. 전사·도적은 체력만 봐요.")
    JobGui.SetFont("s10")
    ; 지금 상태
    st := CurHP > 0 ? "지금 총체력 / 총마력: " Comma(CurHP) " / " Comma(CurMP) : "총체력·총마력을 아직 못 읽었어요 (오른쪽 상태창 탭을 한 번 열거나 [수정]으로 넣어 주세요)"
    nt := NextTier()
    if nt != "" && nt[1] = "최고 차수"
        st .= "`n최고 차수예요. 아래 ④에서 목표 체력·마력을 정하면 남은 경험치를 계산해요."
    else if nt != "" && LastExp != ""
        st .= "`n" (nt[1] ~= "^목표" ? "목표" : "다음 승급 (" nt[1] ")") "까지 남은 경험치: " (nt[2] - LastExp <= 0 ? (nt[1] ~= "^목표" ? "목표 달성!" : "승급 가능!") : FmtS(nt[2] - LastExp))
    else if nt != ""
        st .= "`n" (nt[1] ~= "^목표" ? "목표" : "다음 승급 (" nt[1] ")") "까지 필요한 경험치: " FmtS(nt[2]) " (지금 경험치를 읽으면 남은 양을 보여 줘요)"
    JobGui.AddText("xm y+12 w560", st)
    ; ④ 목표 체력·마력 (최고 차수 뒤에도, 최대 1억)
    JobGui.AddText("xm y+16 w560", "④ 목표 체력·마력 — " (GoalHP || GoalMP ? "지금 목표: 체력 " (GoalHP ? Comma(GoalHP) : "—") " / 마력 " (GoalMP ? Comma(GoalMP) : "—") : "안 정함 (다음 차수까지 계산)"))
    JobGui.AddText("xm y+8 w40 h26 0x200", "체력")
    eh := JobGui.AddEdit("x+4 yp w150 h26", GoalHP ? Comma(GoalHP) : "")
    JobGui.AddText("x+16 yp w40 h26 0x200", "마력")
    em := JobGui.AddEdit("x+4 yp w150 h26", GoalMP ? Comma(GoalMP) : "")
    gs := JobGui.AddButton("x+12 yp-2 w90 h30 Default", "정하기")
    gc := JobGui.AddButton("x+8 yp w60 h30", "지우기")
    gs.OnEvent("Click", JobDlgGoal.Bind(eh, em))
    gc.OnEvent("Click", (*) => (SaveGoalStat(0, 0), JobDialog()))
    JobGui.SetFont("s9")
    JobGui.AddText("xm y+6 w560 c666666", "비운 칸은 목표 없음(지금 값 그대로)으로 봐요. 최대 1억까지. 정해 두면 차수 대신 이 목표까지 남은 경험치를 보여 줘요.`n구간표 끝(도사·주술사 체력 140만·마력 200만, 전사·도적 체력 270만·마력 75만)을 넘는 양은 표의 마지막 구간 값으로 계산해요.")
    JobGui.SetFont("s10")
    JobGui.AddText("xm y+16 w560", "③ 내 차수 (순위·기록에 쓰여요) — 지금: " (TierFix = "" ? "자동 → " cur : "직접 고름 → " cur))
    a := JobGui.AddButton("xm w270 h34", (TierFix = "" ? "● " : "") "자동 (총체력·총마력으로 알아내기)")
    a.OnEvent("Click", (*) => (PickTier(""), JobDialog()))
    p := JobGui.AddButton("x+20 w270 h34", "표에서 고른 줄의 차수로 정하기")
    p.OnEvent("Click", JobDlgTier.Bind(lv))
    c := JobGui.AddButton("xm y+16 w560 h32", "닫기")
    c.OnEvent("Click", (*) => JobGui.Destroy())
    JobGui.OnEvent("Escape", (*) => JobGui.Destroy())
    JobGui.Show()
}
JobDlgPick(j, *) {
    PickJob(j)
    JobDialog()
}
JobDlgGoal(eh, em, *) {
    h := GoalNum(eh.Value), m := GoalNum(em.Value)
    if h < 0 || m < 0 {
        MsgBox "체력·마력은 0 ~ 1억(100,000,000) 사이 숫자로 적어 주세요.`n예) 1,200,000  또는  120만  또는  1억", "목표 체력·마력", "0x40000 Icon!"
        return
    }
    SaveGoalStat(h, m)
    JobDialog()
}
; "1,200,000" / "120만" / "1억" / "1억 2000만" → 숫자. 빈칸 = 0, 틀리거나 1억 넘으면 -1
GoalNum(s) {
    s := StrReplace(StrReplace(Trim(s), ",", ""), " ", "")
    if s = ""
        return 0
    if RegExMatch(s, "^(?:(\d+)억)?(?:(\d+)만)?(\d*)$", &mt) && s ~= "\d" {
        v := (mt[1] = "" ? 0 : Integer(mt[1])) * 100000000 + (mt[2] = "" ? 0 : Integer(mt[2])) * 10000 + (mt[3] = "" ? 0 : Integer(mt[3]))
        return v <= 100000000 ? v : -1
    }
    return -1
}
SaveGoalStat(h, m) {
    global GoalHP, GoalMP
    GoalHP := h, GoalMP := m
    IniWrite h, IniFile, "목표", "체력"
    IniWrite m, IniFile, "목표", "마력"
    Tip(h || m ? "목표: 체력 " Comma(h) " / 마력 " Comma(m) : "목표를 지웠어요 (다음 차수까지 계산)")
    Show()
}
JobDlgTier(lv, *) {
    row := lv.GetNext()
    if !row {
        MsgBox "표에서 차수 줄을 먼저 눌러 주세요.", "직업 · 차수 설정", "0x40000"
        return
    }
    PickTier(lv.GetText(row, 2))
    JobDialog()
}
; 경험치를 못 읽을 때 지금 경험치를 직접 넣음 (다음 승급까지 계산에 씀)
SetExp(*) {
    global LastExp, ExpManual
    OwnDlg()
    r := InputBox("지금 경험치를 적어 주세요.`n예) 51억 946만  또는  5109460000", "현재 경험치", "w300 h130", LastExp = "" ? "" : Fmt(LastExp))
    if r.Result != "OK"
        return
    v := ParseExp(r.Value)
    if v = "" {
        OwnDlg()
        MsgBox "숫자를 읽지 못했어요. 예) 51억 946만", "현재 경험치", "Icon!"
        return
    }
    LastExp := v, ExpManual := true
    Show()
    vExp.Text := "경험치(입력) " Fmt(v)
}
SetStat(*) {
    global CurHP, CurMP
    OwnDlg()
    r := InputBox("총체력과 총마력을 띄어서 적어 주세요.`n예) 80900 102575", "총체력·총마력", "w300 h130", CurHP " " CurMP)
    if r.Result != "OK"
        return
    p := StrSplit(Trim(RegExReplace(r.Value, "[^0-9 ]")), " ", " ")
    if p.Length < 2
        return
    old := CurTier()
    CurHP := Integer(p[1]), CurMP := Integer(p[p.Length])
    IniWrite CurHP, IniFile, "캐릭터", "체력"
    IniWrite CurMP, IniFile, "캐릭터", "마력"
    Show()
    if TierCheck()
        MiniRankLoad()
}
PickJob(j, *) {
    global Job
    Job := j
    IniWrite j, IniFile, "캐릭터", "직업"
    TierCheck()
    Show()
    MiniRankLoad()
}
SetGoal(*) {
    global GoalLeft0, GoalName, GainAtGoal
    OwnDlg()
    r := InputBox("목표까지 지금 남은 경험치를 적어 주세요.`n예) 996억 2002만", "목표 설정", "w300 h130")
    if r.Result != "OK"
        return
    v := ParseExp(r.Value)
    if v = "" {
        MsgBox "숫자를 읽지 못했어요. 예) 996억2002만"
        return
    }
    n := InputBox("목표 이름 (예: 진인)", "목표 이름", "w300 h110", GoalName)
    GoalName := n.Result = "OK" && n.Value != "" ? n.Value : GoalName
    GoalLeft0 := v, GainAtGoal := Gain
    IniWrite GoalLeft0, IniFile, "목표", "남은"
    IniWrite GoalName, IniFile, "목표", "이름"
    Show()
}
; 측정 시작: 처음부터 새로 잼. 재는 중에 누르면 실수 방지로 "한 번 더"(3초 안에 다시 누르면 시작)
MeasureStart(*) {
    static armed := false
    if !Paused && Gain > 0 && !armed {
        armed := true
        for b in StartBtns
            b.Text := "한 번 더", Paint(b, "8A3434", "FFFFFF")
        SetTimer Disarm, -3000
        return
    }
    SetTimer Disarm, 0
    armed := false
    ResetSession()
    if Paused
        SetPaused(false, false)
    PaintMeasure()
    Tip("측정을 처음부터 시작해요")
    Disarm() {
        armed := false
        PaintMeasure()
    }
}
; 측정 종료: 시간·경험치 세기를 멈추고 결과를 그대로 보여 줌
MeasureStop(*) {
    global PausedBy
    if Paused
        return
    SetPaused(true)
    PausedBy := "manual"
    Tip("측정 종료 — 결과를 그대로 보여 줘요")
}
TogglePause(*) => SetPaused(!Paused)      ; 메뉴의 "이어서 측정"
SetPaused(v, shift := true) {
    global Paused, PauseT, StartT, LastTickT, LastGainT
    if v = Paused
        return
    Paused := v
    if !Paused
        LastGainT := A_TickCount               ; 다시 잴 때부터 자동 종료 시간을 새로 셈
    if Paused
        PauseT := A_TickCount
    else if shift {                        ; 멈춰 있던 시간은 경과 시간에서 뺌
        dur := A_TickCount - PauseT
        StartT += dur, LastTickT := A_TickCount
        for h in Hist
            h[1] += dur
    }
    PaintMeasure()
    Show()
}
; 종료 상태면 [측정 시작]을 강조색으로 (다음에 누를 버튼), [측정 종료]는 흐리게
PaintMeasure() {
    for b in StartBtns
        b.Text := "측정 시작", Paused ? Paint(b, ACC, C_ONTXT) : Paint(b, C_BTN, C_BTNTXT)
    for b in StopBtns
        Paused ? Paint(b, C_BTN, "5E6570") : Paint(b, C_BTN, C_BTNTXT)
}
; 경험치가 AutoStopMin분 동안 안 오르면 측정 자동 종료. 시간은 마지막으로 오른 때까지만 셈 (쉰 시간이 시간당 경험치를 깎지 않게)
CheckAutoStop() {
    global PauseT, PausedBy
    if !AutoStopMin || Paused || Gain <= 0 || A_TickCount - LastGainT < AutoStopMin * 60000
        return
    SetPaused(true)
    PausedBy := "auto"
    PauseT := LastGainT
    Show()
    Tip(AutoStopMin "분 동안 경험치가 안 올라서 측정을 멈췄어요" (AutoStart ? " (다시 오르면 저절로 시작)" : ""))
}
ResetSession(*) {
    global Gain, LastExp, StartT, Hist, GainAtGoal, GoalLeft0, PauseT, LastGainT, WaitGain, PausedBy, ShareSid
    PauseT := A_TickCount, LastGainT := A_TickCount
    WaitGain := AutoStart ? true : false, PausedBy := ""
    if GoalLeft0 > 0 {
        GoalLeft0 := Max(0, GoalLeft0 - (Gain - GainAtGoal))
        IniWrite GoalLeft0, IniFile, "목표", "남은"
    }
    Gain := 0, GainAtGoal := 0, LastExp := "", StartT := A_TickCount, Hist := [[A_TickCount, 0]]
    loop SparkVals.Length {                  ; 분당 막대도 지난 측정 것을 지움 (처음부터 새로)
        SparkVals[A_Index] := 0
        try Spark[A_Index].Value := 0
    }
    for c in [vRate, vTime, vEta, mRate, mSec, mMin, mEta]
        c.Text := "—"
    for c in [vSec, vMin, vGain]             ; 카드 칸은 앞에 여백을 둬야 보임
        c.Text := "  —"
    vBar.Value := 0, mBar.Value := 0
}

#Include bnr_ocr.ahk
