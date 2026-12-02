#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void* bs_camera_open(const char* url,const char* ca);
int bs_camera_read(void* camera,const uint8_t** bytes,int* length,int* format);
void bs_camera_cancel(void* camera);
void bs_camera_close(void* camera);
const char* bs_camera_error(void);
#ifdef __cplusplus
}
#endif
