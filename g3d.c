// The 3D hardware (docs/3d.md): the command processor and the fixed point unit, at the
// soft switches $DFFE00-$DFFEFF. Like every IML accelerator it is done at once, the moment
// the soft switch is written, and costs the CPU no cycles.
//
// Stage 1 (the Wolfenstein style): TARGET, DEPTH, CAMERA, TEXTURES, LIGHT, CLEAR, COLUMNS,
// SPRITE, BLITSCALE, OVERLAP, GRID, RAYCAST, RAYQUERY and GRIDMOVE. Stage 2 (the Doom
// style): SPANS, PARTICLES, FRAMEBEGIN, SECTORS, SEGS, SKY and SECTORMOVE. Stage 3 (the
// Quake style): MATRIX, VERTICES, TRIANGLES, SCREENTRIS, COLLIDEMESH, MOVERS and TRACE.
// Numbers come and go as
// 16.16 fixed point; inside, the geometry is done in doubles.
#include "memio_driver.h"
#include "g3d.h"

static unsigned char *M;		// the shared memory
#define IO (M + IOSTART)

// ---- memory ----

static inline uint8_t r8(uint32_t a) { return M[a & MEMTOP]; }
static inline uint16_t r16(uint32_t a) { return r8(a) | (r8(a + 1) << 8); }
static inline uint32_t r32(uint32_t a) { return r16(a) | ((uint32_t)r16(a + 2) << 16); }
static inline int16_t s16(uint32_t a) { return (int16_t)r16(a); }
static inline int32_t s32(uint32_t a) { return (int32_t)r32(a); }
static inline double fx16(uint32_t a) { return s32(a) / 65536.0; }

// writes: only to memory mem_driver_writable() has allowed
static inline void w8(uint32_t a, uint8_t v) { M[a & MEMTOP] = v; }
static inline void w16(uint32_t a, unsigned v) { w8(a, v & 0xff); w8(a + 1, (v >> 8) & 0xff); }
static inline void w32(uint32_t a, uint32_t v) { w16(a, v & 0xffff); w16(a + 2, v >> 16); }

static int32_t to16(double v)
{
	v *= 65536.0;
	if (v >= 2147483647.0)
		return INT32_MAX;
	if (v <= -2147483648.0)
		return INT32_MIN;
	return (int32_t)floor(v + 0.5);
}

#define TURN (2.0 * M_PI / 65536.0)	// radians per binary angle step
#define FAR 0x7fffffff			// the farthest depth

// ---- the settings the commands make ----

static struct {				// TARGET
	uint32_t buf;
	int w, h, stride;
	int l, t, r, b;
	int set;
} T;
static struct {				// DEPTH
	uint32_t buf;
	int perpixel;
} D;
static struct {				// CAMERA
	double x, y, z;
	int yaw, pitch, roll;
	double f;
	int sx, sy;
	double nearp;
	int full;			// flag bit 0: pitch and roll turn the view (else it is sheared)
	int set;
} C;
static struct {				// TEXTURES
	uint32_t tab;
	int n;
} X;
static struct {				// LIGHT
	int mode;
	unsigned fog;
	double falloff;
	uint32_t tab;
	int lamp;			// mode 4: the lamp's light at the eye, and its reach
	double reach;
} L;
static struct {				// GRID (and RAYCAST)
	uint32_t map, wt, slide;
	int w, h;
	int set;
} G;

static uint32_t g_pixels;		// IO_G3_PIXELS
static uint32_t g_lastx, g_lasty, g_lastw;	// the mouse's totals at the last IO_MOUSE_TAKE

// ---- the target and the depth buffer, worked out for each drawing command ----

static uint32_t tb;			// the buffer's address
static int tw, th, ts;			// its size and stride
static int vl, vt, vr, vb;		// the view, clipped to it
static uint32_t db;			// the depth buffer (when dok)
static int dok, dpp;			// there is one; one entry per pixel

static int tgt_resolve(void)
{
	if (T.buf == 0) {
		static const int l_w[3] = { 120, 240, 480 }, l_h[3] = { 68, 136, 272 };
		int l_mode = IO[IO_VIDMODE];
		if ((l_mode < 4) || (l_mode > 6))
			return 0;		// (the 4096 color modes only)
		tb = vid_draw_base(M);
		tw = l_w[l_mode - 4];
		th = l_h[l_mode - 4];
		ts = tw * 2;
	} else {
		tb = T.buf;
		tw = T.w;
		th = T.h;
		ts = T.stride;
		if ((tw <= 0) || (th <= 0) || (ts < tw * 2) || !mem_driver_writable(tb, (uint32_t)ts * (th - 1) + tw * 2))
			return 0;
	}
	if (T.set) {
		vl = (T.l < 0) ? 0 : T.l;
		vt = (T.t < 0) ? 0 : T.t;
		vr = (T.r > tw) ? tw : T.r;
		vb = (T.b > th) ? th : T.b;
	} else {
		vl = vt = 0;
		vr = tw;
		vb = th;
	}
	if (vr < vl)
		vr = vl;
	if (vb < vt)
		vb = vt;
	// the depth buffer, for this view
	dok = 0;
	dpp = D.perpixel;
	if (D.buf != 0) {
		uint32_t n = dpp ? (uint32_t)(vr - vl) * (vb - vt) : (uint32_t)(vr - vl);
		if (n > 0) {
			if (!mem_driver_writable(D.buf, n * 4))
				return 0;
			db = D.buf;
			dok = 1;
		}
	}
	return 1;
}

static inline uint32_t didx(int x, int y)
{
	return db + 4 * (dpp ? (uint32_t)(y - vt) * (vr - vl) + (x - vl) : (uint32_t)(x - vl));
}

// draw flags: 1 depth test, 2 depth write, 4 transparent, 8 translucent, 16 additive,
// 32 mirror, 64 no light
static inline int dtest(int x, int y, int32_t d, int fl)
{
	return !dok || !(fl & 1) || (d < s32(didx(x, y)));
}

static inline void dwrite(int x, int y, int32_t d, int fl)
{
	if (dok && (fl & 2))
		w32(didx(x, y), d);
}

static inline void put(int x, int y, unsigned c, int fl)
{
	uint32_t a = tb + (uint32_t)y * ts + x * 2;
	c &= 0x0fff;
	if (fl & 0x18) {
		unsigned o = (M[a] | (M[a + 1] << 8)) & 0x0fff;
		if (fl & 16) {			// additive, each of R, G, B clamped at 15
			unsigned r = (o & 0xf00) + (c & 0xf00), g = (o & 0x0f0) + (c & 0x0f0), b = (o & 0x00f) + (c & 0x00f);
			c = (r > 0xf00 ? 0xf00 : r) | (g > 0x0f0 ? 0x0f0 : g) | (b > 0x00f ? 0x00f : b);
		} else {			// translucent: half and half
			c = ((o >> 1) & 0x777) + ((c >> 1) & 0x777);
		}
	}
	M[a] = c & 0xff;
	M[a + 1] = c >> 8;
	++g_pixels;
}

// ---- textures and light ----

typedef struct {
	uint32_t pix, pal;
	int w, h, fmt, rep;
} tex_t;

static int tex_get(int a_n, tex_t *a_t)
{
	if ((a_n < 0) || (a_n >= X.n))
		return 0;
	uint32_t e = X.tab + a_n * 12;
	int lw = r8(e + 4), lh = r8(e + 5);
	a_t->fmt = r8(e + 6);
	if ((lw < 1) || (lw > 10) || (lh < 1) || (lh > 10) || (a_t->fmt > 2))
		return 0;
	a_t->pix = r32(e) & MEMTOP;
	a_t->w = 1 << lw;
	a_t->h = 1 << lh;
	a_t->rep = r8(e + 7) & 1;
	a_t->pal = r32(e + 8) & MEMTOP;
	return 1;
}

// texel U, V: its 16 bit value (bit 15 set: see-through)
static inline unsigned texel(const tex_t *t, int u, int v)
{
	if (t->rep) {
		u &= t->w - 1;
		v &= t->h - 1;
	} else {
		u = (u < 0) ? 0 : (u >= t->w) ? t->w - 1 : u;
		v = (v < 0) ? 0 : (v >= t->h) ? t->h - 1 : v;
	}
	uint32_t i = (uint32_t)v * t->w + u;
	switch (t->fmt) {
	case 0:
		return r16(t->pix + i * 2);
	case 1: {
		int n = r8(t->pix + i);
		return n ? (r16(t->pal + n * 2) & 0x0fff) : 0x8000;
	}
	default: {
		unsigned b = r8(t->pix + i) >> 4;
		return b * 0x111;
	}
	}
}

// color C at light level A_LEV and depth A_D (world units)
static inline unsigned shade(unsigned c, int a_lev, double a_d, int fl)
{
	if ((L.mode == 0) || (fl & 64))
		return c;
	if (L.mode >= 3) {
		// shaded toward black by the light level, then toward the fog color by the depth
		// alone (a mist: far things pale, near shadows still dark). Mode 4: a lamp at the
		// eye as well, its light falling off to nothing at its reach; the brighter wins
		int lv = (a_lev < 0) ? 0 : (a_lev > 255) ? 255 : a_lev;
		if ((L.mode == 4) && (L.reach > 0) && (a_d < L.reach)) {
			double q = 1.0 - a_d / L.reach;
			int lp = (int)(L.lamp * q * (2.0 - q));
			if (lp > lv)
				lv = lp;
		}
		int f = 255 - (int)(a_d * L.falloff);
		f = (f < 0) ? 0 : f;
		c &= 0x0fff;
		if ((lv == 255) && (f >= 255))
			return c;
		unsigned out = 0;
		for (int sh = 8; sh >= 0; sh -= 4) {
			unsigned k = (((c >> sh) & 15) * lv + 127) / 255;
			if (f < 255)
				k = (k * f + ((L.fog >> sh) & 15) * (255 - f) + 127) / 255;
			out |= k << sh;
		}
		return out;
	}
	int l = a_lev - (int)(a_d * L.falloff);
	l = (l < 0) ? 0 : (l > 255) ? 255 : l;
	c &= 0x0fff;
	if (L.mode == 1) {
		if (l == 255)
			return c;
		unsigned r = (((c >> 8) & 15) * l + ((L.fog >> 8) & 15) * (255 - l) + 127) / 255;
		unsigned g = (((c >> 4) & 15) * l + ((L.fog >> 4) & 15) * (255 - l) + 127) / 255;
		unsigned b = ((c & 15) * l + (L.fog & 15) * (255 - l) + 127) / 255;
		return (r << 8) | (g << 4) | b;
	}
	return r16(L.tab + ((uint32_t)(l >> 3) * 4096 + c) * 2) & 0x0fff;
}

// ---- the camera ----

static double cdx, cdy, crx, cry, chor;	// the view direction, the right, the horizon row
// the view for the things projected one point at a time (SPRITE, PARTICLES, TRIANGLES):
// its forward, right and up axes, and the screen row where its forward axis lands.
// Sheared: forward and right level, up straight up, that row the horizon. Full: turned
// by the pitch and the roll, that row the screen point's
static double vF[3], vR[3], vU[3], vH;

static int cam_resolve(void)
{
	if (!C.set || (C.f <= 0))
		return 0;
	cdx = cos(C.yaw * TURN);
	cdy = sin(C.yaw * TURN);
	crx = cdy;			// (the right of the view direction)
	cry = -cdx;
	int p = C.pitch;
	if (p > 12743)
		p = 12743;		// (70 degrees at most)
	if (p < -12743)
		p = -12743;
	chor = C.sy + C.f * tan(p * TURN);
	if (!C.full) {
		vF[0] = cdx; vF[1] = cdy; vF[2] = 0;
		vR[0] = crx; vR[1] = cry; vR[2] = 0;
		vU[0] = 0; vU[1] = 0; vU[2] = 1;
		vH = chor;
	} else {
		int q = C.pitch;
		q = (q > 16384) ? 16384 : (q < -16384) ? -16384 : q;	// (straight up at most)
		double cp = cos(q * TURN), sp = sin(q * TURN), cr = cos(C.roll * TURN), sr = sin(C.roll * TURN);
		double u0[3] = { -sp * cdx, -sp * cdy, cp };	// up, before the roll
		double r0[3] = { crx, cry, 0 };
		vF[0] = cp * cdx; vF[1] = cp * cdy; vF[2] = sp;
		for (int i = 0; i < 3; ++i) {	// (roll: positive turns the view clockwise, the world counterclockwise)
			vR[i] = cr * r0[i] + sr * u0[i];
			vU[i] = -sr * r0[i] + cr * u0[i];
		}
		vH = C.sy;
	}
	return 1;
}

// a world point into view space: X right, Y up, Z the depth along the view
static inline void to_view(double wx, double wy, double wz, double *a_x, double *a_y, double *a_z)
{
	double dx = wx - C.x, dy = wy - C.y, dz = wz - C.z;
	*a_x = dx * vR[0] + dy * vR[1] + dz * vR[2];
	*a_y = dx * vU[0] + dy * vU[1] + dz * vU[2];
	*a_z = dx * vF[0] + dy * vF[1] + dz * vF[2];
}

// ---- drawing ----

// a picture scaled to the rectangle A_L, A_T, A_W x A_H (pixel centers inside it drawn),
// the texture's part TL, TT - TR, TB on it
static void draw_scaled(double a_l, double a_t, double a_w, double a_h, int32_t a_dep, const tex_t *t,
	int tl, int tt, int tr, int tbm, int a_lev, int fl)
{
	if ((a_w <= 0) || (a_h <= 0) || (tr <= tl) || (tbm <= tt))
		return;
	int x0 = (int)ceil(a_l - 0.5), x1 = (int)ceil(a_l + a_w - 0.5);
	int y0 = (int)ceil(a_t - 0.5), y1 = (int)ceil(a_t + a_h - 0.5);
	if (x0 < vl) x0 = vl;
	if (x1 > vr) x1 = vr;
	if (y0 < vt) y0 = vt;
	if (y1 > vb) y1 = vb;
	double dd = a_dep / 65536.0;
	for (int x = x0; x < x1; ++x) {
		if (!dpp && !dtest(x, 0, a_dep, fl))
			continue;
		int u = tl + (int)((x + 0.5 - a_l) / a_w * (tr - tl));
		if (u >= tr)
			u = tr - 1;
		if (fl & 32)
			u = tr - 1 - (u - tl);
		int l_any = 0;
		for (int y = y0; y < y1; ++y) {
			int v = tt + (int)((y + 0.5 - a_t) / a_h * (tbm - tt));
			if (v >= tbm)
				v = tbm - 1;
			unsigned c = texel(t, u, v);
			if ((fl & 4) && (c & 0x8000))
				continue;
			if (dpp && !dtest(x, y, a_dep, fl))
				continue;
			put(x, y, shade(c, a_lev, dd, fl), fl);
			if (dpp)
				dwrite(x, y, a_dep, fl);
			l_any = 1;
		}
		if (!dpp && l_any)
			dwrite(x, 0, a_dep, fl);
	}
}

// COLUMNS (10)
static int c_columns(uint32_t a, int len)
{
	if (!tgt_resolve())
		return 0;
	int n = r16(a + 4);
	if (6 + n * 24 > len)
		return 0;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 6 + i * 24;
		int x = s16(e), top = s16(e + 2), bot = s16(e + 4);
		tex_t t;
		if (!tex_get(r16(e + 6), &t))
			return 0;
		int u = r16(e + 8);
		int64_t v = s32(e + 10), st = s32(e + 14);
		int lev = r8(e + 18), fl = r8(e + 19);
		int32_t dep = s32(e + 20);
		if ((x < vl) || (x >= vr))
			continue;
		int y0 = (top < vt) ? vt : top, y1 = (bot > vb) ? vb : bot;
		if (y0 >= y1)
			continue;
		if (!dpp && !dtest(x, 0, dep, fl))
			continue;
		v += st * (y0 - top);
		double dd = dep / 65536.0;
		for (int y = y0; y < y1; ++y, v += st) {
			unsigned c = texel(&t, u, (int)(v >> 16));
			if ((fl & 4) && (c & 0x8000))
				continue;
			if (dpp && !dtest(x, y, dep, fl))
				continue;
			put(x, y, shade(c, lev, dd, fl), fl);
			if (dpp)
				dwrite(x, y, dep, fl);
		}
		if (!dpp)
			dwrite(x, 0, dep, fl);
	}
	return 1;
}

// SPRITE (12): flag bit 7 world sprites, else screen sprites
static int c_sprite(int a_flags, uint32_t a, int len)
{
	if (!tgt_resolve())
		return 0;
	int l_world = a_flags & 0x80;
	if (l_world && !cam_resolve())
		return 0;
	int n = r16(a + 4);
	if (6 + n * 32 > len)
		return 0;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 6 + i * 32;
		tex_t t;
		if (!tex_get(r16(e + 20), &t))
			return 0;
		int tl = s16(e + 22), tt = s16(e + 24), tr = s16(e + 26), tbm = s16(e + 28);
		int lev = r8(e + 30), fl = r8(e + 31);
		if (!l_world) {
			draw_scaled(s16(e), s16(e + 2), s16(e + 4), s16(e + 6), s32(e + 8), &t, tl, tt, tr, tbm, lev, fl);
			continue;
		}
		double lat, up, d;
		to_view(fx16(e), fx16(e + 4), fx16(e + 8), &lat, &up, &d);
		double l_near = (C.nearp > 1.0 / 65536) ? C.nearp : 1.0 / 65536;
		if (d < l_near)
			continue;
		double k = C.f / d;
		double pw = fx16(e + 12) * k, ph = fx16(e + 16) * k;
		double bottom = vH - up * k;
		draw_scaled(C.sx + lat * k - pw / 2, bottom - ph, pw, ph, to16(d), &t, tl, tt, tr, tbm, lev, fl);
	}
	return 1;
}

// BLITSCALE (14): a picture of 16 bit pixels scaled to a rectangle of the target
static int c_blitscale(int fl, uint32_t a)
{
	if (!tgt_resolve())
		return 0;
	uint32_t src = r32(a + 4) & MEMTOP;
	int sw = s16(a + 8), sh = s16(a + 10), stride = r16(a + 12);
	int dx = s16(a + 14), dy = s16(a + 16), dw = s16(a + 18), dh = s16(a + 20);
	if ((sw <= 0) || (sh <= 0) || (dw <= 0) || (dh <= 0))
		return 1;
	int x0 = (dx < vl) ? vl : dx, x1 = (dx + dw > vr) ? vr : dx + dw;
	int y0 = (dy < vt) ? vt : dy, y1 = (dy + dh > vb) ? vb : dy + dh;
	for (int y = y0; y < y1; ++y) {
		int sy = (int)((int64_t)(y - dy) * sh / dh);
		for (int x = x0; x < x1; ++x) {
			int sx = (int)((int64_t)(x - dx) * sw / dw);
			if (fl & 32)
				sx = sw - 1 - sx;
			unsigned c = r16(src + (uint32_t)sy * stride + sx * 2);
			if ((fl & 4) && (c & 0x8000))
				continue;
			put(x, y, c, fl);
		}
	}
	return 1;
}

// CLEAR (6): flag bit 0 the view in a color, bit 1 the depth buffer
static int c_clear(int fl, uint32_t a)
{
	if (!tgt_resolve())
		return 0;
	if (fl & 1) {
		unsigned c = r16(a + 4);
		for (int y = vt; y < vb; ++y) {
			uint32_t p = tb + (uint32_t)y * ts + vl * 2;
			for (int x = vl; x < vr; ++x, p += 2) {
				M[p] = c & 0xff;
				M[p + 1] = c >> 8;
			}
		}
		g_pixels += (uint32_t)(vr - vl) * (vb - vt);
	}
	if ((fl & 2) && dok) {
		uint32_t n = dpp ? (uint32_t)(vr - vl) * (vb - vt) : (uint32_t)(vr - vl);
		for (uint32_t i = 0; i < n; ++i)
			w32(db + i * 4, FAR);
	}
	return 1;
}

// ---- the grid ----

static inline int cell(int x, int y) { return r8(G.map + (uint32_t)y * G.w + x); }
static inline int inmap(int x, int y) { return (x >= 0) && (y >= 0) && (x < G.w) && (y < G.h); }
static inline int slide(int x, int y) { return G.slide ? r8(G.slide + (uint32_t)y * G.w + x) : 0; }
static inline uint32_t wtype(int t) { return G.wt + t * 8; }

// GRID's parameters (also RAYCAST's first ones)
static int grid_set(uint32_t a)
{
	G.map = r32(a + 4) & MEMTOP;
	G.w = r8(a + 8) ? r8(a + 8) : 256;
	G.h = r8(a + 9) ? r8(a + 9) : 256;
	G.wt = r32(a + 12) & MEMTOP;
	G.slide = r32(a + 16) & MEMTOP;
	G.set = 1;
	return 1;
}

// the push wall in cell X, Y: the corner of its block where its slide has moved it. 0 if
// there's none there
static int pushbox(int x, int y, double *a_x0, double *a_y0, int *a_dir)
{
	if (!inmap(x, y))
		return 0;
	int t = cell(x, y);
	if (!t)
		return 0;
	int fl = r8(wtype(t) + 4);
	if (!(fl & 4) || (fl & 1))
		return 0;
	double s = slide(x, y) / 256.0;
	int d = (fl >> 3) & 3;
	*a_dir = d;
	*a_x0 = x + ((d == 0) ? s : (d == 2) ? -s : 0);
	*a_y0 = y + ((d == 1) ? s : (d == 3) ? -s : 0);
	return 1;
}

// where a ray enters the 1 x 1 block at BX, BY: its T and the face (0 north, 1 east,
// 2 south, 3 west). 0 if it doesn't (or starts inside)
static int raybox(double ox, double oy, double dx, double dy, double bx, double by, double *a_t, int *a_face)
{
	double tx0, tx1, ty0, ty1;
	if (dx == 0) {
		if ((ox < bx) || (ox > bx + 1))
			return 0;
		tx0 = -1e30;
		tx1 = 1e30;
	} else {
		double t1 = (bx - ox) / dx, t2 = (bx + 1 - ox) / dx;
		tx0 = (t1 < t2) ? t1 : t2;
		tx1 = (t1 < t2) ? t2 : t1;
	}
	if (dy == 0) {
		if ((oy < by) || (oy > by + 1))
			return 0;
		ty0 = -1e30;
		ty1 = 1e30;
	} else {
		double t1 = (by - oy) / dy, t2 = (by + 1 - oy) / dy;
		ty0 = (t1 < t2) ? t1 : t2;
		ty1 = (t1 < t2) ? t2 : t1;
	}
	double tn = (tx0 > ty0) ? tx0 : ty0, tf = (tx1 < ty1) ? tx1 : ty1;
	if ((tn > tf) || (tn < 0))
		return 0;
	*a_t = tn;
	if (tx0 > ty0)
		*a_face = (dx > 0) ? 3 : 1;
	else
		*a_face = (dy > 0) ? 2 : 0;
	return 1;
}

// the texture's u (0-1) at a point FX, FY (0-1 across the block) of a face, so that no
// face is seen mirrored
static double faceu(int a_face, double fx, double fy)
{
	switch (a_face) {
	case 0: return 1 - fx;
	case 1: return fy;
	case 2: return fx;
	default: return 1 - fy;
	}
}

typedef struct {
	int hit;
	double t;		// the ray's parameter there
	int cx, cy, face, type;
	double u;		// 0-1 across the face
	int frame;		// a door's side wall: the door's wall type
} rhit_t;

// cast a ray from OX, OY along DX, DY through the grid (out to T = A_TMAX): the first
// wall, door or push wall it meets. The cell it starts in only stops it with a door or a
// push wall
static void cast(double ox, double oy, double dx, double dy, double a_tmax, rhit_t *h)
{
	h->hit = 0;
	int mx = (int)floor(ox), my = (int)floor(oy);
	if (!inmap(mx, my))
		return;
	double ddx = (dx == 0) ? 1e30 : fabs(1 / dx), ddy = (dy == 0) ? 1e30 : fabs(1 / dy);
	int sx = (dx < 0) ? -1 : 1, sy = (dy < 0) ? -1 : 1;
	double sdx = (dx < 0) ? (ox - mx) * ddx : (mx + 1 - ox) * ddx;
	double sdy = (dy < 0) ? (oy - my) * ddy : (my + 1 - oy) * ddy;
	double te = 0;
	int side = 0, first = 1, prevdoor = 0;
	for (int guard = 0; guard < 2 * (G.w + G.h) + 8; ++guard) {
		double tx = (sdx < sdy) ? sdx : sdy;	// where the ray leaves this cell
		int t = cell(mx, my), fl = t ? r8(wtype(t) + 4) : 0;
		if (t && (fl & 1)) {
			// a door: a thin wall across the middle of the cell, slid open by its slide
			double s = slide(mx, my) / 256.0, td, p;
			int face;
			if (fl & 2) {		// east to west: the line y = my + 0.5
				td = (dy != 0) ? (my + 0.5 - oy) / dy : -1;
				p = ox + dx * td - mx;
				face = (dy > 0) ? 2 : 0;
			} else {		// north to south: x = mx + 0.5
				td = (dx != 0) ? (mx + 0.5 - ox) / dx : -1;
				p = oy + dy * td - my;
				face = (dx > 0) ? 3 : 1;
			}
			if ((td >= te) && (td <= tx) && (td >= 0) && (p >= s) && (td <= a_tmax)) {
				h->hit = 1;
				h->t = td;
				h->cx = mx;
				h->cy = my;
				h->face = face;
				h->type = t;
				h->u = p - s;
				h->frame = 0;
				return;
			}
		} else if (t && !(fl & 4) && !first) {
			h->hit = 1;
			h->t = te;
			h->cx = mx;
			h->cy = my;
			h->face = side ? ((sy > 0) ? 2 : 0) : ((sx > 0) ? 3 : 1);
			h->type = t;
			h->u = faceu(h->face, ox + dx * te - mx, oy + dy * te - my);
			h->frame = prevdoor;
			return;
		}
		// push walls: this cell's own, and one moving into it from next door
		static const int l_nx[5] = { 0, -1, 0, 1, 0 }, l_ny[5] = { 0, 0, -1, 0, 1 };
		double l_bt = 1e30;
		for (int k = 0; k < 5; ++k) {
			double bx, by, bt;
			int d, face;
			int px = mx + l_nx[k], py = my + l_ny[k];
			if (!pushbox(px, py, &bx, &by, &d))
				continue;
			if ((k > 0) && ((d != k - 1) || !slide(px, py)))
				continue;	// (not moving this way)
			if (raybox(ox, oy, dx, dy, bx, by, &bt, &face) && (bt >= te - 1e-9) && (bt <= tx + 1e-9) && (bt < l_bt)) {
				l_bt = bt;
				h->hit = 1;
				h->t = bt;
				h->cx = px;
				h->cy = py;
				h->face = face;
				h->type = cell(px, py);
				h->u = faceu(face, ox + dx * bt - bx, oy + dy * bt - by);
				h->frame = 0;
			}
		}
		if (h->hit) {
			if (h->t > a_tmax)
				h->hit = 0;
			return;
		}
		prevdoor = (t && (fl & 1)) ? t : 0;
		if (sdx < sdy) {
			te = sdx;
			sdx += ddx;
			mx += sx;
			side = 0;
		} else {
			te = sdy;
			sdy += ddy;
			my += sy;
			side = 1;
		}
		first = 0;
		if ((te > a_tmax) || !inmap(mx, my))
			return;
	}
}

// RAYCAST (20)
static int c_raycast(uint32_t a)
{
	grid_set(a);
	if (!tgt_resolve() || !cam_resolve())
		return 0;
	int l_fc = r8(a + 20);
	unsigned l_ceil = r16(a + 22), l_floor = r16(a + 24);
	uint32_t l_hits = r32(a + 26) & MEMTOP;
	if (l_fc > 2)
		return 0;
	if (l_hits && (vr > vl) && !mem_driver_writable(l_hits, (vr - vl) * 12))
		return 0;
	tex_t l_ct, l_ft;
	if ((l_fc == 2) && (!tex_get(l_ceil, &l_ct) || !tex_get(l_floor, &l_ft)))
		return 0;
	for (int x = vl; x < vr; ++x) {
		double k = (x + 0.5 - C.sx) / C.f;
		double rdx = cdx + crx * k, rdy = cdy + cry * k;
		rhit_t h;
		cast(C.x, C.y, rdx, rdy, 1e9, &h);
		int y0, y1;			// the wall's rows
		int32_t dep = FAR;
		int tu = 0;
		if (h.hit && (h.t > 1e-6)) {
			double d = h.t;	// (the ray's step along the view direction is 1: this is the depth)
			dep = to16(d);
			double top = chor - (1 - C.z) * C.f / d, bot = chor + C.z * C.f / d;
			uint32_t e = wtype(h.type);
			int tn = ((h.face & 1) == 0) ? r16(e) : r16(e + 2);
			if (h.frame)
				tn = r16(wtype(h.frame) + 6);
			tex_t t;
			if (!tex_get(tn, &t))
				return 0;
			tu = (int)(h.u * t.w);
			if (tu >= t.w)
				tu = t.w - 1;
			if (tu < 0)
				tu = 0;
			int lev = r8(e + 5);
			y0 = (int)ceil(top - 0.5);
			y1 = (int)ceil(bot - 0.5);
			int a0 = (y0 < vt) ? vt : y0, a1 = (y1 > vb) ? vb : y1;
			for (int y = a0; y < a1; ++y) {
				int tv = (int)((y + 0.5 - top) / (bot - top) * t.h);
				put(x, y, shade(texel(&t, tu, tv), lev, d, 0), 0);
				if (dpp)
					dwrite(x, y, dep, 2);
			}
		} else {
			y0 = y1 = (int)ceil(chor - 0.5);
			h.hit = 0;
		}
		if (y0 < vt) y0 = vt;
		if (y0 > vb) y0 = vb;
		if (y1 > vb) y1 = vb;
		if (y1 < vt) y1 = vt;
		if (!dpp)
			dwrite(x, 0, dep, 2);
		// the ceiling above the wall and the floor below it
		if (l_fc == 1) {
			for (int y = vt; y < y0; ++y)
				put(x, y, l_ceil, 0);
			for (int y = y1; y < vb; ++y)
				put(x, y, l_floor, 0);
		} else if (l_fc == 2) {
			for (int y = vt; y < y0; ++y) {
				double den = chor - (y + 0.5);
				if (den <= 0)
					continue;
				double dist = (1 - C.z) * C.f / den;
				double wx = C.x + rdx * dist, wy = C.y + rdy * dist;
				unsigned c = texel(&l_ct, (int)floor(wx * l_ct.w) & (l_ct.w - 1), (int)floor(wy * l_ct.h) & (l_ct.h - 1));
				put(x, y, shade(c, 255, dist, 0), 0);
				if (dpp)
					dwrite(x, y, to16(dist), 2);
			}
			for (int y = y1; y < vb; ++y) {
				double den = (y + 0.5) - chor;
				if (den <= 0)
					continue;
				double dist = C.z * C.f / den;
				double wx = C.x + rdx * dist, wy = C.y + rdy * dist;
				unsigned c = texel(&l_ft, (int)floor(wx * l_ft.w) & (l_ft.w - 1), (int)floor(wy * l_ft.h) & (l_ft.h - 1));
				put(x, y, shade(c, 255, dist, 0), 0);
				if (dpp)
					dwrite(x, y, to16(dist), 2);
			}
		}
		if (l_hits) {
			uint32_t p = l_hits + (x - vl) * 12;
			w32(p, dep);
			w8(p + 4, h.hit ? h.cx : 0);
			w8(p + 5, h.hit ? h.cy : 0);
			w8(p + 6, h.hit ? h.face : 0);
			w8(p + 7, h.hit ? h.type : 0);
			w16(p + 8, tu);
			w16(p + 10, 0);
		}
	}
	return 1;
}

// RAYQUERY (21): flag bit 0 a line of sight between two points, else a ray
static int c_rayquery(int fl, uint32_t a)
{
	if (!G.set)
		return 0;
	double ox = fx16(a + 4), oy = fx16(a + 8), dx, dy, tmax, len;
	uint32_t res = r32(a + 20) & MEMTOP;
	if (!mem_driver_writable(res, 10))
		return 0;
	if (fl & 1) {
		dx = fx16(a + 12) - ox;
		dy = fx16(a + 16) - oy;
		tmax = 1;
		len = sqrt(dx * dx + dy * dy);
	} else {
		dx = cos(r16(a + 12) * TURN);
		dy = sin(r16(a + 12) * TURN);
		tmax = fx16(a + 16);
		len = 1;
	}
	rhit_t h;
	cast(ox, oy, dx, dy, tmax, &h);
	w8(res, h.hit);
	w8(res + 1, h.hit ? h.type : 0);
	w8(res + 2, h.hit ? h.face : 0);
	w8(res + 3, 0);
	w32(res + 4, to16((h.hit ? h.t : tmax) * len));
	w8(res + 8, h.hit ? h.cx : 0);
	w8(res + 9, h.hit ? h.cy : 0);
	return 1;
}

// ---- collision ----

typedef struct {
	double x0, y0;
	int cx, cy, type;
} gbox_t;

// the blocks of the grid that a square of half size R at X, Y overlaps: walls, closed
// doors (slid less than 224), push walls where they are, and everything outside the map
static int gm_boxes(double x, double y, double r, gbox_t *a_b, int a_max)
{
	int n = 0;
	for (int cy = (int)floor(y - r) - 1; cy <= (int)floor(y + r) + 1; ++cy) {
		for (int cx = (int)floor(x - r) - 1; cx <= (int)floor(x + r) + 1; ++cx) {
			double bx = cx, by = cy;
			int t = 0, d;
			if (inmap(cx, cy)) {
				t = cell(cx, cy);
				if (!t)
					continue;
				int fl = r8(wtype(t) + 4);
				if ((fl & 1) && (slide(cx, cy) >= 224))
					continue;	// (an open door)
				if (!(fl & 1) && (fl & 4))
					pushbox(cx, cy, &bx, &by, &d);
			}
			if ((x + r > bx) && (x - r < bx + 1) && (y + r > by) && (y - r < by + 1) && (n < a_max)) {
				a_b[n].x0 = bx;
				a_b[n].y0 = by;
				a_b[n].cx = cx;
				a_b[n].cy = cy;
				a_b[n].type = t;
				++n;
			}
		}
	}
	return n;
}

// GRIDMOVE (22)
static int c_gridmove(uint32_t a)
{
	if (!G.set)
		return 0;
	double x = fx16(a + 4), y = fx16(a + 8), mx = fx16(a + 12), my = fx16(a + 16), r = fx16(a + 20);
	uint32_t res = r32(a + 24) & MEMTOP;
	if (!mem_driver_writable(res, 12) || (r <= 0) || (r >= 4))
		return 0;
	const double eps = 1.0 / 65536;
	double l_most = (fabs(mx) > fabs(my)) ? fabs(mx) : fabs(my);
	double l_step = (r < 0.5) ? r / 2 : 0.25;
	int steps = (int)ceil(l_most / l_step);
	if (steps < 1)
		steps = 1;
	if (steps > 4096)
		steps = 4096;
	int l_stop = 0, l_type = 0, l_cx = 0, l_cy = 0;
	gbox_t b[64];
	for (int s = 0; s < steps; ++s) {
		double sx = mx / steps, sy = my / steps;
		if (sx != 0) {
			x += sx;
			int n = gm_boxes(x, y, r, b, 64);
			for (int i = 0; i < n; ++i) {
				if (sx > 0) {
					if (x > b[i].x0 - r - eps)
						x = b[i].x0 - r - eps;
				} else if (x < b[i].x0 + 1 + r + eps)
					x = b[i].x0 + 1 + r + eps;
				l_stop |= 1;
				l_type = b[i].type;
				l_cx = b[i].cx;
				l_cy = b[i].cy;
			}
		}
		if (sy != 0) {
			y += sy;
			int n = gm_boxes(x, y, r, b, 64);
			for (int i = 0; i < n; ++i) {
				if (sy > 0) {
					if (y > b[i].y0 - r - eps)
						y = b[i].y0 - r - eps;
				} else if (y < b[i].y0 + 1 + r + eps)
					y = b[i].y0 + 1 + r + eps;
				l_stop |= 2;
				l_type = b[i].type;
				l_cx = b[i].cx;
				l_cy = b[i].cy;
			}
		}
	}
	w32(res, to16(x));
	w32(res + 4, to16(y));
	w8(res + 8, l_stop);
	w8(res + 9, l_type);
	w8(res + 10, l_cx & 0xff);
	w8(res + 11, l_cy & 0xff);
	return 1;
}

// OVERLAP (15): which shapes touch, or what a ray passes through
typedef struct {
	double c[3], e[3];	// the center; the half sizes (a sphere: e[0] the radius; a cylinder: e[0] the radius, e[2] the half height)
	int type, grp, react, idx;
	double lo, hi;		// its extent along x
} shp_t;

static double sq(double v) { return v * v; }
static double clampd(double v, double lo, double hi) { return (v < lo) ? lo : (v > hi) ? hi : v; }

// the point of shape S nearest P
static void nearest(const shp_t *s, const double *p, double *q)
{
	if (s->type == 0) {
		for (int i = 0; i < 3; ++i)
			q[i] = clampd(p[i], s->c[i] - s->e[i], s->c[i] + s->e[i]);
	} else if (s->type == 1) {
		double d = sqrt(sq(p[0] - s->c[0]) + sq(p[1] - s->c[1]) + sq(p[2] - s->c[2]));
		for (int i = 0; i < 3; ++i)
			q[i] = (d <= s->e[0]) ? p[i] : s->c[i] + (p[i] - s->c[i]) * s->e[0] / d;
	} else {
		double d = sqrt(sq(p[0] - s->c[0]) + sq(p[1] - s->c[1]));
		for (int i = 0; i < 2; ++i)
			q[i] = (d <= s->e[0]) ? p[i] : s->c[i] + (p[i] - s->c[i]) * s->e[0] / d;
		q[2] = clampd(p[2], s->c[2] - s->e[2], s->c[2] + s->e[2]);
	}
}

static int touch(const shp_t *a, const shp_t *b)
{
	if (a->type > b->type) {
		const shp_t *t = a;
		a = b;
		b = t;
	}
	if (b->type == 1) {			// anything and a sphere: the nearest point
		double q[3];
		nearest(a, b->c, q);
		return sq(q[0] - b->c[0]) + sq(q[1] - b->c[1]) + sq(q[2] - b->c[2]) <= sq(b->e[0]);
	}
	if (a->type == 0 && b->type == 0) {
		for (int i = 0; i < 3; ++i)
			if (fabs(a->c[i] - b->c[i]) > a->e[i] + b->e[i])
				return 0;
		return 1;
	}
	double az = a->e[2], bz = b->e[2];	// (a box's and a cylinder's half heights)
	if (fabs(a->c[2] - b->c[2]) > az + bz)
		return 0;
	if (a->type == 2)			// two cylinders
		return sq(a->c[0] - b->c[0]) + sq(a->c[1] - b->c[1]) <= sq(a->e[0] + b->e[0]);
	// a box and a cylinder: the box's nearest point to the axis, across
	double qx = clampd(b->c[0], a->c[0] - a->e[0], a->c[0] + a->e[0]);
	double qy = clampd(b->c[1], a->c[1] - a->e[1], a->c[1] + a->e[1]);
	return sq(qx - b->c[0]) + sq(qy - b->c[1]) <= sq(b->e[0]);
}

// the part of the segment P + t D (t 0-1) inside shape S: 0 if none
static int seg_in(const shp_t *s, const double *p, const double *d, double *a_t0)
{
	double t0 = 0, t1 = 1;
	// the slabs to clip to: a box's three, a cylinder's height
	for (int i = 0; i < 3; ++i) {
		if (s->type == 1)
			break;
		if ((s->type == 2) && (i != 2))
			continue;
		double lo = s->c[i] - s->e[i], hi = s->c[i] + s->e[i];
		if (d[i] == 0) {
			if ((p[i] < lo) || (p[i] > hi))
				return 0;
			continue;
		}
		double a = (lo - p[i]) / d[i], b = (hi - p[i]) / d[i];
		if (a > b) {
			double t = a;
			a = b;
			b = t;
		}
		if (a > t0) t0 = a;
		if (b < t1) t1 = b;
		if (t0 > t1)
			return 0;
	}
	if (s->type != 0) {			// a sphere (3 axes) or a cylinder's circle (2)
		int n = (s->type == 1) ? 3 : 2;
		double A = 0, B = 0, Cc = -sq(s->e[0]);
		for (int i = 0; i < n; ++i) {
			double o = p[i] - s->c[i];
			A += d[i] * d[i];
			B += 2 * o * d[i];
			Cc += o * o;
		}
		if (A == 0) {
			if (Cc > 0)
				return 0;
		} else {
			double disc = B * B - 4 * A * Cc;
			if (disc < 0)
				return 0;
			double q = sqrt(disc);
			double a = (-B - q) / (2 * A), b = (-B + q) / (2 * A);
			if (a > t0) t0 = a;
			if (b < t1) t1 = b;
			if (t0 > t1)
				return 0;
		}
	}
	*a_t0 = t0;
	return 1;
}

static int cmp_lo(const void *a, const void *b)
{
	double x = ((const shp_t *)a)->lo, y = ((const shp_t *)b)->lo;
	return (x < y) ? -1 : (x > y) ? 1 : 0;
}

typedef struct {
	double f;
	int idx;
} rayhit_t;

static int cmp_f(const void *a, const void *b)
{
	const rayhit_t *x = a, *y = b;
	if (x->f != y->f)
		return (x->f < y->f) ? -1 : 1;
	return x->idx - y->idx;
}

static int c_overlap(int fl, uint32_t a, int len)
{
	int n = r16(a + 4), l_max = r16(a + 6);
	uint32_t res = r32(a + 8) & MEMTOP;
	if (40 + n * 32 > len)
		return 0;
	int l_ray = fl & 1;
	if (!mem_driver_writable(res, 2 + l_max * (l_ray ? 8 : 4)))
		return 0;
	shp_t *s = malloc(sizeof(shp_t) * (n ? n : 1));
	if (!s)
		return 0;
	int m = 0;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 40 + i * 32;
		shp_t *p = &s[m];
		for (int k = 0; k < 3; ++k) {
			p->c[k] = fx16(e + k * 4);
			p->e[k] = fabs(fx16(e + 12 + k * 4));
		}
		p->type = r8(e + 24);
		p->grp = r8(e + 25);
		p->react = r8(e + 26);
		p->idx = i;
		if ((p->type > 2) || !r8(e + 27))
			continue;		// (an unknown kind, or off)
		if (p->type == 1)
			p->e[1] = p->e[2] = p->e[0];
		if (p->type == 2)
			p->e[1] = p->e[0];
		p->lo = p->c[0] - p->e[0];
		p->hi = p->c[0] + p->e[0];
		++m;
	}
	uint32_t l_count = 0;
	if (!l_ray) {
		qsort(s, m, sizeof(shp_t), cmp_lo);
		for (int i = 0; i < m; ++i) {
			for (int j = i + 1; (j < m) && (s[j].lo <= s[i].hi); ++j) {
				if (!((s[i].react & s[j].grp) || (s[j].react & s[i].grp)) || !touch(&s[i], &s[j]))
					continue;
				if (l_count < (uint32_t)l_max) {
					int x = s[i].idx, y = s[j].idx;
					w16(res + 2 + l_count * 4, (x < y) ? x : y);
					w16(res + 4 + l_count * 4, (x < y) ? y : x);
				}
				if (l_count < 65535)
					++l_count;
			}
		}
	} else {
		double p[3], d[3];
		for (int k = 0; k < 3; ++k) {
			p[k] = fx16(a + 12 + k * 4);
			d[k] = fx16(a + 24 + k * 4) - p[k];
		}
		int l_grp = r8(a + 36);
		rayhit_t *h = malloc(sizeof(rayhit_t) * (m ? m : 1));
		if (!h) {
			free(s);
			return 0;
		}
		for (int i = 0; i < m; ++i) {
			double t0;
			if ((s[i].grp & l_grp) && seg_in(&s[i], p, d, &t0)) {
				h[l_count].f = t0;
				h[l_count].idx = s[i].idx;
				++l_count;
			}
		}
		qsort(h, l_count, sizeof(rayhit_t), cmp_f);
		for (uint32_t i = 0; (i < l_count) && (i < (uint32_t)l_max); ++i) {
			w16(res + 2 + i * 8, h[i].idx);
			w16(res + 4 + i * 8, 0);
			w32(res + 6 + i * 8, to16(h[i].f));
		}
		if (l_count > 65535)
			l_count = 65535;
		free(h);
	}
	w16(res, l_count);
	free(s);
	return 1;
}

// ---- stage 2: the sector renderer (FRAMEBEGIN, SECTORS, SKY, SEGS), SPANS, PARTICLES ----

#define MAXCOL 1024			// the widest view FRAMEBEGIN takes
#define NOTEX 0xffff			// a texture of $FFFF: none (a sector's ceiling: the sky)

static struct {				// SECTORS
	uint32_t tab;
	int n;
	double scale;			// texels per world unit
} SC;
static struct {				// SKY
	int tex, rep;
} SK;
static struct {				// the frame FRAMEBEGIN started: each column's open rows
	int on;
	int l, t, r, b;			// its view
	uint32_t tb;			// and target
	int open;			// the columns still open
	int16_t top[MAXCOL], bot[MAXCOL];
} F;

typedef struct {
	double fz, cz;
	int ft, ct, lev;
} sec_t;

static int sec_get(int a_n, sec_t *s)
{
	if ((a_n < 0) || (a_n >= SC.n))
		return 0;
	uint32_t e = SC.tab + (uint32_t)a_n * 16;
	s->fz = fx16(e);
	s->cz = fx16(e + 4);
	s->ft = r16(e + 8);
	s->ct = r16(e + 10);
	s->lev = r8(e + 12);
	return 1;
}

static inline int lim255(int v) { return (v < 0) ? 0 : (v > 255) ? 255 : v; }

// FRAMEBEGIN (30): every column of the view open, IO_G3_FULL $00, the depth buffer cleared
static int c_framebegin(void)
{
	if (!tgt_resolve() || (vr - vl > MAXCOL))
		return 0;
	F.l = vl;
	F.t = vt;
	F.r = vr;
	F.b = vb;
	F.tb = tb;
	for (int x = 0; x < vr - vl; ++x) {
		F.top[x] = vt;
		F.bot[x] = vb;
	}
	F.open = (vb > vt) ? vr - vl : 0;
	F.on = 1;
	if (dok) {
		uint32_t n = dpp ? (uint32_t)(vr - vl) * (vb - vt) : (uint32_t)(vr - vl);
		for (uint32_t i = 0; i < n; ++i)
			w32(db + i * 4, FAR);
	}
	IO[IO_G3_FULL] = F.open ? 0 : 0x80;
	return 1;
}

// a floor or ceiling at height H over rows Y0 - Y1 of column X, whose ray is RDX, RDY: its
// texture TN (the sky if a ceiling's is NOTEX), light A_LEV
static int plane_col(int x, int y0, int y1, double h, int tn, int a_lev, double rdx, double rdy, int a_ceil)
{
	if (y0 >= y1)
		return 1;
	tex_t t;
	if (tn == NOTEX) {
		if (!a_ceil)
			return 1;		// (a floor with no texture: not drawn)
		if (!tex_get(SK.tex, &t))
			return 0;
		double ang = atan2(rdy, rdx) / (2 * M_PI);
		int u = (int)floor(-ang * (SK.rep ? SK.rep : 1) * t.w) & (t.w - 1);
		for (int y = y0; y < y1; ++y) {
			if (dpp && dok && (s32(didx(x, y)) < FAR))
				continue;	// (a masked wall in front)
			// by the row's angle above the horizon: the bottom row at the horizon, the
			// top straight up
			double elev = atan((chor - (y + 0.5)) / C.f);
			int v = (int)floor(t.h * (1 - elev / (M_PI / 2)));
			v = (v < 0) ? 0 : (v >= t.h) ? t.h - 1 : v;
			put(x, y, texel(&t, u, v), 0);
		}
		return 1;
	}
	if (!tex_get(tn, &t))
		return 0;
	double l_h = a_ceil ? h - C.z : C.z - h;
	if (l_h <= 0)
		return 1;			// (the plane faces away)
	for (int y = y0; y < y1; ++y) {
		double den = a_ceil ? chor - (y + 0.5) : (y + 0.5) - chor;
		if (den <= 0)
			continue;
		double dist = l_h * C.f / den;
		int32_t dep = to16(dist);
		if (dpp && !dtest(x, y, dep, 1))
			continue;
		double wx = C.x + rdx * dist, wy = C.y + rdy * dist;
		unsigned c = texel(&t, (int)floor(wx * SC.scale) & (t.w - 1), (int)floor(-wy * SC.scale) & (t.h - 1));
		put(x, y, shade(c, a_lev, dist, 0), 0);
		if (dpp)
			dwrite(x, y, dep, 2);
	}
	return 1;
}

// a piece of wall over rows Y0 - Y1 of column X at depth D: texture TN at u U (world
// units), v VOFF + (VREF - z). A_MASKED: see-through texels are skipped
static int wall_col(int x, int y0, int y1, double d, int tn, double u, double vref, double voff, int a_lev, int a_masked)
{
	if ((y0 >= y1) || (tn == NOTEX))
		return 1;
	tex_t t;
	if (!tex_get(tn, &t))
		return 0;
	int tu = (int)floor(u * SC.scale) & (t.w - 1);
	int32_t dep = to16(d);
	double l_zpr = d / C.f;		// z per row
	for (int y = y0; y < y1; ++y) {
		if (dpp && !dtest(x, y, dep, 1))
			continue;
		double z = C.z + (chor - (y + 0.5)) * l_zpr;
		unsigned c = texel(&t, tu, (int)floor((voff + vref - z) * SC.scale) & (t.h - 1));
		if (a_masked && (c & 0x8000))
			continue;
		put(x, y, shade(c, a_lev, d, 0), 0);
		if (dpp)
			dwrite(x, y, dep, 2);
	}
	return 1;
}

static inline int rowof(double y) { return (int)ceil(y - 0.5); }

// close column X (relative to the view) at depth D
static void col_close(int i, double d)
{
	F.top[i] = F.bot[i];
	--F.open;
	if (dok && !dpp)
		dwrite(F.l + i, 0, to16(d), 2);
}

// one wall of SEGS, its entry at E
static int seg_draw(uint32_t e)
{
	double x1 = fx16(e), y1 = fx16(e + 4), x2 = fx16(e + 8), y2 = fx16(e + 12);
	int fs = r16(e + 16), bs = r16(e + 18);
	int t_up = r16(e + 20), t_mid = r16(e + 22), t_low = r16(e + 24);
	double u0 = fx16(e + 28), voff = fx16(e + 32);
	int fl = r8(e + 36), dlev = (int8_t)r8(e + 37);
	double len = hypot(x2 - x1, y2 - y1);
	if (len <= 0)
		return 1;
	// the front is on the right going from the first end to the second
	if ((C.x - x1) * (y2 - y1) - (C.y - y1) * (x2 - x1) <= 0) {
		if ((bs == NOTEX) || (fl & 16))
			return 1;		// (a solid wall, or one seen from its front only, from behind)
		double t;
		t = x1; x1 = x2; x2 = t;
		t = y1; y1 = y2; y2 = t;
		int s = fs; fs = bs; bs = s;
	}
	int two = (bs != NOTEX);
	sec_t Fs, Bs;
	if (!sec_get(fs, &Fs) || (two && !sec_get(bs, &Bs)))
		return 0;
	// into view space: depth along the view, and across it (to the right)
	double d1 = (x1 - C.x) * cdx + (y1 - C.y) * cdy, l1 = (x1 - C.x) * crx + (y1 - C.y) * cry;
	double d2 = (x2 - C.x) * cdx + (y2 - C.y) * cdy, l2 = (x2 - C.x) * crx + (y2 - C.y) * cry;
	double l_near = (C.nearp > 1.0 / 256) ? C.nearp : 1.0 / 256;
	if ((d1 < l_near) && (d2 < l_near))
		return 1;
	double ta = 0, tz = 1;		// the part in front of the near plane
	if (d1 < l_near)
		ta = (l_near - d1) / (d2 - d1);
	if (d2 < l_near)
		tz = (l_near - d1) / (d2 - d1);
	double dd = d2 - d1, dl = l2 - l1;
	double sxa = C.sx + C.f * (l1 + ta * dl) / (d1 + ta * dd);
	double sxz = C.sx + C.f * (l1 + tz * dl) / (d1 + tz * dd);
	if (sxa >= sxz)
		return 1;
	int xa = rowof(sxa), xz = rowof(sxz);
	if (xa < F.l) xa = F.l;
	if (xz > F.r) xz = F.r;
	int lev = lim255(Fs.lev + dlev);
	int l_skyhack = two && (Fs.ct == NOTEX) && (Bs.ct == NOTEX);
	for (int x = xa; x < xz; ++x) {
		int i = x - F.l;
		int top = F.top[i], bot = F.bot[i];
		if (top >= bot)
			continue;
		double k = (x + 0.5 - C.sx) / C.f;
		double den = dl - k * dd;
		if (fabs(den) < 1e-12)
			continue;
		double t = (k * d1 - l1) / den;
		t = (t < ta) ? ta : (t > tz) ? tz : t;
		double d = d1 + t * dd;
		if (d < l_near)
			d = l_near;
		double u = u0 + t * len;
		double rdx = cdx + crx * k, rdy = cdy + cry * k;
		double sc = C.f / d;
		int wy0 = rowof(chor - (Fs.cz - C.z) * sc), wy1 = rowof(chor - (Fs.fz - C.z) * sc);
		int by0 = 0, by1 = 0;
		if (two) {
			by0 = rowof(chor - (Bs.cz - C.z) * sc);
			by1 = rowof(chor - (Bs.fz - C.z) * sc);
		}
		// the ceiling above the wall, the floor below it
		int l_cend = (l_skyhack && (by0 > wy0)) ? by0 : wy0;
		if (!plane_col(x, top, (l_cend < bot) ? l_cend : bot, Fs.cz, Fs.ct, Fs.lev, rdx, rdy, 1))
			return 0;
		if (!plane_col(x, (wy1 > top) ? wy1 : top, bot, Fs.fz, Fs.ft, Fs.lev, rdx, rdy, 0))
			return 0;
		int a0 = (wy0 > top) ? wy0 : top, a1 = (wy1 < bot) ? wy1 : bot;
		if (!two) {
			double vref = (fl & 1) ? Fs.fz : Fs.cz;
			if (!wall_col(x, a0, a1, d, t_mid, u, vref, voff, lev, 0))
				return 0;
			col_close(i, d);
			continue;
		}
		if ((Bs.cz < Fs.cz) && !l_skyhack) {
			double vref = (fl & 2) ? Fs.cz : Bs.cz;
			if (!wall_col(x, a0, (by0 < a1) ? by0 : a1, d, t_up, u, vref, voff, lev, 0))
				return 0;
		}
		if (Bs.fz > Fs.fz) {
			double vref = (fl & 1) ? Fs.fz : Bs.fz;
			if (!wall_col(x, (by1 > a0) ? by1 : a0, a1, d, t_low, u, vref, voff, lev, 0))
				return 0;
		}
		int o0 = (by0 > a0) ? by0 : a0, o1 = (by1 < a1) ? by1 : a1;	// the opening
		if ((fl & 4) && (o0 < o1)) {
			double vref = (fl & 1) ? ((Fs.fz > Bs.fz) ? Fs.fz : Bs.fz) : ((Fs.cz < Bs.cz) ? Fs.cz : Bs.cz);
			if (!wall_col(x, o0, o1, d, t_mid, u, vref, voff, lev, 1))
				return 0;
		}
		if (o0 > top)
			F.top[i] = o0;
		if (o1 < bot)
			F.bot[i] = o1;
		if (F.top[i] >= F.bot[i])
			col_close(i, d);
	}
	return 1;
}

// SEGS (32): the seg table's address, the first seg, how many
static int c_segs(uint32_t a)
{
	if (!F.on || !cam_resolve() || !tgt_resolve())
		return 0;
	if ((vl != F.l) || (vt != F.t) || (vr != F.r) || (vb != F.b) || (tb != F.tb))
		return 0;			// (not the view FRAMEBEGIN started)
	uint32_t l_tab = r32(a + 4) & MEMTOP;
	int l_first = r16(a + 8), n = r16(a + 10);
	for (int i = 0; (i < n) && F.open; ++i)
		if (!seg_draw(l_tab + (uint32_t)(l_first + i) * 40))
			return 0;
	IO[IO_G3_FULL] = F.open ? 0 : 0x80;
	return 1;
}

// SPANS (11): horizontal runs of texture
static int c_spans(uint32_t a, int len)
{
	if (!tgt_resolve())
		return 0;
	int n = r16(a + 4);
	if (6 + n * 32 > len)
		return 0;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 6 + i * 32;
		int y = s16(e), x0 = s16(e + 2), x1 = s16(e + 4);
		tex_t t;
		if (!tex_get(r16(e + 6), &t))
			return 0;
		int64_t u = s32(e + 8), v = s32(e + 12), du = s32(e + 16), dv = s32(e + 20);
		int lev = r8(e + 24), fl = r8(e + 25);
		int32_t dep = s32(e + 28);
		if ((y < vt) || (y >= vb))
			continue;
		int a0 = (x0 < vl) ? vl : x0, a1 = (x1 > vr) ? vr : x1;
		u += du * (a0 - x0);
		v += dv * (a0 - x0);
		double dd = dep / 65536.0;
		for (int x = a0; x < a1; ++x, u += du, v += dv) {
			if (!dtest(x, y, dep, fl))
				continue;
			unsigned c = texel(&t, (int)(u >> 16), (int)(v >> 16));
			if ((fl & 4) && (c & 0x8000))
				continue;
			put(x, y, shade(c, lev, dd, fl), fl);
			dwrite(x, y, dep, fl);
		}
	}
	return 1;
}

// PARTICLES (13): squares in the world, the command's draw flags
static int c_particles(int fl, uint32_t a, int len)
{
	if (!tgt_resolve() || !cam_resolve())
		return 0;
	int n = r16(a + 4);
	if (6 + n * 16 > len)
		return 0;
	double l_near = (C.nearp > 1.0 / 65536) ? C.nearp : 1.0 / 65536;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 6 + i * 16;
		unsigned col = r16(e + 12);
		double size = r16(e + 14) / 256.0;
		double lat, up, d;
		to_view(fx16(e), fx16(e + 4), fx16(e + 8), &lat, &up, &d);
		if (d < l_near)
			continue;
		double k = C.f / d;
		double px = C.sx + lat * k, py = vH - up * k;
		double s = size * k;
		if (s < 1)
			s = 1;
		int x0 = rowof(px - s / 2), x1 = rowof(px + s / 2), y0 = rowof(py - s / 2), y1 = rowof(py + s / 2);
		if (x1 <= x0) x1 = x0 + 1;
		if (y1 <= y0) y1 = y0 + 1;
		if (x0 < vl) x0 = vl;
		if (x1 > vr) x1 = vr;
		if (y0 < vt) y0 = vt;
		if (y1 > vb) y1 = vb;
		int32_t dep = to16(d);
		unsigned c = shade(col, 255, d, fl);
		for (int y = y0; y < y1; ++y)
			for (int x = x0; x < x1; ++x) {
				if (!dtest(x, y, dep, fl))
					continue;
				put(x, y, c, fl);
				if (dpp)
					dwrite(x, y, dep, fl);
			}
		if (!dpp)
			for (int x = x0; x < x1; ++x)
				if ((y0 < y1) && dtest(x, 0, dep, fl))
					dwrite(x, 0, dep, fl);
	}
	return 1;
}

// ---- SECTORMOVE (34) ----

// the point of the segment A - B nearest P
static void seg_near(double px, double py, double ax, double ay, double bx, double by, double *qx, double *qy)
{
	double vx = bx - ax, vy = by - ay, l2 = vx * vx + vy * vy;
	double t = (l2 > 0) ? ((px - ax) * vx + (py - ay) * vy) / l2 : 0;
	t = (t < 0) ? 0 : (t > 1) ? 1 : t;
	*qx = ax + t * vx;
	*qy = ay + t * vy;
}

static double seg_dist(double px, double py, uint32_t e)
{
	double qx, qy;
	seg_near(px, py, fx16(e), fx16(e + 4), fx16(e + 8), fx16(e + 12), &qx, &qy);
	return hypot(px - qx, py - qy);
}

// which side of seg E the point is on: > 0 the front (the right going from end 1 to 2)
static double seg_side(double px, double py, uint32_t e)
{
	double x1 = fx16(e), y1 = fx16(e + 4);
	return (px - x1) * (fx16(e + 12) - y1) - (py - y1) * (fx16(e + 8) - x1);
}

// does seg E stop a cylinder at PX, PY (feet Z, height H, climbing STEP)?
static int sm_blocks(uint32_t e, double px, double py, double z, double h, double step)
{
	int bs = r16(e + 18);
	if ((bs == NOTEX) || (r8(e + 36) & 8))
		return 1;
	sec_t o;
	if (!sec_get((seg_side(px, py, e) > 0) ? bs : r16(e + 16), &o))
		return 1;
	if (o.fz > z + step)
		return 1;
	return o.cz - ((o.fz > z) ? o.fz : z) < h;
}

// the first seg (of N at SEGS) that stops a move from X, Y to NX, NY: -1 if none. A wall
// only stops a cylinder that comes nearer to it, so one that starts touching can leave
static int sm_hit(uint32_t segs, int n, double x, double y, double nx, double ny, double r, double z, double h, double step)
{
	for (int i = 0; i < n; ++i) {
		uint32_t e = segs + (uint32_t)i * 40;
		double dn = seg_dist(nx, ny, e);
		if ((dn < r) && (dn < seg_dist(x, y, e) - 1e-9) && sm_blocks(e, x, y, z, h, step))
			return i;
	}
	return -1;
}

// the sector after a move from X, Y to NX, NY: the joined walls it crossed
static int sm_cross(uint32_t segs, int n, double x, double y, double nx, double ny, int sect)
{
	double sx = nx - x, sy = ny - y;
	for (int i = 0; i < n; ++i) {
		uint32_t e = segs + (uint32_t)i * 40;
		if (r16(e + 18) == NOTEX)
			continue;
		double o1 = seg_side(x, y, e), o2 = seg_side(nx, ny, e);
		if ((o1 > 0) == (o2 > 0))
			continue;
		double ax = fx16(e), ay = fx16(e + 4), bx = fx16(e + 8), by = fx16(e + 12);
		double p1 = (ax - x) * sy - (ay - y) * sx, p2 = (bx - x) * sy - (by - y) * sx;
		if (((p1 > 0) == (p2 > 0)) && (p1 != 0) && (p2 != 0))
			continue;		// (the wall's line, but beyond its ends)
		sect = (o2 > 0) ? r16(e + 16) : r16(e + 18);
	}
	return sect;
}

static int c_sectormove(uint32_t a)
{
	double x = fx16(a + 4), y = fx16(a + 8), z = fx16(a + 12);
	double mx = fx16(a + 16), my = fx16(a + 20), r = fx16(a + 24), h = fx16(a + 28), step = fx16(a + 32);
	int sect = r16(a + 36), n = r16(a + 38);
	uint32_t segs = r32(a + 40) & MEMTOP, res = r32(a + 44) & MEMTOP;
	if (!mem_driver_writable(res, 18) || (r <= 0))
		return 0;
	sec_t s;
	if (!sec_get(sect, &s))
		return 0;
	int l_stop = 0, l_hit = NOTEX;
	for (int l_slides = 0;; ) {
		double l_len = hypot(mx, my);
		if (l_len < 1e-9)
			break;
		int steps = (int)ceil(l_len / (r * 0.5));
		steps = (steps < 1) ? 1 : (steps > 4096) ? 4096 : steps;
		double sx = mx / steps, sy = my / steps;
		int l_coll = -1, st;
		for (st = 0; st < steps; ++st) {
			double nx = x + sx, ny = y + sy;
			l_coll = sm_hit(segs, n, x, y, nx, ny, r, z, h, step);
			if (l_coll >= 0) {
				// as far as it goes into this step before it touches
				double lo = 0, hi = 1;
				for (int k = 0; k < 12; ++k) {
					double mid = (lo + hi) / 2;
					if (sm_hit(segs, n, x, y, x + sx * mid, y + sy * mid, r, z, h, step) >= 0)
						hi = mid;
					else
						lo = mid;
				}
				nx = x + sx * lo;
				ny = y + sy * lo;
				sect = sm_cross(segs, n, x, y, nx, ny, sect);
				x = nx;
				y = ny;
				sx *= 1 - lo;	// (what's left of this step)
				sy *= 1 - lo;
				break;
			}
			sect = sm_cross(segs, n, x, y, nx, ny, sect);
			x = nx;
			y = ny;
		}
		if (l_coll < 0)
			break;
		l_stop = 1;
		l_hit = l_coll;
		if (++l_slides > 3)
			break;
		// slide: what's left of the motion, without its part into the wall
		double rx = sx + (mx / steps) * (steps - st - 1), ry = sy + (my / steps) * (steps - st - 1);
		uint32_t e = segs + (uint32_t)l_coll * 40;
		double qx, qy;
		seg_near(x, y, fx16(e), fx16(e + 4), fx16(e + 8), fx16(e + 12), &qx, &qy);
		double nxv = x - qx, nyv = y - qy, nl = hypot(nxv, nyv);
		if (nl < 1e-12)
			break;
		nxv /= nl;
		nyv /= nl;
		double p = rx * nxv + ry * nyv;
		if (p < 0) {
			rx -= nxv * p;
			ry -= nyv * p;
		}
		mx = rx;
		my = ry;
	}
	if (!sec_get(sect, &s))
		s.fz = z;
	w32(res, to16(x));
	w32(res + 4, to16(y));
	w32(res + 8, to16(s.fz));
	w16(res + 12, sect);
	w16(res + 14, l_hit);
	w8(res + 16, l_stop);
	w8(res + 17, 0);
	return 1;
}

// ---- stage 3: the triangle renderer (MATRIX, VERTICES, TRIANGLES, SCREENTRIS) ----

static double MX[12] = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0 };	// MATRIX: rows of 4
static struct {				// VERTICES
	uint32_t addr;
	int n, stride, light;
} VX;

// a corner on the screen: x, y, 1 / depth, and u, v, the light and the light map's u, v,
// each times 1 / depth (so they go straight across the screen)
typedef struct {
	double x, y, w, u, v, l, mu, mv;
} sv_t;

// a corner in view space, before it is projected
typedef struct {
	double x, y, z, u, v, l, mu, mv;
} vv_t;

typedef struct {
	tex_t t;			// the texture
	int lm;				// a light map
	tex_t m;			// (its texture, format 2)
	int gouraud;			// light from the corners, else FLAT
	int flat;
	int fl;				// draw flags
} tdraw_t;

// the light map's level at U, V (texels), filtered between its four nearest texels
static int lm_sample(const tex_t *m, double u, double v)
{
	u -= 0.5;
	v -= 0.5;
	int u0 = (int)floor(u), v0 = (int)floor(v);
	double fu = u - u0, fv = v - v0;
	int l[4];
	for (int k = 0; k < 4; ++k) {
		int x = u0 + (k & 1), y = v0 + (k >> 1);
		if (m->rep) {
			x &= m->w - 1;
			y &= m->h - 1;
		} else {
			x = (x < 0) ? 0 : (x >= m->w) ? m->w - 1 : x;
			y = (y < 0) ? 0 : (y >= m->h) ? m->h - 1 : y;
		}
		l[k] = r8(m->pix + (uint32_t)y * m->w + x);
	}
	double a = l[0] + (l[1] - l[0]) * fu, b = l[2] + (l[3] - l[2]) * fu;
	return (int)(a + (b - a) * fv + 0.5);
}

// one triangle already on the screen, clipped to the view
static void raster(const sv_t *p0, const sv_t *p1, const sv_t *p2, const tdraw_t *d)
{
	double area = (p1->x - p0->x) * (p2->y - p0->y) - (p2->x - p0->x) * (p1->y - p0->y);
	if (fabs(area) < 1e-9)
		return;
	if (area > 0) {			// (the other way round: swap two corners)
		const sv_t *t = p1;
		p1 = p2;
		p2 = t;
		area = -area;
	}
	double minx = fmin(p0->x, fmin(p1->x, p2->x)), maxx = fmax(p0->x, fmax(p1->x, p2->x));
	double miny = fmin(p0->y, fmin(p1->y, p2->y)), maxy = fmax(p0->y, fmax(p1->y, p2->y));
	int x0 = (int)ceil(minx - 0.5), x1 = (int)ceil(maxx - 0.5), y0 = (int)ceil(miny - 0.5), y1 = (int)ceil(maxy - 0.5);
	if (x0 < vl) x0 = vl;
	if (x1 > vr) x1 = vr;
	if (y0 < vt) y0 = vt;
	if (y1 > vb) y1 = vb;
	if ((x0 >= x1) || (y0 >= y1))
		return;
	const sv_t *P[3] = { p0, p1, p2 };
	// the edge functions (negative inside, area < 0), each with a tie rule: a pixel center
	// exactly on an edge is drawn by one triangle of two
	double A[3], B[3], Cc[3];
	for (int i = 0; i < 3; ++i) {
		const sv_t *a = P[(i + 1) % 3], *b = P[(i + 2) % 3];
		A[i] = a->y - b->y;
		B[i] = b->x - a->x;
		Cc[i] = a->x * b->y - a->y * b->x;
		int l_tl = (A[i] > 0) || ((A[i] == 0) && (B[i] < 0));
		if (!l_tl)
			Cc[i] += 1e-9;
	}
	double inv = 1.0 / area;
	for (int y = y0; y < y1; ++y) {
		double py = y + 0.5;
		for (int x = x0; x < x1; ++x) {
			double px = x + 0.5;
			double e0 = A[0] * px + B[0] * py + Cc[0];
			double e1 = A[1] * px + B[1] * py + Cc[1];
			double e2 = A[2] * px + B[2] * py + Cc[2];
			if ((e0 > 0) || (e1 > 0) || (e2 > 0))
				continue;
			double b0 = e0 * inv, b1 = e1 * inv, b2 = e2 * inv;	// (barycentric: they add up to 1)
			double w = b0 * p0->w + b1 * p1->w + b2 * p2->w;
			if (w <= 0)
				continue;
			double z = 1.0 / w;
			int32_t dep = to16(z);
			if (!dtest(x, y, dep, d->fl))
				continue;
			double u = (b0 * p0->u + b1 * p1->u + b2 * p2->u) * z;
			double v = (b0 * p0->v + b1 * p1->v + b2 * p2->v) * z;
			unsigned c = texel(&d->t, (int)floor(u), (int)floor(v));
			if ((d->fl & 4) && (c & 0x8000))
				continue;
			int lev = d->flat;
			if (d->lm)
				lev = lm_sample(&d->m, (b0 * p0->mu + b1 * p1->mu + b2 * p2->mu) * z,
						(b0 * p0->mv + b1 * p1->mv + b2 * p2->mv) * z);
			else if (d->gouraud)
				lev = (int)((b0 * p0->l + b1 * p1->l + b2 * p2->l) * z + 0.5);
			lev = lim255(lev);
			put(x, y, shade(c, lev, z, d->fl), d->fl);
			dwrite(x, y, dep, d->fl);
		}
	}
}

static inline vv_t vlerp(const vv_t *a, const vv_t *b, double t)
{
	vv_t r;
	r.x = a->x + (b->x - a->x) * t;
	r.y = a->y + (b->y - a->y) * t;
	r.z = a->z + (b->z - a->z) * t;
	r.u = a->u + (b->u - a->u) * t;
	r.v = a->v + (b->v - a->v) * t;
	r.l = a->l + (b->l - a->l) * t;
	r.mu = a->mu + (b->mu - a->mu) * t;
	r.mv = a->mv + (b->mv - a->mv) * t;
	return r;
}

// a triangle in view space: clipped at the near distance, culled if it faces away (unless
// A_TWO), projected and drawn
static void tri_view(const vv_t *in, int a_two, const tdraw_t *d)
{
	double l_near = (C.nearp > 1.0 / 256) ? C.nearp : 1.0 / 256;
	vv_t p[4];
	int n = 0;
	for (int i = 0; i < 3; ++i) {
		const vv_t *a = &in[i], *b = &in[(i + 1) % 3];
		int ain = a->z >= l_near, bin = b->z >= l_near;
		if (ain)
			p[n++] = *a;
		if (ain != bin)
			p[n++] = vlerp(a, b, (l_near - a->z) / (b->z - a->z));
	}
	if (n < 3)
		return;
	sv_t s[4];
	for (int i = 0; i < n; ++i) {
		double w = 1.0 / p[i].z;
		s[i].x = C.sx + C.f * p[i].x * w;
		s[i].y = vH - C.f * p[i].y * w;
		s[i].w = w;
		s[i].u = p[i].u * w;
		s[i].v = p[i].v * w;
		s[i].l = p[i].l * w;
		s[i].mu = p[i].mu * w;
		s[i].mv = p[i].mv * w;
	}
	// facing: counterclockwise on the screen (whose y goes down) is a negative area
	double area = 0;
	for (int i = 0; i < n; ++i) {
		const sv_t *a = &s[i], *b = &s[(i + 1) % n];
		area += a->x * b->y - b->x * a->y;
	}
	if ((area >= 0) && !a_two)
		return;
	for (int i = 1; i + 1 < n; ++i)
		raster(&s[0], &s[i], &s[i + 1], d);
}

// TRIANGLES (42)
static int c_triangles(uint32_t a, int len)
{
	if (!tgt_resolve() || !cam_resolve())
		return 0;
	int n = r16(a + 4);
	uint32_t e = a + 6, l_end = a + len;
	for (int i = 0; i < n; ++i) {
		if (e + 36 > l_end)
			return 0;
		int tf = r8(e + 33), l_size = (tf & 4) ? 64 : 36;
		if (e + l_size > l_end)
			return 0;
		tdraw_t d;
		if (!tex_get(r16(e + 6), &d.t))
			return 0;
		d.fl = r8(e + 32);
		d.flat = r8(e + 34);
		d.lm = (tf & 4) != 0;
		d.gouraud = (tf & 2) && VX.light;
		if (d.lm && (!tex_get(r16(e + 36), &d.m) || (d.m.fmt != 2)))
			return 0;
		vv_t v[3];
		for (int k = 0; k < 3; ++k) {
			int vi = r16(e + k * 2);
			if (vi >= VX.n)
				return 0;
			uint32_t va = VX.addr + (uint32_t)vi * VX.stride;
			double mx = fx16(va), my = fx16(va + 4), mz = fx16(va + 8);
			double wx = MX[0] * mx + MX[1] * my + MX[2] * mz + MX[3];
			double wy = MX[4] * mx + MX[5] * my + MX[6] * mz + MX[7];
			double wz = MX[8] * mx + MX[9] * my + MX[10] * mz + MX[11];
			to_view(wx, wy, wz, &v[k].x, &v[k].y, &v[k].z);
			v[k].u = fx16(e + 8 + k * 8);
			v[k].v = fx16(e + 12 + k * 8);
			v[k].l = VX.light ? r8(va + 12) : d.flat;
			v[k].mu = d.lm ? fx16(e + 40 + k * 8) : 0;
			v[k].mv = d.lm ? fx16(e + 44 + k * 8) : 0;
		}
		tri_view(v, tf & 1, &d);
		e += l_size;
	}
	return 1;
}

// SCREENTRIS (43): triangles already on the screen, 56 bytes each
static int c_screentris(uint32_t a, int len)
{
	if (!tgt_resolve())
		return 0;
	int n = r16(a + 4);
	if (6 + n * 56 > len)
		return 0;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 6 + i * 56;
		tdraw_t d;
		if (!tex_get(r16(e + 51), &d.t))
			return 0;
		d.fl = r8(e + 53);
		d.lm = 0;
		d.gouraud = 1;
		d.flat = 255;
		sv_t s[3];
		int ok = 1;
		for (int k = 0; k < 3; ++k) {
			uint32_t c = e + k * 17;
			double dep = fx16(c + 4);
			if (dep <= 0) {
				ok = 0;
				break;
			}
			double w = 1.0 / dep;
			s[k].x = s16(c);
			s[k].y = s16(c + 2);
			s[k].w = w;
			s[k].u = fx16(c + 8) * w;
			s[k].v = fx16(c + 12) * w;
			s[k].l = r8(c + 16) * w;
			s[k].mu = s[k].mv = 0;
		}
		if (ok)
			raster(&s[0], &s[1], &s[2], &d);
	}
	return 1;
}

// ---- stage 3: collision against triangles (COLLIDEMESH, MOVERS, TRACE) ----

static struct {				// COLLIDEMESH: the hardware's own copy, and its index
	double *v;			// x, y, z per vertex
	int nv;
	int *t;				// three vertex numbers per triangle
	uint8_t *surf;
	uint8_t *owner;			// 1 + the mover a triangle belongs to (MOVERS), else 0
	int nt;
	int pass;			// flag bit 0: surface bit 7 doesn't block
	double o[3], cs;		// the grid: its corner and its cells' size
	int g[3];
	int *cstart, *clist;		// each cell's triangles: clist[cstart[c] .. cstart[c + 1]]
	uint32_t *stamp;		// (a triangle already tested in this TRACE)
	uint32_t stampn;
} CM;

#define NMOVERS 64
static struct {				// MOVERS
	int n;
	uint32_t first[NMOVERS], count[NMOVERS];
	double m[NMOVERS][12];
} MV;

static void cm_free(void)
{
	free(CM.v);
	free(CM.t);
	free(CM.surf);
	free(CM.owner);
	free(CM.cstart);
	free(CM.clist);
	free(CM.stamp);
	memset(&CM, 0, sizeof(CM));
}

static void movers_own(void)
{
	if (!CM.owner)
		return;
	memset(CM.owner, 0, CM.nt);
	for (int i = 0; i < MV.n; ++i)
		for (uint32_t k = 0; k < MV.count[i]; ++k)
			if (MV.first[i] + k < (uint32_t)CM.nt)
				CM.owner[MV.first[i] + k] = i + 1;
}

static inline int cell_of(double v, int ax)
{
	int c = (int)floor((v - CM.o[ax]) / CM.cs);
	return (c < 0) ? 0 : (c >= CM.g[ax]) ? CM.g[ax] - 1 : c;
}

// COLLIDEMESH (44)
static int c_collidemesh(int fl, uint32_t a)
{
	uint32_t va = r32(a + 4) & MEMTOP, ta = r32(a + 12) & MEMTOP, sa = r32(a + 20) & MEMTOP;
	int nv = r16(a + 8), stride = r16(a + 10);
	uint32_t nt = r32(a + 16);
	if ((stride < 12) || (nt > 1000000))
		return 0;
	cm_free();
	CM.v = malloc(sizeof(double) * 3 * (nv ? nv : 1));
	CM.t = malloc(sizeof(int) * 3 * (nt ? nt : 1));
	CM.surf = calloc(nt ? nt : 1, 1);
	CM.owner = calloc(nt ? nt : 1, 1);
	CM.stamp = calloc(nt ? nt : 1, sizeof(uint32_t));
	if (!CM.v || !CM.t || !CM.surf || !CM.owner || !CM.stamp) {
		cm_free();
		return 0;
	}
	CM.nv = nv;
	CM.nt = nt;
	CM.pass = fl & 1;
	for (int i = 0; i < nv; ++i)
		for (int k = 0; k < 3; ++k)
			CM.v[i * 3 + k] = fx16(va + (uint32_t)i * stride + k * 4);
	double lo[3] = { 1e30, 1e30, 1e30 }, hi[3] = { -1e30, -1e30, -1e30 };
	for (uint32_t i = 0; i < nt; ++i) {
		for (int k = 0; k < 3; ++k) {
			int vi = r16(ta + i * 6 + k * 2);
			if (vi >= nv) {
				cm_free();
				return 0;
			}
			CM.t[i * 3 + k] = vi;
			for (int x = 0; x < 3; ++x) {
				lo[x] = fmin(lo[x], CM.v[vi * 3 + x]);
				hi[x] = fmax(hi[x], CM.v[vi * 3 + x]);
			}
		}
		CM.surf[i] = sa ? r8(sa + i) : 0;
	}
	if (!nt) {
		lo[0] = lo[1] = lo[2] = 0;
		hi[0] = hi[1] = hi[2] = 1;
	}
	// the grid: cells about the size that holds a few triangles each, at most 64 a side
	double ext = fmax(hi[0] - lo[0], fmax(hi[1] - lo[1], hi[2] - lo[2]));
	double vol = fmax(hi[0] - lo[0], 1e-3) * fmax(hi[1] - lo[1], 1e-3) * fmax(hi[2] - lo[2], 1e-3);
	CM.cs = cbrt(vol / (nt ? nt : 1)) * 1.5;
	if (CM.cs < ext / 64)
		CM.cs = ext / 64;
	if (CM.cs <= 0)
		CM.cs = 1;
	for (int x = 0; x < 3; ++x) {
		CM.o[x] = lo[x];
		CM.g[x] = (int)floor((hi[x] - lo[x]) / CM.cs) + 1;
		if (CM.g[x] > 64)
			CM.g[x] = 64;
	}
	int ncell = CM.g[0] * CM.g[1] * CM.g[2];
	CM.cstart = calloc(ncell + 1, sizeof(int));
	if (!CM.cstart) {
		cm_free();
		return 0;
	}
	// two passes: count each cell's triangles, then list them
	int *l_fill = NULL;
	for (int pass = 0; pass < 2; ++pass) {
		for (uint32_t i = 0; i < nt; ++i) {
			int c0[3], c1[3];
			for (int x = 0; x < 3; ++x) {
				double a0 = 1e30, a1 = -1e30;
				for (int k = 0; k < 3; ++k) {
					double v = CM.v[CM.t[i * 3 + k] * 3 + x];
					a0 = fmin(a0, v);
					a1 = fmax(a1, v);
				}
				c0[x] = cell_of(a0, x);
				c1[x] = cell_of(a1, x);
			}
			for (int z = c0[2]; z <= c1[2]; ++z)
				for (int y = c0[1]; y <= c1[1]; ++y)
					for (int x = c0[0]; x <= c1[0]; ++x) {
						int c = (z * CM.g[1] + y) * CM.g[0] + x;
						if (pass == 0)
							++CM.cstart[c + 1];
						else
							CM.clist[l_fill[c]++] = i;
					}
		}
		if (pass == 0) {
			for (int c = 0; c < ncell; ++c)
				CM.cstart[c + 1] += CM.cstart[c];
			CM.clist = malloc(sizeof(int) * (CM.cstart[ncell] ? CM.cstart[ncell] : 1));
			l_fill = malloc(sizeof(int) * ncell);
			if (!CM.clist || !l_fill) {
				free(l_fill);
				cm_free();
				return 0;
			}
			memcpy(l_fill, CM.cstart, sizeof(int) * ncell);
		}
	}
	free(l_fill);
	movers_own();
	return 1;
}

// MOVERS (46)
static int c_movers(uint32_t a, int len)
{
	int n = r16(a + 4);
	if ((n > NMOVERS) || (8 + n * 64 > len))
		return 0;
	MV.n = n;
	for (int i = 0; i < n; ++i) {
		uint32_t e = a + 8 + i * 64;
		MV.first[i] = r32(e);
		MV.count[i] = r32(e + 4);
		for (int k = 0; k < 12; ++k)
			MV.m[i][k] = fx16(e + 8 + k * 4);
	}
	movers_own();
	return 1;
}

static inline double dot3(const double *a, const double *b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
static inline void cross3(const double *a, const double *b, double *r)
{
	r[0] = a[1] * b[2] - a[2] * b[1];
	r[1] = a[2] * b[0] - a[0] * b[2];
	r[2] = a[0] * b[1] - a[1] * b[0];
}

// a box (half sizes H) moving from C0 by D against the triangle T: by separating axes,
// the times (0 the start, 1 the end) between which they overlap. 1 if they do, with
// *A_T the first and A_N the face it meets (against the motion)
static int sweep_tri(const double *c0, const double *d, const double *h, const double t[3][3], double *a_t,
	double *a_exit, double *a_n)
{
	double e[3][3], ax[13][3];
	int na = 0;
	for (int k = 0; k < 3; ++k)
		for (int x = 0; x < 3; ++x)
			e[k][x] = t[(k + 1) % 3][x] - t[k][x];
	for (int x = 0; x < 3; ++x) {		// the box's axes
		ax[na][0] = ax[na][1] = ax[na][2] = 0;
		ax[na++][x] = 1;
	}
	cross3(e[0], e[1], ax[na++]);		// the triangle's normal
	for (int x = 0; x < 3; ++x) {		// the box's axes across the edges
		double b[3] = { 0, 0, 0 };
		b[x] = 1;
		for (int k = 0; k < 3; ++k)
			cross3(b, e[k], ax[na++]);
	}
	double tin = -1e30, tout = 1e30;
	double nbest[3] = { 0, 0, 1 };
	// a ray (no box) along an edge or through a corner just touches both triangles
	// there: with no size, touching counts, or it would slip between them
	double tol = ((h[0] == 0) && (h[1] == 0) && (h[2] == 0)) ? 1e-9 : 0;
	for (int i = 0; i < na; ++i) {
		double *a = ax[i];
		double l = sqrt(dot3(a, a));
		if (l < 1e-9)
			continue;
		double u[3] = { a[0] / l, a[1] / l, a[2] / l };
		double p0 = dot3(u, t[0]), p1 = dot3(u, t[1]), p2 = dot3(u, t[2]);
		double lo = fmin(p0, fmin(p1, p2)), hi = fmax(p0, fmax(p1, p2));
		double r = h[0] * fabs(u[0]) + h[1] * fabs(u[1]) + h[2] * fabs(u[2]);
		lo -= r;
		hi += r;
		double c = dot3(u, c0), v = dot3(u, d);
		if (fabs(v) < 1e-12) {
			if ((c <= lo - tol) || (c >= hi + tol))
				return 0;	// (apart all the way)
			continue;
		}
		double t0 = (lo - c) / v, t1 = (hi - c) / v;
		if (t0 > t1) {
			double s = t0;
			t0 = t1;
			t1 = s;
		}
		if (t0 > tin) {
			tin = t0;
			double sg = (v > 0) ? -1 : 1;
			nbest[0] = u[0] * sg;
			nbest[1] = u[1] * sg;
			nbest[2] = u[2] * sg;
		}
		if (t1 < tout)
			tout = t1;
		if (tin >= tout + tol)
			return 0;
	}
	if ((tout <= 0) || (tin > 1))
		return 0;
	*a_t = tin;
	*a_exit = tout;
	a_n[0] = nbest[0];
	a_n[1] = nbest[1];
	a_n[2] = nbest[2];
	return 1;
}

#define TR_EPS (1.0 / 256)		// how far a TRACE stops short of what it meets

typedef struct {
	double frac;			// how far (0-1)
	double n[3];			// the face met
	int tri, mover, surf;		// -1, -1 if none
	int hit, stuck;
	int passed, psurf;		// a surface that doesn't block, gone through
	double pt;
} trres_t;

// the corners of triangle I where it is now (a mover's moved by its matrix)
static void tri_corners(int i, double t[3][3])
{
	int m = CM.owner[i];
	for (int k = 0; k < 3; ++k) {
		const double *p = &CM.v[CM.t[i * 3 + k] * 3];
		if (!m) {
			t[k][0] = p[0];
			t[k][1] = p[1];
			t[k][2] = p[2];
		} else {
			const double *M = MV.m[m - 1];
			for (int x = 0; x < 3; ++x)
				t[k][x] = M[x * 4] * p[0] + M[x * 4 + 1] * p[1] + M[x * 4 + 2] * p[2] + M[x * 4 + 3];
		}
	}
}

static void tr_test(int i, const double *c0, const double *d, const double *h, trres_t *r)
{
	double t[3][3], tin, tout, n[3];
	tri_corners(i, t);
	if (!sweep_tri(c0, d, h, t, &tin, &tout, n))
		return;
	int nonblock = CM.pass && (CM.surf[i] & 0x80);
	if (nonblock) {
		if ((tin >= 0) && (tin <= 1) && (!r->passed || (tin > r->pt))) {
			r->passed = 1;
			r->psurf = CM.surf[i];
			r->pt = tin;
		}
		return;
	}
	if (tin < 0) {				// (overlapping at the start)
		// moving out of it (or along it) is allowed; only moving deeper is stuck
		if (dot3(n, d) < 0) {
			r->stuck = 1;
			r->hit = 1;
			r->frac = 0;
			r->tri = i;
			r->mover = CM.owner[i] - 1;
			r->surf = CM.surf[i];
			memcpy(r->n, n, sizeof(r->n));
		}
		return;
	}
	if (tin < r->frac) {
		r->frac = tin;
		r->hit = 1;
		r->tri = i;
		r->mover = CM.owner[i] - 1;
		r->surf = CM.surf[i];
		memcpy(r->n, n, sizeof(r->n));
	}
}

// one straight sweep of a box from C0 by D through the mesh and the movers
static void trace1(const double *c0, const double *d, const double *h, trres_t *r)
{
	memset(r, 0, sizeof(*r));
	r->frac = 1;
	r->tri = r->mover = -1;
	if (!CM.nt)
		return;
	if (++CM.stampn == 0) {
		memset(CM.stamp, 0, sizeof(uint32_t) * CM.nt);
		CM.stampn = 1;
	}
	// the cells the swept box touches
	int c0i[3], c1i[3];
	for (int x = 0; x < 3; ++x) {
		double a0 = fmin(c0[x], c0[x] + d[x]) - h[x] - TR_EPS, a1 = fmax(c0[x], c0[x] + d[x]) + h[x] + TR_EPS;
		if ((a1 < CM.o[x]) || (a0 > CM.o[x] + CM.g[x] * CM.cs)) {
			c0i[x] = 1;
			c1i[x] = 0;		// (outside the grid along this axis)
		} else {
			c0i[x] = cell_of(a0, x);
			c1i[x] = cell_of(a1, x);
		}
	}
	for (int z = c0i[2]; z <= c1i[2]; ++z)
		for (int y = c0i[1]; y <= c1i[1]; ++y)
			for (int x = c0i[0]; x <= c1i[0]; ++x) {
				int c = (z * CM.g[1] + y) * CM.g[0] + x;
				for (int k = CM.cstart[c]; k < CM.cstart[c + 1]; ++k) {
					int i = CM.clist[k];
					if (CM.stamp[i] == CM.stampn || CM.owner[i])
						continue;
					CM.stamp[i] = CM.stampn;
					tr_test(i, c0, d, h, r);
				}
			}
	for (int m = 0; m < MV.n; ++m)
		for (uint32_t k = 0; k < MV.count[m]; ++k) {
			uint32_t i = MV.first[m] + k;
			if (i < (uint32_t)CM.nt && CM.owner[i] == m + 1)
				tr_test(i, c0, d, h, r);
		}
	if (r->passed && r->pt > r->frac)
		r->passed = 0;
	// stop short of what it met, so the box never touches it
	if (r->hit && !r->stuck) {
		double app = -dot3(r->n, d);
		if (app > 1e-12)
			r->frac -= TR_EPS / app;
		if (r->frac < 0)
			r->frac = 0;
	}
}

static inline void madd(double *p, const double *d, double f)
{
	p[0] += d[0] * f;
	p[1] += d[1] * f;
	p[2] += d[2] * f;
}

// a Quake style slide: up to four sweeps, each keeping the motion along what it met
static void slide_move(double *p, const double *d, const double *h, trres_t *a_first, trres_t *a_last, int *a_stuck,
	int *a_passed, int *a_psurf)
{
	double rem[3] = { d[0], d[1], d[2] };
	double planes[4][3];
	int np = 0;
	for (int bump = 0; bump < 4; ++bump) {
		if (dot3(rem, rem) < 1e-18)
			break;
		trres_t r;
		trace1(p, rem, h, &r);
		if (bump == 0 && a_first)
			*a_first = r;
		if (r.passed) {
			*a_passed = 1;
			*a_psurf = r.psurf;
		}
		if (r.stuck) {
			*a_stuck = 1;
			*a_last = r;
			return;
		}
		madd(p, rem, r.frac);
		if (!r.hit)
			break;
		*a_last = r;
		double left = 1 - r.frac;
		rem[0] *= left;
		rem[1] *= left;
		rem[2] *= left;
		if (np < 4)
			memcpy(planes[np++], r.n, sizeof(r.n));
		// keep the motion along every face met so far: along one, or the crease of two
		int ok = 0;
		for (int i = 0; i < np && !ok; ++i) {
			double c[3] = { rem[0], rem[1], rem[2] };
			double b = dot3(c, planes[i]);
			if (b < 0)
				madd(c, planes[i], -b);
			int j;
			for (j = 0; j < np; ++j)
				if ((j != i) && (dot3(c, planes[j]) < -1e-12))
					break;
			if (j == np) {
				memcpy(rem, c, sizeof(c));
				ok = 1;
			}
		}
		if (!ok) {
			if (np == 2) {
				double cr[3];
				cross3(planes[0], planes[1], cr);
				double l2 = dot3(cr, cr);
				if (l2 < 1e-18)
					break;
				double k = dot3(cr, rem) / l2;
				rem[0] = cr[0] * k;
				rem[1] = cr[1] * k;
				rem[2] = cr[2] * k;
			} else
				break;
		}
	}
}

// TRACE (45)
static int c_trace(int fl, uint32_t a)
{
	double s[3], e[3], h[3];
	for (int k = 0; k < 3; ++k) {
		s[k] = fx16(a + 4 + k * 4);
		e[k] = fx16(a + 16 + k * 4);
		h[k] = fabs(fx16(a + 28 + k * 4));
	}
	double step = fx16(a + 40), minn = fx16(a + 44);
	uint32_t res = r32(a + 48) & MEMTOP;
	if (!mem_driver_writable(res, 40))
		return 0;
	double d[3] = { e[0] - s[0], e[1] - s[1], e[2] - s[2] };
	double p[3] = { s[0], s[1], s[2] };
	trres_t first, last;
	memset(&first, 0, sizeof(first));
	first.frac = 1;
	first.tri = first.mover = -1;
	last = first;
	int stuck = 0, passed = 0, psurf = 0, ground = 0;
	double gz = 0;
	trres_t gr;			// (the ground's, in a move)
	if (!(fl & 1)) {
		trace1(p, d, h, &first);
		last = first;
		stuck = first.stuck;
		passed = first.passed;
		psurf = first.psurf;
		madd(p, d, first.frac);
	} else {
		// the plain slide
		double p1[3] = { s[0], s[1], s[2] };
		trres_t f1, l1 = first;
		int st1 = 0, pa1 = 0, ps1 = 0;
		slide_move(p1, d, h, &f1, &l1, &st1, &pa1, &ps1);
		// and if something cut it short across (a riser: the last thing touched may be
		// the floor it slid down onto), the same climbing a step first
		int used_step = 0;
		double want = hypot(d[0], d[1]), got = hypot(p1[0] - s[0], p1[1] - s[1]);
		if (!st1 && (step > 0) && l1.hit && (want > 0) && (got < want - 1e-6)) {
			double p2[3] = { s[0], s[1], s[2] };
			double up[3] = { 0, 0, step }, flat[3] = { d[0], d[1], 0 };
			trres_t r, f2, l2 = first;
			int st2 = 0, pa2 = 0, ps2 = 0;
			trace1(p2, up, h, &r);
			madd(p2, up, r.frac);
			double climbed = step * r.frac;
			slide_move(p2, flat, h, &f2, &l2, &st2, &pa2, &ps2);
			double down[3] = { 0, 0, -climbed + ((d[2] < 0) ? d[2] : 0) };
			trace1(p2, down, h, &r);
			madd(p2, down, r.frac);
			double h1 = hypot(p1[0] - s[0], p1[1] - s[1]), h2 = hypot(p2[0] - s[0], p2[1] - s[1]);
			if (!st2 && r.hit && (r.n[2] >= minn) && (h2 > h1 + 1e-6)) {
				memcpy(p1, p2, sizeof(p1));
				l1 = r;
				pa1 |= pa2;
				if (pa2)
					ps1 = ps2;
				used_step = 1;
			}
		}
		first = f1;
		last = l1;
		stuck = st1;
		passed = pa1;
		psurf = ps1;
		(void)used_step;
		memcpy(p, p1, sizeof(p));
		// the ground under it
		double down[3] = { 0, 0, -2 * TR_EPS - 1.0 / 64 };
		trres_t g;
		trace1(p, down, h, &g);
		if (g.hit && !g.stuck && (g.n[2] >= minn)) {
			ground = 1;
			gz = g.n[2];
			gr = g;
		}
	}
	w32(res, to16(first.frac));
	for (int k = 0; k < 3; ++k) {
		w32(res + 4 + k * 4, to16(p[k]));
		w32(res + 16 + k * 4, to16(last.hit ? last.n[k] : 0));
	}
	// the triangle, its mover and its surface: in a move standing on the ground, the
	// ground's (a lift carries what stands on it); else the last one hit
	const trres_t *l_t = ground ? &gr : &last;
	int l_any = ground || last.hit;
	w32(res + 28, l_any ? (uint32_t)l_t->tri : 0xffffffff);
	w8(res + 32, (l_any && l_t->mover >= 0) ? l_t->mover : 0xff);
	w8(res + 33, l_any ? l_t->surf : 0);
	w8(res + 34, (last.hit || first.hit ? 1 : 0) | (stuck ? 2 : 0) | (ground ? 4 : 0) | (passed ? 8 : 0));
	w8(res + 35, passed ? psurf : 0);
	w32(res + 36, to16(gz));
	return 1;
}

// ---- the command processor ----

// one command at A (its flags FL, its length LEN): 0 if it stops the list
static int command(int a_cmd, int fl, uint32_t a, int len)
{
	static const int l_min[47] = {
		[1] = 22, [2] = 10, [3] = 34, [4] = 10, [5] = 16, [6] = 6,
		[10] = 6, [11] = 6, [12] = 6, [13] = 6, [14] = 22, [15] = 40,
		[19] = 20, [20] = 30, [21] = 24, [22] = 28,
		[30] = 4, [31] = 10, [32] = 12, [33] = 8, [34] = 48,
		[40] = 52, [41] = 12, [42] = 6, [43] = 6, [44] = 24, [45] = 52, [46] = 8,
	};
	if ((a_cmd > 46) || !l_min[a_cmd] || (len < l_min[a_cmd]))
		return 0;		// (unknown, not in this stage, or too short)
	switch (a_cmd) {
	case 1:			// TARGET
		T.buf = r32(a + 4) & MEMTOP;
		T.w = s16(a + 8);
		T.h = s16(a + 10);
		T.stride = r16(a + 12);
		T.l = s16(a + 14);
		T.t = s16(a + 16);
		T.r = s16(a + 18);
		T.b = s16(a + 20);
		T.set = 1;
		return 1;
	case 2:			// DEPTH
		D.buf = r32(a + 4) & MEMTOP;
		D.perpixel = r8(a + 8) & 1;
		return 1;
	case 3:			// CAMERA
		C.x = fx16(a + 4);
		C.y = fx16(a + 8);
		C.z = fx16(a + 12);
		C.yaw = r16(a + 16);
		C.pitch = s16(a + 18);
		C.roll = s16(a + 20);
		C.f = fx16(a + 22);
		C.sx = s16(a + 26);
		C.sy = s16(a + 28);
		C.nearp = fx16(a + 30);
		C.full = fl & 1;
		C.set = 1;
		return 1;
	case 4:			// TEXTURES
		X.tab = r32(a + 4) & MEMTOP;
		X.n = r16(a + 8);
		return 1;
	case 5:			// LIGHT
		if (r8(a + 4) > 4)
			return 0;
		L.mode = r8(a + 4);
		L.lamp = r8(a + 5);
		L.fog = r16(a + 6) & 0x0fff;
		L.falloff = fx16(a + 8);
		L.tab = r32(a + 12) & MEMTOP;
		L.reach = fx16(a + 12);
		return 1;
	case 6:
		return c_clear(fl, a);
	case 10:
		return c_columns(a, len);
	case 12:
		return c_sprite(fl, a, len);
	case 14:
		return c_blitscale(fl, a);
	case 15:
		return c_overlap(fl, a, len);
	case 19:
		return grid_set(a);
	case 20:
		return c_raycast(a);
	case 21:
		return c_rayquery(fl, a);
	case 22:
		return c_gridmove(a);
	case 11:
		return c_spans(a, len);
	case 13:
		return c_particles(fl, a, len);
	case 30:
		return c_framebegin();
	case 31:		// SECTORS
		SC.tab = r32(a + 4) & MEMTOP;
		SC.n = r16(a + 8);
		SC.scale = ((len >= 12) && r16(a + 10)) ? r16(a + 10) : 64;
		return 1;
	case 32:
		return c_segs(a);
	case 33:		// SKY
		SK.tex = r16(a + 4);
		SK.rep = r16(a + 6);
		return 1;
	case 34:
		return c_sectormove(a);
	case 40:		// MATRIX
		for (int k = 0; k < 12; ++k)
			MX[k] = fx16(a + 4 + k * 4);
		return 1;
	case 41:		// VERTICES
		VX.addr = r32(a + 4) & MEMTOP;
		VX.n = r16(a + 8);
		VX.stride = r16(a + 10);
		VX.light = fl & 1;
		return VX.stride >= (VX.light ? 13 : 12);
	case 42:
		return c_triangles(a, len);
	case 43:
		return c_screentris(a, len);
	case 44:
		return c_collidemesh(fl, a);
	case 45:
		return c_trace(fl, a);
	case 46:
		return c_movers(a, len);
	}
	return 0;
}

static void go(void)
{
	uint32_t l_list = IO[IO_G3_LIST] | (IO[IO_G3_LIST + 1] << 8) | (IO[IO_G3_LIST + 2] << 16);
	uint8_t l_status = 0;
	uint32_t off = 0;
	g_pixels = 0;
	if (l_list + 4 > MEMTOP + 1) {
		l_status = 0x80;		// (no room for a command there)
	} else {
		for (;;) {
			uint32_t a = l_list + off;
			if (a + 4 > MEMTOP + 1) {
				l_status = 0x40;
				break;
			}
			int l_cmd = M[a], fl = M[a + 1], len = r16(a + 2);
			if (l_cmd == 0)
				break;		// END
			if ((len < 4) || (len & 1) || (a + len > MEMTOP + 1) || !command(l_cmd, fl, a, len)) {
				l_status = 0x40;
				break;
			}
			off += len;
		}
	}
	IO[IO_G3_STATUS] = l_status;
	IO[IO_G3_WHERE] = (l_status == 0x40) ? off & 0xff : 0;
	IO[IO_G3_WHERE + 1] = (l_status == 0x40) ? (off >> 8) & 0xff : 0;
	for (int i = 0; i < 4; ++i)
		IO[IO_G3_PIXELS + i] = (g_pixels >> (i * 8)) & 0xff;
}

// ---- the fixed point unit ----

static void fx_op(int a_op)
{
	int32_t A = (int32_t)(IO[IO_FX_A] | (IO[IO_FX_A + 1] << 8) | (IO[IO_FX_A + 2] << 16) | ((uint32_t)IO[IO_FX_A + 3] << 24));
	int32_t B = (int32_t)(IO[IO_FX_B] | (IO[IO_FX_B + 1] << 8) | (IO[IO_FX_B + 2] << 16) | ((uint32_t)IO[IO_FX_B + 3] << 24));
	int32_t Cv = (int32_t)(IO[IO_FX_C] | (IO[IO_FX_C + 1] << 8) | (IO[IO_FX_C + 2] << 16) | ((uint32_t)IO[IO_FX_C + 3] << 24));
	int l_over = 0;
	int64_t r = 0, r2 = 0;
	int l_two = 0;			// two 32 bit results (R and R+4), else one, sign extended to 64 bits
#define CLAMP(v) (((v) > INT32_MAX) ? (l_over = 1, (int64_t)INT32_MAX) : ((v) < INT32_MIN) ? (l_over = 1, (int64_t)INT32_MIN) : (int64_t)(v))
	switch (a_op) {
	case 1:			// A x B, all 64 bits
		r = (int64_t)A * B;
		break;
	case 2:			// A x B >> 16
		r = CLAMP(((int64_t)A * B) >> 16);
		break;
	case 3:			// (A << 16) / B
		if (B == 0) {
			IO[IO_FX_STATUS] = 0x80;
			return;
		}
		r = CLAMP((((int64_t)A) * 65536) / B);
		break;
	case 4:			// $100000000 / A
		if (A == 0) {
			IO[IO_FX_STATUS] = 0x80;
			return;
		}
		r = CLAMP(0x100000000LL / A);
		break;
	case 5:			// A x B / C
		if (Cv == 0) {
			IO[IO_FX_STATUS] = 0x80;
			return;
		}
		r = CLAMP((__int128)A * B / Cv);
		break;
	case 6:			// sin and cos of a binary angle
		r = to16(sin((A & 0xffff) * TURN));
		r2 = to16(cos((A & 0xffff) * TURN));
		l_two = 1;
		break;
	case 7:			// the angle of (A, B)
		r = ((A == 0) && (B == 0)) ? 0 : ((int64_t)floor(atan2((double)B, (double)A) / TURN + 0.5)) & 0xffff;
		break;
	case 8:			// sqrt(A)
		if (A < 0) {
			l_over = 1;
			r = 0;
		} else
			r = CLAMP((int64_t)floor(sqrt((double)A * 65536.0) + 0.5));
		break;
	case 9:			// sqrt(A x A + B x B)
		r = CLAMP((int64_t)floor(sqrt((double)A * A + (double)B * B) + 0.5));
		break;
	case 10: {		// (A, B) turned by the angle C
		double c = cos((Cv & 0xffff) * TURN), s = sin((Cv & 0xffff) * TURN);
		r = CLAMP((int64_t)floor(A * c - B * s + 0.5));
		r2 = CLAMP((int64_t)floor(A * s + B * c + 0.5));
		l_two = 1;
		break;
	}
	case 11: {		// the distance along the direction C
		double c = cos((Cv & 0xffff) * TURN), s = sin((Cv & 0xffff) * TURN);
		r = CLAMP((int64_t)floor(A * c + B * s + 0.5));
		break;
	}
	case 12: {		// positional sound: the pan and the volume
		double rel = atan2((double)B, (double)A) - (Cv & 0xffff) * TURN;
		double dist = sqrt((double)A * A + (double)B * B) / 65536.0;
		r = ((A == 0) && (B == 0)) ? 0 : (int64_t)floor(-sin(rel) * 32767 + 0.5);
		r2 = (dist <= 1) ? 65535 : (int64_t)floor(65535 / dist + 0.5);
		l_two = 1;
		break;
	}
	default:
		return;
	}
#undef CLAMP
	uint64_t l_lo = l_two ? ((uint32_t)r | ((uint64_t)(uint32_t)r2 << 32)) : (uint64_t)r;
	for (int i = 0; i < 8; ++i)
		IO[IO_FX_R + i] = (l_lo >> (i * 8)) & 0xff;
	IO[IO_FX_STATUS] = l_over ? 0x80 : 0;
}

// ---- the soft switches ----

static uint32_t tot(uint32_t a_off)
{
	return IO[a_off] | (IO[a_off + 1] << 8) | (IO[a_off + 2] << 16) | ((uint32_t)IO[a_off + 3] << 24);
}

static void mouse_take(void)
{
	uint32_t x = tot(IO_MOUSE_TOTX), y = tot(IO_MOUSE_TOTY), w = tot(IO_MOUSE_TOTW);
	int32_t dx = (int32_t)(x - g_lastx), dy = (int32_t)(y - g_lasty), dw = (int32_t)(w - g_lastw);
	g_lastx = x;
	g_lasty = y;
	g_lastw = w;
	dx = (dx > 32767) ? 32767 : (dx < -32768) ? -32768 : dx;
	dy = (dy > 32767) ? 32767 : (dy < -32768) ? -32768 : dy;
	dw = (dw > 127) ? 127 : (dw < -128) ? -128 : dw;
	IO[IO_MOUSE_DX] = dx & 0xff;
	IO[IO_MOUSE_DX + 1] = (dx >> 8) & 0xff;
	IO[IO_MOUSE_DY] = dy & 0xff;
	IO[IO_MOUSE_DY + 1] = (dy >> 8) & 0xff;
	IO[IO_MOUSE_DW] = dw & 0xff;
}

void g3d_reset(unsigned char *a_mem)
{
	M = a_mem;
	memset(&T, 0, sizeof(T));
	memset(&D, 0, sizeof(D));
	memset(&C, 0, sizeof(C));
	memset(&X, 0, sizeof(X));
	memset(&L, 0, sizeof(L));
	memset(&G, 0, sizeof(G));
	memset(&SC, 0, sizeof(SC));
	memset(&SK, 0, sizeof(SK));
	F.on = 0;
	static const double l_id[12] = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0 };
	memcpy(MX, l_id, sizeof(MX));
	memset(&VX, 0, sizeof(VX));
	cm_free();
	memset(&MV, 0, sizeof(MV));
	g_lastx = tot(IO_MOUSE_TOTX);
	g_lasty = tot(IO_MOUSE_TOTY);
	g_lastw = tot(IO_MOUSE_TOTW);
}

int g3d_write(uint32_t a_off, uint8_t a_byte)
{
	if ((a_off >= IO_G3_LIST) && (a_off < IO_G3_LIST + 3))
		return 1;
	if ((a_off >= IO_FX_A) && (a_off < IO_FX_R))
		return 1;
	if ((a_off >= IO_VID_TINT_AMT) && (a_off < IO_VID_TINT + 2))
		return 1;
	switch (a_off) {
	case IO_G3_GO:
		go();
		break;
	case IO_FX_OP:
		fx_op(a_byte);
		break;
	case IO_MOUSE_REL:
		IO[IO_MOUSE_REL] = a_byte & 0x80;
		break;
	case IO_MOUSE_TAKE:
		mouse_take();
		break;
	case IO_VID_FLIP:
		if (IO[IO_VIDCONSOLE] & 0x80) {
			IO[IO_VID_FLIP] = 0x80 | (a_byte & (VIDPAGES - 1));	// (the console flips at its next frame)
		} else {
			IO[IO_VIEWPAGE] = a_byte & (VIDPAGES - 1);	// (no console showing frames: at once)
			IO[IO_VID_FLIP] = a_byte & (VIDPAGES - 1);
		}
		break;
	default:
		break;		// (read only, or reserved)
	}
	return 0;
}
