#pragma once
#include <stddef.h>
typedef struct MPZip MPZip;
MPZip *mp_open(const char *path);
size_t mp_count(MPZip *);
const char *mp_name(MPZip *, size_t);
// Caller owns the returned bytes. No archive member is written to disk.
void *mp_read(MPZip *, size_t, size_t *length);
void mp_close(MPZip *);
