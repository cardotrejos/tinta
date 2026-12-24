#include "protocol.h"
#include "engine.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    uint8_t header[16]={'T','I',1,1,1,25,0,0,0,0,0,0x6b,1,2,3,4};
    message_t msg;
    assert(!decode_message(header,15,MONO,&msg));
    assert(!decode_message(header,17,MONO,&msg));
    assert(!decode_message(header,16,COLOR,&msg));
    assert(decode_message(header,16,MONO,&msg));
    assert(msg.minutes==25 && msg.size==15000 && msg.crc==0x04030201);
    header[3]=0;
    assert(!decode_message(header,16,MONO,&msg));
    header[5]=0;
    for (int k=0;k<256;k++) {
        header[4]=k;
        assert(decode_message(header,16,MONO,&msg)==(k==1 || k==4));
        assert(decode_message(header,16,COLOR,&msg)==(k==2));
    }
    header[4]=2; header[6]=1;
    assert(decode_message(header,16,COLOR,&msg) && msg.pin && msg.size==30000);
    header[7]=1;
    assert(!decode_message(header,16,COLOR,&msg));
    uint32_t change=20811u*86400+21600;
    assert(daily_plate(day_number(change-1))==31 && daily_plate(day_number(change))==0);
    for (int i=0;i<64;i++) assert(daily_plate(day_number(change+i*86400))==i%32);

    uint8_t buf[60000];
    tinta_focus_t s=tinta_focus_new(25);
    assert(tinta_focus_valid(&s));
    tinta_focus_press(&s,TINTA_TOGGLE);
    assert(!tinta_focus_tick(&s,59) && tinta_focus_tick(&s,1) && s.remaining==1440);
    tinta_focus_press(&s,TINTA_CHECK);
    assert(s.done==1 && s.selected==1);
    assert(tinta_focus_tick(&s,1441) && !s.running && s.sessions==1);
    tinta_focus_press(&s,TINTA_CHECK);
    tinta_focus_press(&s,TINTA_CHECK);
    assert(s.done==7 && !s.running && s.remaining==1500);
    memset(buf,255,sizeof(buf));
    assert(tinta_focus_draw(buf,15000,&s));
    assert(!tinta_focus_draw(buf,14999,&s));
    for (unsigned i=0;i<=999999;i+=111111) {
        assert(paper_code(buf,15000,1,i)==1);
        assert(paper_code(buf,30000,2,i)==1);
    }
    puts("Cabecera, perfiles, relevo de las 06:00, foco y dígitos OK");
}
