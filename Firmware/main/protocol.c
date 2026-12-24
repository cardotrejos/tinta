#include "protocol.h"
#include "TintaPaper.h"

static uint32_t little(const uint8_t *p) {
    return p[0] | (uint32_t)p[1]<<8 | (uint32_t)p[2]<<16 | (uint32_t)p[3]<<24;
}

bool decode_message(const uint8_t *p, size_t n, int panel, message_t *out) {
    if (!p || !out || n!=HEADER_BYTES || (panel!=MONO && panel!=COLOR)) return false;
    uint32_t size=paper_size(p,n,panel);
    if (!size || size>MAX_BYTES) return false;
    *out=(message_t){ .seconds=little(p+8), .crc=little(p+12), .size=size,
                     .bits=p[4], .minutes=p[5], .pin=p[6] };
    return true;
}

uint32_t day_number(uint32_t local) { return paper_day(local); }
int daily_plate(uint32_t day) { return (int)paper_plate(day); }
