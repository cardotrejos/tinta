#pragma once
#include <stdint.h>
#include <stdbool.h>
#include "esp_err.h"

typedef enum { NO_KEY, PREV, NEXT, OK, PAIR, SECONDARY, HOLD, HOME, RESET_TIMER } key_tinta_t;
esp_err_t board_init(void);
void board_led(bool on);
key_tinta_t board_key(void);
bool board_pressed(void);
bool board_clock(uint32_t local);
bool board_rtc_ok(void);
uint32_t board_now(void);
void board_sleep(int seconds);
