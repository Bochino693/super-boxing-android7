// Arduino falso para rodar a logica do firmware no PC (teste).
#pragma once
#include <stdint.h>
#include <string.h>
#include <strings.h>
#include <stdio.h>
#include <math.h>
#include <string>
#include <deque>
#include <vector>
typedef uint8_t byte;
typedef bool boolean;
extern unsigned long g_us;
inline unsigned long millis() { return g_us / 1000UL; }
inline unsigned long micros() { return g_us; }
void delay(unsigned long ms);
#define HIGH 1
#define LOW 0
#define INPUT 0
#define OUTPUT 1
#define INPUT_PULLUP 2
#define A0 14
extern int g_pin[32];
inline int digitalRead(int p) { return g_pin[p & 31]; }
void digitalWrite(int p, int v);
inline void pinMode(int, int) {}
inline int analogRead(int) { return 512; }
inline void noInterrupts() {}
inline void interrupts() {}
#define _BV(b) (1u << (b))
extern unsigned int TCCR1A, TCCR1B, TCNT1, ICR1, OCR1A, OCR1B, PORTB, PORTD, PIND, PCICR, PCMSK2;
#define COM1A1 7
#define COM1B1 5
#define WGM11 1
#define WGM12 3
#define WGM13 4
#define CS10 0
#define PB0 0
#define PB1 1
#define PB2 2
#define PD4 4
#define PD7 7
#define PCIE2 2
#define PCINT20 4
#define F(x) (x)
#define constrain(v, lo, hi) ((v) < (lo) ? (lo) : ((v) > (hi) ? (hi) : (v)))
template <class A, class B> inline auto min(A a, B b) -> decltype(a < b ? a : b) { return a < b ? a : b; }
template <class A, class B> inline auto max(A a, B b) -> decltype(a > b ? a : b) { return a > b ? a : b; }
struct FakeSerial {
  std::string out, linha;
  std::deque<char> in;
  std::vector<std::string> linhas;
  void begin(long) {}
  int available() { return (int)in.size(); }
  int read() { if (in.empty()) return -1; char c = in.front(); in.pop_front(); return c; }
  void w(const std::string &s) { for (char c : s) { if (c == '\n') { linhas.push_back(linha); linha.clear(); } else if (c != '\r') linha += c; } }
  void print(const char *s) { w(s); }
  void print(char c) { w(std::string(1, c)); }
  void print(int v) { w(std::to_string(v)); }
  void print(unsigned int v) { w(std::to_string(v)); }
  void print(long v) { w(std::to_string(v)); }
  void print(unsigned long v) { w(std::to_string(v)); }
  void print(double v, int d = 2) { char b[64]; snprintf(b, sizeof b, "%.*f", d, v); w(b); }
  template <class T> void println(T v) { print(v); w("\n"); }
  void println(double v, int d) { print(v, d); w("\n"); }
  void println() { w("\n"); }
};
extern FakeSerial Serial;
