# Static Tcl 8.0.4, Tk 8.0.4 (Win32 GDI), and BLT 2.4 for x64 MinGW-w64.
# Invoked by nix/rebuild/build.sh when MMI_OS=windows. Does not download
# anything and does not produce an installer.

UTILS ?=
CC ?= clang
CFLAGS ?= -O2 -std=gnu89 -fcommon
# build.sh exports AR="ar -D rc" for the Unix archives. A plain ar is
# what the recipes below expect.
override AR := ar
OBJ ?= $(UTILS)/o-win
LIBDIR ?= $(UTILS)/lib.x86_64-windows
BINDIR ?= $(UTILS)/bin.x86_64-windows

TCL := $(UTILS)/tcltk/tcl8.0.4
TK := $(UTILS)/tcltk/tk8.0.4
BLT := $(UTILS)/blt2.4g.i486-linux2.2

WINLIBS := -lgdi32 -lcomdlg32 -lcomctl32 -lshell32 -lole32 -loleaut32 \
	-luuid -limm32 -ladvapi32 -luser32 -lkernel32 -lws2_32

# Do not put $(TCL)/compat on the include path: its 1990s stdlib.h,
# string.h and float.h shadow the MinGW-w64 system headers and conflict
# with malloc.h (NO_STDLIB_H/NO_STRING_H are not defined for Windows).
TCL_CFLAGS := $(CFLAGS) -DSTATIC_BUILD -DBUILD_tcl -D__WIN32__ -DWIN32 -D_WIN32 \
	-I$(TCL)/generic -I$(TCL)/win \
	-Dstricmp=_stricmp -Dstrnicmp=_strnicmp

# tk.h includes X11/Xlib.h before tkWinPort.h can include windows.h.
# Force windows.h first so X11's Status/ControlMask macros do not break
# MinGW-w64's own headers. $(TK)/bitmaps provides the predefined *.bmp files.
TK_CFLAGS := $(CFLAGS) -DSTATIC_BUILD -DBUILD_tk -D__WIN32__ -DWIN32 -D_WIN32 \
	-DWIN32_LEAN_AND_MEAN=1 -DOEMRESOURCE -include windows.h \
	-I$(TK)/generic -I$(TK)/win -I$(TK)/xlib -I$(TK)/unix -I$(TK)/bitmaps \
	-I$(TCL)/generic -I$(TCL)/win \
	-Dstricmp=_stricmp -Dstrnicmp=_strnicmp

BLT_CFLAGS := $(CFLAGS) -DSTATIC_BUILD -DWIN32 -D__WIN32__ -D_WIN32 \
	-DWIN32_LEAN_AND_MEAN=1 -DOEMRESOURCE -include windows.h \
	-I$(BLT)/src -I$(BLT) \
	-I$(TCL)/generic -I$(TCL)/win \
	-I$(TK)/generic -I$(TK)/win -I$(TK)/xlib \
	-Dstricmp=_stricmp -Dstrnicmp=_strnicmp

TCL_LIB_SRCS := \
	generic/panic.c generic/regexp.c compat/strftime.c \
	generic/tclAlloc.c generic/tclAsync.c generic/tclBasic.c \
	generic/tclBinary.c generic/tclCkalloc.c generic/tclClock.c \
	generic/tclCmdAH.c generic/tclCmdIL.c generic/tclCmdMZ.c \
	generic/tclCompExpr.c generic/tclCompile.c generic/tclDate.c \
	generic/tclEnv.c generic/tclEvent.c generic/tclExecute.c \
	generic/tclFCmd.c generic/tclFileName.c generic/tclGet.c \
	generic/tclHash.c generic/tclHistory.c generic/tclIndexObj.c \
	generic/tclInterp.c generic/tclIO.c generic/tclIOCmd.c \
	generic/tclIOSock.c generic/tclIOUtil.c generic/tclLink.c \
	generic/tclListObj.c generic/tclLoad.c generic/tclMain.c \
	generic/tclNamesp.c generic/tclNotify.c generic/tclObj.c \
	generic/tclParse.c generic/tclPipe.c generic/tclPkg.c \
	generic/tclPosixStr.c generic/tclPreserve.c generic/tclResolve.c \
	generic/tclProc.c generic/tclStringObj.c generic/tclTimer.c \
	generic/tclUtil.c generic/tclVar.c \
	win/tclWin32Dll.c win/tclWinChan.c win/tclWinError.c \
	win/tclWinFCmd.c win/tclWinFile.c win/tclWinInit.c \
	win/tclWinLoad.c win/tclWinMtherr.c win/tclWinNotify.c \
	win/tclWinPipe.c win/tclWinSock.c win/tclWinTime.c

TK_LIB_SRCS := \
	generic/tk3d.c generic/tkArgv.c generic/tkAtom.c generic/tkBind.c \
	generic/tkBitmap.c generic/tkButton.c generic/tkCanvArc.c \
	generic/tkCanvBmap.c generic/tkCanvImg.c generic/tkCanvLine.c \
	generic/tkCanvPoly.c generic/tkCanvPs.c generic/tkCanvText.c \
	generic/tkCanvUtil.c generic/tkCanvWind.c generic/tkCanvas.c \
	generic/tkClipboard.c generic/tkCmds.c generic/tkColor.c \
	generic/tkConfig.c generic/tkConsole.c generic/tkCursor.c \
	generic/tkEntry.c generic/tkError.c generic/tkEvent.c \
	generic/tkFileFilter.c generic/tkFocus.c generic/tkFont.c \
	generic/tkFrame.c generic/tkGC.c generic/tkGeometry.c \
	generic/tkGet.c generic/tkGrab.c generic/tkGrid.c generic/tkImage.c \
	generic/tkImgBmap.c generic/tkImgGIF.c generic/tkImgPPM.c \
	generic/tkImgPhoto.c generic/tkImgUtil.c generic/tkListbox.c \
	generic/tkMacWinMenu.c generic/tkMain.c generic/tkMenu.c \
	generic/tkMenubutton.c generic/tkMenuDraw.c generic/tkMessage.c \
	generic/tkOption.c generic/tkPack.c generic/tkPlace.c \
	generic/tkPointer.c generic/tkRectOval.c generic/tkScale.c \
	generic/tkScrollbar.c generic/tkSelect.c generic/tkText.c \
	generic/tkTextBTree.c generic/tkTextDisp.c generic/tkTextImage.c \
	generic/tkTextIndex.c generic/tkTextMark.c generic/tkTextTag.c \
	generic/tkTextWind.c generic/tkTrig.c generic/tkUtil.c \
	generic/tkVisual.c generic/tkWindow.c \
	unix/tkUnixMenubu.c unix/tkUnixScale.c \
	xlib/xcolors.c xlib/xdraw.c xlib/xgc.c xlib/ximage.c xlib/xutil.c \
	win/tkWin3d.c win/tkWin32Dll.c win/tkWinButton.c \
	win/tkWinClipboard.c win/tkWinColor.c win/tkWinCursor.c \
	win/tkWinDialog.c win/tkWinDraw.c win/tkWinEmbed.c \
	win/tkWinFont.c win/tkWinImage.c win/tkWinInit.c win/tkWinKey.c \
	win/tkWinMenu.c win/tkWinPixmap.c win/tkWinPointer.c \
	win/tkWinRegion.c win/tkWinScrlbr.c win/tkWinSend.c \
	win/tkWinWindow.c win/tkWinWm.c win/tkWinX.c win/tkWinXlibGap.c \
	win/stubs.c

BLT_SRCS := \
	bltGraph.c bltGrAxis.c bltGrBar.c bltGrElem.c bltGrGrid.c \
	bltGrHairs.c bltGrLegd.c bltGrLine.c bltGrMarker.c bltGrMisc.c \
	bltGrPen.c bltGrPs.c bltBeep.c bltBgexec.c bltBitmap.c bltBusy.c \
	bltContainer.c bltCutbuffer.c bltDebug.c bltDnd.c bltHier.c \
	bltHtext.c bltSpline.c bltTable.c bltTabset.c bltVector.c \
	bltWatch.c bltWinop.c bltCanvEps.c bltInit.c bltBind.c bltColor.c \
	bltConfig.c bltImage.c bltInput.c bltList.c bltNsUtil.c bltParse.c \
	bltPs.c bltText.c bltTile.c bltWinPipe.c bltWinUtil.c bltWinPrnt.c \
	bltUtil.c tkButton.c tkFrame.c tkScrollbar.c pure_api.c

.PHONY: tcl tk blt

tcl: $(LIBDIR)/libtcl8.0.a $(BINDIR)/tclsh.exe $(BINDIR)/tclsh

tk: $(LIBDIR)/libtk8.0.a $(BINDIR)/wish.exe $(BINDIR)/wish

blt: $(BLT)/src/libBLT.a

$(LIBDIR)/libtcl8.0.a: $(addprefix $(TCL)/,$(TCL_LIB_SRCS))
	mkdir -p $(OBJ)/tcl $(LIBDIR)
	rm -f $(OBJ)/tcl/*.o
	set -e; for s in $(TCL_LIB_SRCS); do \
	  base=$$(basename $$s .c); \
	  $(CC) $(TCL_CFLAGS) -c $(TCL)/$$s -o $(OBJ)/tcl/$$base.o; \
	done
	rm -f $@
	$(AR) rcs $@ $(OBJ)/tcl/*.o

$(BINDIR)/tclsh.exe: $(LIBDIR)/libtcl8.0.a $(TCL)/win/tclAppInit.c
	mkdir -p $(BINDIR)
	$(CC) $(TCL_CFLAGS) -o $@ $(TCL)/win/tclAppInit.c $(LIBDIR)/libtcl8.0.a \
		$(WINLIBS) -static-libgcc

$(BINDIR)/tclsh: $(BINDIR)/tclsh.exe
	cp -f $< $@

$(LIBDIR)/libtk8.0.a: $(LIBDIR)/libtcl8.0.a $(addprefix $(TK)/,$(TK_LIB_SRCS))
	mkdir -p $(OBJ)/tk $(LIBDIR)
	rm -f $(OBJ)/tk/*.o
	set -e; for s in $(TK_LIB_SRCS); do \
	  base=$$(basename $$s .c); \
	  $(CC) $(TK_CFLAGS) -c $(TK)/$$s -o $(OBJ)/tk/$$base.o; \
	done
	rm -f $@
	$(AR) rcs $@ $(OBJ)/tk/*.o

$(BINDIR)/wish.exe: $(LIBDIR)/libtk8.0.a $(TK)/win/winMain.c
	mkdir -p $(BINDIR)
	$(CC) $(TK_CFLAGS) -mwindows -static-libgcc -o $@ $(TK)/win/winMain.c \
		$(LIBDIR)/libtk8.0.a $(LIBDIR)/libtcl8.0.a $(WINLIBS)

$(BINDIR)/wish: $(BINDIR)/wish.exe
	cp -f $< $@

$(BLT)/src/libBLT.a: $(addprefix $(BLT)/src/,$(BLT_SRCS))
	mkdir -p $(OBJ)/blt
	rm -f $(OBJ)/blt/*.o
	set -e; for s in $(BLT_SRCS); do \
	  $(CC) $(BLT_CFLAGS) -c $(BLT)/src/$$s -o $(OBJ)/blt/$$(basename $$s .c).o; \
	done
	rm -f $@
	$(AR) rcs $@ $(OBJ)/blt/*.o
