/* Diagnostic instrumentation only; never part of the original app/test target. */
#include <os/log.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc != 2) return 64;
    const char *message = argv[1];
    const size_t size = strlen(message);
    if (size < 32 || size > 96 || strncmp(message, "OTZARIA_SPEECH_", 15) != 0) return 64;
    for (size_t index = 0; index < size; ++index) {
        const char value = message[index];
        if (!((value >= 'A' && value <= 'Z') || (value >= 'a' && value <= 'f') ||
              (value >= '0' && value <= '9') || value == '_')) return 64;
    }
    const char *device = getenv("SIMULATOR_UDID");
    if (!device || strlen(device) != 36) return 71;
    for (size_t index = 0; index < 36; ++index) {
        const char value = device[index];
        if (!((value >= 'A' && value <= 'F') || (value >= 'a' && value <= 'f') ||
              (value >= '0' && value <= '9') || value == '-')) return 71;
    }
    os_log_t log = os_log_create("org.otzaria.diagnostics.voiceover-stream", "marker");
    if (!log) return 70;
    os_log_with_type(log, OS_LOG_TYPE_DEFAULT, "%{public}s", message);
    printf("{\"pid\":%ld,\"simulator_udid\":\"%s\",\"marker\":\"%s\"}\n",
           (long)getpid(), device, message);
    fflush(stdout);
    usleep(100000);
    return 0;
}
