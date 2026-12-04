extends SceneTree

## TESTE DA NOTA VERDADEIRA (só no PC, não vai no APK).
##   godot3 --no-window --path . -s res://tools/testes/nota_teste.gd
## A nota do sensor é função só da velocidade medida: confere, a passo
## fino de 0 a 2 vezes o teto e em várias réguas, que um soco mais rápido
## NUNCA vale menos, que o mesmo soco vale sempre o mesmo, que o soco de
## referência paga 5000, que o teto paga ~9335 e que 9999 é só o soco a
## 1,25 vez o teto.

var falhas = 0

func _conferir(ok: bool, oque: String) -> void:
	if ok:
		print("  ok  ", oque)
	else:
		falhas += 1
		print("  FALHOU  ", oque)

func _init() -> void:
	var reguas = [
		# vmin, vmax, contraste, zona morta, referência
		[0.30, 8.00, ScoreCurve.DEFAULT_CONTRASTE, 0.0, 0.0],
		[0.35, 1.45, 1.35, 0.0, 0.95],
		[0.20, 3.00, 1.80, 0.10, 1.20],
		[1.00, 6.00, 0.70, 0.0, 0.0],
	]
	for r in reguas:
		var vmin = float(r[0])
		var vmax = float(r[1])
		var k = float(r[2])
		var dz = float(r[3])
		var ref = float(r[4])
		print("RÉGUA %.2f a %.2f m/s, contraste %.2f, zona morta %.2f, referência %.2f:" % [vmin, vmax, k, dz, ref])
		var anterior = -1
		var invertidos = 0
		var pior = ""
		var passos = 20000
		for i in range(passos + 1):
			var v = vmax * 2.0 * float(i) / float(passos)
			var n = ScoreCurve.nota_verdadeira(v, vmin, vmax, k, dz, ref)
			if n < anterior:
				invertidos += 1
				if pior == "":
					pior = "%.4f m/s -> %d (antes %d)" % [v, n, anterior]
			anterior = n
		_conferir(invertidos == 0, "mais rápido nunca vale menos (%d passos) %s" % [passos, pior])
		var a = ScoreCurve.nota_verdadeira(vmin + (vmax - vmin) * 0.37, vmin, vmax, k, dz, ref)
		var b = ScoreCurve.nota_verdadeira(vmin + (vmax - vmin) * 0.37, vmin, vmax, k, dz, ref)
		_conferir(a == b, "o mesmo soco vale o mesmo (%d)" % a)
		var cfg = ScoreCurve.sanitize(vmin, vmax, k, dz, ref)
		var n_ref = ScoreCurve.nota_verdadeira(float(cfg["ref_speed"]), vmin, vmax, k, dz, ref)
		_conferir(abs(n_ref - ScoreCurve.PONTOS_DE_REFERENCIA) <= 1, "soco de referência paga 5000 (%d)" % n_ref)
		var n_teto = ScoreCurve.nota_verdadeira(vmax, vmin, vmax, k, dz, ref)
		_conferir(n_teto > 9200 and n_teto < 9500, "soco no teto ~9335 (%d)" % n_teto)
		var n_quase = ScoreCurve.nota_verdadeira(vmax * 1.249, vmin, vmax, k, dz, ref)
		var n_perf = ScoreCurve.nota_verdadeira(vmax * 1.25, vmin, vmax, k, dz, ref)
		_conferir(n_quase < 9999 and n_quase > n_teto, "acima do teto sobe sem chegar a 9999 (%d)" % n_quase)
		_conferir(n_perf == 9999, "9999 só a 1,25 vez o teto (%d)" % n_perf)
		var abaixo = ScoreCurve.nota_verdadeira(vmin * 0.99, vmin, vmax, k, dz, ref)
		var no_piso = ScoreCurve.nota_verdadeira(vmin * 1.001, vmin, vmax, k, dz, ref)
		_conferir(abaixo <= no_piso and abaixo >= 1, "emenda do piso: abaixo %d <= dentro %d" % [abaixo, no_piso])
		# Dois socos 1% diferentes, em toda a faixa: o mais forte marca mais
		# (ou igual, se caem no mesmo ponto inteiro).
		var empates = 0
		var total = 0
		var v2 = vmin
		while v2 < vmax:
			var n1 = ScoreCurve.nota_verdadeira(v2, vmin, vmax, k, dz, ref)
			var n2 = ScoreCurve.nota_verdadeira(v2 * 1.01, vmin, vmax, k, dz, ref)
			if n2 < n1:
				invertidos += 1
			elif n2 == n1:
				empates += 1
			total += 1
			v2 *= 1.01
		_conferir(invertidos == 0, "socos 1%% diferentes: o mais forte nunca marca menos (%d pares, %d empates)" % [total, empates])
	# A mesma régua de antes, com e sem sorteio, para o registro.
	var sorte = RandomNumberGenerator.new()
	sorte.seed = 7
	var inv_antes = 0
	var pares = 0
	for i in range(4000):
		var v = rand_range(0.5, 7.5)
		var t1 = ScoreCurve.points_from_speed(v, 0.30, 8.0)
		var t2 = ScoreCurve.points_from_speed(v * 1.05, 0.30, 8.0)
		var s1 = ScoreCurve.variar(t1, sorte)
		var s2 = ScoreCurve.variar(t2, sorte)
		pares += 1
		if s2 < s1:
			inv_antes += 1
	print("ANTES (com sorteio): soco 5%% mais forte marcou MENOS em %d de %d pares (%.1f%%)" % [inv_antes, pares, 100.0 * inv_antes / pares])
	print("NOTA_TESTE: %s" % ("TUDO CERTO" if falhas == 0 else "%d FALHA(S)" % falhas))
	quit(1 if falhas > 0 else 0)
