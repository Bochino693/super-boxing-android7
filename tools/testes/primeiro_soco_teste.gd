extends Node

## TESTE DO PRIMEIRO SOCO DEPOIS DA DESCIDA (só no PC, não vai no APK).
##   godot3 --no-window --path . res://tools/testes/primeiro_soco_teste.tscn -- [--v12] [--invertido] [--reacao=0.35] [--partidas=3]
##
## Finge a placa Arduino COM MOTOR, com a mesma conta de tempo do firmware
## (ARDUINO_SENSOR_DE_FEIXE_LM393.ino): o motor anda pelo tempo do curso,
## o feixe fica surdo enquanto ele anda e um pouco depois de parar, só mede
## com ARM, CALIBRATE/CONFIG medem o repouso e desarmam, e a polaridade
## AUTO reaprende o nível do feixe livre. O "jogador" bate assim que o saco
## para embaixo (`--reacao` depois) e, se o golpe não contou, bate de novo
## a cada 0,8 s — como uma pessoa de verdade.
##
## Mede, em cada rodada, quanto tempo depois de o saco parar o PRIMEIRO
## soco contou e quantos golpes se perderam antes dele.
##   --v12        a placa é o firmware V12 (sem regravar): feixe surdo 0,9 s
##   --invertido  com o saco em cima a palheta fica no feixe e só sai dele no
##                fim da descida: o V12 aprende o repouso lá em cima e chega
##                embaixo com o feixe ao contrário
##   --reacao=S   quanto depois de o saco parar sai o primeiro golpe
##   --balanco    o saco, ao assentar, encosta devagar na tábua 0,32 s depois
##                de parar (uma passada lenta pelo feixe): isso NÃO pode virar
##                nota — e o soco do jogador, depois, tem de contar
##   --eeprom-errada  (V13) a placa guardou o repouso ao contrário: o soco é
##                recuperado pelo "pulso invertido", 0,3 s atrasado

class PlacaSimulada:
	extends SerialLink
	const LIVRE = 1
	const BLOQ = 0
	var versao = 13
	var invertido = false
	var t = 0.0
	var saida = []
	var _fila = []
	# calibrar() do firmware: bloqueia o loop (o motor também) ~0,55 s
	var _calibrando_ate = -1.0
	var _altos = 0
	var _amostras = 0
	var repouso_guardado = -1   # V13: o repouso aprendido (EEPROM)
	# motor
	var estado = 0
	var pos = 0.0               # 0 em cima, 1000 embaixo
	var _pos_inicio = 0.0
	var _alvo = 0.0
	var _inicio = 0.0
	var _ate = 0.0
	var _libera_motor_em = 0.0
	var _proximo = 0
	var desce_s = 1.8
	var sobe_s = 1.4
	var pausa_s = 0.35
	var parou_embaixo_em = -1.0
	# feixe
	var _libera_feixe_em = 0.0
	var mudo = false
	var armada = false
	var pronto = true
	var nivel_ativo = BLOQ
	var _ultimo = LIVRE
	var _aberto = false
	var _inicio_pulso = 0.0
	var _pendente = -1.0
	var _visto = LIVRE
	var _desde = 0.0
	var _ultimo_hit = -9.0
	var _telemetria = 0.0
	# o golpe do jogador
	var _soco_de = -1.0
	var _soco_ate = -1.0
	var hits = 0
	var recusas = []
	var hit_em = []
	# V13: o voto da chegada e o soco ao contrário
	var _votando = false
	var _voto_desde = 0.0
	var _voto_altos = 0
	var _voto_total = 0
	var _inverso_aberto = false
	var _inverso_valido = false
	var _inverso_inicio = 0.0
	var _inverso_d = 0.0
	var _pendente_inverso = 0.0
	var vmin_placa = 0.30
	var largura = 0.020

	func available() -> bool:
		return true
	func is_open() -> bool:
		return true
	func poll() -> void:
		pass
	func send_line(l: String) -> bool:
		_fila.append(l.strip_edges())
		return true

	func ligar() -> void:
		_diz("READY,PUNCH_OPTICAL,V%d-MH-LM393" % versao)
		_calibrar()

	func _diz(l: String) -> void:
		saida.append(l)

	func _assentar() -> float:
		return 0.3 if versao >= 13 else 0.9

	## O que o feixe mostra agora (o nível cru do D0).
	func nivel_fisico() -> int:
		if t >= _soco_de and t < _soco_ate:
			return BLOQ
		if invertido and _posicao_agora() < 950.0:
			return BLOQ
		return LIVRE

	func bater(velocidade: float) -> void:
		_soco_de = t
		_soco_ate = t + largura / velocidade

	func _posicao_agora() -> float:
		if estado == 0:
			return pos
		var tempo = desce_s if estado == 1 else sobe_s
		var andou = (t - _inicio) * 1000.0 / tempo
		if estado == 1:
			return min(_pos_inicio + andou, _alvo)
		return max(_pos_inicio - andou, _alvo)

	func _codigo() -> int:
		if estado != 0:
			return 0
		if pos <= 0.0:
			return 1
		if pos >= 1000.0:
			return 2
		return 0

	func _relatar() -> void:
		var resta = int(max(0.0, (_ate - t) * 1000.0)) if estado != 0 else 0
		_diz("MOTOR,%d,%d,%d" % [estado, _codigo(), resta])
		_diz("SACO,%d" % int(_posicao_agora()))

	func _parar() -> void:
		if estado == 0:
			return
		pos = _posicao_agora()
		estado = 0
		_libera_feixe_em = t + _assentar()
		_libera_motor_em = t + pausa_s

	func _ir(sentido: int) -> void:
		if estado == sentido:
			_relatar()
			return
		var alvo = 1000.0 if sentido == 1 else 0.0
		if estado != 0:
			_parar()
			_proximo = sentido
			_relatar()
			return
		if t < _libera_motor_em:
			_proximo = sentido
			return
		if abs(pos - alvo) < 1.0:
			_relatar()
			return
		var tempo = desce_s if sentido == 1 else sobe_s
		_pos_inicio = pos
		_alvo = alvo
		estado = sentido
		_inicio = t
		_ate = t + abs(alvo - pos) * tempo / 1000.0
		_relatar()

	func _motor() -> void:
		if estado == 0:
			if _proximo != 0 and t >= _libera_motor_em:
				var s = _proximo
				_proximo = 0
				_ir(s)
			return
		if t >= _ate:
			_parar()
			pos = _alvo
			if pos >= 1000.0:
				parou_embaixo_em = t
				if versao >= 13:
					_votando = true
					_voto_desde = t + 0.1
					_voto_altos = 0
					_voto_total = 0
			_relatar()

	func _calibrar() -> void:
		pronto = false
		armada = false
		_aberto = false
		_pendente = -1.0
		_calibrando_ate = t + 0.55
		_altos = 0
		_amostras = 0
		_diz("CALIBRATING,0")

	func _fim_da_calibracao() -> void:
		_calibrando_ate = -1.0
		var repouso = LIVRE if _altos * 2 >= _amostras else BLOQ
		if versao >= 13 and repouso_guardado >= 0:
			repouso = repouso_guardado
		_inverso_aberto = false
		_inverso_valido = false
		nivel_ativo = 1 - repouso
		_ultimo = nivel_fisico()
		pronto = true
		_diz("NOISE,0.010,0.500")
		_diz("CALIBRATED,%d,0.500,0.000" % repouso)
		_diz("OK,OPTICAL")

	func _comando(c: String) -> void:
		var up = c.to_upper()
		if up == "PING":
			_diz("READY,PUNCH_OPTICAL,V%d-MH-LM393" % versao)
			_diz("PONG")
		elif up == "ARM":
			_aberto = false
			_pendente = -1.0
			_inverso_aberto = false
			_inverso_valido = false
			_ultimo = nivel_fisico()
			armada = true
			_ultimo_hit = t - 1.2
			_diz("OK,ARM")
		elif up == "CALIBRATE":
			_calibrar()
			_fila.push_front("#OK,CALIBRATE")
		elif up.begins_with("CONFIG,"):
			var partes = up.split(",")
			if partes.size() > 3:
				largura = float(partes[2])
				vmin_placa = float(partes[3])
			_calibrar()
			_fila.push_front("#OK,CONFIG")
		elif up.begins_with("#"):
			_diz(c.substr(1))
		elif up == "MOTOR,DESCE":
			_ir(1)
		elif up == "MOTOR,SOBE" or up == "MOTOR,RECOLHE":
			_ir(2)
		elif up == "MOTOR,ESTADO":
			_relatar()
		elif up.begins_with("MOTOR,CONFIG"):
			_diz("OK,MOTOR")
			_relatar()
		elif up == "MOTOR,PARA":
			_parar()
			_relatar()

	## Um milissegundo do loop do firmware.
	func _um_ms() -> void:
		t += 0.001
		var n = nivel_fisico()
		if _calibrando_ate >= 0.0:
			# BLOQUEADO em calibrar(): nem motor, nem serial, nem feixe.
			_amostras += 1
			if n == LIVRE:
				_altos += 1
			if t >= _calibrando_ate:
				_fim_da_calibracao()
			return
		while not _fila.empty() and _calibrando_ate < 0.0:
			_comando(_fila.pop_front())
		if _calibrando_ate >= 0.0:
			return
		_motor()
		# feixeAtualizarMudo
		var m = estado != 0 or t < _libera_feixe_em
		if m and _votando and estado == 0 and t >= _voto_desde:
			_voto_total += 1
			if n == LIVRE:
				_voto_altos += 1
		if m != mudo:
			if not m:
				if _votando and repouso_guardado < 0 and _voto_total >= 20:
					var rep_voto = LIVRE if _voto_altos * 2 >= _voto_total else BLOQ
					if 1 - rep_voto != nivel_ativo:
						_diz("OK,REPOUSO,%d" % rep_voto)
					nivel_ativo = 1 - rep_voto
				_votando = false
				_ultimo = n
				_aberto = false
				_pendente = -1.0
				_inverso_aberto = false
				_inverso_valido = false
			mudo = m
		_repouso(n)
		# observar (a interrupção do D4)
		if pronto and armada and not mudo and n != _ultimo:
			_ultimo = n
			if n == nivel_ativo:
				if versao >= 13 and _inverso_aberto:
					_inverso_d = t - _inverso_inicio
					_inverso_aberto = false
					_inverso_valido = true
				_inicio_pulso = t
				_aberto = true
			elif _aberto:
				_aberto = false
				if _pendente < 0.0:
					_pendente = t - _inicio_pulso
					_pendente_inverso = _inverso_d if _inverso_valido else 0.0
				_inverso_valido = false
			elif versao >= 13:
				_inverso_inicio = t
				_inverso_aberto = true
				_inverso_valido = false
		# medir
		if _aberto and t - _inicio_pulso > 0.300:
			_aberto = false
			if versao >= 13 and _inverso_valido and _pendente < 0.0 and _inverso_d <= 0.300:
				_diz("OK,REPOUSO,%d" % nivel_ativo)
				nivel_ativo = 1 - nivel_ativo
				_pendente = _inverso_d
				_pendente_inverso = 0.0
				_inverso_valido = false
			else:
				_inverso_valido = false
				recusas.append("SUSTENTADO")
				_diz("REJECT,SUSTENTADO,0.00,300,0.0,0.00")
		if _pendente >= 0.0:
			var d = _pendente
			var di = _pendente_inverso
			_pendente = -1.0
			_pendente_inverso = 0.0
			if versao >= 13 and di > 0.0 and di * 3.0 <= d and largura / di >= vmin_placa:
				_diz("OK,REPOUSO,%d" % nivel_ativo)
				nivel_ativo = 1 - nivel_ativo
				d = di
			var v = largura / max(d, 0.0001)
			if v < vmin_placa:
				recusas.append("FRACO")
				_diz("REJECT,FRACO,0.00,%.2f,0.0,%.2f" % [d * 1000.0, v])
			elif t - _ultimo_hit >= 1.2:
				_ultimo_hit = t
				armada = false
				hits += 1
				hit_em.append(t)
				_diz("HIT,%.3f,0.500,%.3f,O" % [v, d * 1000.0])
		_telemetria += 0.001
		if _telemetria >= 0.25:
			_telemetria = 0.0
			_diz("TELEMETRY,%d,0.500,0,0,0,0,0.000,0" % (1 if n == nivel_ativo else 0))
			_diz("PINS,0,0,0")

	## A polaridade AUTO, como cada firmware faz.
	func _repouso(n: int) -> void:
		if versao >= 13:
			var vale = not mudo and estado == 0 and (pos >= 1000.0 or armada)
			if not vale or n != _visto:
				_visto = n
				_desde = t
				return
		elif n != _visto:
			_visto = n
			_desde = t
			return
		if t - _desde < 1.5 or _aberto:
			return
		if versao >= 13 and repouso_guardado != n:
			repouso_guardado = n
		var ativo = 1 - n
		if ativo == nivel_ativo:
			return
		nivel_ativo = ativo
		_ultimo = n
		_aberto = false
		_pendente = -1.0
		_diz("OK,REPOUSO,%d" % n)

	func andar(dt: float) -> void:
		var passos = int(round(dt / 0.001))
		for _i in range(passos):
			_um_ms()


var main
var placa: PlacaSimulada
var t = 0.0
var partidas = 3
var reacao = 0.35
var feitas = 0
var falhas = 0
var _resultado_em = -1.0
var _rodada = {}
var _proximo_golpe = -1.0
var _relatorio = []
var _balanco = false
var _eeprom_errada = false
var _balanco_feito = -1.0
var _notas_falsas = 0


func _ready() -> void:
	placa = PlacaSimulada.new()
	for a in OS.get_cmdline_args():
		if a == "--v12":
			placa.versao = 12
		elif a == "--invertido":
			placa.invertido = true
		elif a.begins_with("--reacao="):
			reacao = float(a.substr(9))
		elif a.begins_with("--partidas="):
			partidas = int(a.substr(11))
		elif a == "--balanco":
			_balanco = true
		elif a == "--eeprom-errada":
			placa.repouso_guardado = PlacaSimulada.BLOQ
			_eeprom_errada = true
	if placa.invertido:
		# a palheta está no feixe com o saco em cima, e a placa ligou ali
		placa.nivel_ativo = PlacaSimulada.LIVRE
		placa._visto = PlacaSimulada.BLOQ
	main = load("res://scenes/main.tscn").instance()
	add_child(main)
	print("PRIMEIRO_SOCO: firmware V%d%s, golpe %.2f s depois de o saco parar" % [
		placa.versao, " (feixe ao contrário em cima)" if placa.invertido else "", reacao])


func _ligar_placa() -> void:
	main.link = placa
	main.placa_respondeu = true
	main.camera_enabled = false
	main.saco.ligado = true
	placa.ligar()


func _entregar() -> void:
	var linhas = placa.saida
	placa.saida = []
	for l in linhas:
		var antes = main.golpe_registrado
		main._on_serial_line(l)
		# CONTOU = o jogo aceitou o golpe que a placa acabou de mandar.
		if not antes and main.golpe_registrado and _rodada.has("golpes") \
				and float(_rodada["contou"]) < 0.0 and float(_rodada["parou"]) >= 0.0:
			if _rodada["golpes"] == 0:
				_notas_falsas += 1
				print("PRIMEIRO_SOCO: NOTA FALSA — o jogo pontuou antes de o jogador bater (%s)" % l)
			_marcar_que_contou()


func _process(delta: float) -> void:
	t += delta
	if t < 4.0:
		return
	if main.link != placa:
		_ligar_placa()
	placa.andar(delta)
	_entregar()
	if t > 240.0:
		print("PRIMEIRO_SOCO: tempo esgotado")
		falhas += 1
		_terminar()
		return
	match main.state:
		GameDef.State.IDLE:
			if feitas >= partidas:
				_terminar()
				return
			if main.saco.recolhido() and placa.estado == 0 and placa.t - placa._libera_motor_em > 0.5:
				_rodada = {"golpes": 0, "recusas": placa.recusas.size(), "parou": -1.0, "contou": -1.0}
				_proximo_golpe = -1.0
				main._pressionou_start()
		GameDef.State.ARMED:
			_jogador()
		GameDef.State.RESULT:
			if main._rodada_terminou():
				if _resultado_em < 0.0:
					_resultado_em = t
				elif main.verdict_time >= 0.0 and t - _resultado_em > 3.0:
					feitas += 1
					_resultado_em = -1.0
					_rodada = {}
					main._entrar_em_abertura()


## O JOGADOR: bate assim que o saco para embaixo e, se não contou, de novo.
func _jogador() -> void:
	if not _rodada.has("golpes"):
		return
	if float(_rodada["contou"]) >= 0.0:
		# o segundo soco: depois do "SOCO 2 DE 2"
		if not main.golpe_registrado and not main._lutar_quando_descer:
			if _proximo_golpe < 0.0:
				_proximo_golpe = placa.t + 1.0
			elif placa.t >= _proximo_golpe:
				_proximo_golpe = placa.t + 1.5
				placa.bater(3.0)
		return
	if placa.estado != 0 or placa.pos < 1000.0 or placa.parou_embaixo_em < 0.0:
		return
	if float(_rodada["parou"]) < 0.0:
		_rodada["parou"] = placa.parou_embaixo_em
		_proximo_golpe = placa.parou_embaixo_em + reacao
		_balanco_feito = -1.0
	# O saco assentando encosta devagar na tábua: acima do FRACO da placa
	# (vira HIT nela), abaixo do limite de assentar do jogo. A placa mede
	# em passos de 1 ms: o encostar fica 2 ms mais longo que o limite,
	# senão o arredondamento o põe acima dele.
	if _balanco and _balanco_feito < 0.0 and placa.t >= placa.parou_embaixo_em + 0.32:
		_balanco_feito = placa.t
		var dur = placa.largura / main._velocidade_do_assentar() + 0.002
		placa.bater(max(placa.largura / dur, main.hit_min_speed * 1.02))
	if _proximo_golpe >= 0.0 and placa.t >= _proximo_golpe:
		_rodada["golpes"] += 1
		placa.bater(3.0)
		_proximo_golpe = placa.t + 0.8


func _marcar_que_contou() -> void:
	_rodada["contou"] = placa.t
	var atraso = placa.t - float(_rodada["parou"])
	var perdidos = int(_rodada["golpes"]) - 1
	var recusas = placa.recusas.slice(int(_rodada["recusas"]), placa.recusas.size()) if placa.recusas.size() > int(_rodada["recusas"]) else []
	var linha = "rodada %d: o 1º soco contou %.2f s depois de o saco parar • golpes perdidos antes dele: %d %s" % [
		feitas + 1, atraso, perdidos, str(recusas) if not recusas.empty() else ""]
	print("PRIMEIRO_SOCO: " + linha)
	_relatorio.append([atraso, perdidos])
	_proximo_golpe = -1.0


func _terminar() -> void:
	set_process(false)
	var limite = max(0.6 if placa.versao >= 13 else 1.3, reacao + 0.12)
	if _notas_falsas > 0:
		falhas += _notas_falsas
	var perdidos_aceitos = 0 if reacao >= (0.3 if placa.versao >= 13 else 0.9) else 1
	if _relatorio.size() < partidas:
		falhas += 1
		print("PRIMEIRO_SOCO: só %d de %d rodadas tiveram o primeiro soco contado" % [_relatorio.size(), partidas])
	for i in range(_relatorio.size()):
		var r = _relatorio[i]
		# Repouso errado na EEPROM: a placa só descobre no próprio 1º soco,
		# esperando o "pulso" longo passar de 0,3 s. Conta, 0,3 s mais tarde.
		var folga = 0.35 if i == 0 and _eeprom_errada else 0.0
		if float(r[0]) > limite + folga or int(r[1]) > perdidos_aceitos:
			falhas += 1
	print("PRIMEIRO_SOCO: %s (firmware V%d, limite %.1f s, até %d golpe perdido por rodada) — última recusa do jogo: %s" % [
		"TUDO CERTO" if falhas == 0 else "%d FALHA(S)" % falhas, placa.versao, limite, perdidos_aceitos, main.ultima_recusa])
	get_tree().quit(1 if falhas > 0 else 0)
