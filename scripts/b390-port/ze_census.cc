// Load every kernel binary of a directory on the GPU, in one context, and report what the runtime makes of each.
//   ze_census <kernel dir> <out.tsv>
// Per binary: LOAD_OK or its error, whether the runtime compiled it again from the IR it carries instead of running
// the native code (the build log says so), and per kernel the group size, spill, private and SLM bytes.
#include <level_zero/ze_api.h>
#include <algorithm>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>
static std::string log_text(ze_module_build_log_handle_t log) {
  size_t n = 0; std::string t;
  if (!log) return t;
  zeModuleBuildLogGetString(log, &n, nullptr); t.resize(n);
  zeModuleBuildLogGetString(log, &n, t.data()); zeModuleBuildLogDestroy(log);
  for (char& c : t) if (c == '\n' || c == '\t') c = ' ';
  while (!t.empty() && (t.back() == ' ' || t.back() == '\0')) t.pop_back();
  return t;
}
int main(int argc, char** argv) {
  if (argc < 3) { std::fprintf(stderr, "usage: ze_census <dir> <out.tsv>\n"); return 2; }
  const std::string dir = argv[1];
  std::vector<std::string> files;
  if (DIR* d = opendir(dir.c_str())) { for (dirent* e; (e = readdir(d));) if (std::strstr(e->d_name, ".bin")) files.push_back(e->d_name); closedir(d); }
  std::sort(files.begin(), files.end());
  ze_result_t r = zeInit(ZE_INIT_FLAG_GPU_ONLY);
  if (r != ZE_RESULT_SUCCESS) { std::printf("ZEINIT_FAIL %d\n", (int)r); return 4; }
  uint32_t nd = 0; zeDriverGet(&nd, nullptr); std::vector<ze_driver_handle_t> drivers(nd); zeDriverGet(&nd, drivers.data());
  uint32_t n = 0; zeDeviceGet(drivers[0], &n, nullptr); std::vector<ze_device_handle_t> devs(n); zeDeviceGet(drivers[0], &n, devs.data());
  ze_device_handle_t dev = nullptr;
  for (auto d : devs) { ze_device_properties_t p{}; p.stype = ZE_STRUCTURE_TYPE_DEVICE_PROPERTIES; zeDeviceGetProperties(d, &p); if (p.type == ZE_DEVICE_TYPE_GPU) dev = d; }
  ze_context_desc_t cd{}; cd.stype = ZE_STRUCTURE_TYPE_CONTEXT_DESC; ze_context_handle_t ctx = nullptr;
  if (zeContextCreate(drivers[0], &cd, &ctx) != ZE_RESULT_SUCCESS) { std::printf("CONTEXT_FAIL\n"); return 4; }
  FILE* out = std::fopen(argv[2], "w");
  std::fprintf(out, "binary\tstatus\trecompiled\tkernels\tmax_group\tmax_spill\tmax_private\tmax_slm\tlog\n");
  size_t ok = 0, recompiled = 0, failed = 0, nk = 0; uint32_t max_spill = 0, max_private = 0, max_slm = 0;
  for (const std::string& f : files) {
    std::ifstream in(dir + "/" + f, std::ios::binary);
    const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    ze_module_desc_t md{}; md.stype = ZE_STRUCTURE_TYPE_MODULE_DESC; md.format = ZE_MODULE_FORMAT_NATIVE; md.inputSize = bytes.size(); md.pInputModule = bytes.data();
    ze_module_handle_t mod = nullptr; ze_module_build_log_handle_t log = nullptr;
    r = zeModuleCreate(ctx, dev, &md, &mod, &log);
    const std::string lt = log_text(log);
    if (r != ZE_RESULT_SUCCESS) {
      ++failed;
      std::fprintf(out, "%s\tMODULE_FAIL_%d\t?\t0\t0\t0\t0\t0\t%s\n", f.c_str(), (int)r, lt.substr(0, 300).c_str());
      continue;
    }
    const bool re = lt.find("recompiled from IR") != std::string::npos;
    recompiled += re; ++ok;
    uint32_t k = 0; zeModuleGetKernelNames(mod, &k, nullptr);
    std::vector<const char*> names(k); zeModuleGetKernelNames(mod, &k, names.data());
    uint32_t g = 0, sp = 0, pr = 0, sl = 0;
    for (uint32_t i = 0; i < k; ++i) {
      ze_kernel_desc_t kd{}; kd.stype = ZE_STRUCTURE_TYPE_KERNEL_DESC; kd.pKernelName = names[i]; ze_kernel_handle_t h = nullptr;
      if (zeKernelCreate(mod, &kd, &h) != ZE_RESULT_SUCCESS) { std::fprintf(out, "%s\tKERNEL_FAIL\t%d\t%s\n", f.c_str(), (int)re, names[i]); continue; }
      ze_kernel_properties_t p{}; p.stype = ZE_STRUCTURE_TYPE_KERNEL_PROPERTIES;
      if (zeKernelGetProperties(h, &p) == ZE_RESULT_SUCCESS) {
        g = std::max(g, std::max(p.requiredGroupSizeX, std::max(p.requiredGroupSizeY, p.requiredGroupSizeZ)));
        sp = std::max(sp, p.spillMemSize); pr = std::max(pr, p.privateMemSize); sl = std::max(sl, p.localMemSize);
      }
      zeKernelDestroy(h);
    }
    nk += k;
    max_spill = std::max(max_spill, sp); max_private = std::max(max_private, pr); max_slm = std::max(max_slm, sl);
    std::fprintf(out, "%s\tLOAD_OK\t%d\t%u\t%u\t%u\t%u\t%u\t%s\n", f.c_str(), (int)re, k, g, sp, pr, sl, re ? lt.substr(0, 300).c_str() : "");
    zeModuleDestroy(mod);
  }
  std::fclose(out); zeContextDestroy(ctx);
  std::printf("%zu binaries: %zu load, %zu of them compiled again from IR by the runtime, %zu fail; %zu kernel functions\n", files.size(), ok, recompiled, failed, nk);
  std::printf("largest the runtime reports: spill %u B, private %u B, slm %u B a thread or a group\n", max_spill, max_private, max_slm);
  return failed ? 1 : 0;
}
