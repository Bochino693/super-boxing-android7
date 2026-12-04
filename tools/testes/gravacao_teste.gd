extends SceneTree

## TESTE DA GRAVAÇÃO DOS AJUSTES E DO RANKING (só no PC, não vai no APK).
##   godot3 --no-window --path . -s res://tools/testes/gravacao_teste.gd
## Simula o que a queda de energia faz com os arquivos (vazio, cortado,
## cheio de zeros) e confere que o jogo volta com o ranking da cópia mais
## nova que ainda estiver inteira. Confere também a subida do saco: o
## 1,8 s antigo e o 1,4 s da 137/138 viram 1,6 s uma vez, e a regulagem
## do operador fica.
## Usa a pasta user:// do PC: os arquivos de ajustes que já estavam lá
## são guardados antes e devolvidos no fim.

var falhas = 0
var _guardados = {}

func _init() -> void:
	for caminho in _arquivos():
		if Compat.existe(caminho):
			_guardados[caminho] = Compat.bytes_do_arquivo(caminho)
	_testar_gravacao()
	_testar_motor()
	_limpar()
	for caminho in _guardados:
		_escrever(caminho, _guardados[caminho])
	if falhas == 0:
		print("GRAVACAO_TESTE: TUDO CERTO")
	else:
		print("GRAVACAO_TESTE: %d FALHA(S)" % falhas)
	quit(1 if falhas > 0 else 0)

func _conferir(ok: bool, oque: String) -> void:
	if ok:
		print("  ok  ", oque)
	else:
		falhas += 1
		print("  FALHOU  ", oque)

func _arquivos() -> Array:
	return [
		SettingsStore.PATH, SettingsStore.PATH_TMP, SettingsStore.PATH_BAK,
		SettingsStore.PATH_SEGURO, SettingsStore.PATH_SEGURO_TMP,
		SettingsStore.PATH_SEGURO_ANTERIOR, SettingsStore.PATH_DANIFICADO,
	]

func _limpar() -> void:
	for caminho in _arquivos():
		if Compat.existe(caminho):
			Compat.apagar(ProjectSettings.globalize_path(caminho))
	var e: Dictionary = SettingsStore._E
	e["_n"] = 0
	e["_seguro_em"] = -1
	e["_seguro_bloqueado"] = false
	e["_origem"] = ""
	e["_danificados"] = []

func _escrever(caminho: String, bytes: PoolByteArray) -> void:
	var f = File.new()
	f.open(caminho, File.WRITE)
	f.store_buffer(bytes)
	f.close()

func _ranking(n: int) -> Dictionary:
	var lista = []
	for i in range(n):
		lista.append({"id": str(i), "score": 9000 - i * 100, "photo_path": ""})
	return {"mode": "free", "ranking": lista, "saco_motor": {"curso_sobe_ms": 1400, "versao": 6}}

func _gravar_e_esperar(dados: Dictionary) -> void:
	SettingsStore.save_data_async(dados)
	SettingsStore.encerrar()

func _testar_gravacao() -> void:
	print("GRAVAÇÃO:")
	_limpar()
	# 1) Instalação nova: nada no disco.
	var lido = SettingsStore.load_data()
	_conferir(lido.empty(), "sem arquivo nenhum volta vazio")
	_conferir(SettingsStore.origem().begins_with("NENHUM"), "origem diz instalação nova")

	# 2) Arquivo da build 136 (sem número de gravação) continua valendo.
	var f = File.new()
	f.open(SettingsStore.PATH, File.WRITE)
	f.store_string(JSON.print(_ranking(3)))
	f.close()
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 3, "arquivo antigo (sem número) é lido")
	_conferir(not SettingsStore.recuperou(), "arquivo antigo não conta como recuperação")

	# 3) Três gravações seguidas: as gerações aparecem.
	_gravar_e_esperar(_ranking(5))
	_gravar_e_esperar(_ranking(6))
	_gravar_e_esperar(_ranking(7))
	_conferir(Compat.existe(SettingsStore.PATH), "existe o .json")
	_conferir(Compat.existe(SettingsStore.PATH_BAK), "existe o .bak")
	_conferir(Compat.existe(SettingsStore.PATH_SEGURO), "existe o .seguro")
	_conferir(not Compat.existe(SettingsStore.PATH_TMP), "o .tmp não sobra")
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 7, "lê a gravação mais nova (7)")
	_conferir(SettingsStore.origem() == "ARQUIVO PRINCIPAL", "origem: arquivo principal")
	var n_principal = int(lido.get(SettingsStore.CHAVE_N, 0))
	_conferir(n_principal >= 3, "gravação numerada (%d)" % n_principal)

	# 4) ENERGIA CAIU: o .json ficou VAZIO. Volta o .bak (6).
	_escrever(SettingsStore.PATH, PoolByteArray())
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 6, "json vazio: volta o .bak (6)")
	_conferir(SettingsStore.recuperou(), "conta como recuperação")
	_conferir(Compat.existe(SettingsStore.PATH_DANIFICADO), "guarda a cópia do estragado")

	# 5) .json CORTADO NO MEIO e .bak CHEIO DE ZEROS: volta o .seguro.
	var texto = JSON.print(_ranking(7)).to_utf8()
	_escrever(SettingsStore.PATH, texto.subarray(0, texto.size() / 2))
	var zeros = PoolByteArray()
	zeros.resize(512)
	for i in range(zeros.size()):
		zeros[i] = 0
	_escrever(SettingsStore.PATH_BAK, zeros)
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 5, "json cortado + bak zerado: volta o .seguro (5)")
	_conferir(SettingsStore.origem() == "RECUPERADO DA CÓPIA DE SEGURANÇA", "origem: cópia de segurança")

	# 6) Depois de recuperar, a próxima gravação é MAIS NOVA que tudo.
	_gravar_e_esperar(_ranking(8))
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 8, "grava por cima e lê a nova (8)")

	# 7) A gravação parou entre escrever o .tmp e trocar: o .tmp inteiro
	#    e mais novo vale; um .tmp cortado é ignorado.
	var mais_nova = _ranking(9)
	mais_nova[SettingsStore.CHAVE_N] = int(lido.get(SettingsStore.CHAVE_N, 0)) + 1
	f.open(SettingsStore.PATH_TMP, File.WRITE)
	f.store_string(JSON.print(mais_nova))
	f.close()
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 9, ".tmp inteiro e mais novo vale (9)")
	var cortado = JSON.print(_ranking(10)).to_utf8()
	_escrever(SettingsStore.PATH_TMP, cortado.subarray(0, 20))
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 8, ".tmp cortado é ignorado (8)")

	# 8) Tudo estragado: volta vazio e a cópia lenta NÃO é sobrescrita.
	for caminho in [SettingsStore.PATH, SettingsStore.PATH_TMP, SettingsStore.PATH_BAK,
			SettingsStore.PATH_SEGURO, SettingsStore.PATH_SEGURO_ANTERIOR]:
		_escrever(caminho, zeros)
	lido = SettingsStore.load_data()
	_conferir(lido.empty(), "tudo estragado: volta vazio")
	_conferir(SettingsStore.origem().begins_with("ARQUIVOS DANIFICADOS"), "origem: danificados")
	var e: Dictionary = SettingsStore._E
	e["_seguro_em"] = -1
	_gravar_e_esperar({"mode": "free", "ranking": []})
	var seguro = Compat.bytes_do_arquivo(SettingsStore.PATH_SEGURO)
	_conferir(seguro.size() == zeros.size(), "cópia de segurança fica intocada nessa sessão")

	# 9) A gravação síncrona usa as mesmas gerações.
	_limpar()
	_conferir(SettingsStore.save_data(_ranking(4)), "save_data devolve true")
	_conferir(SettingsStore.save_data(_ranking(2)), "save_data de novo")
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 2, "save_data: lê a mais nova (2)")
	_escrever(SettingsStore.PATH, PoolByteArray())
	lido = SettingsStore.load_data()
	_conferir(lido.get("ranking", []).size() == 4, "save_data: .bak salva (4)")

func _testar_motor() -> void:
	print("MOTOR:")
	var s = SacoMotor.new()
	_conferir(s.curso_sobe_ms == 1600 and s.curso_ms == 1800, "padrão: sobe 1,6 s, desce 1,8 s")
	s.carregar({})
	_conferir(s.curso_sobe_ms == 1600, "sem ajuste gravado: sobe 1,6 s")
	s.carregar({"curso_ms": 1800, "curso_sobe_ms": 1800, "versao": 5})
	_conferir(s.curso_sobe_ms == 1600, "1,8 s antigo (versão 5) vira 1,6 s")
	_conferir(s.curso_ms == 1800, "descida fica 1,8 s")
	s.carregar({"curso_ms": 1800, "curso_sobe_ms": 1400, "versao": 6})
	_conferir(s.curso_sobe_ms == 1600 and s.curso_ms == 1800, "1,4 s da build 137/138 (versão 6) vira 1,6 s")
	s.carregar({"curso_ms": 2000, "curso_sobe_ms": 1500, "versao": 5})
	_conferir(s.curso_sobe_ms == 1500 and s.curso_ms == 2000, "regulagem do operador fica (1,5 s / 2,0 s)")
	s.carregar({"curso_ms": 1800, "curso_sobe_ms": 1800, "versao": 6})
	_conferir(s.curso_sobe_ms == 1800, "1,8 s escolhido DEPOIS da build 137 fica")
	s.carregar({"curso_ms": 1800, "curso_sobe_ms": 1400, "versao": 7})
	_conferir(s.curso_sobe_ms == 1400, "1,4 s escolhido DEPOIS da build 139 fica")
	s.carregar({"curso_ms": 1800, "curso_sobe_ms": 1600, "versao": 7})
	_conferir(s.curso_sobe_ms == 1600, "1,6 s gravado fica 1,6 s")
	s.carregar({"curso_ms": 3500, "curso_sobe_ms": 3500, "versao": 4})
	_conferir(s.curso_sobe_ms == 1600 and s.curso_ms == 1800, "ajuste de antes da build 111 vira o padrão")
	var salvo = s.para_salvar()
	_conferir(int(salvo.get("versao", 0)) == 7, "grava versão 7")
