#!/bin/sh
# TESTE DO FIRMWARE NO PC (nao vai no APK nem no Arduino).
#   sh tools/testes/firmware/rodar.sh
# Compila o ARDUINO_SENSOR_DE_FEIXE_LM393.ino de verdade com um Arduino
# falso (Arduino.h e avr/eeprom.h desta pasta) e um modelo fisico do saco,
# e confere o ALIVIO NO TOPO (V14) com quatro motores: um ideal e tres com
# zona morta (o motor real com carga baixa anda menos ou nem gira).
# Precisa de g++ e python3. Fica FORA da pasta do .ino de proposito: o
# Arduino IDE compila todo .cpp/.h da pasta do sketch.
set -e
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../../.." && pwd)
SAIDA=${TMPDIR:-/tmp}/teste_firmware_superboxing
mkdir -p "$SAIDA"
python3 "$AQUI/preparar.py" "$RAIZ/ARDUINO_SENSOR_DE_FEIXE_LM393/ARDUINO_SENSOR_DE_FEIXE_LM393.ino" "$SAIDA/firmware_gerado.cpp"
g++ -std=gnu++14 -O1 -w -I"$AQUI" -I"$SAIDA" -o "$SAIDA/teste_alivio" "$AQUI/teste_alivio.cpp"
falhou=0
for z in 0 15 22 30; do "$SAIDA/teste_alivio" $z || falhou=1; done
exit $falhou
