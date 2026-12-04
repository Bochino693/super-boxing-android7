#pragma once
#include <stdint.h>
extern uint8_t g_ee[1024];
inline uint8_t eeprom_read_byte(const uint8_t *a) { return g_ee[(uintptr_t)a & 1023]; }
inline uint16_t eeprom_read_word(const uint16_t *a) { uintptr_t i = (uintptr_t)a & 1023; return g_ee[i] | (g_ee[i + 1] << 8); }
inline void eeprom_update_byte(uint8_t *a, uint8_t v) { g_ee[(uintptr_t)a & 1023] = v; }
inline void eeprom_update_word(uint16_t *a, uint16_t v) { uintptr_t i = (uintptr_t)a & 1023; g_ee[i] = v & 255; g_ee[i + 1] = v >> 8; }
