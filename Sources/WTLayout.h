#ifndef WALLTOK_LAYOUT_H
#define WALLTOK_LAYOUT_H
#include <math.h>

typedef struct { double x, y, width, height; } WTBox;

static inline double WTContentHeight(double height, double safeBottom) {
    if (!isfinite(height) || !isfinite(safeBottom)) return 0;
    double content = height - fmax(0, safeBottom);
    // Some custom bars inherit a safe-area inset even though their bounds already exclude it.
    return content >= 44 ? content : height >= 44 ? height : 0;
}

static inline WTBox WTPanelBox(double width, double height) {
    WTBox empty = {0, 0, 0, 0};
    if (!isfinite(width) || !isfinite(height) || width < 280 || height < 44) return empty;
    WTBox result = {8, 3, width - 16, fmin(62, height - 6)};
    return result;
}

static inline WTBox WTSlotBox(double width, double height, unsigned int slot) {
    WTBox panel = WTPanelBox(width, height);
    if (slot > 5 || panel.width == 0) { WTBox empty = {0, 0, 0, 0}; return empty; }
    WTBox result = {panel.x + slot * panel.width / 6, 0, panel.width / 6, fmin(68, height)};
    return result;
}

#endif
