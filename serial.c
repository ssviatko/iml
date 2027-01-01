// serial.c - the serial ports (docs/serial.md): up to 4 Linux ttys behind the soft switches
// at $DFFD60-$DFFD7F. Linked into the servers only. memio_driver.c passes the CPU's writes
// here (g_mem_serial_write); the registers a program reads are plain bytes, refreshed after
// every write and from serial_poll(). No thread: nothing here ever blocks the CPU.

#define _GNU_SOURCE
#include <fcntl.h>
#include <poll.h>
#include <termios.h>
#include <sys/ioctl.h>
#include <linux/serial.h>

#include "memio_driver.h"
#include "serial.h"

#define QSIZE 4096
#define POLL_NS 1000000LL		// the ttys are looked at once a millisecond at most
#define MODEM_NS 20000000LL		// the modem lines 50 times a second (a USB adapter
					// asks the device, which takes a while)
#define RETRY_NS 1000000000LL		// a lost port: tried again once a second
#define BREAK_NS 250000000LL

typedef struct {
	uint8_t b[QSIZE];
	unsigned head, n;
} queue_t;

typedef struct {
	int fd;				// -1: closed
	char path[SERIAL_NAME_LEN];	// what the console asked for ("": nothing)
	struct termios saved;
	queue_t rx, tx;
	uint8_t baud, format, flow;
	uint8_t modem_out, modem_in;
	uint8_t inten, latched, errors;	// IO_SER_INTEN, IO_SER_INT's latched bits, STATUS 4-6
	int idle;			// everything written has left the machine
	int mark;			// PARMRK's state: 0, 1 after FF, 2 after FF 00
	int lost;			// it was open and went away: try again
	long long retry, brk_end;
	struct serial_icounter_struct icount;
	int has_icount;
} port_t;

static port_t g_port[SERIAL_PORTS];
static uint8_t *g_mem, *g_io;
static long long g_next_poll = 0, g_next_modem = 0;

static const speed_t g_speed[] = {
	B50, B75, B110, B134, B150, B200, B300, B600, B1200, B1800, B2400, B4800,
	B9600, B19200, B38400, B57600, B115200, B230400, B460800, B921600
};
#define NSPEEDS (sizeof(g_speed) / sizeof(g_speed[0]))
#define DEF_BAUD 0x0c
#define DEF_FORMAT 0x03

static long long now_ns(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (long long)t.tv_sec * 1000000000LL + t.tv_nsec;
}

// ---- the queues

static void q_clear(queue_t *q)
{
	q->head = q->n = 0;
}

static void q_put(queue_t *q, uint8_t c)
{
	if (q->n < QSIZE) {
		q->b[(q->head + q->n) % QSIZE] = c;
		++q->n;
	}
}

static uint8_t q_get(queue_t *q)
{
	if (!q->n)
		return 0;
	uint8_t c = q->b[q->head];
	q->head = (q->head + 1) % QSIZE;
	--q->n;
	return c;
}

// ---- the registers

static uint8_t int_bits(const port_t *p)
{
	return p->latched | (p->rx.n ? SER_INT_RX : 0);
}

// port N's registers (and the setup registers, when it's the selected one) as they are now
static void show(int n)
{
	port_t *p = &g_port[n];
	uint8_t *d = g_io + IO_SER_STATUS + 4 * n;
	int l_open = p->fd >= 0;
	unsigned l_free = l_open ? QSIZE - p->tx.n : 0;
	int l_intr = (int_bits(p) & p->inten) != 0;

	d[0] = (p->rx.n ? SER_ST_RXREADY : 0) | (l_free ? SER_ST_TXROOM : 0) | (l_open ? SER_ST_OPEN : 0)
		| ((p->idle && !p->tx.n) ? SER_ST_IDLE : 0) | p->errors | (l_intr ? SER_ST_IRQ : 0);
	d[1] = p->rx.n ? p->rx.b[p->rx.head] : 0;
	d[3] = (p->rx.n > 255) ? 255 : p->rx.n;

	uint8_t l_ports = g_io[IO_SER_PORTS];
	l_ports &= ~((1 << n) | (0x10 << n));
	l_ports |= (l_open ? (1 << n) : 0) | (l_intr ? (0x10 << n) : 0);
	g_io[IO_SER_PORTS] = l_ports;

	if ((g_io[IO_SER_SELECT] & 3) == n) {
		g_io[IO_SER_BAUD] = p->baud;
		g_io[IO_SER_FORMAT] = p->format;
		g_io[IO_SER_FLOW] = p->flow;
		g_io[IO_SER_MODEM] = p->modem_out | p->modem_in;
		g_io[IO_SER_INTEN] = p->inten;
		g_io[IO_SER_INT] = int_bits(p);
		g_io[IO_SER_TXFREE] = (l_free > 255) ? 255 : l_free;
	}
}

static void show_all(void)
{
	for (int n = 0; n < SERIAL_PORTS; ++n)
		show(n);
	mem_irq_update();
}

// ---- the tty

// the port's settings into the tty. Returns 0, or -1 if the tty wouldn't take them
static int apply(port_t *p)
{
	struct termios t;
	if (p->fd < 0)
		return 0;
	if (tcgetattr(p->fd, &t) < 0)
		return -1;
	cfmakeraw(&t);
	t.c_iflag |= PARMRK | INPCK;		// breaks and bad frames come marked (see receive)
	t.c_iflag &= ~(IGNBRK | BRKINT | IGNPAR | IXON | IXOFF | IXANY);
	t.c_cflag |= CLOCAL | CREAD;
	t.c_cflag &= ~(CSIZE | CSTOPB | PARENB | PARODD | CRTSCTS);
	static const tcflag_t l_bits[4] = { CS5, CS6, CS7, CS8 };
	t.c_cflag |= l_bits[p->format & 3];
	if (p->format & 4)
		t.c_cflag |= CSTOPB;
	if (((p->format >> 3) & 3) == 1)
		t.c_cflag |= PARENB | PARODD;
	if (((p->format >> 3) & 3) == 2)
		t.c_cflag |= PARENB;
	if (p->flow == 1)
		t.c_cflag |= CRTSCTS;
	if (p->flow == 2)
		t.c_iflag |= IXON | IXOFF;
	t.c_cc[VMIN] = 1;
	t.c_cc[VTIME] = 0;
	cfsetispeed(&t, g_speed[p->baud]);
	cfsetospeed(&t, g_speed[p->baud]);
	return tcsetattr(p->fd, TCSANOW, &t);
}

static int speed_code(speed_t a_speed)
{
	for (unsigned i = 0; i < NSPEEDS; ++i)
		if (g_speed[i] == a_speed)
			return i;
	return -1;
}

static void set_baud(port_t *p, uint8_t a_code)
{
	if (a_code >= NSPEEDS)
		return;
	uint8_t l_old = p->baud;
	p->baud = a_code;
	if (p->fd < 0)
		return;
	struct termios t;
	if ((apply(p) < 0) || (tcgetattr(p->fd, &t) < 0) || (cfgetospeed(&t) != g_speed[a_code])) {
		// the adapter won't: the speed in use
		p->baud = l_old;
		apply(p);
		if ((tcgetattr(p->fd, &t) == 0) && (speed_code(cfgetospeed(&t)) >= 0))
			p->baud = speed_code(cfgetospeed(&t));
	}
}

static void modem_write(port_t *p)
{
	if (p->fd < 0)
		return;
	int l_set = 0, l_clear = 0;
	*((p->modem_out & SER_MODEM_DTR) ? &l_set : &l_clear) |= TIOCM_DTR;
	if (p->flow != 1)		// (with RTS/CTS the kernel drives RTS)
		*((p->modem_out & SER_MODEM_RTS) ? &l_set : &l_clear) |= TIOCM_RTS;
	if (l_set)
		ioctl(p->fd, TIOCMBIS, &l_set);
	if (l_clear)
		ioctl(p->fd, TIOCMBIC, &l_clear);
}

static uint8_t modem_read(const port_t *p)
{
	int l_m = 0;
	if (ioctl(p->fd, TIOCMGET, &l_m) < 0)
		return 0;		// (a pseudo terminal has none)
	return ((l_m & TIOCM_CTS) ? 0x10 : 0) | ((l_m & TIOCM_DSR) ? 0x20 : 0)
		| ((l_m & TIOCM_CAR) ? 0x40 : 0) | ((l_m & TIOCM_RNG) ? 0x80 : 0);
}

// open p->path. A_QUIET: a retry, say nothing when it fails
static void port_open(port_t *p, int a_quiet)
{
	int n = p - g_port;
	int fd = open(p->path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
	if (fd < 0) {
		if (!a_quiet) {
			fprintf(stderr, "serial: port %d: can't open %s: %s\n", n, p->path, strerror(errno));
			if ((errno == EACCES) || (errno == EPERM))
				fprintf(stderr, "serial: you need read and write access to the device: join the "
					"dialout group (Arch: uucp) and log in again\n");
		}
		return;
	}
	if (!isatty(fd) || (tcgetattr(fd, &p->saved) < 0)) {
		if (!a_quiet)
			fprintf(stderr, "serial: port %d: %s isn't a serial port\n", n, p->path);
		close(fd);
		return;
	}
	ioctl(fd, TIOCEXCL);
	p->fd = fd;
	if (apply(p) < 0) {
		// the speed or frame chosen earlier may be what it won't take
		p->baud = DEF_BAUD;
		p->format = DEF_FORMAT;
		p->flow = 0;
		apply(p);
	}
	p->modem_out = SER_MODEM_DTR | SER_MODEM_RTS;
	modem_write(p);
	p->modem_in = modem_read(p);
	p->has_icount = (ioctl(fd, TIOCGICOUNT, &p->icount) == 0);
	q_clear(&p->rx);
	q_clear(&p->tx);
	p->mark = 0;
	p->idle = 1;
	p->brk_end = 0;
	printf("serial: port %d: %s\n", n, p->path);
	fflush(stdout);
}

// close it, putting the tty's settings back. What has arrived stays readable
static void port_close(port_t *p)
{
	if (p->fd < 0)
		return;
	if (p->brk_end)
		ioctl(p->fd, TIOCCBRK);
	tcsetattr(p->fd, TCSANOW, &p->saved);
	ioctl(p->fd, TIOCNXCL);
	close(p->fd);
	p->fd = -1;
	p->brk_end = 0;
	p->modem_in = 0;
	p->idle = 1;
	q_clear(&p->tx);
}

static void port_lost(port_t *p)
{
	printf("serial: port %d: lost %s\n", (int)(p - g_port), p->path);
	fflush(stdout);
	port_close(p);
	p->lost = 1;
	p->retry = now_ns() + RETRY_NS;
	p->latched |= SER_INT_PORT;
}

// what came from the tty, with PARMRK's marks: FF FF is a byte FF, FF 00 00 a break,
// FF 00 x a framing or parity error on x
static void receive(port_t *p, uint8_t c)
{
	switch (p->mark) {
	case 0:
		if (c == 0xff)
			p->mark = 1;
		else
			q_put(&p->rx, c);
		break;
	case 1:
		if (c == 0) {
			p->mark = 2;
		} else {
			q_put(&p->rx, c);
			p->mark = 0;
		}
		break;
	default:
		p->errors |= c ? SER_ST_FRAME : SER_ST_BREAK;
		p->latched |= SER_INT_ERROR;
		if (c)
			q_put(&p->rx, c);
		p->mark = 0;
		break;
	}
}

// move what can be moved, both ways. Returns 0 if the port went away
static int pump(port_t *p)
{
	uint8_t l_buf[512];
	while (p->rx.n < QSIZE) {
		size_t l_room = QSIZE - p->rx.n;
		if (l_room > sizeof(l_buf))
			l_room = sizeof(l_buf);
		ssize_t r = read(p->fd, l_buf, l_room);	// (never more bytes out than in)
		if (r > 0) {
			for (ssize_t i = 0; i < r; ++i)
				receive(p, l_buf[i]);
			continue;
		}
		if ((r < 0) && ((errno == EAGAIN) || (errno == EINTR)))
			break;
		port_lost(p);
		return 0;
	}
	while (p->tx.n) {
		size_t l_n = QSIZE - p->tx.head;
		if (l_n > p->tx.n)
			l_n = p->tx.n;
		ssize_t w = write(p->fd, p->tx.b + p->tx.head, l_n);
		if (w > 0) {
			p->tx.head = (p->tx.head + w) % QSIZE;
			p->tx.n -= w;
			continue;
		}
		if ((w == 0) || (errno == EAGAIN) || (errno == EINTR))
			break;
		port_lost(p);
		return 0;
	}
	return 1;
}

void serial_poll(void)
{
	long long t = now_ns();
	if (t < g_next_poll)
		return;
	g_next_poll = t + POLL_NS;
	int l_modem = t >= g_next_modem;
	if (l_modem)
		g_next_modem = t + MODEM_NS;

	int l_any = 0;
	for (int n = 0; n < SERIAL_PORTS; ++n) {
		port_t *p = &g_port[n];
		if (p->fd < 0) {
			if (!p->lost || (t < p->retry))
				continue;
			p->retry = t + RETRY_NS;
			port_open(p, 1);
			if (p->fd < 0)
				continue;
			p->lost = 0;
			p->latched |= SER_INT_PORT;
			l_any = 1;
		}
		l_any = 1;
		if (p->brk_end && (t >= p->brk_end)) {
			ioctl(p->fd, TIOCCBRK);
			p->brk_end = 0;
		}
		if (!pump(p))
			continue;
		if (!p->idle && !p->tx.n) {
			int l_left = 0;
			if ((ioctl(p->fd, TIOCOUTQ, &l_left) < 0) || (l_left == 0)) {
				p->idle = 1;
				p->latched |= SER_INT_IDLE;
			}
		}
		if (l_modem) {
			uint8_t m = modem_read(p);
			if (m != p->modem_in) {
				p->modem_in = m;
				p->latched |= SER_INT_MODEM;
			}
			struct serial_icounter_struct c;
			if (p->has_icount && (ioctl(p->fd, TIOCGICOUNT, &c) == 0)) {
				if ((c.overrun != p->icount.overrun) || (c.buf_overrun != p->icount.buf_overrun)) {
					p->errors |= SER_ST_OVERRUN;
					p->latched |= SER_INT_ERROR;
				}
				p->icount = c;
			}
		}
	}
	// nothing open: nothing changes by itself
	static int l_was = 0;
	if (l_any || l_was)
		show_all();
	l_was = l_any;
}

void serial_sleep(long a_ns)
{
	struct pollfd l_fd[SERIAL_PORTS];
	int l_n = 0;
	long long t = now_ns();
	for (int n = 0; n < SERIAL_PORTS; ++n) {
		port_t *p = &g_port[n];
		if (p->fd < 0)
			continue;
		l_fd[l_n].fd = p->fd;
		l_fd[l_n].events = ((p->rx.n < QSIZE) ? POLLIN : 0) | (p->tx.n ? POLLOUT : 0);
		// a transmitter emptying doesn't wake anyone: look again soon
		if ((!p->idle || p->brk_end) && (a_ns > POLL_NS))
			a_ns = POLL_NS;
		++l_n;
	}
	struct timespec ts = { a_ns / 1000000000L, a_ns % 1000000000L };
	if (!l_n) {
		nanosleep(&ts, NULL);
	} else if (ppoll(l_fd, l_n, &ts, NULL) > 0) {
		g_next_poll = t;		// something to do: at once
	}
}

// ---- commands

static uint32_t le(const uint8_t *a_p, int a_n)
{
	uint32_t v = 0;
	for (int i = a_n - 1; i >= 0; --i)
		v = (v << 8) | a_p[i];
	return v;
}

static void set_length(unsigned a_n)
{
	g_io[IO_SER_LENGTH] = a_n & 0xff;
	g_io[IO_SER_LENGTH + 1] = (a_n >> 8) & 0xff;
}

static void sent(port_t *p)
{
	p->idle = 0;
}

static void command(int n, uint8_t a_cmd)
{
	port_t *p = &g_port[n];
	unsigned l_len = le(g_io + IO_SER_LENGTH, 2);
	uint32_t l_addr = le(g_io + IO_SER_ADDRESS, 3);

	switch (a_cmd) {
	case SER_CMD_CLEAR_RX:
		q_clear(&p->rx);
		p->mark = 0;
		break;
	case SER_CMD_CLEAR_TX:
		q_clear(&p->tx);
		if (p->fd >= 0)
			tcflush(p->fd, TCOFLUSH);
		break;
	case SER_CMD_BREAK:
		// (tcsendbreak would hold the CPU up: serial_poll ends it)
		if ((p->fd >= 0) && (ioctl(p->fd, TIOCSBRK) == 0))
			p->brk_end = now_ns() + BREAK_NS;
		break;
	case SER_CMD_DEFAULTS:
		p->baud = DEF_BAUD;
		p->format = DEF_FORMAT;
		p->flow = 0;
		p->inten = 0;
		p->latched = p->errors = 0;
		p->modem_out = SER_MODEM_DTR | SER_MODEM_RTS;
		apply(p);
		modem_write(p);
		break;
	case SER_CMD_RECEIVE:
		if (l_len > p->rx.n)
			l_len = p->rx.n;
		if (l_len && !mem_driver_writable(l_addr, l_len))
			l_len = 0;
		for (unsigned i = 0; i < l_len; ++i)
			g_mem[l_addr + i] = q_get(&p->rx);
		set_length(l_len);
		break;
	case SER_CMD_SEND: {
		unsigned l_room = (p->fd >= 0) ? QSIZE - p->tx.n : 0;
		if (l_len > l_room)
			l_len = l_room;
		if (l_len && !mem_driver_writable(l_addr, l_len))
			l_len = 0;
		for (unsigned i = 0; i < l_len; ++i)
			q_put(&p->tx, g_mem[l_addr + i]);
		if (l_len)
			sent(p);
		set_length(l_len);
		break;
	}
	case SER_CMD_NAME: {
		unsigned l_n = strlen(p->path) + 1;
		if (l_n > l_len)
			l_n = l_len;
		if (l_n && !mem_driver_writable(l_addr, l_n))
			l_n = 0;
		if (l_n) {
			memcpy(g_mem + l_addr, p->path, l_n - 1);
			g_mem[l_addr + l_n - 1] = 0;
		}
		set_length(l_n);
		break;
	}
	}
}

// a CPU write to $DFFD60-$DFFD7F (A_OFF from the soft switches' start)
static void serial_write(uint32_t a_off, uint8_t a_byte)
{
	if (a_off < IO_SER_SELECT) {	// the data registers
		int n = (a_off - IO_SER_STATUS) >> 2;
		port_t *p = &g_port[n];
		switch ((a_off - IO_SER_STATUS) & 3) {
		case 0:
			p->errors &= ~(a_byte & (SER_ST_OVERRUN | SER_ST_FRAME | SER_ST_BREAK));
			break;
		case 1:
			q_get(&p->rx);
			break;
		case 2:
			if ((p->fd >= 0) && (p->tx.n < QSIZE)) {
				q_put(&p->tx, a_byte);
				sent(p);
			}
			break;
		default:
			return;
		}
		show(n);
		mem_irq_update();
		return;
	}

	int n = g_io[IO_SER_SELECT] & 3;
	port_t *p = &g_port[n];
	switch (a_off) {
	case IO_SER_SELECT:
		g_io[IO_SER_SELECT] = a_byte & 3;
		n = a_byte & 3;
		break;
	case IO_SER_BAUD:
		set_baud(p, a_byte);
		break;
	case IO_SER_FORMAT:
		if (((a_byte >> 3) & 3) != 3) {
			p->format = a_byte & 0x1f;
			apply(p);
		}
		break;
	case IO_SER_FLOW:
		if (a_byte <= 2) {
			p->flow = a_byte;
			apply(p);
			modem_write(p);
		}
		break;
	case IO_SER_MODEM:
		p->modem_out = a_byte & (SER_MODEM_DTR | SER_MODEM_RTS);
		modem_write(p);
		break;
	case IO_SER_INTEN:
		p->inten = a_byte & 0x1f;
		break;
	case IO_SER_INT:
		p->latched &= ~a_byte;
		break;
	case IO_SER_CMD:
		command(n, a_byte);
		break;
	case IO_SER_PORTS:
	case IO_SER_TXFREE:
		return;
	default:			// LENGTH, ADDRESS: plain memory
		g_io[a_off] = a_byte;
		return;
	}
	show(n);
	mem_irq_update();
}

// ---- the server's side

static void serial_shutdown(void)
{
	// (at exit: the shared memory may be gone already, so only the ttys)
	for (int n = 0; n < SERIAL_PORTS; ++n) {
		port_t *p = &g_port[n];
		if (p->fd >= 0) {
			size_t l_n = QSIZE - p->tx.head;
			if (l_n > p->tx.n)
				l_n = p->tx.n;
			if (l_n && (write(p->fd, p->tx.b + p->tx.head, l_n) < 0)) {
			}
			port_close(p);
		}
	}
}

void serial_startup(void)
{
	g_mem = mem_driver_buffer();
	g_io = g_mem + IOSTART;
	memset(g_io + IO_SER_STATUS, 0, IO_SER_ADDRESS + 4 - IO_SER_STATUS);
	memset(g_mem + SHM_SERIAL_NAMES, 0, SERIAL_PORTS * SERIAL_NAME_LEN);
	for (int n = 0; n < SERIAL_PORTS; ++n) {
		port_t *p = &g_port[n];
		memset(p, 0, sizeof(*p));
		p->fd = -1;
		p->idle = 1;
		p->baud = DEF_BAUD;
		p->format = DEF_FORMAT;
	}
	g_mem_serial_write = serial_write;
	atexit(serial_shutdown);
	show_all();
}

int serial_message(uint16_t a_address, uint8_t a_byte)
{
	if (a_address != IO_CMD_SERIAL_OPEN)
		return 0;
	if (a_byte >= SERIAL_PORTS)
		return 1;
	port_t *p = &g_port[a_byte];
	char l_path[SERIAL_NAME_LEN];
	memcpy(l_path, g_mem + SHM_SERIAL_NAMES + a_byte * SERIAL_NAME_LEN, SERIAL_NAME_LEN);
	l_path[SERIAL_NAME_LEN - 1] = 0;
	if (!strcmp(l_path, p->path) && (p->fd >= 0))
		return 1;		// (open already)
	port_close(p);
	q_clear(&p->rx);
	strcpy(p->path, l_path);
	p->lost = 0;
	if (p->path[0])
		port_open(p, 0);
	show_all();
	return 1;
}

void serial_reset(void)
{
	for (int n = 0; n < SERIAL_PORTS; ++n) {
		port_t *p = &g_port[n];
		p->inten = 0;
		p->latched = p->errors = 0;
		q_clear(&p->rx);
		q_clear(&p->tx);
		p->mark = 0;
		if (p->fd >= 0)
			tcflush(p->fd, TCIOFLUSH);
	}
	g_io[IO_SER_SELECT] = 0;
	show_all();
}
