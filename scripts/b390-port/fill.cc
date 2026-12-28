// Touches anonymous memory in small pages (no huge pages, so nothing compacts) until MemFree is below a figure,
// holds it for at most `seconds`, then exits.
// 2026-12-25 15:50: with this holding 43 GiB and poolprobe asking for 20 GiB more, the kernel's OOM killer ran and
// systemd stopped the terminal scope it ran in. Run the two only inside a unit of their own (systemd-run --user
// --scope -p OOMPolicy=kill), never from a session's own shell.
// usage: fill <stop at MemFree, GiB> <seconds>
#include <sys/mman.h>
#include <unistd.h>

#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <vector>

static long meminfo(const char* key) {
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

int main(int argc, char** argv) {
  const long floor_kb = long((argc > 1 ? std::atof(argv[1]) : 3.0) * 1048576);
  const int seconds = argc > 2 ? std::atoi(argv[2]) : 150;
  alarm(seconds);  // whatever happens to the parent, the memory is released after this
  const size_t step = size_t(256) << 20;
  std::atomic<bool> stop{false};
  const auto t0 = std::chrono::steady_clock::now();
  auto worker = [&] {
    while (!stop) {
      if (meminfo("MemFree:") <= floor_kb) {
        stop = true;
        break;
      }
      void* p = mmap(nullptr, step, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
      if (p == MAP_FAILED) {
        stop = true;
        break;
      }
      madvise(p, step, MADV_NOHUGEPAGE);
      std::memset(p, 1, step);
    }
  };
  std::vector<std::thread> threads;
  for (int i = 0; i < 4; ++i) threads.emplace_back(worker);
  for (auto& t : threads) t.join();
  std::printf("filler: holding in %.1f s; MemFree %.2f, MemAvailable %.2f, pool %.2f GiB\n",
              std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count(),
              meminfo("MemFree:") / 1048576.0, meminfo("MemAvailable:") / 1048576.0,
              meminfo("GPUReclaim:") / 1048576.0);
  std::fflush(stdout);
  for (;;) pause();
}
