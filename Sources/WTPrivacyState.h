#ifndef WALLTOK_PRIVACY_STATE_H
#define WALLTOK_PRIVACY_STATE_H
#include <math.h>
#include <stdbool.h>

static inline bool WTIdleExpired(long timeout, double now, double last, bool inactive, bool locked, bool manual) {
    if (timeout != 30 && timeout != 60 && timeout != 300) return false;
    if (inactive || locked || manual || !isfinite(now) || !isfinite(last) || now < last) return false;
    return now - last >= timeout;
}
#endif
