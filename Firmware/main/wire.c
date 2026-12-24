#include "wire.h"
#include "TintaPaper.h"
#include "driver/usb_serial_jtag.h"
#include "esp_heap_caps.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t *payload;
static char line[64];
static unsigned length;
static int64_t last;
static bool discard;

esp_err_t usb_init(void) {
    payload=heap_caps_malloc(MAX_BYTES,MALLOC_CAP_SPIRAM);
    if (!payload) return ESP_ERR_NO_MEM;
    usb_serial_jtag_driver_config_t cfg={.tx_buffer_size=4096,.rx_buffer_size=8192};
    return usb_serial_jtag_driver_install(&cfg);
}
bool usb_attached(void) { return usb_serial_jtag_is_connected(); }

static bool output(const void *data, size_t n) {
    const uint8_t *p=data;
    while (n) {
        int sent=usb_serial_jtag_write_bytes(p,n>512?512:n,pdMS_TO_TICKS(1500));
        if (sent<=0) return false;
        p+=sent;
        n-=sent;
    }
    return true;
}
static void reply(const char *s) { output(s,strlen(s)); output("\n",1); }
static bool take(uint8_t *p, unsigned n) {
    int64_t deadline=esp_timer_get_time()+15000000;
    while (n && esp_timer_get_time()<deadline) {
        int count=usb_serial_jtag_read_bytes(p,n,pdMS_TO_TICKS(2000));
        if (count<=0) return false;
        p+=count;
        n-=count;
    }
    return !n;
}

static void receive(void) {
    uint8_t header[HEADER_BYTES];
    message_t req;
    if (!take(header,sizeof(header))) { reply("ERR timeout"); return; }
    if (!decode_message(header,HEADER_BYTES,MODEL_ID,&req)) { reply("ERR header"); return; }
    reply("READY");
    if (!take(payload,req.size)) { reply("ERR timeout"); return; }
    if (checksum(payload,req.size)!=req.crc) { reply("ERR crc"); return; }
    esp_err_t err=apply(&req,payload);
    char receipt[96];
    if (err==ESP_OK) snprintf(receipt,sizeof(receipt),"SHOWN %08lx",(unsigned long)req.crc);
    else snprintf(receipt,sizeof(receipt),"ERR %s",esp_err_to_name(err));
    reply(receipt);
}
static void command(void) {
    char text[512];
    if (!strcmp(line,"TINTA?")) {
        describe(text,sizeof(text));
        reply(text);
        return;
    }
    if (radio_active() && strcmp(line,"TINTA KEY OK")) { reply("ERR bluetooth"); return; }
    if (!strncmp(line,"TINTA TEST ",11)) {
        char *end;
        unsigned long long seed=strtoull(line+11,&end,10);
        if (end==line+11 || *end || seed>UINT32_MAX) { reply("ERR sample"); return; }
        // Scratch only. This must never expose a saved page or a pairing credential.
        memset(payload,255,15000);
        uint32_t state=paper_sample(payload,15000,(uint32_t)seed);
        uint32_t page=paper_plate(paper_day((uint32_t)seed));
        snprintf(text,sizeof(text),"SAMPLE %08lx %08lx %lu",(unsigned long)state,
            (unsigned long)checksum(payload,15000),(unsigned long)page);
        reply(text);
        return;
    }
    if (!strcmp(line,"TINTA SEND")) { receive(); return; }
    if (!strcmp(line,"TINTA READ")) {
        uint8_t bits=0;
        const uint8_t *p=snapshot(&bits);
        if (!p || !bits) { reply("ERR empty"); return; }
        size_t n=bits*15000;
        snprintf(text,sizeof(text),"FRAME %u %u %08lx",bits,(unsigned)n,(unsigned long)checksum(p,n));
        reply(text);
        output(p,n);
        return;
    }
    if (!strncmp(line,"TINTA CLOCK ",12)) {
        char *end;
        unsigned long long t=strtoull(line+12,&end,10);
        if (*end || t<1704067200 || t>=4102444800ULL) { reply("ERR clock"); return; }
        correct_clock((uint32_t)t);
        reply(board_rtc_ok() ? "OK RTC" : "OK SOFT");
        return;
    }
    if (!strncmp(line,"TINTA KEY ",10)) {
        const struct { const char *str; key_tinta_t key; } map[]={
            {"UP",PREV},{"DOWN",NEXT},{"OK",OK},{"HOLD",HOLD},{"RESET",RESET_TIMER},
            {"HOME",HOME},{"SECONDARY",SECONDARY},{"PAIR",PAIR}
        };
        for (unsigned i=0; i<sizeof(map)/sizeof(*map); ++i) {
            if (!strcmp(line+10,map[i].str)) {
                esp_err_t err=change(map[i].key);
                if (err!=ESP_OK) { reply("ERR key"); return; }
                describe(text,sizeof(text));
                reply(text);
                return;
            }
        }
    }
    reply("ERR command");
}

bool usb_poll(void) {
    uint8_t c;
    if (esp_timer_get_time()-last>2000000) { length=0; discard=false; }
    // Stop exactly on the delimiter. Binary payloads can follow in the same USB packet.
    if (usb_serial_jtag_read_bytes(&c,1,pdMS_TO_TICKS(10))!=1) return false;
    last=esp_timer_get_time();
    if (c=='\n') {
        line[length]=0;
        if (discard) reply("ERR line");
        else if (length) command();
        length=0; discard=false;
    } else if (c!='\r') {
        if (length>=sizeof(line)-1 || c<32 || c>126) discard=true;
        else line[length++]=c;
    }
    return true;
}
