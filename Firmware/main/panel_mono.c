#include "panel.h"
#include <string.h>
#include "zectrix_epd.h"
#include "esp_heap_caps.h"

static zectrix_epd_handle_t epd;
static uint8_t *last;
static uint8_t *patch;
static bool base;
static int partials;
static const char *path = "none";

esp_err_t panel_init(void) {
    zectrix_epd_config_t cfg;
    zectrix_epd_get_default_config(&cfg);
    cfg.busy_timeout_ms = 6000;
    last = heap_caps_malloc(MONO_BYTES, MALLOC_CAP_SPIRAM);
    patch = heap_caps_malloc(MONO_BYTES, MALLOC_CAP_SPIRAM);
    if (!last || !patch) return ESP_ERR_NO_MEM;
    return zectrix_epd_new(&cfg, &epd);
}
void panel_rest(void) {
    if (epd && zectrix_epd_is_powered(epd)) zectrix_epd_power_off(epd);
    base = false;
}
const char *panel_path(void) { return path; }

esp_err_t panel_show(const uint8_t *frame, int bits) {
    if (!epd || !frame || (bits != 1 && bits != 4)) return ESP_ERR_INVALID_ARG;
    esp_err_t ret = ESP_OK;
    if (!zectrix_epd_is_powered(epd)) ret = zectrix_epd_power_on(epd);
    if (ret != ESP_OK) { panel_rest(); return ret; }
    if (bits == 4) {
        path = "gray16";
        ret = zectrix_epd_refresh_full_4bpp(epd,frame,MAX_FRAME);
        panel_rest();
        return ret;
    }
    // The driver's shadow is valid only after a full mono pass in this power cycle.
    int x0 = W/8, x1 = -1, y0 = H, y1 = -1;
    if (base) {
        for (int i=0; i<MONO_BYTES; ++i) {
            if (frame[i] == last[i]) continue;
            int x = i%(W/8), y = i/(W/8);
            if (x<x0) x0=x;
            if (x>x1) x1=x;
            if (y<y0) y0=y;
            y1=y;
        }
        if (y1<0) { path="same"; return ESP_OK; }
    }
    const int stride = x1-x0+1, height = y1-y0+1;
    if (base && partials<10 && stride*height<MONO_BYTES*3/4) {
        for (int y=0; y<height; y++)
            memcpy(patch+y*stride,frame+(y0+y)*(W/8)+x0,stride);
        const zectrix_epd_rect_t rect = {x0*8,y0,stride*8,height};
        path = "partial";
        ret = zectrix_epd_refresh_partial_1bpp(epd,&rect,patch,stride*height);
        ++partials;
    } else {
        path = "full";
        ret = zectrix_epd_refresh_full_1bpp(epd,frame,MONO_BYTES);
        partials = 0;
    }
    if (ret == ESP_OK) { memcpy(last,frame,MONO_BYTES); base=true; }
    else panel_rest();
    return ret;
}
