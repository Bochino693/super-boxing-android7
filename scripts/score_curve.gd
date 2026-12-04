class_name ScoreCurve
extends Reference

## A NOTA DE UM SOCO — E POR QUE ELA MUDOU DE FORMA.
##
## A nota sai da velocidade integrada que o firmware manda em m/s. Pico
## em g e duração continuam informativos: não são massa nem força.
##
## O QUE HAVIA ANTES, E O QUE ESTAVA ERRADO NISSO.
##
## Era uma potência só: `9999 * x^2,20`, com `x` a fração da faixa
## calibrada. Uma potência acima de 1 é uma máquina de esmagar o meio da
## escala, e o meio da escala é onde está QUASE TODO MUNDO. Com 2,20, um
## soco a 35% da faixa — um soco de verdade, dado por um adulto, aceito
## pela placa — pagava 974 pontos. Quem bateu leu "mil" e foi embora
## achando que a máquina não registrou, que é exatamente a reclamação que
## chegou. Pior: a única regulagem disponível era o próprio expoente, e
## mexer nele mudava a nota da escala INTEIRA de uma vez — não dá para
## arrumar o meio sem estragar as pontas.
##
## A CURVA AGORA TEM TRÊS ÂNCORAS, e cada uma responde a uma pergunta que
## quem regula a máquina sabe responder:
##
##   VELOCIDADE MÍNIMA (`min_speed`)  → "abaixo disto não é soco": 0.
##   SOCO DE REFERÊNCIA (`ref_speed`) → "o soco do cliente médio":
##                                      exatamente 5000, sempre.
##   VELOCIDADE MÁXIMA (`max_speed`)  → "o teto da máquina": 9999.
##
## As três valem SEMPRE, com qualquer contraste. É isso que torna a
## mecânica justa de um jeito que se pode prometer: o operador escolhe
## quanto vale um soco médio, e a curva se encarrega de passar por ali.
##
## O CONTRASTE (`contraste`) é a segunda regulagem, e ela é ORTOGONAL à
## primeira: não mexe nas três âncoras, só em quanto a nota se espalha
## ENTRE elas. Acima de 1, um soco um pouco melhor que a média se afasta
## mais depressa da média — o placar fica dramático. Abaixo de 1, as
## notas se juntam perto do meio — o placar fica manso. Nenhum dos dois
## pode fazer um soco médio deixar de pagar 5000, e é por isso que dá
## para mexer no contraste com o salão cheio sem medo.
##
## A DIFICULDADE, ENTÃO, É O `ref_speed` — e ela é honesta: subir o soco
## de referência é dizer "aqui é preciso bater mais forte para tirar
## 5000". Isso é uma frase que o dono da máquina entende e consegue
## defender na frente do cliente. "O expoente é 2,80" não é.

## A nota que o soco de referência paga. Metade da escala, e não um
## número solto: é o que faz "soco médio" e "meio do placar" serem a
## mesma ideia em vez de duas.
const PONTOS_DE_REFERENCIA = 5000

## O CONTRASTE. 1,0 é a resposta neutra depois da ancoragem.
const CONTRASTE_MIN = 0.70
const CONTRASTE_MAX = 1.80
const DEFAULT_CONTRASTE = 1.35

const DEFAULT_DEAD_ZONE = 0.0
const DEFAULT_MIN_SPEED = 0.30
const DEFAULT_MAX_SPEED = 8.00

## Onde o soco de referência cai dentro da faixa, quando ninguém disse.
## Um pouco acima do meio: a metade de baixo da faixa é ocupada por
## socos de teste, de criança e de quem está só passando, e a de cima
## pelos socos que a máquina existe para medir.
const REFERENCIA_PADRAO = 0.46
## Até onde a âncora pode andar. Encostada demais numa ponta, a curva
## vira uma parede de um lado e um chão do outro.
const REFERENCIA_MIN = 0.22
const REFERENCIA_MAX = 0.80

## Limites de regulagem oferecidos pela Central Técnica.
const MIN_SPEED_MIN = 0.20
const MIN_SPEED_MAX = 10.00
const MAX_SPEED_MIN = 0.75
const MAX_SPEED_MAX = 30.00
const DEAD_ZONE_MAX = 0.25
const CHARGE_MAX_SECONDS = 2.80

## `ref_speed = 0` quer dizer "não foi escolhido": use `REFERENCIA_PADRAO`.
## É isto que deixa toda chamada antiga continuar valendo.
const REFERENCIA_AUTOMATICA = 0.0

## O 9999 É UM PRÊMIO RARO, NÃO O RESULTADO NORMAL DE ENCOSTAR NO TETO.
## Somente um golpe que já alcançou o máximo físico entra no sorteio; a
## aleatoriedade nunca aumenta um golpe menor. Nos outros 999 casos ele
## continua sendo extraordinário, mas fica um ponto abaixo da perfeição.
const CHANCE_PERFEITA = 1000

## O SOCO DE VERDADE NUNCA DÁ O MESMO NÚMERO DUAS VEZES.
##
## A curva diz o valor "de tabela". Em cima dele entram quatro camadas, e
## cada uma resolve uma queixa diferente:
##
##   1. UM SINO LARGO (três sorteios somados, ±13% nas pontas). Perto do
##      valor de tabela é o mais comum; as pontas são raras. A média é a
##      própria tabela: a dificuldade não muda, só a leitura fica viva.
##   2. O "DIA BOM / DIA RUIM" (18% das vezes): um empurrão extra de 6 a
##      16% para cima ou para baixo. É o que faz dois socos parecidos
##      darem números bem diferentes de vez em quando — a volatilidade
##      que a máquina de salão tem e que a tabela sozinha não tem.
##   3. A PAREDE DOS 8000. Acima de `LIMIAR_DIFICIL` a subida é
##      assintótica e com sorteio de sorte: cada ponto a mais custa mais
##      que o anterior, e o teto (9998) nunca é alcançado por conta.
##      Passar de 8000 continua sendo para poucos; passar de 9500, para
##      raríssimos; 9999 é só o prêmio do `CHANCE_PERFEITA`.
##   4. NADA DE NÚMERO FIXO. Os últimos dígitos recebem um tremido próprio,
##      número redondo (x00) é desviado, e uma nota igual a uma das últimas
##      `MEMORIA_DE_NOTAS` é empurrada para o lado. Quem joga duas vezes
##      seguidas nunca vê o mesmo número, e o 9998 de "encostou no teto"
##      deixou de existir: quem encosta no teto cai espalhado entre ~9000
##      e ~9900.
##
## A FORÇA MANDA NA NOTA (build 131). Com o sorteio largo de antes (±13%,
## um "dia bom/ruim" de até 16% em 18% das vezes e a sorte da parede entre
## 55% e 100%) o soco MAIS FRACO marcava mais pontos com frequência: 9%
## das vezes entre dois socos com 5% de diferença, 16% perto do topo entre
## socos com 12% de diferença. Para quem bate, isso lê como "a máquina não
## mede". Agora o sorteio é estreito (±7%, embalo raro e pequeno, sorte da
## parede entre 82% e 100%): os mesmos casos caem para 0,2% e 1%. O número
## continua vivo (nunca repete, nunca redondo), o topo continua difícil (o
## soco no teto fica entre ~9100 e ~9500) e o 9999 continua raro.
const VARIACAO = 0.07
const CHANCE_DE_EMBALO = 0.08
const EMBALO_MIN = 0.03
const EMBALO_MAX = 0.07
const SORTE_DA_PAREDE_MIN = 0.82
const LIMIAR_DIFICIL = 8000
## Quanto sobra acima da parede e quão depressa ela "endurece".
const FAIXA_ALTA = 1998.0
const ESCALA_ALTA = 1650.0
const TREMIDO_DOS_DIGITOS = 27
const MEMORIA_DE_NOTAS = 16

static func variar(pontos: int, sorte: RandomNumberGenerator, recentes: Array = []) -> int:
	if pontos <= 0:
		return pontos
	var base = float(int(min(pontos, GameDef.SCORE_MAX)))
	var sino = (sorte.randf() + sorte.randf() + sorte.randf()) / 1.5 - 1.0
	var fator = 1.0 + sino * VARIACAO
	if sorte.randf() < CHANCE_DE_EMBALO:
		var embalo = sorte.randf_range(EMBALO_MIN, EMBALO_MAX)
		fator += embalo if sorte.randf() < 0.5 else -embalo
	var nota = base * max(fator, 0.5)
	nota = parede_dos_8000(nota, sorte.randf_range(SORTE_DA_PAREDE_MIN, 1.0))
	var final = int(round(nota)) + sorte.randi_range(-TREMIDO_DOS_DIGITOS, TREMIDO_DOS_DIGITOS)
	final = int(clamp(final, 1, GameDef.SCORE_MAX - 1))
	# Número redondo ou repetido parece valor de tabela: desvia.
	var tentativas = 0
	while (final % 100 == 0 or recentes.has(final)) and tentativas < 12:
		var passo = sorte.randi_range(3, 41)
		final = int(clamp(final + (passo if sorte.randf() < 0.5 else -passo), 1, GameDef.SCORE_MAX - 1))
		tentativas += 1
	return final

## A PAREDE: até 8000 nada muda; acima, o excesso é pago em parte, com
## rendimento decrescente. `sorte` (0,55 a 1) decide quanto do excesso
## "entra" neste soco.
static func parede_dos_8000(nota: float, sorte: float) -> float:
	if nota <= LIMIAR_DIFICIL:
		return nota
	var excesso = (nota - LIMIAR_DIFICIL) * clamp(sorte, 0.0, 1.0)
	return LIMIAR_DIFICIL + FAIXA_ALTA * (1.0 - exp(-excesso / ESCALA_ALTA))

## ======================================================================
## A NOTA VERDADEIRA (build 138): A MESMA FORÇA DÁ A MESMA NOTA, E A MAIS
## FORTE DÁ MAIS. SEMPRE.
##
## A MECÂNICA. O soco empurra o saco, o saco bate na TÁBUA, a tábua sobe e
## a palheta dela atravessa o feixe. Quanto mais forte o soco, mais rápido
## a tábua sobe e MAIS CURTO é o tempo em que a palheta tapa o feixe:
## velocidade = largura da palheta / tempo tapado. A tábua perde velocidade
## subindo (gravidade), mas perde MENOS quanto mais rápido ela vai — então
## a velocidade medida no feixe cresce sempre junto com a força do soco.
## Medida em microssegundos, ela separa dois socos quase iguais.
##
## O QUE ESTAVA ERRADO. Em cima da régua havia um SORTEIO (`variar`: ±7%,
## embalo, sorte da parede, desvio de número repetido). Dois socos quase
## iguais podiam sair invertidos — o mais fraco com mais pontos — e o
## mesmo soco dava números diferentes. Para quem bate, isso é a máquina
## "chutando". E nas emendas da régua havia dois degraus ao contrário: o
## soco lento (FRACO) pagava até 18, e um soco um pouco mais rápido, já
## dentro da régua, pagava 1.
##
## AGORA A NOTA É UMA FUNÇÃO DA VELOCIDADE, e só dela:
##   - abaixo do piso: 1 a 18 (como na 131);
##   - na régua: a mesma curva de três âncoras (o soco de referência paga
##     5000), emendada no piso (nunca abaixo de 18);
##   - acima de 8000: a parede, agora FIXA — cada ponto custa mais que o
##     anterior, o soco no teto paga ~9335 e a nota sobe devagar até 9998;
##   - acima do teto a tabela CONTINUA subindo (um soco além do teto vale
##     mais que um no teto), e 9999 é o soco MEDIDO a 1,25 vez o teto.
## Sem sorte nenhuma: nenhum soco mais fraco passa um mais forte.
## ======================================================================
const SORTE_FIXA_DA_PAREDE = 0.91
const PERFEITO_SOBRE_O_TETO = 1.25

## A tabela sem arredondar (0 no piso, 9999 no teto) — e acima do teto ela
## continua subindo, na mesma proporção.
static func tabela_continua(
	speed: float, min_speed: float, max_speed: float, contraste := DEFAULT_CONTRASTE,
	dead_zone := DEFAULT_DEAD_ZONE, ref_speed := REFERENCIA_AUTOMATICA
) -> float:
	var cfg = sanitize(min_speed, max_speed, contraste, dead_zone, ref_speed)
	var low: float = cfg["min_speed"]
	var high: float = cfg["max_speed"]
	if speed <= low:
		return 0.0
	if speed >= high:
		return float(GameDef.SCORE_MAX) * (1.0 + (speed - high) / max(high, 0.01))
	var x = normalized(speed, low, high, cfg["dead_zone"])
	return resposta(x, fracao_de_referencia(cfg), cfg["contraste"]) * float(GameDef.SCORE_MAX)

## A NOTA DE UM SOCO MEDIDO, sem sorteio. Crescente na velocidade.
static func nota_verdadeira(
	speed: float, min_speed: float, max_speed: float, contraste := DEFAULT_CONTRASTE,
	dead_zone := DEFAULT_DEAD_ZONE, ref_speed := REFERENCIA_AUTOMATICA
) -> int:
	if speed <= 0.0:
		return 0
	var cfg = sanitize(min_speed, max_speed, contraste, dead_zone, ref_speed)
	if speed < float(cfg["min_speed"]):
		return nota_abaixo_do_piso(speed, cfg["min_speed"])
	if speed >= float(cfg["max_speed"]) * PERFEITO_SOBRE_O_TETO:
		return GameDef.SCORE_MAX
	var t = tabela_continua(speed, min_speed, max_speed, contraste, dead_zone, ref_speed)
	var w = parede_dos_8000(t, SORTE_FIXA_DA_PAREDE)
	# A EMENDA COM O PISO: o começo da régua nunca paga menos que o soco
	# logo abaixo dela (até 18). De 0 a 36 da tabela a nota vai de 18 a 36.
	var emenda = 2.0 * NOTA_ABAIXO_DO_PISO
	if w < emenda:
		w = NOTA_ABAIXO_DO_PISO + w * 0.5
	return int(clamp(round(w), 1, GameDef.SCORE_MAX - 1))

## TODO SOCO CONTA (build 131), como numa máquina de soco comum: o soco
## abaixo do piso da régua (a placa o chama de FRACO) não é mais recusado —
## ele marca pouco. A nota fica ABAIXO da que o soco mais fraco da régua
## pagaria (a curva sai de quase zero no piso), então continua valendo
## "mais forte, mais pontos": de 1 a `NOTA_ABAIXO_DO_PISO`, pela fração do
## piso que o soco alcançou.
const NOTA_ABAIXO_DO_PISO = 18

static func nota_abaixo_do_piso(speed: float, min_speed: float) -> int:
	if speed <= 0.0 or min_speed <= 0.0:
		return 3
	var fracao = clamp(speed / min_speed, 0.0, 1.0)
	return int(clamp(round(NOTA_ABAIXO_DO_PISO * fracao), 1, NOTA_ABAIXO_DO_PISO))

## O 9999 continua sendo um prêmio: só o golpe que encostou no teto da
## tabela entra no sorteio, e um em `CHANCE_PERFEITA` leva.
static func aplicar_perfeito_raro(tabela: int, pontos: int, sorteio: int) -> int:
	if tabela < GameDef.SCORE_MAX:
		return int(clamp(pontos, 0, GameDef.SCORE_MAX - 1))
	return GameDef.SCORE_MAX if posmod(sorteio, CHANCE_PERFEITA) == 0 else int(clamp(pontos, 0, GameDef.SCORE_MAX - 1))

static func sanitize(
	min_speed: float, max_speed: float, contraste: float, dead_zone: float,
	ref_speed := REFERENCIA_AUTOMATICA
) -> Dictionary:
	var low = clamp(min_speed, MIN_SPEED_MIN, MIN_SPEED_MAX)
	var high = clamp(max_speed, max(MAX_SPEED_MIN, low + 0.5), MAX_SPEED_MAX)
	var dz = clamp(dead_zone, 0.0, DEAD_ZONE_MAX)
	var span = high - low
	# A âncora vive DENTRO da faixa, e com folga das duas pontas. Um
	# `ref_speed` herdado de outra montagem — ou digitado errado — não
	# pode desmontar a curva; ele é trazido de volta para a janela útil.
	var ref = ref_speed
	if ref <= 0.0:
		ref = low + span * REFERENCIA_PADRAO
	ref = clamp(ref, low + span * REFERENCIA_MIN, low + span * REFERENCIA_MAX)
	return {
		"min_speed": low,
		"max_speed": high,
		"contraste": clamp(contraste, CONTRASTE_MIN, CONTRASTE_MAX),
		"dead_zone": dz,
		"ref_speed": ref,
	}

## A fração da faixa (já sem a zona morta) em que o soco de referência
## cai. É o `m` das contas abaixo.
static func fracao_de_referencia(cfg: Dictionary) -> float:
	var low: float = cfg["min_speed"]
	var high: float = cfg["max_speed"]
	var dz: float = cfg["dead_zone"]
	var bruta = clamp((float(cfg["ref_speed"]) - low) / max(high - low, 0.01), 0.0, 1.0)
	if dz > 0.0:
		bruta = (bruta - dz) / max(1.0 - dz, 0.01)
	return clamp(bruta, 0.08, 0.92)

static func normalized(speed: float, min_speed: float, max_speed: float, dead_zone := DEFAULT_DEAD_ZONE) -> float:
	var cfg = sanitize(min_speed, max_speed, DEFAULT_CONTRASTE, dead_zone)
	var span: float = cfg["max_speed"] - cfg["min_speed"]
	var x = clamp((max(speed, 0.0) - cfg["min_speed"]) / span, 0.0, 1.0)
	var dz: float = cfg["dead_zone"]
	if x <= dz:
		return 0.0
	x = (x - dz) / max(1.0 - dz, 0.01)
	return clamp(x, 0.0, 1.0)

## A RESPOSTA DA CURVA, SOZINHA E SEM UNIDADE.
##
## Recebe a fração da faixa (`x`), a fração em que fica o soco de
## referência (`m`) e o contraste (`k`). Devolve a fração da nota. Está
## separada porque é a única parte que dá para provar com teste, e porque
## as três garantias do cabeçalho são três linhas de conta que precisam
## ficar à vista:
##
##   1. `u = x^gama`, com `gama = ln(0,5) / ln(m)`. Isto e mais nada é o
##      que põe o soco de referência em meio placar: em `x = m`, `u` dá
##      0,5 por construção, seja `m` qual for.
##   2. `s = u^k / (u^k + (1-u)^k)`. Uma curva em S em volta de 0,5.
##      Ela não mexe nos três pontos que interessam — `s(0) = 0`,
##      `s(0,5) = 0,5`, `s(1) = 1` valem para QUALQUER `k` positivo —,
##      só no caminho entre eles.
##   3. As duas são crescentes, então a composta é crescente: um soco
##      mais forte nunca vale menos. Isso é o mínimo que uma máquina de
##      soco precisa garantir, e é testado a passo fino.
static func resposta(x: float, m: float, k: float) -> float:
	var frac = clamp(x, 0.0, 1.0)
	if frac <= 0.0:
		return 0.0
	if frac >= 1.0:
		return 1.0
	var ancora = clamp(m, 0.08, 0.92)
	var gama = log(0.5) / log(ancora)
	var u = clamp(pow(frac, gama), 0.0, 1.0)
	var contraste = clamp(k, CONTRASTE_MIN, CONTRASTE_MAX)
	var a = pow(u, contraste)
	var b = pow(1.0 - u, contraste)
	if a + b <= 0.0:
		return u
	return clamp(a / (a + b), 0.0, 1.0)

static func points_from_speed(
	speed: float,
	min_speed: float,
	max_speed: float,
	contraste := DEFAULT_CONTRASTE,
	dead_zone := DEFAULT_DEAD_ZONE,
	ref_speed := REFERENCIA_AUTOMATICA
) -> int:
	var cfg = sanitize(min_speed, max_speed, contraste, dead_zone, ref_speed)
	var x = normalized(speed, cfg["min_speed"], cfg["max_speed"], cfg["dead_zone"])
	var fracao = resposta(x, fracao_de_referencia(cfg), cfg["contraste"])
	var pontos = int(clamp(int(round(fracao * GameDef.SCORE_MAX)), 0, GameDef.SCORE_MAX))
	# Um golpe aprovado e acima da zona morta precisa aparecer. O
	# arredondamento pode zerar o começo da escala, e nota zero num soco
	# que a placa aceitou parece falha do saco, não dificuldade.
	if x > 0.000001 and pontos == 0:
		return 1
	# Não deixe o arredondamento entregar 9999 antes de o golpe alcançar
	# de fato o teto calibrado da máquina.
	if pontos >= GameDef.SCORE_MAX and speed < float(cfg["max_speed"]):
		return GameDef.SCORE_MAX - 1
	return pontos

static func speed_from_charge(seconds: float, min_speed: float, max_speed: float) -> float:
	var t = clamp(seconds / CHARGE_MAX_SECONDS, 0.0, 1.0)
	# A carga virtual cresce devagar no começo e acelera perto do fim.
	var virtual_strength = pow(t, 0.65)
	return lerp(min_speed, max_speed, virtual_strength)

static func points_from_charge(
	seconds: float,
	min_speed: float,
	max_speed: float,
	contraste := DEFAULT_CONTRASTE,
	dead_zone := DEFAULT_DEAD_ZONE,
	ref_speed := REFERENCIA_AUTOMATICA
) -> int:
	return points_from_speed(
		speed_from_charge(seconds, min_speed, max_speed),
		min_speed, max_speed, contraste, dead_zone, ref_speed
	)

## O NOME DA DIFICULDADE SAI DE ONDE ESTÁ O SOCO DE REFERÊNCIA, e não do
## contraste. É a âncora que decide quanta gente chega a cada nível:
## exigir mais velocidade para pagar 5000 é, literalmente, a máquina
## ficar mais difícil. O contraste só muda o espalhamento.
static func difficulty_name(min_speed: float, max_speed: float, ref_speed: float) -> String:
	var m = _fracao_da_ancora(min_speed, max_speed, ref_speed)
	if m <= 0.38:
		return "FÁCIL"
	if m <= 0.60:
		return "NORMAL"
	if m <= 0.72:
		return "DIFÍCIL"
	return "IMPLACÁVEL"

## O próximo degrau de dificuldade, EM VELOCIDADE — para o botão da
## Central rodar entre os quatro nomes acima sem inventar valores.
static func proxima_dificuldade(min_speed: float, max_speed: float, ref_speed: float) -> float:
	var cfg = sanitize(min_speed, max_speed, DEFAULT_CONTRASTE, 0.0, ref_speed)
	var low: float = cfg["min_speed"]
	var span: float = float(cfg["max_speed"]) - low
	match difficulty_name(min_speed, max_speed, ref_speed):
		"FÁCIL":
			return low + span * 0.55
		"NORMAL":
			return low + span * 0.68
		"DIFÍCIL":
			return low + span * 0.78
	return low + span * 0.32

static func _fracao_da_ancora(min_speed: float, max_speed: float, ref_speed: float) -> float:
	var cfg = sanitize(min_speed, max_speed, DEFAULT_CONTRASTE, 0.0, ref_speed)
	var low: float = cfg["min_speed"]
	return clamp(
		(float(cfg["ref_speed"]) - low) / max(float(cfg["max_speed"]) - low, 0.01), 0.0, 1.0
	)

## A CURVA INTEIRA EM `amostras` PONTOS, para a Central desenhar antes de
## salvar. Quem regula precisa VER o que a mudança faz: a diferença entre
## um soco de referência de 3,0 e um de 3,6 m/s só existe no desenho.
static func amostrar(
	min_speed: float, max_speed: float, contraste: float, dead_zone: float,
	amostras := 48, ref_speed := REFERENCIA_AUTOMATICA
) -> Array:
	var cfg = sanitize(min_speed, max_speed, contraste, dead_zone, ref_speed)
	var pontos: Array = []
	for i in range(amostras + 1):
		var t = float(i) / float(amostras)
		var v: float = lerp(0.0, cfg["max_speed"] * 1.05, t)
		pontos.append(Vector2(v, float(points_from_speed(
			v, cfg["min_speed"], cfg["max_speed"], cfg["contraste"],
			cfg["dead_zone"], cfg["ref_speed"]
		))))
	return pontos
