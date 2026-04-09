#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stddef.h>

extern uint8_t __heap_start;
extern uint8_t __heap_end;

#define ALIGNMENT       16u
#define ALLOC_FLAG      1u
#define SIZE_MASK       (~(uint32_t)ALLOC_FLAG)

static inline uintptr_t align_up(uintptr_t x, uintptr_t a) {
    return (x + (a - 1u)) & ~(a - 1u);
}
static inline uintptr_t align_dn(uintptr_t x, uintptr_t a) {
    return x & ~(a - 1u);
}

// Header is exactly 16 bytes on RV32
typedef struct Block Block;
struct Block {
    uint32_t size_flags;   // total block size incl header, LSB=allocated
    uint32_t prev_size;    // previous block total size (0 for first)
    Block*   next_free;
    Block*   prev_free;
};

_Static_assert(sizeof(Block) == 16, "Block header must be 16 bytes");

static uint8_t* g_heap_lo = NULL;
static uint8_t* g_heap_hi = NULL;
static Block*   g_free_head = NULL;
static int      g_inited = 0;

static inline uint32_t blk_size(const Block* b) { return b->size_flags & SIZE_MASK; }
static inline int      blk_used(const Block* b) { return (b->size_flags & ALLOC_FLAG) != 0; }

static inline Block* blk_next(Block* b) {
    uint8_t* p = (uint8_t*)b + blk_size(b);
    if (p >= g_heap_hi) return NULL;
    return (Block*)p;
}
static inline Block* blk_prev(Block* b) {
    if (b->prev_size == 0) return NULL;
    uint8_t* p = (uint8_t*)b - b->prev_size;
    if (p < g_heap_lo) return NULL;
    return (Block*)p;
}

static void free_list_remove(Block* b) {
    if (!b) return;
    if (b->prev_free) b->prev_free->next_free = b->next_free;
    else              g_free_head = b->next_free;
    if (b->next_free) b->next_free->prev_free = b->prev_free;
    b->next_free = b->prev_free = NULL;
}

static void free_list_insert_front(Block* b) {
    b->prev_free = NULL;
    b->next_free = g_free_head;
    if (g_free_head) g_free_head->prev_free = b;
    g_free_head = b;
}

static void heap_init_once(void) {
    if (g_inited) return;

    uintptr_t lo = align_up((uintptr_t)&__heap_start, ALIGNMENT);
    uintptr_t hi = align_dn((uintptr_t)&__heap_end,   ALIGNMENT);

    g_heap_lo = (uint8_t*)lo;
    g_heap_hi = (uint8_t*)hi;

    g_free_head = NULL;

    if (g_heap_hi <= g_heap_lo + sizeof(Block) + ALIGNMENT) {
        g_inited = 1;
        return;
    }

    Block* b = (Block*)g_heap_lo;
    uint32_t total = (uint32_t)(g_heap_hi - g_heap_lo);
    total = (uint32_t)align_dn(total, ALIGNMENT);

    b->size_flags = total;
    b->prev_size  = 0;
    b->next_free  = NULL;
    b->prev_free  = NULL;

    g_free_head = b;
    g_inited = 1;
}

static inline uint32_t min_split_size(void) {
    return (uint32_t)align_up(sizeof(Block) + ALIGNMENT, ALIGNMENT);
}

static void* alloc_from_block(Block* b, uint32_t need_total) {
    uint32_t bsz = blk_size(b);

    free_list_remove(b);

    uint32_t rem = bsz - need_total;
    if (rem >= min_split_size()) {
        Block* nb = (Block*)((uint8_t*)b + need_total);
        nb->size_flags = rem;
        nb->prev_size  = need_total;
        nb->next_free  = NULL;
        nb->prev_free  = NULL;

        Block* after = blk_next(nb);
        if (after) after->prev_size = rem;

        b->size_flags = need_total | ALLOC_FLAG;

        free_list_insert_front(nb);
    } 
    else {
        b->size_flags = bsz | ALLOC_FLAG;

        Block* after = blk_next(b);
        if (after) after->prev_size = bsz;
    }

    return (void*)((uint8_t*)b + sizeof(Block));
}

void* malloc(size_t n) {
    heap_init_once();
    if (!g_free_head) return NULL;

    if (n == 0) n = 1;

    uintptr_t payload = align_up((uintptr_t)n, ALIGNMENT);
    uintptr_t total   = align_up(sizeof(Block) + payload, ALIGNMENT);

    if (total > 0xFFFFFFFFu) return NULL;

    Block* cur = g_free_head;
    while (cur) {
        if (!blk_used(cur) && blk_size(cur) >= (uint32_t)total) {
            return alloc_from_block(cur, (uint32_t)total);
        }
        cur = cur->next_free;
    }
    return NULL;
}

static Block* ptr_to_block(void* p) {
    if (!p) return NULL;
    uint8_t* u = (uint8_t*)p;
    if (u < g_heap_lo + sizeof(Block) || u >= g_heap_hi) return NULL;
    Block* b = (Block*)(u - sizeof(Block));
    if (((uintptr_t)b & (ALIGNMENT - 1u)) != 0) return NULL;
    uint32_t sz = blk_size(b);
    if (sz < sizeof(Block) || ((sz & (ALIGNMENT - 1u)) != 0)) return NULL;
    if ((uint8_t*)b < g_heap_lo || (uint8_t*)b + sz > g_heap_hi) return NULL;
    return b;
}

static Block* coalesce(Block* b) {
    Block* n = blk_next(b);
    if (n && !blk_used(n)) {
        free_list_remove(n);
        uint32_t new_sz = blk_size(b) + blk_size(n);
        b->size_flags = new_sz;
        Block* after = blk_next(b);
        if (after) after->prev_size = new_sz;
    }

    Block* p = blk_prev(b);
    if (p && !blk_used(p)) {
        free_list_remove(p);
        uint32_t new_sz = blk_size(p) + blk_size(b);
        p->size_flags = new_sz;
        Block* after = blk_next(p);
        if (after) after->prev_size = new_sz;
        b = p;

        n = blk_next(b);
        if (n && !blk_used(n)) {
            free_list_remove(n);
            uint32_t ns = blk_size(b) + blk_size(n);
            b->size_flags = ns;
            Block* after2 = blk_next(b);
            if (after2) after2->prev_size = ns;
        }
    }

    return b;
}

void free(void* mptr) {
    heap_init_once();
    if (!mptr) return;

    Block* b = ptr_to_block(mptr);
    if (!b) return;
    if (!blk_used(b)) return;

    b->size_flags = blk_size(b);
    b->next_free = b->prev_free = NULL;

    b = coalesce(b);
    free_list_insert_front(b);
}

void* calloc(size_t n, size_t size) {
    if (n == 0 || size == 0) {
        return malloc(1);
    }
    if (n > (SIZE_MAX / size)) return NULL;

    size_t bytes = n * size;
    void* p = malloc(bytes);
    if (!p) return NULL;
    memset(p, 0, bytes);
    return p;
}

void* realloc(void* ptr, size_t new_size) {
    heap_init_once();

    if (!ptr) return malloc(new_size);
    if (new_size == 0) { free(ptr); return NULL; }

    Block* b = ptr_to_block(ptr);
    if (!b || !blk_used(b)) return NULL;

    uint32_t bsz = blk_size(b);
    uint32_t old_payload = bsz - (uint32_t)sizeof(Block);

    uintptr_t want_payload = align_up((uintptr_t)new_size, ALIGNMENT);
    uintptr_t want_total   = align_up(sizeof(Block) + want_payload, ALIGNMENT);
    if (want_total > 0xFFFFFFFFu) return NULL;

    if ((uint32_t)want_total <= bsz) {
        uint32_t rem = bsz - (uint32_t)want_total;
        if (rem >= min_split_size()) {
            b->size_flags = (uint32_t)want_total | ALLOC_FLAG;

            Block* nb = (Block*)((uint8_t*)b + (uint32_t)want_total);
            nb->size_flags = rem;
            nb->prev_size  = (uint32_t)want_total;
            nb->next_free = nb->prev_free = NULL;

            Block* after = blk_next(nb);
            if (after) after->prev_size = rem;

            nb = coalesce(nb);
            free_list_insert_front(nb);
        }
        return ptr;
    }

    Block* n = blk_next(b);
    if (n && !blk_used(n)) {
        uint32_t combined = bsz + blk_size(n);
        if (combined >= (uint32_t)want_total) {
            free_list_remove(n);
            b->size_flags = combined | ALLOC_FLAG;

            uint32_t rem = combined - (uint32_t)want_total;
            if (rem >= min_split_size()) {
                b->size_flags = (uint32_t)want_total | ALLOC_FLAG;

                Block* nb = (Block*)((uint8_t*)b + (uint32_t)want_total);
                nb->size_flags = rem;
                nb->prev_size  = (uint32_t)want_total;
                nb->next_free = nb->prev_free = NULL;

                Block* after = blk_next(nb);
                if (after) after->prev_size = rem;

                nb = coalesce(nb);
                free_list_insert_front(nb);
            } else {
                Block* after = blk_next(b);
                if (after) after->prev_size = blk_size(b);
            }
            return ptr;
        }
    }

    void* np = malloc(new_size);
    if (!np) return NULL;
    size_t to_copy = (new_size < old_payload) ? new_size : old_payload;
    memcpy(np, ptr, to_copy);
    free(ptr);
    return np;
}

int atoi(char *s) {
    int value, sign;
    while (*s == ' ' || *s == '\t') s++;
    if (*s == '-') sign = -1, s++;
    else sign = 1;
    if (*s >= '0' && *s <= '9') value = (*s - '0');
    else return 0;
    s++;
    while (*s != 0)
    {
       if (*s >= '0' && *s <= '9')
       {
           value = value * 10 + (*s - '0');
           s++;
       }
       else return 0;
    }
    return value * sign;
}

int abs(int n)
{
    int j;
    if (n >= 0) j = n; else j = -n;
    return j;
}

#pragma GCC push_options
#pragma GCC optimize ("O0")
void exit(int status) {
    printf("PROGRAM EXITED WITH CODE %d.\n", status);
    while (1) __asm__ volatile ("NOP");
}

void abort(void) {
    while (1) __asm__ volatile ("NOP");
}
#pragma GCC pop_options

static int rand_seed = 27182;

void srand(unsigned int seed)
{
    rand_seed = (long) seed;
}

int rand(void)
{
    return(((rand_seed = rand_seed * 214013L + 2531011L) >> 16) & 0x7fff);
}
