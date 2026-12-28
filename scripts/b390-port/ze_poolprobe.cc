// Allocate Level Zero device memory, fill it from the GPU, free it - what /proc/meminfo says at each step.
//   ze_poolprobe <MiB> [seconds to wait between steps]
#include <level_zero/ze_api.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <thread>
#include <vector>
static void show(const char* tag) {
  std::ifstream f("/proc/meminfo");
  std::string l;
  double fr = 0, av = 0, rc = 0, ac = 0;
  while (std::getline(f, l)) {
    auto num = [&](const char* k) { return l.rfind(k, 0) == 0 ? std::atof(l.c_str() + std::strlen(k)) / 1048576.0 : 0.0; };
    fr = std::max(fr, num("MemFree:"));
    av = std::max(av, num("MemAvailable:"));
    rc = std::max(rc, num("GPUReclaim:"));
    ac = std::max(ac, num("GPUActive:"));
  }
  std::printf("%-22s MemFree %7.2f  MemAvailable %7.2f  GPUReclaim %7.2f  GPUActive %6.2f   (GiB)\n", tag, fr, av, rc, ac);
  std::fflush(stdout);
}
int main(int argc, char** argv) {
  const size_t bytes = size_t(argc > 1 ? std::atoll(argv[1]) : 1024) << 20;
  const int pause = argc > 2 ? std::atoi(argv[2]) : 0;
  zeInit(ZE_INIT_FLAG_GPU_ONLY);
  uint32_t nd = 0;
  zeDriverGet(&nd, nullptr);
  std::vector<ze_driver_handle_t> drivers(nd);
  zeDriverGet(&nd, drivers.data());
  uint32_t n = 0;
  zeDeviceGet(drivers[0], &n, nullptr);
  std::vector<ze_device_handle_t> devs(n);
  zeDeviceGet(drivers[0], &n, devs.data());
  ze_device_handle_t dev = nullptr;
  for (auto d : devs) {
    ze_device_properties_t p{};
    p.stype = ZE_STRUCTURE_TYPE_DEVICE_PROPERTIES;
    zeDeviceGetProperties(d, &p);
    if (p.type == ZE_DEVICE_TYPE_GPU) dev = d;
  }
  ze_context_desc_t cd{};
  cd.stype = ZE_STRUCTURE_TYPE_CONTEXT_DESC;
  ze_context_handle_t ctx = nullptr;
  zeContextCreate(drivers[0], &cd, &ctx);
  ze_command_queue_desc_t qd{};
  qd.stype = ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC;
  ze_command_list_handle_t list = nullptr;
  zeCommandListCreateImmediate(ctx, dev, &qd, &list);
  std::printf("%zu MiB of device memory\n", bytes >> 20);
  show("before");
  void* ptr = nullptr;
  ze_device_mem_alloc_desc_t dd{};
  dd.stype = ZE_STRUCTURE_TYPE_DEVICE_MEM_ALLOC_DESC;
  const ze_result_t r = zeMemAllocDevice(ctx, &dd, bytes, 64, dev, &ptr);
  if (r != ZE_RESULT_SUCCESS) {
    std::printf("allocation failed: 0x%x\n", r);
    return 1;
  }
  std::this_thread::sleep_for(std::chrono::seconds(pause));
  show("allocated");
  const uint32_t zero = 0;
  zeCommandListAppendMemoryFill(list, ptr, &zero, sizeof zero, bytes, nullptr, 0, nullptr);
  zeCommandListHostSynchronize(list, 60u * 1000 * 1000 * 1000);
  std::this_thread::sleep_for(std::chrono::seconds(pause));
  show("filled from the GPU");
  zeMemFree(ctx, ptr);
  std::this_thread::sleep_for(std::chrono::seconds(std::max(pause, 1)));
  show("freed");
  return 0;
}
