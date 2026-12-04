class_name SettingsStore
extends Reference

## Persistência em user:// com gravação segura: escreve num arquivo
## temporário e só então renomeia por cima do oficial. Se a máquina
## desligar no meio da escrita, o arquivo antigo continua intacto.
##
## ======================================================================
## BUILD 137: O RANKING E OS AJUSTES NÃO SOMEM MAIS NUMA QUEDA DE ENERGIA.
##
## Até a build 136 havia UM arquivo só. O Godot 3 não tem `fsync`: o
## arquivo novo fica na memória do Android por alguns segundos antes de
## chegar à memória eMMC do TV box. Cortar a energia nessa janela (a
## máquina de bar é desligada na chave, no fim do dia) deixava o arquivo
## VAZIO ou pela metade. Na próxima ligada, `load_data` não conseguia ler,
## devolvia {} — e o jogo subia com tudo no padrão: ranking zerado,
## subida do saco de volta para 1,8 s, botões e sensor esquecidos. E o
## primeiro `_salvar` ainda gravava esses padrões por cima.
##
## Agora há GERAÇÕES, cada uma com um número de gravação crescente:
##
##   .json            a gravação atual
##   .bak             a gravação anterior (o .json de antes, renomeado —
##                    renomear não reescreve os dados, então ela já estava
##                    no disco havia tempo)
##   .seguro          uma cópia LENTA: no máximo uma a cada 2 minutos. É
##                    a que quase certamente já chegou ao disco quando a
##                    energia cai (o Android leva uns 30 s para descer
##                    uma escrita até a memória)
##   .seguro.anterior a cópia lenta de antes dela
##   .tmp             a gravação em andamento (vale se ficou completa)
##
## Ao ligar, cada uma é lida; vale a que estiver INTEIRA e tiver o maior
## número de gravação. Um arquivo vazio ou cortado é simplesmente pulado.
## ======================================================================

const PATH = "user://punch_challenge_settings.json"
const PATH_TMP = "user://punch_challenge_settings.tmp"
const PATH_BAK = "user://punch_challenge_settings.bak"
const PATH_SEGURO = "user://punch_challenge_settings.seguro"
const PATH_SEGURO_TMP = "user://punch_challenge_settings.seguro.tmp"
const PATH_SEGURO_ANTERIOR = "user://punch_challenge_settings.seguro.anterior"
## Uma cópia do arquivo que não pôde ser lido, para o diagnóstico (é o
## que mostra se a perda foi energia ou desinstalação).
const PATH_DANIFICADO = "user://punch_challenge_settings.danificado"
## Este próprio arquivo: a linha de trabalho chama `_gravar` nele.
const CAMINHO_DO_SCRIPT = "res://scripts/settings_store.gd"

## O número de cada gravação, dentro do próprio arquivo.
const CHAVE_N = "gravacao_n"
## A cópia lenta sai no máximo a cada 2 minutos: no pior caso (energia
## cortada logo depois de duas gravações seguidas), perdem-se só os
## últimos 2 minutos de ranking — nunca o dia inteiro.
const SEGURO_A_CADA_MS = 2 * 60 * 1000

## Em ordem de preferência, para o empate (arquivos de antes da build 137
## não têm número de gravação).
const CANDIDATOS = [PATH, PATH_TMP, PATH_BAK, PATH_SEGURO, PATH_SEGURO_ANTERIOR]

## Estado compartilhado (as `static var` do Godot 4): um `const` com
## dicionário é único para a classe e pode ser alterado. SÓ A LINHA DO
## JOGO MEXE NELE: a linha de trabalho recebe tudo o que precisa nos
## argumentos de `_gravar`.
const _E = {
	"_tarefa": null,
	"_pendente": "",
	"_pendente_seguro": false,
	"_n": 0,
	"_seguro_em": -1,
	"_seguro_bloqueado": false,
	"_origem": "",
	"_danificados": [],
}

# ======================================================================
# LEITURA
# ======================================================================
static func load_data() -> Dictionary:
	var melhor = {}
	var melhor_n = -1
	var origem = ""
	var danificados = []
	var algum_existe = false
	for caminho in CANDIDATOS:
		if not Compat.existe(caminho):
			continue
		algum_existe = true
		var dados = _ler(caminho)
		if dados.empty():
			danificados.append(caminho)
			continue
		var n = int(dados.get(CHAVE_N, 0))
		if n > melhor_n:
			melhor = dados
			melhor_n = n
			origem = caminho
	_E._n = int(max(0, melhor_n))
	_E._origem = origem
	_E._danificados = danificados
	if PATH in danificados:
		_guardar_danificado(PATH)
	# TUDO EXISTE E NADA SE LÊ: as cópias lentas ficam como estão nesta
	# sessão. Gravar por cima delas apagaria a última esperança de
	# recuperar o ranking (um erro de leitura passageiro, por exemplo).
	_E._seguro_bloqueado = melhor.empty() and algum_existe
	if not danificados.empty() or (origem != "" and origem != PATH):
		print("[ajustes] lidos de %s; ilegíveis: %s" % [origem, str(danificados)])
	return melhor

static func _ler(caminho: String) -> Dictionary:
	var arquivo = Compat.abrir(caminho, File.READ)
	if arquivo == null:
		return {}
	var texto = arquivo.get_as_text()
	arquivo.close()
	if texto.strip_edges().empty():
		return {}
	var lido = JSON.parse(texto)
	if lido.error != OK or not lido.result is Dictionary:
		return {}
	return lido.result

static func _guardar_danificado(caminho: String) -> void:
	var bytes = Compat.bytes_do_arquivo(caminho)
	var copia = Compat.abrir(PATH_DANIFICADO, File.WRITE)
	if copia == null:
		return
	copia.store_buffer(bytes)
	copia.close()

## De onde os ajustes vieram nesta ligada, em uma linha para a Central.
static func origem() -> String:
	var de = str(_E._origem)
	if de == PATH:
		return "ARQUIVO PRINCIPAL"
	elif de == PATH_TMP:
		return "RECUPERADO DA GRAVAÇÃO EM ANDAMENTO"
	elif de == PATH_BAK:
		return "RECUPERADO DA CÓPIA ANTERIOR"
	elif de == PATH_SEGURO or de == PATH_SEGURO_ANTERIOR:
		return "RECUPERADO DA CÓPIA DE SEGURANÇA"
	if _E._danificados.empty():
		return "NENHUM ARQUIVO — INSTALAÇÃO NOVA"
	return "ARQUIVOS DANIFICADOS — PADRÕES"

## Quando o arquivo principal estava estragado e outra cópia salvou o dia.
static func recuperou() -> bool:
	return str(_E._origem) != "" and str(_E._origem) != PATH

# ======================================================================
## GRAVAR NÃO PODE ACONTECER NO QUADRO DO PLACAR.
##
## `_fechar_rodada()` fecha o ranking, atualiza a estatística e GRAVA O
## ARQUIVO — tudo no mesmo quadro em que o número começa a subir na tela.
## Num PC com SSD isso passa despercebido. Na memória eMMC de um TV box,
## abrir, escrever e renomear são três chamadas de sistema que levam
## milissegundos de verdade, e elas caem exatamente no instante em que a
## tela mais precisa ser instantânea. É a descrição de "trava quando gera
## a pontuação".
##
## A montagem do texto continua na linha do jogo, e é de propósito: ela é
## barata (vinte linhas de ranking) e é o que congela o estado NAQUELE
## instante. O que vai para a linha de trabalho é só o disco.
##
## UMA GRAVAÇÃO PENDENTE DE CADA VEZ, e a última vence: um arquivo de
## ajustes não tem histórico, tem estado atual. Se três gravações forem
## pedidas enquanto uma está no ar, duas seriam escrita jogada fora — e
## disco desperdiçado é bateria e vida útil desperdiçadas num aparelho
## que fica ligado o dia inteiro.
# ======================================================================
static func save_data_async(data: Dictionary) -> void:
	_E._pendente = _texto(data)
	_bombear()

## Numera a gravação e monta o texto (na linha do jogo).
static func _texto(data: Dictionary) -> String:
	_E._n = int(_E._n) + 1
	data[CHAVE_N] = _E._n
	return JSON.print(data, "\t")

## A cópia lenta vai junto nesta gravação? Decide a linha do jogo.
static func _hora_do_seguro() -> bool:
	if _E._seguro_bloqueado:
		return false
	var agora = OS.get_ticks_msec()
	if int(_E._seguro_em) >= 0 and agora - int(_E._seguro_em) < SEGURO_A_CADA_MS:
		return false
	_E._seguro_em = agora
	return true

static func _bombear() -> void:
	if _E._pendente.empty():
		return
	if _E._tarefa != null:
		if not Compat.terminou(_E._tarefa):
			return
		Compat.esperar(_E._tarefa)
		_E._tarefa = null
	var texto = _E._pendente
	_E._pendente = ""
	var seguro = _hora_do_seguro()
	_E._tarefa = Compat.tarefa(load(CAMINHO_DO_SCRIPT), "_gravar", [texto, seguro])

## Chamado a cada quadro por quem grava, para a gravação pendente sair
## assim que a anterior terminar.
static func bombear() -> void:
	_bombear()

## Espera o disco antes de a máquina fechar. Sem isto, sair logo depois
## de mexer num ajuste poderia perder a última gravação.
static func encerrar() -> void:
	if _E._tarefa != null:
		Compat.esperar(_E._tarefa)
		_E._tarefa = null
	if not _E._pendente.empty():
		_gravar(_E._pendente, false)
		_E._pendente = ""

## Roda na linha de trabalho. Não toca em `_E`.
static func _gravar(texto: String, seguro: bool = false) -> void:
	if not _escrever_e_trocar(texto, PATH_TMP, PATH, PATH_BAK):
		return
	if seguro:
		_escrever_e_trocar(texto, PATH_SEGURO_TMP, PATH_SEGURO, PATH_SEGURO_ANTERIOR)

## Escreve `texto` no temporário, confere, passa o oficial para
## "anterior" e põe o temporário no lugar do oficial.
static func _escrever_e_trocar(texto: String, tmp_caminho: String, oficial: String, anterior: String) -> bool:
	var tmp = Compat.abrir(tmp_caminho, File.WRITE)
	if tmp == null:
		return false
	tmp.store_string(texto)
	tmp.flush()
	tmp.close()
	# CONFERE ANTES DE TROCAR: disco cheio ou escrita cortada deixariam um
	# temporário curto, e trocar o oficial por ele seria perder os dois.
	var conferido = Compat.abrir(tmp_caminho, File.READ)
	if conferido == null:
		return false
	var tamanho = conferido.get_len()
	conferido.close()
	if tamanho != texto.to_utf8().size():
		return false
	var g_tmp = ProjectSettings.globalize_path(tmp_caminho)
	var g_oficial = ProjectSettings.globalize_path(oficial)
	var g_anterior = ProjectSettings.globalize_path(anterior)
	if Compat.existe(oficial):
		# Windows não renomeia por cima de arquivo existente: abre a vaga.
		if Compat.existe(anterior):
			Compat.apagar(g_anterior)
		Compat.renomear(g_oficial, g_anterior)
	var err = Compat.renomear(g_tmp, g_oficial)
	if err != OK:
		Compat.apagar(g_oficial)
		err = Compat.renomear(g_tmp, g_oficial)
	return err == OK

## Gravação imediata (fora da linha de trabalho), com as mesmas gerações.
static func save_data(data: Dictionary) -> bool:
	encerrar()
	var texto = _texto(data)
	if not _escrever_e_trocar(texto, PATH_TMP, PATH, PATH_BAK):
		return false
	if _hora_do_seguro():
		_escrever_e_trocar(texto, PATH_SEGURO_TMP, PATH_SEGURO, PATH_SEGURO_ANTERIOR)
	return true
