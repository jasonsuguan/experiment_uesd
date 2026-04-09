#ifndef __OTHER__H__
#define __OTHER__H__

#ifdef __cplusplus
void operator delete(void *ptr, unsigned int) noexcept;

extern "C" {
#endif
void __assert_func(const char *file, int line, const char *func, const char *failedexpr);
int *__errno(void);

#ifdef __cplusplus
}
#endif

#endif