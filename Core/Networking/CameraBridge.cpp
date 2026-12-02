#include "CameraBridge.h"
#include "obn/lan_tls.hpp"
#include <string>
extern "C" {
struct Bambu_StreamInfo {int type,sub_type;int width,height,frame_rate;int format_type,format_size,max_frame_size;const unsigned char* format_buffer;};
struct Bambu_Sample {int itrack,size,flags;const unsigned char* buffer;unsigned long long decode_time;};
int Bambu_Create(void**,const char*);int Bambu_Open(void*);int Bambu_StartStream(void*,bool);
int Bambu_GetStreamInfo(void*,int,Bambu_StreamInfo*);int Bambu_ReadSample(void*,Bambu_Sample*);
void Bambu_CancelRead(void*);void Bambu_Close(void*);void Bambu_Destroy(void*);const char* Bambu_GetLastErrorMsg();
}
struct Camera {void* tunnel=nullptr;int format=0;};
static thread_local std::string error;
extern "C" void* bs_camera_open(const char* url,const char* ca) {
    // Set only the public CA path; access codes never enter the registry.
    obn::lan_tls::registry_set_ca_file(ca);
    auto* c=new Camera;
    if(Bambu_Create(&c->tunnel,url) || Bambu_Open(c->tunnel) || Bambu_StartStream(c->tunnel,true)) {
        error="Kamera konnte nicht geöffnet werden. Prüfe LAN-Liveview, Zugriffscode und Kameramodus.";
        if(c->tunnel){Bambu_Close(c->tunnel);Bambu_Destroy(c->tunnel);}delete c;return nullptr;
    }
    Bambu_StreamInfo info{};
    if(Bambu_GetStreamInfo(c->tunnel,0,&info)) {bs_camera_close(c);error="Kameraformat konnte nicht gelesen werden.";return nullptr;}
    c->format=info.sub_type;return c;
}
extern "C" int bs_camera_read(void* handle,const uint8_t** bytes,int* length,int* format) {
    auto* c=static_cast<Camera*>(handle);if(!c)return -1;
    Bambu_Sample sample{};int rc=Bambu_ReadSample(c->tunnel,&sample);
    if(rc==0) {
        if(sample.size<=0 || sample.size>16*1024*1024)return -1;
        *bytes=sample.buffer;*length=sample.size;*format=c->format;
    }
    return rc;
}
extern "C" void bs_camera_cancel(void* handle) {auto* c=static_cast<Camera*>(handle);if(c)Bambu_CancelRead(c->tunnel);}
extern "C" void bs_camera_close(void* handle) {auto* c=static_cast<Camera*>(handle);if(!c)return;Bambu_Close(c->tunnel);Bambu_Destroy(c->tunnel);delete c;}
extern "C" const char* bs_camera_error() {return error.c_str();}
