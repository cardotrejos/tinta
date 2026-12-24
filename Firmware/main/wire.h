#pragma once
#include "board.h"
#include "protocol.h"
#include "esp_rom_crc.h"

#define MODEL_ID (COLOR_PANEL ? COLOR : MONO)
#define MODEL (COLOR_PANEL ? "NOTE4C" : "NOTE4")
static inline uint32_t checksum(const void *data, size_t n) { return esp_rom_crc32_le(0,data,n); }

esp_err_t usb_init(void);
bool usb_attached(void);
bool usb_poll(void);

void describe(char *dst, size_t n);
const uint8_t *snapshot(uint8_t *bits);
esp_err_t change(key_tinta_t key);
esp_err_t apply(const message_t *m, const uint8_t *bytes);
void correct_clock(uint32_t seconds);

esp_err_t radio_init(uint32_t *code);
esp_err_t radio_start(void);
bool radio_active(void);
bool radio_poll(void);
void radio_stop(void);
