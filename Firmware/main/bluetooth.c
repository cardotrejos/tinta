// One foreground session, one peer, one page. No permanent pairing database.
#include "wire.h"
#include "esp_heap_caps.h"
#include "esp_random.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "host/ble_hs.h"
#include "host/util/util.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"
#include <stdatomic.h>
#include <string.h>

#define TINTA_UUID(n) BLE_UUID128_INIT(n,0x1a,0xf1,0x1b,0xd1,0xa9,0x58,0xb4,0xa5,0x42,0x94,0xc4,0x4d,0x73,0x14,0xcd)
static const ble_uuid128_t service=TINTA_UUID(COLOR_PANEL ? 0x32 : 0x31);
static const ble_uuid128_t channel=TINTA_UUID(0x33);

enum { IDLE=0, RECEIVING, PENDING, SUCCESS, FAILED };
static atomic_int stage, synced;
static atomic_bool disconnected;
static bool active;
static uint8_t address_type;
static uint8_t *pixels;
static uint32_t passkey;
static message_t message;
static unsigned received;
static int64_t expires;

static int transfer(uint16_t conn, uint16_t handle, struct ble_gatt_access_ctxt *ctx, void *arg) {
    int state=atomic_load(&stage);
    if (ctx->op==BLE_GATT_ACCESS_OP_READ_CHR) {
        uint8_t out[8]={1,MODEL_ID,state,0};
        if (state==SUCCESS) memcpy(out+4,&message.crc,4);
        return os_mbuf_append(ctx->om,out,8) ? BLE_ATT_ERR_INSUFFICIENT_RES : 0;
    }
    if (ctx->op!=BLE_GATT_ACCESS_OP_WRITE_CHR || (state!=IDLE && state!=RECEIVING))
        return BLE_ATT_ERR_WRITE_NOT_PERMITTED;
    struct ble_gap_conn_desc peer;
    if (ble_gap_conn_find(conn,&peer) || !peer.sec_state.authenticated || !peer.sec_state.encrypted)
        return BLE_ATT_ERR_INSUFFICIENT_AUTHEN;
    uint16_t n=OS_MBUF_PKTLEN(ctx->om);
    if (!n || n>240) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    if (state==IDLE) {
        uint8_t header[HEADER_BYTES];
        if (n!=HEADER_BYTES || os_mbuf_copydata(ctx->om,0,n,header) ||
            !decode_message(header,n,MODEL_ID,&message)) return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
        received=0;
        atomic_store(&stage,RECEIVING);
    } else {
        if (n>message.size-received || os_mbuf_copydata(ctx->om,0,n,pixels+received))
            return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
        received+=n;
        // Release the complete buffer to app_main. Do not block the host on e-paper.
        if (received==message.size) atomic_store(&stage,PENDING);
    }
    return 0;
}

static const struct ble_gatt_svc_def services[]={
    { .type=BLE_GATT_SVC_TYPE_PRIMARY, .uuid=&service.u,
      .characteristics=(const struct ble_gatt_chr_def[]) {
        { .uuid=&channel.u, .access_cb=transfer,
          .flags=BLE_GATT_CHR_F_READ|BLE_GATT_CHR_F_WRITE|BLE_GATT_CHR_F_WRITE_ENC|BLE_GATT_CHR_F_WRITE_AUTHEN },
        {0}
      }
    },
    {0}
};

static int gap_event(struct ble_gap_event *event, void *arg) {
    switch (event->type) {
        case BLE_GAP_EVENT_CONNECT:
            if (event->connect.status) atomic_store(&disconnected,true);
            break;
        case BLE_GAP_EVENT_ADV_COMPLETE:
        case BLE_GAP_EVENT_DISCONNECT:
            atomic_store(&disconnected,true);
            break;
        case BLE_GAP_EVENT_PASSKEY_ACTION: {
            if (event->passkey.params.action!=BLE_SM_IOACT_DISP) return BLE_HS_ENOTSUP;
            struct ble_sm_io io={ .action=BLE_SM_IOACT_DISP, .passkey=passkey };
            return ble_sm_inject_io(event->passkey.conn_handle,&io);
        }
        case BLE_GAP_EVENT_ENC_CHANGE:
            if (event->enc_change.status) atomic_store(&disconnected,true);
            break;
        default: break;
    }
    return 0;
}

static void sync_host(void) {
    int rc=ble_hs_util_ensure_addr(0);
    if (!rc) rc=ble_hs_id_infer_auto(0,&address_type);
    atomic_store(&synced,rc ? -1 : 1);
}
static void host_task(void *arg) {
    nimble_port_run();
    nimble_port_freertos_deinit();
}

esp_err_t radio_init(uint32_t *code) {
    if (active) return ESP_ERR_INVALID_STATE;
    if (!pixels) pixels=heap_caps_malloc(MAX_BYTES,MALLOC_CAP_SPIRAM);
    if (!pixels) return ESP_ERR_NO_MEM;
    atomic_store(&synced,0);
    atomic_store(&stage,IDLE);
    atomic_store(&disconnected,false);
    esp_err_t err=nimble_port_init();
    if (err!=ESP_OK) return err;
    ble_hs_cfg.sync_cb=sync_host;
    ble_hs_cfg.sm_io_cap=BLE_HS_IO_DISPLAY_ONLY;
    ble_hs_cfg.sm_mitm=1;
    ble_hs_cfg.sm_bonding=0;
    ble_hs_cfg.sm_sc=1;
    ble_svc_gap_init();
    ble_svc_gatt_init();
    if (ble_svc_gap_device_name_set(COLOR_PANEL ? "Tinta 4C" : "Tinta 4") ||
        ble_gatts_count_cfg(services) || ble_gatts_add_svcs(services)) {
        nimble_port_deinit();
        return ESP_FAIL;
    }
    nimble_port_freertos_init(host_task);
    active=true;
    for (int i=0; i<500 && !atomic_load(&synced); ++i) vTaskDelay(1);
    if (atomic_load(&synced)!=1) { radio_stop(); return ESP_ERR_TIMEOUT; }
    uint32_t random;
    do { random=esp_random(); } while (random>=4294000000u);
    *code=passkey=random%1000000;
    return ESP_OK;
}

esp_err_t radio_start(void) {
    const char *name=ble_svc_gap_device_name();
    struct ble_hs_adv_fields fields={
        .flags=BLE_HS_ADV_F_DISC_GEN|BLE_HS_ADV_F_BREDR_UNSUP,
        .uuids128=&service,.num_uuids128=1,.uuids128_is_complete=1,
        .name=(const uint8_t *)name,.name_len=strlen(name),.name_is_complete=1
    };
    struct ble_gap_adv_params params={.conn_mode=BLE_GAP_CONN_MODE_UND,.disc_mode=BLE_GAP_DISC_MODE_GEN};
    expires=esp_timer_get_time()+180000000;
    if (ble_gap_adv_set_fields(&fields)) return ESP_FAIL;
    return ble_gap_adv_start(address_type,NULL,180000,&params,gap_event,NULL) ? ESP_FAIL : ESP_OK;
}

bool radio_active(void) { return active; }
bool radio_poll(void) {
    if (atomic_load(&stage)==PENDING) {
        esp_err_t err=apply(&message,pixels);
        atomic_store(&stage,err==ESP_OK ? SUCCESS : FAILED);
        expires=esp_timer_get_time()+15000000;
    }
    return atomic_load(&disconnected) || esp_timer_get_time()>=expires;
}
void radio_stop(void) {
    if (!active) return;
    if (ble_gap_adv_active()) ble_gap_adv_stop();
    if (!nimble_port_stop()) nimble_port_deinit();
    active=false;
    passkey=0;
}
