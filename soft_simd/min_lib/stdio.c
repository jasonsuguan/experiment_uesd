#include <stdarg.h>
#include <stdio.h>
#include <stddef.h>
#include <stdint.h>

static FILE _stdin  = {0, 0};
static FILE _stdout = {1, 0};
static FILE _stderr = {2, 0};
FILE *stdin = &_stdin;
FILE *stdout = &_stdout;
FILE *stderr = &_stderr;

volatile unsigned int * const uart_tx       = (volatile unsigned int *)0xA0000000;
volatile unsigned int * const uart_rx_data  = (volatile unsigned int *)0xA0000001;
volatile unsigned int * const uart_rx_stat  = (volatile unsigned int *)0xA0000002;
volatile unsigned int * const uart_rx_ack   = (volatile unsigned int *)0xA0000003;


typedef void (*putc_t)(int c, void *ctx);


typedef struct {
    char *buf;
    size_t size;
    size_t count;
} buf_ctx_t;

int putchar(int c) {
    if (c == '\n') {
        while (*uart_tx == 0);
        *uart_tx = (unsigned char) '\r';
    }
    while (*uart_tx == 0);
    *uart_tx = (unsigned char) c;
    return 0;
}


static void _out_uart(int c, void *ctx) {
    (void)ctx;
    putchar(c);
}

static void _out_buf(int c, void *ctx) {
    buf_ctx_t *b = (buf_ctx_t *)ctx;
    if (b->buf && b->count < b->size - 1) {
        b->buf[b->count] = (char)c;
    }
    b->count++;
}


int getchar(void) {
    while (*uart_rx_stat == 0);
    int uart_rx_data_r = *uart_rx_data;
    *uart_rx_ack = 1;
    return uart_rx_data_r;
}

char *fgets(char *s, int n, FILE *stream)
{
    char *rtn = s;
    if (stream != stdin)
    {
        fputs("\nfgets() only supports input from stdin.\n\n", stdout);
        rtn = NULL;
    }
    else
    {
        while (n--)
        {
            *s = (char) getchar();
            if (*s == '\n' || *s == '\r' ) break;
            putchar((int) *s);
            s++;
        }
        putchar((int) '\n');
        *s = 0;
    }
    return rtn;
}


int fputs(const char *str, FILE *stream)
{
    if (stream != stdout)
    {
        fputs("\nfputs() only supports output to stdout.\n", stdout);
    }
    else
    {
        while (*str) putchar(*str++);
    }
    return putchar('\n');
}

void putd(unsigned int num, int width, int prefix_zeros, int negative, putc_t out, void* ctx)
{
    unsigned int divisor = 1000000000; /* only for 32-bit integer */
    unsigned int digit, leading_zero = 1;
    int idx;
    char stemp[16];

    if (negative) width--; // save one charcter for the "-" symbol.
    idx = 0;
    do
    {
         digit = num / divisor;
         if (digit)
         {
             leading_zero = 0;
             num = num - digit * divisor;
         }
         divisor /= 10;
         if (!leading_zero) stemp[idx++] = digit + '0';
    } while (divisor);
    if (leading_zero) idx = 1, stemp[0] = '0';
    stemp[idx] = '\0';

    if (prefix_zeros)
    {
        if (negative) out('-', ctx);
        while (--width >= idx) out('0', ctx);
    }
    else
    {
        while (--width >= idx) out(' ', ctx);
        if (negative) out('-', ctx);
    }
    for (num = 0; num < idx; num++) out(stemp[num], ctx);
}

void putx(unsigned int num, int width, int prefix_zeros, int upper_case, putc_t out, void* ctx)
{
    char *HEX[2] = { "0123456789abcdef", "0123456789ABCDEF" };
    int digit, leading_zero = 1, idx, n;
    char stemp[12];

    idx = 0;
    upper_case = upper_case % 2;
    for (n = 8; n > 0; n--) /* only for 32-bit integer */
    {
        digit = num >> ((n-1)*4);
        if (digit)
        {
            leading_zero = 0;
            num = (num << ((9 - n)*4)) >> ((9 - n)*4);
        }
        if ((!leading_zero) || prefix_zeros) stemp[idx++] = HEX[upper_case][digit];
    }
    stemp[idx] = '\0';

    while (--width >= idx) (prefix_zeros)? out('0', ctx) : out(' ', ctx);
    for (n = 0; n < idx; n++) out(stemp[n], ctx);
}

void putld(int64_t num, int width, int prefix_zeros, int is_unsigned, putc_t out, void* ctx)
{
    uint64_t n, divisor = 100000000000000000LL;
    unsigned int digit, leading_zero = 1;
    int idx, negative = 0;
    char stemp[24];

    if (!is_unsigned && num < 0) num = -num, negative = 1, width--;
    n = (uint64_t) num;
    idx = 0;
    do
    {
         digit = n / divisor;
         if (digit)
         {
             leading_zero = 0;
             n = n - digit * divisor;
         }
         divisor /= 10;
         if (!leading_zero) stemp[idx++] = digit + '0';
    } while (divisor);
    if (leading_zero) idx = 1, stemp[0] = '0';
    stemp[idx] = '\0';

    if (prefix_zeros)
    {
        if (negative) out('-', ctx);
        while (--width >= idx) out('0', ctx);
    }
    else
    {
        while (--width >= idx) out(' ', ctx);
        if (negative) out('-', ctx);
    }
    for (n = 0; n < idx; n++) out(stemp[n], ctx);
}


void putf(double f, int width, int prefix_zeros, int ndecimal, putc_t out, void* ctx)
{
    double num, rounding = 0.5, power = 1.0;
    unsigned int integer;
    uint64_t fractions;
    int idx, itemp, negative = 0;

    for (idx = 0; idx < ndecimal; idx++)
    {
        rounding /= 10.0;
        power *= 10.0;
    }

    if (f < 0.0) f = -f, negative = 1;
    num = f + rounding;
    integer = (unsigned int) num; 
    fractions = (uint64_t) ((num - (double) integer)*power);

    for (idx = ndecimal; idx > 0; idx--)
    {
        if (fractions / power != 0) break;
        power = power / 10;
    }
    itemp = width-ndecimal-1;
    width = (itemp > 0)? itemp : 0;
    putd(integer, width, prefix_zeros, negative, out, ctx);
    out('.', ctx);
    putld(fractions, ndecimal, 1, 1, out, ctx);
}

int _vcbprintf(putc_t out, void *ctx, const char *fmt, va_list ap)
{
    char *str;
    int nd = 6, nd_tmp, prefix_zeros, width, value, negative;
    unsigned int uvalue;

    for (; *fmt; fmt++)
    {
        if (*fmt == '%')
        {
            fmt++, prefix_zeros = width = 0;

            if (*fmt == '0') prefix_zeros = 1;
            while (*fmt >= '0' && *fmt <= '9')
            {
                width = width * 10 + (*fmt - '0');
                fmt++;
            }
            if (*fmt == 'l') fmt++; 
            if (*fmt == '.')
            {
                fmt++, nd_tmp = 0;
                while (*fmt >= '0' && *fmt <= '9')
                {
                    nd_tmp = nd_tmp * 10 + (*fmt - '0');
                    fmt++;
                }
                nd = nd_tmp;
            }

            switch(*fmt)
            {
            case 'x':
                putx(va_arg(ap, unsigned), width, prefix_zeros, 0, out, ctx);
                break;

            case 'X':
                putx(va_arg(ap, unsigned), width, prefix_zeros, 1, out, ctx);
                break;

            case 'd':
                value = va_arg(ap, int);
                negative = (value < 0);
                uvalue = (negative)? -value : value;
                putd(uvalue, width, prefix_zeros, negative, out, ctx);
                break;

            case 'u':
                putd(va_arg(ap, unsigned), width, prefix_zeros, 0, out, ctx);
                break;

            case 'f':
                putf(va_arg(ap, double), width, prefix_zeros, nd, out, ctx);
                break;

            case 's':
                str = va_arg(ap, char *);
                while (*str) out(*str++, ctx);
                break;

            default:
                out(*fmt, ctx);
            }
        }
        else
            out(*fmt, ctx);
    }
    return 0;
}


int vfprintf(FILE *stream, const char *format, va_list ap)
{

    return _vcbprintf(_out_uart, stream, format, ap);
}

int vsnprintf(char *str, size_t size, const char *format, va_list ap)
{
    buf_ctx_t bc;
    bc.buf = str;
    bc.size = size;
    bc.count = 0;

    _vcbprintf(_out_buf, &bc, format, ap);

    if (str && size > 0) {
        size_t idx = (bc.count < size) ? bc.count : size - 1;
        str[idx] = '\0';
    }

    return bc.count;
}

int printf(char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);
    int ret = vfprintf(stdout, fmt, ap);
    va_end(ap);
    return ret;
}