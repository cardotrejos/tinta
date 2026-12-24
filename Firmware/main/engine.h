#pragma once
#include "TintaPaper.h"

// Firmware 0.1 used this layout in NVS. Keep it stable when changing the code
// running the clock, and pass only fixed-width scalars across the Blood ABI.
typedef struct {
    uint32_t remaining;
    uint8_t minutes, selected, done, sessions;
    bool running;
} tinta_focus_t;
_Static_assert(sizeof(tinta_focus_t)==12, "NVS focus layout changed");

typedef enum {
    TINTA_UP=1, TINTA_DOWN, TINTA_TOGGLE, TINTA_CHECK, TINTA_RESET, TINTA_TICK
} tinta_action_t;

static inline uint32_t focus_word(const tinta_focus_t *s) {
    if (!s || s->remaining>8191 || s->selected>3 || s->done>7 || s->sessions>127)
        return UINT32_MAX;
    return s->remaining | (uint32_t)s->selected<<13 | (uint32_t)s->done<<15 |
           (uint32_t)s->sessions<<18 | (uint32_t)s->running<<25;
}

static inline bool tinta_focus_valid(const tinta_focus_t *s) {
    return s && paper_focus(focus_word(s),s->minutes,TINTA_TICK,0)!=UINT32_MAX;
}

static inline tinta_focus_t tinta_focus_new(uint8_t minutes) {
    return (tinta_focus_t){.minutes=minutes, .remaining=paper_focus(0,minutes,0,0)};
}

static inline void focus_update(tinta_focus_t *s, tinta_action_t action, uint32_t elapsed) {
    uint32_t v=paper_focus(focus_word(s),s->minutes,action,elapsed);
    if (v==UINT32_MAX) return;
    s->remaining=v&8191;
    s->selected=(v>>13)&3;
    s->done=(v>>15)&7;
    s->sessions=(v>>18)&127;
    s->running=(v>>25)&1;
}

static inline void tinta_focus_press(tinta_focus_t *s, tinta_action_t action) {
    focus_update(s,action,0);
}

static inline bool tinta_focus_tick(tinta_focus_t *s, uint32_t elapsed) {
    uint32_t old=(s->remaining+59)/60;
    focus_update(s,TINTA_TICK,elapsed);
    return old!=(s->remaining+59)/60;
}

static inline bool tinta_focus_draw(uint8_t *canvas, size_t count, const tinta_focus_t *s) {
    return canvas && s && paper_draw(canvas,count,focus_word(s),s->minutes)==1;
}
