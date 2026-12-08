# DMVMAND

*Deutsch weiter unten.*

## English

**DMVMAND 0.2** is a Mandelbrot explorer for the DMV with an 8088 (K230), a V20 (K235) or the **K386**, the fictional 386SX processor card on the K235 footprint ([rfka01/dmv_hardware, `K386/`](https://github.com/rfka01/dmv_hardware/tree/main/K386)). The K386 exists only in the MAME fork [rfka01/mame](https://github.com/rfka01/mame) (`-slot7a k386`). **Status: tested in the test bench (`dmvgraf/tools/pruefdos.py`), not yet in MAME.**

- 640 × 384 points through the µPD7220, a 4 × 4 preview first, then every point; any key interrupts.
- 386: 32-bit fixed point 4.28 with `imul`/`shrd`. When the image gets narrower than about 1.5E-04, the 387 takes over in double precision (if fitted) down to about 3.6E-11.
- 8088 and V20: images at least about 0.31 wide in 16-bit fixed point 4.12 (three multiplications per iteration), finer ones in 4.28 built from 16-bit multiplications (ten per iteration), which gives exactly the same points as the 386 down to about 1.5E-04. `F` switches between 16 and 32 bit. A key interrupts after at most 16 points.
- Points in the main cardioid and the period-2 bulb are recognised before iterating.
- Everything except the 386 and 387 kernels is 8086 code.
- The view is kept in 64-bit fixed point 4.60 (left edge, top edge, step per point); the 4.28 values are its upper 32 bits.
- Status lines: centre, image width, iterations, which kernel computes (386, 387, 16 Bit, 32 Bit), time and thousand iterations per second, for comparing K230, K235 and K386.
- Colour and mono DMV.

| Key | |
|---|---|
| arrows (CTRL: farther), also ^H ^J ^K ^L and 4 2 8 6 | show and move the box |
| `+` / `-` | smaller / larger box |
| Enter | show the box, then zoom into it |
| space | show / hide the box |
| `Z` | back (16 views remembered), then twice as large |
| `I` | iterations 64 … 2048 |
| `F` | 386: 387 on / off; 8088/V20: 16 / 32 bit |
| `R` | start view |
| `W` | compute again |
| `H` | key help in the status line |
| Esc | quit |

Files: `DMVMAND.ASM` and `MVAR.INC` the program, `GDCLIB.INC`, `GDCTAB.INC`, `FONT.INC`, `MONOPAT.INC`, `SINTAB.INC` the GDC routines shared with DMVDEMO and DMVRACE, `DMVMAND.TXT` the description (German), `BUILD.BAT` builds `DMVMAND.COM` with MASM 5.10; `tools/mkgoodies.py` builds it with JWasm and puts it on `GOODIES.IMG`. `-DFORCE16` makes it use the 8086 kernels on a 386 too (for the test bench).

## Deutsch

**DMVMAND 0.2** ist ein Mandelbrot-Explorer für die DMV mit 8088 (K230), V20 (K235) oder der **K386**, der fiktiven 386SX-Karte im Format der K235 ([rfka01/dmv_hardware, `K386/`](https://github.com/rfka01/dmv_hardware/tree/main/K386)). Die K386 gibt es nur im MAME-Fork [rfka01/mame](https://github.com/rfka01/mame) (`-slot7a k386`). **Stand: im Prüfstand getestet (`dmvgraf/tools/pruefdos.py`), in MAME noch nicht.**

- 640 × 384 Punkte über den µPD7220, zuerst eine Vorschau in 4 × 4, dann jeder Punkt; jede Taste unterbricht.
- 386: 32-Bit-Festkomma 4.28 mit `imul`/`shrd`. Wird das Bild schmaler als etwa 1,5E-04, rechnet der 387 in doppelter Genauigkeit weiter (wenn einer steckt), bis etwa 3,6E-11.
- 8088 und V20: Bilder ab etwa 0,31 Breite in 16-Bit-Festkomma 4.12 (drei Multiplikationen je Iteration), feinere in 4.28 aus 16-Bit-Multiplikationen (zehn je Iteration); das ergibt genau dieselben Punkte wie der 386, bis etwa 1,5E-04. `F` schaltet zwischen 16 und 32 Bit um. Eine Taste unterbricht nach höchstens 16 Punkten.
- Punkte in der Hauptkardioide und im Kreis um −1 werden vorher erkannt.
- Außer den Kernen für 386 und 387 ist alles 8086-Code.
- Der Ausschnitt steht in 64-Bit-Festkomma 4.60 (linker Rand, oberer Rand, Schritt je Punkt); die 4.28-Werte sind dessen obere 32 Bit.
- Statuszeilen: Mitte, Bildbreite, Iterationen, Rechenwerk (386, 387, 16 Bit, 32 Bit), Dauer und tausend Iterationen je Sekunde, zum Vergleich von K230, K235 und K386.
- Farb- und Mono-DMV.

Tasten: siehe Tabelle oben und `DMVMAND.TXT`.

Dateien: `DMVMAND.ASM` und `MVAR.INC` das Programm, `GDCLIB.INC`, `GDCTAB.INC`, `FONT.INC`, `MONOPAT.INC`, `SINTAB.INC` die GDC-Routinen wie in DMVDEMO und DMVRACE, `DMVMAND.TXT` die Beschreibung, `BUILD.BAT` baut `DMVMAND.COM` mit MASM 5.10; `tools/mkgoodies.py` baut es mit JWasm und legt es auf `GOODIES.IMG`. Mit `-DFORCE16` nimmt es auch auf dem 386 die 8086-Kerne (für den Prüfstand).

---

Code: Claude (Anthropic) · Idee und Prompts / idea and prompts: rfka01 · MIT License
