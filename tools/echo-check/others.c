#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "speex/speex_echo.h"
#include "speex/speex_preprocess.h"

enum { BLOCK = 256, TAIL = 5120 };

static short whole(float value) { return (short)fmaxf(-32768, fminf(32767, roundf(value * 32768))); }

static void nlms(const float *me, const float *theirs, float *clean, long count) {
    float *weights = calloc(TAIL, sizeof(float));
    double power = 0;
    for (long at = 0; at < count; at++) {
        power += theirs[at] * theirs[at] - (at >= TAIL ? theirs[at - TAIL] * theirs[at - TAIL] : 0);
        long taps = at + 1 < TAIL ? at + 1 : TAIL;
        float echo = 0;
        for (long tap = 0; tap < taps; tap++) echo += weights[tap] * theirs[at - tap];
        clean[at] = me[at] - echo;
        float step = 0.1f * clean[at] / (float)(fmax(power, 0) + 0.05);
        for (long tap = 0; tap < taps; tap++) weights[tap] += step * theirs[at - tap];
    }
    free(weights);
}

static void speex(const float *me, const float *theirs, float *clean, long count, int suppresses) {
    int rate = 16000;
    SpeexEchoState *echo = speex_echo_state_init(BLOCK, TAIL);
    speex_echo_ctl(echo, SPEEX_ECHO_SET_SAMPLING_RATE, &rate);
    SpeexPreprocessState *rest = speex_preprocess_state_init(BLOCK, rate);
    speex_preprocess_ctl(rest, SPEEX_PREPROCESS_SET_ECHO_STATE, echo);
    int late = suppresses ? BLOCK : 0;
    short mine[BLOCK], played[BLOCK], out[BLOCK];
    for (long at = 0; at + BLOCK <= count; at += BLOCK) {
        for (int i = 0; i < BLOCK; i++) mine[i] = whole(me[at + i]), played[i] = whole(theirs[at + i]);
        speex_echo_cancellation(echo, mine, played, out);
        if (suppresses) speex_preprocess_run(rest, out);
        for (int i = 0; i < BLOCK; i++) if (at + i >= late) clean[at + i - late] = out[i] / 32768.0f;
    }
    speex_preprocess_state_destroy(rest);
    speex_echo_state_destroy(echo);
}

static float *load(const char *path, long *count) {
    FILE *file = fopen(path, "rb");
    fseek(file, 0, SEEK_END);
    *count = ftell(file) / 4;
    rewind(file);
    float *samples = calloc(*count, 4);
    fread(samples, 4, *count, file);
    fclose(file);
    return samples;
}

int main(int count, char **words) {
    if (count != 6) return fprintf(stderr, "nlms|speex|speex-rest me others delay out\n"), 1;
    long mine, played, delay = atol(words[4]);
    float *me = load(words[2], &mine), *others = load(words[3], &played);
    float *theirs = calloc(mine, 4), *clean = calloc(mine, 4);
    for (long at = 0; at < mine; at++) if (at - delay >= 0 && at - delay < played) theirs[at] = others[at - delay];
    if (!strcmp(words[1], "nlms")) nlms(me, theirs, clean, mine);
    else speex(me, theirs, clean, mine, !strcmp(words[1], "speex-rest"));
    FILE *file = fopen(words[5], "wb");
    fwrite(clean, 4, mine, file);
    fclose(file);
}
