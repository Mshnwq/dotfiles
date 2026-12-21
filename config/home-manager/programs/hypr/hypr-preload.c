// hypr-preload START_HYPRLAND_PID LIST
//
// A cold Hyprland start faults ~150 MB of Mesa, LLVM and friends in piecemeal. Once
// start-hyprland has forked Hyprland, queue those reads all at once, from LIST. Not
// earlier: the reads would delay start-hyprland itself (measured: +0.6 s).
// 30 s later, rewrite LIST with what this Hyprland has mapped in, so it follows updates.
// Line format: OFFSET LENGTH PATH. Only /nix/store files.
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define PAGE 4096UL
#define CHUNK (64 * 1024UL)

static int first_child(const char *pid) {
  char path[96];
  int child = 0;
  snprintf(path, sizeof path, "/proc/%s/task/%s/children", pid, pid);
  for (int i = 0; i < 300 && !child; i++) { // 3 s at most
    FILE *f = fopen(path, "r");
    if (!f) return 0;
    if (fscanf(f, "%d", &child) != 1) child = 0;
    fclose(f);
    if (!child) usleep(10000);
  }
  return child;
}

static void preload(const char *list) {
  FILE *f = fopen(list, "r");
  if (!f) return;
  char path[4096], open_path[4096] = "";
  long off, len;
  int fd = -1;
  while (fscanf(f, "%ld %ld %4095[^\n]", &off, &len, path) == 3) {
    if (strcmp(path, open_path)) {
      if (fd >= 0) close(fd);
      fd = open(path, O_RDONLY | O_CLOEXEC);
      strcpy(open_path, path);
    }
    if (fd >= 0) posix_fadvise(fd, off, len, POSIX_FADV_WILLNEED);
  }
  if (fd >= 0) close(fd);
  fclose(f);
}

static void record(int pid, const char *list) {
  char name[4200], line[4600], path[4096];
  char *out[16384];
  int n = 0, exe = 0;
  snprintf(name, sizeof name, "/proc/%d/maps", pid);
  FILE *maps = fopen(name, "r");
  snprintf(name, sizeof name, "/proc/%d/pagemap", pid);
  int pm = open(name, O_RDONLY);
  if (!maps || pm < 0) return;

  while (fgets(line, sizeof line, maps)) {
    unsigned long a, b, off;
    if (sscanf(line, "%lx-%lx %*s %lx %*s %*s %4095[^\n]", &a, &b, &off, path) != 4 ||
        strncmp(path, "/nix/store/", 11))
      continue;
    long start = -1, end = -1;
    for (unsigned long v = a; v <= b; v += PAGE) {
      uint64_t e = 0;
      if (v < b && pread(pm, &e, 8, v / PAGE * 8) != 8) e = 0;
      long c = (off + (v - a)) / CHUNK * CHUNK;
      int present = v < b && e >> 63;
      if (present && c <= end) {
        end = c + CHUNK;
      } else if (present || v == b) {
        if (start >= 0 && n < 16384 &&
            asprintf(&out[n], "%ld %ld %s\n", start, end - start, path) > 0)
          n++;
        start = c, end = c + CHUNK;
      }
    }
    if (a < 0x700000000000UL) exe = n; // the program itself: lowest addresses
  }
  fclose(maps);
  close(pm);
  if (n < 50) return;

  snprintf(name, sizeof name, "%s.new", list);
  FILE *f = fopen(name, "w");
  if (!f) return;
  // The program first, then the libraries. Those are mapped top down, so the reverse
  // of the address order is the order they load in.
  for (int i = 0; i < exe; i++) fputs(out[i], f);
  for (int i = n - 1; i >= exe; i--) fputs(out[i], f);
  if (fclose(f) == 0) rename(name, list);
}

int main(int argc, char **argv) {
  if (argc != 3) return 2;
  int hyprland = first_child(argv[1]);
  if (!hyprland) return 1;
  preload(argv[2]);
  sleep(30);
  record(hyprland, argv[2]);
  return 0;
}
