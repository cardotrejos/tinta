#include "board.h"
#include "wire.h"
#include "panel.h"
#include "engine.h"
#include "esp_app_desc.h"
#include "esp_heap_caps.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs_flash.h"
#include <stdio.h>
#include <string.h>

extern const uint8_t pages[] asm("_binary_pages_start");
extern const uint8_t pages_end[] asm("_binary_pages_end");
extern const uint8_t pairing[] asm("_binary_pair_start");
extern const uint8_t pairing_end[] asm("_binary_pair_end");

typedef enum { DAILY=0, BROWSE=1, PICTURE=2 } mode_tinta_t;
typedef struct {
    uint32_t schema, day, last_tick;
    tinta_focus_t focus;
    uint8_t mode, plate, bits, pinned;
    uint8_t base_slot, image_slot;
    uint32_t base_crc, image_crc;
} book_t;

static book_t book;
static nvs_handle_t kv;
static uint8_t *base, *picture, *draft, *shown;
static uint8_t bits_shown;
static uint32_t shown_crc, duration, paints;
static int64_t painted_at, last_activity;
static bool pairing_screen;
static esp_err_t panel_error, store_error;

static esp_err_t store(void) {
    store_error=nvs_set_blob(kv,"book",&book,sizeof(book));
    if (store_error==ESP_OK) store_error=nvs_commit(kv);
    return store_error;
}
static const char *slot_name(bool focus, int slot) {
    if (focus) return slot==1 ? "f1" : "f2";
    return slot==1 ? "p1" : "p2";
}
static bool load_page(bool focus, int slot, uint8_t *buf, size_t n, uint32_t crc) {
    if (slot!=1 && slot!=2) return false;
    size_t size=n;
    return nvs_get_blob(kv,slot_name(focus,slot),buf,&size)==ESP_OK && size==n && checksum(buf,n)==crc;
}

static void open_book(void) {
    size_t n=sizeof(book);
    if (nvs_get_blob(kv,"book",&book,&n)!=ESP_OK || n!=sizeof(book) ||
        book.schema!=1 || !tinta_focus_valid(&book.focus) || book.mode>PICTURE || book.plate>=PLATES ||
        (book.bits && (COLOR_PANEL ? book.bits!=2 : (book.bits!=1 && book.bits!=4)))) {
        book=(book_t){.schema=1,.day=day_number(board_now()),.last_tick=board_now(),
                      .focus=tinta_focus_new(25)};
    }
    if (!COLOR_PANEL && !load_page(true,book.base_slot,base,MONO_BYTES,book.base_crc)) {
        memcpy(base,pages,MONO_BYTES);
        book.base_slot=0;
        book.base_crc=checksum(base,MONO_BYTES);
    }
    if (!book.bits || !load_page(false,book.image_slot,picture,book.bits*MONO_BYTES,book.image_crc)) {
        book.bits=0;
        book.image_slot=0;
        if (book.mode==PICTURE) book.mode=DAILY;
    }
}

static esp_err_t paint(uint8_t bits) {
    size_t size=bits*MONO_BYTES;
    uint32_t crc=checksum(draft,size);
    if (panel_error==ESP_OK && bits==bits_shown && crc==shown_crc && !memcmp(draft,shown,size)) return ESP_OK;
    board_led(true);
    int64_t start=esp_timer_get_time();
    panel_error=panel_show(draft,bits);
    painted_at=esp_timer_get_time();
    duration=(painted_at-start)/1000;
    board_led(false);
    if (panel_error==ESP_OK) {
        memcpy(shown,draft,size);
        bits_shown=bits;
        shown_crc=crc;
        ++paints;
    }
    return panel_error;
}

static int plate_index(void) { return book.mode==BROWSE ? book.plate : daily_plate(book.day); }
static esp_err_t render(void) {
    if (pairing_screen) return ESP_OK;
    if (book.mode==PICTURE && book.bits) {
        memcpy(draft,picture,book.bits*MONO_BYTES);
        return paint(book.bits);
    }
    if (COLOR_PANEL) {
        memcpy(draft,pages+plate_index()*COLOR_BYTES,COLOR_BYTES);
        return paint(2);
    }
    memcpy(draft,base,MONO_BYTES);
    if (!tinta_focus_draw(draft,MONO_BYTES,&book.focus)) return ESP_ERR_INVALID_STATE;
    return paint(1);
}

static bool tick(void) {
    uint32_t now=board_now();
    uint32_t elapsed=now>book.last_tick ? now-book.last_tick : 0;
    book.last_tick=now;
    bool ended=false, visible=false;
    if (!COLOR_PANEL && book.focus.running) {
        visible=tinta_focus_tick(&book.focus,elapsed) && book.mode==DAILY;
        ended=!book.focus.running;
    }
    if (book.day!=day_number(now)) {
        book.day=day_number(now);
        if (COLOR_PANEL && !(book.mode==PICTURE && book.pinned)) book.mode=DAILY;
        book.focus.sessions=0;
        visible=true;
        ended=true;
    }
    if (ended) store();
    return visible;
}

void correct_clock(uint32_t seconds) {
    tick();
    board_clock(seconds);
    book.last_tick=board_now();
    tick();
    store();
    render();
}

// Inactive page first, metadata last. Losing power while saving cannot mix two editions.
esp_err_t apply(const message_t *m, const uint8_t *bytes) {
    if (!bytes || !m || m->size>MAX_BYTES || checksum(bytes,m->size)!=m->crc) return ESP_ERR_INVALID_CRC;
    tick();
    board_clock(m->seconds);
    book.last_tick=board_now();
    tick();
    book_t old=book;
    bool focus=m->minutes>0;
    bool same=focus ? (book.base_crc==m->crc && !memcmp(base,bytes,MONO_BYTES)) :
                    (book.bits==m->bits && book.image_crc==m->crc && !memcmp(picture,bytes,m->size));
    int slot=focus ? book.base_slot : book.image_slot;
    if (!same) {
        slot=slot==1 ? 2 : 1;
        store_error=nvs_set_blob(kv,slot_name(focus,slot),bytes,m->size);
        if (store_error==ESP_OK) store_error=nvs_commit(kv);
        if (store_error!=ESP_OK) return store_error;
    }
    if (focus) {
        if (!same || m->minutes!=book.focus.minutes) book.focus=tinta_focus_new(m->minutes);
        book.base_slot=slot;
        book.base_crc=m->crc;
        book.mode=DAILY;
    } else {
        book.image_slot=slot;
        book.image_crc=m->crc;
        book.bits=m->bits;
        book.pinned=m->pin;
        book.mode=PICTURE;
    }
    if (store()!=ESP_OK) { book=old; return store_error; }
    memcpy(focus ? base : picture,bytes,m->size);
    pairing_screen=false;
    return render();
}

static esp_err_t pair(void) {
    uint32_t code;
    esp_err_t err=radio_init(&code);
    if (err!=ESP_OK) return err;
    pairing_screen=true;
    memcpy(draft,pairing,MODEL_ID*MONO_BYTES);
    err=paper_code(draft,MODEL_ID*MONO_BYTES,MODEL_ID,code)==1 ? paint(MODEL_ID) : ESP_FAIL;
    if (err==ESP_OK) err=radio_start();
    if (err!=ESP_OK) {
        radio_stop();
        pairing_screen=false;
        render();
    }
    return err;
}

esp_err_t change(key_tinta_t key) {
    tick();
    if (radio_active()) {
        if (key!=OK && key!=HOLD) return ESP_ERR_INVALID_STATE;
        radio_stop();
        pairing_screen=false;
        return render();
    }
    if (key==PAIR) return pair();
    if (key==SECONDARY && book.bits) book.mode=book.mode==PICTURE ? DAILY : PICTURE;
    else if (key==HOME || (book.mode==PICTURE && key==OK)) book.mode=DAILY;
    else if (COLOR_PANEL) {
        if (key==PREV || key==NEXT) {
            book.plate=(plate_index()+PLATES+(key==PREV ? -1 : 1))%PLATES;
            book.mode=BROWSE;
        } else if (key==HOLD && book.mode==PICTURE) book.pinned=!book.pinned;
        else book.mode=DAILY;
    } else if (book.mode==PICTURE) book.mode=DAILY;
    else {
        tinta_action_t action;
        switch (key) {
            case PREV: action=TINTA_UP; break;
            case NEXT: action=TINTA_DOWN; break;
            case OK: action=TINTA_TOGGLE; break;
            case HOLD: action=TINTA_CHECK; break;
            case RESET_TIMER:
            case SECONDARY: action=TINTA_RESET; break;
            default: return ESP_ERR_INVALID_ARG;
        }
        tinta_focus_press(&book.focus,action);
    }
    esp_err_t err=store();
    esp_err_t ret=render();
    return ret==ESP_OK ? err : ret;
}

const uint8_t *snapshot(uint8_t *bits) {
    if (pairing_screen || !bits_shown) return NULL;
    *bits=bits_shown;
    return shown;
}
// ESP-IDF measures the minimum unused stack in bytes. IPC workers live for
// the entire boot. Avoid querying handles of transient Bluetooth tasks.
static unsigned ipc_margin(const char *name) {
    TaskHandle_t worker=xTaskGetHandle(name);
    return worker ? (unsigned)uxTaskGetStackHighWaterMark(worker) : 0;
}

void describe(char *dst, size_t n) {
    const char *mode=pairing_screen ? "pair" : book.mode==PICTURE ? "image" :
        COLOR_PANEL ? (book.mode==DAILY ? "daily" : "browse") : "focus";
    snprintf(dst,n,"TINTA 1 %s v=%s mode=%s bits=%u rtc=%u now=%lu day=%lu plate=%u pin=%u "
        "minutes=%u selected=%u done=%u remaining=%lu running=%u sessions=%u path=%s ms=%lu "
        "paints=%lu crc=%08lx base=%08lx panel=%d store=%d ble=%d engine=blood "
        "stack=%u ipc0=%u ipc1=%u",
        MODEL,esp_app_get_description()->version,mode,bits_shown,board_rtc_ok(),
        (unsigned long)board_now(),(unsigned long)book.day,plate_index()+1,book.mode==PICTURE && book.pinned,
        book.focus.minutes,book.focus.selected,book.focus.done,(unsigned long)book.focus.remaining,
        book.focus.running,book.focus.sessions,panel_path(),(unsigned long)duration,(unsigned long)paints,
        pairing_screen ? 0UL : (unsigned long)shown_crc,(unsigned long)book.base_crc,panel_error,store_error,radio_active(),
        (unsigned)uxTaskGetStackHighWaterMark(NULL),ipc_margin("ipc0"),ipc_margin("ipc1"));
}

void app_main(void) {
    ESP_ERROR_CHECK(board_init());
    ESP_ERROR_CHECK(usb_init());
    ESP_ERROR_CHECK(nvs_flash_init());
    ESP_ERROR_CHECK(nvs_open("tinta",NVS_READWRITE,&kv));
    if ((pages_end-pages)!=(COLOR_PANEL ? COLOR_BYTES*PLATES : MONO_BYTES) ||
        (pairing_end-pairing)!=MONO_BYTES*MODEL_ID) abort();
    base=heap_caps_malloc(MONO_BYTES,MALLOC_CAP_SPIRAM);
    picture=heap_caps_malloc(MAX_BYTES,MALLOC_CAP_SPIRAM);
    draft=heap_caps_malloc(MAX_BYTES,MALLOC_CAP_SPIRAM);
    shown=heap_caps_malloc(MAX_BYTES,MALLOC_CAP_SPIRAM);
    if (!base || !picture || !draft || !shown) abort();
    open_book();
    ESP_ERROR_CHECK(panel_init());
    tick();
    render();
    last_activity=esp_timer_get_time();
    for (;;) {
        bool activity=usb_poll();
        key_tinta_t key=board_key();
        if (key!=NO_KEY) { change(key); activity=true; }
        if (radio_active() && radio_poll()) {
            radio_stop();
            if (pairing_screen) { pairing_screen=false; render(); }
            activity=true;
        }
        if (tick()) render();
        int64_t now=esp_timer_get_time();
        if (activity || radio_active() || board_pressed()) last_activity=now;
        if (!COLOR_PANEL && now-painted_at>90000000 && !book.focus.running) {
            panel_rest();
            painted_at=now;
        }
        if (now-last_activity>5000000 && !usb_attached()) {
            panel_rest();
            uint32_t seconds=board_now();
            int wait=86400-(seconds-21600)%86400;
            if (!COLOR_PANEL && book.focus.running) {
                int until=((book.focus.remaining-1)%60)+1;
                if (until<wait) wait=until;
            }
            board_sleep(wait>30 ? 30 : wait);
            // Allow the USB controller to register a reconnected host.
            vTaskDelay(pdMS_TO_TICKS(100));
        }
    }
}
