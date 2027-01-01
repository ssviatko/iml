#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/time.h>
#include <unistd.h>
#include <signal.h>

#include "memio_driver.h"
#include "speedreport.h"
#include "serial.h"
#include "65816_engine.h"

void ctrlc(int)
{
	printf("65816: shutting down memory and io driver...\n");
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
		fprintf(stderr, "65816: fatal error: can't catch SIGINT");
		exit(-1);
	}

	printf("65816: starting up memory and io driver..\n");
	mem_driver_startup();
	serial_startup();
	printf("65816: started up memory driver, shmid = %d buffer = %016llX\n", mem_driver_shmid(), (long long)mem_driver_buffer());
	io_driver_startup();
	printf("65816: started up io driver, qid_forward = %d qid_backchannel = %d\n", io_driver_qid_forward(), io_driver_qid_backchannel());
	unsigned char *mem = mem_driver_buffer();
	// wait for client to connect
	io_driver_post_forward(IO_CMD_SERVERALIVE, IO_SERVER_65816);
	printf("65816: waiting for client to connect...\n");
	io_message_t msg;
	while (io_driver_wait_backchannel(&msg) == -1) {
		ts.tv_sec = 0;
		ts.tv_nsec = 20000000;
		nanosleep(&ts, NULL);
	}
	if (msg.address == IO_CMD_CLIENTALIVE) {
		printf("65816: client alive. running server.\n");
	} else {
		fprintf(stderr, "65816: unexpected message from client: %04X/%02X\n", msg.address, msg.byte);
		exit(-1);
	}
	
	// load ROMs
	FILE *e4rom, *x1crom;
	if ((e4rom = fopen("e4.o", "r")) == NULL)
	{
		fprintf(stderr, "65816: Cannot open ROM file.\nA file named \"e4.o\" must exist in this directory.\n");
		exit(-1);
	}
	if (fread(mem + E400ROMSTART, 1, 0x1c00, e4rom) != 0x1c00)
	{
		fprintf(stderr, "65816: Cannot read ROM file. It may be corrupted.\n");
		exit(-1);
	}
	fclose(e4rom);
	if ((x1crom = fopen("1c.o", "r")) == NULL)
	{
		fprintf(stderr, "65816: Cannot open ROM file.\nA file named \"1c.o\" must exist in this directory.\n");
		exit(-1);
	}
	size_t l_romsize = fread(mem + X1CROMSTART, 1, 0x10000, x1crom);
	fclose(x1crom);
	if (l_romsize == 0)
	{
		fprintf(stderr, "65816: Cannot read ROM file. It may be corrupted.\n");
		exit(-1);
	}

	// BASIC: its first part (entry points, help text, manual, font) goes at the next $100
	// boundary above the monitor in bank $FC, where the monitor's Z command expects it, and
	// its code fills bank $FD. b816data.bin says where it was assembled for, at offset 16
	uint32_t l_basic = X1CROMSTART + ((l_romsize + 0xff) & ~0xff);
	FILE *bdata, *bcode;
	if (((bdata = fopen("b816data.bin", "r")) == NULL) || ((bcode = fopen("b816code.bin", "r")) == NULL)) {
		fprintf(stderr, "65816: no b816data.bin/b816code.bin, so no BASIC.\n");
		if (bdata)
			fclose(bdata);
	} else {
		uint8_t *l_b = mem + l_basic;
		size_t l_dsize = fread(l_b, 1, 0xfd0000 - l_basic, bdata);
		size_t l_csize = fread(mem + 0xfd0000, 1, 0x10000, bcode);
		fclose(bdata);
		fclose(bcode);
		uint32_t l_org = l_b[16] | (l_b[17] << 8) | (l_b[18] << 16) | (l_b[19] << 24);
		if ((l_dsize < 22) || memcmp(l_b + 8, "IMLBASIC", 8) || (l_org != l_basic) || (l_csize == 0)) {
			fprintf(stderr, "65816: b816data.bin isn't a BASIC assembled for $%06X (rebuild it with make), not loaded.\n", l_basic);
			memset(l_b, 0, l_dsize);
		} else {
			printf("65816: read $%lx bytes of BASIC at $%06X and $%lx at $FD0000.\n", l_dsize, l_basic, l_csize);
			// the MLI (docs/mli.md): its first part (header, ROM filer) at the next $100
			// boundary above BASIC's data in bank $FC, where the monitor looks for it,
			// and its core at the next $100 boundary above BASIC's code in bank $FD
			uint32_t l_mli = l_basic + ((l_dsize + 0xff) & ~0xff);
			uint32_t l_core = 0xfd0000 + ((l_csize + 0xff) & ~0xff);
			FILE *ma = fopen("mli816.bin", "r"), *mc = fopen("mli816c.bin", "r");
			if ((ma == NULL) || (mc == NULL)) {
				fprintf(stderr, "65816: no mli816.bin/mli816c.bin, so no MLI.\n");
			} else {
				uint8_t *l_m = mem + l_mli;
				size_t l_asize = fread(l_m, 1, 0xfd0000 - l_mli, ma);
				size_t l_bsize2 = fread(mem + l_core, 1, 0xfe0000 - l_core, mc);
				uint32_t l_morg = l_m[16] | (l_m[17] << 8) | (l_m[18] << 16) | (l_m[19] << 24);
				if ((l_asize < 26) || memcmp(l_m + 8, "IMLPRDOS", 8) || (l_morg != l_mli) || (l_bsize2 == 0)) {
					fprintf(stderr, "65816: mli816.bin isn't an MLI assembled for $%06X (rebuild it with make), not loaded.\n", l_mli);
					memset(l_m, 0, l_asize);
				} else {
					printf("65816: read $%lx bytes of MLI at $%06X and $%lx at $%06X.\n", l_asize, l_mli, l_bsize2, l_core);
				}
			}
			if (ma)
				fclose(ma);
			if (mc)
				fclose(mc);
		}
	}
	
	// the screen editor (docs/editor.md) at the start of bank $FE, where the monitor looks
	// for it
	FILE *erom = fopen("edit816.bin", "r");
	if (erom == NULL) {
		fprintf(stderr, "65816: no edit816.bin, so no editor.\n");
	} else {
		uint8_t *l_e = mem + 0xfe0000;
		size_t l_esize = fread(l_e, 1, 0x10000, erom);
		fclose(erom);
		uint32_t l_eorg = l_e[16] | (l_e[17] << 8) | (l_e[18] << 16) | (l_e[19] << 24);
		if ((l_esize < 22) || memcmp(l_e + 8, "IMLEDITR", 8) || (l_eorg != 0xfe0000)) {
			fprintf(stderr, "65816: edit816.bin isn't an editor assembled for $FE0000 (rebuild it with make), not loaded.\n");
			memset(l_e, 0, l_esize);
		} else {
			printf("65816: read $%lx bytes of editor at $FE0000.\n", l_esize);
		}
	}

	// BASIC's sprite worker (b816spr.a, docs/basic-sprites.md) at $FE4000, where BASIC
	// looks for it
	FILE *wrom = fopen("b816spr.bin", "r");
	if (wrom == NULL) {
		fprintf(stderr, "65816: no b816spr.bin, so no sprites or HELP keyword in BASIC.\n");
	} else {
		uint8_t *l_w = mem + 0xfe4000;
		size_t l_wsize = fread(l_w, 1, 0xc000, wrom);
		fclose(wrom);
		uint32_t l_worg = l_w[16] | (l_w[17] << 8) | (l_w[18] << 16) | (l_w[19] << 24);
		if ((l_wsize < 64) || memcmp(l_w + 8, "IMLSPRWK", 8) || (l_worg != 0xfe4000)) {
			fprintf(stderr, "65816: b816spr.bin isn't a sprite worker assembled for $FE4000 (rebuild it with make), not loaded.\n");
			memset(l_w, 0, l_wsize);
		} else {
			printf("65816: read $%lx bytes of BASIC's sprite worker at $FE4000.\n", l_wsize);
		}
	}

	// the system ROM (docs/mouse.md: interrupts, fatal errors, the mouse) at $FF0000, where
	// the monitor looks for it
	FILE *srom = fopen("sys816.bin", "r");
	if (srom == NULL) {
		fprintf(stderr, "65816: no sys816.bin, so no mouse or interrupt support.\n");
	} else {
		uint8_t *l_s = mem + 0xff0000;
		size_t l_ssize = fread(l_s, 1, 0x4000, srom);	// (up to $FF3FFF: HELP's text follows)
		fclose(srom);
		uint32_t l_sorg = l_s[16] | (l_s[17] << 8) | (l_s[18] << 16) | (l_s[19] << 24);
		if ((l_ssize < 36) || memcmp(l_s + 8, "IMLSYSTM", 8) || (l_sorg != 0xff0000)) {
			fprintf(stderr, "65816: sys816.bin isn't a system ROM assembled for $FF0000 (rebuild it with make), not loaded.\n");
			memset(l_s, 0, l_ssize);
		} else {
			printf("65816: read $%lx bytes of system ROM at $FF0000.\n", l_ssize);
		}
	}

	// the serial terminal (term816.a, docs/serial.md: the monitor's TE) at $F60000: "IMLTERM " at +4
	FILE *term = fopen("term816.bin", "r");
	if (term == NULL) {
		fprintf(stderr, "65816: no term816.bin, so no terminal.\n");
	} else {
		uint8_t *l_t = mem + 0xf60000;
		size_t l_tsize = fread(l_t, 1, 0x10000, term);
		fclose(term);
		if ((l_tsize < 12) || memcmp(l_t + 4, "IMLTERM ", 8)) {
			fprintf(stderr, "65816: term816.bin isn't the terminal (rebuild it with make), not loaded.\n");
			memset(l_t, 0, l_tsize);
		}
	}

	// Forth (forth816.a, docs/forth.md) at $FF4000, after the system ROM (16K): "IMLFORTH" at +16
	FILE *from = fopen("forth816.bin", "r");
	if (from == NULL) {
		fprintf(stderr, "65816: no forth816.bin, so no Forth.\n");
	} else {
		uint8_t *l_f = mem + 0xff4000;
		size_t l_fsize = fread(l_f, 1, 0xc000, from);
		fclose(from);
		if ((l_fsize < 24) || memcmp(l_f + 16, "IMLFORTH", 8)) {
			fprintf(stderr, "65816: forth816.bin isn't Forth (rebuild it with make), not loaded.\n");
			memset(l_f, 0, l_fsize);
		} else {
			printf("65816: read $%lx bytes of Forth at $FF4000.\n", l_fsize);
		}
	}
	// Forth's HELP text (forthhelp.txt made into forthhelp.bin) at $FB0000: "IMLFHELP" at +0
	FILE *fhelp = fopen("forthhelp.bin", "r");
	if (fhelp == NULL) {
		fprintf(stderr, "65816: no forthhelp.bin, so no Forth HELP.\n");
	} else {
		uint8_t *l_h = mem + 0xfb0000;
		size_t l_hsize = fread(l_h, 1, 0x10000, fhelp);
		fclose(fhelp);
		if ((l_hsize < 9) || memcmp(l_h, "IMLFHELP", 8)) {
			fprintf(stderr, "65816: forthhelp.bin isn't Forth's help (rebuild it with make), not loaded.\n");
			memset(l_h, 0, l_hsize);
		}
	}

	// BASIC's HELP text (b816gen.py): segments, each its address and length (little endian
	// longs) then its bytes, in ROM banks $FA, $F9, ... (filled from the top down). The first
	// starts with "IMLHELPD", where BASIC looks for it ($FA0000)
	FILE *hrom = fopen("b816man.bin", "r");
	if (hrom == NULL) {
		fprintf(stderr, "65816: no b816man.bin, so no HELP text in BASIC.\n");
	} else {
		uint8_t l_h[8];
		int l_n = 0, l_ok = 1;
		size_t l_tot = 0;
		while (fread(l_h, 1, 8, hrom) == 8) {
			uint32_t l_a = l_h[0] | (l_h[1] << 8) | (l_h[2] << 16) | ((uint32_t)l_h[3] << 24);
			uint32_t l_l = l_h[4] | (l_h[5] << 8) | (l_h[6] << 16) | ((uint32_t)l_h[7] << 24);
			if ((l_a < 0xf00000) || (l_a + l_l > 0xfb0000) || (fread(mem + l_a, 1, l_l, hrom) != l_l)
			    || ((l_n == 0) && ((l_a != 0xfa0000) || (l_l < 16) || memcmp(mem + l_a, "IMLHELPD", 8)))) {
				l_ok = 0;
				break;
			}
			++l_n;
			l_tot += l_l;
		}
		fclose(hrom);
		if (!l_ok || (l_n == 0)) {
			fprintf(stderr, "65816: b816man.bin isn't BASIC's HELP text (rebuild it with make), not loaded.\n");
			memset(mem + 0xfa0000, 0, 16);
		} else {
			printf("65816: read $%lx bytes of BASIC's HELP text in %d segments.\n", l_tot, l_n);
		}
	}

	struct timeval start_time;
	struct timeval end_time;
	gettimeofday(&start_time, NULL);
	engine_65816_init(mem, 0);
	
	speed_report_name("65816");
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
				printf("65816: warm reset request received, resetting 65816...\n");
				engine_65816_reset();
				serial_reset();
			}
		}
		if (l_dead)
			break;
			// start executing at PC
		if (mem_driver_poweroff()) {
			printf("65816: power off\n");
			break;
		}
		if (!engine_65816_halted()) {
			engine_65816_run(1000);
			io_throttle(engine_65816_cycle_count()); // IO_SPEED
			tempo_poll();
			serial_poll();
			speed_report_track(engine_65816_cycle_count());
		} else {
			// nighty night (but not past the tempo lock's next pulse)
			long l_tp = tempo_poll();
			serial_poll();
			ts.tv_sec = 0;
			serial_sleep(((l_tp >= 0) && (l_tp < 10000000)) ? l_tp : 10000000);
		}
	}
	gettimeofday(&end_time, NULL);
	printf("65816: Executed %ld cycles.\n", engine_65816_cycle_count());
	long elapsed_secs = end_time.tv_sec - start_time.tv_sec - ((end_time.tv_usec - start_time.tv_usec < 0) ? 1 : 0); // subtract 1 if there was a usec rollover
	long elapsed_usecs = end_time.tv_usec - start_time.tv_usec + ((end_time.tv_usec - start_time.tv_usec < 0) ? 1000000 : 0); // bump usecs by 1 million usec for rollover
	printf("65816: Elapsed time: %ld seconds %ld usecs.\n", elapsed_secs, elapsed_usecs);
	speed_report(engine_65816_cycle_count(), ((double)engine_65816_cycle_count() / ((double)elapsed_secs + (double)(elapsed_usecs / 1000000.0))) / 1000000.0);
	
	ctrlc(0); // just use the ctrlc handler to shut everything down
	return 0;
}
