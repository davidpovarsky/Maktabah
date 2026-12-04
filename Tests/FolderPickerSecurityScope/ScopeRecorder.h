#include <stdint.h>
int32_t FPInstall(const char *rootPath);
int32_t FPUninstall(void);
void FPConfigure(const char *urlString, int32_t granted);
int32_t FPCount(const char *urlString, const char *field);
void FPMark(const char *label, const char *urlString);
const char *FPSnapshotJSON(void);
