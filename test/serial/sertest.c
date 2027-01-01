// sertest.c - the serial ports (docs/serial.md) against pseudo terminals: no hardware and no
// server needed. Drives serial.c through the soft switches, as a program in the machine
// would. "make serialtest". It works in a temporary directory of its own, so a machine that
// is running isn't touched
#define _GNU_SOURCE
#include <fcntl.h>
#include <poll.h>
#include <termios.h>
#include <sys/msg.h>

#include "memio_driver.h"
#include "serial.h"

static int g_fail = 0, g_n = 0;
#define CHECK(c) do { ++g_n; if (!(c)) { ++g_fail; printf("FAIL line %d: %s\n", __LINE__, #c); } } while (0)

static uint8_t *g_io;

static void w(uint32_t a_off, uint8_t a_b) { mem_driver_write(IOSTART + a_off, a_b); }
static uint8_t r(uint32_t a_off) { return mem_driver_read(IOSTART + a_off); }

static void run(int a_ms)
{
	for (int i = 0; i < a_ms; ++i) {
		serial_sleep(1000000);
		serial_poll();
	}
}

static void block(uint32_t a_addr, unsigned a_len, uint8_t a_cmd)
{
	w(IO_SER_LENGTH, a_len & 0xff);
	w(IO_SER_LENGTH + 1, a_len >> 8);
	for (int i = 0; i < 4; ++i)
		w(IO_SER_ADDRESS + i, a_addr >> (8 * i));
	w(IO_SER_CMD, a_cmd);
}
static unsigned length(void) { return r(IO_SER_LENGTH) | (r(IO_SER_LENGTH + 1) << 8); }

static int pty_open(char *a_name)
{
	int m = posix_openpt(O_RDWR | O_NOCTTY | O_NONBLOCK);
	if ((m < 0) || grantpt(m) || unlockpt(m)) {
		perror("pty");
		exit(2);
	}
	strcpy(a_name, ptsname(m));
	return m;
}

static int read_all(int fd, uint8_t *b, int max)
{
	int n = 0;
	for (int i = 0; i < 50 && n < max; ++i) {
		int k = read(fd, b + n, max - n);
		if (k > 0)
			n += k;
		run(1);
	}
	return n;
}

static void port_open(int a_port, const char *a_name)
{
	con_serial_open(a_port, a_name);
	io_message_t msg;
	while (io_driver_wait_backchannel(&msg) == 0)
		serial_message(msg.address, msg.byte);
}

int main(void)
{
	char l_tmp[512];
	const char *l_base = getenv("TMPDIR");
	snprintf(l_tmp, sizeof(l_tmp), "%s/sertestXXXXXX", l_base ? l_base : "/tmp");
	if (!mkdtemp(l_tmp) || chdir(l_tmp) || (close(open("token", O_CREAT | O_RDWR, 0600)) < 0)) {
		perror(l_tmp);
		return 2;
	}
	mem_driver_startup();
	io_driver_startup();
	serial_startup();
	uint8_t *mem = mem_driver_buffer();
	g_io = mem + IOSTART;

	// nothing open
	CHECK(r(IO_SER_PORTS) == 0);
	CHECK(!(r(IO_SER_STATUS) & SER_ST_OPEN));
	CHECK(r(IO_SER_BAUD) == 0x0c);
	CHECK(r(IO_SER_FORMAT) == 0x03);
	CHECK(r(IO_SER_TXFREE) == 0);

	char l_n0[64], l_n1[64];
	int m0 = pty_open(l_n0), m1 = pty_open(l_n1);
	port_open(0, l_n0);
	port_open(1, l_n1);
	CHECK(r(IO_SER_PORTS) == 0x03);
	CHECK((r(IO_SER_STATUS) & (SER_ST_OPEN | SER_ST_TXROOM | SER_ST_IDLE)) == (SER_ST_OPEN | SER_ST_TXROOM | SER_ST_IDLE));
	CHECK(r(IO_SER_TXFREE) == 255);

	// a program's writes to read only registers change nothing
	w(IO_SER_PORTS, 0xff);
	CHECK(r(IO_SER_PORTS) == 0x03);

	// send, both ports
	uint8_t b[8192];
	w(IO_SER_TXDATA, 'H');
	w(IO_SER_TXDATA, 'i');
	w(IO_SER_TXDATA, 0xff);
	w(IO_SER_TXDATA + 4, 'x');
	CHECK(read_all(m0, b, 3) == 3 && !memcmp(b, "Hi\xff", 3));
	CHECK(read_all(m1, b, 1) == 1 && b[0] == 'x');
	CHECK(r(IO_SER_STATUS) & SER_ST_IDLE);

	// receive: 0xff, 0x00, CR and the control characters come as they are
	static const uint8_t l_in[] = { 'a', 0xff, 0x00, '\r', 0x03, 0x11, 0x13, '\n' };
	CHECK(write(m0, l_in, sizeof(l_in)) == sizeof(l_in));
	run(20);
	CHECK(r(IO_SER_RXCOUNT) == sizeof(l_in));
	for (unsigned i = 0; i < sizeof(l_in); ++i) {
		CHECK(r(IO_SER_STATUS) & SER_ST_RXREADY);
		CHECK(r(IO_SER_RXDATA) == l_in[i]);
		CHECK(r(IO_SER_RXDATA) == l_in[i]);	// (reading takes nothing)
		w(IO_SER_RXDATA, 0);
	}
	CHECK(!(r(IO_SER_STATUS) & SER_ST_RXREADY) && (r(IO_SER_RXDATA) == 0));

	// settings, per port
	w(IO_SER_SELECT, 1);
	w(IO_SER_BAUD, 0x10);
	w(IO_SER_FORMAT, 0x16);		// 7 bits, 2 stop, even
	w(IO_SER_BAUD, 0x40);		// (no such code)
	w(IO_SER_FLOW, 2);
	CHECK(r(IO_SER_BAUD) == 0x10 && r(IO_SER_FLOW) == 2);
	struct termios t;
	int fd = open(l_n1, O_RDWR | O_NOCTTY);
	CHECK(fd < 0 && errno == EBUSY);	// (TIOCEXCL; root gets in)
	if (fd >= 0)
		close(fd);
	CHECK(tcgetattr(m1, &t) == 0 && cfgetospeed(&t) == B115200 && (t.c_cflag & CSTOPB));
	w(IO_SER_SELECT, 0);
	CHECK(r(IO_SER_BAUD) == 0x0c && r(IO_SER_FORMAT) == 0x03);
	w(IO_SER_SELECT, 1);
	w(IO_SER_CMD, SER_CMD_DEFAULTS);
	CHECK(r(IO_SER_BAUD) == 0x0c && r(IO_SER_FORMAT) == 0x03 && r(IO_SER_FLOW) == 0);
	w(IO_SER_SELECT, 0);

	// interrupts
	CHECK(!g_mem_irq_line);
	w(IO_SER_INTEN, SER_INT_RX);
	CHECK(!g_mem_irq_line);
	CHECK(write(m0, "z", 1) == 1);
	run(20);
	CHECK(g_mem_irq_line);
	CHECK(r(IO_SER_PORTS) == 0x13);
	CHECK(r(IO_SER_STATUS) & SER_ST_IRQ);
	w(IO_SER_INT, 0xff);		// (bit 0 is a level: still there)
	CHECK(g_mem_irq_line && (r(IO_SER_INT) & SER_INT_RX));
	w(IO_SER_RXDATA, 0);
	CHECK(!g_mem_irq_line && r(IO_SER_PORTS) == 0x03);
	w(IO_SER_INT, 0xff);
	w(IO_SER_INTEN, SER_INT_IDLE);
	w(IO_SER_TXDATA, 'q');
	run(20);
	CHECK(g_mem_irq_line && (r(IO_SER_INT) & SER_INT_IDLE));
	w(IO_SER_INT, SER_INT_IDLE);
	CHECK(!g_mem_irq_line);
	CHECK(read_all(m0, b, 1) == 1);
	w(IO_SER_INTEN, 0);

	// blocks and the name
	for (int i = 0; i < 6000; ++i)
		mem[0x20000 + i] = i * 7;
	block(0x20000, 6000, SER_CMD_SEND);
	CHECK(length() == 4096);	// (what fits)
	CHECK(r(IO_SER_TXFREE) == 0);
	int n = read_all(m0, b, 4096);
	CHECK(n == 4096 && !memcmp(b, mem + 0x20000, 4096));
	CHECK(write(m0, mem + 0x20000, 100) == 100);
	run(20);
	block(0xfc0000, 50, SER_CMD_RECEIVE);	// (the ROM: refused)
	CHECK(length() == 0 && r(IO_SER_RXCOUNT) == 100);
	block(0x30000, 60, SER_CMD_RECEIVE);
	CHECK(length() == 60 && !memcmp(mem + 0x30000, mem + 0x20000, 60));
	block(0x30000, 60000, SER_CMD_RECEIVE);
	CHECK(length() == 40 && !memcmp(mem + 0x30000, mem + 0x20000 + 60, 40));
	block(0x30000, 32, SER_CMD_NAME);
	CHECK(length() == strlen(l_n0) + 1 && !strcmp((char *)mem + 0x30000, l_n0));
	block(0x30000, 4, SER_CMD_NAME);
	CHECK(length() == 4 && strlen((char *)mem + 0x30000) == 3);

	// more than the queue holds: nothing is lost, the other end waits
	for (int i = 0; i < 6000; ++i)
		b[i] = i * 13;
	int l_sent = 0;
	static uint8_t l_got[6000];
	int l_have = 0;
	for (int i = 0; i < 2000 && l_have < 6000; ++i) {
		int k = (l_sent < 6000) ? write(m0, b + l_sent, 6000 - l_sent) : 0;
		if (k > 0)
			l_sent += k;
		run(2);
		block(0x30000, 300, SER_CMD_RECEIVE);
		memcpy(l_got + l_have, mem + 0x30000, length());
		l_have += length();
	}
	CHECK(l_have == 6000 && !memcmp(l_got, b, 6000));

	// a warm reset
	w(IO_SER_INTEN, SER_INT_RX);
	CHECK(write(m0, "r", 1) == 1);
	run(20);
	serial_reset();
	CHECK(!g_mem_irq_line && r(IO_SER_INTEN) == 0 && r(IO_SER_RXCOUNT) == 0 && r(IO_SER_PORTS) == 0x03);

	// the other end goes away
	close(m1);
	run(20);
	CHECK(r(IO_SER_PORTS) == 0x01);
	CHECK(!(r(IO_SER_STATUS + 4) & SER_ST_OPEN));
	w(IO_SER_SELECT, 1);
	CHECK(r(IO_SER_INT) & SER_INT_PORT);
	w(IO_SER_TXDATA + 4, 'x');	// (dropped)

	// closing a port; not a tty; no such file
	port_open(0, "");
	CHECK(r(IO_SER_PORTS) == 0);
	port_open(2, "/dev/null");
	CHECK(r(IO_SER_PORTS) == 0);
	port_open(3, "/dev/nosuchport");
	CHECK(r(IO_SER_PORTS) == 0);
	close(m0);

	io_driver_shutdown();
	mem_driver_shutdown();
	mem_driver_dispose_shared();
	unlink("token");
	if (chdir("..") == 0)
		rmdir(l_tmp);
	printf("serial: %d checks, %d failed\n", g_n, g_fail);
	return g_fail != 0;
}
