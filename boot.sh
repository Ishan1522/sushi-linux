#!/bin/sh
# sushi linux — boot splash
#
#   curl -fsSL https://raw.githubusercontent.com/<you>/sushi-linux/main/boot.sh | sh
#
# Compiles sushi.c on the fly (embedded below via heredoc) and runs it for
# ~15s. Falls back to a plain printf banner if no C compiler is found, so the
# curl-and-pipe gag never just errors out on someone's machine.
#
# GENERATED from boot.sh.in + sushi.c by `make boot.sh` — edit those, not this.

set -e

BANNER='
   _____ __  _______  ____  ____
  / ___// / / / ___/ / __ \/ __ \
  \__ \/ /_/ /\__ \ / / / / /_/ /
 ___/ / __  /___/ // /_/ / _, _/
/____/_/ /_//____(_)____/_/ |_|

      L  I  N  U  X            booting...
'

printf '%s\n' "$BANNER"
sleep 0.4

CC="$(command -v cc || command -v gcc || command -v clang || true)"

if [ -z "$CC" ]; then
  echo "no C compiler found — printing a static plate instead:"
  echo ""
  echo "        .-\"\"\"\"\"-."
  echo "      .'  o  o    '."
  echo "     :   rice bed   :        sushi linux"
  echo "      '.  ~nori~  .'         (install gcc/clang for the real boot animation)"
  echo "        '-.....-'"
  exit 0
fi

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

cat > "$WORKDIR/sushi.c" <<'SUSHI_C_EOF'
/*
 * sushi.c — a tumbling maki roll, rendered live in the terminal.
 *
 * Build:  cc -O2 -o sushi sushi.c -lm
 * Run:    ./sushi              (Ctrl-C to quit)
 *         ./sushi --frames 300 (stop by itself after 300 frames)
 *
 * How it works, in short:
 *   - The roll is a short cylinder built from three surfaces, each swept
 *     parametrically: the nori wall, and two flat end caps. The caps are
 *     coloured by radius: filling in the core, rice around it, a thin
 *     nori rim on the outside.
 *   - Every point and its surface normal are rotated in 3D (about x by A,
 *     then about z by B), pushed out to distance K2 from the viewer, and
 *     projected with a perspective divide (ooz = "one over z").
 *   - One fixed light gives each point a brightness from normal . light.
 *     Brightness picks a glyph from a ramp, the material picks the colour,
 *     and a z-buffer keeps only the nearest point per screen cell.
 *   - The terminal size is re-read every frame, so it scales and survives
 *     resizing. SIGINT/SIGTERM restore the cursor and screen on the way out.
 */

#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define PI 3.14159265358979f
#define MAX_COLS 300
#define MAX_ROWS 100

/* brightness ramp, darkest to brightest */
static const char RAMP[] = " .:-=+*#%@";
#define RAMP_LEN ((int)sizeof(RAMP) - 1)

enum { MAT_NORI, MAT_RICE, MAT_FILL, MAT_COUNT };

/* 256-colour palette per material: {shadow, lit} */
static const int PALETTE[MAT_COUNT][2] = {
    [MAT_NORI] = {22, 29},    /* deep green -> sea green  */
    [MAT_RICE] = {250, 231},  /* grey       -> white      */
    [MAT_FILL] = {131, 209},  /* brown-rose -> salmon     */
};
/* how much light each material reflects */
static const float REFLECT[MAT_COUNT] = {0.70f, 1.0f, 0.95f};

typedef struct {
    float ooz;
    char ch;
    int color;
} Cell;

static Cell cells[MAX_COLS * MAX_ROWS];
static char outbuf[MAX_COLS * MAX_ROWS * 20 + 4096];

static volatile sig_atomic_t stop_requested = 0;
static int screen_entered = 0;

static void on_signal(int sig) {
    (void)sig;
    stop_requested = 1;
}

static void leave_screen(void) {
    if (screen_entered) {
        /* reset colours, show cursor, leave the alternate screen */
        fputs("\x1b[0m\x1b[?25h\x1b[?1049l", stdout);
        fflush(stdout);
        screen_entered = 0;
    }
}

static void enter_screen(void) {
    fputs("\x1b[?1049h\x1b[2J\x1b[?25l", stdout);
    screen_entered = 1;
}

typedef struct {
    int cols, drows; /* drawable area (one row is kept for the status line) */
    float k1;        /* screen-space scale */
    float cA, sA, cB, sB;
} View;

static const float K2 = 5.0f; /* viewer -> roll distance */
/* light direction, pointing from the surface toward the light */
static const float LX = -0.30f, LY = 0.70f, LZ = -0.65f;

static void plot(const View *v, float px, float py, float pz,
                 float nx, float ny, float nz, int mat) {
    /* rotate about x by A */
    float y1 = py * v->cA - pz * v->sA;
    float z1 = py * v->sA + pz * v->cA;
    float ny1 = ny * v->cA - nz * v->sA;
    float nz1 = ny * v->sA + nz * v->cA;
    /* rotate about z by B */
    float x2 = px * v->cB - y1 * v->sB;
    float y2 = px * v->sB + y1 * v->cB;
    float nx2 = nx * v->cB - ny1 * v->sB;
    float ny2 = nx * v->sB + ny1 * v->cB;

    float z = K2 + z1;
    float ooz = 1.0f / z;
    int xp = (int)(v->cols / 2 + v->k1 * ooz * x2);
    int yp = (int)(v->drows / 2 - v->k1 * ooz * y2 * 0.5f); /* chars ~2x tall */
    if (xp < 0 || xp >= v->cols || yp < 0 || yp >= v->drows) return;

    Cell *c = &cells[yp * v->cols + xp];
    if (ooz <= c->ooz) return;

    float light = nx2 * LX + ny2 * LY + nz1 * LZ;
    if (light < 0) light = 0;
    float lum = (0.12f + 0.88f * light) * REFLECT[mat];
    if (lum > 1) lum = 1;

    int idx = (int)(lum * (RAMP_LEN - 1) + 0.5f);
    c->ooz = ooz;
    c->ch = RAMP[idx];
    c->color = PALETTE[mat][lum > 0.45f];
}

static void render_roll(const View *v) {
    const float R = 1.0f; /* roll radius      */
    const float H = 0.85f; /* half the length  */
    float step = 0.4f * K2 / v->k1;
    if (step > 0.05f) step = 0.05f;
    if (step < 0.004f) step = 0.004f;
    float astep = step / R;

    /* nori wall: axis along x */
    for (float a = 0; a < 2 * PI; a += astep) {
        float ca = cosf(a), sa = sinf(a);
        for (float t = -H; t <= H; t += step)
            plot(v, t, R * ca, R * sa, 0, ca, sa, MAT_NORI);
    }

    /* end caps: filling core, rice, thin nori rim */
    for (int side = -1; side <= 1; side += 2) {
        for (float r = 0; r <= R; r += step) {
            float rho = r / R;
            int mat = rho < 0.22f ? MAT_FILL : rho < 0.90f ? MAT_RICE : MAT_NORI;
            float da = r > step ? step / r : PI;
            for (float a = 0; a < 2 * PI; a += da) {
                plot(v, side * H, r * cosf(a), r * sinf(a), (float)side, 0, 0, mat);
            }
        }
    }
}

static void term_size(int *cols, int *rows) {
    struct winsize ws;
    *cols = 80;
    *rows = 24;
    if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0 && ws.ws_col > 0 && ws.ws_row > 0) {
        *cols = ws.ws_col;
        *rows = ws.ws_row;
    }
    if (*cols > MAX_COLS) *cols = MAX_COLS;
    if (*rows > MAX_ROWS) *rows = MAX_ROWS;
    if (*cols < 20) *cols = 20;
    if (*rows < 6) *rows = 6;
}

static int emit_frame(const View *v) {
    char *p = outbuf;
    int last_color = -1;
    p += sprintf(p, "\x1b[H");
    for (int y = 0; y < v->drows; y++) {
        for (int x = 0; x < v->cols; x++) {
            const Cell *c = &cells[y * v->cols + x];
            if (c->ch == 0 || c->ch == ' ') {
                *p++ = ' ';
                continue;
            }
            if (c->color != last_color) {
                p += sprintf(p, "\x1b[38;5;%dm", c->color);
                last_color = c->color;
            }
            *p++ = c->ch;
        }
        p += sprintf(p, "\x1b[0m\x1b[K\r\n");
        last_color = -1;
    }
    p += sprintf(p, "\x1b[0m\x1b[Ksushi linux  //  maki  //  ^C to exit");
    fwrite(outbuf, 1, (size_t)(p - outbuf), stdout);
    fflush(stdout);
    return 0;
}

int main(int argc, char **argv) {
    long max_frames = 0; /* 0 = run until interrupted */

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--frames") && i + 1 < argc) {
            max_frames = atol(argv[++i]);
        } else {
            fprintf(stderr, "usage: %s [--frames N]\n", argv[0]);
            return strcmp(argv[i], "--help") ? 2 : 0;
        }
    }

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = on_signal;
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);
    atexit(leave_screen);

    enter_screen();

    float A = 0.4f, B = 0;
    int last_cols = 0, last_rows = 0;

    for (long frame = 0; !stop_requested && (max_frames == 0 || frame < max_frames); frame++) {
        View v;
        int cols, rows;
        term_size(&cols, &rows);
        if (cols != last_cols || rows != last_rows) {
            fputs("\x1b[2J", stdout);
            last_cols = cols;
            last_rows = rows;
        }
        v.cols = cols;
        v.drows = rows - 1;
        float fit_w = cols * 1.5f, fit_h = v.drows * 3.0f;
        v.k1 = 0.8f * (fit_w < fit_h ? fit_w : fit_h);
        v.cA = cosf(A); v.sA = sinf(A);
        v.cB = cosf(B); v.sB = sinf(B);

        for (int i = 0; i < v.cols * v.drows; i++) {
            cells[i].ooz = 0;
            cells[i].ch = ' ';
            cells[i].color = 0;
        }

        render_roll(&v);
        emit_frame(&v);

        A += 0.045f;
        B += 0.020f;

        struct timespec ts = {0, 33 * 1000 * 1000}; /* ~30fps */
        nanosleep(&ts, NULL);
    }

    return 0;
}
SUSHI_C_EOF

if ! "$CC" -O2 -o "$WORKDIR/sushi" "$WORKDIR/sushi.c" -lm 2>"$WORKDIR/cc.log"; then
  echo "compile failed:" >&2
  cat "$WORKDIR/cc.log" >&2
  exit 1
fi
"$WORKDIR/sushi" --frames ${SUSHI_FRAMES:-450}  # not exec: keeps the cleanup trap alive
