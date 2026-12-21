#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void *mq_tokenizer_open(const char *path);
size_t mq_encode(const void *handle, const uint8_t *input, size_t length, int64_t *ids, size_t capacity);
void mq_tokenizer_close(void *handle);
void *mq_model_open(const char *path, char *error, size_t capacity);
int mq_model_query(void *handle, const int64_t *ids, size_t n, float *embedding, char *error, size_t capacity);
void mq_model_close(void *handle);
#ifdef __cplusplus
}
#endif
