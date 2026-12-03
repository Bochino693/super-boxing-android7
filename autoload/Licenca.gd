extends Node

## ========================================================================
## ATIVADOR / LICENÇA DO JOGO — 100% OFFLINE  (Lazer & Sport)
## ========================================================================
## O jogo não fala com a internet NUNCA. Ele já vem com o SERIAL daquela
## máquina embutido (na verdade o HASH do serial — o serial em si não fica no
## APK) e protegido pela criptografia do PCK. No 1º boot o operador digita o
## serial; o jogo confere LOCALMENTE e libera. Depois disso, liga e roda
## sozinho, sem wifi, para sempre.
##
## TRAVAS (no modo offline):
##   1) Criptografia do PCK: impede abrir o APK e ler o serial/o código.
##   2) Só abre com o serial certo (a "senha" daquela máquina).
##   3) Depois de ativado, fica amarrado a ESTE aparelho (se copiarem o APK
##      para outra TV Box, ela pede o serial de novo).
##
## COMO O SERIAL ENTRA: o arquivo res://licenca_local.gd. No repositório ele
## vem como um EXEMPLO (placeholder). Antes de montar o APK, rode
## tools\preparar_licenca.ps1 -Serial <senha-da-máquina> — ele grava o hash
## do serial ali e liga a criptografia. Sem isso, o jogo trava avisando que
## está mal configurado (nunca sai um APK jogável sem proteção).
##
## No EDITOR (desenvolvimento) o ativador não trava, pra você poder testar.
##
## Não mexe em cena nenhuma: põe uma CORTINA (CanvasLayer) por cima e pausa o
## jogo. Se existir um Guardião, ele roda em modo PROCESS e continua.

const JOGO := "Super Boxing"
const ARQUIVO := "user://licenca.cfg"
const EMBUTIDO := "res://licenca_local.gd"

# ---- Estado ------------------------------------------------------------

var _hash_serial := ""   # hash do serial certo (vem do APK)
var _salt := ""          # tempero do hash (vem do APK)
var _config_ok := false

var _cortina : CanvasLayer = null
var _titulo : Label = null
var _msg : Label = null
var _linha : LineEdit = null
var _status : Label = null
var _botao : Button = null
var _fonte_base = null


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS

	# Rodando dentro do editor (desenvolvimento): não trava nada.
	if OS.has_feature("editor"):
		return

	_carregar_fonte_base()

	# Enquanto a cortina está de pé, o jogo por baixo fica pausado.
	get_tree().paused = true
	_montar_cortina()

	_carregar_embutido()
	if not _config_ok:
		_mostrar_config()
		return

	# Já ativado nesta máquina antes? Confere o comprovante local e libera.
	if _comprovante_vale():
		_liberar()
	else:
		_mostrar_ativacao()


# ---- Serial embutido (gerado na hora de montar o APK) ------------------

func _carregar_embutido() -> void:
	var script = load(EMBUTIDO) if ResourceLoader.exists(EMBUTIDO) else null
	if script == null:
		# fallback: em alguns exports o exists() do .gd não acha o .gdc
		script = load(EMBUTIDO)
	if script == null:
		_config_ok = false
		return
	var obj = script.new()
	# O licenca_local.gd (gerado pelo preparar_licenca.ps1) expõe hash_serial() e salt().
	if not (obj.has_method("hash_serial") and obj.has_method("salt")):
		_config_ok = false
		return
	_hash_serial = str(obj.hash_serial())
	_salt = str(obj.salt())
	# "COLE_" marca um arquivo de exemplo não preenchido.
	_config_ok = _hash_serial != "" and _salt != "" and _hash_serial.find("COLE_") == -1


# ---- Conferência do serial (offline) -----------------------------------

func _normaliza(serial: String) -> String:
	# Aceita digitado com/sem traços e espaços, maiúscula ou minúscula.
	return serial.strip_edges().to_upper().replace("-", "").replace(" ", "")

func _hash_de(serial: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((_salt + ":" + _normaliza(serial)).to_utf8())
	return ctx.finish().hex_encode()

func _serial_confere(serial: String) -> bool:
	if not _config_ok:
		return false
	# comparação simples; os dois lados são hashes de tamanho fixo
	return _hash_de(serial) == _hash_serial


# ---- Comprovante local (amarra ao aparelho; não pede serial todo dia) --

func _prova(device: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((device + "|" + _hash_serial + "|" + _salt).to_utf8())
	return ctx.finish().hex_encode()

func _guardiao():
	return get_node_or_null("/root/Guardiao")

func _gravar_comprovante() -> void:
	var cfg := ConfigFile.new()
	var device := OS.get_unique_id()
	cfg.set_value("lic", "device", device)
	cfg.set_value("lic", "prova", _prova(device))
	var g = _guardiao()
	if g and g.has_method("gravar_seguro"):
		g.gravar_seguro(cfg, ARQUIVO)
	else:
		cfg.save(ARQUIVO)

func _comprovante_vale() -> bool:
	var cfg := ConfigFile.new()
	var g = _guardiao()
	var ok := ERR_FILE_CANT_OPEN
	if g and g.has_method("carregar_seguro"):
		ok = g.carregar_seguro(cfg, ARQUIVO)
	else:
		ok = cfg.load(ARQUIVO)
	if ok != OK:
		return false
	var device := OS.get_unique_id()
	if str(cfg.get_value("lic", "device", "")) != device:
		return false
	return str(cfg.get_value("lic", "prova", "")) == _prova(device)


# ---- Liberar / telas ---------------------------------------------------

func _liberar() -> void:
	if _cortina:
		_cortina.visible = false
	get_tree().paused = false

func _mostrar_ativacao() -> void:
	get_tree().paused = true
	_titulo.text = "ATIVAÇÃO"
	_msg.text = "Digite o serial desta máquina para liberar o jogo."
	_linha.visible = true
	_botao.visible = true
	_botao.disabled = false
	_set_status("")
	_cortina.visible = true
	_linha.grab_focus()

func _mostrar_config() -> void:
	get_tree().paused = true
	_titulo.text = "APP MAL CONFIGURADO"
	_msg.text = "Este APK foi montado sem o serial embutido. Rode tools\\preparar_licenca.ps1 com o serial da máquina e monte de novo."
	_linha.visible = false
	_botao.visible = false
	_set_status("")
	_cortina.visible = true


func _ao_ativar() -> void:
	var s := _linha.text
	if _normaliza(s).length() < 4:
		_set_status("Digite o serial completo.")
		return
	_botao.disabled = true
	if _serial_confere(s):
		_gravar_comprovante()
		_liberar()
	else:
		_set_status("Serial errado. Confira o número e tente de novo.")
		_botao.disabled = false
		_linha.grab_focus()

func _ao_enter(_txt: String) -> void:
	_ao_ativar()


# ---- Cortina (tela montada por código, sem .tscn) ---------------------

func _montar_cortina() -> void:
	_cortina = CanvasLayer.new()
	_cortina.layer = 200  # acima de tudo
	add_child(_cortina)

	var fundo := ColorRect.new()
	fundo.color = Color(0.03, 0.04, 0.07, 1)
	fundo.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	fundo.mouse_filter = Control.MOUSE_FILTER_STOP
	_cortina.add_child(fundo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	_cortina.add_child(centro)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGN_CENTER
	vb.set("custom_constants/separation", 26)
	centro.add_child(vb)

	_titulo = _novo_label("", 64, Color(1, 0.82, 0.25))
	_titulo.align = Label.ALIGN_CENTER
	vb.add_child(_titulo)

	_msg = _novo_label("", 34, Color(0.92, 0.94, 1))
	_msg.align = Label.ALIGN_CENTER
	_msg.autowrap = true
	_msg.rect_min_size = Vector2(900, 0)
	vb.add_child(_msg)

	_linha = LineEdit.new()
	_linha.max_length = 19
	_linha.align = LineEdit.ALIGN_CENTER
	_linha.placeholder_text = "XXXX-XXXX-XXXX-XXXX"
	_linha.rect_min_size = Vector2(560, 84)
	_aplicar_fonte(_linha, 44)
	_linha.connect("text_entered", self, "_ao_enter")
	vb.add_child(_linha)

	_botao = Button.new()
	_botao.text = "ATIVAR"
	_botao.rect_min_size = Vector2(420, 86)
	_aplicar_fonte(_botao, 40)
	_botao.connect("pressed", self, "_ao_ativar")
	vb.add_child(_botao)

	_status = _novo_label("", 28, Color(1, 0.6, 0.55))
	_status.align = Label.ALIGN_CENTER
	_status.autowrap = true
	_status.rect_min_size = Vector2(900, 0)
	vb.add_child(_status)


# ---- Fonte / helpers de UI --------------------------------------------

func _carregar_fonte_base() -> void:
	for caminho in ["res://fonts/padrao_g3.tres", "res://assets/fonts/padrao.tres"]:
		if ResourceLoader.exists(caminho):
			_fonte_base = load(caminho)
			return

func _fonte(tam: int):
	if _fonte_base == null:
		return null
	if _fonte_base is DynamicFont:
		var f : DynamicFont = _fonte_base.duplicate()
		f.size = tam
		return f
	return _fonte_base

func _aplicar_fonte(no: Control, tam: int) -> void:
	var f = _fonte(tam)
	if f != null:
		no.add_font_override("font", f)

func _novo_label(txt: String, tam: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = txt
	_aplicar_fonte(l, tam)
	l.add_color_override("font_color", cor)
	return l

func _set_status(txt: String) -> void:
	if _status:
		_status.text = txt
