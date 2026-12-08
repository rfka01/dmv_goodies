;=======================================================================
;  DMVMAND - Mandelbrot-Explorer fuer die NCR Decision Mate V mit K386
;
;  Rechnet die Mandelbrotmenge auf dem 386SX der K386 (Eigenbau, siehe
;  rfka01/dmv_hardware, K386/) und zeichnet sie ueber den uPD7220 in
;  640 x 384 Punkten. Zuerst eine Vorschau in 4x4-Bloecken, dann jeder
;  Punkt. Mit einem Kasten waehlt man einen Ausschnitt und zoomt hinein.
;
;  Gerechnet wird in 32-Bit-Festkomma 4.28 (imul/shrd des 386) und, wo
;  das nicht mehr reicht, mit dem 387 in doppelter Genauigkeit. Der
;  Ausschnitt selbst steht in 64-Bit-Festkomma 4.60 (linker Rand, oberer
;  Rand, Schritt je Punkt); die 4.28-Werte sind dessen obere 32 Bit.
;
;  Laeuft nur auf einem 386 (Pruefung ueber die Flaggen Bit 12-15, wie
;  ueblich); auf V20/8088 meldet es das und endet.
;
;  Tasten:  Pfeile          Kasten zeigen und verschieben (mit Ctrl 4x)
;           + / -           Kasten kleiner / groesser
;           Eingabe         in den Kasten hineinzoomen
;           Z               zurueck (frueherer Ausschnitt)
;           I               Iterationen 64 128 256 512 1024 2048
;           F               387 ein/aus (wenn vorhanden)
;           R               Startausschnitt
;           W               neu rechnen
;           H               Hilfe in der Statuszeile
;           Esc             Ende
;  Pfeile auch als ^H ^J ^K ^L und 4 2 8 6.
;
;  Bauen: MASM 5.10 (BUILD.BAT) oder JWasm -bin -Zm (tools/mkgoodies.py).
;  GDCLIB.INC, GDCTAB.INC, FONT.INC, MONOPAT.INC, SINTAB.INC wie in
;  DMVDEMO.
;
;  Lizenz: MIT (Code: Claude, Idee und Prompts: rfka01)
;=======================================================================

P_STAT   EQU     0A0h            ; GDC Status (lesen)
P_PARM   EQU     0A0h            ; GDC Parameter (schreiben)
P_CMD    EQU     0A1h            ; GDC Kommando (schreiben)
P_ZOOM   EQU     0A2h            ; ZOOM-Parameter
P_FIFO   EQU     0A1h            ; GDC FIFO (lesen)

SCHWARZ EQU     0
ROT     EQU     1
GRUEN   EQU     2
GELB    EQU     3
BLAU    EQU     4
MAGENTA EQU     5
CYAN    EQU     6
WEISS   EQU     7
BUNT    EQU     0FFh

IMGY    EQU     16              ; erste Bildzeile auf dem Schirm
IMGH    EQU     384             ; Bildzeilen
NHIST   EQU     16              ; gemerkte Ausschnitte
NBW     EQU     15              ; Kastengroessen
DMININT EQU     40h             ; Schritt >= 2^-22 (obere 32 Bit von 4.60)
DMIN87  EQU     10000h          ; Schritt >= 2^-44 (untere 32 Bit, obere 0)
DMAXHI  EQU     0028F5C2h       ; doppelter Startschritt

CSEG    SEGMENT PARA PUBLIC USE16 'CODE'
        ASSUME  CS:CSEG,DS:CSEG,ES:CSEG,SS:CSEG
        .386
        .387
        ORG     100h

START:  jmp     main

        INCLUDE GDCTAB.INC

; Startausschnitt: Mitte -0,6 + 0i, 3,2 breit (Schritt 0,005)
VSTART  dd      0CCCCCCC0h, 0DCCCCCCCh  ; linker Rand -2,2
        dd      0C28F5C40h, 0F5C28F5h   ; oberer Rand +0,96
        dd      047AE147Bh, 00147AE1h   ; Schritt 0,005

K2M60   dd      0, 3C300000h            ; 2^-60 (double)
K4      dd      0, 40100000h            ; 4,0 (double)

BWTAB   dw      640,512,400,320,256,200,160,128,100,80,64,48,32,24,16
ITTAB   dw      64,128,256,512,1024,2048
RING    db      BLAU,MAGENTA,ROT,GELB,GRUEN,CYAN,WEISS

T_NODMV db      'DMVMAND: keine NCR Decision Mate V.',13,10,'$'
T_NO386 db      'DMVMAND braucht einen 386 (K386).',13,10,'$'
T_X     db      'X ',0
T_Y     db      '  Y ',0
T_B     db      '  Breite ',0
T_IT    db      '  It ',0
T_386   db      '  386',0
T_387   db      '  387',0
T_CALC  db      'Rechne ... (Taste unterbricht)',0
T_ABRT  db      'Unterbrochen.  W: neu rechnen   H: Hilfe',0
T_DONE  db      'Fertig: ',0
T_SEK   db      ' s, ',0
T_KITS  db      ' kIt/s.   H: Hilfe',0
T_HELP  db      'Pfeile:Kasten +-:Gr|~e Eingabe:hinein Z:zur}ck I:Iter. F:387 R:Start Esc:Ende',0
T_LIMI  db      'Feiner geht es mit 32 Bit nicht (kein 387).',0
T_LIM7  db      'Feiner geht es nicht (Grenze des 387).',0
T_OUT   db      'Weiter hinaus geht es nicht.',0
T_NO87  db      'Kein 387 gefunden.',0
T_F32   db      'Dieser Ausschnitt ist f}r 32 Bit zu fein.',0

        INCLUDE MVAR.INC
        INCLUDE GDCLIB.INC

;=======================================================================
;  Start (bis zur 386-Pruefung nur 8086-Befehle)
;=======================================================================
main    PROC    NEAR
        cld
        call    isdmv
        jnc     m_1
        mov     dx,offset T_NODMV
        jmp     short m_msg
m_1:    call    is386
        jnc     m_2
        mov     dx,offset T_NO386
m_msg:  mov     ah,9
        int     21h
        mov     ax,4C01h
        int     21h
m_2:    call    fpuchk                  ; ab hier 386
        call    gr_on
        call    detect                  ; Farbe oder mono
        mov     v_npl,3
        cmp     v_mono,0
        je      m_3
        mov     v_npl,1
m_3:    call    cls
        call    vreset
m_new:  call    render
m_key:  call    waitkey
        cmp     al,1Bh
        jne     m_k1
        jmp     m_end
m_k1:   mov     cx,8                    ; Schritt der Pfeile
        cmp     al,92h
        jb      m_k2
        cmp     al,95h
        ja      m_k2
        sub     al,10h                  ; Ctrl-Pfeil: 4x so weit
        mov     cx,32
m_k2:   cmp     al,82h
        je      m_left
        cmp     al,08h
        je      m_left
        cmp     al,'4'
        je      m_left
        cmp     al,85h
        je      m_right
        cmp     al,0Ch
        je      m_right
        cmp     al,'6'
        je      m_right
        cmp     al,84h
        je      m_up
        cmp     al,0Bh
        je      m_up
        cmp     al,'8'
        je      m_up
        cmp     al,83h
        je      m_down
        cmp     al,0Ah
        je      m_down
        cmp     al,'2'
        je      m_down
        cmp     al,'+'
        je      m_small
        cmp     al,'-'
        je      m_big
        cmp     al,0Dh
        je      m_enter
        cmp     al,' '
        je      m_space
        and     al,0DFh                 ; gross
        cmp     al,'Z'
        je      m_back
        cmp     al,'I'
        je      m_iter
        cmp     al,'F'
        je      m_fpu
        cmp     al,'R'
        je      m_reset
        cmp     al,'W'
        je      m_redo
        cmp     al,'H'
        je      m_help
        jmp     m_key

m_left: neg     cx
m_right:
        xor     dx,dx
        jmp     short m_mv
m_up:   neg     cx
m_down: mov     dx,cx
        xor     cx,cx
m_mv:   call    boxmove
        jmp     m_key
m_small:
        mov     ax,1
        call    boxsize
        jmp     m_key
m_big:  mov     ax,-1
        call    boxsize
        jmp     m_key
m_space:
        call    boxtog
        jmp     m_key
m_enter:
        cmp     v_box,0
        jne     m_en1
        call    boxtog
        jmp     m_key
m_en1:  call    zoomin
        jc      m_key
        jmp     m_new
m_back: call    zoomout
        jc      m_key
        jmp     m_new
m_iter: mov     si,offset ITTAB
        mov     cx,6
m_it1:  lodsw
        cmp     ax,v_maxit
        je      m_it2
        loop    m_it1
        mov     si,offset ITTAB         ; unbekannt: von vorn
m_it2:  cmp     si,offset ITTAB+12
        jb      m_it3
        mov     si,offset ITTAB
m_it3:  mov     ax,[si]
        mov     v_maxit,ax
        jmp     m_new
m_fpu:  cmp     v_fpu,0
        jne     m_fp1
        mov     si,offset T_NO87
        call    msgb
        jmp     m_key
m_fp1:  cmp     v_use87,0
        je      m_fp3
        cmp     dword ptr v_dq+4,DMININT ; zurueck auf 32 Bit nur, wenn es reicht
        jae     m_fp2
        mov     si,offset T_F32
        call    msgb
        jmp     m_key
m_fp2:  mov     v_use87,0
        jmp     m_new
m_fp3:  mov     v_use87,1
        jmp     m_new
m_reset:
        call    vreset
        jmp     m_new
m_redo: jmp     m_new
m_help: call    boxoff
        mov     si,offset T_HELP
        call    msgb
        jmp     m_key
m_end:  call    gr_off
        mov     ax,4C00h
        int     21h
main    ENDP

; Ist das eine DMV? Der Status des 7220 muss wechseln und darf nie FFh
; sein (wie gh_dmv in DMVGRAF/GHW.INC). CF = 1: nein. Nur 8086-Befehle.
isdmv   PROC    NEAR
        push    bx
        push    cx
        xor     bl,bl
        mov     cx,30000
isd1:   in      al,P_STAT
        cmp     al,0FFh
        je      isd8
        mov     ah,1
        test    al,20h
        jnz     isd2
        mov     ah,2
isd2:   or      bl,ah
        mov     ah,4
        test    al,40h
        jnz     isd3
        mov     ah,8
isd3:   or      bl,ah
        test    al,04h
        jz      isd4
        or      bl,10h
isd4:   cmp     bl,1Fh
        je      isd7
        loop    isd1
isd8:   stc
        jmp     short isd9
isd7:   clc
isd9:   pop     cx
        pop     bx
        ret
isdmv   ENDP

; 386? 8086/8088/V20 setzen die Flaggenbits 12-15 immer, der 286 loescht
; 12-14 im Real Mode immer, der 386 laesst sie stehen. CF = 1: kein 386.
; Nur 8086-Befehle.
is386   PROC    NEAR
        pushf
        pushf
        pop     ax
        and     ax,0FFFh
        push    ax
        popf
        pushf
        pop     ax
        and     ax,0F000h
        cmp     ax,0F000h
        je      i3_no                   ; 8086/8088/V20
        mov     ax,7000h
        push    ax
        popf
        pushf
        pop     ax
        test    ax,7000h
        jz      i3_no                   ; 286
        popf
        clc
        ret
i3_no:  popf
        stc
        ret
is386   ENDP

; 387 da? Steuerwort vorbelegen, FNINIT, FNSTCW: der 387 liefert 037Fh.
; Ohne Koprozessor bleibt 5A5Ah stehen (MAME) oder der Bus liefert FFFFh.
fpuchk  PROC    NEAR
        mov     v_fcw,5A5Ah
        fninit
        fnstcw  v_fcw
        mov     ax,v_fcw
        and     ax,103Fh
        cmp     ax,003Fh
        jne     fpc9
        mov     v_fpu,1
fpc9:   ret
fpuchk  ENDP

;=======================================================================
;  Ausschnitt
;=======================================================================

; Startausschnitt, Liste der frueheren leeren
vreset  PROC    NEAR
        push    si
        push    di
        push    cx
        push    es
        mov     ax,ds
        mov     es,ax
        mov     si,offset VSTART
        mov     di,offset v_x0q
        mov     cx,12
        rep     movsw
        mov     v_hn,0
        pop     es
        pop     cx
        pop     di
        pop     si
        ret
vreset  ENDP

; EDX:EAX = Qword bei SI * CX (vorzeichenlos, ohne Ueberlauf)
qmul16  PROC    NEAR
        push    ebx
        push    ecx
        movzx   ecx,cx
        mov     eax,[si]
        mul     ecx
        mov     ebx,edx
        push    eax
        mov     eax,[si+4]
        mul     ecx
        add     eax,ebx
        mov     edx,eax
        pop     eax
        pop     ecx
        pop     ebx
        ret
qmul16  ENDP

; Ausschnitt merken
hpush   PROC    NEAR
        push    si
        push    di
        push    cx
        push    dx
        push    es
        mov     ax,ds
        mov     es,ax
        cmp     v_hn,NHIST
        jb      hpu1
        mov     si,offset HIST+24       ; der aelteste faellt weg
        mov     di,offset HIST
        mov     cx,(NHIST-1)*12
        rep     movsw
        dec     v_hn
hpu1:   mov     ax,v_hn
        mov     dx,24
        mul     dx
        mov     di,offset HIST
        add     di,ax
        mov     si,offset v_x0q
        mov     cx,12
        rep     movsw
        inc     v_hn
        pop     es
        pop     dx
        pop     cx
        pop     di
        pop     si
        ret
hpush   ENDP

; frueheren Ausschnitt holen, CF = 1: keiner da
hpop    PROC    NEAR
        cmp     v_hn,0
        jne     hpo1
        stc
        ret
hpo1:   push    si
        push    di
        push    cx
        push    dx
        push    es
        mov     ax,ds
        mov     es,ax
        dec     v_hn
        mov     ax,v_hn
        mov     dx,24
        mul     dx
        mov     si,offset HIST
        add     si,ax
        mov     di,offset v_x0q
        mov     cx,12
        rep     movsw
        pop     es
        pop     dx
        pop     cx
        pop     di
        pop     si
        clc
        ret
hpop    ENDP

; in den Kasten hineinzoomen; CF = 1: zu fein, nichts geaendert
zoomin  PROC    NEAR
        push    ebx
        push    ecx
        push    edx
        push    si
        ; neuer Schritt = Schritt * Kastenbreite / 640
        mov     si,offset v_dq
        mov     cx,v_bw
        call    qmul16
        mov     ecx,640
        mov     ebx,eax
        mov     eax,edx
        xor     edx,edx
        div     ecx
        mov     v_nd+4,eax
        mov     eax,ebx
        div     ecx
        mov     v_nd,eax
        ; reicht die Genauigkeit?
        cmp     dword ptr v_nd+4,DMININT
        jae     zi_ok                   ; 32 Bit reichen
        cmp     v_fpu,0
        jne     zi_87
        mov     si,offset T_LIMI
        jmp     short zi_no
zi_87:  cmp     dword ptr v_nd+4,0
        jne     zi_87a
        cmp     dword ptr v_nd,DMIN87
        jae     zi_87a
        mov     si,offset T_LIM7
zi_no:  call    msgb
        stc
        jmp     short zi_9
zi_87a: mov     v_use87,1               ; ab hier rechnet der 387
zi_ok:  call    hpush
        mov     si,offset v_dq          ; linker Rand += x * Schritt
        mov     cx,v_bx
        call    qmul16
        add     v_x0q,eax
        adc     v_x0q+4,edx
        mov     cx,v_by                 ; oberer Rand -= y * Schritt
        call    qmul16
        sub     v_y0q,eax
        sbb     v_y0q+4,edx
        mov     eax,v_nd
        mov     v_dq,eax
        mov     eax,v_nd+4
        mov     v_dq+4,eax
        clc
zi_9:   pop     si
        pop     edx
        pop     ecx
        pop     ebx
        ret
zoomin  ENDP

; zurueck: frueherer Ausschnitt, sonst doppelt so gross um die Mitte.
; CF = 1: geht nicht weiter hinaus
zoomout PROC    NEAR
        push    si
        push    cx
        call    hpop
        jnc     zo_8
        cmp     dword ptr v_dq+4,DMAXHI
        jb      zo_1
        mov     si,offset T_OUT
        call    msgb
        stc
        jmp     short zo_9
zo_1:   mov     si,offset v_dq
        mov     cx,320                  ; linker Rand -= 320 * Schritt
        call    qmul16
        sub     v_x0q,eax
        sbb     v_x0q+4,edx
        mov     cx,192                  ; oberer Rand += 192 * Schritt
        call    qmul16
        add     v_y0q,eax
        adc     v_y0q+4,edx
        mov     eax,v_dq                ; Schritt * 2
        shl     eax,1
        rcl     dword ptr v_dq+4,1
        mov     v_dq,eax
zo_8:   cmp     dword ptr v_dq+4,DMININT ; wieder grob genug fuer 32 Bit?
        jae     zo_8a                   ; (dann bleibt die Wahl, wie sie war)
        mov     v_use87,1
zo_8a:  clc
zo_9:   pop     cx
        pop     si
        ret
zoomout ENDP

;=======================================================================
;  Rechnen
;=======================================================================

; Iterationen fuer c = (v_cr, v_ci) in 4.28 -> AX (v_maxit = innen)
it386   PROC    NEAR
        push    esi
        push    edi
        push    ebx
        push    ecx
        push    edx
        push    bp
        xor     esi,esi                 ; zr
        xor     edi,edi                 ; zi
        xor     bp,bp
i3_lp:  mov     eax,esi                 ; |zr| < 2 und |zi| < 2, sonst
        cdq                             ; liefe das Quadrat ueber
        xor     eax,edx
        sub     eax,edx
        cmp     eax,20000000h
        jae     i3_out
        mov     eax,edi
        cdq
        xor     eax,edx
        sub     eax,edx
        cmp     eax,20000000h
        jae     i3_out
        mov     eax,esi
        imul    eax
        shrd    eax,edx,28              ; zr^2
        mov     ebx,eax
        mov     eax,edi
        imul    eax
        shrd    eax,edx,28              ; zi^2
        mov     ecx,eax
        add     eax,ebx
        cmp     eax,40000000h           ; |z|^2 >= 4: draussen
        jae     i3_out
        mov     eax,esi
        imul    edi
        shrd    eax,edx,27              ; 2 zr zi
        add     eax,v_ci
        mov     edi,eax
        mov     eax,ebx
        sub     eax,ecx
        add     eax,v_cr
        mov     esi,eax
        inc     bp
        cmp     bp,v_maxit
        jb      i3_lp
i3_out: mov     ax,bp
        pop     bp
        pop     edx
        pop     ecx
        pop     ebx
        pop     edi
        pop     esi
        ret
it386   ENDP

; dasselbe mit dem 387 in doppelter Genauigkeit, c = (v_crq, v_ciq) 4.60
it387   PROC    NEAR
        push    bp
        fild    qword ptr v_ciq
        fmul    qword ptr K2M60         ; ci
        fild    qword ptr v_crq
        fmul    qword ptr K2M60         ; cr ci
        fldz                            ; zi cr ci
        fldz                            ; zr zi cr ci
        xor     bp,bp
i7_lp:  fld     st(0)                   ; zr zr zi cr ci
        fmul    st,st(0)                ; zr2 zr zi cr ci
        fld     st(2)                   ; zi zr2 zr zi cr ci
        fmul    st,st(0)                ; zi2 zr2 zr zi cr ci
        fld     st(1)
        fadd    st,st(1)                ; s zi2 zr2 zr zi cr ci
        fcomp   qword ptr K4            ; zi2 zr2 zr zi cr ci
        fnstsw  ax
        sahf
        jae     i7_out                  ; s >= 4
        fsubp   st(1),st                ; zr2-zi2 zr zi cr ci
        fadd    st,st(3)                ; nzr zr zi cr ci
        fxch    st(1)                   ; zr nzr zi cr ci
        fmulp   st(2),st                ; nzr zr*zi cr ci
        fxch    st(1)                   ; zr*zi nzr cr ci
        fadd    st,st(0)
        fadd    st,st(3)                ; nzi nzr cr ci
        fxch    st(1)                   ; nzr nzi cr ci
        inc     bp
        cmp     bp,v_maxit
        jb      i7_lp
        jmp     short i7_end
i7_out: fstp    st(0)
        fstp    st(0)
i7_end: fstp    st(0)
        fstp    st(0)
        fstp    st(0)
        fstp    st(0)
        mov     ax,bp
        pop     bp
        ret
it387   ENDP

; liegt c (4.28) in der Hauptkardioide oder im Kreis um -1? CF = 1: ja.
; Dort waere jede Rechnung bis v_maxit umsonst.
inset   PROC    NEAR
        push    ebx
        push    ecx
        push    edx
        mov     eax,v_ci
        cdq
        xor     eax,edx
        sub     eax,edx
        mov     ebx,eax                 ; |y|
        cmp     ebx,04000000h           ; Kreis: (x+1)^2 + y^2 < 1/16
        jae     ins_c
        mov     eax,v_cr
        add     eax,10000000h
        cdq
        xor     eax,edx
        sub     eax,edx
        cmp     eax,04000000h
        jae     ins_c
        imul    eax
        shrd    eax,edx,28
        mov     ecx,eax
        mov     eax,ebx
        imul    eax
        shrd    eax,edx,28
        add     eax,ecx
        cmp     eax,01000000h
        jb      ins_in
ins_c:  mov     eax,v_cr                ; Kardioide, nur fuer -0,8 <= x <= 0,4
        cmp     eax,-0CCCCCCDh          ; und |y| < 0,7 (sonst liefe es ueber)
        jl      ins_out
        cmp     eax,06666666h
        jg      ins_out
        cmp     ebx,0B333333h
        jae     ins_out
        sub     eax,04000000h           ; xm = x - 1/4
        mov     ecx,eax
        imul    eax
        shrd    eax,edx,28              ; xm^2
        push    eax
        mov     eax,ebx
        imul    eax
        shrd    eax,edx,28              ; y^2
        mov     ebx,eax
        pop     eax
        add     eax,ebx                 ; q
        mov     edx,eax
        add     edx,ecx                 ; q + xm
        imul    edx
        shrd    eax,edx,28              ; q (q + xm)
        sar     ebx,2                   ; y^2 / 4
        cmp     eax,ebx
        jle     ins_in
ins_out:
        clc
        jmp     short ins_9
ins_in: stc
ins_9:  pop     edx
        pop     ecx
        pop     ebx
        ret
inset   ENDP

; Iterationszahl AX -> Farbe AL
ncolor  PROC    NEAR
        cmp     ax,v_maxit
        jb      ncl1
        xor     al,al                   ; innen schwarz
        ret
ncl1:   cmp     v_mono,0
        jne     ncl2
        push    bx
        push    dx
        xor     dx,dx
        mov     bx,7
        div     bx
        mov     bx,dx
        mov     al,RING[bx]
        pop     dx
        pop     bx
        ret
ncl2:   and     al,1                    ; mono: Streifen
        jz      ncl3
        mov     al,WEISS
ncl3:   ret
ncolor  ENDP

; Bildzeile v_row in Bloecken zu v_blk Punkten nach ROWC rechnen
calcrow PROC    NEAR
        push    si
        push    di
        push    cx
        mov     si,offset v_dq          ; Imaginaerteil: oberer Rand - Zeile * Schritt
        mov     cx,v_row
        call    qmul16
        mov     ebx,v_y0q
        mov     ecx,v_y0q+4
        sub     ebx,eax
        sbb     ecx,edx
        mov     v_ciq,ebx
        mov     v_ciq+4,ecx
        mov     v_ci,ecx
        mov     cx,v_blk                ; Schritt je Probe
        call    qmul16
        mov     v_sq,eax
        mov     v_sq+4,edx
        mov     eax,v_x0q               ; Realteil ab linkem Rand
        mov     v_crq,eax
        mov     eax,v_x0q+4
        mov     v_crq+4,eax
        xor     di,di
crw1:   mov     eax,v_crq+4
        mov     v_cr,eax
        cmp     v_use87,0
        jne     crw3
        call    inset
        mov     ax,v_maxit
        jc      crw4
        call    it386
        jmp     short crw2
crw3:   call    it387
crw2:   movzx   ebx,ax
        add     v_itot,ebx
crw4:   call    ncolor
        mov     cx,v_blk
crw5:   mov     ROWC[di],al
        inc     di
        loop    crw5
        mov     eax,v_sq
        add     v_crq,eax
        mov     eax,v_sq+4
        adc     v_crq+4,eax
        cmp     di,640
        jb      crw1
        pop     cx
        pop     di
        pop     si
        ret
calcrow ENDP

; ROWC -> Ebenen RG, RR, RB (Bit 0 = linker Punkt)
planes  PROC    NEAR
        push    bp
        push    si
        push    di
        mov     si,offset ROWC
        xor     di,di
pl1:    xor     bx,bx                   ; gruen
        xor     dx,dx                   ; rot
        xor     bp,bp                   ; blau
        mov     cx,16
pl2:    lodsb
        shr     al,1
        rcr     dx,1
        shr     al,1
        rcr     bx,1
        shr     al,1
        rcr     bp,1
        loop    pl2
        mov     RG[di],bx
        mov     RR[di],dx
        mov     RB[di],bp
        add     di,2
        cmp     di,80
        jb      pl1
        pop     di
        pop     si
        pop     bp
        ret
planes  ENDP

; Ebenen der Zeile CX-mal untereinander ab Wortadresse DI schreiben
wrows   PROC    NEAR
        push    bp
        push    si
        push    di
        mov     bp,cx
        mov     si,offset PLTAB
        mov     cx,v_npl
wr1:    push    cx
        push    di
        add     di,[si]
        call    wbegin
        mov     al,[si+2]
        mov     bx,offset RG
        cmp     al,GRUEN
        je      wr2
        mov     bx,offset RR
        cmp     al,ROT
        je      wr2
        mov     bx,offset RB
wr2:    mov     dx,bp
wr3:    push    bx
        mov     cx,40
wr4:    mov     ax,[bx]
        call    gpw
        add     bx,2
        loop    wr4
        pop     bx
        dec     dx
        jnz     wr3
        pop     di
        add     si,3
        pop     cx
        loop    wr1
        pop     di
        pop     si
        pop     bp
        ret
wrows   ENDP

; ein Durchgang ueber alle Zeilen mit Bloecken v_blk; CF = 1: Taste
pass    PROC    NEAR
        mov     v_row,0
pa1:    call    calcrow
        call    planes
        mov     ax,v_row
        add     ax,IMGY
        mov     bx,40
        mul     bx
        mov     di,ax
        mov     cx,v_blk
        call    wrows
        mov     ax,v_blk
        add     v_row,ax
        test    v_row,15
        jnz     pa2
        call    kpoll
        jc      pa9
pa2:    cmp     v_row,IMGH
        jb      pa1
        clc
pa9:    ret
pass    ENDP

; das Bild rechnen: Vorschau in 4x4, dann jeder Punkt
render  PROC    NEAR
        mov     v_box,0
        mov     v_done,0
        call    showa
        mov     si,offset T_CALC
        call    msgb
        call    dostime
        mov     v_t0,eax
        mov     v_itot,0
        mov     v_blk,4
        call    pass
        jc      rd_ab
        mov     v_blk,1
        call    pass
        jc      rd_ab
        call    dostime
        sub     eax,v_t0
        jns     rd_1
        add     eax,8640000             ; ueber Mitternacht
rd_1:   mov     v_tdur,eax
        mov     v_done,1
        call    showdone
        ret
rd_ab:  mov     si,offset T_ABRT
        call    msgb
        ret
render  ENDP

;=======================================================================
;  Kasten
;=======================================================================

; Kasten zeichnen bzw. wieder wegnehmen (XOR)
boxdraw PROC    NEAR
        push    ax
        mov     v_dmode,1
        mov     v_col,WEISS
        mov     ax,v_bx
        mov     v_x0,ax
        add     ax,v_bw
        dec     ax
        mov     v_x1,ax
        mov     ax,v_by
        add     ax,IMGY
        mov     v_y0,ax
        add     ax,v_bh
        dec     ax
        mov     v_y1,ax
        call    rect
        mov     v_dmode,0
        pop     ax
        ret
boxdraw ENDP

; Breite und Hoehe aus v_bi (Hoehe = Breite * 3/5, wie das Bild)
boxdim  PROC    NEAR
        push    bx
        push    dx
        mov     bx,v_bi
        shl     bx,1
        mov     ax,BWTAB[bx]
        mov     v_bw,ax
        mov     bx,3
        mul     bx
        mov     bx,5
        div     bx
        mov     v_bh,ax
        pop     dx
        pop     bx
        ret
boxdim  ENDP

; Kasten in den Bildbereich zwingen
boxclip PROC    NEAR
        mov     ax,640
        sub     ax,v_bw
        cmp     v_bx,ax
        jle     bc1
        mov     v_bx,ax
bc1:    cmp     v_bx,0
        jge     bc2
        mov     v_bx,0
bc2:    mov     ax,IMGH
        sub     ax,v_bh
        cmp     v_by,ax
        jle     bc3
        mov     v_by,ax
bc3:    cmp     v_by,0
        jge     bc4
        mov     v_by,0
bc4:    ret
boxclip ENDP

; Kasten zeigen (in der Mitte) oder wegnehmen
boxtog  PROC    NEAR
        cmp     v_box,0
        je      bt1
        call    boxdraw
        mov     v_box,0
        ret
bt1:    call    boxdim
        mov     ax,640
        sub     ax,v_bw
        shr     ax,1
        mov     v_bx,ax
        mov     ax,IMGH
        sub     ax,v_bh
        shr     ax,1
        mov     v_by,ax
        call    boxdraw
        mov     v_box,1
        ret
boxtog  ENDP

boxoff  PROC    NEAR
        cmp     v_box,0
        je      bo9
        call    boxdraw
        mov     v_box,0
bo9:    ret
boxoff  ENDP

; Kasten um CX, DX verschieben (zeigt ihn, wenn er noch nicht steht)
boxmove PROC    NEAR
        cmp     v_box,0
        jne     bm1
        jmp     boxtog
bm1:    call    boxdraw
        add     v_bx,cx
        add     v_by,dx
        call    boxclip
        call    boxdraw
        ret
boxmove ENDP

; Kastengroesse: AX = +1 kleiner, -1 groesser; die Mitte bleibt
boxsize PROC    NEAR
        cmp     v_box,0
        jne     bs1
        jmp     boxtog
bs1:    push    ax
        call    boxdraw
        pop     ax
        add     ax,v_bi
        cmp     ax,0
        jge     bs2
        xor     ax,ax
bs2:    cmp     ax,NBW-1
        jle     bs3
        mov     ax,NBW-1
bs3:    mov     bx,v_bw                 ; Mitte merken
        shr     bx,1
        add     bx,v_bx
        mov     cx,v_bh
        shr     cx,1
        add     cx,v_by
        mov     v_bi,ax
        call    boxdim
        mov     ax,v_bw
        shr     ax,1
        sub     bx,ax
        mov     v_bx,bx
        mov     ax,v_bh
        shr     ax,1
        sub     cx,ax
        mov     v_by,cx
        call    boxclip
        call    boxdraw
        ret
boxsize ENDP

;=======================================================================
;  Tastatur, Zeit
;=======================================================================

; Taste holen (vorgelesene zuerst), wartet
waitkey PROC    NEAR
        mov     al,v_pend
        or      al,al
        jz      wk1
        mov     v_pend,0
        ret
wk1:    push    dx
wk2:    mov     ah,06h
        mov     dl,0FFh
        int     21h
        jz      wk2
        or      al,al
        jz      wk2
        pop     dx
        ret
waitkey ENDP

; waehrend der Rechnung: Taste da? Dann merken, CF = 1
kpoll   PROC    NEAR
        push    ax
        push    dx
        mov     ah,06h
        mov     dl,0FFh
        int     21h
        jz      kp8
        or      al,al
        jz      kp8
        mov     v_pend,al
        pop     dx
        pop     ax
        stc
        ret
kp8:    pop     dx
        pop     ax
        clc
        ret
kpoll   ENDP

; Uhrzeit in 1/100 s seit Mitternacht -> EAX
dostime PROC    NEAR
        push    ebx
        push    cx
        push    dx
        mov     ah,2Ch
        int     21h
        movzx   eax,ch
        imul    eax,eax,60
        movzx   ebx,cl
        add     eax,ebx
        imul    eax,eax,60
        movzx   ebx,dh
        add     eax,ebx
        imul    eax,eax,100
        movzx   ebx,dl
        add     eax,ebx
        pop     dx
        pop     cx
        pop     ebx
        ret
dostime ENDP

;=======================================================================
;  Statuszeilen
;=======================================================================

; Zeile mit 80 Leerzeichen fuellen: DI = Anfang
blank80 PROC    NEAR
        push    di
        push    cx
        push    es
        push    ax
        mov     ax,ds
        mov     es,ax
        mov     al,' '
        mov     cx,80
        rep     stosb
        pop     ax
        pop     es
        pop     cx
        pop     di
        ret
blank80 ENDP

; Text SI (0) nach DI, DI dahinter
copys   PROC    NEAR
        push    ax
cs1:    lodsb
        or      al,al
        jz      cs9
        mov     [di],al
        inc     di
        jmp     short cs1
cs9:    pop     ax
        ret
copys   ENDP

; EAX vorzeichenlos dezimal nach DI
putdec  PROC    NEAR
        push    eax
        push    ebx
        push    edx
        push    cx
        mov     ebx,10
        xor     cx,cx
pd1:    xor     edx,edx
        div     ebx
        push    dx
        inc     cx
        or      eax,eax
        jnz     pd1
pd2:    pop     ax
        add     al,'0'
        mov     [di],al
        inc     di
        loop    pd2
        pop     cx
        pop     edx
        pop     ebx
        pop     eax
        ret
putdec  ENDP

; v_tmp (Bruch, 60 Bit) * 10: Ziffer -> AL
digit   PROC    NEAR
        push    ebx
        push    edx
        mov     eax,v_tmp
        mov     ebx,10
        mul     ebx
        mov     v_tmp,eax
        mov     ebx,edx
        mov     eax,v_tmp+4
        mov     edx,10
        mul     edx
        add     eax,ebx
        mov     ebx,eax
        and     eax,0FFFFFFFh
        mov     v_tmp+4,eax
        shr     ebx,28
        mov     al,bl
        pop     edx
        pop     ebx
        ret
digit   ENDP

; 4.60 mit Vorzeichen bei SI als +d.dddddddddd nach DI
fmtq    PROC    NEAR
        push    eax
        push    edx
        push    cx
        mov     eax,[si]
        mov     edx,[si+4]
        mov     byte ptr [di],'+'
        or      edx,edx
        jns     fq1
        not     eax
        not     edx
        add     eax,1
        adc     edx,0
        mov     byte ptr [di],'-'
fq1:    add     eax,036F9BFBh           ; + 0,5E-10 (runden auf 10 Stellen)
        adc     edx,0
        inc     di
        mov     v_tmp,eax
        mov     eax,edx
        shr     eax,28
        add     al,'0'
        mov     [di],al
        inc     di
        mov     byte ptr [di],'.'
        inc     di
        and     edx,0FFFFFFFh
        mov     v_tmp+4,edx
        mov     cx,10
fq2:    call    digit
        add     al,'0'
        mov     [di],al
        inc     di
        loop    fq2
        pop     cx
        pop     edx
        pop     eax
        ret
fmtq    ENDP

; Breite des Bildes (640 * Schritt) als d.dddE-nn nach DI
fmtw    PROC    NEAR
        push    eax
        push    edx
        push    bx
        push    cx
        push    si
        mov     si,offset v_dq
        mov     cx,640
        call    qmul16
        mov     ebx,edx
        shr     ebx,28
        mov     DIGB,bl                 ; Stelle vor dem Komma
        and     edx,0FFFFFFFh
        mov     v_tmp,eax
        mov     v_tmp+4,edx
        mov     si,1
fw1:    call    digit
        mov     DIGB[si],al
        inc     si
        cmp     si,23
        jb      fw1
        xor     si,si                   ; erste Ziffer ungleich 0
fw2:    cmp     DIGB[si],0
        jne     fw3
        inc     si
        cmp     si,19
        jb      fw2
        mov     byte ptr [di],'0'
        inc     di
        jmp     short fw9
fw3:    cmp     DIGB[si+4],5            ; auf vier Stellen runden
        jb      fw3c
        push    si
        add     si,3
fw3a:   inc     DIGB[si]
        cmp     DIGB[si],10
        jb      fw3b
        mov     DIGB[si],0
        dec     si
        jmp     short fw3a
fw3b:   pop     si
        cmp     DIGB[si-1],0            ; Uebertrag vor die erste Stelle
        je      fw3c                    ; (9,999 -> 10,00): eine Stelle frueher
        dec     si
fw3c:   mov     al,DIGB[si]
        add     al,'0'
        mov     [di],al
        mov     byte ptr [di+1],'.'
        add     di,2
        mov     cx,3
fw4:    inc     si
        mov     al,DIGB[si]
        add     al,'0'
        mov     [di],al
        inc     di
        loop    fw4
        sub     si,3                    ; Exponent = -Stelle
        mov     byte ptr [di],'E'
        mov     byte ptr [di+1],'+'
        or      si,si
        jz      fw5
        mov     byte ptr [di+1],'-'
fw5:    mov     ax,si
        mov     bl,10
        div     bl
        add     ax,3030h
        mov     [di+2],al
        mov     [di+3],ah
        add     di,4
fw9:    pop     si
        pop     cx
        pop     bx
        pop     edx
        pop     eax
        ret
fmtw    ENDP

; Zeile SI (0) in Bildzeilen DX..DX+7 schreiben
drawline PROC   NEAR
        push    ax
        push    cx
        push    dx
        mov     cx,8
        mov     al,SCHWARZ
        call    hlines
        mov     v_tx,0
        mov     v_ty,dx
        mov     v_tz,1
        mov     v_col,WEISS
        mov     v_dmode,0
        call    text
        pop     dx
        pop     cx
        pop     ax
        ret
drawline ENDP

; obere Zeile: Mitte, Breite, Iterationen, Rechenwerk
showa   PROC    NEAR
        push    si
        push    di
        push    cx
        mov     si,offset v_dq          ; Mitte = Rand + 320 bzw. - 192 Schritte
        mov     cx,320
        call    qmul16
        add     eax,v_x0q
        adc     edx,v_x0q+4
        mov     v_cq,eax
        mov     v_cq+4,edx
        mov     di,offset LINEA
        call    blank80
        mov     si,offset T_X
        call    copys
        mov     si,offset v_cq
        call    fmtq
        mov     si,offset v_dq
        mov     cx,192
        call    qmul16
        mov     ebx,v_y0q
        mov     ecx,v_y0q+4
        sub     ebx,eax
        sbb     ecx,edx
        mov     v_cq,ebx
        mov     v_cq+4,ecx
        mov     si,offset T_Y
        call    copys
        mov     si,offset v_cq
        call    fmtq
        mov     si,offset T_B
        call    copys
        call    fmtw
        mov     si,offset T_IT
        call    copys
        movzx   eax,v_maxit
        call    putdec
        mov     si,offset T_386
        cmp     v_use87,0
        je      sa1
        mov     si,offset T_387
sa1:    call    copys
        mov     si,offset LINEA
        mov     dx,0
        call    drawline
        pop     cx
        pop     di
        pop     si
        ret
showa   ENDP

; untere Zeile: Text SI
msgb    PROC    NEAR
        push    di
        push    dx
        mov     di,offset LINEB
        call    blank80
        call    copys
        mov     si,offset LINEB
        mov     dx,8
        call    drawline
        pop     dx
        pop     di
        ret
msgb    ENDP

; untere Zeile nach einem fertigen Bild: Dauer und Iterationen je Sekunde
showdone PROC   NEAR
        push    di
        push    dx
        mov     di,offset LINEB
        call    blank80
        mov     si,offset T_DONE
        call    copys
        mov     eax,v_tdur
        xor     edx,edx
        mov     ebx,100
        div     ebx
        call    putdec                  ; Sekunden
        mov     byte ptr [di],'.'
        mov     ax,dx
        mov     bl,10
        div     bl
        add     ax,3030h
        mov     [di+1],al
        mov     [di+2],ah
        add     di,3
        mov     si,offset T_SEK
        call    copys
        mov     ecx,v_tdur
        imul    ecx,ecx,10
        or      ecx,ecx
        jnz     sd1
        inc     ecx
sd1:    mov     eax,v_itot              ; kIt/s = Iterationen / (1/100 s * 10)
        xor     edx,edx
        div     ecx
        call    putdec
        mov     si,offset T_KITS
        call    copys
        mov     si,offset LINEB
        mov     dx,8
        call    drawline
        pop     dx
        pop     di
        ret
showdone ENDP

CSEG    ENDS
        END     START
