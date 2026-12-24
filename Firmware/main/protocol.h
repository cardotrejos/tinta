#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

enum { HEADER_BYTES=16, MAX_BYTES=60000, PLATES=32, MONO=1, COLOR=2 };
typedef struct {
    uint32_t seconds;
    uint32_t crc;
    unsigned size;
    uint8_t bits;
    uint8_t minutes;
    bool pin;
} message_t;

bool decode_message(const uint8_t *p, size_t n, int panel, message_t *out);
uint32_t day_number(uint32_t local);
int daily_plate(uint32_t day);
