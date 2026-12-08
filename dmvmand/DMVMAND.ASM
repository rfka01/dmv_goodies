;=======================================================================
;  DMVMAND - Mandelbrot-Explorer fuer die NCR Decision Mate V
;
;  Rechnet die Mandelbrotmenge und zeichnet sie ueber den uPD7220 in
;  640 x 384 Punkten. Zuerst eine Vorschau in 4x4-Bloecken, dann jeder
;  Punkt. Mit einem Kasten waehlt man einen Ausschnitt und zoomt hinein.
;
;  Auf der K386 (386SX, Eigenbau, rfka01/dmv_hardware, K386/) rechnet es
;  in 32-Bit-Festkomma 4.28 (imul/shrd des 386) und, wo das nicht mehr
;  reicht, mit dem 387 in doppelter Genauigkeit.
;
;  Auf 8088 (K230) und V20 (K235) rechnet es grobe Ausschnitte in 16-Bit-
;  Festkomma 4.12 (drei Multiplikationen je Iteration), feinere in 4.28
;  aus 16-Bit-Multiplikationen zusammengesetzt (zehn je Iteration); das
;  ergibt dieselben Punkte wie der 386, nur viel langsamer.
;
;  Der Ausschnitt selbst steht in 64-Bit-Festkomma 4.60 (linker Rand,
;  oberer Rand, Schritt je Punkt); die 4.28-Werte sind dessen obere
;  32 Bit, die 4.12-Werte dessen obere 16 Bit.
;
;  Ausser den Kernen fuer 386 und 387 nur 8086-Befehle.
;
;  Tasten:  Pfeile          Kasten zeigen und verschieben (mit Ctrl 4x)
;           + / -           Kasten kleiner / groesser
;           Eingabe         in den Kasten hineinzoomen
;           Z               zurueck (frueherer Ausschnitt)
;           I               Iterationen 64 128 256 512 1024 2048
;           F               386: 387 ein/aus; 8088/V20: 16/32 Bit
;           R               Startausschnitt
;           W               neu rechnen
;           H               Hilfe in der Statuszeile
;           Esc             Ende
;  Pfeile auch als ^H ^J ^K ^L und 4 2 8 6.
;
;  Bauen: MASM 5.10 (BUILD.BAT) oder JWasm -bin -Zm (tools/mkgoodies.py).
;  GDCLIB.INC, GDCTAB.INC, FONT.INC, MONOPAT.INC, SINTAB.INC wie in
;  DMVDEMO. Mit -DFORCE16 nimmt es auch auf dem 386 die 8086-Kerne (nur
;  fuer den Pruefstand).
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
DMAXHI  EQU     0028h           ; doppelter Startschritt, obere 32 Bit
DMAXLO  EQU     0F5C2h          ; (0028F5C2h)
D16HI   EQU     0002h         ; Schritt fuer 16 Bit, obere 32 Bit
D16LO   EQU     0000h

K_386   EQU     0               ; Rechenkerne
K_387   EQU     1
K_16    EQU     2
K_32    EQU     3

CSEG    SEGMENT PARA PUBLIC 'CODE'
        ASSUME  CS:CSEG,DS:CSEG,ES:CSEG,SS:CSEG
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
KTXT    dw      offset T_386, offset T_387, offset T_16, offset T_32

T_NODMV db      'DMVMAND: keine NCR Decision Mate V.',13,10,'$'
T_X     db      'X ',0
T_Y     db      '  Y ',0
T_B     db      '  Breite ',0
T_IT    db      '  It ',0
T_386   db      '  386',0
T_387   db      '  387',0
T_16    db      '  16 Bit',0
T_32    db      '  32 Bit',0
T_CALC  db      'Rechne ... (Taste unterbricht)',0
T_ABRT  db      'Unterbrochen.  W: neu rechnen   H: Hilfe',0
T_DONE  db      'Fertig: ',0
T_SEK   db      ' s, ',0
T_KITS  db      ' kIt/s.   H: Hilfe',0
T_HELP  db      'Pfeile:Kasten +-:Gr|~e Eingabe:hinein Z:zur}ck I:Iter. F:387 R:Start Esc:Ende',0
T_HLP16 db      'Pfeile:Kasten +-:Gr|~e Eingabe:hinein Z:zur}ck I:Iter. F:16/32 R:Start Esc:Ende',0
T_LIMI  db      'Feiner geht es ohne 387 nicht.',0
T_LIM7  db      'Feiner geht es nicht (Grenze des 387).',0
T_OUT   db      'Weiter hinaus geht es nicht.',0
T_NO87  db      'Kein 387 gefunden.',0
T_F32   db      'Dieser Ausschnitt ist f}r 32 Bit zu fein.',0
T_F16   db      'Dieser Ausschnitt geht nur mit 32 Bit.',0

        INCLUDE MVAR.INC
        INCLUDE GDCLIB.INC

;=======================================================================
;  Start
;=======================================================================
main    PROC    NEAR
        cld
        call    isdmv
        jnc     m_1
        mov     dx,offset T_NODMV
        mov     ah,9
        int     21h
        mov     ax,4C01h
        int     21h
m_1:    call    is386
        jc      m_2
        mov     v_c386,1
        call    fpuchk
m_2:    call    gr_on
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
        jne     m_k3
        jmp     m_fpu
m_k3:   cmp     al,'R'
        jne     m_k4
        jmp     m_reset
m_k4:   cmp     al,'W'
        jne     m_k5
        jmp     m_new
m_k5:   cmp     al,'H'
        jne     m_k6
        jmp     m_help
m_k6:   jmp     m_key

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
        jnc     m_en2
        jmp     m_key
m_en2:  jmp     m_new
m_back: call    zoomout
        jnc     m_en2
        jmp     m_key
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
m_fpu:  cmp     v_c386,0
        jne     m_f386
        call    ok16                    ; 8088/V20: 16 oder 32 Bit
        jnc     m_f16
        mov     si,offset T_F16
        call    msgb
        jmp     m_key
m_f16:  xor     v_f32,1
        jmp     m_new
m_f386: cmp     v_fpu,0
        jne     m_fp1
        mov     si,offset T_NO87
        call    msgb
        jmp     m_key
m_fp1:  cmp     v_use87,0
        je      m_fp3
        mov     si,offset v_dq          ; zurueck auf 32 Bit nur, wenn es reicht
        xor     dx,dx
        mov     ax,DMININT
        call    hige
        jnc     m_fp2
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
m_help: call    boxoff
        mov     si,offset T_HELP
        cmp     v_c386,0
        jne     m_hl1
        mov     si,offset T_HLP16
m_hl1:  call    msgb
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
is386   PROC    NEAR
IFDEF FORCE16
        stc
        ret
ENDIF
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

;=======================================================================
;  64-Bit-Rechnung fuer den Ausschnitt (8086)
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

; q_r = Qword bei SI * CX (vorzeichenlos, untere 64 Bit)
qmul16  PROC    NEAR
        push    ax
        push    bx
        push    dx
        push    si
        push    di
        xor     bx,bx                   ; Uebertrag
        xor     di,di
qm1:    mov     ax,[si]
        mul     cx
        add     ax,bx
        adc     dx,0
        mov     q_r[di],ax
        mov     bx,dx
        add     si,2
        add     di,2
        cmp     di,8
        jb      qm1
        pop     di
        pop     si
        pop     dx
        pop     bx
        pop     ax
        ret
qmul16  ENDP

; Qword bei DI += q_r
qadd    PROC    NEAR
        push    ax
        mov     ax,q_r
        add     [di],ax
        mov     ax,q_r+2
        adc     [di+2],ax
        mov     ax,q_r+4
        adc     [di+4],ax
        mov     ax,q_r+6
        adc     [di+6],ax
        pop     ax
        ret
qadd    ENDP

; Qword bei DI -= q_r
qsub    PROC    NEAR
        push    ax
        mov     ax,q_r
        sub     [di],ax
        mov     ax,q_r+2
        sbb     [di+2],ax
        mov     ax,q_r+4
        sbb     [di+4],ax
        mov     ax,q_r+6
        sbb     [di+6],ax
        pop     ax
        ret
qsub    ENDP

; Qword bei DI = Qword bei SI
qcopy   PROC    NEAR
        push    ax
        mov     ax,[si]
        mov     [di],ax
        mov     ax,[si+2]
        mov     [di+2],ax
        mov     ax,[si+4]
        mov     [di+4],ax
        mov     ax,[si+6]
        mov     [di+6],ax
        pop     ax
        ret
qcopy   ENDP

; CF = 1, wenn die oberen 32 Bit des Qwords bei SI kleiner sind als
; DX:AX (vorzeichenlos)
hige    PROC    NEAR
        cmp     [si+6],dx
        jne     hg9
        cmp     [si+4],ax
hg9:    ret
hige    ENDP

; CF = 1, wenn der Ausschnitt fuer 16 Bit zu fein ist
ok16    PROC    NEAR
        push    si
        push    dx
        push    ax
        mov     si,offset v_dq
        mov     dx,D16HI
        mov     ax,D16LO
        call    hige
        pop     ax
        pop     dx
        pop     si
        ret
ok16    ENDP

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
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        ; neuer Schritt = Schritt * Kastenbreite / 640
        mov     si,offset v_dq
        mov     cx,v_bw
        call    qmul16
        mov     bx,640
        xor     dx,dx
        mov     ax,q_r+6
        div     bx
        mov     v_nd+6,ax
        mov     ax,q_r+4
        div     bx
        mov     v_nd+4,ax
        mov     ax,q_r+2
        div     bx
        mov     v_nd+2,ax
        mov     ax,q_r
        div     bx
        mov     v_nd,ax
        ; reicht die Genauigkeit?
        mov     si,offset v_nd
        xor     dx,dx
        mov     ax,DMININT
        call    hige
        jnc     zi_ok                   ; 32 Bit reichen
        cmp     v_fpu,0
        jne     zi_87
        mov     si,offset T_LIMI
        jmp     short zi_no
zi_87:  cmp     v_nd+6,0                ; Schritt >= DMIN87?
        jne     zi_87a
        cmp     v_nd+4,0
        jne     zi_87a
        cmp     v_nd+2,1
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
        mov     di,offset v_x0q
        call    qadd
        mov     cx,v_by                 ; oberer Rand -= y * Schritt
        call    qmul16
        mov     di,offset v_y0q
        call    qsub
        mov     si,offset v_nd
        mov     di,offset v_dq
        call    qcopy
        clc
zi_9:   pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        ret
zoomin  ENDP

; zurueck: frueherer Ausschnitt, sonst doppelt so gross um die Mitte.
; CF = 1: geht nicht weiter hinaus
zoomout PROC    NEAR
        push    si
        push    di
        push    cx
        push    dx
        call    hpop
        jnc     zo_8
        mov     si,offset v_dq
        mov     dx,DMAXHI
        mov     ax,DMAXLO
        call    hige
        jc      zo_1
        mov     si,offset T_OUT
        call    msgb
        stc
        jmp     short zo_9
zo_1:   mov     cx,320                  ; linker Rand -= 320 * Schritt
        call    qmul16
        mov     di,offset v_x0q
        call    qsub
        mov     cx,192                  ; oberer Rand += 192 * Schritt
        call    qmul16
        mov     di,offset v_y0q
        call    qadd
        shl     v_dq,1                  ; Schritt * 2
        rcl     v_dq+2,1
        rcl     v_dq+4,1
        rcl     v_dq+6,1
zo_8:   mov     si,offset v_dq          ; wieder grob genug fuer 32 Bit?
        xor     dx,dx
        mov     ax,DMININT
        call    hige
        jnc     zo_8a                   ; (dann bleibt die Wahl, wie sie war)
        mov     v_use87,1
zo_8a:  clc
zo_9:   pop     dx
        pop     cx
        pop     di
        pop     si
        ret
zoomout ENDP

;=======================================================================
;  Rechnen auf dem 386 und dem 387
;=======================================================================
        .386
        .387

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
in386   PROC    NEAR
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
in386   ENDP

        .8086
        .8087

;=======================================================================
;  Rechnen auf 8088/V20
;=======================================================================

; DX:AX = a^2 / 2^28 fuer DX:AX = a (4.28, |a| < 2^30), abgerundet wie
; imul/shrd auf dem 386. Aendert BX.
sq32    PROC    NEAR
        or      dx,dx
        jns     sq1
        neg     dx
        neg     ax
        sbb     dx,0
sq1:    push    si
        push    di
        mov     si,ax                   ; aL
        mov     di,dx                   ; aH
        mul     ax                      ; aL^2: nur das obere Wort zaehlt
        mov     bx,dx
        mov     ax,si
        mul     di                      ; 2 aH aL (< 2^31)
        shl     ax,1
        rcl     dx,1
        add     bx,ax
        adc     dx,0
        mov     si,dx
        mov     ax,di
        mul     ax                      ; aH^2
        add     ax,si
        adc     dx,0                    ; DX:AX:BX = Bit 16..63
        shl     bx,1                    ; 4 nach links: DX:AX = Bit 28..59
        rcl     ax,1
        rcl     dx,1
        shl     bx,1
        rcl     ax,1
        rcl     dx,1
        shl     bx,1
        rcl     ax,1
        rcl     dx,1
        shl     bx,1
        rcl     ax,1
        rcl     dx,1
        pop     di
        pop     si
        ret
sq32    ENDP

; DX:AX = A * B / 2^28 (smul28) bzw. / 2^27 (smul27) mit Vorzeichen,
; abgerundet wie imul/shrd auf dem 386. A = DX:AX, B = CX:BX.
; Aendert BX, CX.
smul28  PROC    NEAR
        mov     m_sh,4
        jmp     short smul
smul28  ENDP
smul27  PROC    NEAR
        mov     m_sh,5
smul27  ENDP
smul    PROC    NEAR
        push    si
        push    di
        mov     si,dx
        xor     si,cx
        mov     m_sg,si
        or      dx,dx                   ; Betraege
        jns     sm1
        neg     dx
        neg     ax
        sbb     dx,0
sm1:    or      cx,cx
        jns     sm2
        neg     cx
        neg     bx
        sbb     cx,0
sm2:    mov     si,ax                   ; AL
        mov     di,dx                   ; AH
        mul     bx                      ; AL BL
        mov     m_t0,ax
        mov     m_t1,dx
        mov     m_t2,0
        mov     m_t3,0
        mov     ax,si
        mul     cx                      ; AL BH
        add     m_t1,ax
        adc     m_t2,dx
        adc     m_t3,0
        mov     ax,di
        mul     bx                      ; AH BL
        add     m_t1,ax
        adc     m_t2,dx
        adc     m_t3,0
        mov     ax,di
        mul     cx                      ; AH BH
        add     m_t2,ax
        adc     m_t3,dx
        test    m_sg,8000h              ; negativ: das ganze Produkt negieren
        jz      sm3
        not     m_t0
        not     m_t1
        not     m_t2
        not     m_t3
        add     m_t0,1
        adc     m_t1,0
        adc     m_t2,0
        adc     m_t3,0
sm3:    mov     bx,m_t1
        mov     ax,m_t2
        mov     dx,m_t3
        mov     cx,m_sh
sm4:    shl     bx,1
        rcl     ax,1
        rcl     dx,1
        loop    sm4
        pop     di
        pop     si
        ret
smul    ENDP

; Iterationen fuer c = (v_cr, v_ci) in 4.28 -> AX, wie it386, mit
; 16-Bit-Multiplikationen
k32     PROC    NEAR
        push    bx
        push    cx
        push    dx
        push    bp
        xor     ax,ax
        mov     z_r,ax
        mov     z_r+2,ax
        mov     z_i,ax
        mov     z_i+2,ax
        xor     bp,bp
k3lp:   mov     ax,z_r                  ; |zr| < 2
        mov     dx,z_r+2
        or      dx,dx
        jns     k3a
        neg     dx
        neg     ax
        sbb     dx,0
k3a:    cmp     dx,2000h
        jb      k3c
        jmp     k3out
k3c:
        call    sq32                    ; zr^2
        mov     s_r,ax
        mov     s_r+2,dx
        mov     ax,z_i                  ; |zi| < 2
        mov     dx,z_i+2
        or      dx,dx
        jns     k3b
        neg     dx
        neg     ax
        sbb     dx,0
k3b:    cmp     dx,2000h
        jae     k3out
        call    sq32                    ; zi^2
        mov     bx,ax
        mov     cx,dx
        add     ax,s_r
        adc     dx,s_r+2
        cmp     dx,4000h                ; |z|^2 >= 4: draussen
        jae     k3out
        sub     s_r,bx                  ; zr^2 - zi^2
        sbb     s_r+2,cx
        mov     ax,z_r                  ; zi = 2 zr zi + ci
        mov     dx,z_r+2
        mov     bx,z_i
        mov     cx,z_i+2
        call    smul27
        add     ax,word ptr v_ci
        adc     dx,word ptr v_ci+2
        mov     z_i,ax
        mov     z_i+2,dx
        mov     ax,s_r                  ; zr = zr^2 - zi^2 + cr
        mov     dx,s_r+2
        add     ax,word ptr v_cr
        adc     dx,word ptr v_cr+2
        mov     z_r,ax
        mov     z_r+2,dx
        inc     bp
        cmp     bp,v_maxit
        jae     k3out
        jmp     k3lp
k3out:  mov     ax,bp
        pop     bp
        pop     dx
        pop     cx
        pop     bx
        ret
k32     ENDP

; Iterationen fuer c = obere 16 Bit von v_cr, v_ci (4.12) -> AX.
; Produkte 8.24 in DX:AX, davon Bit 12..27.
k16     PROC    NEAR
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        push    bp
        xor     si,si                   ; zr
        xor     di,di                   ; zi
        xor     bp,bp
        mov     cl,4
k1lp:   mov     ax,si                   ; |zr| < 2
        or      ax,ax
        jns     k1a
        neg     ax
k1a:    cmp     ax,2000h
        jae     k1out
        mul     ax                      ; zr^2
        mov     al,ah
        mov     ah,dl
        shr     ax,cl
        shl     dh,cl
        or      ah,dh
        mov     bx,ax
        mov     ax,di                   ; |zi| < 2
        or      ax,ax
        jns     k1b
        neg     ax
k1b:    cmp     ax,2000h
        jae     k1out
        mul     ax                      ; zi^2
        mov     al,ah
        mov     ah,dl
        shr     ax,cl
        shl     dh,cl
        or      ah,dh
        mov     dx,bx
        add     dx,ax
        cmp     dx,4000h                ; |z|^2 >= 4: draussen
        jae     k1out
        sub     bx,ax                   ; zr^2 - zi^2
        mov     ax,si
        imul    di                      ; zr zi
        shl     ax,1
        rcl     dx,1
        mov     al,ah
        mov     ah,dl
        shr     ax,cl
        shl     dh,cl
        or      ah,dh
        add     ax,word ptr v_ci+2      ; zi = 2 zr zi + ci
        mov     di,ax
        add     bx,word ptr v_cr+2      ; zr = zr^2 - zi^2 + cr
        mov     si,bx
        inc     bp
        cmp     bp,v_maxit
        jb      k1lp
k1out:  mov     ax,bp
        pop     bp
        pop     di
        pop     si
        pop     dx
        pop     cx
        pop     bx
        ret
k16     ENDP

; wie in386 mit 16-Bit-Multiplikationen (gleiches Ergebnis); CF = 1: innen
ins16   PROC    NEAR
        push    ax
        push    bx
        push    cx
        push    dx
        mov     ax,word ptr v_ci        ; |y|
        mov     dx,word ptr v_ci+2
        or      dx,dx
        jns     is1
        neg     dx
        neg     ax
        sbb     dx,0
is1:    mov     m_ya,ax
        mov     m_ya+2,dx
        cmp     dx,0400h                ; Kreis: (x+1)^2 + y^2 < 1/16
        jae     is_c
        mov     ax,word ptr v_cr
        mov     dx,word ptr v_cr+2
        add     dx,1000h
        or      dx,dx
        jns     is2
        neg     dx
        neg     ax
        sbb     dx,0
is2:    cmp     dx,0400h
        jae     is_c
        call    sq32
        mov     m_q,ax
        mov     m_q+2,dx
        mov     ax,m_ya
        mov     dx,m_ya+2
        call    sq32
        add     ax,m_q
        adc     dx,m_q+2
        cmp     dx,0100h
        jae     is_c
        jmp     is_in
is_c:   mov     ax,word ptr v_cr        ; Kardioide, nur fuer -0,8 <= x <= 0,4
        mov     dx,word ptr v_cr+2      ; und |y| < 0,7
        cmp     dx,0F333h               ; x < -0CCCCCCDh (F3333333h)?
        jl      is_out
        jg      is3
        cmp     ax,3333h
        jb      is_out
is3:    cmp     dx,0666h                ; x > 06666666h?
        jg      is_out
        jl      is4
        cmp     ax,6666h
        ja      is_out
is4:    cmp     m_ya+2,0B33h            ; |y| >= 0B333333h?
        ja      is_out
        jb      is5
        cmp     m_ya,3333h
        jae     is_out
is5:    sub     dx,0400h                ; xm = x - 1/4
        mov     m_xm,ax
        mov     m_xm+2,dx
        call    sq32                    ; xm^2
        mov     m_q,ax
        mov     m_q+2,dx
        mov     ax,m_ya
        mov     dx,m_ya+2
        call    sq32                    ; y^2
        mov     m_y2,ax
        mov     m_y2+2,dx
        add     ax,m_q                  ; q
        adc     dx,m_q+2
        mov     bx,ax                   ; q + xm
        mov     cx,dx
        add     bx,m_xm
        adc     cx,m_xm+2
        call    smul28                  ; q (q + xm)
        mov     bx,m_y2                 ; y^2 / 4
        mov     cx,m_y2+2
        sar     cx,1
        rcr     bx,1
        sar     cx,1
        rcr     bx,1
        cmp     dx,cx                   ; q (q + xm) <= y^2 / 4?
        jl      is_in
        jg      is_out
        cmp     ax,bx
        jbe     is_in
is_out: clc
        jmp     short is9
is_in:  stc
is9:    pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
ins16   ENDP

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

; Rechenkern fuer das naechste Bild waehlen
selkern PROC    NEAR
        cmp     v_c386,0
        je      sk16
        mov     v_kern,K_386
        cmp     v_use87,0
        je      sk9
        mov     v_kern,K_387
        ret
sk16:   mov     v_kern,K_32
        cmp     v_f32,0
        jne     sk9
        call    ok16
        jc      sk9
        mov     v_kern,K_16
sk9:    ret
selkern ENDP

; Bildzeile v_row in Bloecken zu v_blk Punkten nach ROWC rechnen.
; Auf 8088/V20 alle 16 Punkte nach einer Taste sehen: CF = 1, Taste da.
calcrow PROC    NEAR
        push    si
        push    di
        push    cx
        mov     si,offset v_y0q         ; Imaginaerteil: oberer Rand - Zeile * Schritt
        mov     di,offset v_ciq
        call    qcopy
        mov     si,offset v_dq
        mov     cx,v_row
        call    qmul16
        call    qsub
        mov     ax,v_ciq+4
        mov     word ptr v_ci,ax
        mov     ax,v_ciq+6
        mov     word ptr v_ci+2,ax
        mov     cx,v_blk                ; Schritt je Probe
        call    qmul16
        mov     si,offset q_r
        mov     di,offset v_sq
        call    qcopy
        mov     si,offset v_x0q         ; Realteil ab linkem Rand
        mov     di,offset v_crq
        call    qcopy
        xor     di,di
crw1:   mov     ax,v_crq+4
        mov     word ptr v_cr,ax
        mov     ax,v_crq+6
        mov     word ptr v_cr+2,ax
        cmp     v_kern,K_387
        je      crw3
        cmp     v_kern,K_386
        jne     crw6
        call    in386
        jmp     short crw7
crw6:   call    ins16
crw7:   mov     ax,v_maxit
        jc      crw4
        cmp     v_kern,K_386
        jne     crw8
        call    it386
        jmp     short crw2
crw8:   cmp     v_kern,K_16
        jne     crw9
        call    k16
        jmp     short crw2
crw9:   call    k32
        jmp     short crw2
crw3:   call    it387
crw2:   add     v_itot,ax
        adc     v_itot+2,0
crw4:   call    ncolor
        mov     cx,v_blk
crw5:   mov     ROWC[di],al
        inc     di
        loop    crw5
        mov     ax,v_sq                 ; naechster Punkt
        add     v_crq,ax
        mov     ax,v_sq+2
        adc     v_crq+2,ax
        mov     ax,v_sq+4
        adc     v_crq+4,ax
        mov     ax,v_sq+6
        adc     v_crq+6,ax
        cmp     v_c386,0
        jne     crw10
        test    di,15
        jnz     crw10
        call    kpoll
        jc      crw11
crw10:  cmp     di,640
        jae     crw12
        jmp     crw1
crw12:  clc
crw11:  pop     cx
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
        jc      pa9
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
        call    selkern
        call    showa
        mov     si,offset T_CALC
        call    msgb
        call    dostime
        mov     v_t0,ax
        mov     v_t0+2,dx
        mov     v_itot,0
        mov     v_itot+2,0
        mov     v_blk,4
        call    pass
        jc      rd_ab
        mov     v_blk,1
        call    pass
        jc      rd_ab
        call    dostime
        sub     ax,v_t0
        sbb     dx,v_t0+2
        jns     rd_1
        add     ax,0D600h               ; ueber Mitternacht: + 8640000
        adc     dx,0083h
rd_1:   mov     v_tdur,ax
        mov     v_tdur+2,dx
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

; Uhrzeit in 1/100 s seit Mitternacht -> DX:AX
dostime PROC    NEAR
        push    bx
        push    cx
        push    si
        mov     ah,2Ch
        int     21h
        push    dx                      ; DH Sekunden, DL Hundertstel
        mov     bx,60
        mov     al,ch
        xor     ah,ah
        mul     bx                      ; Stunden * 60
        xor     ch,ch
        add     ax,cx                   ; + Minuten
        mul     bx                      ; * 60
        pop     cx
        push    cx
        mov     bl,ch
        xor     bh,bh
        add     ax,bx                   ; + Sekunden
        adc     dx,0
        mov     si,dx                   ; * 100
        mov     bx,100
        mul     bx
        xchg    ax,si
        push    dx
        mul     bx
        pop     dx
        add     dx,ax
        mov     ax,si
        pop     cx                      ; + Hundertstel
        xor     ch,ch
        add     ax,cx
        adc     dx,0
        pop     si
        pop     cx
        pop     bx
        ret
dostime ENDP

; DX:AX / BX -> DX:AX, Rest CX
ddiv16  PROC    NEAR
        push    si
        mov     si,ax
        mov     ax,dx
        xor     dx,dx
        div     bx
        mov     cx,ax
        mov     ax,si
        div     bx
        mov     si,dx
        mov     dx,cx
        mov     cx,si
        pop     si
        ret
ddiv16  ENDP

; DX:AX / CX:BX -> DX:AX (vorzeichenlos, Divisor < 2^31)
udiv32  PROC    NEAR
        push    si
        push    di
        push    bp
        xor     si,si                   ; Rest DI:SI
        xor     di,di
        mov     bp,32
ud1:    shl     ax,1
        rcl     dx,1
        rcl     si,1
        rcl     di,1
        cmp     di,cx
        jb      ud2
        ja      ud3
        cmp     si,bx
        jb      ud2
ud3:    sub     si,bx
        sbb     di,cx
        inc     ax
ud2:    dec     bp
        jnz     ud1
        pop     bp
        pop     di
        pop     si
        ret
udiv32  ENDP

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

; DX:AX vorzeichenlos dezimal nach DI
putdec  PROC    NEAR
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        xor     si,si
        mov     bx,10
pd1:    call    ddiv16
        push    cx
        inc     si
        mov     cx,ax
        or      cx,dx
        jnz     pd1
pd2:    pop     ax
        add     al,'0'
        mov     [di],al
        inc     di
        dec     si
        jnz     pd2
        pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     ax
        ret
putdec  ENDP

; v_tmp (Bruch, 60 Bit) * 10: Ziffer -> AL
digit   PROC    NEAR
        push    bx
        push    cx
        push    si
        mov     si,offset v_tmp
        mov     cx,10
        call    qmul16
        mov     ax,q_r
        mov     v_tmp,ax
        mov     ax,q_r+2
        mov     v_tmp+2,ax
        mov     ax,q_r+4
        mov     v_tmp+4,ax
        mov     ax,q_r+6
        mov     bx,ax
        and     ax,0FFFh
        mov     v_tmp+6,ax
        mov     cl,12
        shr     bx,cl
        mov     al,bl
        pop     si
        pop     cx
        pop     bx
        ret
digit   ENDP

; 4.60 mit Vorzeichen bei SI als +d.dddddddddd nach DI
fmtq    PROC    NEAR
        push    ax
        push    cx
        push    di
        mov     di,offset v_tmp
        call    qcopy
        pop     di
        mov     byte ptr [di],'+'
        test    v_tmp+6,8000h
        jz      fq1
        not     v_tmp
        not     v_tmp+2
        not     v_tmp+4
        not     v_tmp+6
        add     v_tmp,1
        adc     v_tmp+2,0
        adc     v_tmp+4,0
        adc     v_tmp+6,0
        mov     byte ptr [di],'-'
fq1:    add     v_tmp,9BFBh             ; + 0,5E-10 (runden auf 10 Stellen)
        adc     v_tmp+2,036Fh
        adc     v_tmp+4,0
        adc     v_tmp+6,0
        inc     di
        mov     ax,v_tmp+6
        mov     cl,12
        shr     ax,cl
        add     al,'0'
        mov     [di],al
        inc     di
        mov     byte ptr [di],'.'
        inc     di
        and     v_tmp+6,0FFFh
        mov     cx,10
fq2:    call    digit
        add     al,'0'
        mov     [di],al
        inc     di
        loop    fq2
        pop     cx
        pop     ax
        ret
fmtq    ENDP

; Breite des Bildes (640 * Schritt) als d.dddE-nn nach DI
fmtw    PROC    NEAR
        push    ax
        push    bx
        push    cx
        push    dx
        push    si
        push    di
        mov     si,offset v_dq
        mov     cx,640
        call    qmul16
        mov     si,offset q_r
        mov     di,offset v_tmp
        call    qcopy
        pop     di
        mov     ax,v_tmp+6
        mov     cl,12
        shr     ax,cl
        mov     DIGB,al                 ; Stelle vor dem Komma
        and     v_tmp+6,0FFFh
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
        pop     dx
        pop     cx
        pop     bx
        pop     ax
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
        push    bx
        mov     si,offset v_x0q         ; Mitte = Rand + 320 bzw. - 192 Schritte
        mov     di,offset v_cq
        call    qcopy
        mov     si,offset v_dq
        mov     cx,320
        call    qmul16
        call    qadd
        mov     di,offset LINEA
        call    blank80
        mov     si,offset T_X
        call    copys
        mov     si,offset v_cq
        call    fmtq
        push    di
        mov     si,offset v_y0q
        mov     di,offset v_cq
        call    qcopy
        mov     si,offset v_dq
        mov     cx,192
        call    qmul16
        call    qsub
        pop     di
        mov     si,offset T_Y
        call    copys
        mov     si,offset v_cq
        call    fmtq
        mov     si,offset T_B
        call    copys
        call    fmtw
        mov     si,offset T_IT
        call    copys
        mov     ax,v_maxit
        xor     dx,dx
        call    putdec
        mov     bl,v_kern
        xor     bh,bh
        shl     bx,1
        mov     si,KTXT[bx]
        call    copys
        mov     si,offset LINEA
        mov     dx,0
        call    drawline
        pop     bx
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
        mov     ax,v_tdur               ; Sekunden
        mov     dx,v_tdur+2
        mov     bx,100
        call    ddiv16
        call    putdec
        mov     byte ptr [di],'.'
        mov     ax,cx                   ; Hundertstel
        mov     bl,10
        div     bl
        add     ax,3030h
        mov     [di+1],al
        mov     [di+2],ah
        add     di,3
        mov     si,offset T_SEK
        call    copys
        mov     bx,v_tdur               ; Iterationen / (1/100 s) = kIt/s * 10
        mov     cx,v_tdur+2
        mov     ax,bx
        or      ax,cx
        jnz     sd1
        inc     bx
sd1:    mov     ax,v_itot
        mov     dx,v_itot+2
        call    udiv32
        mov     bx,10
        call    ddiv16
        call    putdec
        mov     byte ptr [di],'.'
        add     cl,'0'
        mov     [di+1],cl
        add     di,2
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
