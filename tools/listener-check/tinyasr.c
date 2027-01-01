#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "tinyasr.h"
#include "tinylid.h"

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static uint8_t *slurp(const char *path, size_t *length) {
    FILE *file = fopen(path, "rb");
    if (!file) return NULL;
    fseek(file, 0, SEEK_END);
    *length = ftell(file);
    rewind(file);
    uint8_t *data = malloc(*length);
    *length = fread(data, 1, *length, file);
    fclose(file);
    return data;
}

static tinyasr_models *load(const char *folder, const char *name, const char *vad) {
    char path[1024], para[1024], error[1024] = "";
    snprintf(path, sizeof path, "%s/%s", folder, name);
    snprintf(para, sizeof para, "%s/tinypar.tpar", folder);
    tinyasr_models *model = tinyasr_load_file(path, vad, error, sizeof error);
    if (!model || tinyasr_set_para_file(model, para, error, sizeof error) != 1) {
        fprintf(stderr, "%s: %s\n", name, error);
        exit(1);
    }
    tinyasr_set_threads(model, 4);
    return model;
}

int main(int count, char **arguments) {
    if (count < 3) {
        fprintf(stderr, "usage: tinyasr <models folder> <ar|en|auto> < list of 16 kHz mono 16-bit WAV files\n");
        return 2;
    }
    char vad[1024], identifier[1024], path[4096];
    snprintf(vad, sizeof vad, "%s/silero_vad.onnx", arguments[1]);
    snprintf(identifier, sizeof identifier, "%s/tinylid.bin", arguments[1]);
    tinyasr_models *arabic = load(arguments[1], "ar.tzf", vad), *english = load(arguments[1], "en-ru-uk.tzf", vad);
    size_t length;
    uint8_t *data = slurp(identifier, &length);
    TinylidModel *detector = tinylid_load(data, length);
    free(data);
    data = slurp(vad, &length);
    if (!detector || tinylid_set_vad(detector, data, length) != 0) return 1;
    free(data);
    while (fgets(path, sizeof path, stdin)) {
        path[strcspn(path, "\n")] = 0;
        data = slurp(path, &length);
        size_t body = 12;
        while (data && body + 8 <= length && memcmp(data + body, "data", 4)) body += 8 + *(uint32_t *)(data + body + 4);
        if (!data || body + 8 > length) return 1;
        body += 8;
        size_t samples = (length - body) / 2;
        float *audio = malloc((samples + 1) * sizeof(float));
        for (size_t i = 0; i < samples; i++) audio[i] = ((int16_t *)(data + body))[i] / 32768.0f;
        free(data);
        double start = now();
        char language[32] = "";
        int found = 1;
        if (strcmp(arguments[2], "auto")) strcpy(language, arguments[2]);
        else found = tinylid_detect(detector, audio, samples < 960000 ? samples : 960000, "ar,en", language, sizeof language, NULL);
        printf("{\"file\":\"%s\",\"language\":\"%s\",\"pieces\":[", path, language);
        if (found == 1) {
            char error[1024];
            tinyasr_file *file = tinyasr_file_new(strcmp(language, "ar") ? english : arabic, language, 4, error, sizeof error);
            const char *json;
            int first = 1;
            for (size_t at = 0; at <= samples; at += 16000) {
                size_t size = samples - at < 16000 ? samples - at : 16000;
                tinyasr_file_push(file, audio + at, size);
                if (samples - at <= 16000) tinyasr_file_finish(file);
                while ((json = tinyasr_file_next(file))) {
                    printf("%s%s", first ? "" : ",", json);
                    first = 0;
                }
            }
            tinyasr_file_free(file);
        }
        printf("],\"seconds\":%.3f,\"audio\":%.3f}\n", now() - start, samples / 16000.0);
        fflush(stdout);
        free(audio);
    }
    tinyasr_free(arabic);
    tinyasr_free(english);
    tinylid_free(detector);
}
