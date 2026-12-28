// Level Zero device allocations with /proc/meminfo read at each step: where the pages came from (free memory or the
// driver's pool) and what memory stalls they caused.
// usage: poolprobe <allocations> <GiB each> [fill]      ("fill": the GPU then writes every buffer from a host copy)
#include <level_zero/ze_api.h>

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static void ck(ze_result_t r, const char* what) {
  if (r != ZE_RESULT_SUCCESS) {
    std::fprintf(stderr, "%s failed: 0x%x\n", what, r);
    std::exit(1);
  }
}
static long meminfo(const char* key) {  // the line's figure in KiB
  FILE* f = std::fopen("/proc/meminfo", "r");
  if (!f) return 0;
  char line[256];
  long v = 0;
  const size_t n = std::strlen(key);
  while (std::fgets(line, sizeof line, f))
    if (std::strncmp(line, key, n) == 0) {
      v = std::atol(line + n);
      break;
    }
  std::fclose(f);
  return v;
}
static long long stall_ms() {  // /proc/pressure/memory "full total": microseconds every task spent fully stalled
  FILE* f = std::fopen("/proc/pressure/memory", "r");
  if (!f) return 0;
  char line[256];
  long long v = 0;
  while (std::fgets(line, sizeof line, f))
    if (std::strncmp(line, "full", 4) == 0) {
      const char* p = std::strstr(line, "total=");
      if (p) v = std::atoll(p + 6);
    }
  std::fclose(f);
  return v / 1000;
}
static const auto t0 = std::chrono::steady_clock::now();
static void state(const char* tag) {
  std::printf("%6.2f s  %-20s MemAvailable %6.2f  MemFree %6.2f  GPUActive %6.2f  pool %6.2f GiB  stalls %lld ms\n",
              std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count(), tag,
              meminfo("MemAvailable:") / 1048576.0, meminfo("MemFree:") / 1048576.0,
              meminfo("GPUActive:") / 1048576.0, meminfo("GPUReclaim:") / 1048576.0, stall_ms());
  std::fflush(stdout);
}

int main(int argc, char** argv) {
  if (argc < 3) {
    std::fprintf(stderr, "usage: poolprobe <allocations> <GiB each> [fill]\n");
    return 2;
  }
  const int count = std::atoi(argv[1]);
  const size_t bytes = size_t(std::strtoull(argv[2], nullptr, 10)) << 30;
  ck(zeInit(ZE_INIT_FLAG_GPU_ONLY), "zeInit");
  uint32_t n = 1;
  ze_driver_handle_t drv{};
  ck(zeDriverGet(&n, &drv), "zeDriverGet");
  ze_device_handle_t dev{};
  n = 1;
  ck(zeDeviceGet(drv, &n, &dev), "zeDeviceGet");
  ze_context_desc_t cd{};
  cd.stype = ZE_STRUCTURE_TYPE_CONTEXT_DESC;
  ze_context_handle_t ctx{};
  ck(zeContextCreate(drv, &cd, &ctx), "zeContextCreate");
  state("before");
  std::vector<void*> ptrs;
  for (int i = 0; i < count; ++i) {
    ze_device_mem_alloc_desc_t dd{};
    dd.stype = ZE_STRUCTURE_TYPE_DEVICE_MEM_ALLOC_DESC;
    void* p = nullptr;
    const ze_result_t r = zeMemAllocDevice(ctx, &dd, bytes, 4096, dev, &p);
    char tag[48];
    if (r != ZE_RESULT_SUCCESS) {
      std::snprintf(tag, sizeof tag, "FAILED (0x%x)", r);
      state(tag);
      break;
    }
    ptrs.push_back(p);
    std::snprintf(tag, sizeof tag, "allocated %d", i + 1);
    state(tag);
  }
  if (argc > 3 && !ptrs.empty()) {
    ze_command_queue_desc_t qd{};
    qd.stype = ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC;
    ze_command_queue_handle_t q{};
    ck(zeCommandQueueCreate(ctx, dev, &qd, &q), "zeCommandQueueCreate");
    ze_command_list_desc_t ld{};
    ld.stype = ZE_STRUCTURE_TYPE_COMMAND_LIST_DESC;
    ze_command_list_handle_t cl{};
    ck(zeCommandListCreate(ctx, dev, &ld, &cl), "zeCommandListCreate");
    ze_host_mem_alloc_desc_t hd{};
    hd.stype = ZE_STRUCTURE_TYPE_HOST_MEM_ALLOC_DESC;
    const size_t chunk = size_t(64) << 20;
    void* stage = nullptr;
    ck(zeMemAllocHost(ctx, &hd, chunk, 4096, &stage), "zeMemAllocHost");
    std::memset(stage, 1, chunk);
    for (void* p : ptrs)
      for (size_t off = 0; off < bytes; off += chunk)
        ck(zeCommandListAppendMemoryCopy(cl, static_cast<char*>(p) + off, stage, chunk, nullptr, 0, nullptr), "copy");
    ck(zeCommandListClose(cl), "zeCommandListClose");
    ck(zeCommandQueueExecuteCommandLists(q, 1, &cl, nullptr), "zeCommandQueueExecuteCommandLists");
    ck(zeCommandQueueSynchronize(q, UINT64_MAX), "zeCommandQueueSynchronize");
    state("written by the GPU");
  }
  for (void* p : ptrs) ck(zeMemFree(ctx, p), "zeMemFree");
  state("freed");
  return 0;
}
