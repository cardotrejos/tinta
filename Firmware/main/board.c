#include "board.h"
#include "driver/gpio.h"
#include "driver/i2c_master.h"
#include "esp_sleep.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include <sys/time.h>
#include <time.h>

enum { LATCH=17, LED=3, I2C_RAIL=42, AMP=46, NFC=21 };
static const gpio_num_t keys[] = {39,18,0};
static i2c_master_bus_handle_t bus;
static i2c_master_dev_handle_t rtc;
static bool synced;
static unsigned bcd(unsigned v) { return (v/10)*16+v%10; }
static int dec(uint8_t n) { return (n >> 4)*10+(n&15); }

// Store local wall time on the PCF8563, as in the vendor firmware. Never use a network clock.
static bool read_rtc(uint32_t *result) {
    uint8_t reg=2, t[7];
    if (!rtc || i2c_master_transmit_receive(rtc,&reg,1,t,7,100)!=ESP_OK || (t[0]&128)) return false;
    struct tm date = {
        .tm_sec=dec(t[0]&127), .tm_min=dec(t[1]&127), .tm_hour=dec(t[2]&63),
        .tm_mday=dec(t[3]&63), .tm_mon=dec(t[5]&31)-1, .tm_year=100+dec(t[6])
    };
    if (date.tm_sec>59 || date.tm_min>59 || date.tm_hour>23 ||
        date.tm_mday<1 || date.tm_mday>31 || date.tm_mon<0 || date.tm_mon>11 ||
        date.tm_year<124 || date.tm_year>199) return false;
    time_t value=mktime(&date);
    if (value<=0 || date.tm_mday!=dec(t[3]&63)) return false;
    *result=(uint32_t)value;
    return true;
}
static void wall_time(uint32_t local) {
    struct timeval now = {.tv_sec=local};
    settimeofday(&now,NULL);
}
uint32_t board_now(void) { return (uint32_t)time(NULL); }
bool board_rtc_ok(void) { return synced; }
bool board_clock(uint32_t local) {
    if (local<1704067200u || local>=4102444800u) return false;
    time_t seconds=local;
    struct tm d;
    gmtime_r(&seconds,&d);
    wall_time(local);
    // I2C pull-ups share the codec supply. The amplifier stays disabled.
    gpio_set_level(I2C_RAIL,1);
    vTaskDelay(pdMS_TO_TICKS(20));
    uint8_t buf[]={2,bcd(d.tm_sec),bcd(d.tm_min),bcd(d.tm_hour),bcd(d.tm_mday),
        bcd(d.tm_wday),bcd(d.tm_mon+1),bcd(d.tm_year-100)};
    synced=false;
    for (int i=0; rtc && i<3 && !synced; ++i) {
        // The first transfer after restoring the shared supply can encounter a busy bus.
        if (i) {
            i2c_master_bus_reset(bus);
            vTaskDelay(pdMS_TO_TICKS(30));
        }
        uint32_t back=0;
        if (read_rtc(&back) && back>=local && back-local<=1) {
            synced=true;
            break;
        }
        if (i2c_master_transmit(rtc,buf,sizeof(buf),100)!=ESP_OK) continue;
        vTaskDelay(pdMS_TO_TICKS(10));
        synced=read_rtc(&back) && back>=local && back-local<=1;
    }
    gpio_set_level(I2C_RAIL,0);
    return synced;
}

void board_led(bool on) { gpio_set_level(LED,!on); }

esp_err_t board_init(void) {
    gpio_hold_dis(LATCH);
    gpio_set_level(LATCH,1);
    gpio_hold_dis(I2C_RAIL);
    gpio_hold_dis(LED);
    gpio_hold_dis(AMP);
    gpio_hold_dis(NFC);
    gpio_config_t out={.pin_bit_mask=(1ULL<<LATCH)|(1ULL<<LED)|(1ULL<<I2C_RAIL)|
                                      (1ULL<<AMP)|(1ULL<<NFC),.mode=GPIO_MODE_OUTPUT};
    esp_err_t err=gpio_config(&out);
    if (err!=ESP_OK) return err;
    gpio_set_level(LATCH,1);
    gpio_hold_en(LATCH);
    gpio_set_level(AMP,0);
    gpio_set_level(NFC,0);
    gpio_set_level(I2C_RAIL,1);
    board_led(false);
    gpio_config_t in={.pin_bit_mask=(1ULL<<keys[0])|(1ULL<<keys[1])|(1ULL<<keys[2]),
                      .mode=GPIO_MODE_INPUT,.pull_up_en=GPIO_PULLUP_ENABLE};
    err=gpio_config(&in);
    if (err!=ESP_OK) return err;
    for (int i=0;i<3;i++) gpio_wakeup_enable(keys[i],GPIO_INTR_LOW_LEVEL);
    esp_sleep_enable_gpio_wakeup();
    i2c_master_bus_config_t bus_cfg={ .i2c_port=I2C_NUM_0, .sda_io_num=47, .scl_io_num=48,
        .clk_source=I2C_CLK_SRC_DEFAULT,.glitch_ignore_cnt=7,.flags.enable_internal_pullup=1 };
    i2c_device_config_t dev={.dev_addr_length=I2C_ADDR_BIT_LEN_7,.device_address=0x51,.scl_speed_hz=100000};
    uint32_t now=TINTA_BUILD_TIME;
    vTaskDelay(pdMS_TO_TICKS(20));
    if (i2c_new_master_bus(&bus_cfg,&bus)==ESP_OK &&
        i2c_master_bus_add_device(bus,&dev,&rtc)==ESP_OK) {
        for (int i=0; i<3 && !synced; ++i) {
            if (i) { i2c_master_bus_reset(bus); vTaskDelay(pdMS_TO_TICKS(30)); }
            synced=read_rtc(&now);
        }
    }
    wall_time(now);
    gpio_set_level(I2C_RAIL,0);
    return ESP_OK;
}

static int raw_button(void) {
    for (int k=0; k<3; ++k) if (gpio_get_level(keys[k])==0) return k+1;
    return 0;
}
static int stable, raw;
bool board_pressed(void) { return stable || raw || raw_button(); }
key_tinta_t board_key(void) {
    static int64_t last_change, started;
    static bool held;
    int k=raw_button();
    int64_t ms=esp_timer_get_time()/1000;
    if (k!=raw) { last_change=ms; raw=k; }
    if (ms-last_change<35) return NO_KEY;
    if (stable!=raw) {
        int old=stable;
        stable=raw;
        if (stable) { started=ms; held=false; }
        else if (old && !held) return (key_tinta_t)old;
    }
    if (stable && !held && ms-started >= (stable==3 ? 1000 : 2000)) {
        held=true;
        return (key_tinta_t)(stable+3);
    }
    return NO_KEY;
}

void board_sleep(int seconds) {
    if (seconds<1 || board_pressed()) return;
    board_led(false);
    esp_sleep_enable_timer_wakeup((uint64_t)seconds*1000000);
    esp_light_sleep_start();
}
