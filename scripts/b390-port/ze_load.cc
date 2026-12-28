// Load one compiled kernel binary on a GPU and report what the runtime makes of it; optionally launch it once.
//   ze_load <file.bin> [kernel] [--launch]
// Without a kernel name (or with --props) every kernel in the module is listed with its properties.
#include <level_zero/ze_api.h>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
static const char* rn(ze_result_t r) { static char b[32]; snprintf(b, sizeof b, "%d", (int)r); return b; }
static std::string log_text(ze_module_build_log_handle_t log) {
  size_t n = 0; std::string t;
  if (!log) return t;
  zeModuleBuildLogGetString(log, &n, nullptr); t.resize(n);
  zeModuleBuildLogGetString(log, &n, t.data()); zeModuleBuildLogDestroy(log);
  while (!t.empty() && (t.back() == '\n' || t.back() == '\0')) t.pop_back();
  return t;
}
int main(int argc, char** argv) {
  if (argc < 2) { std::fprintf(stderr, "usage: ze_load <file.bin> [kernel] [--launch]\n"); return 2; }
  const std::string file = argv[1];
  std::string kernel; bool launch = false;
  for (int i = 2; i < argc; ++i) { if (!std::strcmp(argv[i], "--launch")) launch = true; else kernel = argv[i]; }
  std::ifstream f(file, std::ios::binary);
  if (!f) { std::printf("OPEN_FAIL %s\n", file.c_str()); return 3; }
  const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  ze_result_t r = zeInit(ZE_INIT_FLAG_GPU_ONLY);
  if (r != ZE_RESULT_SUCCESS) { std::printf("ZEINIT_FAIL %s\n", rn(r)); return 4; }
  uint32_t nd = 0; zeDriverGet(&nd, nullptr); std::vector<ze_driver_handle_t> drivers(nd); zeDriverGet(&nd, drivers.data());
  uint32_t n = 0; zeDeviceGet(drivers[0], &n, nullptr); std::vector<ze_device_handle_t> devs(n); zeDeviceGet(drivers[0], &n, devs.data());
  ze_device_handle_t dev = nullptr;
  for (auto d : devs) { ze_device_properties_t p{}; p.stype = ZE_STRUCTURE_TYPE_DEVICE_PROPERTIES; zeDeviceGetProperties(d, &p); if (p.type == ZE_DEVICE_TYPE_GPU) { dev = d; break; } }
  ze_context_desc_t cd{}; cd.stype = ZE_STRUCTURE_TYPE_CONTEXT_DESC; ze_context_handle_t ctx = nullptr;
  if (zeContextCreate(drivers[0], &cd, &ctx) != ZE_RESULT_SUCCESS) { std::printf("CONTEXT_FAIL\n"); return 4; }
  ze_module_desc_t md{}; md.stype = ZE_STRUCTURE_TYPE_MODULE_DESC; md.format = ZE_MODULE_FORMAT_NATIVE;
  md.inputSize = bytes.size(); md.pInputModule = bytes.data();
  ze_module_handle_t mod = nullptr; ze_module_build_log_handle_t log = nullptr;
  r = zeModuleCreate(ctx, dev, &md, &mod, &log);
  const std::string lt = log_text(log);
  if (r != ZE_RESULT_SUCCESS) { std::printf("MODULE_FAIL %s | %s\n", rn(r), lt.substr(0, 600).c_str()); return 1; }
  uint32_t nk = 0; zeModuleGetKernelNames(mod, &nk, nullptr);
  std::vector<const char*> names(nk); zeModuleGetKernelNames(mod, &nk, names.data());
  bool ok = true;
  for (uint32_t i = 0; i < nk; ++i) {
    if (!kernel.empty() && kernel != names[i]) continue;
    ze_kernel_desc_t kd{}; kd.stype = ZE_STRUCTURE_TYPE_KERNEL_DESC; kd.pKernelName = names[i]; ze_kernel_handle_t k = nullptr;
    r = zeKernelCreate(mod, &kd, &k);
    if (r != ZE_RESULT_SUCCESS) { std::printf("KERNEL_FAIL %s %s\n", names[i], rn(r)); ok = false; continue; }
    ze_kernel_properties_t p{}; p.stype = ZE_STRUCTURE_TYPE_KERNEL_PROPERTIES;
    r = zeKernelGetProperties(k, &p);
    if (r != ZE_RESULT_SUCCESS) { std::printf("PROPS_FAIL %s %s\n", names[i], rn(r)); ok = false; continue; }
    std::printf("kernel %-44s group %ux%ux%u (%s) subgroup %u spill %u B private %u B slm %u B\n", names[i], p.requiredGroupSizeX, p.requiredGroupSizeY,
                p.requiredGroupSizeZ,
                p.requiredGroupSizeX ? "required" : "any", p.requiredSubgroupSize, p.spillMemSize, p.privateMemSize, p.localMemSize);
    if (launch && !kernel.empty()) {
      ze_command_queue_desc_t qd{}; qd.stype = ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC; qd.ordinal = 0; qd.mode = ZE_COMMAND_QUEUE_MODE_ASYNCHRONOUS; qd.priority = ZE_COMMAND_QUEUE_PRIORITY_NORMAL;
      ze_command_list_handle_t imm = nullptr;
      r = zeCommandListCreateImmediate(ctx, dev, &qd, &imm);
      if (r != ZE_RESULT_SUCCESS) { std::printf("LIST_FAIL %s\n", rn(r)); return 5; }
      void* out = nullptr; ze_host_mem_alloc_desc_t hd{}; hd.stype = ZE_STRUCTURE_TYPE_HOST_MEM_ALLOC_DESC; hd.flags = ZE_HOST_MEM_ALLOC_FLAG_BIAS_CACHED;
      zeMemAllocHost(ctx, &hd, 4096, 64, &out); std::memset(out, 0, 4096);
      const uint32_t gx = p.requiredGroupSizeX ? p.requiredGroupSizeX : 16;
      zeKernelSetGroupSize(k, gx, 1, 1); void* arg = out; zeKernelSetArgumentValue(k, 0, sizeof(void*), &arg);
      const ze_group_count_t g{1, 1, 1};
      r = zeCommandListAppendLaunchKernel(imm, k, &g, nullptr, 0, nullptr);
      if (r == ZE_RESULT_SUCCESS) r = zeCommandListHostSynchronize(imm, 10ull << 32);
      std::printf("launch -> %s, out[0] = %u\n", rn(r), ((uint32_t*)out)[0]);
      zeMemFree(ctx, out); zeCommandListDestroy(imm);
    }
    zeKernelDestroy(k);
  }
  zeModuleDestroy(mod); zeContextDestroy(ctx);
  const std::string tail = lt.empty() ? "" : " | log: " + lt.substr(0, 400);
  std::printf("%s %s (%u bytes, %u kernels%s)\n", ok ? "LOAD_OK" : "LOAD_PARTIAL", file.c_str(), (unsigned)bytes.size(), nk, tail.c_str());
  return ok ? 0 : 1;
}
