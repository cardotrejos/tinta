#pragma once
#include "esp_err.h"
#include <stdint.h>

#define W 400
#define H 300
#define MONO_BYTES (W * H / 8)
#define COLOR_BYTES (MONO_BYTES * 2)
#define MAX_FRAME (MONO_BYTES * 4)

esp_err_t panel_init(void);
esp_err_t panel_show(const uint8_t *frame, int bits);
void panel_rest(void);
const char *panel_path(void);
