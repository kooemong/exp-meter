; ================= 화면 글자 읽기 (v3.5부터 PowerShell 없이 미터기 안에서 직접) =================
; 예전에는 숨긴 PowerShell + C# 코드로 읽었는데, 백신이 의심해서 같은 방법을 AHK로 옮김.
;  - Img_*   : 화면 캡처(GDI), 크기 바꾸기·그림 파일(GDI+)
;  - Rec_Read  : 오른쪽 아래 경험치·체력·마력 (초록 글자, 템플릿 비교)
;  - SRec_Read : 상태창 총체력·총마력 (짙은 갈색 글자, 1칸 어긋남 봐 주는 비교)
;  - Map_Read  : 위쪽 맵 이름 (흰 글자만 남겨서 Windows 글자 인식)
; 글자 모양(10×15)은 15줄 × 10칸 비트를 3개의 정수(6줄·6줄·3줄)로 묶어서 비교해요.

Ocr_Init() {
    global OcrPop, OcrGdip, RecT, SRecT
    static done := false
    if done
        return
    done := true
    OcrPop := Buffer(65536)                       ; 16비트 숫자 안의 1의 개수 표
    NumPut "UChar", 0, OcrPop, 0
    loop 65535
        NumPut "UChar", NumGet(OcrPop, A_Index >> 1, "UChar") + (A_Index & 1), OcrPop, A_Index
    DllCall("LoadLibrary", "str", "gdiplus", "ptr")
    si := Buffer(24, 0), NumPut("UInt", 1, si, 0)
    DllCall("gdiplus\GdiplusStartup", "ptr*", &tok := 0, "ptr", si, "ptr", 0)
    OcrGdip := tok
    RecT := Tpl_Load(Rec_TplStr())
    SRecT := Tpl_Load(SRec_TplStr())
}

; ---------- 글자 모양 묶기 ----------
; "8:0001110…;0:…" → [[글자, a1, a2, a3, d1, d2, d3], …]  (d = 1칸 넓힌 모양)
Tpl_Load(s) {
    out := []
    for p in StrSplit(s, ";") {
        i := InStr(p, ":")
        if !i
            continue
        bits := SubStr(p, i + 1)
        rows := []
        loop 15 {
            y := A_Index - 1, r := 0
            loop 10
                if SubStr(bits, y * 10 + A_Index, 1) = "1"
                    r |= 1 << (A_Index - 1)
            rows.Push(r)
        }
        out.Push(Pack_Rows(SubStr(p, 1, i - 1), rows))
    }
    return out
}
Pack_Rows(ch, rows) {
    a := [0, 0, 0], d := [0, 0, 0]
    for y, r in rows {
        h := (r | (r << 1) | (r >> 1)) & 0x3FF
        dv := h
        if y > 1 {
            r2 := rows[y - 1], dv |= (r2 | (r2 << 1) | (r2 >> 1)) & 0x3FF
        }
        if y < 15 {
            r2 := rows[y + 1], dv |= (r2 | (r2 << 1) | (r2 >> 1)) & 0x3FF
        }
        k := (y - 1) // 6 + 1, sh := 10 * Mod(y - 1, 6)
        a[k] |= r << sh, d[k] |= dv << sh
    }
    return [ch, a[1], a[2], a[3], d[1], d[2], d[3]]
}
Pop64(v) => NumGet(OcrPop, v & 0xFFFF, "UChar") + NumGet(OcrPop, (v >> 16) & 0xFFFF, "UChar")
          + NumGet(OcrPop, (v >> 32) & 0xFFFF, "UChar") + NumGet(OcrPop, (v >> 48) & 0xFFFF, "UChar")

; ---------- 그림 ----------
; {buf, ptr, w, h, stride} — 한 칸 4바이트(BGRA), 위에서 아래로
Img_New(w, h) {
    b := Buffer(Max(1, w * h * 4), 0)
    return {buf: b, ptr: b.Ptr, w: w, h: h, stride: w * 4}
}
; 화면 좌표 (x, y, w, h)를 찍음.
; 게임 창 안이면 게임 창을 직접 찍어서(PrintWindow) 위에 겹친 창(미터기 자신 등)이 같이 찍히지 않게 하고,
; 그게 안 되면(검은 그림이 3번 연속 등) 예전처럼 화면을 찍음
;   ⚠ 3번 실패한 뒤에도 1초마다 게임 창 찍기를 다시 해 봄. 전에는 한 번 3번 실패하면(절망으로 화면이 까매질 때 등) 끝까지
;     화면 찍기만 해서, 도사넘락 창이 게임 오른쪽 아래 숫자 위에 겹쳐 있으면 마력을 못 읽고 공력증강이 안 나갔음(2026-12-12)
Img_Capture(x, y, w, h) {
    static fails := 0, failT := 0
    if fails < 3 || A_TickCount - failT >= 1000 {
        r := Img_CaptureGame(x, y, w, h)
        if r = -1                       ; 게임 창 밖이거나 창이 없음 → 화면에서
            return Img_CaptureScreen(x, y, w, h)
        if IsObject(r) {
            fails := 0
            return r
        }
        fails++, failT := A_TickCount
    }
    return Img_CaptureScreen(x, y, w, h)
}
; 게임 창 전체를 PrintWindow로 찍어 0.3초 동안 기억해 두고 잘라 씀 (한 번 찍는 데 약 0.02초)
Img_CaptureGame(x, y, w, h) {
    static snap := 0
    global Img_SnapAge                  ; 게임 창 그림을 몇 ms 동안 다시 쓸지 (없으면 300, 도사넘락은 더 짧게)
    maxAge := IsSet(Img_SnapAge) ? Img_SnapAge : 300
    hw := WinExist("ahk_exe " GameExe)
    if !hw || DllCall("IsIconic", "ptr", hw)
        return -1
    WinGetPos &wx, &wy, &ww, &wh, hw
    if ww < 50 || wh < 50 || x < wx || y < wy || x + w > wx + ww || y + h > wy + wh
        return -1
    if !IsObject(snap) || snap.hw != hw || snap.w != ww || snap.h != wh || A_TickCount - snap.t > maxAge {
        hdcS := DllCall("GetDC", "ptr", 0, "ptr")
        hdcM := DllCall("CreateCompatibleDC", "ptr", hdcS, "ptr")
        bi := Buffer(40, 0)
        NumPut "UInt", 40, "Int", ww, "Int", -wh, "UShort", 1, "UShort", 32, bi
        hbm := DllCall("CreateDIBSection", "ptr", hdcM, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        old := DllCall("SelectObject", "ptr", hdcM, "ptr", hbm, "ptr")
        ok := DllCall("PrintWindow", "ptr", hw, "ptr", hdcM, "uint", 2)    ; 2 = PW_RENDERFULLCONTENT (게임 화면까지)
        DllCall("GdiFlush")
        img := Img_New(ww, wh)
        DllCall("RtlMoveMemory", "ptr", img.ptr, "ptr", bits, "uptr", ww * wh * 4)
        DllCall("SelectObject", "ptr", hdcM, "ptr", old)
        DllCall("DeleteObject", "ptr", hbm)
        DllCall("DeleteDC", "ptr", hdcM)
        DllCall("ReleaseDC", "ptr", 0, "ptr", hdcS)
        if !ok
            return 0
        ; 온통 검은색이면 실패 (가운데 쪽 점 몇십 개만 봄)
        lit := false
        loop 8 {
            py := Floor(wh * (A_Index + 0.5) / 10)
            loop 8 {
                px := Floor(ww * (A_Index + 0.5) / 10)
                if NumGet(img.ptr, py * img.stride + px * 4, "UInt") & 0xFFFFFF {
                    lit := true
                    break 2
                }
            }
        }
        if !lit
            return 0
        snap := {hw: hw, w: ww, h: wh, t: A_TickCount, img: img}
    }
    src := snap.img, out := Img_New(w, h)
    ox := x - wx, oy := y - wy
    loop h
        DllCall("RtlMoveMemory", "ptr", out.ptr + (A_Index - 1) * out.stride, "ptr", src.ptr + (oy + A_Index - 1) * src.stride + ox * 4, "uptr", w * 4)
    return out
}
Img_CaptureScreen(x, y, w, h) {
    img := Img_New(w, h)
    hdcS := DllCall("GetDC", "ptr", 0, "ptr")
    hdcM := DllCall("CreateCompatibleDC", "ptr", hdcS, "ptr")
    bi := Buffer(40, 0)
    NumPut "UInt", 40, "Int", w, "Int", -h, "UShort", 1, "UShort", 32, bi
    hbm := DllCall("CreateDIBSection", "ptr", hdcM, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
    old := DllCall("SelectObject", "ptr", hdcM, "ptr", hbm, "ptr")
    DllCall("BitBlt", "ptr", hdcM, "int", 0, "int", 0, "int", w, "int", h, "ptr", hdcS, "int", x, "int", y, "uint", 0x00CC0020)
    DllCall("GdiFlush")
    DllCall("RtlMoveMemory", "ptr", img.ptr, "ptr", bits, "uptr", w * h * 4)
    DllCall("SelectObject", "ptr", hdcM, "ptr", old)
    DllCall("DeleteObject", "ptr", hbm)
    DllCall("DeleteDC", "ptr", hdcM)
    DllCall("ReleaseDC", "ptr", 0, "ptr", hdcS)
    return img
}
Img_ToGdip(img) {                                   ; 알파는 무시(화면 캡처는 알파가 0)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", img.w, "int", img.h, "int", img.stride, "int", 0x22009, "ptr", img.ptr, "ptr*", &bmp := 0)
    return bmp
}
Img_FromGdip(bmp) {
    DllCall("gdiplus\GdipGetImageWidth", "ptr", bmp, "uint*", &w := 0)
    DllCall("gdiplus\GdipGetImageHeight", "ptr", bmp, "uint*", &h := 0)
    img := Img_New(w, h)
    rc := Buffer(16, 0), NumPut("Int", 0, "Int", 0, "Int", w, "Int", h, rc)
    bd := Buffer(32, 0)
    NumPut "UInt", w, "UInt", h, "Int", img.stride, "Int", 0x26200A, bd, 0
    NumPut "ptr", img.ptr, bd, 16
    DllCall("gdiplus\GdipBitmapLockBits", "ptr", bmp, "ptr", rc, "uint", 5, "int", 0x26200A, "ptr", bd)   ; 읽기 + 내 버퍼로
    DllCall("gdiplus\GdipBitmapUnlockBits", "ptr", bmp, "ptr", bd)
    return img
}
; 고품질(바이큐빅)로 크기 바꾸기. bg가 있으면 그 색으로 채운 큰 그림의 (ox, oy)에 그림 (사냥터 글자 인식용)
Img_Scale(img, w2, h2, cw := 0, ch := 0, ox := 0, oy := 0, bg := "") {
    src := Img_ToGdip(img)
    cw := cw || w2, ch := ch || h2
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", cw, "int", ch, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &dst := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", dst, "ptr*", &g := 0)
    if bg != ""
        DllCall("gdiplus\GdipGraphicsClear", "ptr", g, "uint", bg)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)    ; HighQualityBicubic
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)      ; Half
    DllCall("gdiplus\GdipDrawImageRectI", "ptr", g, "ptr", src, "int", ox, "int", oy, "int", w2, "int", h2)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
    out := Img_FromGdip(dst)
    DllCall("gdiplus\GdipDisposeImage", "ptr", dst)
    DllCall("gdiplus\GdipDisposeImage", "ptr", src)
    return out
}
; 크림색·흰 글자만 남겨 크기 바꾸기 (검은 글자 + 흰 바탕). 버프 목록처럼 뒤 배경(파란 기둥 등)이 비치는 글자용 (도사넘락, 2026-12-10)
;   s = 0.6R + 0.4B 가 t(0~1)보다 크면 글자 — 크림 F0E0C0 ≈ 0.87, 노랑·빨강·파랑·회색 바탕 ≈ 0.4~0.7. GDI+ 안에서 하니 빠름
Img_ScaleCream(img, w2, h2, t := 0.76) {
    src := Img_ToGdip(img)
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", w2, "int", h2, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &dst := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", dst, "ptr*", &g := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g, "int", 7)
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", g, "int", 4)
    m := Buffer(100, 0)                                  ; 5x5: 결과 = 1 - (0.6R + 0.4B), 알파 = 1
    for i, v in [-0.6, -0.6, -0.6, 0, 0,   0, 0, 0, 0, 0,   -0.4, -0.4, -0.4, 0, 0,   0, 0, 0, 0, 0,   1, 1, 1, 1, 1]
        NumPut("Float", v, m, (i - 1) * 4)
    DllCall("gdiplus\GdipCreateImageAttributes", "ptr*", &ia := 0)
    DllCall("gdiplus\GdipSetImageAttributesColorMatrix", "ptr", ia, "int", 0, "int", 1, "ptr", m, "ptr", 0, "int", 0)
    DllCall("gdiplus\GdipSetImageAttributesThreshold", "ptr", ia, "int", 0, "int", 1, "float", 1 - t)
    DllCall("gdiplus\GdipDrawImageRectRectI", "ptr", g, "ptr", src, "int", 0, "int", 0, "int", w2, "int", h2
        , "int", 0, "int", 0, "int", img.w, "int", img.h, "int", 2, "ptr", ia, "ptr", 0, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImageAttributes", "ptr", ia)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g)
    out := Img_FromGdip(dst)
    DllCall("gdiplus\GdipDisposeImage", "ptr", dst)
    DllCall("gdiplus\GdipDisposeImage", "ptr", src)
    return out
}
Img_FromFile(path) {
    DllCall("gdiplus\GdipCreateBitmapFromFile", "wstr", path, "ptr*", &bmp := 0)
    if !bmp
        throw Error("그림을 못 열었어요: " path)
    img := Img_FromGdip(bmp)
    DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
    return img
}
Img_SavePng(img, path) {
    bmp := Img_ToGdip(img)
    clsid := Buffer(16), DllCall("ole32\CLSIDFromString", "wstr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "ptr", clsid)
    DllCall("gdiplus\GdipSaveImageToFile", "ptr", bmp, "wstr", path, "ptr", clsid, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "ptr", bmp)
}
Img_Crop(img, x, y, w, h) {
    out := Img_New(w, h)
    loop h
        DllCall("RtlMoveMemory", "ptr", out.ptr + (A_Index - 1) * out.stride, "ptr", img.ptr + (y + A_Index - 1) * img.stride + x * 4, "uptr", w * 4)
    return out
}

; ---------- 작은 도구 ----------
RoundEven(x) {                                      ; C#·PowerShell처럼 .5는 짝수 쪽으로
    f := Floor(x), r := x - f
    return Integer(r > 0.5 ? f + 1 : r < 0.5 ? f : (Mod(f, 2) = 0 ? f : f + 1))
}
SortBy(arr, fn) {                                   ; 삽입 정렬 (몇백 개 이하)
    loop arr.Length - 1 {
        i := A_Index + 1, v := arr[i], j := i - 1
        while j >= 1 && fn(arr[j], v) > 0 {
            arr[j + 1] := arr[j], j--
        }
        arr[j + 1] := v
    }
    return arr
}

; ================= 경험치·체력·마력 (오른쪽 아래 초록 글자) =================
Rec_Read(img) {
    global RecM, RecW, RecH, RecS
    Ocr_Init()
    W := img.w, H := img.h, p := img.ptr, st := img.stride
    S := Max(0.5, H / 302.0)
    M := Buffer(W * H, 0), on := []
    loop H {
        row := p + (A_Index - 1) * st, base := (A_Index - 1) * W
        loop W {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            g := (v >> 8) & 255
            if g >= 90 && g > ((v >> 16) & 255) + 20 && g > (v & 255) {
                NumPut "UChar", 1, M, base + A_Index - 1
                on.Push(base + A_Index - 1)
            }
        }
    }
    RecM := M, RecW := W, RecH := H, RecS := S
    ; 1) 초록 덩어리(글자 후보)
    seen := Buffer(W * H, 0), comps := []
    hMin := Integer(7 * S), hMax := Integer(19 * S) + 1, wMax := Integer(26 * S) + 1
    for i0 in on {
        if NumGet(seen, i0, "UChar")
            continue
        NumPut "UChar", 1, seen, i0
        stk := [i0], n := 0
        x0 := x1 := Mod(i0, W), y0 := y1 := i0 // W
        while stk.Length {
            v := stk.Pop(), a := Mod(v, W), c := v // W, n++
            if a < x0
                x0 := a
            if a > x1
                x1 := a
            if c < y0
                y0 := c
            if c > y1
                y1 := c
            if a + 1 < W && NumGet(M, v + 1, "UChar") && !NumGet(seen, v + 1, "UChar")
                NumPut("UChar", 1, seen, v + 1), stk.Push(v + 1)
            if a > 0 && NumGet(M, v - 1, "UChar") && !NumGet(seen, v - 1, "UChar")
                NumPut("UChar", 1, seen, v - 1), stk.Push(v - 1)
            if c + 1 < H && NumGet(M, v + W, "UChar") && !NumGet(seen, v + W, "UChar")
                NumPut("UChar", 1, seen, v + W), stk.Push(v + W)
            if c > 0 && NumGet(M, v - W, "UChar") && !NumGet(seen, v - W, "UChar")
                NumPut("UChar", 1, seen, v - W), stk.Push(v - W)
        }
        ch_ := y1 - y0 + 1, cw_ := x1 - x0 + 1          ; ※ AHK는 대소문자를 안 가려서 w/h 대신 이름을 다르게
        if ch_ >= hMin && ch_ <= hMax && cw_ <= wMax && n >= 8
            comps.Push([y0, x0, x1, y1])
    }
    ; 2) 같은 높이끼리 한 줄로
    SortBy(comps, (p, q) => p[1] != q[1] ? p[1] - q[1] : p[2] - q[2])
    lines := [], tol := Max(2, Integer(2 * S))
    for c in comps {
        hit := ""
        for L in lines
            if Abs(L[1][1] - c[1]) <= tol {
                hit := L
                break
            }
        if hit = "" {
            hit := [], lines.Push(hit)
        }
        hit.Push(c)
    }
    ; 3) 줄마다 읽고 숫자 모양인 것만 → 아래에서부터 경험치, 마력, 체력
    found := [], gapMax := Integer(30 * S)
    for L in lines {
        SortBy(L, (p, q) => p[2] - q[2])
        cl := [[L[1]]]
        loop L.Length - 1 {
            c := L[A_Index + 1], last := cl[cl.Length]
            if c[2] - last[last.Length][3] > gapMax
                cl.Push([c])
            else
                last.Push(c)
        }
        for C in cl {
            Y0 := 9999, Y1 := 0, X0 := 9999, X1 := 0
            for c in C
                Y0 := Min(Y0, c[1]), Y1 := Max(Y1, c[4] + 1), X0 := Min(X0, c[2]), X1 := Max(X1, c[3] + 1)
            r := StrReplace(Rec_Band(Y0, Y1, X0, X1), "?")
            ; 1000억이 넘으면 게임이 "1040억"처럼 억까지만 보여 줌 → ^[0-9]+억$도 인정 (2026-12-12, 전엔 이 줄을 버려서 마력 줄을 경험치로 읽었음)
            if RegExMatch(r, "^[0-9]+억[0-9]+만$|^[0-9]+억$|^[0-9]+만[0-9]*$|^[0-9]{2,}$")
                found.Push([Y0, r])
        }
    }
    SortBy(found, (p, q) => p[1] - q[1])
    cnt := found.Length
    if !cnt || !RegExMatch(found[cnt][2], "[억만]")
        return ""
    return found[cnt][2] "|" (cnt >= 3 ? found[cnt - 2][2] : "") "|" (cnt >= 2 ? found[cnt - 1][2] : "")
}
Rec_Band(Y0, Y1, X0, X1) {
    global RecM, RecW, RecS, RecT
    M := RecM, W := RecW
    col := Buffer(W, 0)
    x := X0
    while x < X1 {
        y := Y0
        while y < Y1 {
            if NumGet(M, y * W + x, "UChar") {
                NumPut "UChar", 1, col, x
                break
            }
            y++
        }
        x++
    }
    out := "", cx := X0, gwMax := Integer(26 * RecS) + 1
    while cx < X1 {
        if !NumGet(col, cx, "UChar") {
            cx++
            continue
        }
        s := cx
        while cx < X1 && NumGet(col, cx, "UChar")
            cx++
        e := cx, ty0 := -1, ty1 := -1
        y := Y0
        while y < Y1 {
            x := s
            while x < e {
                if NumGet(M, y * W + x, "UChar") {
                    if ty0 < 0
                        ty0 := y
                    ty1 := y
                }
                x++
            }
            y++
        }
        gw := e - s, gh := ty1 - ty0 + 1
        if gw < 3 || gh < 4 || gw > gwMax {
            out .= "?"
            continue
        }
        g := [0, 0, 0]
        loop 15 {
            gy := A_Index - 1, r := 0, rowBase := (ty0 + gy * gh // 15) * W + s
            loop 10
                if NumGet(M, rowBase + (A_Index - 1) * gw // 10, "UChar")
                    r |= 1 << (A_Index - 1)
            g[gy // 6 + 1] |= r << (10 * Mod(gy, 6))
        }
        best := "?", bd := 999
        for t in RecT {
            d := Pop64(t[2] ^ g[1]) + Pop64(t[3] ^ g[2]) + Pop64(t[4] ^ g[3])
            if d < bd
                bd := d, best := t[1]
        }
        if bd > 35
            best := "?"
        if best != "_"
            out .= best
    }
    return out
}

; ================= 경험치·체력·마력 — 게임 설정 "상태 숫자: 글자"일 때 (크림색 글자) =================
; 숫자가 초록 그림 대신 크림색(약 F0E0A0) 글자로 나옴 (2026-12-09 확인). 초록을 못 찾았을 때만 씀.
; 체력(빨강)·마력(파랑) 막대를 찾아 줄 간격을 재고 → 체력·마력·경험치 줄을 잘라 → 크림색만 남겨 Windows 글자 인식.
; 막대를 못 찾으면(체력·마력이 거의 비었을 때 등) 지난번에 찾은 자리(그림 크기 비율)를 다시 씀.
Rec_ReadText(img) {
    static last := 0                                    ; [그림 폭, 높이, 체력 y0, y1, 마력 y0, y1, x0, x1]
    global RecTextInfo := ""                            ; 진단용: 막대를 어떻게 찾았는지
    W := img.w, H := img.h
    if W < 40 || H < 40
        return ""
    geo := Rec_FindBars(img)
    if IsObject(geo) {
        last := [W, H, geo*]
        RecTextInfo := "막대 찾음"
    } else if IsObject(last) {
        kx := W / last[1], ky := H / last[2]
        geo := [Round(last[3] * ky), Round(last[4] * ky), Round(last[5] * ky), Round(last[6] * ky), Round(last[7] * kx), Round(last[8] * kx)]
        RecTextInfo := "막대 못 찾음 → 지난 자리"
    } else {
        RecTextInfo := "막대 못 찾음"
        return ""
    }
    ry0 := geo[1], ry1 := geo[2], by0 := geo[3], by1 := geo[4], x0 := geo[5], x1 := geo[6]
    pitch := (by0 + by1) / 2 - (ry0 + ry1) / 2         ; 줄 간격
    if pitch < 6
        return ""
    half := Round(pitch * 0.55)
    xa := Max(0, x0 - 4), xb := Min(W, x1 + 6)
    rc := (ry0 + ry1) / 2, bc := (by0 + by1) / 2
    hp := Rec_TextLine(img, xa, Round(rc - half), xb, Round(rc + half))
    mp := Rec_TextLine(img, xa, Round(bc - half), xb, Round(bc + half))
    ex := Rec_TextLine(img, xa, Round(bc + pitch - half), xb, Round(bc + pitch + half))
    RecTextInfo .= Format(" (체력 줄 y{}, 마력 줄 y{}, 간격 {}) 읽음: [{}] [{}] [{}]", Round(rc), Round(bc), Round(pitch), hp, mp, ex)
    if !RegExMatch(ex, "^[0-9]+억[0-9]+만$|^[0-9]+억$|^[0-9]+만[0-9]*$")
        return ""
    return ex "|" hp "|" mp
}
; 체력 막대(빨강)와 바로 아래 마력 막대(파랑)를 찾음 → [체력 y0, y1, 마력 y0, y1, x0, x1] 또는 ""
Rec_FindBars(img) {
    ; 막대 테두리로 찾는 방법(FindBars2)을 먼저: 체력·마력 막대는 오른쪽부터 차서 덜 차면 왼쪽이 검정이라
    ; 색 띠로만 찾으면 글자 일부가 잘리거나(111억0048만 → 111억·48만) 마력 그림을 막대로 잡았음.
    ; 사냥 중 0.5초마다 3분 읽기: 잘못 읽음 36/361 → 저장 그림 50장 모두 바름(글자 모드 아닌 2장 빼고), 한 장 약 0.05초 (2026-12-09)
    g2 := Rec_FindBars2(img)
    if IsObject(g2)
        return g2
    W := img.w, H := img.h, p := img.ptr, st := img.stride
    need := Max(8, W * 0.12 / 2)                        ; 두 칸에 한 번만 보니 /2
    reds := [], blues := []
    loop H {
        y := A_Index - 1, row := p + y * st, nr := 0, nb := 0
        x := 0
        while x < W {
            v := NumGet(row, x * 4, "UInt")
            r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
            if r >= 190 && g <= 110 && b <= 70
                nr++
            else if b >= 140 && b > r + 40 && g > r
                nb++
            x += 2
        }
        reds.Push(nr >= need), blues.Push(nb >= need)
    }
    rb := Rec_Bands(reds), bb := Rec_Bands(blues)
    for R in rb
        for B in bb {
            hgt := R[2] - R[1]
            if B[1] >= R[2] && B[1] - R[2] <= Max(hgt * 4, H * 0.12) && Abs((B[2] - B[1]) - hgt) <= Max(6, hgt) {
                xs := Rec_BarX(img, B[1], B[2])
                if IsObject(xs) {
                    ; 마력이 덜 차면 파란 띠가 짧거나 가운데만 보여서 글자가 잘렸음(111억0048만 → 111억 / 48만, 2026-12-09)
                    ;   → 파란 띠에서 양옆으로 '막대 안'(색·빈 칸 검정·글자)을 따라가 창 테두리(갈색)에서 멈춘 막대 전체 폭.
                    ;   빨간 띠는 오른쪽 창 테두리(빨강)까지 이어져서 안 씀. 끝 6칸은 막대 옆 밝은 세로 줄('1'로 읽힘)
                    sp := Rec_BarSpan(img, (B[1] + B[2]) // 2, xs[1], xs[2])
                    if sp[2] - sp[1] >= 40
                        return [R[1], R[2], B[1], B[2], sp[1], sp[2] - 6]
                    return [R[1], R[2], B[1], B[2], xs[1], xs[2]]
                }
            }
        }
    return Rec_FindBars2(img)
}
; 못 찾았을 때: 체력·마력 중 한쪽 막대가 짧으면(덜 참) 위 기준(폭 12%)에 못 미침. 도사넘락은 게임 창 오른쪽 아래 28%를 통째로 읽어서 더 그럼.
;   → 점 개수 대신 '이어진 띠'로 긴 쪽 막대를 찾고, 그 막대 가로 범위 안에서만 바로 위(빨강)·아래(파랑) 짝을 찾음.
;   창 테두리도 붉은 갈색이라 가로 범위를 막대 안으로 좁혀야 함 (2026-12-09)
Rec_IsRed(v) => ((v >> 16) & 255) >= 60 && ((v >> 16) & 255) > ((v >> 8) & 255) * 2.5 && ((v >> 16) & 255) > (v & 255) * 2.5
Rec_IsBlue(v) => (v & 255) >= 120 && (v & 255) > ((v >> 16) & 255) + 40 && ((v >> 8) & 255) > ((v >> 16) & 255)
Rec_FindBars2(img) {
    W := img.w, H := img.h, p := img.ptr, st := img.stride
    runR := [], runB := []                              ; 줄마다 가장 긴 띠 [길이, 시작 x, 끝 x] (두 칸에 한 번, 3칸 이하 틈은 이어 봄)
    loop H {
        row := p + (A_Index - 1) * st
        bestR := [0, 0, 0], bestB := [0, 0, 0], lr := lb := -99, sr := sb := 0
        x := 0, i := 0
        while x < W {
            v := NumGet(row, x * 4, "UInt")
            if Rec_IsRed(v) {
                if i - lr > 3
                    sr := i
                lr := i
                if i - sr + 1 > bestR[1]
                    bestR := [i - sr + 1, sr * 2, i * 2]
            } else if Rec_IsBlue(v) {
                if i - lb > 3
                    sb := i
                lb := i
                if i - sb + 1 > bestB[1]
                    bestB := [i - sb + 1, sb * 2, i * 2]
            }
            x += 2, i++
        }
        runR.Push(bestR), runB.Push(bestB)
    }
    for which in [runB, runR] {                         ; 긴 파란 띠 → 위에서 빨강 / 긴 빨간 띠 → 아래에서 파랑
        isBlue := which = runB, fl := []
        for n in which
            fl.Push(n[1] >= 15)
        for bd in Rec_Bands(fl) {                       ; ※ b(파랑 값)와 이름이 겹치지 않게 bd (AHK는 대소문자를 안 가림)
            hgt := bd[2] - bd[1]
            if hgt < 4
                continue                                ; 창 테두리 선(2~3줄)
            top := which[bd[1] + 1], my := bd[1]        ; 띠가 가장 긴 줄에서 막대 끝까지 넓힘
            loop hgt
                if which[bd[1] + A_Index][1] > top[1]
                    top := which[bd[1] + A_Index], my := bd[1] + A_Index - 1
            xs := Rec_BarSpan(img, my, top[2], top[3])
            if xs[2] - xs[1] < 40
                continue
            ; 막대 위·아래 끝은 색이 아니라 '막대 안(색·검정) / 창 테두리(갈색)'로 잼 — 글자는 오른쪽 정렬이라 왼쪽 끝 몇 칸에서 봄
            m := Rec_BarRows(img, xs[1], my, H)
            if !IsObject(m) || m[2] - m[1] < 4
                continue
            gap := 0, y := isBlue ? m[1] - 1 : m[2]             ; 짝 막대: 테두리(12줄 이하)를 건너 바로 위(빨강) / 아래(파랑)
            while y >= 0 && y < H && gap <= 12 && !Rec_BarIn(img, xs[1], y)
                y += isBlue ? -1 : 1, gap++
            o := gap <= 12 && y >= 0 && y < H ? Rec_BarRows(img, xs[1], y, H) : ""
            if !IsObject(o) || Abs((o[2] - o[1]) - (m[2] - m[1])) > Max(3, (m[2] - m[1]) // 4)
                continue
            ; 오른쪽 끝: 글자가 없는 막대 맨 위 두 줄에서 '막대 안'이 끝나는 곳. 바로 옆 밝은 세로 줄이 '1'로 읽혀서 정확히 잘라야 함.
            ;   Rec_ReadText는 x1+6까지 자르므로 끝-5를 돌려줌
            edge := xs[1]
            for yy in [m[1] + 1, m[1] + 2] {
                row := p + yy * st, x := xs[1]
                while x + 1 < W && (Rec_PxIn(NumGet(row, (x + 1) * 4, "UInt")) || (x + 2 < W && Rec_PxIn(NumGet(row, (x + 2) * 4, "UInt"))))
                    x++
                edge := Max(edge, x)
            }
            xr := Min(xs[2] - 4, edge - 5)
            return isBlue ? [o[1], o[2], m[1], m[2], xs[1], xr] : [m[1], m[2], o[1], o[2], xs[1], xr]
        }
    }
    return ""
}
; 막대 왼쪽 끝 세 칸(x0+3·6·9) 중 둘 이상이 '막대 안'(빨강·파랑·주황·검정)인가
Rec_BarIn(img, x0, y) {
    row := img.ptr + y * img.stride, k := 0
    for dx in [3, 6, 9] {
        x := x0 + dx
        if x >= img.w
            continue
        if Rec_PxIn(NumGet(row, x * 4, "UInt"))
            k++
    }
    return k >= 2
}
Rec_PxIn(v) {                                           ; 막대 안 색: 빨강·파랑·주황·검정
    r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
    return Rec_IsRed(v) || Rec_IsBlue(v) || Max(r, g, b) < 45 || (r >= 150 && g < 130 && b < 60) || (b >= 50 && b > r + 25 && b >= g)
}
Rec_BarRows(img, x0, y, H) {                            ; y가 든 막대의 [위, 아래(끝 다음)] (막대 밖이면 "")
    if !Rec_BarIn(img, x0, y)
        return ""
    t := y, e := y
    while t > 0 && Rec_BarIn(img, x0, t - 1)
        t--
    while e + 1 < H && Rec_BarIn(img, x0, e + 1)
        e++
    return [t, e + 1]
}
; 막대 한 줄에서 색 띠(xs..xe)를 양옆으로 넓혀 막대 전체 가로 범위 [x0, x1]
;   막대 안 = 파랑 · 빨강 · 검정(빈 칸) · 크림색 글자와 그 가장자리(초록이 빨강의 0.8배 이상). 창 테두리 갈색이 3칸 이어지면 끝.
Rec_BarSpan(img, y, xs, xe) {
    row := img.ptr + y * img.stride, out := [xs, xe]
    for dir in [-1, 1] {
        x := dir < 0 ? xs : xe, bad := 0, edge := x
        loop {
            x += dir
            if x < 0 || x >= img.w
                break
            v := NumGet(row, x * 4, "UInt")
            r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
            if Rec_IsBlue(v) || Rec_IsRed(v) || Max(r, g, b) < 45 || (r >= 40 && g >= r * 0.8)
                bad := 0, edge := x
            else if ++bad >= 3
                break
        }
        out[dir < 0 ? 1 : 2] := edge
    }
    return out
}
Rec_Bands(flags) {                                      ; 연속으로 참인 줄 묶음 → [[y0, y1(끝 다음)], …] (2줄 이상)
    out := [], s := -1
    loop flags.Length + 1 {
        i := A_Index - 1
        if i < flags.Length && flags[i + 1] {
            if s < 0
                s := i
        } else if s >= 0 {
            if i - s >= 2
                out.Push([s, i])
            s := -1
        }
    }
    return out
}
Rec_BarX(img, y0, y1, red := false) {                   ; 파란(red면 빨간) 막대의 가로 범위 (막대 줄들 중 한 줄이라도 그 색 → 가장 긴 띠, 7칸 이하 틈은 이어 봄)
    col := Buffer(img.w, 0)                             ;   (글자가 막대를 가리는 칸도 위·아래 줄에선 파랗게 보임 / 왼쪽 마력 그림은 틈이 커서 따로)
    y := y0
    while y < y1 {
        row := img.ptr + y * img.stride
        loop img.w {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
            if red ? (r >= 190 && g <= 110 && b <= 70) : (b >= 140 && b > r + 40 && g > r)
                NumPut "UChar", 1, col, A_Index - 1
        }
        y++
    }
    best := [-1, -1], s := -1, e := -1
    loop img.w + 8 {
        x := A_Index - 1
        blue := x < img.w && NumGet(col, x, "UChar")
        if blue {
            if s < 0 || x - e > 7
                s := x
            e := x
        }
        if s >= 0 && e - s > best[2] - best[1]
            best := [s, e]
    }
    return best[2] - best[1] >= 20 ? best : ""
}
; 크림색 점 그림 (xa..xb, ya..yb) → {M, w, h, n}
Rec_TxtMask(img, xa, ya, xb, yb) {
    ya := Max(0, ya), yb := Min(img.h, yb), xa := Max(0, xa), xb := Min(img.w, xb)
    w := Max(0, xb - xa), h := Max(0, yb - ya), M := Buffer(Max(1, w * h), 0), n := 0
    loop h {
        j := A_Index - 1, row := img.ptr + (ya + j) * img.stride + xa * 4
        loop w {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
            if r >= 180 && g >= 120 && b >= 60 && g <= r + 8 && b < g - 15 {    ; 크림색 + 흐린 가장자리 (굴림체 1칸 획이 빨간 막대 위에서 끊기지 않게)
                NumPut "UChar", 1, M, j * w + A_Index - 1
                n++
            }
        }
    }
    return {M: M, w: w, h: h, n: n}
}
; 글자 줄을 세로 빈칸으로 나눈 조각들 → [[x0, x1, y0, y1, 점 수], …] 와 글자 높이(th)
Rec_TxtRuns(k) {
    M := k.M, w := k.w, h := k.h
    ; 글자 줄 높이: 점이 2개 이상인 가로줄 중 가장 긴 연속 묶음
    rows := []
    loop h {
        j := A_Index - 1, c := 0
        loop w
            c += NumGet(M, j * w + A_Index - 1, "UChar")
        rows.Push(c >= 2)
    }
    ty0 := 0, ty1 := -1
    for bd in Rec_Bands(rows)
        if bd[2] - bd[1] > ty1 - ty0 + 1
            ty0 := bd[1], ty1 := bd[2] - 1
    runs := []
    if ty1 < ty0
        return [runs, 0]
    x := 0
    while x < w {
        has := false
        y := ty0
        while y <= ty1 {
            if NumGet(M, y * w + x, "UChar") {
                has := true
                break
            }
            y++
        }
        if !has {
            x++
            continue
        }
        s := x
        loop {
            x++
            if x >= w
                break
            has := false, y := ty0
            while y <= ty1 {
                if NumGet(M, y * w + x, "UChar") {
                    has := true
                    break
                }
                y++
            }
            if !has
                break
        }
        y0 := 9999, y1 := -1, n := 0, xx := s
        while xx < x {
            y := ty0
            while y <= ty1 {
                if NumGet(M, y * w + xx, "UChar")
                    y0 := Min(y0, y), y1 := Max(y1, y), n++
                y++
            }
            xx++
        }
        runs.Push([s, x - 1, y0, y1, n])
    }
    return [runs, ty1 - ty0 + 1]
}
; 조각들을 1~3개씩 묶어 글자로 맞춰 봄 (한글 억·만은 조각이 여러 개) → 가장 잘 맞는 읽기
Rec_TxtMatch(k, runs, th, T) {
    n := runs.Length
    if !n || th < 5
        return ""
    best := [0], from := [0], what := [""]
    loop n {
        best.Push(99999), from.Push(0), what.Push("")
    }
    loop n {
        i := A_Index                                    ; 조각 1..i 까지
        j := i
        while j >= 1 && j >= i - 2 {
            gx0 := runs[j][1], gx1 := runs[i][2]
            if gx1 - gx0 + 1 > th * 1.5
                break
            gy0 := 9999, gy1 := -1
            loop i - j + 1
                r := runs[j + A_Index - 1], gy0 := Min(gy0, r[3]), gy1 := Max(gy1, r[4])
            if best[j] < 99999 {
                if gy1 - gy0 + 1 >= th * 0.6 {
                    ; 넓고(폭/높이 > 0.76) 줄 높이만큼 큰 글자는 억·만, 아니면 숫자
                    ; (돋움체 숫자 폭/높이 ≤ 0.69 / 메이플 숫자는 0.87까지 넓지만 높이가 줄의 0.85 정도 / 억·만은 줄 높이 그대로)
                    gw := gx1 - gx0 + 1, gh := gy1 - gy0 + 1
                    hang := gw / gh > 0.76 && gh >= th * 0.92
                    if hang || gw <= th * 0.8 {                 ; 숫자 하나는 줄 높이의 0.8배보다 넓지 않음 (붙은 숫자 둘을 한 글자로 읽지 않게)
                        m := SRec_Match(k.M, k.w, [gx0, gy0, gx1, gy1], hang ? T[2] : T[1])
                        c := best[j] + m[2] + 2
                        if c < best[i + 1]
                            best[i + 1] := c, from[i + 1] := j, what[i + 1] := m[1]
                    }
                    if i = j && !hang && gw > th * 0.75 {      ; 붙은 숫자 둘 → 반으로 나눠 봄
                        hx := gx0 + gw // 2
                        m1 := SRec_Match(k.M, k.w, Rec_TxtBox(k, gx0, hx - 1, gy0, gy1), T[1])
                        m2 := SRec_Match(k.M, k.w, Rec_TxtBox(k, hx, gx1, gy0, gy1), T[1])
                        c := best[j] + m1[2] + m2[2] + 5
                        if c < best[i + 1]
                            best[i + 1] := c, from[i + 1] := j, what[i + 1] := m1[1] m2[1]
                    }
                }
                if i = j && runs[i][4] - runs[i][3] + 1 < th * 0.5 {      ; 작은 조각은 티끌로 보고 건너뛸 수 있음
                    c := best[j] + 6
                    if c < best[i + 1]
                        best[i + 1] := c, from[i + 1] := j, what[i + 1] := ""
                }
            }
            j--
        }
    }
    if best[n + 1] >= 99999
        return ""
    out := "", i := n + 1
    while i > 1 {
        out := what[i] out, i := from[i]
    }
    return out
}
Rec_TxtBox(k, x0, x1, y0, y1) {                        ; x0..x1 안에서 점이 있는 세로 범위로 좁힌 상자
    a := 9999, b := -1, y := y0
    while y <= y1 {
        x := x0
        while x <= x1 {
            if NumGet(k.M, y * k.w + x, "UChar") {
                a := Min(a, y), b := Max(b, y)
                break
            }
            x++
        }
        y++
    }
    return b < 0 ? [x0, y0, x1, y1] : [x0, a, x1, b]
}
; 크림색 글자 한 줄 읽기: 글씨체별 모양(템플릿)으로 먼저, 안 되면 Windows 글자 인식
Rec_TextLine(img, xa, ya, xb, yb) {
    global RecTxtT, SRecT
    if !IsSet(RecTxtT) || !IsObject(RecTxtT) {
        RecTxtT := [[], []]                             ; [숫자, 억·만]
        for t in Tpl_Load(RecTxt_TplStr())
            RecTxtT[RegExMatch(t[1], "[0-9]") ? 1 : 2].Push(t)
        for t in SRecT                                  ; 상태창 숫자 모양도 같이 (아직 못 모은 숫자용)
            RecTxtT[1].Push(t)
    }
    k := Rec_TxtMask(img, xa, ya, xb, yb)
    if k.n >= 10 && RecTxtT[2].Length {
        rr := Rec_TxtRuns(k)
        t := Rec_TxtMatch(k, rr[1], rr[2], RecTxtT)
        if t != "" && !InStr(t, "?") && RegExMatch(t, "^[0-9]+억[0-9]+만$|^[0-9]+억$|^[0-9]+만[0-9]*$")
            return t
    }
    return Rec_TextOcr(img, xa, ya, xb, yb)
}
Rec_TextOcr(img, xa, ya, xb, yb) {
    ya := Max(0, ya), yb := Min(img.h, yb)
    w := xb - xa, h := yb - ya
    if w < 8 || h < 6
        return ""
    m := Img_New(w + 8, h + 8), cnt := 0
    DllCall("RtlFillMemory", "ptr", m.ptr, "uptr", m.w * m.h * 4, "uchar", 255)
    loop h {
        j := A_Index - 1, row := img.ptr + (ya + j) * img.stride + xa * 4
        loop w {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            r := (v >> 16) & 255, g := (v >> 8) & 255, b := v & 255
            if r >= 170 && g >= 150 && b >= 85 && g <= r + 8 && b < g - 15 {   ; 크림색 (가는 글씨체의 흐린 가장자리까지)
                NumPut "UInt", 0xFF000000, m.ptr, ((j + 4) * m.w + A_Index + 3) * 4
                cnt++
            }
        }
    }
    if cnt < 10
        return ""
    big := Img_Scale(m, m.w * 3, m.h * 3, m.w * 3 + 60, m.h * 3 + 60, 30, 30, 0xFFFFFFFF)
    global RecTextSave                                  ; 시험용: 정해 두면 글자 칸 그림을 저장
    if IsSet(RecTextSave) && RecTextSave != ""
        Img_SavePng(big, RecTextSave "_" ya ".png")
    t := Ocr_Text(big)
    t := StrReplace(StrReplace(t, " "), ",")
    t := RegExReplace(t, "[Oo○]", "0")
    t := RegExReplace(t, "[lI|!]", "1")
    t := RegExReplace(t, "[역익엌]", "억")
    t := RegExReplace(t, "[민안맏]", "만")
    return RegExReplace(t, "[^0-9억만]")
}

; ================= 상태창 총체력·총마력 (짙은 갈색 글자) =================
SRec_Read(img, X, Y, W, H) {
    global SRecT
    Ocr_Init()
    H := Min(H, img.h - Y), W := Min(W, img.w - X)        ; 그림 밖은 읽지 않음
    if H <= 0 || W <= 0
        return ""
    M := Buffer(W * H, 0), on := [], p := img.ptr, st := img.stride
    loop H {
        row := p + (Y + A_Index - 1) * st + X * 4, base := (A_Index - 1) * W
        loop W {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            if ((v >> 16) & 255) * 30 + ((v >> 8) & 255) * 59 + (v & 255) * 11 < 10000 {
                NumPut "UChar", 1, M, base + A_Index - 1
                on.Push(base + A_Index - 1)
            }
        }
    }
    seen := Buffer(W * H, 0), boxes := [], comps := []
    hmin := Integer(H * 0.5), hmax := Integer(H * 0.9) + 1
    for i0 in on {
        if NumGet(seen, i0, "UChar")
            continue
        NumPut "UChar", 1, seen, i0
        stk := [i0]
        x0 := x1 := Mod(i0, W), y0 := y1 := i0 // W
        while stk.Length {
            v := stk.Pop(), a := Mod(v, W), c := v // W
            if a < x0
                x0 := a
            if a > x1
                x1 := a
            if c < y0
                y0 := c
            if c > y1
                y1 := c
            loop 3 {
                dx := A_Index - 2, pp := a + dx
                if pp < 0 || pp >= W
                    continue
                loop 3 {
                    q := c + A_Index - 2
                    if q < 0 || q >= H
                        continue
                    k := q * W + pp
                    if NumGet(M, k, "UChar") && !NumGet(seen, k, "UChar")
                        NumPut("UChar", 1, seen, k), stk.Push(k)
                }
            }
        }
        comps.Push([x0, y0, x1, y1])
    }
    ; 위아래로 떨어진 조각(조선궁서 5의 윗줄처럼 붓글씨는 획이 끊김)은 가로로 많이 겹치면 한 글자로 합침 (2026-12-08)
    loop {
        merged := false
        for i, a in comps {
            for j, b in comps {
                if j <= i
                    continue
                ; 종이 무늬 점(작은 조각)은 안 합침 / 합쳐도 폭이 거의 그대로(위아래로 놓인 조각)일 때만 / 높이는 글자 한 줄 안
                if a[3] - a[1] < 2 || a[4] - a[2] < 2 || b[3] - b[1] < 2 || b[4] - b[2] < 2
                    || a[2] = 0 || b[2] = 0 || a[4] = H - 1 || b[4] = H - 1   ; 칸 위·아래 끝에 닿은 건 테두리
                    continue
                ov := Min(a[3], b[3]) - Max(a[1], b[1]) + 1, wa := a[3] - a[1] + 1, wb := b[3] - b[1] + 1
                if ov < Min(wa, wb) * 0.6 || Max(a[3], b[3]) - Min(a[1], b[1]) + 1 > Max(wa, wb) * 1.25
                    || Max(a[4], b[4]) - Min(a[2], b[2]) + 1 > hmax
                    || Max(a[2], b[2]) - Min(a[4], b[4]) - 1 > 3       ; 위아래 사이가 3칸 넘게 떨어지면 다른 것(테두리 점선 등)
                    || Min(wa, wb) < Max(wa, wb) * 0.5                  ; 폭이 비슷한 조각끼리만 (5의 윗줄 ≈ 글자 폭)
                    || Max(a[4] - a[2], b[4] - b[2]) + 1 < hmin * 0.6   ; 둘 중 하나는 글자 몸통만큼 커야
                    continue
                comps[i] := [Min(a[1], b[1]), Min(a[2], b[2]), Max(a[3], b[3]), Max(a[4], b[4])]
                comps.RemoveAt(j), merged := true
                break 2
            }
        }
        if !merged
            break
    }
    for c in comps {
        x0 := c[1], y0 := c[2], x1 := c[3], y1 := c[4]
        bw_ := x1 - x0 + 1, bh_ := y1 - y0 + 1            ; (W·H와 이름이 겹치지 않게)
        if bh_ < hmin || bh_ > hmax || bw_ < 3
            continue
        ; 붙은 숫자는 폭으로 나눔. 글씨체마다 숫자 폭이 달라서(메이플은 넓음) n개와 n-1개로 나눠 보고 더 잘 맞는 쪽 (2026-12-08)
        n := Max(1, RoundEven(bw_ / (bh_ * 0.52)))
        pick := "", pd := 999
        loop Min(n, 2) {
            nn := n - A_Index + 1, res := [], sum := 0    ; ⚠ m이라고 쓰면 M(점 그림)과 같은 변수가 됨
            loop nn {
                k := A_Index - 1
                r := SRec_Match(M, W, [x0 + bw_ * k // nn, y0, x0 + bw_ * (k + 1) // nn - 1, y1])
                res.Push([x0 + bw_ * k // nn, r[1]]), sum += r[2]
            }
            if sum / nn < pd - 0.5                       ; 비슷하면 먼저 본(많이 나눈) 쪽
                pd := sum / nn, pick := res
        }
        for r in pick
            boxes.Push(r)
    }
    SortBy(boxes, (p, q) => p[1] - q[1])
    out := ""
    for b in boxes
        out .= b[2]
    return out
}
; 글자 칸 하나를 10×15로 줄여 템플릿과 비교 → [글자(못 맞추면 ?), 거리]
SRec_Match(M, W, b, T := 0) {
    global SRecT
    if !IsObject(T)
        T := SRecT
    gw := b[3] - b[1] + 1, gh := b[4] - b[2] + 1
    rows := []
    loop 15 {
        gy := A_Index - 1, r := 0, rowBase := (b[2] + gy * gh // 15) * W + b[1]
        loop 10
            if NumGet(M, rowBase + (A_Index - 1) * gw // 10, "UChar")
                r |= 1 << (A_Index - 1)
        rows.Push(r)
    }
    g := Pack_Rows("", rows)
    best := "?", bd := 999, bx := 999, b1 := 999
    wide := gw / gh > 0.6                    ; 넓은 글자는 1이 아님 (10×15로 늘리면 폭을 잊어서, 종이 무늬 점이 붙은 7을 1로 읽었음)
    for t in T {
        if wide && t[1] = "1" {              ; 글씨체별 1의 폭/높이 0.22~0.56, 7은 0.63 이상
            b1 := Min(b1, Pop64(t[2] & ~g[5]) + Pop64(t[3] & ~g[6]) + Pop64(t[4] & ~g[7])
                        + Pop64(g[2] & ~t[5]) + Pop64(g[3] & ~t[6]) + Pop64(g[4] & ~t[7]))
            continue
        }
        ; Near(T,g) + Near(g,T): 한쪽 점 근처(3×3)에 다른 쪽 점이 없는 개수
        d := Pop64(t[2] & ~g[5]) + Pop64(t[3] & ~g[6]) + Pop64(t[4] & ~g[7])
           + Pop64(g[2] & ~t[5]) + Pop64(g[3] & ~t[6]) + Pop64(g[4] & ~t[7])
        ; 둘 다 거의 꼭 맞으면(5와 6처럼 비슷한 숫자) 점을 그대로 비교한 거리로 가림
        ; (덜 맞을 때 쓰면 8을 0으로 읽는 일이 생겨서 거리 1 이하일 때만)
        x := Pop64(t[2] ^ g[2]) + Pop64(t[3] ^ g[3]) + Pop64(t[4] ^ g[4])
        if d < bd || (d = bd && d <= 1 && x < bx)
            bd := d, bx := x, best := t[1]
    }
    ; 넓어도 다른 숫자가 하나도 안 맞고 1만 꼭 맞으면 1 (종이 무늬 점이 1 옆에 붙어 폭이 0.62가 된 적 있음, 2026-12-09)
    if bd > 12 && b1 <= 4
        return ["1", b1]
    return [bd > 12 ? "?" : best, bd]
}
; 게임 화면(클라이언트) 위치·크기로 상태창 칸을 찾아 읽음 → "STAT|체력|마력"
Stat_Read(cx, cy, cw, ch, saveTo := "") {
    ; 게임 화면 1920x1080 기준: 총체력 칸 x1600 y350, 총마력 칸 y392, 칸 크기 255x26 → 비율
    bx := RoundEven(cx + cw * 0.8333), by := RoundEven(cy + ch * 0.3241), bw := RoundEven(cw * 0.1328), bh := RoundEven(ch * 0.0241)
    gap := RoundEven(ch * 0.0389)
    b := Img_Capture(bx, by, bw, gap + bh + RoundEven(ch * 0.008))   ; 아래로 조금 더 찍음 (총마력 숫자가 칸 아래로 잘린 적 있음, 2026-12-09)
    if saveTo != ""
        Img_SavePng(b, saveTo)
    return Stat_FromImg(b, ch, bw, bh, gap)
}
Stat_FromImg(b, ch, bw, bh, gap) {
    k := ch / 1080.0                                 ; 숫자 본은 1080 기준 → 다른 해상도면 그 크기로 맞춤
    if Abs(k - 1) > 0.02 {
        w0 := RoundEven(bw / k), h0 := RoundEven(b.h / k)
        b := Img_Scale(b, w0, h0)
        gap := RoundEven(gap / k), bh := Min(RoundEven(bh / k), h0 - gap), bw := w0
    }
    return "STAT|" Stat_Line(b, 0, bw, bh) "|" Stat_Line(b, gap, bw, bh)
}
; 한 줄 읽기: 못 읽은 글자(?)가 있거나 비면 칸을 조금씩 내려서 다시 (숫자 아래가 칸 끝에 닿으면 테두리로 보고 버림)
Stat_Line(b, y, bw, bh) {
    r := SRec_Read(b, 0, y, bw, bh)
    if r != "" && !InStr(r, "?")
        return r
    for d in [Round(bh * 0.12), Round(bh * 0.24)] {
        if y + d + bh > b.h
            break
        r2 := SRec_Read(b, 0, y + d, bw, bh)
        if r2 != "" && !InStr(r2, "?")
            return r2
    }
    return r
}

; ================= 맵 이름 (위쪽 배너의 흰 글자 → Windows 글자 인식) =================
Map_Read(sx, sy, sw, sh, saveTo := "") {
    b := Img_Capture(sx, sy, sw, sh)
    if saveTo != ""
        Img_SavePng(b, saveTo)
    return Map_FromImg(b)
}
Map_FromImg(b) {
    sw := b.w, sh := b.h, p := b.ptr
    M := Buffer(sw * sh, 0), rows := []
    loop sh {
        j := A_Index - 1, row := p + j * b.stride, cnt := 0
        loop sw {
            v := NumGet(row, (A_Index - 1) * 4, "UInt")
            cr := (v >> 16) & 255, cg := (v >> 8) & 255, cb := v & 255     ; (b = 그림이라 B를 안 씀)
            mn := Min(cr, cg, cb), mx := Max(cr, cg, cb)
            if mn > 120 && mx - mn < 80 {
                NumPut "UChar", 1, M, j * sw + A_Index - 1
                cnt++
            }
        }
        rows.Push(cnt)
    }
    ; 맨 위에 있는 높이 8줄 이상 묶음 = 글자 줄
    y0 := 0, y1 := 0, s0 := -1
    loop sh + 1 {
        j := A_Index - 1
        if j < sh && rows[j + 1] >= 3 {
            if s0 < 0
                s0 := j
        } else if s0 >= 0 {
            if j - s0 >= 8 {
                y0 := s0, y1 := j
                break
            }
            s0 := -1
        }
    }
    x0 := sw, x1 := -1
    j := y0
    while j < y1 {
        loop sw
            if NumGet(M, j * sw + A_Index - 1, "UChar") {
                i := A_Index - 1
                if i < x0
                    x0 := i
                if i > x1
                    x1 := i
            }
        j++
    }
    if x1 < x0 || y1 - y0 < 6
        return "MAP|"
    cw := x1 - x0 + 1, ch := y1 - y0
    bw := Img_New(cw + 4, ch + 4)
    DllCall("RtlFillMemory", "ptr", bw.ptr, "uptr", bw.w * bw.h * 4, "uchar", 255)
    loop ch {
        j := A_Index - 1
        loop cw
            if NumGet(M, (y0 + j) * sw + x0 + A_Index - 1, "UChar")
                NumPut "UInt", 0xFF000000, bw.ptr, ((j + 2) * bw.w + A_Index + 1) * 4
    }
    global MapBW := bw
    big := Img_Scale(bw, bw.w * 3, bw.h * 3, bw.w * 3 + 80, bw.h * 3 + 80, 40, 40, 0xFFFFFFFF)
    return "MAP|" Ocr_Text(big)
}

; ---------- Windows 글자 인식 (Windows.Media.Ocr, WinRT를 직접 부름) ----------
Ocr_Engine() {
    static eng := 0, tried := false
    if tried
        return eng
    tried := true
    try {
        fac := WinRT_Factory("Windows.Media.Ocr.OcrEngine", "{5bffa85a-3384-3540-9940-699120d428a8}")
        ComCall(10, fac, "ptr*", &e := 0)            ; TryCreateFromUserProfileLanguages
        ObjRelease(fac)
        eng := e
    }
    return eng
}
WinRT_Factory(cls, iid) {
    DllCall("combase\WindowsCreateString", "wstr", cls, "uint", StrLen(cls), "ptr*", &hs := 0)
    g := Buffer(16), DllCall("ole32\CLSIDFromString", "wstr", iid, "ptr", g)
    hr := DllCall("combase\RoGetActivationFactory", "ptr", hs, "ptr", g, "ptr*", &fac := 0, "int")
    DllCall("combase\WindowsDeleteString", "ptr", hs)
    if hr < 0 || !fac
        throw Error("WinRT " cls " " Format("{:08X}", hr & 0xFFFFFFFF))
    return fac
}
Ocr_Text(img) {
    eng := Ocr_Engine()
    if !eng
        throw Error("Windows 글자 인식을 불러오지 못했어요")
    static fac := 0
    if !fac
        fac := WinRT_Factory("Windows.Graphics.Imaging.SoftwareBitmap", "{c99feb69-2d62-4d47-a6b3-4fdb6a07fdf8}")
    sb := 0, bb := 0, ref := 0, op := 0, res := 0, txt := ""
    try {
        ComCall(6, fac, "int", 87, "int", img.w, "int", img.h, "ptr*", &sb)     ; Create(Bgra8, w, h)
        ComCall(15, sb, "int", 2, "ptr*", &bb)                                   ; LockBuffer(Write)
        desc := Buffer(16, 0)
        ComCall(7, bb, "int", 0, "ptr", desc)                                     ; GetPlaneDescription
        start := NumGet(desc, 0, "int"), stride := NumGet(desc, 12, "int")
        mb := ComObjQuery(bb, "{fbc4dd2a-245b-11e4-af98-689423260cf8}")           ; IMemoryBuffer
        ComCall(6, mb, "ptr*", &ref)                                              ; CreateReference
        acc := ComObjQuery(ref, "{5b0d3235-4dba-4d44-865e-8f1d0e4fd04d}")         ; IMemoryBufferByteAccess
        ComCall(3, acc, "ptr*", &data := 0, "uint*", &cap := 0)
        loop img.h
            DllCall("RtlMoveMemory", "ptr", data + start + (A_Index - 1) * stride, "ptr", img.ptr + (A_Index - 1) * img.stride, "uptr", img.w * 4)
        acc := "", mb := ""
        for o in [ref, bb] {                                                     ; 잠금 풀기 (IClosable.Close)
            cl := ComObjQuery(o, "{30d5a829-7fa4-4026-83bb-d75bae4ea99e}")
            ComCall(6, cl)
            cl := ""
        }
        ObjRelease(ref), ref := 0
        ObjRelease(bb), bb := 0
        ComCall(6, eng, "ptr", sb, "ptr*", &op)                                  ; RecognizeAsync
        info := ComObjQuery(op, "{00000036-0000-0000-c000-000000000046}")         ; IAsyncInfo
        t0 := A_TickCount
        loop {
            ComCall(7, info, "int*", &status := 0)
            if status != 0 || A_TickCount - t0 > 5000
                break
            Sleep 10
        }
        info := ""
        if status = 1 {
            ComCall(8, op, "ptr*", &res)                                         ; GetResults
            ComCall(8, res, "ptr*", &hs := 0)                                    ; get_Text
            pp := DllCall("combase\WindowsGetStringRawBuffer", "ptr", hs, "uint*", &len := 0, "ptr")
            txt := StrGet(pp, len, "UTF-16")
            DllCall("combase\WindowsDeleteString", "ptr", hs)
        }
    } finally {
        for o in [res, op, ref, bb, sb]
            if o
                ObjRelease(o)
    }
    return txt
}

; ---------- 글자 본 (예전 C# 코드와 같은 값) ----------
Rec_TplStr() => ""   ; 글자 본 데이터는 공개하지 않아요
SRec_TplStr() => ""   ; 글자 본 데이터는 공개하지 않아요
; 크림색 글자(상태 숫자: 글자) 모양 — 글씨체별로 scratch txtharvest.ahk로 모음 (2026-12-09)
RecTxt_TplStr() => ""   ; 글자 본 데이터는 공개하지 않아요