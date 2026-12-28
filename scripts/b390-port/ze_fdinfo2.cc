// Print this process's drm-* byte counters at each step of allocating, using and freeing 256 MiB of device memory.
#include <level_zero/ze_api.h>
#include <cstdio>
#include <cstring>
#include <map>
#include <string>
#include <thread>
#include <vector>
static void show(const char* tag) {
  for (int fd = 0; fd < 256; ++fd) {
    char path[64]; snprintf(path, sizeof path, "/proc/self/fdinfo/%d", fd);
    if (FILE* f = fopen(path, "r")) {
      char line[512]; std::string out; bool drm = false;
      while (fgets(line, sizeof line, f)) {
        if (!strncmp(line, "drm-driver", 10)) drm = true;
        if (!strncmp(line, "drm-", 4) && (strstr(line, "-gtt:") || strstr(line, "-system:")) && !strstr(line, "shared") && !strstr(line, "purgeable")) {
          char key[64] = {0}, val[64] = {0}, unit[16] = {0};
          if (sscanf(line, "%63[^:]: %63s %15s", key, val, unit) >= 2) {
            double v = atof(val); if (!strcmp(unit, "MiB")) v *= 1024; else if (!strcmp(unit, "GiB")) v *= 1048576; else if (!strcmp(unit, "")) v /= 1024.0;
            char buf[96]; snprintf(buf, sizeof buf, "%s=%.0f ", key + 4, v); out += buf;
          }
        }
      }
      fclose(f);
      if (drm && !out.empty()) printf("%-30s %s (MiB)\n", tag, out.c_str());
    }
  }
  fflush(stdout);
}
int main() {
  const size_t bytes = size_t(256) << 20;
  zeInit(ZE_INIT_FLAG_GPU_ONLY);
  uint32_t nd = 0; zeDriverGet(&nd, nullptr); std::vector<ze_driver_handle_t> drivers(nd); zeDriverGet(&nd, drivers.data());
  uint32_t n = 0; zeDeviceGet(drivers[0], &n, nullptr); std::vector<ze_device_handle_t> devs(n); zeDeviceGet(drivers[0], &n, devs.data());
  show("after zeInit");
  ze_context_desc_t cd{}; cd.stype = ZE_STRUCTURE_TYPE_CONTEXT_DESC; ze_context_handle_t ctx = nullptr; zeContextCreate(drivers[0], &cd, &ctx);
  show("after context");
  void* p = nullptr;
  ze_device_mem_alloc_desc_t dd{}; dd.stype = ZE_STRUCTURE_TYPE_DEVICE_MEM_ALLOC_DESC;
  ze_result_t r = zeMemAllocDevice(ctx, &dd, bytes, 64, devs[0], &p);
  printf("alloc 256 MiB: 0x%x\n", r);
  show("after alloc, unused");
  ze_command_queue_desc_t qd{}; qd.stype = ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC;
  ze_command_list_handle_t list = nullptr; zeCommandListCreateImmediate(ctx, devs[0], &qd, &list);
  show("after an immediate list");
  const uint32_t zero = 0;
  zeCommandListAppendMemoryFill(list, p, &zero, 4, bytes, nullptr, 0, nullptr);
  zeCommandListHostSynchronize(list, 60u * 1000 * 1000 * 1000);
  show("after a GPU fill");
  std::this_thread::sleep_for(std::chrono::seconds(1));
  show("a second later");
  zeMemFree(ctx, p);
  show("after free");
  return 0;
}
