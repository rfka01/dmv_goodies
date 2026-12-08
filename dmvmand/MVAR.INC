; MVAR.INC - Variablen von DMVMAND
; (der Teil, den GDCLIB.INC braucht, wie in GDCVAR.INC von DMVDEMO)

        EVEN
v_vbase dw      0
v_lpat  dw      0FFFFh
v_fx    dw      0
v_fy    dw      0
v_faddr dw      0
v_fn    dw      0
v_pram  dw      0
v_x0    dw      0
v_y0    dw      0
v_x1    dw      0
v_y1    dw      0
v_w     dw      0
v_h     dw      0
v_cx    dw      0
v_cy    dw      0
v_r     dw      0
v_tx    dw      0
v_ty    dw      0
v_tz    dw      1
v_sho   dw      1
v_patp  dw      offset PSOLID
v_hcnt  dw      0
v_npl   dw      3
v_frame dw      0
v_seed  dw      1234h
FIGP    db      0               ; FIGP bis FDM liegen am Stueck (FIGS-Parameter)
FDC     dw      0
FD      dw      0
FD2     dw      0
FD1     dw      0
FDM     dw      0
v_fdot  db      0
v_fcmd  db      0
v_fcmdm db      0
v_col   db      7
v_dmode db      0
v_dsave db      0
v_fmode db      0
v_ca    db      0
v_cb    db      0
v_shc   db      0
v_hcol  db      0
v_mono  db      0
v_key   db      0
v_zd    db      0
v_zg    db      0
AREA    db      8 dup (0)
PBUF    db      8 dup (0)

; ---- DMVMAND ----
        EVEN
; Ausschnitt in Festkomma 4.60 (64 Bit mit Vorzeichen): linker Rand,
; oberer Rand (Imaginaerteil, nach unten kleiner), Schritt je Bildpunkt
v_x0q   dd      0, 0
v_y0q   dd      0, 0
v_dq    dd      0, 0
; frueher gezeigte Ausschnitte (Z geht zurueck)
HIST    dd      NHIST*6 dup (0)
v_hn    dw      0
; je Bildpunkt
v_crq   dd      0, 0            ; Realteil 4.60, laeuft je Punkt weiter
v_ciq   dd      0, 0            ; Imaginaerteil 4.60
v_sq    dd      0, 0            ; Schritt je Probe (Schritt * Block)
v_cr    dd      0               ; dasselbe als 4.28 (obere 32 Bit)
v_ci    dd      0
v_itot  dd      0               ; Iterationen seit Beginn des Bildes
v_t0    dd      0               ; Startzeit in 1/100 s
v_tdur  dd      0               ; Dauer in 1/100 s
v_tmp   dd      0, 0
v_cq    dd      0, 0            ; Mitte des Ausschnitts (Anzeige)
v_nd    dd      0, 0            ; neuer Schritt beim Hineinzoomen
v_maxit dw      128
v_row   dw      0
v_blk   dw      4
v_bx    dw      0               ; Kasten: links, oben (Bildzeilen), Groesse
v_by    dw      0
v_bi    dw      6               ; Index in BWTAB
v_bw    dw      0
v_bh    dw      0
v_fcw   dw      0
v_box   db      0               ; 1 = Kasten steht auf dem Schirm
v_fpu   db      0               ; 1 = 387 gefunden
v_use87 db      0               ; 1 = mit dem 387 rechnen
v_k386  db      0               ; 1 = Kennung K386FW bei F000:0000
v_done  db      0               ; 1 = Bild vollstaendig
v_pend  db      0               ; vorgelesene Taste (0 = keine)
v_poll  db      0
        EVEN
ROWC    db      640 dup (0)     ; Farbe je Bildpunkt einer Zeile
RG      dw      40 dup (0)      ; Ebenen der Zeile
RR      dw      40 dup (0)
RB      dw      40 dup (0)
        db      0               ; DIGB[-1] fuer den Rundungsuebertrag
DIGB    db      24 dup (0)      ; Ziffern fuer die Breite
LINEA   db      80 dup (' '), 0 ; Statuszeile oben
LINEB   db      80 dup (' '), 0 ; Statuszeile unten
