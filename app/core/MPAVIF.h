#pragma once
#include <stddef.h>
#include <stdint.h>

// Returns owned premultiplied BGRA, or NULL. The caller releases it with free().
uint8_t *MPAVIFDecode(const void *data,size_t length,double width,double height,
                      int zoom,int cover,uint32_t *outW,uint32_t *outH,const char **status);
