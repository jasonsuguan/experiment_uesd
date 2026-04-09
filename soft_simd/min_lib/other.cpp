#include <other.h>
#include <stdlib.h>

extern "C" {

void __assert_func(const char *file,
                   int line,
                   const char *func,
                   const char *expr)
{
    (void)file;
    (void)line;
    (void)func;
    (void)expr;

    while (1) {
    }
}

int *__errno(void)
{
    static int errno_storage = 0;
    return &errno_storage;
}

void *_impure_ptr = nullptr;


} // extern "C"

void operator delete(void *ptr, unsigned int) noexcept
{
    free(ptr);
}
