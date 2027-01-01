#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <sys/time.h>
#include <unistd.h>
#include <signal.h>

#include "memio_driver.h"
#include "speedreport.h"
#include "serial.h"
#include "z80_engine.h"

void ctrlc(int)
{
	printf("shutting down memory and io driver...\n");
	mem_driver_shutdown();
	mem_driver_dispose_shared();
	// tell the client: the machine was powered off (IO_POWEROFF), or the server is going
	if (mem_driver_poweroff())
		io_driver_post_forward(IO_CMD_POWEROFF, 0);
	else
		io_driver_post_forward(IO_CMD_SERVERDEAD, 0);
	struct timespec ts;
	ts.tv_sec = 0;
	ts.tv_nsec = 500000000; // 500ms
	nanosleep(&ts, NULL); // wait for client to receiver SERVERDEAD
	io_driver_shutdown();
	exit(0);
}

int main(int argc, char **argv)
{
	struct timespec ts;

	// handle SIGINT
	struct sigaction sa;
	sa.sa_handler = ctrlc;
	sigemptyset(&sa.sa_mask);
	sigaddset(&sa.sa_mask, SIGINT);
	sa.sa_flags = 0;
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGHUP, &sa, NULL);
	if (sigaction(SIGINT, &sa, NULL) < 0) {
		fprintf(stderr, "fatal error: can't catch SIGINT");
		exit(-1);
	}

	printf("starting up memory and io driver..\n");
	mem_driver_startup();
	serial_startup();
	printf("started up memory driver, shmid = %d buffer = %016llX\n", mem_driver_shmid(), (long long)mem_driver_buffer());
	io_driver_startup();
	printf("started up io driver, qid_forward = %d qid_backchannel = %d\n", io_driver_qid_forward(), io_driver_qid_backchannel());
	unsigned char *mem = mem_driver_buffer();
	// wait for client to connect
	io_driver_post_forward(IO_CMD_SERVERALIVE, IO_SERVER_Z80);
	printf("waiting for client to connect...\n");
	io_message_t msg;
	while (io_driver_wait_backchannel(&msg) == -1) {
		ts.tv_sec = 0;
		ts.tv_nsec = 20000000;
		nanosleep(&ts, NULL);
	}
	if (msg.address == IO_CMD_CLIENTALIVE) {
		printf("client alive. running server.\n");
	} else {
		fprintf(stderr, "unexpected message from client: %04X/%02X\n", msg.address, msg.byte);
		exit(-1);
	}
	
	// load ROMs
	FILE *zrom;
	if ((zrom = fopen("zrom.bin", "r")) == NULL)
	{
		fprintf(stderr, "Cannot open ROM file.\nA file named \"zrom.bin\" must exist in this directory.\n");
		exit(-1);
	}
	printf("read $%lx bytes.\n", fread(mem + 0, 1, Z80_ROM_END + 1, zrom));
	fclose(zrom);
	// and the banked ROM (the MLI, the filer ...) at 0xf00000-0xffffff
	if ((zrom = fopen("zromx.bin", "r")) == NULL)
	{
		fprintf(stderr, "Cannot open ROM file.\nA file named \"zromx.bin\" must exist in this directory.\n");
		exit(-1);
	}
	printf("read $%lx bytes at $%x.\n", fread(mem + Z80_XROM, 1, Z80_XROM_SIZE, zrom), Z80_XROM);
	fclose(zrom);
	
	struct timeval start_time;
	struct timeval end_time;
	gettimeofday(&start_time, NULL);
	engine_z80_init();
	
	speed_report_name("z80");
	while (1) {
		// everything the console sent since the last look (a mouse event is 3 messages)
		int l_dead = 0;
		while (io_driver_wait_backchannel(&msg) == 0) {
			if (msg.address == IO_CMD_CLIENTDEAD) {
				// client died, so break out of our loop
				l_dead = 1;
				break;
			}
			if (mouse_message(msg.address, msg.byte) || snd_message(msg.address, msg.byte)
			    || serial_message(msg.address, msg.byte))
				continue;
			if (msg.address == IO_CMD_KEYPRESS) {
				kbd_enqueue(msg.byte);
			}
			if (msg.address == IO_CMD_POWEROFF) {
				// the console's Ctrl-Alt-Q: power off, just as IO_POWEROFF does
				mem_driver_request_poweroff();
			}
			if (msg.address == IO_CMD_WARMRESET) {
				// the console's Ctrl-Alt-End: the Z80's reset (PC 0, interrupts off, not
				// halted); the monitor puts the ROM banks back to 0 and 1
				printf("z80: warm reset request received, resetting Z80...\n");
				engine_z80_reset();
				serial_reset();
			}
		}
		if (l_dead)
			break;
			// start executing at PC
		if (mem_driver_poweroff()) {
			printf("z80: power off\n");
			break;
		}
		if (!engine_z80_halted()) {
			engine_z80_run(1000);
			io_throttle(engine_z80_cycle_count()); // IO_SPEED
			tempo_poll();
			serial_poll();
			speed_report_track(engine_z80_cycle_count());
		} else {
			// nighty night (but not past the tempo lock's next pulse)
			long l_tp = tempo_poll();
			serial_poll();
			ts.tv_sec = 0;
			serial_sleep(((l_tp >= 0) && (l_tp < 10000000)) ? l_tp : 10000000);
		}
	}
	gettimeofday(&end_time, NULL);
	printf("Executed %ld cycles.\n", engine_z80_cycle_count());
	long elapsed_secs = end_time.tv_sec - start_time.tv_sec - ((end_time.tv_usec - start_time.tv_usec < 0) ? 1 : 0); // subtract 1 if there was a usec rollover
	long elapsed_usecs = end_time.tv_usec - start_time.tv_usec + ((end_time.tv_usec - start_time.tv_usec < 0) ? 1000000 : 0); // bump usecs by 1 million usec for rollover
	printf("Elapsed time: %ld seconds %ld usecs.\n", elapsed_secs, elapsed_usecs);
	speed_report(engine_z80_cycle_count(), ((double)engine_z80_cycle_count() / ((double)elapsed_secs + (double)(elapsed_usecs / 1000000.0))) / 1000000.0);
	
	ctrlc(0); // just use the ctrlc handler to shut everything down
	return 0;
}
