// TESTE DO ALIVIO NO TOPO (firmware V14) no PC: o firmware de verdade,
// com um Arduino falso e um modelo fisico simples do saco.
#include "Arduino.h"
#include "avr/eeprom.h"
unsigned long g_us = 0;
int g_pin[32];
unsigned int TCCR1A, TCCR1B, TCNT1, ICR1, OCR1A, OCR1B, PORTB, PORTD, PIND, PCICR, PCMSK2;
uint8_t g_ee[1024];
FakeSerial Serial;
void digitalWrite(int p, int v) { g_pin[p & 31] = v; }
void fisica_passo();
void delay(unsigned long ms) { for (unsigned long i = 0; i < ms; i++) { g_us += 1000; fisica_passo(); } }
#include "firmware_gerado.cpp"   // o .ino com os prototipos (rodar.sh gera)

// ---- modelo fisico: posicao real em milesimos (0 = batente do topo).
double fis = 0;            // onde a bola esta
double prensa_ms = 0;      // quanto tempo o motor puxou contra o batente
bool prensada = false;     // parou puxando: a bola esta prensada no topo
double sobe_real_ms = 1520; // o curso real leva 1,52 s a 80% (a subida regulada 1,6 s passa um pouco)
double desce_real_ms = 1800;
double zona_morta = 0;     // % de carga que nao anda (motor real com carga baixa)
int g_moves_sobe = 0, g_moves_desce = 0;
double carga(unsigned int ocr) { return ocr * 100.0 / 800.0; }
void fisica_passo() {
  bool desce = (TCCR1A & _BV(COM1A1)) && OCR1A > 0;
  bool sobe = (TCCR1A & _BV(COM1B1)) && OCR1B > 0;
  if (desce) {
    double c = carga(OCR1A); double ef = c > zona_morta ? (c - zona_morta) / (60.0 - zona_morta) : 0;
    fis += ef * 1000.0 / desce_real_ms;
    if (fis > 0.5) prensada = false;
  } else if (sobe) {
    double c = carga(OCR1B); double ef = c > zona_morta ? (c - zona_morta) / (80.0 - zona_morta) : 0;
    fis -= ef * 1000.0 / sobe_real_ms;
    if (fis <= 0) { fis = 0; prensa_ms += 1; prensada = true; }
  }
}
void passo(unsigned long ms) {
  for (unsigned long i = 0; i < ms; i++) { g_us += 1000; fisica_passo(); loop(); }
}
void manda(const char *s) { for (const char *p = s; *p; p++) Serial.in.push_back(*p); Serial.in.push_back('\n'); }
int falhas = 0;
void confere(bool ok, const char *o, double a = 0, double b = 0) {
  printf("  %s  %s (%.1f / %.1f)\n", ok ? "ok    " : "FALHOU", o, a, b);
  if (!ok) falhas++;
}
std::string ultimo_motor() {
  for (int i = (int)Serial.linhas.size() - 1; i >= 0; i--) if (Serial.linhas[i].rfind("MOTOR,", 0) == 0) return Serial.linhas[i];
  return "";
}
bool motor_ligado() { return ((TCCR1A & _BV(COM1A1)) && OCR1A > 0) || ((TCCR1A & _BV(COM1B1)) && OCR1B > 0); }

int main(int argc, char **argv) {
  if (argc > 1) zona_morta = atof(argv[1]);
  printf("ALIVIO_TESTE: zona morta do motor %.0f%%\n", zona_morta);
  for (int i = 0; i < 32; i++) g_pin[i] = HIGH;
  setup();
  passo(2500);
  manda("MOTOR,CONFIG,1800,350,1600,80,60");
  passo(1500);
  // A volta da energia: o jogo manda RECOLHE (subida inteira forcada).
  manda("MOTOR,RECOLHE");
  passo(1900);
  confere(prensada || prensa_ms > 0, "RECOLHE prensa a bola no topo", prensa_ms, 0);
  passo(800);
  confere(!prensada, "depois do RECOLHE o alivio solta a bola", fis, sacoPos);
  confere(sacoPos > 0 && sacoPos <= ALIVIO_BANDA, "a conta sabe que desceu o alivio", sacoPos, 0);
  confere(posicaoCodigo() == POS_EM_CIMA, "o jogo ve EM CIMA", posicaoCodigo(), 0);
  // SOBE em cima (a tela da ficha manda sempre): nao anda nada.
  size_t antes = Serial.linhas.size();
  double fis_antes = fis;
  manda("MOTOR,SOBE");
  passo(600);
  confere(fis == fis_antes && !prensada, "SOBE em cima nao anda (nao prensa de novo)", fis, fis_antes);
  confere(ultimo_motor().find("MOTOR,0,") == 0, "e responde parado em cima", 0, 0);
  (void)antes;
  // Vinte partidas: desce, soca, sobe.
  double fundo_primeiro = -1, fundo_ultimo = -1, topo_max = -1e9, topo_min = 1e9;
  int prensadas_na_descida = 0;
  for (int c = 0; c < 20; c++) {
    if (prensada) prensadas_na_descida++;
    manda("MOTOR,DESCE");
    passo(2600);
    if (c == 0) fundo_primeiro = fis;
    fundo_ultimo = fis;
    manda("MOTOR,SOBE");
    passo(2400);
    topo_max = fis > topo_max ? fis : topo_max;
    topo_min = fis < topo_min ? fis : topo_min;
  }
  confere(prensadas_na_descida == 0, "nenhuma descida comecou com a bola prensada", prensadas_na_descida, 0);
  confere(fabs(fundo_ultimo - fundo_primeiro) < 3.0, "o fundo nao anda de partida em partida (voltas iguais)", fundo_primeiro, fundo_ultimo);
  confere(topo_min > 2.0 && topo_max < 60.0, "em cima a bola fica solta, pouco abaixo do topo", topo_min, topo_max);
  // Sem alivio (V13), descendo do batente: o curso menos o que a rampa de
  // partida deixa de andar (300 ms de 25%->60%, em milesimos do curso).
  double sem_alivio = 0;
  for (int t = 0; t < 1800; t++) {
    double c = t < 300 ? 25.0 + 35.0 * t / 300.0 : 60.0;
    double ef = c > zona_morta ? (c - zona_morta) / (60.0 - zona_morta) : 0;
    sem_alivio += ef * 1000.0 / desce_real_ms;
  }
  // O alivio nunca deixa o saco descer MAIS FUNDO que sem ele (a corda
  // nao desenrola alem); no maximo um pouco mais alto (a conta do alivio
  // e linear e o motor com carga baixa anda menos).
  confere(fundo_ultimo <= sem_alivio + 1.5 && fundo_ultimo >= sem_alivio - 20.0, "o fundo nunca passa de onde ficava sem o alivio", fundo_ultimo, sem_alivio);
  // DESCE no meio do alivio: segue descendo e a conta fecha.
  manda("MOTOR,DESCE"); passo(2600);
  manda("MOTOR,SOBE"); passo(1600 + 350 + 25);   // o alivio esta comecando
  bool alivio_no_meio = alivioAndando;
  manda("MOTOR,DESCE"); passo(2600);
  confere(alivio_no_meio, "(o DESCE chegou com o alivio andando)", 0, 0);
  confere(posicaoCodigo() == POS_EM_BAIXO && fis <= sem_alivio + 1.5 && fis >= sem_alivio - 20.0, "DESCE no meio do alivio: fundo nunca alem do de sem alivio", fis, sem_alivio);
  manda("MOTOR,SOBE"); passo(2400);
  // PARA, ZERA e AJUSTE com o alivio pendente/andando nao deixam o motor ligado.
  manda("MOTOR,DESCE"); passo(2600);
  manda("MOTOR,SOBE"); passo(1600 + 350 + 25);
  manda("MOTOR,PARA"); passo(50);
  confere(!motor_ligado() && !alivioAndando, "PARA no meio do alivio desliga o motor", 0, 0);
  manda("MOTOR,AJUSTE,SOBE"); passo(400);
  confere(!motor_ligado(), "AJUSTE termina e desliga", 0, 0);
  manda("MOTOR,ZERA"); passo(50);
  confere(sacoPos == 0 && !motor_ligado(), "ZERA marca em cima", sacoPos, 0);
  // Volta da energia com a conta na faixa do alivio: nao recolhe sozinho.
  int16_t guardado = sacoPos;
  (void)guardado;
  printf("ALIVIO_TESTE: %s\n", falhas == 0 ? "TUDO CERTO" : "FALHOU");
  return falhas ? 1 : 0;
}
