#include <stdint.h>

#ifdef NEW_INST
// xld.b4  rd, 0(rs1)  : load 4 bytes contiguous
static inline __attribute__((always_inline)) uint32_t xld_b0(const void* base) {
  uint32_t packed;
  asm volatile(
      ".insn i 0x2b, 0, %0, %1, 0\n"
      : "=r"(packed)
      : "r"(base)
      : "memory");
  return packed;
}

// xld.h2  rd, 0(rs1)  : load 2 halfwords contiguous
static inline __attribute__((always_inline)) uint32_t xld_h0(const void* base) {
  uint32_t packed;
  asm volatile(
      ".insn i 0x2b, 1, %0, %1, 0\n"
      : "=r"(packed)
      : "r"(base)
      : "memory");
  return packed;
}

// xld.h2  rd, 4(rs1)  : load 2 halfwords from base+4
static inline __attribute__((always_inline)) uint32_t xld_h4(const void* base) {
  uint32_t packed;
  asm volatile(
      ".insn i 0x2b, 1, %0, %1, 4\n"
      : "=r"(packed)
      : "r"(base)
      : "memory");
  return packed;
}

// xgld.b4 rd, rs1, rs2, rs3 : gather 4 bytes using packed indices
static inline __attribute__((always_inline)) uint32_t xgld_b(const int8_t* in_base,
                                                             uint32_t idx01,
                                                             uint32_t idx23) {
  uint32_t packed;
  asm volatile(
      ".insn r4 0x2b, 0b000, 0b10, %0, %1, %2, %3\n"
      : "=r"(packed)
      : "r"(in_base), "r"(idx01), "r"(idx23)
      : "memory");
  return packed;
}

// xdotacczp.b : rd += dot4((in + input_offset), w)
static inline __attribute__((always_inline)) int32_t xdotacczp_b(int32_t acc,
                                                                 uint32_t pin,
                                                                 uint32_t pw,
                                                                 int32_t input_offset) {
  int32_t out = acc;
  asm volatile(
      ".insn r4 0x2b, 0b001, 0b10, %0, %1, %2, %3\n"
      : "+r"(out)
      : "r"(pin), "r"(pw), "r"(input_offset) : "memory");
  return out;
}

#else

static inline uint32_t pack4_u8(const uint8_t b0, const uint8_t b1,
                               const uint8_t b2, const uint8_t b3) {
  return ((uint32_t)b0) | ((uint32_t)b1 << 8) | ((uint32_t)b2 << 16) | ((uint32_t)b3 << 24);
}

static inline uint32_t xld_b0(const void* base) {
  const uint8_t* p = (const uint8_t*)base;
  return pack4_u8(p[0], p[1], p[2], p[3]);
}

static inline uint32_t xld_h0(const void* base) {
  uint16_t h0, h1;
  memcpy(&h0, (const uint8_t*)base + 0, 2);
  memcpy(&h1, (const uint8_t*)base + 2, 2);
  return ((uint32_t)h0) | ((uint32_t)h1 << 16);
}

static inline uint32_t xld_h4(const void* base) {
  uint16_t h0, h1;
  memcpy(&h0, (const uint8_t*)base + 0 + 4, 2);
  memcpy(&h1, (const uint8_t*)base + 2 + 4, 2);
  return ((uint32_t)h0) | ((uint32_t)h1 << 16);
}


static inline uint32_t xgld_b(const int8_t* base, uint32_t idx01, uint32_t idx23) {
  uint16_t idx0 = (uint16_t)(idx01 & 0xFFFFu);
  uint16_t idx1 = (uint16_t)(idx01 >> 16);
  uint16_t idx2 = (uint16_t)(idx23 & 0xFFFFu);
  uint16_t idx3 = (uint16_t)(idx23 >> 16);
  uint8_t b0 = (uint8_t)base[idx0];
  uint8_t b1 = (uint8_t)base[idx1];
  uint8_t b2 = (uint8_t)base[idx2];
  uint8_t b3 = (uint8_t)base[idx3];
  return pack4_u8(b0, b1, b2, b3);
}

static inline int32_t xdotacczp_b(int32_t acc, uint32_t pin, uint32_t pw, int32_t input_offset) {
  for (int i = 0; i < 4; i++) {
    int8_t in_i = (int8_t)(pin >> (8 * i));
    int8_t w_i  = (int8_t)(pw  >> (8 * i));
    acc += (int32_t)w_i * ((int32_t)in_i + input_offset);
  }
  return acc;
}

#endif
