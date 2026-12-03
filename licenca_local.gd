extends Reference

# ===== EXEMPLO (placeholder) — NÃO é o serial de verdade =====
# Este arquivo é substituído na hora de montar o APK de cada máquina, pelo
# tools\preparar_licenca.ps1 -Serial <senha-da-máquina>. Enquanto estiver
# assim ("COLE_..."), o jogo abre travado avisando "APP MAL CONFIGURADO".
# NÃO comite a versão preenchida (ela tem o hash do serial da máquina).

func hash_serial() -> String: return "COLE_rode_tools_preparar_licenca_ps1_com_o_serial"
func salt() -> String: return "COLE"
