// Developer-only sampler, never built into Inkbar. Reads only process resource counters.
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

static struct rusage_info_v6 sample(int pid) {
    struct rusage_info_v6 info = {0};
    if (proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&info) != 0) {
        perror("proc_pid_rusage");
        exit(1);
    }
    return info;
}

int main(int argc, char **argv) {
    int pid = argc == 3 ? atoi(argv[1]) : 0;
    int seconds = argc == 3 ? atoi(argv[2]) : 0;
    char name[256] = {0};
    if (pid <= 0 || seconds < 1 || seconds > 3600 ||
        proc_name(pid, name, sizeof(name)) <= 0 || strcmp(name, "Inkbar") != 0) {
        fprintf(stderr, "Usage: measure-idle <Inkbar PID> <seconds 1..3600>\n");
        return 2;
    }
    mach_timebase_info_data_t clock;
    mach_timebase_info(&clock);
    double durationOfTick = (double)clock.numer / clock.denom / 1e9;
    struct rusage_info_v6 before = sample(pid);
    uint64_t start = mach_absolute_time();
    sleep(seconds);
    struct rusage_info_v6 after = sample(pid);
    if (before.ri_proc_start_abstime != after.ri_proc_start_abstime) return 1;
    double elapsed = (mach_absolute_time() - start) * durationOfTick;
    double cpu = (after.ri_user_time - before.ri_user_time + after.ri_system_time -
                  before.ri_system_time) * durationOfTick;
    printf("Time %.3f s, CPU %.3f ms (%.5f%% of a core)\n", elapsed, 1000*cpu, 100*cpu/elapsed);
    printf("Physical footprint %.2f -> %.2f MiB (resident %.2f MiB)\n",
           before.ri_phys_footprint / 1048576., after.ri_phys_footprint / 1048576.,
           after.ri_resident_size / 1048576.);
    printf("Package idle wakeups %llu, interrupt wakeups %llu\n",
           after.ri_pkg_idle_wkups - before.ri_pkg_idle_wkups,
           after.ri_interrupt_wkups - before.ri_interrupt_wkups);
    printf("Disk reads %llu bytes, writes %llu bytes\n",
           after.ri_diskio_bytesread - before.ri_diskio_bytesread,
           after.ri_diskio_byteswritten - before.ri_diskio_byteswritten);
    if (after.ri_energy_nj > before.ri_energy_nj) {
        printf("Kernel process energy estimate %.4f mJ\n",
               (after.ri_energy_nj - before.ri_energy_nj) / 1000000.);
    }
    return 0;
}
