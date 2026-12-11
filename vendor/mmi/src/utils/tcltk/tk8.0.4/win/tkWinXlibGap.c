/*
 * Xlib entry points that MAX, SUE, and BLT call directly and that
 * Tk 8.0.4's Win32 port does not define. Drawing goes through the
 * existing Tk GDI helpers (Tk_GetPixmap, TkPutImage, XDrawLine).
 * Compiled only into the Windows Tk library.
 */

#include "tkWinInt.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MMI_FONT_MAX 64

typedef struct MmiWinFont {
    XFontStruct fs;
    HFONT hfont;
} MmiWinFont;

static MmiWinFont *mmiFonts[MMI_FONT_MAX];
static int mmiFontCount;
static XIOErrorHandler mmiIoHandler;

static int
mmiXlfdPixels(name)
    const char *name;
{
    const char *p;
    int n;

    n = 12;
    if (name == NULL) {
	return n;
    }
    for (p = name; *p != '\0'; p++) {
	if (p[0] == '-' && p[1] == '-' && p[2] >= '0' && p[2] <= '9') {
	    n = atoi(p + 2);
	    break;
	}
    }
    if (n < 6) {
	n = 6;
    }
    if (n > 72) {
	n = 72;
    }
    return n;
}

static HFONT
mmiFontHandle(fid)
    Font fid;
{
    if (fid == 0 || fid > (Font) mmiFontCount) {
	return NULL;
    }
    return mmiFonts[fid - 1]->hfont;
}

static void
mmiSelectFont(dc, gc)
    HDC dc;
    GC gc;
{
    HFONT hf;

    hf = mmiFontHandle(gc->font);
    if (hf != NULL) {
	SelectObject(dc, hf);
    }
    SetTextAlign(dc, TA_LEFT | TA_BASELINE);
    SetTextColor(dc, (COLORREF) (gc->foreground & 0x00ffffff));
}

Pixmap
XCreatePixmap(display, d, width, height, depth)
    Display *display;
    Drawable d;
    unsigned int width;
    unsigned int height;
    unsigned int depth;
{
    return Tk_GetPixmap(display, d, (int) width, (int) height, (int) depth);
}

void
XFreePixmap(display, pixmap)
    Display *display;
    Pixmap pixmap;
{
    Tk_FreePixmap(display, pixmap);
}

XFontStruct *
XLoadQueryFont(display, name)
    Display *display;
    _Xconst char *name;
{
    MmiWinFont *font;
    HDC dc;
    TEXTMETRIC tm;
    HFONT old;
    int pixels;
    int weight;
    const char *face;

    display->request++;
    if (mmiFontCount >= MMI_FONT_MAX) {
	return NULL;
    }
    pixels = mmiXlfdPixels(name);
    weight = FW_NORMAL;
    face = "Arial";
    if (name != NULL) {
	if (strstr(name, "bold") != NULL || strstr(name, "Bold") != NULL) {
	    weight = FW_BOLD;
	}
	if (strstr(name, "courier") != NULL || strstr(name, "fixed") != NULL
		|| strstr(name, "Courier") != NULL) {
	    face = "Courier New";
	}
    }
    font = (MmiWinFont *) ckalloc(sizeof(MmiWinFont));
    memset(font, 0, sizeof(MmiWinFont));
    font->hfont = CreateFontA(-pixels, 0, 0, 0, weight, FALSE, FALSE, FALSE,
	    ANSI_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
	    DEFAULT_QUALITY, DEFAULT_PITCH | FF_DONTCARE, face);
    if (font->hfont == NULL) {
	ckfree((char *) font);
	return NULL;
    }
    dc = GetDC(NULL);
    old = SelectObject(dc, font->hfont);
    GetTextMetricsA(dc, &tm);
    SelectObject(dc, old);
    ReleaseDC(NULL, dc);
    font->fs.fid = (Font) (mmiFontCount + 1);
    font->fs.ascent = tm.tmAscent;
    font->fs.descent = tm.tmDescent;
    font->fs.max_bounds.width = tm.tmMaxCharWidth;
    font->fs.max_bounds.ascent = tm.tmAscent;
    font->fs.max_bounds.descent = tm.tmDescent;
    mmiFonts[mmiFontCount] = font;
    mmiFontCount++;
    return &font->fs;
}

void
XTextExtents(font, string, nchars, direction, ascent, descent, overall)
    XFontStruct *font;
    _Xconst char *string;
    int nchars;
    int *direction;
    int *ascent;
    int *descent;
    XCharStruct *overall;
{
    MmiWinFont *mf;
    HDC dc;
    HFONT old;
    SIZE size;

    mf = (MmiWinFont *) font;
    memset(overall, 0, sizeof(XCharStruct));
    *direction = FontLeftToRight;
    *ascent = font->ascent;
    *descent = font->descent;
    if (nchars <= 0 || mf->hfont == NULL) {
	return;
    }
    dc = GetDC(NULL);
    old = SelectObject(dc, mf->hfont);
    GetTextExtentPoint32A(dc, string, nchars, &size);
    SelectObject(dc, old);
    ReleaseDC(NULL, dc);
    overall->width = size.cx;
    overall->ascent = font->ascent;
    overall->descent = font->descent;
}

static void
mmiDrawText(display, d, gc, x, y, string, length, opaque)
    Display *display;
    Drawable d;
    GC gc;
    int x;
    int y;
    _Xconst char *string;
    int length;
    int opaque;
{
    HDC dc;
    TkWinDCState state;

    if (d == None || length <= 0) {
	return;
    }
    display->request++;
    dc = TkWinGetDrawableDC(display, d, &state);
    SetROP2(dc, tkpWinRopModes[gc->function]);
    mmiSelectFont(dc, gc);
    if (opaque) {
	SetBkMode(dc, OPAQUE);
	SetBkColor(dc, (COLORREF) (gc->background & 0x00ffffff));
    } else {
	SetBkMode(dc, TRANSPARENT);
    }
    TextOutA(dc, x, y, string, length);
    TkWinReleaseDrawableDC(d, dc, &state);
}

void
XDrawString(display, d, gc, x, y, string, length)
    Display *display;
    Drawable d;
    GC gc;
    int x;
    int y;
    _Xconst char *string;
    int length;
{
    mmiDrawText(display, d, gc, x, y, string, length, 0);
}

void
XDrawImageString(display, d, gc, x, y, string, length)
    Display *display;
    Drawable d;
    GC gc;
    int x;
    int y;
    _Xconst char *string;
    int length;
{
    mmiDrawText(display, d, gc, x, y, string, length, 1);
}

void
XDrawPoint(display, d, gc, x, y)
    Display *display;
    Drawable d;
    GC gc;
    int x;
    int y;
{
    XFillRectangle(display, d, gc, x, y, 1, 1);
}

void
XDrawSegments(display, d, gc, segments, nsegments)
    Display *display;
    Drawable d;
    GC gc;
    XSegment *segments;
    int nsegments;
{
    int i;

    for (i = 0; i < nsegments; i++) {
	XDrawLine(display, d, gc, segments[i].x1, segments[i].y1,
		segments[i].x2, segments[i].y2);
    }
}

void
XPutImage(display, d, gc, image, src_x, src_y, dest_x, dest_y, width, height)
    Display *display;
    Drawable d;
    GC gc;
    XImage *image;
    int src_x;
    int src_y;
    int dest_x;
    int dest_y;
    unsigned int width;
    unsigned int height;
{
    TkPutImage(NULL, 0, display, d, gc, image, src_x, src_y, dest_x, dest_y,
	    width, height);
}

void
XSetDashes(display, gc, dash_offset, dash_list, n)
    Display *display;
    GC gc;
    int dash_offset;
    _Xconst char *dash_list;
    int n;
{
    display->request++;
    gc->dash_offset = dash_offset;
    if (n > 0 && dash_list != NULL) {
	gc->dashes = dash_list[0];
    }
}

void
XSetPlaneMask(display, gc, plane_mask)
    Display *display;
    GC gc;
    unsigned long plane_mask;
{
    display->request++;
    gc->plane_mask = plane_mask;
}

void
XSetGraphicsExposures(display, gc, graphics_exposures)
    Display *display;
    GC gc;
    Bool graphics_exposures;
{
    display->request++;
    gc->graphics_exposures = graphics_exposures;
}

void
XSetClipRectangles(display, gc, clip_x_origin, clip_y_origin, rectangles, n,
	ordering)
    Display *display;
    GC gc;
    int clip_x_origin;
    int clip_y_origin;
    XRectangle *rectangles;
    int n;
    int ordering;
{
    HRGN region;
    HRGN one;
    int i;

    (void) ordering;
    display->request++;
    gc->clip_x_origin = clip_x_origin;
    gc->clip_y_origin = clip_y_origin;
    if (n <= 0) {
	TkSetRegion(display, gc, None);
	return;
    }
    region = CreateRectRgn(0, 0, 0, 0);
    for (i = 0; i < n; i++) {
	one = CreateRectRgn(clip_x_origin + rectangles[i].x,
		clip_y_origin + rectangles[i].y,
		clip_x_origin + rectangles[i].x + (int) rectangles[i].width,
		clip_y_origin + rectangles[i].y + (int) rectangles[i].height);
	CombineRgn(region, region, one, RGN_OR);
	DeleteObject(one);
    }
    TkSetRegion(display, gc, (TkRegion) region);
}

Status
XGetGCValues(display, gc, valuemask, values_return)
    Display *display;
    GC gc;
    unsigned long valuemask;
    XGCValues *values_return;
{
    (void) valuemask;
    display->request++;
    *values_return = *gc;
    return 1;
}

KeySym
XLookupKeysym(key_event, index)
    XKeyEvent *key_event;
    int index;
{
    return XKeycodeToKeysym(key_event->display, key_event->keycode, index);
}

Bool
XCheckIfEvent(display, event_return, predicate, arg)
    Display *display;
    XEvent *event_return;
    Bool (*predicate)(Display *dpy, XEvent *event, XPointer client);
    XPointer arg;
{
    (void) event_return;
    (void) predicate;
    (void) arg;
    display->request++;
    return False;
}

void
XWarpPointer(display, src_w, dest_w, src_x, src_y, src_width, src_height,
	dest_x, dest_y)
    Display *display;
    Window src_w;
    Window dest_w;
    int src_x;
    int src_y;
    unsigned int src_width;
    unsigned int src_height;
    int dest_x;
    int dest_y;
{
    TkWinDrawable *twdPtr;
    POINT pt;

    (void) src_w;
    (void) src_x;
    (void) src_y;
    (void) src_width;
    (void) src_height;
    display->request++;
    twdPtr = (TkWinDrawable *) dest_w;
    if (twdPtr == NULL || twdPtr->type != TWD_WINDOW
	    || twdPtr->window.handle == NULL) {
	SetCursorPos(dest_x, dest_y);
	return;
    }
    pt.x = dest_x;
    pt.y = dest_y;
    ClientToScreen(twdPtr->window.handle, &pt);
    SetCursorPos(pt.x, pt.y);
}

void
XGetErrorText(display, code, buffer_return, length)
    Display *display;
    int code;
    char *buffer_return;
    int length;
{
    char tmp[64];
    int n;

    (void) display;
    sprintf(tmp, "X error %d", code);
    n = (int) strlen(tmp);
    if (length <= 0) {
	return;
    }
    if (n >= length) {
	n = length - 1;
    }
    memcpy(buffer_return, tmp, (size_t) n);
    buffer_return[n] = '\0';
}

XIOErrorHandler
XSetIOErrorHandler(handler)
    XIOErrorHandler handler;
{
    XIOErrorHandler prev;

    prev = mmiIoHandler;
    mmiIoHandler = handler;
    return prev;
}

char **
XGetFontPath(display, npaths_return)
    Display *display;
    int *npaths_return;
{
    char **paths;

    display->request++;
    paths = (char **) ckalloc(sizeof(char *));
    paths[0] = (char *) ckalloc(32);
    strcpy(paths[0], "C:/Windows/Fonts");
    *npaths_return = 1;
    return paths;
}

void
XSetFontPath(display, directories, ndirs)
    Display *display;
    char **directories;
    int ndirs;
{
    (void) directories;
    (void) ndirs;
    display->request++;
}

void
XFreeFontPath(list)
    char **list;
{
    if (list == NULL) {
	return;
    }
    if (list[0] != NULL) {
	ckfree(list[0]);
    }
    ckfree((char *) list);
}

Status
XAllocColorCells(display, colormap, contig, plane_masks_return, nplanes,
	pixels_return, npixels)
    Display *display;
    Colormap colormap;
    Bool contig;
    unsigned long *plane_masks_return;
    unsigned int nplanes;
    unsigned long *pixels_return;
    unsigned int npixels;
{
    /* TrueColor screens (the normal Win64 desktop) have no writable
     * color cells. MAX treats a failure here as "not PseudoColor". */
    (void) display;
    (void) colormap;
    (void) contig;
    (void) plane_masks_return;
    (void) nplanes;
    (void) pixels_return;
    (void) npixels;
    return 0;
}

void
XStoreColor(display, colormap, color)
    Display *display;
    Colormap colormap;
    XColor *color;
{
    (void) colormap;
    (void) color;
    display->request++;
}

void
XQueryColor(display, colormap, def_in_out)
    Display *display;
    Colormap colormap;
    XColor *def_in_out;
{
    Visual *visual;
    unsigned long pixel;
    unsigned long mask;
    int shift;

    (void) colormap;
    display->request++;
    visual = DefaultVisual(display, DefaultScreen(display));
    pixel = def_in_out->pixel;
    def_in_out->red = 0;
    def_in_out->green = 0;
    def_in_out->blue = 0;
    def_in_out->flags = DoRed | DoGreen | DoBlue;
    if (visual->red_mask != 0) {
	mask = visual->red_mask;
	shift = 0;
	while ((mask & 1) == 0) {
	    mask >>= 1;
	    shift++;
	}
	def_in_out->red = (unsigned short) (((pixel & visual->red_mask)
		>> shift) * 65535 / (mask == 0 ? 1 : mask));
    }
    if (visual->green_mask != 0) {
	mask = visual->green_mask;
	shift = 0;
	while ((mask & 1) == 0) {
	    mask >>= 1;
	    shift++;
	}
	def_in_out->green = (unsigned short) (((pixel & visual->green_mask)
		>> shift) * 65535 / (mask == 0 ? 1 : mask));
    }
    if (visual->blue_mask != 0) {
	mask = visual->blue_mask;
	shift = 0;
	while ((mask & 1) == 0) {
	    mask >>= 1;
	    shift++;
	}
	def_in_out->blue = (unsigned short) (((pixel & visual->blue_mask)
		>> shift) * 65535 / (mask == 0 ? 1 : mask));
    }
}

Colormap
XCopyColormapAndFree(display, colormap)
    Display *display;
    Colormap colormap;
{
    (void) colormap;
    return XCreateColormap(display, DefaultRootWindow(display),
	    DefaultVisual(display, DefaultScreen(display)), AllocNone);
}
