#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <sys/time.h>
#include <unistd.h>
#include <signal.h>

#include "memio_driver.h"
#include "speedreport.h"
#include "serial.h"
#include "m68k_engine.h"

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
	io_driver_post_forward(IO_CMD_SERVERALIVE, IO_SERVER_M68K);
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
	FILE *mrom;
	if ((mrom = fopen("mrom.bin", "r")) == NULL)
	{
		fprintf(stderr, "Cannot open ROM file.\nA file named \"mrom.bin\" must exist in this directory.\n");
		exit(-1);
	}
	size_t l_romsize = fread(mem + M68K_ROM_BASE, 1, M68K_ROM_SIZE, mrom);
	printf("read $%lx bytes.\n", l_romsize);
	fclose(mrom);

	// BASIC goes at the next $100 boundary above the monitor (where the monitor's B and W
	// commands expect it). basic.bin says where it was assembled for, at offset 16
	uint32_t l_basic = M68K_ROM_BASE + ((l_romsize + 0xff) & ~0xff);
	FILE *brom;
	if ((brom = fopen("basic.bin", "r")) == NULL) {
		fprintf(stderr, "m68k: no basic.bin, so no BASIC.\n");
	} else {
		size_t l_room = M68K_ROM_BASE + M68K_ROM_SIZE - l_basic;
		uint8_t *l_b = mem + l_basic;
		size_t l_bsize = fread(l_b, 1, l_room, brom);
		fclose(brom);
		uint32_t l_org = (l_b[16] << 24) | (l_b[17] << 16) | (l_b[18] << 8) | l_b[19];
		if ((l_bsize < 20) || memcmp(l_b + 8, "IMLBASIC", 8) || (l_org != l_basic)) {
			fprintf(stderr, "m68k: basic.bin isn't a BASIC assembled for $%06X (rebuild it with make), not loaded.\n", l_basic);
			memset(l_b, 0, l_bsize);
		} else {
			printf("read $%lx bytes of BASIC at $%06X.\n", l_bsize, l_basic);
			// the MLI and the ROM filer (docs/mli.md) at the next $100 boundary above
			// BASIC, where the monitor looks for them
			uint32_t l_mli = l_basic + ((l_bsize + 0xff) & ~0xff);
			FILE *mrom2 = fopen("mli68.bin", "r");
			if (mrom2 == NULL) {
				fprintf(stderr, "m68k: no mli68.bin, so no MLI.\n");
			} else {
				uint8_t *l_m = mem + l_mli;
				size_t l_msize = fread(l_m, 1, M68K_ROM_BASE + M68K_ROM_SIZE - l_mli, mrom2);
				fclose(mrom2);
				uint32_t l_morg = (l_m[16] << 24) | (l_m[17] << 16) | (l_m[18] << 8) | l_m[19];
				if ((l_msize < 26) || memcmp(l_m + 8, "IMLPRDOS", 8) || (l_morg != l_mli)) {
					fprintf(stderr, "m68k: mli68.bin isn't an MLI assembled for $%06X (rebuild it with make), not loaded.\n", l_mli);
					memset(l_m, 0, l_msize);
				} else {
					printf("read $%lx bytes of MLI at $%06X.\n", l_msize, l_mli);
					// the screen editor (docs/editor.md) at the next $100 boundary
					// above the MLI, where the monitor looks for it
					uint32_t l_ed = l_mli + ((l_msize + 0xff) & ~0xff);
					FILE *erom = fopen("edit68.bin", "r");
					if (erom == NULL) {
						fprintf(stderr, "m68k: no edit68.bin, so no editor.\n");
					} else {
						uint8_t *l_e = mem + l_ed;
						size_t l_esize = fread(l_e, 1, M68K_ROM_BASE + M68K_ROM_SIZE - l_ed, erom);
						fclose(erom);
						uint32_t l_eorg = (l_e[16] << 24) | (l_e[17] << 16) | (l_e[18] << 8) | l_e[19];
						if ((l_esize < 22) || memcmp(l_e + 8, "IMLEDITR", 8) || (l_eorg != l_ed)) {
							fprintf(stderr, "m68k: edit68.bin isn't an editor assembled for $%06X (rebuild it with make), not loaded.\n", l_ed);
							memset(l_e, 0, l_esize);
						} else {
							printf("read $%lx bytes of editor at $%06X.\n", l_esize, l_ed);
						}
					}
				}
			}
		}
	}
	// the system ROM (docs/mouse.md: interrupts, fatal errors, the mouse) at $FF0000, where
	// the monitor looks for it
	FILE *srom = fopen("sys68.bin", "r");
	if (srom == NULL) {
		fprintf(stderr, "m68k: no sys68.bin, so no mouse or interrupt support.\n");
	} else {
		uint8_t *l_s = mem + 0xff0000;
		size_t l_ssize = fread(l_s, 1, 0x4000, srom);
		fclose(srom);
		uint32_t l_sorg = (l_s[16] << 24) | (l_s[17] << 16) | (l_s[18] << 8) | l_s[19];
		if ((l_ssize < 36) || memcmp(l_s + 8, "IMLSYSTM", 8) || (l_sorg != 0xff0000)) {
			fprintf(stderr, "m68k: sys68.bin isn't a system ROM assembled for $FF0000 (rebuild it with make), not loaded.\n");
			memset(l_s, 0, l_ssize);
		} else {
			printf("m68k: read $%lx bytes of system ROM at $FF0000.\n", l_ssize);
		}
	}
	// Forth (forth68.s, docs/forth.md) at $FF4000, after the system ROM (16K): "IMLFORTH" at +16
	FILE *from = fopen("forth68.bin", "r");
	if (from == NULL) {
		fprintf(stderr, "m68k: no forth68.bin, so no Forth.\n");
	} else {
		uint8_t *l_f = mem + 0xff4000;
		size_t l_fsize = fread(l_f, 1, 0xc000, from);
		fclose(from);
		if ((l_fsize < 24) || memcmp(l_f + 16, "IMLFORTH", 8)) {
			fprintf(stderr, "m68k: forth68.bin isn't Forth (rebuild it with make), not loaded.\n");
			memset(l_f, 0, l_fsize);
		} else {
			printf("m68k: read $%lx bytes of Forth at $FF4000.\n", l_fsize);
		}
	}
	// the serial terminal (term68.s, docs/serial.md: the monitor's TE) at $FA0000: "IMLTERM " at +4
	FILE *term = fopen("term68.bin", "r");
	if (term == NULL) {
		fprintf(stderr, "m68k: no term68.bin, so no terminal.\n");
	} else {
		uint8_t *l_t = mem + 0xfa0000;
		size_t l_tsize = fread(l_t, 1, 0x10000, term);
		fclose(term);
		if ((l_tsize < 12) || memcmp(l_t + 4, "IMLTERM ", 8)) {
			fprintf(stderr, "m68k: term68.bin isn't the terminal (rebuild it with make), not loaded.\n");
			memset(l_t, 0, l_tsize);
		}
	}
	// Forth's HELP text (forthhelp.txt made into forthhelp.bin) at $FB0000: "IMLFHELP" at +0
	FILE *fhelp = fopen("forthhelp.bin", "r");
	if (fhelp == NULL) {
		fprintf(stderr, "m68k: no forthhelp.bin, so no Forth HELP.\n");
	} else {
		uint8_t *l_h = mem + 0xfb0000;
		size_t l_hsize = fread(l_h, 1, 0x10000, fhelp);
		fclose(fhelp);
		if ((l_hsize < 9) || memcmp(l_h, "IMLFHELP", 8)) {
			fprintf(stderr, "m68k: forthhelp.bin isn't Forth's help (rebuild it with make), not loaded.\n");
			memset(l_h, 0, l_hsize);
		}
	}

	// the 68000 takes its reset vectors from address 0: copy the ROM's vector table there
	memcpy(mem, mem + M68K_ROM_BASE, M68K_VECTORS_SIZE);
	
	struct timeval start_time;
	struct timeval end_time;
	gettimeofday(&start_time, NULL);
	engine_m68k_init();
	
	speed_report_name("m68k");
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
				printf("m68k: warm reset request received, resetting 68000...\n");
				memcpy(mem, mem + M68K_ROM_BASE, M68K_VECTORS_SIZE);
				engine_m68k_reset();
				serial_reset();
			}
		}
		if (l_dead)
			break;
			// start executing at PC
		if (mem_driver_poweroff()) {
			printf("m68k: power off\n");
			break;
		}
		if (!engine_m68k_halted()) {
			// run a batch of instructions between checks of the message queue
			engine_m68k_run(1000);
			io_throttle(engine_m68k_cycle_count()); // IO_SPEED
			tempo_poll();
			serial_poll();
			speed_report_track(engine_m68k_cycle_count());
		} else {
			// nighty night (but not past the tempo lock's next pulse)
			long l_tp = tempo_poll();
			serial_poll();
			ts.tv_sec = 0;
			serial_sleep(((l_tp >= 0) && (l_tp < 10000000)) ? l_tp : 10000000);
		}
	}
	gettimeofday(&end_time, NULL);
	printf("Executed %ld cycles.\n", engine_m68k_cycle_count());
	long elapsed_secs = end_time.tv_sec - start_time.tv_sec - ((end_time.tv_usec - start_time.tv_usec < 0) ? 1 : 0); // subtract 1 if there was a usec rollover
	long elapsed_usecs = end_time.tv_usec - start_time.tv_usec + ((end_time.tv_usec - start_time.tv_usec < 0) ? 1000000 : 0); // bump usecs by 1 million usec for rollover
	printf("Elapsed time: %ld seconds %ld usecs.\n", elapsed_secs, elapsed_usecs);
	speed_report(engine_m68k_cycle_count(), ((double)engine_m68k_cycle_count() / ((double)elapsed_secs + (double)(elapsed_usecs / 1000000.0))) / 1000000.0);
	
	ctrlc(0); // just use the ctrlc handler to shut everything down
	return 0;
}
