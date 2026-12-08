# DMVMAND

*Deutsch weiter unten.*

## English

**DMVMAND 0.1** is a Mandelbrot explorer for the DMV with the **K386**, the fictional 386SX processor card on the K235 footprint ([rfka01/dmv_hardware, `K386/`](https://github.com/rfka01/dmv_hardware/tree/main/K386)). The K386 exists only in the MAME fork [rfka01/mame](https://github.com/rfka01/mame) (`-slot7a k386`). **Status: tested in the test bench (`dmvgraf/tools/pruefdos.py`), not yet in MAME.** On an 8088 or V20 DMVMAND says it needs a 386 and exits.

- 640 × 384 points through the µPD7220, a 4 × 4 preview first, then every point; any key interrupts.
- 32-bit fixed point 4.28 with `imul`/`shrd`; points in the main cardioid and the period-2 bulb are recognised before iterating. When the image gets narrower than about 1.5E-04, the 387 takes over in double precision (if fitted) down to about 3.6E-11.
- The view is kept in 64-bit fixed point 4.60 (left edge, top edge, step per point); the 4.28 values are its upper 32 bits.
- Status lines: centre, image width, iterations, which unit computes, time and thousand iterations per second.
- Colour and mono DMV.

| Key | |
|---|---|
| arrows (CTRL: farther), also ^H ^J ^K ^L and 4 2 8 6 | show and move the box |
| `+` / `-` | smaller / larger box |
| Enter | show the box, then zoom into it |
| space | show / hide the box |
| `Z` | back (16 views remembered), then twice as large |
| `I` | iterations 64 … 2048 |
| `F` | 387 on / off |
| `R` | start view |
| `W` | compute again |
| `H` | key help in the status line |
| Esc | quit |

Files: `DMVMAND.ASM` and `MVAR.INC` the program, `GDCLIB.INC`, `GDCTAB.INC`, `FONT.INC`, `MONOPAT.INC`, `SINTAB.INC` the GDC routines shared with DMVDEMO and DMVRACE, `DMVMAND.TXT` the description (German), `BUILD.BAT` builds `DMVMAND.COM` with MASM 5.10; `tools/mkgoodies.py` builds it with JWasm and puts it on `GOODIES.IMG`.

## Deutsch

**DMVMAND 0.1** ist ein Mandelbrot-Explorer für die DMV mit der **K386**, der fiktiven 386SX-Karte im Format der K235 ([rfka01/dmv_hardware, `K386/`](https://github.com/rfka01/dmv_hardware/tree/main/K386)). Die K386 gibt es nur im MAME-Fork [rfka01/mame](https://github.com/rfka01/mame) (`-slot7a k386`). **Stand: im Prüfstand getestet (`dmvgraf/tools/pruefdos.py`), in MAME noch nicht.** Auf einem 8088 oder V20 meldet DMVMAND, dass es einen 386 braucht, und endet.

- 640 × 384 Punkte über den µPD7220, zuerst eine Vorschau in 4 × 4, dann jeder Punkt; jede Taste unterbricht.
- 32-Bit-Festkomma 4.28 mit `imul`/`shrd`; Punkte in der Hauptkardioide und im Kreis um −1 werden vorher erkannt. Wird das Bild schmaler als etwa 1,5E-04, rechnet der 387 in doppelter Genauigkeit weiter (wenn einer steckt), bis etwa 3,6E-11.
- Der Ausschnitt steht in 64-Bit-Festkomma 4.60 (linker Rand, oberer Rand, Schritt je Punkt); die 4.28-Werte sind dessen obere 32 Bit.
- Statuszeilen: Mitte, Bildbreite, Iterationen, Rechenwerk, Dauer und tausend Iterationen je Sekunde.
- Farb- und Mono-DMV.

Tasten: siehe Tabelle oben und `DMVMAND.TXT`.

Dateien: `DMVMAND.ASM` und `MVAR.INC` das Programm, `GDCLIB.INC`, `GDCTAB.INC`, `FONT.INC`, `MONOPAT.INC`, `SINTAB.INC` die GDC-Routinen wie in DMVDEMO und DMVRACE, `DMVMAND.TXT` die Beschreibung, `BUILD.BAT` baut `DMVMAND.COM` mit MASM 5.10; `tools/mkgoodies.py` baut es mit JWasm und legt es auf `GOODIES.IMG`.

---

Code: Claude (Anthropic) · Idee und Prompts / idea and prompts: rfka01 · MIT License
