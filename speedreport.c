// the emulation speed messages for the server programs (see speedreport.h)

#include <stdio.h>
#include <stdint.h>
#include <time.h>

#include "memio_driver.h"
#include "speedreport.h"

static const char *g_name = "server";
static uint8_t g_speed = 0;		// IO_SPEED as last seen
static int g_changed = 0;		// it has changed during the run
static long g_since_cycles;		// the cycle count when it last changed
static struct timespec g_since;		// and the time

void speed_report_name(const char *a_name)
{
	g_name = a_name;
}

void speed_report_track(long a_cycles)
{
	uint8_t l_speed = mem_driver_buffer()[IOSTART + IO_SPEED];
	if (l_speed == g_speed)
		return;
	g_speed = l_speed;
	g_changed = 1;
	g_since_cycles = a_cycles;
	clock_gettime(CLOCK_MONOTONIC, &g_since);
	if (l_speed)
		printf("%s: IO_SPEED is now %d MHz\n", g_name, l_speed);
	else
		printf("%s: IO_SPEED is now 0 (full speed)\n", g_name);
	fflush(stdout);
}

void speed_report(long a_cycles, double a_whole_mhz)
{
	struct timespec l_now;
	double l_secs = 0;
	clock_gettime(CLOCK_MONOTONIC, &l_now);
	if (g_changed)
		l_secs = (l_now.tv_sec - g_since.tv_sec) + (l_now.tv_nsec - g_since.tv_nsec) / 1e9;
	if (l_secs > 0)
		printf("%s: estimated emulation speed: %fMhz (IO_SPEED %d%s, over the last %.1f seconds)\n",
			g_name, (a_cycles - g_since_cycles) / l_secs / 1e6, g_speed,
			g_speed ? " MHz" : ": full speed", l_secs);
	else
		printf("%s: estimated emulation speed: %fMhz\n", g_name, a_whole_mhz);
	printf("%s: average over the whole run: %fMhz\n", g_name, a_whole_mhz);
}
