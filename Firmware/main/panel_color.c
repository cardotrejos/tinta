// SSD2683 four-ink sequence adapted from the ZecTrix board reference.
// See Notices/youn-ink.txt. Do not send the monochrome LUT or partial commands.
#include "panel.h"
#include "driver/gpio.h"
#include "driver/spi_master.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

enum { RAIL=6, BUSY=8, RESET=9, DC=10, CS=11, CLK=12, MOSI=13 };
static spi_device_handle_t spi;
#define TRY(x) do { esp_err_t err_ = (x); if (err_ != ESP_OK) return err_; } while (0)
static void delay(int ms) { vTaskDelay(pdMS_TO_TICKS(ms)); }

esp_err_t panel_init(void) {
    gpio_hold_dis(RAIL);
    gpio_set_level(RAIL,0);
    gpio_config_t out = { .pin_bit_mask=(1ULL<<RAIL)|(1ULL<<RESET)|(1ULL<<DC), .mode=GPIO_MODE_OUTPUT };
    gpio_config_t in = { .pin_bit_mask=1ULL<<BUSY, .mode=GPIO_MODE_INPUT, .pull_up_en=GPIO_PULLUP_ENABLE };
    TRY(gpio_config(&out));
    TRY(gpio_config(&in));
    spi_bus_config_t bus = { .mosi_io_num=MOSI, .miso_io_num=-1, .sclk_io_num=CLK,
        .quadwp_io_num=-1, .quadhd_io_num=-1, .max_transfer_sz=1024 };
    spi_device_interface_config_t dev = { .clock_speed_hz=8000000, .mode=0, .spics_io_num=CS, .queue_size=1 };
    TRY(spi_bus_initialize(SPI3_HOST,&bus,SPI_DMA_CH_AUTO));
    return spi_bus_add_device(SPI3_HOST,&dev,&spi);
}

static esp_err_t byte(bool data, uint8_t value) {
    TRY(gpio_set_level(DC,data));
    spi_transaction_t t = { .length=8, .flags=SPI_TRANS_USE_TXDATA, .tx_data={value} };
    return spi_device_polling_transmit(spi,&t);
}

static esp_err_t ready(int timeout_ms) {
    int64_t end = esp_timer_get_time()+(int64_t)timeout_ms*1000;
    while (!gpio_get_level(BUSY)) {
        if (esp_timer_get_time()>=end) return ESP_ERR_TIMEOUT;
        delay(20);
    }
    return ESP_OK;
}

static esp_err_t refresh(const uint8_t *p) {
    TRY(gpio_set_level(RAIL,1)); delay(10);
    TRY(gpio_set_level(RESET,1)); delay(10);
    TRY(gpio_set_level(RESET,0)); delay(20);
    TRY(gpio_set_level(RESET,1)); delay(10);
    TRY(ready(6000));
    TRY(byte(false,0xe9)); TRY(byte(true,0x01));
    TRY(byte(false,0x10)); TRY(ready(6000));
    TRY(gpio_set_level(DC,1));
    for (unsigned row=0; row<H; ++row) {
        spi_transaction_t tx = { .length=W*2, .tx_buffer=p+row*(W/4) };
        TRY(spi_device_polling_transmit(spi,&tx));
        if (row%16==15) vTaskDelay(1);
    }
    TRY(byte(false,0x04)); delay(10); TRY(ready(6000));
    TRY(byte(false,0x12)); TRY(byte(true,0));
    // A floating BUSY pin must never generate a successful receipt.
    for (int i=0; i<30 && gpio_get_level(BUSY); ++i) delay(10);
    bool asserted = !gpio_get_level(BUSY);
    TRY(ready(120000));
    TRY(byte(false,0x02)); TRY(byte(true,0)); delay(10);
    TRY(ready(6000)); delay(20);
    TRY(byte(false,0x07)); TRY(byte(true,0xa5));
    return asserted ? ESP_OK : ESP_ERR_INVALID_RESPONSE;
}

void panel_rest(void) {
    gpio_set_level(RAIL,0);
    gpio_set_level(RESET,0);
    gpio_set_level(DC,0);
}
const char *panel_path(void) { return "four"; }
esp_err_t panel_show(const uint8_t *frame, int bits) {
    if (!spi || !frame || bits!=2) return ESP_ERR_INVALID_ARG;
    esp_err_t err = refresh(frame);
    panel_rest();
    return err;
}
