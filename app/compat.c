#include <mach/mach_time.h>
#include <mbedtls/platform_time.h>

mbedtls_ms_time_t mbedtls_ms_time(void) {
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    return (mbedtls_ms_time_t)((double)mach_absolute_time() * scale.numer / scale.denom / 1000000.);
}

int __isPlatformVersionAtLeast(unsigned platform, unsigned a, unsigned b, unsigned c) {
    (void)platform; (void)c;
    return a < 9 || (a == 9 && b <= 3);
}
int __isOSVersionAtLeast(int a, int b, int c) {
    (void)c;
    return a < 9 || (a == 9 && b <= 3);
}
