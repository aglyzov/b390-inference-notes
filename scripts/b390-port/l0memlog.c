// l0memlog.so: logs the Level Zero memory calls a process makes through the loader, with their pointers.
// Built for the 2026-12-29 investigation of the staging buffer the card lost the mapping of (memory.md, "01:30"):
// LD_PRELOAD it and name the log in B70_L0MEM_LOG; a line a call, "<ms since the first call> <tid> <call> ...".
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#include <level_zero/ze_api.h>

static int fd = -2;
static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER;
static long long t0;

static long long ms(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  long long now = ts.tv_sec * 1000LL + ts.tv_nsec / 1000000;
  if (!t0) t0 = now;
  return now - t0;
}

static void logf_(const char *fmt, ...) {
  pthread_mutex_lock(&mu);
  if (fd == -2) {
    const char *p = getenv("B70_L0MEM_LOG");
    fd = (p && *p) ? open(p, O_WRONLY | O_CREAT | O_APPEND, 0644) : -1;
  }
  if (fd >= 0) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    int n = snprintf(buf, sizeof buf, "%lld %zu ", ms(), (size_t)pthread_self() % 100000);
    n += vsnprintf(buf + n, sizeof buf - n, fmt, ap);
    va_end(ap);
    n += snprintf(buf + n, sizeof buf - n, "\n");
    if (write(fd, buf, n) < 0) { /* nothing to do: a log */ }
  }
  pthread_mutex_unlock(&mu);
}
#define LOG(...) logf_(__VA_ARGS__)

#define REAL(name) static __typeof__(name) *real_##name
#define GET(name) real_##name = (__typeof__(&name))dlsym(RTLD_NEXT, #name)
REAL(zeMemAllocDevice); REAL(zeMemAllocHost); REAL(zeMemAllocShared); REAL(zeMemFree);
REAL(zeVirtualMemReserve); REAL(zeVirtualMemMap); REAL(zeVirtualMemUnmap); REAL(zeVirtualMemFree);
REAL(zePhysicalMemCreate); REAL(zePhysicalMemDestroy); REAL(zePhysicalMemGetProperties); REAL(zeVirtualMemQueryPageSize);
__attribute__((constructor)) static void init(void) {
  GET(zeMemAllocDevice); GET(zeMemAllocHost); GET(zeMemAllocShared); GET(zeMemFree);
  GET(zeVirtualMemReserve); GET(zeVirtualMemMap); GET(zeVirtualMemUnmap); GET(zeVirtualMemFree);
  GET(zePhysicalMemCreate); GET(zePhysicalMemDestroy); GET(zePhysicalMemGetProperties); GET(zeVirtualMemQueryPageSize);
}

ze_result_t zeMemAllocDevice(ze_context_handle_t c, const ze_device_mem_alloc_desc_t *d, size_t size, size_t align,
                             ze_device_handle_t dev, void **pptr) {
  ze_result_t r = real_zeMemAllocDevice(c, d, size, align, dev, pptr);
  LOG("zeMemAllocDevice size=%zu align=%zu -> %p r=0x%x", size, align, r == ZE_RESULT_SUCCESS ? *pptr : 0, r);
  return r;
}
ze_result_t zeMemAllocHost(ze_context_handle_t c, const ze_host_mem_alloc_desc_t *d, size_t size, size_t align,
                           void **pptr) {
  ze_result_t r = real_zeMemAllocHost(c, d, size, align, pptr);
  LOG("zeMemAllocHost size=%zu align=%zu -> %p r=0x%x", size, align, r == ZE_RESULT_SUCCESS ? *pptr : 0, r);
  return r;
}
ze_result_t zeMemAllocShared(ze_context_handle_t c, const ze_device_mem_alloc_desc_t *d,
                             const ze_host_mem_alloc_desc_t *h, size_t size, size_t align, ze_device_handle_t dev,
                             void **pptr) {
  ze_result_t r = real_zeMemAllocShared(c, d, h, size, align, dev, pptr);
  LOG("zeMemAllocShared size=%zu align=%zu -> %p r=0x%x", size, align, r == ZE_RESULT_SUCCESS ? *pptr : 0, r);
  return r;
}
ze_result_t zeMemFree(ze_context_handle_t c, void *p) {
  LOG("zeMemFree %p (before)", p);
  ze_result_t r = real_zeMemFree(c, p);
  LOG("zeMemFree %p r=0x%x", p, r);
  return r;
}
ze_result_t zeVirtualMemReserve(ze_context_handle_t c, const void *start, size_t size, void **ppa) {
  ze_result_t r = real_zeVirtualMemReserve(c, start, size, ppa);
  LOG("zeVirtualMemReserve start=%p size=%zu -> %p r=0x%x", start, size, r == ZE_RESULT_SUCCESS ? *ppa : 0, r);
  return r;
}
ze_result_t zeVirtualMemMap(ze_context_handle_t c, const void *va, size_t size, ze_physical_mem_handle_t ph,
                            size_t offset, ze_memory_access_attribute_t attr) {
  ze_result_t r = real_zeVirtualMemMap(c, va, size, ph, offset, attr);
  LOG("zeVirtualMemMap va=%p size=%zu phys=%p off=%zu attr=%d r=0x%x", va, size, (void *)ph, offset, attr, r);
  return r;
}
ze_result_t zeVirtualMemUnmap(ze_context_handle_t c, const void *va, size_t size) {
  LOG("zeVirtualMemUnmap va=%p size=%zu (before)", va, size);
  ze_result_t r = real_zeVirtualMemUnmap(c, va, size);
  LOG("zeVirtualMemUnmap va=%p size=%zu r=0x%x", va, size, r);
  return r;
}
ze_result_t zeVirtualMemFree(ze_context_handle_t c, const void *va, size_t size) {
  LOG("zeVirtualMemFree va=%p size=%zu (before)", va, size);
  ze_result_t r = real_zeVirtualMemFree(c, va, size);
  LOG("zeVirtualMemFree va=%p size=%zu r=0x%x", va, size, r);
  return r;
}
ze_result_t zePhysicalMemCreate(ze_context_handle_t c, ze_device_handle_t dev, ze_physical_mem_desc_t *pd,
                                ze_physical_mem_handle_t *ph) {
  ze_result_t r = real_zePhysicalMemCreate(c, dev, pd, ph);
  LOG("zePhysicalMemCreate size=%zu -> %p r=0x%x", pd ? pd->size : 0, r == ZE_RESULT_SUCCESS ? (void *)*ph : 0, r);
  return r;
}
ze_result_t zePhysicalMemDestroy(ze_context_handle_t c, ze_physical_mem_handle_t ph) {
  LOG("zePhysicalMemDestroy phys=%p (before)", (void *)ph);
  ze_result_t r = real_zePhysicalMemDestroy(c, ph);
  LOG("zePhysicalMemDestroy phys=%p r=0x%x", (void *)ph, r);
  return r;
}
ze_result_t zePhysicalMemGetProperties(ze_context_handle_t c, ze_physical_mem_handle_t ph,
                                       ze_physical_mem_properties_t *p) {
  ze_result_t r = real_zePhysicalMemGetProperties(c, ph, p);
  LOG("zePhysicalMemGetProperties phys=%p r=0x%x", (void *)ph, r);
  return r;
}
ze_result_t zeVirtualMemQueryPageSize(ze_context_handle_t c, ze_device_handle_t dev, size_t size, size_t *ps) {
  ze_result_t r = real_zeVirtualMemQueryPageSize(c, dev, size, ps);
  LOG("zeVirtualMemQueryPageSize size=%zu -> %zu r=0x%x", size, r == ZE_RESULT_SUCCESS ? *ps : 0, r);
  return r;
}
