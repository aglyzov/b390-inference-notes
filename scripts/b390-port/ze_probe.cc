// Read-only Level Zero identity probe (queries only: no memory, no kernel), written against the installed ze_api.h.
#include <level_zero/ze_api.h>
#include <cstdio>
#include <vector>
static const char* rn(ze_result_t r) { static char b[32]; snprintf(b, sizeof b, "0x%08X", (unsigned)r); return b; }
#define CK(x) do { ze_result_t r_ = (x); if (r_ != ZE_RESULT_SUCCESS) { printf("FAIL %s -> %s\n", #x, rn(r_)); return 1; } } while (0)
int main() {
  CK(zeInit(ZE_INIT_FLAG_GPU_ONLY));
  uint32_t nd = 0; CK(zeDriverGet(&nd, nullptr));
  std::vector<ze_driver_handle_t> drivers(nd); CK(zeDriverGet(&nd, drivers.data()));
  printf("drivers: %u\n", nd);
  for (auto dr : drivers) {
    ze_driver_properties_t dp{}; dp.stype = ZE_STRUCTURE_TYPE_DRIVER_PROPERTIES;
    if (zeDriverGetProperties(dr, &dp) == ZE_RESULT_SUCCESS)
      printf("driver version raw 0x%08X (build %u above base 0x01030000)\n", dp.driverVersion, dp.driverVersion - 0x01030000u);
    uint32_t n = 0; CK(zeDeviceGet(dr, &n, nullptr));
    std::vector<ze_device_handle_t> devs(n); CK(zeDeviceGet(dr, &n, devs.data()));
    printf("devices: %u\n", n);
    for (uint32_t i = 0; i < n; ++i) {
      ze_device_ip_version_ext_t ip{}; ip.stype = ZE_STRUCTURE_TYPE_DEVICE_IP_VERSION_EXT;
      ze_device_properties_t p{}; p.stype = ZE_STRUCTURE_TYPE_DEVICE_PROPERTIES; p.pNext = &ip;
      CK(zeDeviceGetProperties(devs[i], &p));
      const char* ty = p.type == ZE_DEVICE_TYPE_GPU ? "GPU" : p.type == ZE_DEVICE_TYPE_CPU ? "CPU" : p.type == ZE_DEVICE_TYPE_MCA ? "MCA" : "?";
      printf("device %u: \"%s\" type %s vendor 0x%04X device 0x%04X subdeviceId %u flags 0x%X\n", i, p.name, ty, p.vendorId, p.deviceId, p.subdeviceId, p.flags);
      if (p.type != ZE_DEVICE_TYPE_GPU) continue;
      printf("  ipVersion 0x%08X (%u.%u.%u) | slices %u x subslices %u = %u Xe cores | EUs/subslice %u, threads/EU %u, SIMD%u | EU %u\n",
             ip.ipVersion, ip.ipVersion >> 20, (ip.ipVersion >> 12) & 0xff, ip.ipVersion & 0xfff,
             p.numSlices, p.numSubslicesPerSlice, p.numSlices * p.numSubslicesPerSlice, p.numEUsPerSubslice, p.numThreadsPerEU, p.physicalEUSimdWidth,
             p.numSlices * p.numSubslicesPerSlice * p.numEUsPerSubslice);
      printf("  core clock %u MHz | maxMemAllocSize %.2f GiB | maxHardwareContexts %u | maxCommandQueuePriority %u | timerResolution %llu ns | timestampValidBits %u, kernel %u\n",
             (unsigned)(p.coreClockRate / 1000000), p.maxMemAllocSize / 1073741824.0, p.maxHardwareContexts, p.maxCommandQueuePriority,
             (unsigned long long)p.timerResolution, p.timestampValidBits, p.kernelTimestampValidBits);
      uint32_t nm = 0; CK(zeDeviceGetMemoryProperties(devs[i], &nm, nullptr));
      std::vector<ze_device_memory_properties_t> mp(nm);
      for (auto& m : mp) m.stype = ZE_STRUCTURE_TYPE_DEVICE_MEMORY_PROPERTIES;
      if (nm) CK(zeDeviceGetMemoryProperties(devs[i], &nm, mp.data()));
      for (uint32_t k = 0; k < nm; ++k)
        printf("  memory %u: \"%s\" flags 0x%X maxClockRate %u MHz? maxBusWidth %u total %.2f GiB\n", k, mp[k].name, mp[k].flags, mp[k].maxClockRate, mp[k].maxBusWidth, mp[k].totalSize / 1073741824.0);
      ze_device_compute_properties_t c{}; c.stype = ZE_STRUCTURE_TYPE_DEVICE_COMPUTE_PROPERTIES;
      CK(zeDeviceGetComputeProperties(devs[i], &c));
      printf("  compute: maxTotalGroupSize %u, maxGroupSize %ux%ux%u, maxGroupCount %ux%ux%u, maxSharedLocalMemory %u KiB, subgroup sizes:", c.maxTotalGroupSize,
             c.maxGroupSizeX, c.maxGroupSizeY, c.maxGroupSizeZ, c.maxGroupCountX, c.maxGroupCountY, c.maxGroupCountZ, c.maxSharedLocalMemory / 1024);
      for (uint32_t k = 0; k < c.numSubGroupSizes && k < ZE_SUBGROUPSIZE_COUNT; ++k) printf(" %u", c.subGroupSizes[k]);
      printf("\n");
      ze_device_module_properties_t m{}; m.stype = ZE_STRUCTURE_TYPE_DEVICE_MODULE_PROPERTIES;
      CK(zeDeviceGetModuleProperties(devs[i], &m));
      printf("  module: spirvVersionSupported 0x%X, flags 0x%X (fp16 %d fp64 %d int64atomics %d dp4a %d), fp16flags 0x%X fp32flags 0x%X fp64flags 0x%X, maxArgumentsSize %u bytes, printfBuffer %u\n",
             m.spirvVersionSupported, (unsigned)m.flags, !!(m.flags & ZE_DEVICE_MODULE_FLAG_FP16), !!(m.flags & ZE_DEVICE_MODULE_FLAG_FP64),
             !!(m.flags & ZE_DEVICE_MODULE_FLAG_INT64_ATOMICS), !!(m.flags & ZE_DEVICE_MODULE_FLAG_DP4A), (unsigned)m.fp16flags, (unsigned)m.fp32flags, (unsigned)m.fp64flags,
             m.maxArgumentsSize, m.printfBufferSize);
      uint32_t nc = 0; if (zeDeviceGetCacheProperties(devs[i], &nc, nullptr) == ZE_RESULT_SUCCESS && nc) {
        std::vector<ze_device_cache_properties_t> cp(nc);
        for (auto& x : cp) x.stype = ZE_STRUCTURE_TYPE_DEVICE_CACHE_PROPERTIES;
        if (zeDeviceGetCacheProperties(devs[i], &nc, cp.data()) == ZE_RESULT_SUCCESS)
          for (auto& x : cp) printf("  cache: flags 0x%X, size %.2f MiB\n", (unsigned)x.flags, x.cacheSize / 1048576.0);
      }
      ze_device_image_properties_t im{}; im.stype = ZE_STRUCTURE_TYPE_DEVICE_IMAGE_PROPERTIES;
      if (zeDeviceGetImageProperties(devs[i], &im) == ZE_RESULT_SUCCESS)
        printf("  image: maxImageDims2D %ux%u, maxReadImageArgs %u\n", im.maxImageDims2D, im.maxImageDims2D, im.maxReadImageArgs);
      uint32_t nq = 0; CK(zeDeviceGetCommandQueueGroupProperties(devs[i], &nq, nullptr));
      std::vector<ze_command_queue_group_properties_t> qp(nq);
      for (auto& q : qp) q.stype = ZE_STRUCTURE_TYPE_COMMAND_QUEUE_GROUP_PROPERTIES;
      if (nq) CK(zeDeviceGetCommandQueueGroupProperties(devs[i], &nq, qp.data()));
      for (uint32_t k = 0; k < nq; ++k)
        printf("  queue group %u: flags 0x%X (%s%s%s) numQueues %u maxMemoryFillPatternSize %zu\n", k, (unsigned)qp[k].flags,
               (qp[k].flags & ZE_COMMAND_QUEUE_GROUP_PROPERTY_FLAG_COMPUTE) ? "compute " : "",
               (qp[k].flags & ZE_COMMAND_QUEUE_GROUP_PROPERTY_FLAG_COPY) ? "copy " : "",
               (qp[k].flags & ZE_COMMAND_QUEUE_GROUP_PROPERTY_FLAG_COOPERATIVE_KERNELS) ? "cooperative " : "", qp[k].numQueues, qp[k].maxMemoryFillPatternSize);
      ze_pci_ext_properties_t pc{}; pc.stype = ZE_STRUCTURE_TYPE_PCI_EXT_PROPERTIES;
      if (zeDevicePciGetPropertiesExt(devs[i], &pc) == ZE_RESULT_SUCCESS)
        printf("  pci: %04x:%02x:%02x.%x\n", pc.address.domain, pc.address.bus, pc.address.device, pc.address.function);
    }
  }
  printf("probe done\n");
  return 0;
}
