// Unprivileged GPUReclaim pressure helper.
// Touches anonymous memory in steps until the Xe GPU page pool (GPUReclaim)
// has shrunk or MemAvailable approaches a safety floor, then frees everything.
// The floor matters: with little page cache the kernel returns the pool only once
// MemAvailable is down to about 7.6 GiB (measured on kernel 7.4), so a floor of 8 GiB
// stopped one step short and left the pool as it was.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <sys/mman.h>

#define STEP (256u << 20)
#define FLOOR_GIB 4ull

static uint64_t meminfo(const char *key) {
    FILE *f = fopen("/proc/meminfo", "r");
    if (!f) return 0;
    char line[256];
    uint64_t v = 0;
    while (fgets(line, sizeof line, f)) {
        if (strncmp(line, key, strlen(key)) == 0) {
            sscanf(line + strlen(key), "%lu", &v);
            break;
        }
    }
    fclose(f);
    return v << 10;
}

static double psi_full_some(void) {
    FILE *f = fopen("/proc/pressure/memory", "r");
    if (!f) return 0;
    char line[256];
    double v = 0;
    while (fgets(line, sizeof line, f)) {
        if (strncmp(line, "full", 4) == 0) {
            char *p = strstr(line, "avg10=");
            if (p) sscanf(p + 6, "%lf", &v);
        }
    }
    fclose(f);
    return v;
}

static void nap(long ms) {
    struct timespec t = {0, ms * 1000000L};
    nanosleep(&t, NULL);
}

int main(void) {
    uint64_t gib = 1ull << 30;
    uint64_t avail0 = meminfo("MemAvailable:"), rec0 = meminfo("GPUReclaim:");
    printf("start: MemAvailable %.2f GiB, GPUReclaim %.2f GiB\n", avail0 / (double)gib, rec0 / (double)gib);
    void **blocks = NULL;
    size_t n = 0;
    for (;;) {
        uint64_t avail = meminfo("MemAvailable:"), rec = meminfo("GPUReclaim:");
        if (avail < FLOOR_GIB * gib) { printf("floor reached\n"); break; }
        if (rec < 512ull << 20) { printf("GPUReclaim drained\n"); break; }
        double psi = psi_full_some();
        if (psi > 20.0) { printf("heavy stall (PSI full %.1f%%)\\n", psi); break; }
        void *p = mmap(NULL, STEP, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (p == MAP_FAILED) { printf("mmap failed\n"); break; }
        memset(p, 1, STEP);
        void **tmp = realloc(blocks, (n + 1) * sizeof *blocks);
        if (!tmp) { munmap(p, STEP); break; }
        blocks = tmp;
        blocks[n++] = p;
        if ((n & 7) == 0) {
            printf("  touched %zu MiB: MemAvailable %.2f GiB, GPUReclaim %.2f GiB, PSI some-full %.2f%%\n",
                   n * (STEP >> 20), avail / (double)gib, rec / (double)gib, psi_full_some());
            fflush(stdout);
        }
        nap(40);  // let kswapd / the xe shrinker catch up between steps
    }
    for (size_t i = 0; i < n; i++) munmap(blocks[i], STEP);
    free(blocks);
    nap(500);
    printf("end:   MemAvailable %.2f GiB, GPUReclaim %.2f GiB (freed %zu MiB)\n",
           meminfo("MemAvailable:") / (double)gib, meminfo("GPUReclaim:") / (double)gib, n * (STEP >> 20));
    return 0;
}
