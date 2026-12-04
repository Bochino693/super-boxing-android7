extends Control

## Formas juntadas numa chamada só (ver `scripts/lote.gd`).
const Lote = preload("res://scripts/lote.gd")
## Placas, pílulas e anéis por textura (ver `scripts/formas.gd`).
const Formas = preload("res://scripts/formas.gd")

## Punch Challenge — a máquina de soco da Lazer & Sport.
##
## TELA EM PÉ, 1080 × 1920, LIDA EM BANDAS. Quem joga está a dois ou três
## metros do gabinete e olha para cima. A tela é dividida em faixas
## horizontais fixas (`BANDA_*`), e cada coisa desenhada mora dentro da
## sua: cabeçalho, alvo do soco, leitura (número e veredito),
## cartões e rodapé. Enquanto tudo respeitar a sua banda, nada se
## sobrepõe — que é a diferença entre um placar que se lê de longe e um
## amontoado de texto por cima de texto.
##
## O nó raiz desenha textos, placar e a Central Técnica; o cenário vivo
## fica nos filhos: `PunchBackground` (fundo), `LedFrame` (moldura de LEDs) e
## `AudioBank` (sons). O que voa — confete, faísca, estilhaço — mora em
## `fx.gd`.
##
## O CAMINHO DE QUEM JOGA:
##
##   ABERTURA → (START) → 3, 2, 1 → SENSOR ARMADO → IMPACTO → RESULTADO
##
## O soco só existe de um jeito: o MPU-6050 do alvo manda HIT pela
## serial (protocolo V2, ver docs/PROTOCOLO_SERIAL.md). Não há tecla
## nem simulação de bancada — só o sensor de verdade marca ponto.

const TELA = Vector2(1080.0, 1920.0)
const ArcadeStage = preload("res://scripts/presentation/arcade_stage.gd")
const CaixaPreta = preload("res://scripts/caixa_preta.gd")
const TelaGirada = preload("res://scripts/tela_girada.gd")

# ======================================================================
# AS BANDAS DA TELA
# ======================================================================
## Cabeçalho: marca do jogo e modo de operação.
const BANDA_TOPO = 150.0
## Alvo do soco: de onde saem ondas, faíscas e clarão.
const PALCO_TOPO = 162.0
const PALCO_BASE = 1032.0
## O MEDALHÃO: o visor da máquina. Uma máquina de fliperama tem UM
## painel de placar, e é ele que a pessoa olha em todo momento do jogo —
## na contagem, na carga, no impacto e no resultado. Por isso o medalhão
## não é "a tela do resultado": é o visor, e cada estado só troca o que
## está escrito dentro dele.
const MEDALHAO_CENTRO = Vector2(540.0, 1245.0)
const MEDALHAO_RAIO = 186.0
## Leitura: o veredito e o convite, embaixo do visor.
const LEITURA_TOPO = 1450.0
const LEITURA_BASE = 1600.0
## Cartões de recorde/partidas/créditos.
const CARTOES_Y = 1622.0
const CARTOES_ALTURA = 122.0
## Rodapé: assinatura da casa e, só na bancada, as teclas de teste.
const RODAPE_Y = 1876.0
## Margem lateral livre de moldura de LED.
const MARGEM = 60.0
## O ALVO NA TELA. É o centro do visor — o mesmo lugar em que o farol
## chama o soco e em que o número nasce logo depois.
## O CENTRO DO QUADRO DA ARENA, e é ele que manda no espetáculo inteiro:
## é aqui que o zoom do impacto cresce, é daqui que as faíscas saem, é
## nisto que o farol mira. Nesta versão o alvo não é mais um desenho no
## meio do vazio — é o lutador dentro da moldura, e por isso o ponto saiu
## de 930 para o centro de `ArenaQuadro.TELA`. Mexer num sem mexer no
## outro faria as faíscas do soco explodirem ao lado de quem apanhou.
const ALVO_DO_SOCO := Vector2(540.0, 900.0)
const LARGURA_UTIL = TELA.x - MARGEM * 2.0

## As cores que voam. Saem da paleta porque confete branco, que num
## fundo preto era o mais vistoso, é justamente o que some num fundo claro.
const CORES_FESTA = Paleta.FESTA

## Quantas marcas a máquina guarda.
const RANKING_TAMANHO = 20

# ======================================================================
# A CENTRAL TÉCNICA, DESCRITA UMA VEZ SÓ
# ======================================================================
## A CENTRAL TEM PÁGINAS.
##
## Ela cabia numa tela só enquanto tinha modo, faixas e sensor. Com o
## mapeamento dos botões do gabinete, a calibração, a câmera e a mesa de
## som, passou a caber empilhando coisa por cima de coisa — e uma tela de
## configuração com controle escondido atrás de outro é onde o técnico
## clica errado e some com a regulagem da casa.
##
## Quatro páginas, cada uma com um assunto: como a máquina opera, como
## ela mede o golpe, o que ela vê e ouve, e o que ela guardou.
## A PÁGINA DO MOTOR ENTRA POR ÚLTIMO, DE PROPÓSITO.
##
## `PAGINA_DO_CONTROLE` guarda o número da página de cada botão. Uma aba
## nova no MEIO renumeraria todas as de baixo, e um botão que acredita
## estar em outra página responde a clique sem estar desenhado — a pior
## espécie de defeito, porque só aparece na mão de quem estiver usando.
const PAGINAS = ["OPERAÇÃO", "GOLPE", "CÂMERA E SOM", "DADOS", "SACO"]

## Os retângulos dos botões NÃO são escritos à mão. Um par de − / + com o
## valor no meio é um "passo" (`_passo`), e é ele que decide onde ficam
## os dois botões e onde sobra espaço para o número. Foi um número
## escrito por cima de um botão que motivou isso: com a conta num lugar
## só, o texto não tem como invadir a área de clique.
const LADO_BOTAO = 64.0
## Passos: chave -> retângulo total (botões nas pontas, valor no meio).
## NENHUM RETÂNGULO PODE ENCOSTAR NO OUTRO **DENTRO DA MESMA PÁGINA**.
const PASSOS = {
	"vmin": Rect2(110, 404, 400, LADO_BOTAO),
	"vmax": Rect2(570, 404, 400, LADO_BOTAO),
	# O SOCO DE REFERÊNCIA FICA LOGO ABAIXO DO PISO E DO TETO: ele é a
	# terceira âncora da mesma escala, e lê-lo longe das outras duas era
	# o que fazia a dificuldade parecer um ajuste à parte em vez do meio
	# da régua que ela é.
	"referencia": Rect2(110, 526, 400, 58),
	"curva": Rect2(570, 526, 400, 58),
	"porta": Rect2(110, 1470, 400, LADO_BOTAO),
	"raio": Rect2(110, 1566, 400, LADO_BOTAO),
	"vol_musica": Rect2(110, 1586, 400, LADO_BOTAO),
	"vol_efeitos": Rect2(570, 1586, 400, LADO_BOTAO),
	# --- página SACO
	"curso_motor": Rect2(110, 700, 250, LADO_BOTAO),
	"sobe_motor": Rect2(415, 700, 250, LADO_BOTAO),
	"pausa_motor": Rect2(720, 700, 250, LADO_BOTAO),
	# A VELOCIDADE fica na última seção da página SACO (SACO_VEL_Y + 110).
	"vel_sobe": Rect2(110, 1736, 400, LADO_BOTAO),
	"vel_desce": Rect2(570, 1736, 400, LADO_BOTAO),
}
## Botões simples: chave -> retângulo.
## AS TRÊS MOLDURAS DA PÁGINA DADOS, EM UM LUGAR SÓ.
##
## Os retângulos dos botões são `const` e as molduras são desenhadas a
## cada quadro: sem uma âncora comum, mover uma seção deixava os botões
## dela para trás — foi assim que o RITMO passou a desenhar as linhas
## acima da própria moldura.
## As mesmas âncoras para a página SACO. O botão TENTAR DE NOVO já
## nasceu 246 px acima da moldura a que pertence, por cima da linha que
## diz onde o saco está — o mesmo defeito, no mesmo dia.
const SACO_ESTADO_Y = 1120.0
const SACO_ESTADO_H = 304.0
const SACO_SOCORRO_Y = SACO_ESTADO_Y + SACO_ESTADO_H + 24.0
## A seção da VELOCIDADE vem logo depois do socorro (176 de altura + 24).
## Os passos "vel_sobe"/"vel_desce" em PASSOS ficam em SACO_VEL_Y + 110.
const SACO_VEL_Y = SACO_SOCORRO_Y + 200.0

## O RANKING NA PRIMEIRA PÁGINA (build 135): o ZERAR RANKING morava só no
## fim da página DADOS, rolando, no meio do APAGAR — o operador abria as
## CONFIGURAÇÕES e não achava. Agora ele fica na OPERAÇÃO, logo embaixo do
## SALDO, à vista sem rolar. Faz o mesmo que o "RANKING + FOTOS" da DADOS
## (mesma confirmação, mesma faxina das fotos), que continua lá.
const RANKING_OP_Y = 1320.0
const RANKING_OP_H = 170.0

## A seção "ABRIR O JOGO AO LIGAR A TV", embaixo do RANKING (página OPERAÇÃO).
const INICIO_TV_Y = RANKING_OP_Y + RANKING_OP_H + 20.0

## A seção dos STARTS (build 129) entra logo embaixo dos MELHORES DA CASA
## e empurra as outras três 230 px para baixo (a página rola).
const DADOS_STARTS_Y = 590.0
const DADOS_DIAG_Y = 830.0
const DADOS_RITMO_Y = 1424.0
## O RITMO tem até SEIS linhas (a dos custos da luta só aparece depois da
## primeira luta); a moldura e o botão EFEITOS contavam quatro, e o botão
## tapava a linha da arena 3D. Agora a conta é de seis.
const DADOS_APAGAR_Y = DADOS_RITMO_Y + 362.0

const BOTOES_SIMPLES = {
	"fechar": Rect2(920, 140, 68, 64),
	# --- página OPERAÇÃO
	"modo_livre": Rect2(110, 406, 400, 68),
	"modo_ficha": Rect2(570, 406, 400, 68),
	"mapear_start": Rect2(110, 620, 400, 68),
	"mapear_credito": Rect2(570, 620, 400, 68),
	# O ZERAR RANKING À VISTA (build 135): ver `_central_ranking_operacao`.
	"zerar_ranking_op": Rect2(570, RANKING_OP_Y + 70.0, 400, 64),
	# A TV BOX ABRE O JOGO SOZINHA (build 129): ver `_central_inicio_da_tv`.
	"inicio_tv": Rect2(110, INICIO_TV_Y + 226.0, 400, 60),
	"sair_tv": Rect2(570, INICIO_TV_Y + 226.0, 400, 60),
	# --- página GOLPE
	# OS TRÊS BOTÕES QUE REGULAM A MÁQUINA EM UM SOCO.
	#
	# O assistente pede dez golpes e quatro passos. Ele continua sendo o
	# jeito certo de calibrar do zero, mas não é o que se quer com a fila
	# esperando e a máquina pagando mil pontos para todo mundo: aí se quer
	# bater UMA vez e dizer "este é o máximo". É isso, e é imediato.
	"usar_min": Rect2(110, 708, 275, 56),
	"usar_ref": Rect2(402, 708, 276, 56),
	"usar_max": Rect2(695, 708, 275, 56),
	"auto_escala": Rect2(110, 876, 400, 60),
	"esquecer_escala": Rect2(570, 876, 400, 60),
	"calibrar": Rect2(300, 1302, 480, 56),
	"eixo": Rect2(620, 1470, 280, LADO_BOTAO),
	"enviar_config": Rect2(110, 1782, 400, 56),
	"testar": Rect2(570, 1782, 400, 56),
	# --- página CÂMERA
	"camera": Rect2(110, 410, 260, 60),
	"trocar_camera": Rect2(390, 410, 260, 60),
	"foto_teste": Rect2(670, 410, 300, 60),
	# Três na mesma linha: a exigência da câmera nasceu aqui e não cabia
	# numa faixa nova sem empurrar a prévia para cima do diagnóstico.
	"espelhar_camera": Rect2(110, 484, 280, 56),
	"sondar_camera": Rect2(400, 484, 280, 56),
	"camera_obrigatoria": Rect2(690, 484, 280, 56),
	"diagnosticar": Rect2(110, 920, 400, 56),
	"instalar_camera": Rect2(570, 920, 400, 56),
	"testar_som": Rect2(300, 1698, 480, 60),
	# --- página DADOS
	"zerar_starts": Rect2(690, DADOS_STARTS_Y + 81.0, 280, 64),
	"zerar": Rect2(110, DADOS_APAGAR_Y + 70.0, 207, 60),
	"zerar_stats": Rect2(327, DADOS_APAGAR_Y + 70.0, 207, 60),
	"zerar_ranking": Rect2(544, DADOS_APAGAR_Y + 70.0, 207, 60),
	"reconectar": Rect2(761, DADOS_APAGAR_Y + 70.0, 209, 60),
	"teto_efeitos": Rect2(110, DADOS_RITMO_Y + 268.0, 400, 56),
	# --- página SACO
	"motor_ligado": Rect2(110, 400, 204, 64),
	"motor_zerar": Rect2(328, 400, 204, 64),
	"motor_ajuste_sobe": Rect2(546, 400, 204, 64),
	"motor_ajuste_desce": Rect2(764, 400, 206, 64),
	"motor_desce": Rect2(110, 950, 204, 64),
	"motor_sobe": Rect2(328, 950, 204, 64),
	"motor_teste": Rect2(546, 950, 204, 64),
	"motor_para": Rect2(764, 950, 206, 64),
	"motor_destrava": Rect2(110, SACO_SOCORRO_Y + 66.0, 400, 60),
	# --- sempre visíveis
	"padroes": Rect2(110, 1782, 400, 68),
	"salvar": Rect2(570, 1782, 400, 68),
}
## Em que página cada controle vive. `-1` quer dizer "em todas".
##
## Sem esta tabela, um clique numa página acertaria o botão de outra —
## os retângulos continuam existindo mesmo quando não estão desenhados, e
## um botão invisível que responde é a pior espécie de defeito.
const PAGINA_DO_CONTROLE = {
	"fechar": -1, "padroes": -1, "salvar": -1,
	"modo_livre": 0, "modo_ficha": 0, "mapear_start": 0, "mapear_credito": 0,
	"inicio_tv": 0, "sair_tv": 0, "zerar_ranking_op": 0,
	"vmin": 1, "vmax": 1, "referencia": 1, "curva": 1,
	"usar_min": 1, "usar_ref": 1, "usar_max": 1, "auto_escala": 1,
	"esquecer_escala": 1,
	"porta": 1, "eixo": 1, "raio": 1, "enviar_config": 1, "testar": 1,
	"calibrar": 1,
	"camera": 2, "trocar_camera": 2, "foto_teste": 2,
	"espelhar_camera": 2, "sondar_camera": 2, "instalar_camera": 2, "diagnosticar": 2,
	"camera_obrigatoria": 2,
	"vol_musica": 2, "vol_efeitos": 2, "testar_som": 2,
	"zerar_starts": 3,
	"zerar": 3, "zerar_stats": 3, "zerar_ranking": 3, "reconectar": 3,
	"teto_efeitos": 3,
	"motor_ligado": 4, "motor_zerar": 4, "motor_ajuste_sobe": 4, "motor_ajuste_desce": 4,
	"curso_motor": 4, "sobe_motor": 4, "pausa_motor": 4,
	"vel_sobe": 4, "vel_desce": 4,
	"motor_desce": 4, "motor_sobe": 4, "motor_para": 4, "motor_destrava": 4,
	"motor_teste": 4,
}
## As abas, no topo da caixa.
const ABA_LARGURA = 184.0
const ABA_RECT = Rect2(80, 250, 920, 62)

var state: int = GameDef.State.IDLE
var central_aberta = false
## SEGURAR OK NA ABERTURA ABRE A CENTRAL. Um toque não faz nada; seis
## segundos segurando mostram a contagem e entram nas configurações.
## Soltar antes cancela. Assim o controle remoto basta para o técnico, e
## ninguém entra na Central sem querer.
const SEGURAR_OK_S = 6.0
const TECLAS_OK = [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
var _ok_segurado = -1.0
## MODO LIVRE DE FÁBRICA (build 111): a máquina joga sem ficha até o
## operador escolher 1 FICHA na Central.
var game_mode = "free"
var credits = 0
var plays = 0
## QUANTAS PARTIDAS A MÁQUINA COMEÇOU, POR MODO (build 129). Cada START que
## virou partida conta uma vez — no modo FICHA, é a ficha descontada.
## Ficam gravados (sobrevivem a desligar a máquina) e só zeram pelo botão
## ZERAR STARTS da página DADOS, que anota a data do recomeço.
var starts_livre = 0
var starts_ficha = 0
var starts_desde = ""
## Grava a contagem pouco depois do START, já com a cortina aberta: no
## quadro do START o jogo está ligando a arena (ver `_contar_start`).
var _gravar_starts_em = -1.0
## AS CINCO MELHORES MARCAS, em ordem decrescente.
##
## Guardar cinco em vez de uma só não é enfeite: com um recorde único,
## quem não bate o recorde não ganha nada, e o recorde de uma máquina
## movimentada fica inalcançável em uma semana. Com uma lista, entrar em
## quinto ainda é entrar — e é essa pequena vitória que faz a pessoa
## pagar a segunda ficha.
var ranking: Array = []
## Faixa de velocidade (m/s) que vira pontos no placar.
var hit_min_speed = ScoreCurve.DEFAULT_MIN_SPEED
var hit_max_speed = ScoreCurve.DEFAULT_MAX_SPEED
## O SOCO DE REFERÊNCIA — o botão de dificuldade da casa.
##
## É a velocidade que paga exatamente 5000 pontos, metade do placar. Os
## oito níveis têm faixas FIXAS, então é aqui — e só aqui — que se decide
## quanta gente chega a cada um deles. Subir este número é dizer "aqui
## tem de bater mais forte para tirar meio placar", que é uma frase
## defensável na frente do cliente; o expoente que ocupava este lugar
## não era. Ver `ScoreCurve`.
var score_ref_speed = ScoreCurve.REFERENCIA_AUTOMATICA
## Quanto a nota se espalha ENTRE as três âncoras. Não mexe em nenhuma
## delas: um soco de referência paga 5000 com qualquer contraste.
var score_contraste = ScoreCurve.DEFAULT_CONTRASTE
var score_dead_zone = ScoreCurve.DEFAULT_DEAD_ZONE
## A RÉGUA QUE A MÁQUINA APRENDE SOZINHA. Ver `AutoEscala` — é a resposta
## ao "não consigo passar de mil", e a razão de a faixa de fábrica ter
## deixado de ser um palpite que precisa estar certo.
var auto_escala = AutoEscala.new()
## A última velocidade aceita, em m/s. Fica à vista na Central: sem ela,
## quem opera não tem como saber se o problema é o soco ou a régua.
var ultima_velocidade = 0.0
var ultima_nota = 0
## Configuração enviada ao firmware (CONFIG,eixo,raio,vmin,pulso_ms).
var sensor_eixo = "A"
var sensor_raio = 0.020
## O PISO QUE O JOGO MANDA À PLACA É O MESMO PISO DA PONTUAÇÃO.
##
## Estava 0,8 aqui contra 0,30 no `ScoreCurve.DEFAULT_MIN_SPEED`, e a
## diferença não era cosmética: o jogo manda este número à placa no
## `CONFIG`, e a placa DESCARTA tudo abaixo dele. A faixa de 0,30 a 0,80
## existia na curva de pontuação e nunca chegava a ser pontuada — golpe
## fraco legítimo sumia antes de virar linha na serial, e o "RESTAURAR
## PADRÕES" da Central já gravava 0,30, então a mesma máquina media
## diferente antes e depois de alguém tocar naquele botão.
##
## Os dois vêm da mesma fonte agora. O gatilho de 3,0 g é o mesmo com que
## o firmware V9 foi medido na bancada.
## O QUE A PLACA DIZ DA PRÓPRIA DETECÇÃO. Ver `STATUS` no firmware.
##
## `sensor_pronto` falso com a máquina PARADA é a resposta inteira para
## "o sensor não faz nada": a montagem nunca fica quieta o bastante, a
## autorização de soco nunca acende, e NENHUM golpe será aceito. Sem este
## número, isso é indistinguível de sensor desligado.
## A FORÇA QUE A PLACA ESTÁ VENDO AGORA, em g e já sem a gravidade.
## Parada, fica perto de zero. Um soco passa de 3. É o número que se
## confere a olho, e o que responde "o sensor está vivo?" sem que
## ninguém precise interpretar nada.
var sensor_forca = 0.0
var sensor_forca_maxima = 0.0
var sensor_gatilho = 0.0
## A última recusa da placa, em palavras de gente. Ver `_recusa_da_placa`.
var ultima_recusa = ""
## Os ajustes do sensor foram descartados por serem de outra escala.
var ajustes_do_sensor_zerados = false

## A ESCALA DE MEDIDA DO FIRMWARE, gravada junto dos ajustes.
##
## Os limiares do sensor e a curva de pontuação são calibrados CONTRA UM
## FIRMWARE. Quando a placa muda de escala — a V9 mudou —, os números
## guardados no disco deixam de querer dizer o que queriam, e continuam
## sendo enviados à placa no `CONFIG`: um `sensor_vmin` de 0,8 medido na
## escala antiga manda a V9 descartar tudo abaixo disso, e a máquina volta
## a não pontuar por um motivo que ninguém consegue ver.
##
## O arquivo de ajustes sobrevive à atualização do jogo — é para isso que
## ele existe —, então a defesa tem de estar aqui: ajuste de escala
## anterior é DESCARTADO e volta ao padrão desta versão. Quem tinha
## calibração fina refaz o assistente, o que é minutos; quem não tinha
## ganha uma máquina que funciona.
const ESCALA_DO_SENSOR = 10
## Evolui a dificuldade sem apagar eixo, raio e gatilho físicos já
## calibrados no gabinete.
##
## O 5 torna o padrão pesado e a autoescala usa o percentil 70. O 4 era
## a curva ancorada equilibrada. A 3 guardava um `score_exponent` de 1,5 a 4,5,
## que nesta versão não quer dizer mais nada: o campo de mesmo espírito
## agora é o contraste, de 0,70 a 1,80, e a dificuldade virou uma
## VELOCIDADE. Ler o número antigo como se fosse o novo entregaria uma
## máquina saturada no contraste máximo sem ninguém ter pedido, então a
## migração descarta os dois e recalcula a partir da faixa medida — que
## essa sim continua válida, porque foi medida no gabinete.
## O 8 é o de soco de verdade: teto 8 m/s, contraste 1,70 e âncora a
## 56,5% da faixa (3 m/s ~ 750, 4 ~ 2300, 5 ~ 4700, 6 ~ 7400, 7 ~ 9300),
## mais a variação de `ScoreCurve.variar`. Passar de 8000 é para poucos.
## O 9 (build 82) é mais generoso no meio e continua duro em cima:
## âncora a 46% da faixa e contraste 1,35 (3 m/s ~ 3500, 4 ~ 5200,
## 5 ~ 6900, 6 ~ 8300 antes da "parede dos 8000"). A migração também
## derruba um piso que a régua automática tenha empurrado para cima.
const ESQUEMA_DA_PONTUACAO = 9

var sensor_vmin = ScoreCurve.DEFAULT_MIN_SPEED
## O PULSO MÍNIMO EM MILISSEGUNDOS que a placa recebe no CONFIG.
##
## Ele NÃO é escolhido: sai da largura da palheta e do teto calibrado,
## em `_aplicar_faixas`. Ver `ArduinoProtocol.pulso_minimo_ms` para o
## estrago que a escolha à mão causava.
var sensor_pulso_ms = ArduinoProtocol.pulso_minimo_ms(0.020, ScoreCurve.DEFAULT_MAX_SPEED)
## Porta serial configurada; "" = automática (primeira disponível).
var porta_configurada = ""
## O par que efetivamente chegou ao MPU neste computador. É preferência,
## nunca cadeado: se mudar a COM ou o backend falhar, a busca inteira
## continua. Ao religar a máquina, evita começar do zero sem sacrificar
## a portabilidade do pacote para outro Windows.
var porta_serial_conhecida = ""
var caminho_serial_conhecido = ""

var countdown_left = 3.0
var last_count = 3
var espera_left = GameDef.ESPERA_DO_SOCO
## Se a rodada em curso debitou uma ficha. É o que autoriza a devolução
## quando a espera acaba sem soco — e, sendo consumido na devolução,
## impede que a mesma ficha volte duas vezes.
var credito_gasto = false
## DOIS SOCOS POR JOGADOR, e cada um aparece sozinho na tela.
##
## A rodada deixou de ser um golpe só. São dois, um depois do outro, e a
## interface mostra os dois SEPARADAMENTE — quem está jogando precisa ver
## o que fez o primeiro antes de armar o segundo, senão a segunda tentativa
## vira chute.
##
## A NOTA DA RODADA É O MELHOR DOS DOIS, e não a soma. A soma passaria de
## 9999, e 9999 é o teto de que dependem os oito níveis do `ScoreTier`, a
## cor da moldura de LED, a coluna das fitas, o ranking e o histórico das
## estatísticas. Somar obrigaria a mexer em todos eles e a invalidar o
## ranking que já está gravado. Com o melhor dos dois, a escala fica
## exatamente onde estava — e a segunda tentativa continua valendo a pena,
## porque ela pode substituir a primeira.
const SOCOS_POR_RODADA = 2
## Verdade quando uma queda do sensor encerrou a rodada depois do
## primeiro golpe. A nota já conquistada vale, mas a máquina não rearma
## uma segunda tentativa impossível.
var rodada_encerrada_antecipadamente = false

## ------------------------------------------------------------------
## O MOTOR QUE BAIXA E LEVANTA O SACO.
##
## O jogo nunca liga o motor: ele diz ONDE o saco deve estar, e
## `SacoMotor` cuida do resto — sem esperar, sem repetir e desistindo
## quando a placa não responde. Ver `scripts/saco_motor.gd`, que é curto
## de propósito: tudo o que pode ligar um motor cabe numa página.
var saco = SacoMotor.new()

## A FAXINA DAS FOTOS, correndo por fora do clique que a pediu.
## Ver scripts/faxina.gd: apagar centenas de arquivos dentro do clique
## congela a tela com a fila esperando.
var faxina = Faxina.new()
## QUANTO O RESULTADO DE UM SOCO FICA À VISTA ANTES DE PEDIR O PRÓXIMO.
##
## Contado a partir do VEREDITO, não do golpe: o placar já subiu e o nome
## do nível já apareceu quando este relógio começa. Dois segundos e meio é
## o tempo de ler o número e voltar a posição.
##
## E ele cobre, de sobra, o intervalo em que a placa ainda não aceita
## outro golpe (1,2 s de tempo morto mais 200 ms de repouso). Isto é de
## propósito: quando a tela diz "SOQUE", a placa já está pronta. Pedir um
## soco que seria descartado é a pior coisa que esta máquina pode fazer.
const ESPERA_PARA_O_PROXIMO_SOCO = 1.9

## QUANTO O VEREDITO FICA SOZINHO ANTES DE A TABELA ENTRAR.
##
## Eram 2,5 s ESCRITOS QUATRO VEZES, em quatro lugares que precisam
## concordar: o que solta o som do ranking, o que desliga a arena 3D, o
## que troca o desenho da tela e o que dá partida no relógio dos atos.
## Quatro cópias do mesmo número é como três delas acabam mudando e uma
## não — e nesse dia a arena continua sendo desenhada por baixo da
## tabela, ou o som do ranking toca meio segundo antes da tabela existir.
##
## O valor também encolheu, junto com os três atos abaixo. Ver lá.
const ESPERA_DO_RANKING = 1.15
const ESPERA_DO_RANKING_DEBOCHE = 7.6
const ESPERA_DO_RANKING_FESTA = 3.8
## Os socos desta rodada, na ordem em que aconteceram.
## Cada item preserva pontos e também as medidas cruas que os explicam.
var socos: Array = []
## Quando o último soco entrou, em `animation_time`. É o relógio da
## animação do cartão — o cartão do soco que acabou de acontecer nasce
## grande e brilhando e assenta em meio segundo, que é o que faz a pessoa
## olhar para ELE e não varrer a tela procurando o que mudou.
var ultimo_soco_em = -100.0

## O GOLPE DESTA TENTATIVA JÁ FOI. O saco balança depois do impacto e o
## MPU-6050 vê esse balanço como um segundo evento; esta trava vale por
## tentativa, e é rearmada quando a próxima começa.
var golpe_registrado = false
## Instante do último golpe ACEITO, para o tempo morto entre eventos.
##
## Começa em NUNCA, e não em zero. `OS.get_ticks_msec()` conta desde o
## start do processo: com zero, "faz quanto tempo desde o último golpe"
## dava menos que o tempo morto durante o primeiro segundo de máquina
## ligada, e o primeiro soco da manhã era recusado em silêncio.
const NUNCA_MS = -1000000
var ultimo_golpe_ms = NUNCA_MS
## O firmware avisou que o acelerômetro saturou. Fica registrado para a
## Central; um golpe saturado NÃO vira 9999 artificial, porque a máquina
## não sabe quanto ele valeu de verdade.
var saturacao_recente = ""

## OS DOIS BOTÕES DO GABINETE, mapeados e guardados.
##
## A placa Zero Delay se apresenta ao sistema como um controle USB
## genérico, e o índice de cada botão muda conforme a porta, o cabo e o
## modelo da placa. Um índice fixo no código funciona numa máquina e erra
## na seguinte — por isso o mapeamento é feito na Central, apertando o
## botão de verdade, e o que fica gravado é o que aquela máquina viu.
##
## `guid` identifica o controle; `index` é o botão; `nome` é o que o
## sistema chama aquele controle, para o técnico reconhecer a placa.
var botao_start = {"guid": "", "index": 6, "nome": ""}
var botao_credito = {"guid": "", "index": 4, "nome": ""}
## "" | "start" | "credito" — o que a Central está esperando capturar.
var mapeando = ""
## Contadores de teste: sobem a cada aperto reconhecido. São a prova de
## que o mapeamento pegou; sem eles o técnico aperta o botão e não sabe
## se o problema é a placa, o índice ou o jogo.
var contador_start = 0
var contador_credito = 0
## ANTIRREPIQUE. Botão de arcade é chave mecânica e treme ao fechar: um
## aperto vira dois ou três eventos em poucos milissegundos, e o segundo
## viraria um crédito a mais ou um START engolindo a rodada recém-criada.
const REPIQUE_MS = 250
var ultimo_start_ms = NUNCA_MS
var ultimo_credito_ms = NUNCA_MS
## Qual página da Central está aberta.
var central_pagina = 0
## Volume das duas mesas que o operador regula, em dB. Vão do silêncio
## prático (-40) a um pouco acima do nominal (+6): um salão barulhento
## precisa de mais, e uma loja de shopping precisa de bem menos.
var volume_musica = 0.0
var volume_efeitos = 0.0
## Quanto tempo faz que alguém apertou START sem saldo. Enquanto é curto,
## o lugar do crédito pisca na abertura: apontar para onde a ficha entra
## resolve mais do que qualquer frase.
var aviso_de_credito = -1.0
## Marcado quando `_carregar` converteu marcas da escala antiga. `_ready`
## grava logo em seguida, e é isso que torna a conversão de uma vez só.
var _converteu_esquema = false
## A ESTRELA DE PANCADA: quanto tempo desde o golpe, com que força e de
## qual nível. Negativo quer dizer que não há pancada no ar.
var pancada_tempo = -1.0
var pancada_forca = 0.0
var pancada_nivel: Dictionary = {}
## HIT-STOP: o congelamento curto que dá peso ao golpe. Enquanto ele
## corre, o relógio do jogo PARA — animação, contagem e máquina de
## estados — e só a tela continua sendo desenhada. É o que faz um
## nocaute parecer que acertou alguma coisa sólida.
var hitstop_left = 0.0
## ZOOM DE IMPACTO: a tela inteira cresce um pouco e volta. Fica no
## desenho, não na câmera, porque não há câmera — o jogo é um `_draw`.
var zoom_impacto = 1.0
var zoom_alvo = 1.0
## A CORTINA ENTRE UMA TELA E OUTRA.
##
## Antes as telas trocavam no meio de um quadro: a foto virava o alvo, o
## alvo virava o placar, tudo de um pixel para o outro. Num monitor de
## fliperama isso não lê como "mudou de tela", lê como falha de imagem.
##
## Agora uma faixa diagonal atravessa a tela a cada troca, na cor da
## marca, com o alvo do jogo montado nela. Meio segundo, o tempo de a
## pessoa entender que a máquina avançou.
var transicao = -1.0
const TRANSICAO_DURACAO = 0.62

## A TROCA ENTRE O PRIMEIRO E O SEGUNDO SOCO NÃO É CORTINA.
##
## A faixa diagonal atravessando a tela no meio da rodada cortava a luta
## ao meio: parecia outra tela, outro jogo. Entre os dois golpes a arena,
## a moldura e os cartões dos socos FICAM PARADOS, e só o que muda muda —
## a plaqueta do placar encolhe no próprio centro e o veredito sai pela
## esquerda, enquanto a chamada do segundo soco entra pela direita. Uma
## luta de dois golpes, sem corte.
const TROCA_DURACAO = 0.62
const TROCA_SAIDA = 0.30
const TROCA_ENTRADA_ATRASO = 0.16
var _troca = -1.0
var _troca_placar = ""
var _troca_cor = Color.white
var _troca_nome = ""
var _troca_frase = ""
var _troca_progresso = 0.0
var result_score = 0
var result_speed = 0.0
var result_simulado = false
## A NOTA DA RODADA: o soco mais forte (build 130). `result_score` é a
## nota do soco que está NA TELA — o placar de cada soco conta a força
## dele, mesmo que o anterior tenha sido mais forte; esta é a que vai
## para o ranking, para a estatística e para a apresentação final.
var rodada_score = 0
## O SOCO MAIS FORTE É APRESENTADO DEPOIS DO ÚLTIMO (build 130): quando o
## último não foi o melhor, o placar dele sai e o do melhor conta de novo.
var _revelou_o_mais_forte = false
var _revelando_o_mais_forte = false
## Posição conquistada no ranking (1 a 20), ou 0 se o golpe não entrou.
var posicao_no_ranking = 0
var displayed_score = 0.0
var animation_time = 0.0
var state_time = 0.0
var result_time = 0.0
var verdict_time = -1.0
var proximo_tique = 0
var proximo_fogo = 0.0
var tremor = 0.0
var clarao = 0.0
var notice = ""
## Até quando a tela de espera mostra "MAIS FORTE!" no lugar da chamada:
## o soco fraco demais não conta, e quem bateu precisa VER isso.
var _fraco_ate = 0.0
var notice_left = 0.0
var confirm_action = ""
var confirm_until = 0.0

## Serial.
var link: SerialLink
var serial_status = "INICIANDO"
var porta_atual = ""
var ultimo_sinal_ms = -1
var proxima_tentativa = 0.0

## ------------------------------------------------------------------
## A BUSCA PELO ARDUINO NÃO PODE ENGASGAR O JOGO.
##
## MEDIDO: `_tentar_conectar` custa 26 ms — 6 ms para enumerar as portas
## e 20 ms para o sistema recusar uma que não existe. Enquanto a placa
## não responde, isso se repete a cada 0,15 a 1,5 segundo, no MEIO do
## laço do jogo. Com o quadro inteiro tendo 16,7 ms de orçamento, cada
## tentativa é um quadro perdido, e o pior caso medido foi de 124 ms —
## sete quadros seguidos parados.
##
## Rodando o jogo sem nenhuma tentativa, o quadro fica em 6,9 ms do
## primeiro ao último, com p95 de 7,1. Com elas, a mediana sobe para 9,1
## e o p95 para 33,5. Era a maior fonte de engasgo do jogo — e a que
## nenhum teste pegava, porque só aparece na máquina em que o Arduino
## ainda não respondeu: ou seja, em toda máquina, nos primeiros segundos,
## e a noite inteira naquela em que o cabo está solto.
##
## Duas medidas, e nenhuma delas desiste de reconectar:

## 1) A LISTA DE PORTAS SAI DO LAÇO DO JOGO.
##
##    Enumerar as seriais do sistema custa 5 ms no caso comum e, medido,
##    105 ms em duas de cada doze vezes — o sistema operacional às vezes
##    para para conversar com um driver (no Windows, tipicamente uma
##    porta Bluetooth). Cento e cinco milissegundos é SEIS QUADROS
##    perdidos de uma vez, e nenhuma quantidade de cache resolve um
##    engasgo desse tamanho: só tira dele a frequência.
##
##    Então a enumeração acontece numa thread, e o laço do jogo usa
##    sempre a última lista conhecida. A busca continua tão agressiva
##    quanto era; o que mudou é quem espera por ela.
##
##    E AS CHAMADAS AO `link` NUNCA SE CRUZAM. Enquanto a thread está
##    enumerando, o laço principal não tenta abrir porta nenhuma — em vez
##    de trancar (o que devolveria a espera ao jogo), ele simplesmente
##    deixa esta volta passar. A próxima vem em um décimo de segundo.
const ESPERA_DA_LISTA = 2.0
## NA CENTRAL A LISTA É VIGIADA DE PERTO.
##
## É lá que o técnico está com a placa na mão, espetando o cabo e
## olhando para a tela. Dois segundos de intervalo, somados à volta da
## fila, faziam a máquina levar dez ou quinze segundos para reagir a um
## cabo que já estava no lugar — e nesse intervalo a tela dizia
## "DESCONECTADO", que é a frase mais errada possível para a situação:
## a placa ESTÁ conectada, quem ainda não sabe é o jogo.
const ESPERA_DA_LISTA_NA_CENTRAL = 0.6
var _lista_pedida_em = -99.0
var _lista_ja_veio = false
## A primeira lista não tem com o que ser comparada: sem esta bandeira,
## toda porta que o PC já tinha seria anunciada como recém-chegada no
## arranque.
var _lista_comparavel = false
## A PORTA QUE ACABOU DE APARECER NO SISTEMA — ou seja, o cabo que
## alguém acabou de espetar. Ela fura a fila: é, de longe, o lugar mais
## provável de estar a placa.
var _porta_recem_chegada = ""
## QUANDO A PLACA FALOU PELA PRIMEIRA VEZ. Só serve para a Central
## comemorar por um instante — ver `_seletor_porta_refinado`.
var _placa_achada_em = -99.0
## A versão que o firmware anunciou no READY ("V8-MH-LM393"). O motor da
## build 108 em diante precisa do V8: as versões até a V5 usavam outros
## pinos para a ponte H, e com elas a fiação nova deixa o motor morto.
var firmware_versao = ""
const FIRMWARE_DO_MOTOR = 10
## Do V12 em diante a placa entende MOTOR,RECOLHE (subida inteira forçada).
const FIRMWARE_DO_RECOLHE = 12
var _motor_identificado_em = -99.0
## A CONVERSA COM O MOTOR, para a Central mostrar se a placa responde:
## quantas linhas MOTOR chegaram, quando chegou a última, e o teste.
var _motor_relatos = 0
var _motor_ultimo_relato_em = -99.0
var _motor_teste_fase = ""
## A abertura confere de tempos em tempos que o saco segue recolhido.
const VIGIA_DO_SACO_SEGUNDOS = 6.0
var _vigia_saco = 0.0

## 2) DURANTE O SOCO, A BUSCA ESPERA. Quando a porta não está aberta, o
##    golpe não vai ser lido de qualquer jeito — reconectar meio segundo
##    depois não muda nada para quem joga, e não travar a tela no meio do
##    golpe muda tudo. A espera tem teto: se uma rodada atrás da outra
##    segurasse a busca para sempre, a máquina nunca mais acharia a placa.
const TETO_DA_ESPERA_DO_SOCO = 4.0
var _busca_adiada_desde = -1.0
var proximo_ping = 0.0
## Última telemetria, exibida na Central Técnica.
var telemetria = ""
var portas_visiveis: PoolStringArray = []
## Quantos apertos de botão chegaram PELA SERIAL nesta sessão. Separados
## dos do Zero Delay de propósito: são dois caminhos diferentes, e saber
## qual dos dois está mudo é metade do conserto.
## O MPU-6050 se apresentou nesta sessão? Separado de "a placa
## respondeu": desde que o firmware deixou de travar sem sensor, as duas
## coisas passaram a ser independentes.
## O estado CRU dos dois pinos, como a placa os lê agora. Não é "o jogo
## aceitou o aperto": é o fio.
var pino_start = false
var pino_credito = false
var sensor_presente = false
var firmware_optico_identificado = false
## Assim que o firmware se identifica, esta COM deixa de ser uma candidata:
## ela e a placa. Durante a calibracao o jogo pode esperar ou reabrir essa
## mesma porta, mas nunca volta a passear por Bluetooth e portas virtuais.
var porta_arduino_identificada = ""
var placa_calibrando = false
var progresso_calibracao = 0
var mensagem_sensor_publica = ""
var serial_start = 0
var serial_credito = 0
## Quando a porta atual foi CONFIRMADA aberta. Serve para desistir dela.
var _porta_aberta_em = 0.0
## Quando a abertura foi PEDIDA. Não é a mesma coisa, e a diferença é o
## defeito: pela ponte por processo o pedido atravessa um cano, um
## PowerShell e um driver antes de a porta abrir de verdade. Contar a
## paciência a partir do pedido é descontar dela o tempo do encanamento —
## e num PC lento o encanamento come a paciência inteira antes de a placa
## ter chance de falar. Ver `ESPERA_DA_CONFIRMACAO`.
var _porta_pedida_em = 0.0
var _porta_confirmada = false
## A fila de portas desta volta, e onde a volta está.
var _fila_de_portas: PoolStringArray = []
## Quantas voltas completas já foram dadas na fila. Vai para a tela: uma
## busca que mostra o número da volta é uma busca que se vê acontecendo,
## e não uma que "nunca termina".
var _varreduras = 0
## Quantas vezes a porta FIXADA na Central falhou seguidas.
var _falhas_da_porta_fixa = 0
## Quando o caminho atual até a placa entrou em uso, e quantas vezes o
## jogo já trocou de caminho nesta sessão.
var _caminho_desde = 0.0
var _trocas_de_caminho = 0
var _proxima_escolha_de_caminho = 0.0
## A VARREDURA CEGA, UMA VEZ LIBERADA, NÃO VOLTA A SER TRANCADA.
##
## Ela entra depois da primeira volta sem sucesso — e a partir daí vale
## para o resto da sessão, inclusive depois de uma troca de caminho.
## Amarrá-la a `_varreduras`, que zera a cada troca de caminho, faria a
## troca de caminho DESLIGAR a varredura cega justamente na máquina onde
## as duas são necessárias.
## ESTE CAMINHO JÁ ENTREGOU UMA LINHA DE VERDADE NESTA MÁQUINA?
##
## Uma linha impede troca por simples demora de descoberta. Quedas
## repetidas, porém, revogam essa prova pelo disjuntor abaixo: "funcionou
## uma vez" não pode condenar a máquina a oscilar a noite inteira.
var _caminho_provado = false
## Um caminho que entrega uma linha e cai sem parar não está provado.
## Três quedas em dois minutos abrem o disjuntor e fazem o jogo tentar o
## outro backend, sem reiniciar o programa nem consumir partida.
var _quedas_do_caminho: Array = []
var _troca_de_caminho_pendente = false
const QUEDAS_ATE_TROCAR_CAMINHO = 3
const JANELA_DE_QUEDAS_MS = 120000
## A PLACA JÁ FALOU NESTA PORTA? Substitui a pergunta antiga, que era
## `"CONECTADO" in serial_status` — e além de frágil ela estava errada:
## "DESCONECTADO" contém "CONECTADO", então a frase que diz que a placa
## caiu respondia que a placa estava lá.
var placa_respondeu = false

## Câmera e dados locais do proprietário. Nenhum deles depende da rede.
var camera_service: CameraService
var camera_enabled = true
## Chave antiga da Central ("FOTO AUTOMÁTICA"): fica sempre desligada —
## a foto sai quando há câmera ao vivo e a rodada nunca espera por ela.
var camera_obrigatoria = false
## O ÍNDICE E O BACK-END QUE JÁ FUNCIONARAM NESTA MÁQUINA.
##
## Descobrir a câmera é a parte cara: no Windows, varrer dez índices em
## três back-ends leva a melhor parte de um minuto, e é isso que a
## máquina fazia toda vez que ligava. Guardado, o gabinete abre a webcam
## na primeira tentativa — e a foto da primeira partida da noite sai
## igual à da centésima.
var camera_index = 0
## O teto de efeitos escolhido na Central, guardado entre sessões.
var teto_efeitos = Perfil.TETO_INICIAL
var camera_mirrored = false
## Na Central, TESTAR FOTO congela somente o retrato capturado por um breve
## instante. Fora desse intervalo a prévia permanece ao vivo.
var foto_teste_texture: ImageTexture = null
var foto_teste_ate_ms = 0
## Quem roda os comandos de diagnóstico e publica a resposta na tela.
var medico: CameraDoctor
var statistics: Dictionary = {}
var result_photo_path = ""
var pose_finished = false
## A FOTO É DA POSE FINAL, NÃO DE QUALQUER MOMENTO DA CONTAGEM.
##
## Ver o comentário grande em `_processar_contagem`. O obturador só abre
## dentro desta janela final, em segundos antes de a contagem zerar.
const JANELA_TARDIA_OBTURADOR_SEGUNDOS = 0.5
## O SACO DESCE DEPOIS DA FOTO, e o soco só é liberado com ele embaixo.
## Quando a descida foi pedida, desde quando ele está embaixo parado, e
## se o aviso "o saco está descendo" já apareceu nesta rodada.
var _saco_descendo_desde = -1.0
var _saco_em_baixo_desde = -1.0
var _aviso_saco_dado = false
## ======================================================================
## O PRIMEIRO SOCO DEPOIS DA DESCIDA (build 138).
##
## Até a build 137 o primeiro soco depois de o saco descer quase nunca
## contava. Eram três atrasos em fila, e o jogador batia no meio deles:
##   1. a placa deixa o feixe SURDO por 0,9 s depois que o motor para
##      (firmware V12: ASSENTAR_MS = 900);
##   2. o jogo só mandava o ARM 1,0 s DEPOIS de a placa dizer "parei
##      embaixo" — e sem ARM a placa não mede nada;
##   3. e o golpe que chegasse antes do "VAI!" era jogado fora aqui.
## E havia um quarto, pior, que explica o "SEMPRE": a placa reaprendia o
## nível do feixe livre (polaridade AUTO) COM O SACO LÁ EM CIMA. Se em cima
## o feixe fica de outro jeito, o saco chegava embaixo com o feixe ao
## contrário: o primeiro soco virava "SUSTENTADO", a placa corrigia 1,5 s
## depois, e o segundo soco funcionava.
##
## Agora:
##   - firmware V13: o ARM sai enquanto o saco ainda DESCE (o feixe está
##     surdo até ele parar, nada gasta o arme no caminho); o feixe volta a
##     ouvir 0,3 s depois do motor; e o repouso só é aprendido com o saco
##     parado embaixo, guardado na EEPROM.
##   - firmware V12 (sem regravar): com o saco parado embaixo, ainda no
##     tempo em que o feixe está surdo, o jogo manda medir o repouso de
##     novo (CALIBRATE) e arma em seguida. O feixe já volta certo.
##   - nos dois: o "VAI!" toca quando a placa CONFIRMA o arme (OK,ARM), e
##     um golpe que a placa mede com o saco já parado embaixo vale, mesmo
##     que chegue antes do "VAI!".
## ======================================================================
## O firmware que lê rápido e guarda o repouso do feixe (V13).
const FIRMWARE_FEIXE_RAPIDO = 13
## O firmware que solta a bola no topo depois de cada subida (V14): sem
## fim de curso a subida termina puxando a bola contra o topo, e a bola
## prensada às vezes não caía na descida seguinte ("emperra para cair").
const FIRMWARE_ALIVIO_NO_TOPO = 14
## Quanto o firmware deixa o feixe surdo depois de o motor parar.
const FEIXE_SURDO_V13 = 0.3
const FEIXE_SURDO_V12 = 0.9
## V12: o repouso é medido de novo este tempo depois de o saco parar.
const REMEDIR_REPOUSO_APOS = 0.3
## Se a confirmação do arme não vier, o "VAI!" sai assim mesmo (e arma de
## novo) este tempo depois de o feixe voltar a ouvir.
const FOLGA_DO_ARME = 1.0
## O ARM desta espera já foi para a placa? E ela respondeu OK,ARM?
var _arme_enviado = false
var _arme_confirmado = false
## V12: o repouso já foi medido de novo nesta descida? Está sendo agora?
var _repouso_remedido = false
var _remedindo_repouso = false
## O CICLO DO SACO NA PARTIDA (build 110). Um estado só, sempre conhecido,
## e cada passagem tem uma condição que precisa ser VERDADE — não um
## palpite nem um "já deu o tempo":
##
##   OCIOSO ............ fora da partida: o saco fica em cima (a vigia
##                       confere e recolhe se alguém o baixar).
##   TOPO_ANTES_DA_FOTO  START: o jogo manda subir SEMPRE e só conta 3-2-1
##                       com o topo confirmado (sensor vendo o saco, ou a
##                       placa dizendo que parou em cima).
##   TOPO_ANTES_DE_DESCER foto tirada: confere o topo de novo. A descida é
##                       por TEMPO (não há sensor embaixo); descer de fora
##                       do topo desenrola corda demais, e dali em diante
##                       cima e baixo ficam errados para sempre.
##   DESCENDO .......... só com o topo confirmado; o soco espera a placa
##                       dizer que parou EMBAIXO, e mais o saco assentar.
##   EM_BAIXO .......... soco 1, soco 2. Se o saco sair de baixo (a placa
##                       religou), o relógio do soco para até ele voltar.
##   SUBINDO ........... 2 socos dados, nocaute do jogador, tempo esgotado
##                       ou rodada cancelada.
## Se uma confirmação não chega no tempo do curso com folga, a rodada NÃO
## segue às cegas: o crédito volta, o saco é mandado para cima e a tela
## diz o motivo. Sem motor (desligado na Central / placa sem motor), o
## jogo é o mesmo de sempre.
enum CicloSaco { OCIOSO, TOPO_ANTES_DA_FOTO, TOPO_ANTES_DE_DESCER, DESCENDO, EM_BAIXO, SUBINDO }
const NOMES_DO_CICLO = [
	"FORA DA PARTIDA — SACO EM CIMA",
	"START — CONFERINDO O SACO EM CIMA",
	"FOTO TIRADA — CONFERINDO O TOPO ANTES DE DESCER",
	"DESCENDO PARA O SOCO",
	"EMBAIXO — SOCO LIBERADO",
	"SUBINDO — FIM DA PARTIDA",
]
var ciclo_saco = CicloSaco.OCIOSO
var _ciclo_desde = 0.0
## Desde quando o saco saiu de baixo no meio da partida (-1 = não saiu).
var _saco_fora_de_baixo_desde = -1.0
## No ringue, esperando o saco descer para liberar o soco.
var _lutar_quando_descer = false
## DESCIDA "ÀS CEGAS": o motor está ligado na Central e a placa está
## conectada, mas ela ainda não confirmou o motor nesta conexão (acabou de
## reconectar). O pedido de descer sai do mesmo jeito e o soco espera o
## tempo do curso — antes a luta começava com o saco lá em cima.
var _descida_cega_ate := -1.0

## O START CONFERE O SACO EM CIMA ANTES DA FOTO. Se o sensor de cima não
## está vendo o saco, o jogo manda subir e a contagem só começa quando ele
## chegar (ou quando o tempo de curso com folga acabar — a partida nunca
## fica presa no motor).
var _recolhendo_saco = false
var _recolhendo_desde = -1.0
## O aviso do sensor de cima mentindo sai uma vez por rodada.
var _aviso_sensor_cima_dado = false
var _obturador_tardio_aberto = false
var photo_retained = false
var ranking_announced = false
## Instante em que a tabela realmente começou. Uma comemoração longa
## pode adiar a classificação sem fazer a animação correr escondida.
var ranking_started_at = -1.0
var intro_active = true
var intro_time = 0.0
## O CARREGADOR SEGURA A ENTRADA. Enquanto a tela de carregamento cobre o
## jogo (shaders compilando, texturas subindo), a entrada fica parada no
## primeiro quadro e o vigia de desempenho não mede nada: os quadros
## lentos do arranque não são a máquina, são o arranque. Ver
## `scripts/carregador.gd`.
var entrada_segurada = false
## O QUANTO A ABERTURA JÁ CHEGOU, de 0 a 1.
##
## A entrada termina pousando o emblema e o letreiro exatamente onde a
## abertura os desenha, e por isso esses dois não podem esmaecer de novo.
## Mas o resto da abertura — o cabeçalho, o convite, os créditos — não
## existe na entrada e apareceria de um quadro para o outro. Este número
## faz só essa mobília entrar suave, sem tocar no que já estava na tela.
var abertura_chegada = 1.0
## Quanto tempo a tela de espera está no ar sem repetir a apresentação.
var atracao_relogio = 0.0
var _photo_cache: Dictionary = {}
## O CACHE DE FOTOS NÃO PODE SER DECODIFICADO NA LINHA DO JOGO.
##
## `_photo_texture` lê o arquivo e decodifica o JPEG na hora — barato UMA
## vez, mas o Top 20 mostra até cinco fotos por quadro durante a entrada
## animada da tabela, e toda foto ainda não vista custa isso de novo. É
## esse o travamento "ao apresentar o ranking": não é um travamento só,
## é um por foto nova que aparece rolando.
##
## A decodificação agora roda no pool de linhas do Godot — o mesmo
## esquema já usado para o quadro da câmera em `camera_service.gd` — e
## a linha do jogo só cria a textura (rápido) quando a imagem já está
## pronta. Chamado assim que o placar entra no ranking, isso dá vários
## segundos de folga antes de a tabela precisar de fato mostrar a foto.
var _mutex_fotos = Mutex.new()
var _fotos_decodificadas: Dictionary = {}

## O QUE A ARENA DEIXOU DO ÚLTIMO GOLPE, guardado para a tela ler.
##
## `_draw` roda sessenta vezes por segundo e não pode sortear frase nem
## perguntar "houve nocaute?" a cada passagem: a frase trocaria de texto
## no meio da leitura. O golpe decide uma vez, aqui, e a tela só mostra.
var arena_frase = ""
var arena_nocaute = false
## COMO A RODADA ACABOU, para a arena e a torcida: "" (ainda em jogo),
## "nocaute", "vitoria" (bateu bem e ele ficou de pé), "empate" ou
## "derrota" (fraco: ele tira onda e a torcida vaia).
var desfecho = ""
var _nocaute_na_rodada = false
## O NOCAUTE NO JOGADOR (derrota): quanto falta para o lutador soltar o
## soco final, se a luva já está a caminho, e há quanto tempo o "K.O."
## está na tela (-1: não está).
var _ko_em = -1.0
var _ko_a_caminho = -1.0
var _ko_t = -1.0
const KO_DURACAO = 3.2
## Quanto o soco final já esperou o lutador terminar a reação (nas
## cordas, sentindo o golpe). Passou de `KO_PACIENCIA`, o nocaute vem sem
## a luva — a rodada nunca fica presa esperando por ela.
var _ko_paciencia := 0.0
const KO_PACIENCIA := 3.0
## Há quanto tempo o "K.O." saiu da tela (-1: não houve). A tabela só
## entra depois de `FESTA_DEPOIS_DO_KO` de comemoração à vista.
var _ko_fim := -1.0
const FESTA_DEPOIS_DO_KO := 1.6
## O SOCO NA TELA: quem demora para bater leva um do lutador.
##
## SE VOCÊ NÃO BATE NELE, ELE BATE EM VOCÊ. Antes ele esperava 6,5 a 11 s
## para vir — quem socava logo nunca o via atacar, e a luta parecia de um
## lado só. Agora ele vem em 4 a 5,5 s e depois a cada 5 a 7 s. E o que o
## jogador acabou de fazer muda a decisão (ver `_tempo_do_ataque`): um
## soco fraco o deixa confiante (vem mais cedo); um soco que doeu o deixa
## cauteloso (demora mais).
const SOCO_NA_TELA_PRIMEIRO = Vector2(4.0, 5.5)
const SOCO_NA_TELA_DEPOIS = Vector2(5.0, 7.0)
const SOCO_NA_TELA_CONFIANTE = Vector2(2.3, 3.2)
var _soco_na_tela_em = 5.0
## A reação do lutador ao último soco do jogador ("taunt_weak", "cordas"…).
var _ultima_reacao = ""

## A VIDA DO JOGADOR — é o TEMPO dele. Ela só cai quando o lutador VEM
## e acerta a tela (quem demora leva); parado na guarda ele não tira
## nada. Zerou,
## o jogador é nocauteado: a luva final, "K.O.", a câmera vai ao chão e a
## rodada acaba em derrota (a ficha não volta). Enche de novo a cada rodada.
var vida_jogador = 1.0
var _vida_jogador_fantasma = 1.0
var _jogador_nocauteado = false
var _fim_por_nocaute = -1.0
const DANO_DO_SOCO_NA_TELA = 0.25
## O CAMBALEIO depois do soco na tela: a câmera da arena balança e o
## balanço morre devagar, com uma rachadura no vidro do quadro. Tudo
## sorteado a cada vez (nunca sai igual) e sempre liso, sem travar.
var _cambaleio_t = -1.0
var _cambaleio_dur = 1.6
var _rachadura: Array = []
var _rachadura_t = -1.0
## Quantos socos já foram dados — a semente das frases. Ver `ArenaFrases`.
var arena_semente = 0

var fx = PunchFX.new()
## O RELÓGIO DO JOGO. Ver `Ritmo` para o que ele conserta e por quê.
var ritmo = Ritmo.new()
## O VIGIA DO RITMO. Mede o quadro e, quando a máquina não dá conta,
## manda os efeitos gastarem menos — sozinho, sem ninguém configurar.
var desempenho = Desempenho.new()
## Deslocamento do tremor no quadro atual. Fica guardado porque o texto
## curvo troca a transformação do canvas e precisa devolvê-la exatamente
## como estava — senão o tremor some do resto da tela a partir dali.
var _deslocamento = Vector2.ZERO
## AS DUAS LETRAS DA MÁQUINA — e o motivo de serem duas.
##
## A Bungee é uma fonte de CARTAZ: letra larga, caixa alta, feita para
## ser lida atravessando a rua. É a letra certa para PUNCH CHALLENGE, para
## a pontuação e para o nome da faixa do golpe, e é ela que combina com o
## logotipo da casa.
##
## O erro era usar a mesma Bungee nos rótulos de 22 px. Nesse corpo ela
## fecha os contra-formas — o buraco do "a", do "e", do "o" —, os acentos
## grudam na letra e a linha vira uma barra cinza: exatamente o "feio e
## embaçado" que se vê na tela. Nenhum ajuste de renderização conserta
## isso, porque não é falta de nitidez, é a fonte errada para o tamanho.
##
## A Saira Condensed entra só onde se LÊ: rótulos, instruções, Central
## Técnica, rodapés. É estreita (cabe "PRESSIONE START" sem encolher),
## tem acentuação completa do português e mantém o buraco da letra aberto
## a 20 px. O cartaz continua Bungee, então a identidade não muda — muda
## só o lugar em que a letra tinha de trabalhar e não conseguia.
var fonte: Resource        ## Bungee: o cartaz.
var fonte_texto: Resource  ## Saira Condensed: a leitura.
var logo: Texture = null

onready var letreiro_do_nome: Letreiro = $Letreiro
onready var fundo: PunchBackground = $Fundo
onready var moldura: LedFrame = $Moldura
onready var sons: AudioBank = $Audio
## A janela 3D. Ver `scripts/arena/arena3d.gd`.
onready var arena: Arena3D = $Arena

func _enter_tree() -> void:
	# O pai entra antes dos filhos. Definir aqui o retângulo vertical garante
	# que Fundo, Moldura, Arena e demais Controls já nasçam em 1080x1920.
	# Dentro do Viewport vertical do carregador (TV fora de 1920x1080) o
	# giro é feito lá fora, na imagem pronta — aqui o jogo fica em pé e sem
	# giro. Numa TV em 1920x1080 o jogo é desenhado direto, girado aqui.
	if TelaGirada.girada() and not _em_viewport_proprio():
		anchor_left = 0.0
		anchor_top = 0.0
		anchor_right = 0.0
		anchor_bottom = 0.0
		rect_size = TELA
		rect_pivot_offset = Vector2.ZERO
		rect_rotation = -90.0
		rect_position = Vector2(0.0, 1080.0)

func _ready() -> void:
	_montar_camada_ok()
	_configurar_enquadramento_universal()
	# TV Boxes modestas nao devem descobrir o teto de efeitos no primeiro
	# impacto. O Android nasce em MEDIO e ainda pode reduzir automaticamente.
	# ESTA VERSÃO É DA TV BOX S905L (ver `Perfil`): nasce no degrau de
	# efeitos que ela aguenta e roda a 30 quadros por segundo constantes.
	desempenho.qualidade = Perfil.QUALIDADE_INICIAL
	desempenho.teto = Perfil.TETO_INICIAL
	_ligar_ritmo_da_tv()
	fonte = Compat.fonte_padrao()
	if ResourceLoader.exists("res://assets/fonts/Bungee-Regular.ttf"):
		fonte = load("res://assets/fonts/Bungee-Regular.ttf")
	# A letra de leitura cai para a de cartaz se o arquivo faltar: uma
	# tela com a fonte errada ainda é uma tela; uma tela sem fonte não é.
	fonte_texto = fonte
	if ResourceLoader.exists("res://assets/fonts/SairaCondensed-ExtraBold.ttf"):
		fonte_texto = load("res://assets/fonts/SairaCondensed-ExtraBold.ttf")
	letreiro_do_nome.fonte = fonte
	fx.vigia = desempenho
	fx.montar(self)
	_montar_escudo()
	fx.aquecer()
	# O logo da transição do START carregado já aqui: carregar na hora
	# travava o primeiro quadro do efeito.
	Logos.aquecer()
	# A marca da casa sai sempre de `Logos` (versão do tamanho certo); aqui
	# só se confirma que ela existe. Carregar o PNG de 1280 px só para isso
	# eram 4 MB parados na memória da TV Box.
	logo = Logos.textura("lazersport", 96)
	_carregar()
	# Na edicao da TV Box a webcam faz parte do gabinete. Uma preferencia
	# antiga salva como desligada nao pode impedir a solicitacao no arranque.
	if OS.get_name() == "Android":
		camera_enabled = true
	# AQUECE O CACHE DE FOTOS ANTES DE PRECISAR DELE. A primeira vez que
	# o Top 20 aparece depois de a máquina ligar era exatamente a pior
	# hora para decodificar vinte JPEGs na linha do jogo -- é quando
	# menos se espera um travamento, logo na primeira rodada do dia.
	_prewarm_fotos_do_ranking()
	camera_service = CameraService.new()
	CaixaPreta.jogo(self)
	camera_service.adormecida = entrada_segurada
	camera_service.enabled = camera_enabled
	camera_service.selected_index = camera_index
	camera_service.mirrored = camera_mirrored
	add_child(camera_service)
	medico = CameraDoctor.new()
	medico.connect("terminou", self, "_fim_do_exame")
	add_child(medico)
	sons.set_volumes(volume_musica, volume_efeitos)
	_aplicar_faixas()
	if ajustes_do_sensor_zerados:
		ajustes_do_sensor_zerados = false
		_show_notice("FIRMWARE NOVO: AJUSTES DO SENSOR VOLTARAM AO PADRÃO")
		_salvar()
	if _converteu_esquema:
		_converteu_esquema = false
		_salvar()
		_show_notice("CONFIGURAÇÃO DE PONTUAÇÃO ATUALIZADA")
	# A ARENA (lutador 3D) É MONTADA NO QUADRO SEGUINTE quando há
	# carregador: aqui ela pesava no mesmo quadro em que a cena do jogo é
	# criada — era o congelamento nos 86%.
	# O ENSAIO GERAL só acontece por baixo do carregador (que segura a
	# entrada). Aberto direto no editor, ninguém cobre a tela.
	if entrada_segurada:
		_ensaio = 0
	else:
		_montar_arena()
	_iniciar_serial()
	_entrar_em_abertura()
	# A música entra baixa por baixo da entrada e sobe na virada para a
	# abertura: a trilha crescendo é o que faz a entrada terminar em vez
	# de simplesmente parar. As deixas da entrada tocam por cima.
	sons.music(-30.0)
	set_process(true)

## 30 QUADROS NA BATIDA DA TV (build 130) — o método do Strike Kids GLES2.
##
## Os 30 quadros eram segurados pelo relógio do Godot (`target_fps`): ele
## dorme até completar 33 ms e entrega o quadro, mas a TV troca a imagem na
## batida DELA, e o quadro que chega logo depois de uma batida espera a
## seguinte — quadros de 1, 2 e 3 batidas misturados. A média dava 30, e o
## movimento "agarrava". Agora, na TV Box, cada quadro diz ao Android em
## que batida aparecer (plugin PunchQuadros, `QuadrosDaTv.java`): sempre
## duas batidas, uniforme do começo ao fim, e quem segura o jogo no ritmo é
## a própria tela (o relógio do Godot fica livre). Sem o plugin novo (APK
## antigo) ou numa TV Box sem o recurso, volta ao relógio do Godot.
var _ritmo_da_tv = false
var _conferir_ritmo_em = 4.0

func _ponte_dos_quadros() -> Object:
	if OS.get_name() != "Android" or not Engine.has_singleton("PunchQuadros"):
		return null
	return Engine.get_singleton("PunchQuadros")

func _ligar_ritmo_da_tv() -> void:
	Engine.target_fps = Perfil.FPS
	_ritmo_da_tv = false
	var ponte = _ponte_dos_quadros()
	if ponte == null:
		return
	# Sem `has_method`: no objeto do plugin ele responde "não" para tudo
	# (ver `CameraService`). Um APK com o plugin antigo devolve nulo.
	var batidas = int(round(60.0 / float(Perfil.FPS)))
	if ponte.call("definir_quadros", batidas) == true:
		_ritmo_da_tv = true
		Engine.target_fps = 0
		Diario.marca("TELA: %d quadros por segundo na batida da TV" % Perfil.FPS)

## O ritmo da TV continua de pé? Uma TV Box sem `presentation_time` só
## descobre no primeiro quadro: aí o jogo volta ao relógio do Godot.
func _conferir_ritmo_da_tv() -> void:
	if not _ritmo_da_tv or animation_time < _conferir_ritmo_em:
		return
	_conferir_ritmo_em = animation_time + 5.0
	var ponte = _ponte_dos_quadros()
	if ponte != null and ponte.call("quadros_falharam") == true:
		_ritmo_da_tv = false
		Engine.target_fps = Perfil.FPS
		Diario.marca("TELA: sem presentation_time — 30 quadros pelo relógio do Godot")

## Para a Central: como os quadros estão sendo segurados.
func ritmo_de_quadros() -> String:
	var ponte = _ponte_dos_quadros()
	if _ritmo_da_tv and ponte != null:
		return str(ponte.call("ritmo_de_quadros"))
	return "%d quadros pelo relógio do Godot" % Perfil.FPS

## Mantém o quadro lógico em 1080x1920 e deixa o Godot calcular a escala
## final. Não aplicamos margem nem reduzimos o nó raiz: em uma tela 9:16 o
## jogo ocupa todos os pixels, sem a moldura que a primeira correção criou.
## Em outra proporção, `KEEP` preserva o desenho sem zoom, corte ou deformação.
func _configurar_enquadramento_universal() -> void:
	# Na Smart Pro o jogo vive num Viewport vertical e a cena externa gira
	# o quadro inteiro. Alterar a Window aqui recolocaria o Android no modo de
	# compatibilidade pequeno que este adaptador existe para evitar.
	if _em_viewport_proprio():
		rect_pivot_offset = Vector2.ZERO
		rect_scale = Vector2.ONE
		rect_position = Vector2.ZERO
		return
	if TelaGirada.girada():
		# A Smart Pro recusa um framebuffer 1080x1920 e o reduz no centro.
		# Mantemos a janela em 1920x1080 e giramos esta cena 1080x1920.
		Compat.enquadrar(get_tree(), Vector2(1920, 1080))
	else:
		Compat.enquadrar(get_tree(), TELA)
	rect_pivot_offset = Vector2.ZERO
	rect_scale = Vector2.ONE
	if TelaGirada.girada():
		# 1080x1920 rotacionado -90 graus ocupa exatamente 1920x1080.
		anchor_left = 0.0
		anchor_top = 0.0
		anchor_right = 0.0
		anchor_bottom = 0.0
		rect_size = TELA
		rect_rotation = -90.0
		rect_position = Vector2(0.0, 1080.0)
	else:
		rect_rotation = 0.0
		rect_position = Vector2.ZERO

## O jogo vive no Viewport vertical do carregador (e não direto na janela)?
func _em_viewport_proprio() -> bool:
	return get_viewport() != get_tree().root

func _ponto_da_tela_para_o_jogo(ponto: Vector2) -> Vector2:
	# No Viewport o contêiner já entrega o ponto no espaço do jogo.
	if TelaGirada.girada() and not _em_viewport_proprio():
		# Inversa de: tela = (jogo.y, 1080 - jogo.x).
		return Vector2(TELA.x - ponto.y, ponto.x)
	return ponto

## PÕE O LUTADOR NA ARENA.
##
## O CORPO É CONSTRUÍDO UMA VEZ, no arranque, e nunca no meio de uma
## rodada: montar malha durante o jogo é engasgo garantido, e é
## justamente no primeiro soco que ele apareceria.
##
## O LUTADOR É UMA FOLHA DE NOVE POSES DESENHADAS. Ela viaja no pacote
## como qualquer outro recurso e é carregada uma vez aqui; o que a
## transforma num lutador que se mexe é o movimento procedural de
## `Lutador3D` — recuo, cambaleio, tombo, respiração — e não uma
## animação gravada. Ver `docs/ARENA.md`.
func _montar_arena() -> void:
	if arena == null:
		return
	arena.qualidade = desempenho.qualidade
	if arena.instalar():
		arena.aplicar_degrau(degrau_grafico)
		arena.preparar()
		# Por baixo do carregador o aquecimento é o ENSAIO, em etapas (ver
		# `_passo_do_ensaio`). Aberto direto no editor, aquece de uma vez.
		if not entrada_segurada:
			arena.aquecer()
	else:
		push_warning("Arena: o lutador subiu sem todas as poses.")

## A ARENA SÓ EXISTE NAS TELAS EM QUE APARECE.
##
## Fora daqui o `Viewport` fica com o desenho DESLIGADO — não é uma
## imagem escondida, é uma imagem que não chega a ser calculada. Numa TV
## Box isso é a diferença entre o mundo 3D custar o dia inteiro e custar
## só os segundos em que alguém está olhando para ele. A tabela de
## recordes (`ESPERA_DO_RANKING`) e a Central também não o querem: ali
## a moldura já saiu da tela.
func _arena_no_ar() -> bool:
	# a prova do fim do ensaio, atrás do carregador (ver `_passo_da_prova`)
	if _prova >= 0:
		return true
	if central_aberta or intro_active:
		return false
	if _tabela_no_ar():
		return false
	# NA HORA DA FOTO A ARENA NÃO APARECE — e era desenhada assim mesmo,
	# disputando a placa de vídeo com a prévia da câmera. Ela liga logo
	# depois do clique (até a build 118, a 0,7 s da cortina): tem mais de um
	# segundo de quadros escondidos para assentar (lutador posado,
	# partículas, primeira imagem) antes de a cortina a revelar.
	if state == GameDef.State.COUNTDOWN:
		return pose_finished
	return state in [GameDef.State.ARMED, GameDef.State.MEASURING, GameDef.State.RESULT]

## O FOCO DO JOGO E O BOTÃO DE VOLTAR DO CONTROLE.
##
## Perder o foco é o Android pondo uma janela na frente (permissão USB,
## permissão de câmera): o Porteiro suspende tudo que fala com USB até ela
## fechar. Voltar (controle remoto) e fechar a janela saem pelo caminho
## rápido de `_sair_do_jogo`.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_FOCUS_OUT, NOTIFICATION_APP_PAUSED:
			Porteiro.foco(false)
		NOTIFICATION_WM_FOCUS_IN, NOTIFICATION_APP_RESUMED:
			Porteiro.foco(true)
			# Voltou de uma janela do Android (ou a TV Box acordou): a
			# câmera confere na hora se está viva e se já foi autorizada.
			if camera_service != null:
				camera_service.ao_voltar()
			# De volta da página "sobrepor" (ou da tela da TV): a
			# Central confere de novo se a TV já abre o jogo sozinha.
			if central_aberta:
				_inicio_estado = InicioDaTv.abrir_ao_ligar()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Na Central o VOLTAR fecha a Central (o teclado já cuida).
			if central_aberta or calib_ativo:
				return
			_sair_do_jogo()
		NOTIFICATION_WM_QUIT_REQUEST:
			_sair_do_jogo()

var _saindo = false
## Quando câmera/Arduino podem começar (depois do carregamento) e quando o
## diário da inicialização é dado por concluído (se nada travou até lá).
var _perifericos_em = 0.0
var _diario_fecha_em = -1.0
var _vida_do_fundo = -1.0

## SAIR SEM TRAVAR.
##
## Antes a saída fechava porta e câmera ESPERANDO cada uma (dentro do
## `_exit_tree`), e na TV Box uma delas às vezes não voltava: a tela
## congelava no último quadro e era preciso desligar a máquina. Agora os
## aparelhos são soltos em segundo plano, o disco é gravado (a única
## espera que importa) e, no Android, o processo é encerrado na hora.
func _sair_do_jogo() -> void:
	if _saindo:
		return
	_saindo = true
	set_process(false)
	sons.silence()
	if camera_service != null:
		camera_service.soltar_para_sair()
	if link != null:
		link.soltar_para_sair()
	SettingsStore.encerrar()
	if OS.get_name() == "Android":
		OS.kill(OS.get_process_id())
		return
	get_tree().quit()

func _exit_tree() -> void:
	if _saindo:
		return
	# A THREAD DA ENUMERAÇÃO FECHA PRIMEIRO, e antes de o `link` sumir:
	# ela está falando com ele. Aqui — e só aqui — vale esperar, porque
	# não há mais quadro para estragar.
	if link != null:
		link.close_port()
		# A ponte por processo tem um ajudante do lado de fora: fechar a
		# porta nao basta, o processo precisa ir junto. Sem isto o jogo
		# fecha e deixa um PowerShell segurando a COM -- e a proxima
		# partida nao consegue abrir a porta da propria maquina.
		link.encerrar()
	# A ÚLTIMA GRAVAÇÃO NÃO PODE FICAR NO AR. Mexer num ajuste e fechar a
	# máquina em seguida perderia a mudança se ninguém esperasse o disco.
	SettingsStore.encerrar()
	_photo_cache.clear()

## Um lugar só onde os parâmetros da curva são saneados.
##
## Os oito níveis têm faixas fixas, então não há mais limite ajustável
## para arrumar: o que precisa de saneamento é a curva, e ela é a mesma
## que a Central desenha, que o placar usa e que o firmware recebe. Uma
## passagem só por `ScoreCurve.sanitize` mantém as três concordando.
## O SOCO TEM DE ATRAVESSAR O FEIXE EM ATÉ 15 ms.
##
## Com a palheta de 20 mm, 15 ms são 1,33 m/s. Abaixo disso não é soco, é
## empurrão: antes o piso de fábrica era 0,30 m/s (66 ms de bloqueio), e
## qualquer encostada virava ponto. O piso nunca desce deste valor — nem
## pela Central, nem pela escala automática —, e a placa recebe o mesmo
## número na CONFIG, recusando o bloqueio lento como FRACO lá mesmo.
const BLOQUEIO_MAXIMO_S = 0.015

func _piso_do_bloqueio() -> float:
	return sensor_raio / BLOQUEIO_MAXIMO_S

func _aplicar_faixas() -> void:
	hit_min_speed = max(hit_min_speed, _piso_do_bloqueio())
	hit_max_speed = max(hit_max_speed, hit_min_speed + 1.5)
	var cfg = ScoreCurve.sanitize(
		hit_min_speed, hit_max_speed, score_contraste, score_dead_zone, score_ref_speed
	)
	hit_min_speed = cfg["min_speed"]
	hit_max_speed = cfg["max_speed"]
	score_contraste = cfg["contraste"]
	score_dead_zone = cfg["dead_zone"]
	score_ref_speed = cfg["ref_speed"]
	# O PULSO MÍNIMO É CONSEQUÊNCIA, NÃO ESCOLHA.
	#
	# Ele é o único ajuste do sensor que não descreve a montagem: descreve
	# o que a montagem IMPLICA. Largura da palheta e teto de velocidade
	# são medidos; o pulso sai deles por divisão. Deixá-lo como um passo
	# de − e + ao lado dos outros foi o que permitiu que a calibração
	# escrevesse gravidades num campo de milissegundos e estrangulasse a
	# máquina em silêncio — ver `Calibracao`.
	#
	# Recalculando aqui, junto de toda mudança de faixa ou de palheta, o
	# número nunca mais pode ficar para trás do resto da configuração.
	sensor_pulso_ms = ArduinoProtocol.pulso_minimo_ms(sensor_raio, hit_max_speed)

## O SOCO DE REFERÊNCIA EM m/s, sempre — nunca o zero que quer dizer
## "automático".
##
## `score_ref_speed` guarda 0 enquanto ninguém escolheu, e nesse caso é a
## curva que decide onde a âncora cai. Mas a tela precisa de um número
## para desenhar, e o passo de − e + precisa de um número de onde partir:
## os dois perguntam aqui e recebem exatamente o valor que a pontuação
## vai usar. Uma fonte só evita a discórdia clássica — a Central
## mostrando um número e o placar usando outro.
func _referencia_efetiva() -> float:
	return float(ScoreCurve.sanitize(
		hit_min_speed, hit_max_speed, score_contraste, score_dead_zone, score_ref_speed
	)["ref_speed"])

## A melhor marca da casa. Sai do topo do ranking, e não de uma variável
## paralela — duas fontes para o mesmo número é como elas divergem.
func _melhor() -> int:
	return RankingStore.best(ranking)

## Insere uma pontuação e devolve a posição conquistada (1 a 5), ou 0 se
## ela não foi boa o bastante para entrar na lista.
func _entrar_no_ranking(pontos: int, foto := "", origem := "SENSOR") -> int:
	var inserted = RankingStore.insert(ranking, pontos, foto, origem)
	Compat.atribuir(ranking, inserted["entries"])
	for path in inserted["dropped_photos"]:
		RankingStore.delete_photo(path)
	return int(inserted["position"])

## ONDE O SOCO ATERRISSA NA TELA.
##
## Antes era o saco de pancadas desenhado que dizia o ponto. Sem ele, o
## alvo é o próprio visor: é dele que saem as ondas, as faíscas e o
## clarão, e é para ele que a tela de espera chama o punho. Um lugar só,
## para que efeito e imagem nunca discordem.
func _alvo() -> Vector2:
	return ALVO_DO_SOCO

# ======================================================================
# CICLO
# ======================================================================
func _process(delta: float) -> void:
	if _diario_fecha_em >= 0.0 and animation_time >= _diario_fecha_em:
		_diario_fecha_em = -1.0
		Diario.pronto()
	# O impacto não suspende mais a UI, partículas e relógios da rodada.
	# O clarão/tremor já comunicam a pancada sem congelar a tela inteira.
	hitstop_left = max(0.0, hitstop_left - delta)
	_contar_ok_segurado(delta)
	if _ensaio >= 0:
		_passo_do_ensaio()
	# A gravação pendente sai assim que a anterior termina, e nunca no
	# quadro em que ela foi pedida. Ver `SettingsStore.save_data_async`.
	SettingsStore.bombear()
	_conferir_ritmo_da_tv()
	if _gravar_starts_em >= 0.0 and animation_time >= _gravar_starts_em:
		_gravar_starts_em = -1.0
		_salvar()
	# Algumas fotos por quadro, se houver faxina aberta. Sem faxina, não
	# custa nada; com faxina, o jogo continua aceitando soco e START.
	faxina.passo()
	_colher_fotos_decodificadas()
	if not entrada_segurada:
		desempenho.medir(delta)
		_medir_a_luta(delta)
	# O PASSO DO JOGO NÃO É MAIS O TEMPO CRU DO QUADRO.
	#
	# Havia aqui um teto e mais nada: `min(delta, 0.1)`. Ele resolvia o
	# caso do soluço isolado — um quadro de meio segundo não vira meio
	# segundo de jogo de uma vez — e não resolvia o caso que a queixa
	# descrevia, que é outro e é o comum: o tempo do quadro CHACOALHA
	# alguns décimos de milissegundo para cima e para baixo mesmo numa
	# máquina folgada, e com vsync numa máquina apertada chacoalha entre
	# 16,7 e 33,3 ms. Um teto não vê nada disso passar. O olho vê tudo,
	# e chama de "movimento não natural".
	#
	# `Ritmo` faz as três coisas: descarta o soluço, encaixa o quadro no
	# múltiplo do relógio da tela e suaviza o que sobrou com uma dívida
	# limitada, para o jogo ficar liso SEM atrasar. A explicação inteira
	# está lá, incluindo por que a média sozinha seria uma armadilha.
	#
	# `desempenho.medir` continua recebendo o delta CRU, logo acima: um
	# vigia que olhasse para o tempo já suavizado não enxergaria o
	# engasgo que ele existe para combater.
	var passo = ritmo.passo(delta)
	# A serial recebe prioridade no começo do quadro. A câmera e a arena
	# podem custar milissegundos; o evento físico não deve esperar por elas.
	animation_time += passo
	state_time += passo
	_poll_serial(passo)
	# O cenário é a camada mais cara do jogo; quando a máquina aperta, ela
	# encolhe junto com os efeitos.
	ArcadeStage.definir_enfeite(desempenho.qualidade)
	# A MOLDURA DE LED NÃO ENCOLHIA NUNCA. Cem e tantas lâmpadas, três
	# desenhos cada, em toda tela do jogo, do início ao fim — o único
	# enfeite que ficava de fora do vigia de desempenho.
	moldura.qualidade = desempenho.qualidade
	# E OS ARCOS TAMBÉM. Eram a última camada cara que nunca encolhia:
	# 96 segmentos com borda lisa, do anel de 1300 pixels ao de 90, em
	# todo quadro do impacto. Ver `Traco.arco`.
	Traco.definir_qualidade(desempenho.qualidade)
	_passo_do_cambaleio(passo)
	if arena != null:
		arena.qualidade = desempenho.qualidade
		arena.ligar(_arena_no_ar())
		arena.avancar(passo)
		if arena.baque_na_lona():
			# O BAQUE: a queda soa quando as costas batem na lona.
			sons.play("arena_queda", 0.0)
			tremor = max(tremor, 16.0)
		if arena.tela_atingida():
			# O nocaute vem primeiro: a luva final também chega na espera
			# do soco, quando a vida do jogador acaba.
			if _ko_a_caminho >= 0.0:
				_levar_ko()
			elif state == GameDef.State.ARMED:
				_levar_soco_na_tela()
	_socorro_da_camera(passo)
	if camera_service != null:
		camera_service.definir_ritmo(_ritmo_da_camera())
		camera_service.janelas_liberadas = state == GameDef.State.IDLE \
			and not intro_active and not central_aberta and not entrada_segurada
	_laco_de_atracao(passo)
	zoom_impacto = lerp(zoom_impacto, zoom_alvo, clamp(passo * 7.0, 0.0, 1.0))
	if abs(zoom_impacto - 1.0) < 0.002 and is_equal_approx(zoom_alvo, 1.0):
		zoom_impacto = 1.0
	fx.atualizar(passo)
	# Poeira dourada subindo do rodapé, só na tela de espera.
	fx.brisa(
		"abertura", Rect2(120.0, TELA.y + 10.0, 840.0, 40.0), Compat.cor(Paleta.AMBAR, 0.30), 4.0,
		state == GameDef.State.IDLE and not intro_active and not central_aberta
	)
	# O FUNDO ANDA NO RELÓGIO DO JOGO, e não num relógio próprio.
	#
	# Ele tinha o seu `_process`, com a sua conta de delta e o seu teto.
	# Dois relógios para a mesma cena é como eles divergem: bastava um
	# quadro engasgado cair de um lado e não do outro para a poeira do
	# fundo andar um tanto e o resto da tela outro — e é justamente no
	# fundo, com coisa se movendo devagar e em linha reta, que essa
	# diferença aparece mais. Agora é um relógio só, o suavizado.
	fundo.avancar(passo)
	# Na luta o fundo só é desenhado em volta da arena (ver
	# `PunchBackground.recortar`).
	var arena_na_tela = arena != null and arena.ativa() and _arena_no_ar() \
		and state != GameDef.State.COUNTDOWN
	fundo.recortar(ArenaQuadro.MOLDURA if arena_na_tela else Rect2())
	var vida_do_fundo = 1.0 if state == GameDef.State.IDLE else 0.35
	if not is_equal_approx(vida_do_fundo, _vida_do_fundo):
		_vida_do_fundo = vida_do_fundo
		fundo.vida(vida_do_fundo)
	_posicionar_escudo()
	_passo_das_moedas(passo)
	moldura.avancar(passo)
	letreiro_do_nome.avancar(passo)
	tremor = max(0.0, tremor - passo * 26.0)
	clarao = max(0.0, clarao - passo * 2.6)
	if transicao >= 0.0:
		transicao += passo
		if not _troca_pendente.empty() and transicao >= TRANSICAO_DURACAO * CORTINA_FECHADA:
			var troca = _troca_pendente
			_troca_pendente = ""
			call(troca)
		if transicao > TRANSICAO_DURACAO:
			transicao = -1.0
	if _troca >= 0.0:
		_troca += passo
		if _troca > TROCA_DURACAO:
			_troca = -1.0
	if pancada_tempo >= 0.0:
		pancada_tempo += passo
		# O zoom volta ao normal assim que o estrelão passa da metade.
		if pancada_tempo > ImpactDirector.PANCADA_DURACAO * 0.5:
			zoom_alvo = 1.0
		if pancada_tempo > ImpactDirector.PANCADA_DURACAO:
			pancada_tempo = -1.0

	if notice_left > 0.0:
		notice_left -= passo
	else:
		notice = ""
	if not confirm_action.empty() and animation_time > confirm_until:
		confirm_action = ""

	if central_aberta:
		_processar_calibracao(passo)
	if not central_aberta:
		match state:
			GameDef.State.IDLE:
				_processar_abertura(passo)
			GameDef.State.COUNTDOWN:
				_processar_contagem(passo)
			GameDef.State.ARMED:
				_processar_armado(passo)
			GameDef.State.MEASURING:
				if state_time >= GameDef.IMPACTO_DURACAO:
					# UM CAMINHO SÓ: todo soco vai para o resultado.
					# Quem decide se ainda há outro é o próprio resultado,
					# depois de mostrar este. Ver `_processar_resultado`.
					_entrar_em_resultado()
			GameDef.State.RESULT:
				_processar_resultado(passo)
	# Segunda coleta, barata e sem avançar relógios: pega o HIT que chegou
	# enquanto câmera/arena eram atualizadas. É especialmente importante
	# no quadro em que a contagem muda para ARMED; o golpe posterior ao
	# sino já encontra o estado correto, sem esperar o próximo desenho.
	_poll_serial(0.0)
	update()

## Milissegundos entre quadros da webcam, conforme o que está na tela.
func _ritmo_da_camera() -> int:
	# Rápido (e em resolução cheia) só na contagem da foto e na Central.
	# No resto do tempo a imagem nem aparece: um quadro de vez em quando
	# só para saber que a câmera continua viva, em meia resolução.
	# FOTO TIRADA, CÂMERA DEVAGAR. Depois do clique a contagem ainda dura
	# 1,2 s e a cortina mais 0,6 s — e é aí que a arena 3D liga. A prévia
	# a 8 quadros por segundo (cópia de 640x480 subindo para a placa de
	# vídeo a cada quadro) disputava a Mali-450 com o 3D bem na cortina, e
	# a cortina engasgava.
	if central_aberta or (state == GameDef.State.COUNTDOWN and not pose_finished):
		return Perfil.CAMERA_CONTAGEM_MS
	if state == GameDef.State.IDLE:
		return 1500
	return 3000

## O RITMO DA LUTA, PARA A CENTRAL. O "quadros por segundo" da Central é
## medido com ela aberta — sem a arena 3D no ar, que é justamente o que
## pesa. Aqui fica guardado como foi a última luta de verdade (do ringue ao
## resultado): quadros por segundo, pior quadro e a escala do 3D usada.
var _luta_tempo := 0.0
var _luta_quadros := 0
var _luta_pior := 0.0
var _luta_resumo := "ainda sem luta medida"
var _luta_custos := ""
## ONDE O QUADRO DA LUTA GASTA O TEMPO (build 206), para a Central: a
## lógica do jogo no processador, e a placa de vídeo no 3D (arena) e no 2D
## (a tela de pé), mais quantas chamadas de desenho cada um pediu. Sem
## isto, "está lento" não diz se é o processador ou a placa que aperta.
## (No Godot 3 o tempo da placa de vídeo não é medido: ficam a lógica e as
## chamadas de desenho de cada parte.)
var _luta_logica := 0.0
var _luta_desenhos_3d := 0
var _luta_desenhos_2d := 0

## O DEGRAU DO GRÁFICO DA ARENA (ver `Arena3D.DEGRAUS`), escolhido pelo
## próprio jogo luta a luta e guardado. Cada build nova recomeça do degrau
## inicial do perfil (`Perfil.degrau_inicial`) e reavalia — a primeira vez
## ainda no carregador (`_passo_da_prova`), antes da primeira luta.
var degrau_grafico = Perfil.degrau_inicial()
## A build em que `degrau_grafico` foi medido.
var degrau_da_build = Versao.NUMERO
## A prova do carregador mediu que descer não deixa a luta mais rápida
## (o que pesa é o processador): a luta não tira nada sozinha.
var degrau_travado = false

func _aplicar_degrau() -> void:
	if arena == null or arena.degrau == degrau_grafico:
		return
	# Nenhum degrau troca luz nem sombra (build 208): não há shader novo
	# para compilar, e o degrau entra sem aquecer nada. O tamanho e o
	# antisserrilhado esperam a arena sair da tela (`Arena3D.ligar`).
	arena.aplicar_degrau(degrau_grafico)

## Uma luta abaixo da meta de quadros (85% de 30 na placa leve) desce o
## gráfico um degrau. Só desce: subir e descer a cada luta faria o jogo
## trocar de cara toda hora. E a luta só tira os fachos
## (`Arena3D.DEGRAU_DA_LUTA`): encolher o 3D é decisão da prova do
## carregador, que mede se adianta (build 126).
## Medido EM JANELAS DE 4 s DURANTE A LUTA (build 207), e não só no fim
## dela: na primeira luta numa TV Box fraca o gráfico já se acerta em
## poucos segundos, em vez de a luta inteira andar travada.
const JANELA_DO_DEGRAU := 4.0
var _janela_tempo := 0.0
var _janela_quadros := 0

func _ajustar_degrau(qps: float, duracao: float) -> void:
	if duracao < JANELA_DO_DEGRAU - 0.01 or degrau_grafico >= Arena3D.DEGRAU_DA_LUTA or degrau_travado:
		return
	# O degrau anterior (tamanho ou antisserrilhado) só entra na próxima
	# luta: esta janela ainda mediu o gráfico antigo, e descer de novo por
	# ela levaria a arena ao último degrau sem necessidade.
	if arena != null and arena.degrau_pendente():
		return
	var meta = float(Perfil.fps())
	if qps >= meta * 0.85:
		return
	var antes = degrau_grafico
	degrau_grafico = Arena3D.DEGRAU_DA_LUTA
	Diario.marca("GRÁFICO: luta a %.0f qps (meta %.0f) — degrau %d → %d (%s)" % [
		qps, meta, antes, degrau_grafico, Arena3D.DEGRAUS[degrau_grafico]])
	_aplicar_degrau()
	_salvar()

func _medir_a_luta(delta: float) -> void:
	var lutando = state in [GameDef.State.ARMED, GameDef.State.MEASURING, GameDef.State.RESULT]
	if lutando:
		_luta_tempo += delta
		_luta_quadros += 1
		_luta_pior = max(_luta_pior, delta)
		# a janela do degrau não conta o primeiro segundo do ringue (a
		# arena ainda esquentando atrás da cortina)
		if state != GameDef.State.ARMED or state_time > 1.0:
			_janela_tempo += delta
			_janela_quadros += 1
			if _janela_tempo >= JANELA_DO_DEGRAU:
				_ajustar_degrau(float(_janela_quadros) / _janela_tempo, _janela_tempo)
				_janela_tempo = 0.0
				_janela_quadros = 0
		_luta_logica += Performance.get_monitor(Performance.TIME_PROCESS)
		if arena != null:
			_luta_desenhos_3d += arena.get_render_info(Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		_luta_desenhos_2d += get_viewport().get_render_info(Viewport.RENDER_INFO_2D_DRAW_CALLS_IN_FRAME)
	elif _luta_quadros > 30:
		var qps = float(_luta_quadros) / max(_luta_tempo, 0.001)
		var q = float(_luta_quadros)
		_luta_resumo = "última luta: %.0f quadros por segundo  •  pior %.0f ms  •  janela %dx%d" % [
			qps, _luta_pior * 1000.0, Perfil.janela().x, Perfil.janela().y]
		_luta_custos = "por quadro: lógica %.1f ms  •  desenhos 3D %d + 2D %d  •  arena %dx%d" % [
			_luta_logica / q * 1000.0, int(_luta_desenhos_3d / q), int(_luta_desenhos_2d / q),
			int(arena.size.x) if arena != null else 0, int(arena.size.y) if arena != null else 0]
		Diario.marca("LUTA MEDIDA: %s  •  %s  •  degrau %d" % [_luta_resumo, _luta_custos, degrau_grafico])
		_janela_tempo = 0.0
		_janela_quadros = 0
		_luta_logica = 0.0
		_luta_desenhos_3d = 0
		_luta_desenhos_2d = 0
		_luta_tempo = 0.0
		_luta_quadros = 0
		_luta_pior = 0.0

func soltar_entrada() -> void:
	Diario.marca("JOGO: fim do ensaio")
	_encerrar_ensaio()
	entrada_segurada = false
	Diario.marca("JOGO: liberado (abertura na tela)")
	# Arduino e câmera só DEPOIS da animação de abertura (~5,5 s): o
	# Arduino aos 6 s, a câmera aos 7 s. A luva da entrada anda sozinha.
	_perifericos_em = animation_time + 6.0
	_diario_fecha_em = animation_time + 90.0
	# SÓ AGORA câmera e Arduino começam (e as janelas de permissão, se
	# forem necessárias): o carregamento já terminou.
	if camera_service != null:
		camera_service.acordar()
	intro_time = 0.0
	ritmo = Ritmo.new()

func _processar_abertura(delta: float) -> void:
	_vigiar_saco_recolhido(delta)
	if intro_active and entrada_segurada:
		return
	if intro_active:
		var antes = intro_time
		intro_time += delta
		# As deixas sonoras vêm da mesma tabela que desenha a entrada.
		# Ler o intervalo (antes, agora] em vez de "passou de" é o que
		# impede uma deixa de sumir num quadro longo ou tocar duas vezes.
		for marca in ArcadeStage.intro_cues(antes, intro_time):
			sons.play(marca["cue"], marca["db"])
		# O soco da entrada sacode a máquina e cospe faíscas de verdade,
		# com o mesmo sistema do soco do jogador: uma entrada que promete
		# um impacto tem de entregar o impacto.
		if antes < ArcadeStage.T_SOCO and intro_time >= ArcadeStage.T_SOCO:
			tremor = 34.0
			clarao = 0.60
			fx.faiscas(ArcadeStage.SOCO, 26, Paleta.AMBAR, 1250.0)
			fx.onda(ArcadeStage.SOCO, 60.0, 620.0, Paleta.CREME, 12.0, 0.55)
			fx.poeira(ArcadeStage.SOCO + Vector2(0.0, 180.0), 14, Compat.cor(Paleta.AMBAR, 0.35), 380.0)
		if antes < ArcadeStage.T_MORPH and intro_time >= ArcadeStage.T_MORPH:
			sons.music(-16.0)
		if intro_time >= ArcadeStage.INTRO_SECONDS:
			intro_active = false
			# A abertura ENTRA JÁ NO AR, e não esmaecendo do zero. A
			# entrada acaba de pousar o emblema e o letreiro exatamente
			# onde a abertura os desenha; se ela ainda por cima começasse
			# com o seu próprio esmaecer, o quadro seguinte à entrada
			# seria um piscar — a única emenda visível do filme.
			state_time = 0.5
			# A vinheta já pousou o emblema e o nome nas coordenadas finais.
			# Uma segunda animação de montagem fazia todos os elementos serem
			# reposicionados e rasterizados juntos no quadro mais caro da
			# abertura. A tela principal nasce pronta nessa mesma posição.
			abertura_chegada = 1.0
		return
	abertura_chegada = min(1.0, abertura_chegada + delta * 2.2)
	if aviso_de_credito >= 0.0:
		aviso_de_credito += delta
		if aviso_de_credito > 2.6:
			aviso_de_credito = -1.0

## ABRIR O JOGO AO LIGAR A TV (build 133, o padrão do Strike Kids 8.8).
##
## O jogo NÃO pede mais para ser a tela inicial da TV (até a 132 pedia, na
## tela de espera): quem o abre ao ligar é o aviso de "ligou" do Android ou
## o AUTO START, e a TV Box nunca mais pergunta "app padrão" (ver
## `InicioDaTv`). Na Central: "sim", "sobrepor" ou "" (fora da TV Box), e
## o que o último pedido abriu ("-" = nenhum ainda).
var _inicio_estado = ""
var _inicio_passo = "-"

func _processar_contagem(delta: float) -> void:
	# A POSE INTEIRA ACONTECE SOBRE IMAGEM AO VIVO — OU NÃO ACONTECE.
	#
	# A câmera estar viva no instante do START não garante que ela
	# continue viva três segundos depois: a webcam engasga trocando a
	# exposição, o cabo dá um tranco, a ponte religa. Quando isso
	# acontecia no meio da contagem, o relógio seguia correndo em cima da
	# última imagem que existiu — a pessoa via a própria cara PARADA na
	# tela até a foto sair, e a foto era daquele quadro velho.
	#
	# Agora o relógio da pose PARA junto com a imagem e volta a andar
	# quando ela volta. A contagem não pula números, a pose não é gasta
	# esperando, e a foto é sempre de um quadro de agora.
	# A câmera nunca segura o relógio da partida. Se o quadro estiver vivo,
	# a foto entra; se não estiver, o ranking usa o avatar e todo o restante
	# do jogo segue no mesmo tempo, sem aviso de erro para o jogador. A
	# única espera é a da webcam CONECTADA que ainda está abrindo, com prazo
	# (`_esperando_a_camera`).
	if _esperando_a_camera(delta):
		return
	if not pose_finished and _pose_perdeu_a_imagem(delta):
		Diario.marca("JOGO: a imagem da câmera caiu na pose — rodada sem foto, direto para o ringue")
		pose_finished = true
		result_photo_path = ""
		_recolhendo_saco = false
		if camera_service != null:
			camera_service.fechar_obturador()
		countdown_left = min(countdown_left, -1.2)
	if _recolhendo_saco:
		if _saco_recolhido():
			_recolhendo_saco = false
		else:
			return
	countdown_left -= delta
	# O OBTURADOR ABRE NA RETA FINAL, NÃO NA CONTAGEM INTEIRA.
	#
	# Antes `abrir_obturador()` era chamado lá no INÍCIO da contagem (nos
	# três segundos inteiros de "3-2-1"), com uma janela de 3,2 s — e o
	# obturador guarda o quadro de MAIOR CONTRASTE visto na janela toda,
	# não o mais recente. Isso significa que uma foto tirada no instante
	# em que a pessoa ainda está se ajeitando na frente da câmera — mal
	# chegou, luz de fundo mudando — podia vencer a pose final só por ter
	# mais contraste, mesmo a pessoa tendo se aprumado direito no segundo
	# seguinte. É exatamente "não capta se mudou depois do segundo 2".
	#
	# A pose que importa é a de QUANDO A CONTAGEM ACABA, e só ela. Abrindo
	# o obturador só na JANELA_TARDIA_OBTURADOR_SEGUNDOS final — meio
	# segundo antes de zerar —, o "melhor quadro" só pode vir de dentro
	# desse meio segundo: o suficiente para não perder a foto por um
	# único quadro escuro bem na hora, pouco o bastante para nunca mais
	# escolher uma pose de segundos atrás.
	if not pose_finished and not _obturador_tardio_aberto and camera_service != null \
			and countdown_left <= JANELA_TARDIA_OBTURADOR_SEGUNDOS:
		_obturador_tardio_aberto = true
		camera_service.abrir_obturador(int(JANELA_TARDIA_OBTURADOR_SEGUNDOS * 1000.0) + 250)
	if not pose_finished and countdown_left <= 0.0:
		pose_finished = true
		result_photo_path = camera_service.capture_photo() if camera_service != null else ""
		if not result_photo_path.empty() and camera_service.ultima_foto != null:
			# A textura sai da imagem que a câmera acabou de entregar, e
			# não do arquivo recém-gravado: ler o disco de volta no mesmo
			# quadro é o que fazia a imagem sumir e voltar no obturador.
			_photo_cache[result_photo_path] = Compat.textura(
				camera_service.ultima_foto
			)
		clarao = 0.65
		sons.play("shutter", -5.0)
		# FOTO TIRADA. O saco continua EM CIMA: ele só desce quando a
		# cena do ringue entrar (ver logo abaixo).
		return
	var atual = int(max(0, int(ceil(countdown_left))))
	if atual > 0 and atual < last_count:
		last_count = atual
		sons.play("count")
		sons.duck(8.0, 0.5)
	if countdown_left <= -1.2 and _troca_pendente.empty():
		# PRIMEIRO A CORTINA, DEPOIS O RINGUE. A tela da luta só entra no
		# meio da cortina, com a tela toda coberta (ver `_trocar_com_cortina`).
		_trocar_com_cortina("_entrar_no_ringue")

## A CENA DO RINGUE ENTRA E SÓ AGORA O SACO DESCE (3 s). O soco só é
## liberado com a placa confirmando o saco EMBAIXO (ver
## `_esperando_saco_no_ringue`). Chamada pela cortina, já fechada.
func _entrar_no_ringue() -> void:
	if state != GameDef.State.COUNTDOWN or central_aberta:
		return
	# A FOTO JÁ FOI TIRADA: o jogo para de ler a webcam durante a luta
	# (ela continua aberta — ver `CameraService.descansar`) e volta a ler
	# no fim da rodada.
	if camera_service != null:
		camera_service.descansar()
	state = GameDef.State.ARMED
	state_time = 0.0
	espera_left = GameDef.ESPERA_DO_SOCO
	# O SINO TOCA QUANDO O RINGUE APARECE. Até a build 118 ele esperava o
	# saco terminar de descer (3 s com motor): o ringue entrava mudo e o
	# sino vinha depois, "atrasado". Agora a cortina abre com o sino e a
	# torcida; o "VAI!" (`_comecar_a_luta`) continua marcando a hora do soco.
	sons.play("round_bell", -2.0)
	sons.play("torcida_incentivo", -9.0)
	# A rodada nova começa sem golpe e sem saturação pendente.
	golpe_registrado = false
	socos.clear()
	saturacao_recente = ""
	_ultima_reacao = ""
	_soco_na_tela_em = _tempo_do_ataque()
	sons.music(-19.0)
	moldura.set_estado(LedFrame.ARMADA)
	_descida_cega_ate = -1.0
	# Cada descida começa sem arme e sem repouso medido.
	_placa_desarmou()
	_repouso_remedido = false
	_remedindo_repouso = false
	if _motor_em_uso():
		_lutar_quando_descer = true
		_pedir_descida_do_saco()
		_show_notice("PREPARE-SE: O SACO ESTÁ DESCENDO")
	elif saco.ligado and link != null and link.is_open():
		saco.exigir(SacoMotor.Onde.EM_BAIXO)
		_saco_descendo_desde = animation_time
		_descida_cega_ate = animation_time + float(saco.curso_ms + saco.pausa_ms) / 1000.0 + 0.3
		_lutar_quando_descer = true
		Diario.marca("SACO: descida pedida sem confirmação do motor (placa reconectando)")
		_show_notice("PREPARE-SE: O SACO ESTÁ DESCENDO")
	else:
		_lutar_quando_descer = false
		_comecar_a_luta()

## O SACO CHEGOU EMBAIXO (ou não há motor): agora vale soco.
##
## `pelo_soco`: a placa mediu um golpe com o saco já parado embaixo, antes
## do "VAI!". A luta começa com ele — sem armar de novo (a placa acabou de
## gastar o arme com esse golpe) e sem o "VAI!" por cima do impacto.
func _comecar_a_luta(pelo_soco := false) -> void:
	_lutar_quando_descer = false
	_remedindo_repouso = false
	# O ARME DA DESCIDA VALE. Armar de novo aqui zeraria, na placa, um
	# soco que estivesse passando pelo feixe neste exato instante.
	if not pelo_soco and not (_arme_enviado and _arme_confirmado):
		_armar_sensor_optico()
	espera_left = GameDef.ESPERA_DO_SOCO
	_soco_na_tela_em = _tempo_do_ataque()
	# O sino já tocou na entrada do ringue (`_entrar_no_ringue`).
	if not pelo_soco:
		sons.play("go")

## NO RINGUE, ESPERANDO O SACO DESCER. Devolve true enquanto o soco ainda
## não vale (o relógio da rodada fica parado e o lutador não ataca).
func _esperando_saco_no_ringue() -> bool:
	if not _lutar_quando_descer:
		return false
	if _descida_cega_ate >= 0.0:
		# A placa confirmou o motor no caminho: o resto é o ciclo normal.
		if _motor_em_uso() and saco.baixo_confirmado():
			_descida_cega_ate = -1.0
		elif animation_time < _descida_cega_ate:
			return true
		_descida_cega_ate = -1.0
		_comecar_a_luta()
		return false
	if not _motor_em_uso():
		_comecar_a_luta()
		return false
	if ciclo_saco == CicloSaco.TOPO_ANTES_DE_DESCER:
		if saco.topo_confirmado():
			saco.exigir(SacoMotor.Onde.EM_BAIXO)
			_saco_descendo_desde = animation_time
			_mudar_ciclo(CicloSaco.DESCENDO, "topo confirmado no ringue")
		elif saco.desistiu() or animation_time - _ciclo_desde > _teto_da_subida():
			_abortar_rodada_pelo_saco("O SACO NÃO VOLTOU PARA CIMA ANTES DE DESCER")
		return true
	if _esperando_o_saco():
		if state == GameDef.State.ARMED:
			_show_notice("PREPARE-SE: O SACO ESTÁ DESCENDO")
		return true
	_comecar_a_luta()
	return false

## O SOCO ESPERA O SACO CHEGAR EMBAIXO.
##
## Sem motor (ou motor desligado, placa sem motor, placa que não
## respondeu), não espera nada. Com motor, espera o saco parar embaixo e
## assentar — e nunca mais que o curso inteiro mais uma folga: um saco
## que não chega não pode prender a partida para sempre.
func _motor_em_uso() -> bool:
	return saco.ligado and saco.placa_tem_motor and link != null and link.is_open() \
		and _firmware_do_motor_ok()

## SÓ COM O FIRMWARE V10 O MOTOR ANDA. O V9 e anteriores usam o sensor de
## cima e entendem a configuração de outro jeito: com eles o jogo NÃO
## mexe no motor e a tela pede para gravar o V10.
func _firmware_do_motor_ok() -> bool:
	return _firmware_por_saco or _numero_do_firmware() >= FIRMWARE_DO_MOTOR

## A placa mandou a linha SACO (só o firmware de motor V10+ manda).
var _firmware_por_saco := false

## A espera do START acabou? Chegou em cima, ou não há mais motor com quem
## falar, ou passou o curso inteiro com folga — aí a rodada segue e a tela
## diz o que houve, em vez de prender o jogador.
func _saco_recolhido() -> bool:
	if not _motor_em_uso():
		return true
	if saco.topo_confirmado():
		return true
	if saco.desistiu() or animation_time - _recolhendo_desde > _teto_da_subida():
		_abortar_rodada_pelo_saco("O SACO NÃO CONFIRMOU QUE ESTÁ EM CIMA")
	return false

## Quanto esperar uma subida: o teto do firmware (curso + 50%) com folga.
func _teto_da_subida() -> float:
	return (saco.curso_sobe_ms + saco.pausa_ms) / 1000.0 + 3.0

## Quanto esperar a descida (o curso inteiro, com folga).
func _teto_da_descida() -> float:
	return (saco.curso_ms + saco.pausa_ms) / 1000.0 + 3.0

## Uma passagem do ciclo: guardada na caixa-preta (Diário) e no console.
func _mudar_ciclo(novo: int, motivo: String) -> void:
	if novo == ciclo_saco:
		return
	var linha = "SACO: %s -> %s (%s)" % [NOMES_DO_CICLO[ciclo_saco], NOMES_DO_CICLO[novo], motivo]
	print(linha)
	Diario.marca(linha)
	ciclo_saco = novo
	_ciclo_desde = animation_time

## A RODADA NÃO SEGUE ÀS CEGAS. Sem a confirmação do saco, devolve o
## crédito, manda o saco para cima e diz o motivo.
func _abortar_rodada_pelo_saco(motivo: String) -> void:
	print("SACO: rodada cancelada — " + motivo)
	Diario.marca("SACO: rodada cancelada — " + motivo)
	sons.play("error", -4.0)
	_devolver_credito()
	_entrar_em_abertura()
	_show_notice(motivo + " — CRÉDITO DEVOLVIDO • VEJA A CENTRAL, ABA SACO")

## FOTO TIRADA: o saco só desce de cima. Topo confirmado = desce já;
## senão sobe primeiro e a descida sai quando o topo for confirmado.
func _pedir_descida_do_saco() -> void:
	_saco_em_baixo_desde = -1.0
	if not _motor_em_uso():
		saco.exigir(SacoMotor.Onde.EM_BAIXO)
		_saco_descendo_desde = animation_time
		return
	if saco.topo_confirmado():
		saco.exigir(SacoMotor.Onde.EM_BAIXO)
		_saco_descendo_desde = animation_time
		_mudar_ciclo(CicloSaco.DESCENDO, "foto tirada, topo confirmado")
	else:
		saco.exigir(SacoMotor.Onde.EM_CIMA)
		_saco_descendo_desde = -1.0
		_mudar_ciclo(CicloSaco.TOPO_ANTES_DE_DESCER, "foto tirada, saco fora do topo")

## FIM DA PARTIDA (dois socos, nocaute, tempo, cancelada): o saco sobe.
func _subir_saco_no_fim(motivo: String) -> void:
	if ciclo_saco == CicloSaco.SUBINDO:
		return
	saco.exigir(SacoMotor.Onde.EM_CIMA)
	_mudar_ciclo(CicloSaco.SUBINDO, motivo)

func _esperando_o_saco() -> bool:
	if ciclo_saco == CicloSaco.TOPO_ANTES_DE_DESCER:
		return true
	if _saco_descendo_desde < 0.0 or not _motor_em_uso():
		return false
	if not saco.ligado:
		return false
	if not saco.baixo_confirmado():
		_saco_em_baixo_desde = -1.0
		_armar_na_descida()
		if saco.desistiu() or animation_time - _saco_descendo_desde > _teto_da_descida():
			_abortar_rodada_pelo_saco("O SACO NÃO CONFIRMOU QUE DESCEU")
		return true
	if _saco_em_baixo_desde < 0.0:
		_saco_em_baixo_desde = animation_time
	var parado_ha = animation_time - _saco_em_baixo_desde
	_preparar_o_feixe_embaixo(parado_ha)
	var surdo = _feixe_surdo_apos_parar()
	if parado_ha < surdo:
		return true
	# O "VAI!" É A PLACA PRONTA: espera o OK,ARM (com folga, para um OK
	# perdido no cabo não prender a partida — `_comecar_a_luta` arma de
	# novo nesse caso).
	if (_remedindo_repouso or not _arme_confirmado) and parado_ha < surdo + FOLGA_DO_ARME:
		return true
	_mudar_ciclo(CicloSaco.EM_BAIXO, "placa confirmou embaixo e o feixe voltou a ouvir")
	return false

## Quanto tempo o feixe fica surdo depois de o motor parar, pelo firmware.
func _feixe_surdo_apos_parar() -> float:
	if _numero_do_firmware() >= FIRMWARE_FEIXE_RAPIDO:
		return FEIXE_SURDO_V13
	return FEIXE_SURDO_V12

## O ARME SAI ENQUANTO O SACO DESCE (firmware V13).
##
## Só com a placa dizendo que o motor está DESCENDO: daí até o saco
## assentar embaixo, o feixe está surdo — é a placa que garante —, e
## nada pode gastar o arme antes do soco. Mandar o ARM antes disso (com o
## saco ainda parado em cima) deixaria o feixe ouvindo lá em cima, e um
## balanço qualquer gastaria o arme do primeiro soco.
func _armar_na_descida() -> void:
	if _arme_enviado or _numero_do_firmware() < FIRMWARE_FEIXE_RAPIDO:
		return
	if _pode_armar_agora():
		_armar_sensor_optico()

## O SACO PAROU EMBAIXO: o sensor fica pronto antes de o feixe voltar.
func _preparar_o_feixe_embaixo(parado_ha: float) -> void:
	if _numero_do_firmware() >= FIRMWARE_FEIXE_RAPIDO:
		# Desceu sem passar por "DESCENDO" (já estava embaixo): arma agora.
		if not _arme_enviado:
			_armar_sensor_optico()
		return
	# FIRMWARE V12: o repouso do feixe é medido de novo COM O SACO PARADO
	# EMBAIXO. A medida leva meio segundo e cabe inteira no tempo em que o
	# V12 ainda deixa o feixe surdo (0,9 s): não atrasa nada. Quando ela
	# termina (CALIBRATED), o arme sai — ver o "CALIBRATED" na serial.
	if _repouso_remedido or parado_ha < REMEDIR_REPOUSO_APOS:
		return
	_repouso_remedido = true
	if link != null and link.is_open() and firmware_optico_identificado:
		_remedindo_repouso = true
		_placa_desarmou()
		link.send_line("CALIBRATE")
		Diario.marca("SENSOR: repouso do feixe medido de novo com o saco embaixo (V12)")
	else:
		_armar_sensor_optico()

## O ARME SÓ SAI QUANDO NADA MAIS PODE GASTÁ-LO ANTES DO SOCO: fora da
## espera do saco, ou com a placa já descendo (feixe surdo até o saco
## assentar) ou parada embaixo.
func _pode_armar_agora() -> bool:
	if not _lutar_quando_descer:
		return true
	if not _motor_em_uso() or ciclo_saco != CicloSaco.DESCENDO:
		return false
	if saco.relatos_desde_o_pedido <= 0:
		return false
	return saco.estado == ArduinoProtocol.MOTOR_DESCENDO or saco.baixo_confirmado()

## O GOLPE CHEGOU ANTES DO "VAI!" E VALE? Só com o saco que a placa já
## confirmou parado embaixo. A placa só mede depois de o feixe voltar a
## ouvir — então, se ela mandou um HIT, o saco já tinha assentado.
func _soco_vale_antes_do_vai() -> bool:
	if not _lutar_quando_descer or _descida_cega_ate >= 0.0:
		return false
	if not _motor_em_uso() or ciclo_saco != CicloSaco.DESCENDO:
		return false
	return saco.baixo_confirmado()

## O SACO ASSENTANDO: o primeiro soco da rodada, no começo do saco embaixo.
const SACO_ASSENTANDO_SEGUNDOS = 1.2
const ASSENTAR_FRACAO_DA_REFERENCIA = 0.25
func _velocidade_do_assentar() -> float:
	var ref = _referencia_efetiva()
	return hit_min_speed + max(ref - hit_min_speed, 0.0) * ASSENTAR_FRACAO_DA_REFERENCIA

func _saco_assentando() -> bool:
	if not _motor_em_uso() or _saco_em_baixo_desde < 0.0 or not socos.empty():
		return false
	return animation_time - _saco_em_baixo_desde < SACO_ASSENTANDO_SEGUNDOS

## A placa não está mais armada (golpe medido, calibração, reset).
func _placa_desarmou() -> void:
	_arme_enviado = false
	_arme_confirmado = false

## A PLACA CAIU NO MEIO DA RODADA E ESTÁ VOLTANDO (ver `_on_serial_closed`).
var _sensor_caiu_em = -1.0
const TOLERANCIA_DA_QUEDA_DO_SENSOR = 9.0

## Verdadeiro enquanto a rodada espera a placa voltar: relógio parado.
## Voltou: o sensor é armado de novo e a luta segue. Não voltou a tempo:
## sem sensor não há rodada honesta — antes do primeiro golpe a ficha
## volta; entre as duas tentativas, fica o resultado já conquistado.
func _esperando_o_sensor_voltar() -> bool:
	if _sensor_caiu_em < 0.0:
		return false
	if sensor_presente and firmware_optico_identificado and link != null and link.is_open():
		_sensor_caiu_em = -1.0
		_armar_sensor_optico()
		_show_notice("SENSOR DE VOLTA — PODE BATER!")
		return false
	if animation_time - _sensor_caiu_em <= TOLERANCIA_DA_QUEDA_DO_SENSOR:
		_show_notice("SENSOR RECONECTANDO — AGUARDE")
		return true
	_sensor_caiu_em = -1.0
	if socos.empty():
		_devolver_credito()
		_entrar_em_abertura()
	else:
		_entrar_em_resultado(true)
	_show_notice("SENSOR DESCONECTADO — RECONECTANDO")
	return true

func _processar_armado(delta: float) -> void:
	# ACABOU DE ENTRAR NO RINGUE: o saco está descendo.
	if _esperando_saco_no_ringue():
		return
	# A PLACA CAIU: o relógio do soco espera ela voltar.
	if _esperando_o_sensor_voltar():
		return
	# O SACO PRECISA CONTINUAR EMBAIXO. Se ele sair (a placa religou e
	# recolheu, alguém mexeu), o relógio do soco PARA, o jogo pede o saco
	# embaixo de novo e a tela avisa; sem volta no tempo, a rodada fecha.
	if not _jogador_nocauteado and _saco_saiu_de_baixo():
		return
	_passo_do_ko(delta)
	if _jogador_nocauteado:
		# No chão: espera a luva, o "K.O." e a queda, e encerra a rodada.
		if _fim_por_nocaute >= 0.0:
			_fim_por_nocaute -= delta
			if _fim_por_nocaute < 0.0:
				_fim_por_nocaute = -1.0
				_entrar_em_resultado(true)
		return
	espera_left -= delta
	# QUEM DEMORA LEVA. De tempos em tempos o lutador avança e soca a
	# câmera: é o jeito de a máquina dizer "vai, bate logo".
	_soco_na_tela_em -= delta
	if _soco_na_tela_em <= 0.0 and not golpe_registrado and arena != null:
		if arena.soco_na_tela():
			_soco_na_tela_em = rand_range(SOCO_NA_TELA_DEPOIS.x, SOCO_NA_TELA_DEPOIS.y)
			# ...e a torcida pede o soco de quem está demorando.
			sons.play("torcida_incentivo", -9.0)
		else:
			_soco_na_tela_em = 1.0
	if espera_left <= 0.0:
		# A ESPERA ACABOU SEM SOCO — E A FICHA VOLTA.
		#
		# Antes a rodada simplesmente morria, com o crédito já debitado:
		# quem hesitou oito segundos pagou e não jogou, e é isso que
		# fazia o saldo evaporar sozinho. O limite continua existindo,
		# senão a máquina passa a tarde armada se a pessoa foi embora,
		# mas agora ele devolve em vez de cobrar.
		# QUEM JÁ SOCOU NÃO TEM FICHA A RECEBER DE VOLTA.
		#
		# Com dois socos por rodada, a espera pode acabar no MEIO da
		# rodada — o primeiro soco saiu, o segundo não. Devolver a ficha
		# aí seria pagar de volta uma partida que aconteceu, e bastaria
		# socar uma vez e esperar para jogar de graça a noite inteira.
		# Quem já socou vai para o resultado com o que fez; só quem não
		# socou nenhuma vez recebe a ficha de volta.
		if socos.empty():
			sons.play("error", -4.0)
			_devolver_credito()
			_entrar_em_abertura()
		else:
			_entrar_em_resultado()

func _saco_saiu_de_baixo() -> bool:
	if ciclo_saco != CicloSaco.EM_BAIXO or not _motor_em_uso():
		_saco_fora_de_baixo_desde = -1.0
		return false
	if saco.em_baixo_parado():
		_saco_fora_de_baixo_desde = -1.0
		return false
	if _saco_fora_de_baixo_desde < 0.0:
		_saco_fora_de_baixo_desde = animation_time
		print("SACO: saiu de baixo no meio da partida — relógio do soco parado")
		Diario.marca("SACO: saiu de baixo no meio da partida")
		saco.quero(SacoMotor.Onde.EM_BAIXO)
	_show_notice("AGUARDE: O SACO ESTÁ VOLTANDO PARA BAIXO")
	if animation_time - _saco_fora_de_baixo_desde > _teto_da_descida():
		_saco_fora_de_baixo_desde = -1.0
		if socos.empty():
			_abortar_rodada_pelo_saco("O SACO NÃO VOLTOU PARA BAIXO")
		else:
			_entrar_em_resultado(true)
	return true

## QUANDO O LUTADOR VEM PARA CIMA, conforme o que o jogador acabou de
## fazer: nada ainda (a primeira espera), um soco fraco (ele desdenhou e
## vem logo, confiante) ou um soco que doeu (ele respeita e demora um
## pouco mais — tanto mais quanto mais machucado está).
func _tempo_do_ataque() -> float:
	if _ultima_reacao == "taunt_weak":
		return rand_range(SOCO_NA_TELA_CONFIANTE.x, SOCO_NA_TELA_CONFIANTE.y)
	var base = rand_range(SOCO_NA_TELA_PRIMEIRO.x, SOCO_NA_TELA_PRIMEIRO.y)
	if _ultima_reacao.empty() or arena == null:
		return base
	return base + clamp(arena.dano(), 0.0, 1.0) * 1.5

## O SEGUNDO SOCO DA RODADA.
##
## Entre um soco e outro a máquina NÃO volta ao resultado nem à abertura:
## ela rearma. O que muda em relação ao primeiro é só o relógio da espera
## e o aviso na tela — o resto do caminho do golpe é exatamente o mesmo,
## de propósito, para não haver dois jeitos de um soco ser aceito.
##
## SOBRE O TEMPO MORTO E O SEGUNDO SOCO: o firmware exige 1,2 s desde o
## fim do golpe anterior MAIS 200 ms de repouso antes de aceitar outro, e
## o jogo exige os seus 900 ms. Somado, o segundo soco só passa a valer
## cerca de 1,4 s depois do primeiro. Isso é DE PROPÓSITO: é o que impede
## o balanço do saco de gastar a segunda tentativa. Nenhuma pessoa recua o
## braço e acerta de novo em menos que isso, mas o aviso na tela existe
## para que a pausa seja lida como parte do jogo, e não como travamento.
func _armar_proximo_soco() -> void:
	# O QUE O RESULTADO DEIXOU NA TELA SAI AGORA. Sem isto, o segundo soco
	# seria pedido por cima da festa do primeiro: moldura na cor do nível,
	# fundo tingido, contagem do placar ainda rodando.
	sons.stop("score_loop")
	# O retrato do que sai, para a troca desenhar a saída (ver TROCA_DURACAO).
	_troca_placar = "%04d" % int(round(displayed_score))
	_troca_cor = GameDef.classificar(result_score)["cor_faixa"] as Color
	_troca_nome = ScoreTier.nome_de(result_score) if verdict_time >= 0.0 else ""
	_troca_frase = arena_frase
	_troca_progresso = sqrt(clamp(displayed_score / float(GameDef.SCORE_MAX), 0.0, 1.0))
	_troca = 0.0
	displayed_score = 0.0
	verdict_time = -1.0
	result_time = 0.0
	ranking_announced = false
	ranking_started_at = -1.0
	fundo.matiz = Color(0, 0, 0, 0)
	state = GameDef.State.ARMED
	_armar_sensor_optico()
	state_time = 0.0
	espera_left = GameDef.ESPERA_DO_SOCO
	golpe_registrado = false
	_soco_na_tela_em = _tempo_do_ataque()
	sons.play("round_bell", -2.0)
	sons.play("go")
	# A torcida chama o segundo golpe.
	sons.play("torcida_incentivo", -7.0)
	moldura.set_estado(LedFrame.ARMADA)
	if arena != null:
		arena.guardar(true)
		arena.agitar(0.35, 2.5)
	_show_notice("SOCO %d DE %d" % [socos.size() + 1, SOCOS_POR_RODADA])

## FECHA A RODADA E DECIDE A NOTA.
##
## Aqui, e só aqui, a rodada vira ranking, estatística e disco. Enquanto
## isso ficou dentro de `_registrar_impacto`, cada soco entrava no Top 20
## sozinho: dois socos da mesma pessoa disputavam duas linhas da tabela,
## e a estatística contava duas partidas onde houve uma.
func _fechar_rodada() -> void:
	# E O SACO SOBE. A rodada acabou: os dois socos foram dados (ou a
	# rodada foi encerrada), e daqui em diante a tela é placar e ranking.
	# Subir agora deixa o motor terminar o curso enquanto o jogador lê a
	# nota, em vez de fazer a próxima pessoa esperar por ele.
	_subir_saco_no_fim("fim da rodada")
	# A WEBCAM VOLTA AGORA, no placar, com folga para estar viva no
	# próximo START.
	if camera_service != null:
		camera_service.retomar()
	# A NOTA DA RODADA É O SOCO MAIS FORTE — mas ela NÃO substitui mais a
	# do soco que está na tela. Até a build 129 este ponto trocava
	# `result_score` pelo melhor ANTES de o placar do segundo soco contar:
	# um segundo soco de 3000 depois de um primeiro de 8000 aparecia como
	# 8000. Agora o placar conta este soco, e o melhor é apresentado
	# depois (ver `_revelar_o_mais_forte`).
	var melhor = 0
	var simulado = false
	for soco in socos:
		if int(soco["pontos"]) >= melhor:
			melhor = int(soco["pontos"])
		if bool(soco["simulado"]):
			simulado = true
	rodada_score = int(clamp(melhor, 0, GameDef.SCORE_MAX))
	_revelou_o_mais_forte = rodada_score <= result_score
	_revelando_o_mais_forte = false

	plays += 1
	var origem = "SIMULAÇÃO" if simulado else "ÓPTICO LM393"
	posicao_no_ranking = _entrar_no_ranking(rodada_score, result_photo_path, origem)
	photo_retained = posicao_no_ranking > 0
	# A TABELA SÓ APARECE 2,5 s (NO MÍNIMO) DEPOIS DAQUI. Tempo de sobra
	# para o pool de linhas decodificar qualquer foto do Top 20 que ainda
	# não estava em cache, antes de a tela precisar dela de verdade.
	_prewarm_fotos_do_ranking()
	statistics = StatisticsStore.record(
		statistics, rodada_score,
		GameDef.faixa_de(rodada_score),
		posicao_no_ranking > 0
	)
	_aprender_a_regua()
	_salvar()

## A RÉGUA ANDA UM PASSO EM DIREÇÃO AO QUE ESTA MÁQUINA REALMENTE MEDE.
##
## Uma vez por rodada, e nunca no meio dela: os dois socos de uma mesma
## rodada precisam ser medidos pela mesma régua, ou a pessoa vê dois
## números que não dá para comparar e a máquina perde a razão de existir.
##
## O passo é pequeno de propósito (ver `AutoEscala`). Não é para a régua
## reagir à rodada que acabou: é para ela, ao longo de algumas dezenas de
## socos, parar de descrever a bancada e passar a descrever o gabinete.
func _aprender_a_regua() -> void:
	var novo = auto_escala.passo(hit_min_speed, _referencia_efetiva(), hit_max_speed)
	if novo.empty():
		return
	hit_min_speed = float(novo["vmin"])
	hit_max_speed = float(novo["vmax"])
	score_ref_speed = float(novo["vref"])
	_aplicar_faixas()
	# O firmware também precisa saber: é ele que descarta abaixo de
	# `vmin` e que enche a coluna de LED até `vmax`. Uma régua nova no
	# jogo com a antiga na placa é a discordância clássica.
	_enviar_config()

## O RESULTADO É DE CADA SOCO, e não só do fim da rodada.
##
## Era assim: soco 1 → rearma calado → soco 2 → resultado. Quem jogava via
## o primeiro golpe sumir num cartãozinho e a máquina pedir outro sem
## dizer o que o primeiro valeu. O número é a razão de bater; escondê-lo
## até o fim tira metade da graça e faz a segunda tentativa virar chute.
##
## Agora o caminho é UM SÓ e se repete igual para os dois socos:
##
##     soco → impacto → PLACAR SOBE → veredito → (próximo soco | fim)
##
## A única diferença entre o primeiro e o último é o que vem depois do
## veredito: rearmar ou encerrar. Nada mais muda — mesma animação, mesma
## contagem, mesmo som. Um caminho só é o que faz a máquina ser previsível
## e o que impede um dos dois socos de ter um defeito que o outro não tem.
func _entrar_em_resultado(encerrar_rodada := false) -> void:
	if encerrar_rodada:
		rodada_encerrada_antecipadamente = true
	if _rodada_terminou():
		_sensor_caiu_em = -1.0
	# A nota mostrada é a DESTE soco. A rodada só é fechada — ranking,
	# estatística, disco — quando o último golpe já foi dado.
	if socos.empty():
		result_score = 0
		result_speed = 0.0
	else:
		var ultimo: Dictionary = socos[socos.size() - 1]
		result_score = int(ultimo["pontos"])
		result_speed = float(ultimo["velocidade"])
	_revelou_o_mais_forte = false
	_revelando_o_mais_forte = false
	rodada_score = _melhor_soco_da_rodada()
	if _rodada_terminou():
		_fechar_rodada()
	else:
		# COLOCAÇÃO NO RANKING SÓ EXISTE NO FIM DA RODADA. Sem zerar aqui,
		# o resultado do primeiro soco herdaria a colocação da rodada
		# ANTERIOR e comemoraria um recorde que não aconteceu.
		posicao_no_ranking = 0
	if not _perdeu_sem_soco():
		sons.start_score_loop()
	state = GameDef.State.RESULT
	state_time = 0.0
	result_time = 0.0
	displayed_score = 0.0
	proximo_tique = 0
	proximo_fogo = 0.0
	verdict_time = -1.0

## A RODADA TERMINOU? Vale para os dois jeitos de ela acabar: os dois
## socos dados, ou a espera estourada com um soco já na conta.
func _rodada_terminou() -> bool:
	return socos.size() >= SOCOS_POR_RODADA or rodada_encerrada_antecipadamente

## "BOM" acompanha a classificação visual, sem repetir aqui o limite
## numérico que já pertence ao ScoreTier.
func _soco_foi_bom(soco: Dictionary) -> bool:
	return str(ScoreTier.de(int(soco["pontos"]))["id"]) != "LEVE"

func _dois_socos_bons() -> bool:
	return (
		socos.size() >= SOCOS_POR_RODADA
		and _soco_foi_bom(socos[0])
		and _soco_foi_bom(socos[1])
	)

## A TABELA DE RECORDES ESTÁ NA TELA?
##
## Duas condições, e a segunda foi esquecida por muito tempo porque dois
## relógios sem relação nenhuma vinham, por acaso, dando no mesmo número:
## a tabela entrava 2,5 s depois do veredito e o segundo soco era armado
## 2,5 s depois do veredito, então a tabela nunca chegava a aparecer
## ENTRE os dois socos. Encurtar a revelação desfez a coincidência — e o
## Top 20 passaria a piscar por um segundo no meio da rodada, com a
## colocação zerada, antes de a máquina pedir o segundo soco.
##
## O acaso vira regra escrita aqui: a tabela é o fim da rodada. Quem
## ainda tem soco a dar não a vê.
func _tabela_no_ar() -> bool:
	if state != GameDef.State.RESULT or not _rodada_terminou():
		return false
	if _dois_socos_bons() and sons.playing("good_player"):
		return false
	if _nocaute_em_cena():
		return false
	# O MAIS FORTE AINDA VAI SER APRESENTADO: a tabela espera por ele.
	if not _revelou_o_mais_forte or (_revelando_o_mais_forte and verdict_time < 0.0):
		return false
	if _revelando_o_mais_forte:
		return verdict_time >= ESPERA_DEPOIS_DO_MAIS_FORTE
	return verdict_time >= _espera_do_ranking()

const SONS_RANKING_NEUTROS = [
	"ranking_neutral_1", "ranking_neutral_2", "ranking_neutral_3",
]

func _som_ranking_neutro() -> String:
	var semente = int(max(0, plays + posicao_no_ranking))
	return str(SONS_RANKING_NEUTROS[semente % SONS_RANKING_NEUTROS.size()])

func _processar_resultado(delta: float) -> void:
	result_time += delta
	_passo_do_ko(delta)
	var avanco = clamp(result_time / GameDef.CONTAGEM_DURACAO, 0.0, 1.0)
	# O número dispara e vai freando — o suspense que um placar de
	# arcade precisa ter. O veredito só entra quando a contagem termina.
	# Curva cúbica: ganha velocidade de imediato e assenta suavemente no
	# valor exato. O jogador vê resposta rápida sem perder a leitura final.
	# A CURVA DO NÚMERO É MAIS DIANTEIRA DO QUE ERA.
	#
	# Era cúbica (`1 - (1-t)³`), que gasta a segunda metade do tempo
	# andando os últimos dez por cento — legível, mas é ali que nasce a
	# sensação de "ele está demorando para parar". Na quarta potência o
	# número dispara, chega perto do valor quase imediatamente e só
	# assenta os últimos dígitos; a leitura é a mesma e a espera some.
	var suave = 1.0 - pow(1.0 - avanco, 4.0)
	displayed_score = float(result_score) * suave

	sons.score_progress(avanco)
	_mandar_fitas(displayed_score / float(GameDef.SCORE_MAX))

	if verdict_time < 0.0 and avanco >= 1.0:
		_disparar_veredito()
	elif verdict_time >= 0.0:
		verdict_time += delta
		_manter_festa(delta)
		# O ANÚNCIO DO RANKING TAMBÉM É DO FIM DA RODADA. Tocar o som do
		# Top 20 entre o primeiro e o segundo soco anunciaria uma
		# colocação que ainda não existe.
		if _tabela_no_ar() and not ranking_announced:
			ranking_announced = true
			ranking_started_at = verdict_time
			sons.play(_som_ranking_neutro(), -3.0)
			sons.music(-24.0)
		# Os atos têm deixas diferentes (tabela, assentamento e confete),
		# portanto precisam ser conferidos a cada quadro. Antes esta função
		# era chamada só no instante t=0 da revelação: nenhuma deixa futura
		# chegava a disparar, explicando a festa ausente ou inconsistente.
		if ranking_announced:
			_marcar_atos_do_ranking()

	# AINDA HÁ SOCO A DAR? O resultado deste fica à vista o tempo de ser
	# lido, e a máquina rearma. É o mesmo caminho do último soco até aqui;
	# só o que vem depois do veredito é diferente.
	if not _rodada_terminou():
		if verdict_time >= ESPERA_PARA_O_PROXIMO_SOCO:
			_armar_proximo_soco()
		return

	# O SOCO MAIS FORTE, DEPOIS DO ÚLTIMO: o último soco foi contado pelo
	# que ele valeu, e só então o placar apresenta o melhor da rodada. O
	# nocaute (a luva, o "K.O.", a queda) termina antes.
	if not _revelou_o_mais_forte and verdict_time >= ESPERA_PARA_O_PROXIMO_SOCO \
			and not _nocaute_em_cena() and _troca_pendente.empty():
		_revelar_o_mais_forte()
		return

	if not _troca_pendente.empty():
		return
	if posicao_no_ranking > 0:
		if ranking_announced and _tempo_do_ranking() > 7.0:
			_trocar_com_cortina("_entrar_em_abertura")
	elif result_time > GameDef.RESULTADO_TIMEOUT and not sons.playing("good_player") and not _nocaute_em_cena():
		_trocar_com_cortina("_entrar_em_abertura")

## AS DEIXAS DOS QUATRO ATOS DA ENTRADA NO RANKING.
##
## Som e confete pendurados no mesmo relógio que o desenho, e cada um
## disparado UMA VEZ. É o que faz a batida da linha e o estouro do
## confete caírem no mesmo quadro do movimento que os justifica — e não
## meio segundo antes, que é quando a festa parece solta da tela.
var _ato_assentou = false
var _ato_festejou = false
var _ato_carimbou = false
var _festa_ranking_decorrido = 0.0
var _festa_ranking_proximo = 0.0
var _festa_ranking_canhao = 0

## Quanto o melhor soco fica no placar, depois de apresentado, antes da
## tabela.
const ESPERA_DEPOIS_DO_MAIS_FORTE = 3.0

func _melhor_soco_da_rodada() -> int:
	var melhor = 0
	for soco in socos:
		melhor = int(max(melhor, int(soco["pontos"])))
	return int(clamp(melhor, 0, GameDef.SCORE_MAX))

## O índice do soco mais forte (o primeiro dos empatados).
func _indice_do_mais_forte() -> int:
	var melhor_i = -1
	var melhor_p = -1
	for i in socos.size():
		if int(socos[i]["pontos"]) > melhor_p:
			melhor_p = int(socos[i]["pontos"])
			melhor_i = i
	return melhor_i

## O cartão que entra com destaque (sobe, clareia, conta): o soco que
## acabou de chegar — ou o mais forte, quando ele é apresentado no fim.
func _cartao_em_destaque() -> int:
	if _revelando_o_mais_forte:
		return _indice_do_mais_forte()
	return socos.size() - 1

## APRESENTA O SOCO MAIS FORTE DA RODADA (build 130).
##
## O último soco já foi contado pelo que ele valeu. Se o mais forte foi
## outro, o placar do último sai (a mesma troca da plaqueta do primeiro
## para o segundo soco) e o do mais forte conta de novo, com o veredito, o
## som e a festa do nível dele — é a nota que vai para o ranking.
func _revelar_o_mais_forte() -> void:
	_revelou_o_mais_forte = true
	if rodada_score <= result_score or socos.empty():
		return
	sons.stop("score_loop")
	_troca_placar = "%04d" % int(round(displayed_score))
	_troca_cor = GameDef.classificar(result_score)["cor_faixa"] as Color
	_troca_nome = ScoreTier.nome_de(result_score) if verdict_time >= 0.0 else ""
	_troca_frase = arena_frase
	_troca_progresso = sqrt(clamp(displayed_score / float(GameDef.SCORE_MAX), 0.0, 1.0))
	_troca = 0.0
	_revelando_o_mais_forte = true
	var i = _indice_do_mais_forte()
	result_score = rodada_score
	if i >= 0:
		result_speed = float(socos[i]["velocidade"])
	displayed_score = 0.0
	result_time = 0.0
	verdict_time = -1.0
	proximo_tique = 0
	proximo_fogo = 0.0
	arena_frase = "O %dº SOCO FOI O SEU MAIS FORTE!" % (i + 1)
	fundo.matiz = Color(0, 0, 0, 0)
	sons.play("charge", -8.0)
	sons.start_score_loop()

func _marcar_atos_do_ranking() -> void:
	if posicao_no_ranking <= 0:
		return
	var celebracao = RankingCelebration.para(posicao_no_ranking)
	if celebracao.empty():
		return
	var t = _tempo_do_ranking()
	# A BATIDA DO SELO: som grave, tranco e faíscas no mesmo quadro em que
	# o carimbo encosta na tela.
	if not _ato_carimbou and t >= ATO_ANUNCIO / 5.1:
		_ato_carimbou = true
		sons.play("hit", -2.0)
		sons.play("subgrave", -6.0)
		tremor = max(tremor, 26.0)
		var cor_c: Color = celebracao.get("cor", Paleta.AMBAR)
		fx.faiscas(Vector2(540.0, 810.0), 40, cor_c, 1400.0)
		fx.onda(Vector2(540.0, 810.0), 200.0, 900.0, cor_c, 16.0, 0.6)
	# A LINHA ACENDE: só o som. Tremer a tela aqui sacudia a tabela
	# inteira justamente quando a pessoa tenta ler a posição dela.
	if not _ato_assentou and t >= ATO_ANUNCIO + ATO_TABELA:
		_ato_assentou = true
		sons.play("hit", -8.0)
	# E SÓ ENTÃO O CONFETE. Durante o movimento ele vira sujeira por cima
	# da informação; depois dele, vira festa.
	if not _ato_festejou and t >= ATO_ANUNCIO + ATO_TABELA + ATO_ASSENTA:
		_ato_festejou = true
		# Um único estouro instrumental substitui as duas vozes sobrepostas.
		sons.play("ranking_burst", -1.5)
		sons.duck(10.0, 4.5)
		# O papel não nasce todo neste quadro. A festa sustentada abaixo
		# entrega mais confete sem o pico de CPU que congelava a tabela.
		_festa_ranking_decorrido = 0.0
		_festa_ranking_proximo = 0.0
		_festa_ranking_canhao = 0
		# Um tranco leve só: a festa é o confete, não a tela chacoalhando.
		tremor = max(tremor, float(celebracao["tremor"]) * 0.25)

func _manter_festa(delta: float) -> void:
	_manter_festa_do_ranking(delta)
	## A COMEMORAÇÃO QUE CONTINUA é do nível, e o intervalo entre os
	## estouros também. Um impacto leve tem intervalo zero e não comemora
	## nada: dizer "mandou bem" a quem não mandou é o jeito mais rápido
	## de a máquina perder a credibilidade.
	var nivel = ScoreTier.de(result_score)
	var intervalo = float(nivel["festa_intervalo"])
	# A FESTA DURA O VEREDITO INTEIRO, e não cinco segundos.
	#
	# Ela parava em 5 s, bem no meio da revelação do ranking — e a tela
	# mais importante da partida acontecia no silêncio visual que sobrava.
	# Agora acompanha o veredito até o fim, e os fogos entram no intervalo
	# do nível, que é mais espaçado do que era.
	# Os fogos param quando a tabela entra: nada explode por cima dela.
	if intervalo <= 0.0 or verdict_time >= 9.0 or verdict_time < proximo_fogo or _tabela_no_ar():
		return
	proximo_fogo = verdict_time + intervalo
	ImpactDirector.festa(fx, _alvo(), nivel, CORES_FESTA)
	# CADA FOGO TEM O SEU ESTOURO. Festa muda no som antes de mudar na
	# imagem: fogo mudo lê como enfeite de tela, não como comemoração.
	sons.play("subgrave", -14.0)

func _manter_festa_do_ranking(delta: float) -> void:
	if not _ato_festejou or posicao_no_ranking <= 0:
		return
	var celebracao = RankingCelebration.para(posicao_no_ranking)
	if celebracao.empty():
		return
	_festa_ranking_decorrido += delta
	var duracao = float(celebracao["confete_duracao"])
	if _festa_ranking_decorrido > duracao:
		return
	if _festa_ranking_decorrido >= _festa_ranking_proximo:
		_festa_ranking_proximo += float(celebracao["confete_intervalo"])
		var intensidade = float(celebracao["forca"]) / 700.0
		fx.chuva_de_confete(1080.0, int(celebracao["confete_lote"]), CORES_FESTA, intensidade)
	var canhoes = int(celebracao["canhoes"])
	# Canhões alternados, nunca no mesmo quadro: impacto visual maior e
	# custo distribuído. Campeão ganha centro + dois lados; pódio, lados.
	var instante_canhao = 0.18 + float(_festa_ranking_canhao) * 0.42
	if _festa_ranking_canhao < canhoes and _festa_ranking_decorrido >= instante_canhao:
		var pontos = [Vector2(120.0, 1880.0), Vector2(960.0, 1880.0), Vector2(540.0, 1920.0)]
		var ordem = [2, 0, 1] if posicao_no_ranking == 1 else [0, 1, 2]
		fx.confete(pontos[ordem[_festa_ranking_canhao]], 28, CORES_FESTA, float(celebracao["forca"]))
		_festa_ranking_canhao += 1

# ======================================================================
# ENTRADA DE COMANDOS
# ======================================================================
func _input(event: InputEvent) -> void:
	# O CONTROLE REMOTO DA TV BOX. Menu abre/fecha a Central; com ela
	# aberta, as setas andam entre os botões, OK aperta e Voltar fecha.
	if event is InputEventKey and event.pressed:
		var tecla = (event as InputEventKey).scancode
		if tecla == KEY_MENU and not event.echo:
			_toggle_central()
			get_viewport().set_input_as_handled()
			return
		if tecla in TECLAS_OK and not central_aberta and state == GameDef.State.IDLE:
			if _ok_segurado < 0.0 and not event.echo:
				_ok_segurado = 0.0
			get_viewport().set_input_as_handled()
			return
		if central_aberta and calib_ativo and _navegar_calibracao(tecla, event.echo):
			get_viewport().set_input_as_handled()
			return
		if central_aberta and not calib_ativo and _navegar_central_pelo_controle(tecla, event.echo):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and not event.pressed and (event as InputEventKey).scancode in TECLAS_OK:
		_ok_segurado = -1.0
	if event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_F9:
			_toggle_central()
			get_viewport().set_input_as_handled()
			return
		if event.scancode == KEY_ESCAPE:
			if central_aberta:
				_fechar_central()
			elif state != GameDef.State.IDLE:
				_entrar_em_abertura()
				_show_notice("RODADA CANCELADA")
			get_viewport().set_input_as_handled()
			return
		if central_aberta:
			if event.scancode == KEY_T:
				_teste_de_golpe()
			# Setas e Page Up/Down rolam a página. O gabinete não tem
			# mouse; o teclado que o técnico pluga para configurar tem.
			elif event.scancode == KEY_DOWN:
				_rolar(ROLA_SETA)
			elif event.scancode == KEY_UP:
				_rolar(-ROLA_SETA)
			elif event.scancode == KEY_PAGEDOWN:
				_rolar(CENTRAL_JANELA * 0.8)
			elif event.scancode == KEY_PAGEUP:
				_rolar(-CENTRAL_JANELA * 0.8)
			elif event.scancode == KEY_HOME:
				central_rolagem = 0.0
			elif event.scancode == KEY_END:
				central_rolagem = _rolagem_maxima()
			get_viewport().set_input_as_handled()
			return
		# A TECLA 1 É O START (pedido do operador; é também a tecla que as
		# placas de fliperama que imitam teclado mandam no botão START). Vale
		# como o botão do gabinete: no modo ficha a rodada continua cobrando
		# o crédito, então um teclado não joga de graça.
		if event.scancode in [KEY_1, KEY_KP_1]:
			var agora = OS.get_ticks_msec()
			if agora - ultimo_start_ms >= REPIQUE_MS:
				ultimo_start_ms = agora
				_pressionou_start()
			get_viewport().set_input_as_handled()
			return
		# CRÉDITO PELO TECLADO É BANCADA. Num salão a ficha entra pelo
		# moedeiro, pelos botões do gabinete ou pela serial; deixar 5/C
		# valendo sempre é deixar um teclado esquecido virar crédito de graça.
		if event.scancode in [KEY_5, KEY_C]:
			if _simulador_liberado():
				_add_credit()
			get_viewport().set_input_as_handled()
			return
		if event.scancode in [KEY_ENTER, KEY_KP_ENTER]:
			if _simulador_liberado():
				_pressionou_start()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventJoypadButton:
		_botao_do_gabinete(event as InputEventJoypadButton)
		return

	if central_aberta and not calib_ativo and event is InputEventMouseButton and event.pressed:
		var roda = event as InputEventMouseButton
		if roda.button_index == BUTTON_WHEEL_UP:
			_rolar(-ROLA_RODA)
			return
		if roda.button_index == BUTTON_WHEEL_DOWN:
			_rolar(ROLA_RODA)
			return

	if central_aberta and event is InputEventMouseButton and event.pressed and event.button_index == BUTTON_LEFT:
		if calib_ativo:
			_click_calibracao(_ponto_da_tela_para_o_jogo(event.position))
		else:
			_click_central(_ponto_da_tela_para_o_jogo(event.position))

## OS ATALHOS DE TECLADO 5/C (CRÉDITO) E ENTER (START) SÃO FERRAMENTA DE
## TÉCNICO, NUNCA DE SALÃO (a tecla 1 é START sempre: ver `_input`).
##
## Só respondem com a Central aberta na frente de quem mexe na máquina.
## Fora dela, o CRÉDITO só chega pelos botões do gabinete ou pela serial —
## um teclado esquecido no armário não pode virar crédito de graça, e o
## soco em si só existe vindo do MPU-6050.
func _simulador_liberado() -> bool:
	return central_aberta

## UM APERTO NA PLACA ZERO DELAY.
##
## Três coisas acontecem aqui, nesta ordem: capturar um mapeamento em
## curso, recusar repique, e só então agir. Soltar o botão nunca faz
## nada — processar solta e aperta dobraria todo comando.
func _botao_do_gabinete(evento: InputEventJoypadButton) -> void:
	if not evento.pressed:
		return
	var nome = Input.get_joy_name(evento.device)
	var guid = Input.get_joy_guid(evento.device)

	# 1) A CENTRAL ESTÁ ESPERANDO ESTE APERTO?
	if central_aberta and not mapeando.empty():
		_gravar_botao(evento.button_index, guid, nome)
		return
	if central_aberta:
		return

	var agora = OS.get_ticks_msec()
	if _combina(botao_start, evento.button_index, guid):
		if agora - ultimo_start_ms < REPIQUE_MS:
			return
		ultimo_start_ms = agora
		contador_start += 1
		_pressionou_start()
	elif _combina(botao_credito, evento.button_index, guid):
		if agora - ultimo_credito_ms < REPIQUE_MS:
			return
		ultimo_credito_ms = agora
		contador_credito += 1
		_add_credit()

## Grava o botão capturado no papel que a Central pediu.
##
## O MESMO BOTÃO NÃO PODE ASSUMIR OS DOIS PAPÉIS. Numa máquina em que
## START e CRÉDITO fossem o mesmo aperto, cada partida consumiria uma
## ficha e começaria junto — ou nenhuma das duas coisas aconteceria na
## hora certa. Recusar é melhor do que aceitar e deixar a máquina
## indefinida.
func _gravar_botao(indice: int, guid: String, nome: String) -> void:
	var outro = botao_credito if mapeando == "start" else botao_start
	if _combina(outro, indice, guid):
		_show_notice("ESSE BOTÃO JÁ É O OUTRO COMANDO — ESCOLHA OUTRO")
		sons.play("error", -6.0)
		return
	var mapa = {"guid": guid, "index": indice, "nome": nome}
	if mapeando == "start":
		botao_start = mapa
		contador_start = 0
	else:
		botao_credito = mapa
		contador_credito = 0
	mapeando = ""
	sons.play("menu", -8.0)
	_show_notice("BOTÃO %d GRAVADO EM %s" % [indice, "START" if mapa == botao_start else "CRÉDITO"])
	_salvar()

## Um aperto combina com um mapeamento quando o índice bate e o controle
## também — ou quando ainda não há controle gravado, caso em que o índice
## sozinho decide. É esse "ou" que faz os padrões de fábrica servirem de
## rede antes de alguém mapear qualquer coisa.
func _combina(mapa: Dictionary, indice: int, guid: String) -> bool:
	if int(mapa.get("index", -1)) != indice:
		return false
	var esperado = str(mapa.get("guid", ""))
	return esperado.empty() or esperado == guid

func _mapa_de_botao(bruto, indice_padrao: int) -> Dictionary:
	var d: Dictionary = bruto if bruto is Dictionary else {}
	return {
		"guid": str(d.get("guid", "")),
		"index": int(d.get("index", indice_padrao)),
		"nome": str(d.get("nome", "")),
	}

func _pressionou_start() -> void:
	## START faz uma coisa só em cada tela, e é sempre "seguir em frente".
	match state:
		GameDef.State.IDLE:
			_iniciar_rodada()
		GameDef.State.RESULT:
			# Só depois do veredito: apertar no meio da contagem cortaria
			# justamente o momento pelo qual o cliente pagou.
			if verdict_time >= 0.0:
				_iniciar_rodada()

## SEM CÂMERA, O JOGO NÃO PEDE FOTO (como no Strike Kids).
##
## A câmera nunca segura o START nem a ficha. Com imagem AO VIVO no
## instante do START, a rodada tem a tela da pose e a foto vai para o
## ranking; sem ela (máquina sem webcam, cabo solto, câmera ainda subindo,
## desligada na Central), a rodada vai direto para o ringue e o ranking usa
## o avatar — sem aviso de erro para o jogador. O estado da câmera fica na
## Central. A pergunta é `pronta_para_foto()`: há imagem na tela e um
## quadro DE AGORA. Até a build 118 bastava um quadro dos últimos 10 s
## (`ao_vivo`), e a webcam que tinha acabado de travar ainda ganhava a
## tela da pose — com o boneco no lugar da pessoa.
func _rodada_com_foto() -> bool:
	return camera_enabled and camera_service != null and camera_service.pronta_para_foto()

## A POSE ESPERA A WEBCAM QUE AINDA ESTÁ ABRINDO (build 126).
##
## "Quando não houver câmera, pule — mas reconheça a que está ligada já
## na primeira rodada." Com uma webcam CONECTADA e ainda sem vídeo (a
## máquina acabou de ligar, o serviço de câmera do Android ainda subindo),
## a rodada não desiste da foto no START: a tela da pose diz "PREPARANDO A
## CÂMERA" e a contagem só começa com o primeiro quadro ao vivo. Sem
## nenhuma webcam no USB, nada muda: direto para o ringue. E se ela não
## abrir em `ESPERA_DA_CAMERA` segundos, a rodada segue sem foto — e as
## próximas rodadas não esperam mais (build 127): uma webcam que não abre
## não segura a fila de jogadores, rodada após rodada.
const ESPERA_DA_CAMERA = 8.0
## A WEBCAM VIVA E LIDA DEVAGAR (build 128). Na tela de espera a webcam é
## lida a cada 1,5 s; no START o último quadro podia ter passado do prazo
## de "quadro de agora" e a rodada pulava a foto com a câmera funcionando.
## Com imagem nos últimos 10 s (`ao_vivo`), a pose espera um quadro novo —
## na pose a leitura é rápida, e ele chega em décimos de segundo.
const ESPERA_DA_CAMERA_VIVA = 3.0
var _espera_da_camera := -1.0
var _espera_maxima := ESPERA_DA_CAMERA
var _camera_nao_abriu := false

## Um quadro da espera; true enquanto a contagem ainda não pode começar.
func _esperando_a_camera(delta: float) -> bool:
	if _espera_da_camera < 0.0:
		return false
	if camera_service != null and camera_service.pronta_para_foto():
		Diario.marca("JOGO: a webcam chegou em %.1f s — pose com foto" % _espera_da_camera)
		_espera_da_camera = -1.0
		_pose_sem_imagem = 0.0
		countdown_left = 3.0
		last_count = 3
		return false
	_espera_da_camera += delta
	if _espera_da_camera < _espera_maxima:
		return true
	Diario.marca("JOGO: a webcam não deu imagem em %.0f s — rodada sem foto (%s)" % [
		_espera_maxima, camera_service.motivo_curto() if camera_service != null else "?"])
	_espera_da_camera = -1.0
	if _espera_maxima >= ESPERA_DA_CAMERA:
		_camera_nao_abriu = true
	pose_finished = true
	result_photo_path = ""
	_recolhendo_saco = false
	countdown_left = -1.2
	return false

## A IMAGEM CAIU NO MEIO DA POSE: a rodada desiste da foto e segue para o
## ringue. Pedir "OLHE PARA A CÂMERA" com o boneco desenhado no lugar da
## pessoa é exatamente o "pede a foto sem a câmera". A câmera tem o prazo
## de `quadro_recente` mais `POSE_SEM_IMAGEM` de tolerância (um engasgo da
## webcam não derruba a foto); depois disso, nada de pose.
const POSE_SEM_IMAGEM = 0.5
var _pose_sem_imagem := 0.0

func _pose_perdeu_a_imagem(delta: float) -> bool:
	if camera_service != null and camera_service.tem_imagem() and camera_service.quadro_recente():
		_pose_sem_imagem = 0.0
		return false
	_pose_sem_imagem += delta
	return _pose_sem_imagem >= POSE_SEM_IMAGEM

## A placa, e não o estado de descoberta/calibração do sensor, libera START.
## Uma linha válida do protocolo identifica que a porta aberta é realmente o
## Arduino do gabinete. O sensor continua sendo procurado e armado em segundo
## plano para medir o golpe, mas sua preparação nunca mais prende o jogador na
## abertura.
func _arduino_conectado() -> bool:
	return link != null and link.is_open() and placa_respondeu

## EM QUE PÉ ESTÁ A LIGAÇÃO COM A PLACA — lido do ESTADO, não do texto.
##
## A Central escolhia a cor e a animação do seletor procurando pedaços
## de palavra dentro de `serial_status`: `"PROCURANDO" in serial_status
## or "CONECTANDO" in ... or "AGUARDANDO" in ...`. É a mesma fragilidade
## que já custou caro neste arquivo, quando `"CONECTADO" in
## serial_status` respondia SIM para "DESCONECTADO". E ela tem um
## sintoma feio: qualquer frase nova em qualquer ponto do encanamento —
## e há vinte e cinco delas — deixa o indicador apagado, parado, dizendo
## a cor errada enquanto a máquina trabalha.
##
## Estas cinco fases saem das variáveis que mandam de verdade. Texto é
## para a pessoa ler; a luz do painel vem do estado.
enum FaseSerial { SEM_CAMINHO, PROCURANDO, OUVINDO, CALIBRANDO, LIGADA }

func fase_serial() -> int:
	if link == null or not link.available():
		return FaseSerial.SEM_CAMINHO
	if not link.is_open():
		return FaseSerial.PROCURANDO
	# Porta aberta e placa calada: é o estado que mais dura e o que menos
	# se explicava. Não é "desconectado" — é o jogo com o ouvido na porta.
	if not placa_respondeu:
		return FaseSerial.OUVINDO
	return FaseSerial.CALIBRANDO if placa_calibrando else FaseSerial.LIGADA

func rodada_liberada() -> bool:
	return _arduino_conectado()

## O que dizer a quem apertou START e a máquina não começou.
func motivo_da_recusa() -> String:
	# A janela do Android está esperando: diz o que fazer nela, uma vez
	# só — marcada "Usar por padrão", nunca mais é pedida.
	if link != null and link.aguardando_permissao():
		return "ARDUINO: MARQUE A CAIXA NA JANELA E TOQUE OK — SÓ DESTA VEZ"
	return "AGUARDE — CONECTANDO O ARDUINO"

func _iniciar_rodada() -> void:
	# A cortina já está passando para a pose: um segundo START não desconta
	# outra ficha.
	if not _troca_pendente.empty():
		return
	# O ARDUINO VEM ANTES DA FICHA (a câmera não: sem ela, a rodada vai
	# direto para o ringue — ver `_rodada_com_foto`). O sensor não bloqueia mais o
	# início: a busca e a calibração continuam paralelamente durante a rodada.
	if not rodada_liberada():
		_show_notice(motivo_da_recusa())
		sons.play("start_negado", -3.0)
		return
	if game_mode == "credit":
		if credits <= 0:
			# NEGADO TEM SOM PRÓPRIO, e não o de erro genérico: faltar
			# ficha não é defeito, e quem ouve tem de entender a
			# diferença sem ler a tela.
			_show_notice("INSIRA 1 CRÉDITO")
			sons.play("start_negado", -3.0)
			aviso_de_credito = 0.0
			return
		credits -= 1
		credito_gasto = true
	# A FICHA É DESCONTADA NA HORA; A TELA DA POSE ENTRA COM A CORTINA
	# FECHADA (ver `_trocar_com_cortina`).
	_trocar_com_cortina("_comecar_contagem")

## Um START virou partida: conta no modo da hora. A gravação sai um
## segundo depois (`_gravar_starts_em`), e não neste quadro, que é o da
## cortina fechada — o mais pesado da troca de tela.
func _contar_start() -> void:
	if game_mode == "credit":
		starts_ficha += 1
	else:
		starts_livre += 1
	if starts_desde.empty():
		starts_desde = _data_e_hora()
	_gravar_starts_em = animation_time + 1.0

## "28/10/2026 14:30", do relógio da máquina.
func _data_e_hora() -> String:
	var d = Time.get_datetime_dict_from_system()
	return "%02d/%02d/%04d %02d:%02d" % [d.day, d.month, d.year, d.hour, d.minute]

func _comecar_contagem() -> void:
	if state != GameDef.State.IDLE and state != GameDef.State.RESULT:
		return
	if central_aberta:
		# A Central abriu enquanto a cortina passava: não há rodada.
		_devolver_credito()
		return
	_contar_start()
	if camera_service != null:
		camera_service.retomar()
	rodada_encerrada_antecipadamente = false
	vida_jogador = 1.0
	_vida_jogador_fantasma = 1.0
	_jogador_nocauteado = false
	_fim_por_nocaute = -1.0
	if arena != null:
		arena.jogador_no_chao(false)
	# O SACO AINDA NÃO DESCE. Ele desce DEPOIS DA FOTO (ver
	# `_processar_contagem`): a pose é tirada com o saco enrolado em cima,
	# fora do quadro, e só então ele baixa para o soco.
	_saco_descendo_desde = -1.0
	_saco_em_baixo_desde = -1.0
	_aviso_saco_dado = false
	_aviso_sensor_cima_dado = false
	# PRIMEIRO O SACO EM CIMA. Se ele não está enrolado (o sensor de cima
	# não o vê), sobe agora; a contagem e a foto esperam por ele.
	# Build 110: com motor, o pedido de SUBIR sai SEMPRE (a placa responde a
	# verdade na hora se ele já estiver lá) e a contagem só começa com o
	# topo CONFIRMADO.
	# SEM CÂMERA AO VIVO NÃO HÁ POSE: a rodada vai direto ao ringue, e lá
	# o saco sobe primeiro se não estiver em cima (`_pedir_descida_do_saco`).
	var com_foto = _rodada_com_foto()
	# A WEBCAM ESTÁ CONECTADA, SÓ AINDA NÃO ABRIU (a primeira rodada depois
	# de ligar a máquina): a pose espera por ela (ver `ESPERA_DA_CAMERA`).
	_espera_da_camera = -1.0
	if not com_foto and camera_enabled and camera_service != null:
		if camera_service.ao_vivo():
			_espera_da_camera = 0.0
			_espera_maxima = ESPERA_DA_CAMERA_VIVA
			com_foto = true
			Diario.marca("JOGO: webcam viva, último quadro antigo — a pose espera um quadro novo")
		elif not _camera_nao_abriu and camera_service.esperada():
			camera_service.apressar()
			_espera_da_camera = 0.0
			_espera_maxima = ESPERA_DA_CAMERA
			com_foto = true
			Diario.marca("JOGO: webcam conectada ainda sem vídeo — a pose espera por ela (até %.0f s)" % ESPERA_DA_CAMERA)
	_recolhendo_saco = com_foto and _motor_em_uso()
	_recolhendo_desde = animation_time
	_pose_sem_imagem = 0.0
	_saco_fora_de_baixo_desde = -1.0
	if _recolhendo_saco:
		saco.exigir(SacoMotor.Onde.EM_CIMA)
		_mudar_ciclo(CicloSaco.TOPO_ANTES_DA_FOTO, "START")
	_discard_round_photo()
	intro_active = false
	sons.stop("score_loop")
	state = GameDef.State.COUNTDOWN
	posicao_no_ranking = 0
	state_time = 0.0
	countdown_left = 3.0
	last_count = 3
	result_score = 0
	result_photo_path = ""
	pose_finished = false
	# O OBTURADOR NÃO ABRE AQUI: ver o comentário grande em
	# `_processar_contagem`, onde a contagem entra na reta final.
	_obturador_tardio_aberto = false
	photo_retained = false
	ranking_announced = false
	ranking_started_at = -1.0
	_ato_assentou = false
	_ato_festejou = false
	_ato_carimbou = false
	_festa_ranking_decorrido = 0.0
	_festa_ranking_proximo = 0.0
	_festa_ranking_canhao = 0
	displayed_score = 0.0
	fx.limpar()
	clarao = 1.0
	tremor = 14.0
	sons.play("start")
	# O GINÁSIO ENTRA COM O START e fica por baixo da luta inteira, em laço.
	# A volta para a abertura (`sons.attract`) o desliga.
	sons.play("arena_ambiente", -9.0)
	sons.music(-24.0)
	moldura.set_estado(LedFrame.CONTAGEM)
	fundo.matiz = Color(0, 0, 0, 0)
	# CADA RODADA COMEÇA COM O ADVERSÁRIO INTEIRO. Herdar o dano da
	# rodada anterior faria a segunda pessoa da fila derrubar alguém que
	# já estava caindo — e as barras laterais mentiriam sobre o que ELA
	# fez.
	arena_frase = ""
	arena_nocaute = false
	arena_semente = 0
	desfecho = ""
	_nocaute_na_rodada = false
	_ko_em = -1.0
	_ko_a_caminho = -1.0
	_ko_t = -1.0
	_ko_paciencia = 0.0
	_ko_fim = -1.0
	_ultima_reacao = ""
	_cambaleio_t = -1.0
	_rachadura_t = -1.0
	if arena != null:
		arena.preparar()
		arena.guardar(true)
	_salvar()
	if not com_foto:
		# A cortina ainda cobre a tela: o ringue entra no lugar da pose.
		Diario.marca("JOGO: sem câmera ao vivo — rodada sem foto, direto para o ringue")
		pose_finished = true
		countdown_left = -1.2
		_entrar_no_ringue()

## DEVOLVE A FICHA DA RODADA QUE NÃO ACONTECEU.
##
## Só em modo ficha, e só uma vez: quem jogou de graça não tem o que
## receber de volta, e devolver duas vezes seria fabricar crédito.
func _devolver_credito() -> void:
	if not credito_gasto:
		return
	credito_gasto = false
	if game_mode != "credit":
		return
	credits = int(min(credits + 1, GameDef.CREDITOS_MAX))
	_salvar()
	_show_notice("TEMPO ESGOTADO — CRÉDITO DEVOLVIDO  •  SALDO %02d" % credits)

func _entrar_em_abertura() -> void:
	# Qualquer caminho para a abertura (fim natural pela cortina, rodada
	# cancelada, Central aberta) desfaz uma troca que ainda esperava a
	# cortina fechar.
	_troca_pendente = ""
	_sensor_caiu_em = -1.0
	_espera_da_camera = -1.0
	if camera_service != null:
		camera_service.retomar()
	if arena != null:
		arena.jogador_no_chao(false)
	# A volta para a abertura também é uma troca de tela, e sem cortina
	# ela era a mais seca de todas: o Top 20 sumia e a marca aparecia.
	if not intro_active:
		_iniciar_transicao()
	_discard_round_photo()
	abertura_chegada = 1.0
	# Corta os efeitos da rodada e deixa a música da abertura no ar. Antes
	# aqui era `silence()`, que também matava a música: a tela que fica
	# ligada o dia inteiro chamando gente era a única muda do jogo.
	sons.attract(-16.0)
	sons.stop("torcida_vaia")
	sons.stop("torcida_festa")
	sons.stop("torcida_incentivo")
	# FORA DA PARTIDA O SACO FICA ENROLADO. Qualquer caminho de volta à
	# abertura (rodada encerrada, tempo esgotado, cancelada) recolhe o
	# saco; repetido depois do `_fechar_rodada`, não faz nada.
	# Build 110: vindo do meio de uma partida (cancelada, tempo, abortada)
	# o pedido de SUBIR sai na hora, mesmo que o jogo "ache" que está lá.
	# Build 111: a tela da ficha SEMPRE manda SUBIR (o pedido sai mesmo que
	# o jogo ache que o saco já está lá; a placa só anda o que falta).
	if ciclo_saco == CicloSaco.SUBINDO and saco.andando():
		saco.quero(SacoMotor.Onde.EM_CIMA)
	else:
		saco.exigir(SacoMotor.Onde.EM_CIMA)
	_mudar_ciclo(CicloSaco.OCIOSO, "abertura")
	_recolhendo_saco = false
	_saco_descendo_desde = -1.0
	_saco_fora_de_baixo_desde = -1.0
	_lutar_quando_descer = false
	state = GameDef.State.IDLE
	state_time = 0.0
	verdict_time = -1.0
	result_time = 0.0
	posicao_no_ranking = 0
	result_photo_path = ""
	# NÃO SE APAGA MAIS O CACHE INTEIRO AQUI.
	#
	# Isto rodava a cada volta para a abertura -- ou seja, depois de
	# CADA rodada jogada -- e jogava fora as fotos de TODO o Top 20,
	# não só a da rodada que terminou. O resultado: a tabela travava ao
	# aparecer não uma vez por dia, mas uma vez por partida, porque
	# tinha de decodificar de novo do zero as vinte fotos toda vez.
	# `_discard_round_photo()`, chamada uma linha acima, já cuida da
	# única foto que de fato precisa sumir -- a da própria rodada, e só
	# quando ela não entrou no ranking.
	fx.limpar()
	moldura.set_estado(LedFrame.PARADA)
	fundo.matiz = Color(0, 0, 0, 0)

func _discard_round_photo() -> void:
	if not photo_retained and not result_photo_path.empty():
		RankingStore.delete_photo(result_photo_path)
		# O ARQUIVO SOME DO DISCO: a textura em cache para ele vira lixo
		# que nunca mais vai ser pedido de novo (o caminho tem o
		# microssegundo da captura, nunca se repete). Tirando-a do
		# cache aqui, e só ela -- não a tabela inteira -- a memória não
		# cresce sem limite e o resto do Top 20 continua pronto na
		# tela seguinte.
		_photo_cache.erase(result_photo_path)
	result_photo_path = ""
	photo_retained = false

func _add_credit() -> void:
	if credits >= GameDef.CREDITOS_MAX:
		sons.play("credit")
		return
	credits = int(min(credits + 1, GameDef.CREDITOS_MAX))
	# A FICHA ENTRA VOANDO. Uma moeda de ouro gira pelo ar e cai dentro
	# da placa de créditos; o número sobe no impacto, com faísca e onda.
	# Várias fichas seguidas entram em fila, uma atrás da outra.
	var atraso = -0.001
	if not _moedas.empty():
		atraso = min(float(_moedas[-1]) , 0.0) - 0.28
	_moedas.append(atraso)
	_show_notice("CRÉDITO ADICIONADO  •  SALDO %02d" % credits)
	_salvar()

## AS FICHAS NO AR. Cada uma é o seu relógio (negativo: ainda na fila).
var _moedas: Array = []
var _placa_bateu = -1.0
const MOEDA_VOO = 0.62
const MOEDA_ORIGEM = Vector2(1010.0, 1180.0)
const MOEDA_DESTINO = Vector2(372.0, 1728.0)

func _passo_das_moedas(passo: float) -> void:
	if _placa_bateu >= 0.0:
		_placa_bateu += passo
		if _placa_bateu > 1.2:
			_placa_bateu = -1.0
	if _moedas.empty():
		return
	var restantes: Array = []
	for t in _moedas:
		var antes: float = t
		var agora: float = t + passo
		if antes < 0.0 and agora >= 0.0:
			sons.play("credit")
		if antes < MOEDA_VOO and agora >= MOEDA_VOO:
			_placa_bateu = 0.0
			sons.play("couro", -8.0)
			if state == GameDef.State.IDLE:
				fx.faiscas(MOEDA_DESTINO, 26, Paleta.AMBAR, 620.0)
				fx.onda(MOEDA_DESTINO, 20.0, 220.0, Paleta.AMBAR, 6.0, 0.40)
		if agora < MOEDA_VOO + 0.05:
			restantes.append(agora)
	_moedas = restantes

## Quantas fichas ainda não chegaram na placa (o número só sobe na chegada).
func _moedas_no_ar() -> int:
	var n = 0
	for t in _moedas:
		if t < MOEDA_VOO:
			n += 1
	return n

func _draw_moedas() -> void:
	for t in _moedas:
		if t < 0.0 or t >= MOEDA_VOO:
			continue
		var u = t / MOEDA_VOO
		# arco: sobe um pouco e cai na placa
		var p = MOEDA_ORIGEM.linear_interpolate(MOEDA_DESTINO, ease(u, 0.8))
		p.y -= sin(u * PI) * 260.0
		var r = lerp(46.0, 30.0, u)
		var giro = abs(cos(t * 19.0))
		var largura = max(0.12, giro)
		# rastro
		for k in 5:
			var uk = max(0.0, u - float(k + 1) * 0.045)
			var pk = MOEDA_ORIGEM.linear_interpolate(MOEDA_DESTINO, ease(uk, 0.8))
			pk.y -= sin(uk * PI) * 260.0
			Lote.disco(self, pk, r * (0.5 - float(k) * 0.08), Compat.cor(Paleta.AMBAR, 0.22 - float(k) * 0.04))
		Compat.transformar(self, p, 0.0, Vector2(largura, 1.0))
		Lote.disco(self, Vector2.ZERO, r + 4.0, Color("6b3d00"))
		Lote.disco(self, Vector2.ZERO, r, Color("ffc21a"))
		Lote.disco(self, Vector2.ZERO, r * 0.74, Color("ffdd55"))
		if giro > 0.35:
			Icones.ficha(self, Vector2.ZERO, r * 0.52, Color("8a5200"))
		Lote.aro(self, Vector2.ZERO, r * 0.86, Color(1, 1, 1, 0.8), 3.0, -2.4, -0.9)
		Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)

# ======================================================================
# IMPACTO E VEREDITO
# ======================================================================
func _registrar_impacto(
	pontos: int, velocidade: float, simulado: bool,
	pico_g := 0.0, duracao_ms := 0.0
) -> void:
	## O soco aterrissou: meio segundo de impacto puro, e só então o
	## placar começa a subir. Sem esse intervalo o golpe e o número
	## chegam juntos e nenhum dos dois brilha.
	# A ficha foi usada de verdade: daqui em diante não há o que devolver.
	credito_gasto = false
	# O SOCO ENTRA NA RODADA. A nota da rodada sai em `_fechar_rodada`;
	# aqui o que importa é ESTE golpe, porque é ele que manda no
	# espetáculo do impacto — nível, tremor, clarão e som.
	socos.append({
		"pontos": int(clamp(pontos, 0, GameDef.SCORE_MAX)),
		"velocidade": max(velocidade, 0.0),
		"pico_g": max(float(pico_g), 0.0),
		"duracao_ms": max(float(duracao_ms), 0.0),
		"simulado": simulado,
	})
	ultimo_soco_em = animation_time
	result_score = int(clamp(pontos, 0, GameDef.SCORE_MAX))
	result_speed = max(velocidade, 0.0)
	result_simulado = simulado
	state = GameDef.State.MEASURING
	state_time = 0.0
	var forca = float(result_score) / float(GameDef.SCORE_MAX)
	# A nota permanece exatamente na curva competitiva calibrada. A reação
	# física usa a posição REAL do golpe dentro da faixa do sensor; usar a
	# nota elevada ao expoente aqui comprimía quase todo soco em "fraco".
	var forca_visual = ScoreCurve.normalized(
		result_speed, hit_min_speed, hit_max_speed, score_dead_zone
	)
	var alvo = _alvo()
	moldura.impacto(0.4 + forca * 0.6)
	sons.play("hit", 1.5)
	sons.play("subgrave", -4.0)
	sons.stop("charge")
	# A TRILHA SAI DA FRENTE DO GOLPE. Não para — abaixa e volta sozinha,
	# porque parar e recomeçar a música a cada soco é o que faz uma
	# máquina parecer travada entre uma rodada e outra.
	sons.duck(14.0, 2.2)
	# O NÍVEL MANDA NO ESPETÁCULO. Um impacto leve e um soco perfeito não
	# podem sacudir a máquina do mesmo jeito, e é a receita do nível que
	# diz quanto de cada coisa entra.
	pancada_nivel = ScoreTier.de(result_score)
	var receita = ImpactDirector.golpe(fx, alvo, pancada_nivel, CORES_FESTA)
	tremor = float(receita["tremor"])
	clarao = float(receita["clarao"])
	hitstop_left = float(receita["hitstop"])
	zoom_alvo = float(receita["zoom"])
	zoom_impacto = float(receita["zoom"])
	pancada_tempo = 0.0
	pancada_forca = forca
	# O SOCO ATRAVESSA A TELA E ACERTA ALGUÉM.
	#
	# Esta é a linha que separa esta versão da original: antes o golpe
	# virava tremor, clarão e número; agora ele também é um corpo indo
	# para trás. A ordem importa — o nível já foi decidido acima, então a
	# arena recebe a MESMA força que o resto do espetáculo, e não uma
	# conta própria que poderia discordar da cor e do som.
	arena_semente = socos.size()
	arena_frase = ArenaFrases.de_golpe(str(pancada_nivel["id"]), arena_semente)
	arena_nocaute = false
	if arena != null:
		arena.guardar(false)
		# Os níveis que derrubam por si são os que já tinham hit-stop na
		# tabela: é a mesma linha que decide o soluço da imagem, e não um
		# segundo critério para a mesma ideia de "golpe que para tudo".
		var derruba = float(pancada_nivel["hitstop"]) > 0.0
		var ultimo = socos.size() >= SOCOS_POR_RODADA
		var reacao = arena.golpe(forca_visual, derruba, result_score, ultimo)
		arena_nocaute = bool(reacao["nocaute"])
		_ultima_reacao = "knockout" if arena_nocaute else str(reacao.get("reacao", ""))
		if arena_nocaute:
			_nocaute_na_rodada = true
		if str(reacao.get("reacao", "")) == "cordas":
			arena_frase = ["FOI PARAR NAS CORDAS!", "AS CORDAS SEGURARAM ELE!", "SENTIU! FOI PRAS CORDAS!"][socos.size() % 3]
			sons.play("arena_publico", -5.0)
		if bool(reacao.get("desdenhou", false)):
			arena_frase = "ELE NEM SENTIU • TENTE MAIS FORTE"
			# NO MEIO DA LUTA A TORCIDA ESTÁ DO LADO DE QUEM BATE. O
			# lutador desdenha; a plateia responde empurrando o jogador
			# ("VAI! VAI!"). Vaia só existe no fim, para quem perdeu.
			if not ultimo:
				sons.play("torcida_incentivo", -3.0)
				if arena != null:
					arena.agitar(0.4, 2.5)
		if ultimo:
			_fechar_desfecho()
	# O BAQUE TEM DUAS CAMADAS AGORA: o couro do impacto e o corpo que
	# leva. Sem a segunda, o soco continuava soando como saco de areia
	# mesmo com um lutador na tela levando o golpe.
	sons.play("arena_corpo", -1.0 + forca_visual * 4.0)
	if result_score >= 4000 and forca_visual >= 0.36 and not arena_nocaute:
		sons.play("arena_publico", -11.0 + forca_visual * 8.0)
	if arena_nocaute:
		arena_frase = ArenaFrases.de_nocaute(arena_semente)
		# A QUEDA SOA NO BAQUE (`Arena3D.baque_na_lona`), quase um segundo
		# depois do soco; sem o lutador 3D, soa aqui.
		if arena == null or not arena.modelo_avancado():
			sons.play("arena_queda", 0.0)
		sons.play("arena_publico", -2.0)
	# RANKING, ESTATÍSTICA E DISCO SAÍRAM DAQUI, e isso é a correção que
	# os dois socos exigem: enquanto estavam neste ponto, cada soco entrava
	# no Top 20 sozinho — dois socos da mesma pessoa disputando duas linhas
	# da tabela, e a estatística contando duas partidas onde houve uma.
	# Agora é `_fechar_rodada`, uma vez por rodada, com a nota final.

## A CONTAGEM DO NOCAUTE NO JOGADOR.
func _passo_do_ko(delta: float) -> void:
	if _ko_em >= 0.0:
		_ko_em -= delta
		if _ko_em < 0.0:
			if arena != null and arena.nocaute_no_jogador():
				_ko_a_caminho = 2.2   # espera a luva chegar (com teto)
			elif arena != null and arena.ativa() and _ko_paciencia < KO_PACIENCIA:
				# Ainda reagindo ao soco do jogador (nas cordas, sentindo):
				# ele termina e vem. Tenta de novo daqui a pouco.
				_ko_paciencia += 0.25
				_ko_em = 0.25
			else:
				_levar_ko()
	if _ko_a_caminho >= 0.0:
		_ko_a_caminho -= delta
		if _ko_a_caminho < 0.0:
			_levar_ko()
	if _ko_t >= 0.0:
		_ko_t += delta
		if _ko_t > KO_DURACAO:
			_ko_t = -1.0
			_ko_fim = 0.0
	elif _ko_fim >= 0.0:
		_ko_fim += delta

## O NOCAUTE NO JOGADOR AINDA ESTÁ EM CENA: a luva saindo ou a caminho, o
## "K.O." na tela ou a comemoração de quem ganhou logo depois. Nada corta
## isso — nem a tabela, nem a volta à abertura.
func _nocaute_em_cena() -> bool:
	return _ko_em >= 0.0 or _ko_a_caminho >= 0.0 or _ko_t >= 0.0 \
		or (_ko_fim >= 0.0 and _ko_fim < FESTA_DEPOIS_DO_KO)

## O jogador levou o nocaute: vidro estourado, tela vermelha, "K.O." — e
## a vaia, que só existe a partir daqui.
func _levar_ko() -> void:
	_ko_a_caminho = -1.0
	if _ko_t >= 0.0:
		return
	_levar_soco_na_tela()
	# Nocauteado é vida zero: a barra desce junto com o "K.O." (antes ela
	# ficava cheia embaixo de "VOCÊ FOI NOCAUTEADO").
	vida_jogador = 0.0
	sons.play("nivel_nocaute", -2.0)
	sons.play("torcida_vaia", -1.0)
	sons.duck(12.0, 6.0)
	tremor = max(tremor, 40.0)
	clarao = max(clarao, 0.30)
	_ko_t = 0.0
	if not _jogador_nocauteado:
		arena_frase = ArenaFrases.de_derrota(plays)
	if arena != null:
		arena.agitar(0.55, 7.0)
		# QUEM LEVOU O NOCAUTE VAI AO CHÃO: a câmera cai até a lona.
		arena.jogador_no_chao(true)
		# SÓ AGORA quem ganhou comemora, por cima de quem está no chão:
		# primeiro a luva, depois a festa (mesmo quando o jogador caiu sem
		# ter dado soco nenhum — antes ele voltava para a guarda, parado).
		arena.venceu("celebra" if desfecho == "empate" else "deboche")

## O "K.O." na tela, dentro do quadro da arena: pisca em vermelho, cresce
## num tranco e assenta; embaixo, quem ganhou a luta.
func _draw_ko() -> void:
	if _ko_t < 0.0:
		return
	var tela = ArenaQuadro.TELA
	var entra = clamp(_ko_t / 0.18, 0.0, 1.0)
	var sai = 1.0 - clamp((_ko_t - (KO_DURACAO - 0.5)) / 0.5, 0.0, 1.0)
	var a = entra * sai
	var pisca = 0.5 + 0.5 * sin(_ko_t * 18.0) * exp(-_ko_t * 1.5)
	draw_rect(tela, Color(0.55, 0.0, 0.06, (0.30 + 0.20 * pisca) * a))
	var tranco = 1.0 + 0.45 * exp(-_ko_t * 9.0) * cos(_ko_t * 30.0)
	var centro = tela.get_center() + Vector2(0.0, -40.0)
	Compat.transformar(self, centro * (1.0 - tranco), 0.0, Vector2(tranco, tranco))
	_texto_arcade("K.O.", centro.y + 60.0, 230, Color(1.0, 0.18, 0.28, a), LARGURA_UTIL)
	Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
	_texto_arcade("VOCÊ FOI NOCAUTEADO", centro.y + 170.0, 58, Color(1.0, 1.0, 1.0, a), LARGURA_UTIL)

## O FIM DA RODADA NA ARENA: quem ganhou, e como a torcida reage.
##
##   NOCAUTE ou VITÓRIA (melhor soco >= 6500): o ginásio pega fogo — a
##   plateia pula no fundo, festa longa no som.
##   DERROTA ou EMPATE (nenhum dos dois socos chegou a 6500): o lutador
##   ganhou a luta, e isso tem de ser VISTO, NESTA ORDEM: ele volta à
##   guarda, vem para cima e acerta a câmera — o vidro racha, "K.O.", a
##   câmera vai à lona — e SÓ ENTÃO comemora, com a vaia (derrota) ou o
##   aplauso de quem viu ele aguentar (empate). Até a build 207 ele
##   levantava os braços antes do soco final, e o jogador via a festa
##   antes do nocaute.
func _fechar_desfecho() -> void:
	var melhor = 0
	for soco in socos:
		melhor = int(max(melhor, int(soco["pontos"])))
	if _jogador_nocauteado:
		# Já foi nocauteado (a vida acabou): derrota, sem outro soco final.
		# A festa dele sai de `_levar_ko`, depois da luva; se a luva já
		# chegou, comemora agora.
		desfecho = "derrota"
		if arena != null and _ko_em < 0.0 and _ko_a_caminho < 0.0:
			arena.venceu("deboche")
		sons.play("torcida_vaia", -3.0)
		return
	if _nocaute_na_rodada:
		desfecho = "nocaute"
	elif melhor >= 6500:
		desfecho = "vitoria"
	elif melhor < 4000:
		desfecho = "derrota"
	else:
		desfecho = "empate"
	if arena != null:
		arena.fim_de_rodada(desfecho)
	match desfecho:
		"nocaute", "vitoria":
			if arena != null:
				arena.agitar(1.0, 7.5)
			sons.play("torcida_festa", -3.0)
		_:
			# O SOCO FINAL. A vaia (derrota) só vem depois do "K.O.".
			sons.stop("torcida_incentivo")
			_ko_em = 0.9
			_ko_paciencia = 0.0
			if desfecho == "empate":
				arena_frase = "ELE AGUENTOU… E AGORA VEM PRA CIMA!"
				if arena != null:
					arena.agitar(0.45, 4.0)
				sons.play("arena_publico", -4.0)
			else:
				arena_frase = "ELE NÃO CAIU… E AGORA VEM PRA CIMA!"

## QUANTO A ARENA FICA NO AR DEPOIS DO VEREDITO, antes da tabela.
##
## Era um número fixo e curto (1,15 s). Agora depende de como a rodada
## acabou: a festa de quem ganhou e, sobretudo, o deboche de quem perdeu
## precisam de tempo para acontecer — as vaias não cabem em um segundo.
func _espera_do_ranking() -> float:
	match desfecho:
		"derrota", "empate":
			return ESPERA_DO_RANKING_DEBOCHE
		"nocaute", "vitoria":
			return ESPERA_DO_RANKING_FESTA
	return ESPERA_DO_RANKING

func _disparar_veredito() -> void:
	sons.stop("score_loop")
	sons.music(-28.0)
	if _perdeu_sem_soco():
		# Sem soco não há nível para anunciar (o locutor dizia "fraco",
		# como se um soco tivesse contado): só a derrota e a vaia.
		verdict_time = 0.0
		moldura.set_estado(LedFrame.RESULTADO, Paleta.VERMELHO)
		fundo.matiz = Compat.cor(Paleta.VERMELHO, 0.10)
		sons.play("torcida_vaia", -3.0)
		return
	## O momento em que a máquina diz quanto valeu o soco. Um por golpe.
	verdict_time = 0.0
	proximo_fogo = 0.0
	var classe = GameDef.classificar(result_score)
	var cor: Color = classe["cor_faixa"]
	moldura.set_estado(LedFrame.RESULTADO, cor)
	# A tela inteira toma a cor da faixa, de leve: o veredito chega ao
	# canto do olho antes de a pessoa terminar de ler a palavra.
	fundo.matiz = Compat.cor(cor, 0.10)
	var alvo = _alvo()

	# O SOM E A COMEMORAÇÃO SÃO DO NÍVEL, não da faixa grossa.
	#
	# Antes três faixas decidiam por oito níveis, e NOCAUTE, PESO-PESADO,
	# LENDÁRIO e SOCO PERFEITO caíam todos no mesmo bloco: mesma
	# explosão, mesmo som, só a palavra mudando. Era exatamente o que a
	# pessoa que joga duas vezes seguidas percebe.
	var nivel: Dictionary = classe["nivel"]
	var id_nivel = str(nivel["id"])
	if id_nivel == "LEVE":
		# Golpe fraco recebe a reação curta enviada pelo operador.
		sons.play("not_supress", -2.0)
	elif _dois_socos_bons() and not _revelando_o_mais_forte:
		# A fala longa é reservada à conquista completa: dois bons golpes.
		# (Uma vez só: na apresentação do mais forte ela já foi dita.)
		sons.play("good_player", -2.0)
	else:
		sons.play(str(nivel["som"]), 0.5)
		# O primeiro bom golpe merece resposta, mas não a mesma festa
		# reservada a quem confirmou o desempenho no segundo.
		if socos.size() == 1:
			sons.play("win", -9.0)
	# O veredito é a fala da máquina: a trilha desce por todo o tempo em
	# que o nome do nível está sendo anunciado.
	sons.duck(16.0, 3.0)
	var receita = ImpactDirector.golpe(fx, alvo, nivel, CORES_FESTA)
	tremor = max(tremor, float(receita["tremor"]) * 0.8)
	clarao = max(clarao, float(receita["clarao"]) * 0.7)

	# O RECORDE TOCA NO PLACAR DO SOCO QUE FEZ O RECORDE: se o último não
	# foi o mais forte, a fanfarra espera a apresentação do mais forte.
	if posicao_no_ranking == 1 and result_score >= rodada_score:
		for sound in ["win", "medium", "lose", "legendary"]:
			sons.stop(sound)
		sons.play("record", -2.0)

# ======================================================================
# O ENSAIO GERAL
# ======================================================================
## NADA ACONTECE PELA PRIMEIRA VEZ NA FRENTE DO JOGADOR.
##
## Numa TV Box o que engasga não é o desenho de sempre, é o desenho
## NOVO: a primeira vez que um tipo de traço, uma cor de letreiro com
## contorno, o círculo do placar, o anúncio "NOVO CAMPEÃO", a tabela do
## Top 20, a rachadura ou o confete aparecem, o driver compila o shader e
## sobe a textura naquele quadro — e o quadro trava. Era exatamente o
## travamento da primeira rodada do dia.
##
## Enquanto o carregador cobre a tela, o jogo ENSAIA: um quadro por
## cena, desenhando cada tela pesada com dados de mentira (os oito níveis,
## o ranking em várias posições, a espera com a rachadura, a contagem, a
## abertura), e dispara uma vez cada efeito de partícula. Tudo o que é
## trocado para o ensaio é guardado antes e devolvido depois, no mesmo
## quadro — o estado real do jogo nunca muda.
## Os quadros do ensaio. ABERTURA MAIS CURTA (build 120): eram duas
## telas novas a cada QUATRO quadros (cada uma repetida no quadro
## seguinte, como respiro) e três quadros por etapa da arena — 82
## quadros de carregador, cada um desenhando a tela inteira e passando
## pela placa de vídeo. O que custa de verdade (letras novas, shaders
## novos) acontece uma vez só, no quadro em que a tela aparece; a
## repetição era tempo de tela de carregamento. Agora são duas telas por
## quadro, sem repetir, e dois quadros por etapa da arena: uns 30.
const ENSAIO_TELAS = 27
const ENSAIO_TELAS_POR_QUADRO = 2
const ENSAIO_QUADROS_2D = (ENSAIO_TELAS + ENSAIO_TELAS_POR_QUADRO - 1) / ENSAIO_TELAS_POR_QUADRO + 2
const ENSAIO_QUADROS_POR_ETAPA = 2
const ENSAIO_QUADROS = ENSAIO_QUADROS_2D + Arena3D.ETAPAS_DE_AQUECIMENTO * ENSAIO_QUADROS_POR_ETAPA + 2
const ENSAIO_NOTAS = [900, 2600, 5100, 7050, 8420, 9310, 9820, 9999]
const ENSAIO_POSICOES = [1, 2, 3, 6, 11, 17, 20, 0]
const ENSAIO_SALVA = [
	"state", "result_score", "displayed_score", "verdict_time", "result_time",
	"posicao_no_ranking", "ranking_announced", "ranking_started_at", "pancada_tempo",
	"pancada_nivel", "pancada_forca", "socos", "clarao", "tremor", "_rachadura",
	"_rachadura_t", "_cambaleio_t", "countdown_left", "pose_finished", "desfecho", "_ko_t",
	"arena_frase", "zoom_impacto", "ranking", "ultimo_soco_em",
	"rodada_score", "_revelou_o_mais_forte", "_revelando_o_mais_forte",
]
var _ensaio = -1
var _ensaio_ranking: Array = []
var _ensaio_feito = false

## Avança o ensaio um quadro e dispara as etapas da arena na hora certa.
func _passo_do_ensaio() -> void:
	_ensaio += 1
	if _ensaio == 1:
		Diario.marca("ENSAIO: montando a arena 3D")
		_montar_arena()
		Diario.marca("ENSAIO: arena montada")
	if _ensaio == 2:
		Diario.marca("ENSAIO: telas 2D")
	var q = _ensaio - ENSAIO_QUADROS_2D
	if q >= 0 and q % ENSAIO_QUADROS_POR_ETAPA == 0 and arena != null:
		var etapa = q / ENSAIO_QUADROS_POR_ETAPA
		if etapa <= Arena3D.ETAPAS_DE_AQUECIMENTO:
			Diario.marca("ENSAIO: arena etapa %d" % etapa)
			arena.etapa_de_aquecimento(etapa)
	if _ensaio > ENSAIO_QUADROS and _passo_da_prova():
		_encerrar_ensaio()

## Para o carregador: quanto do aquecimento já foi (0 a 1) e se acabou.
func aquecimento_progresso() -> float:
	if _ensaio_feito:
		return 1.0
	if _ensaio < 0:
		return 0.0
	return clamp(float(_ensaio) / float(ENSAIO_QUADROS + PROVA_QUADROS), 0.0, 1.0)

func aquecimento_pronto() -> bool:
	return _ensaio_feito or (_ensaio < 0 and not entrada_segurada)

func _encerrar_ensaio() -> void:
	if arena != null and arena.lutador == null:
		_montar_arena()
	if _ensaio < 0:
		return
	_ensaio = -1
	_prova = -1
	_ensaio_feito = true
	if arena != null:
		arena.etapa_de_aquecimento(Arena3D.ETAPAS_DE_AQUECIMENTO)
	fx.limpar()
	update()

## A ARENA VAI AO AR ANTES DO JOGO (build 125). "Sempre na primeira
## partida a câmera pula": o primeiro quadro da arena no ar era o primeiro
## DE VERDADE. As etapas do aquecimento desenham o ringue, a torcida e o
## lutador, mas nunca como na luta — a câmera parada, a imagem da arena
## nunca posta na tela e o MSAA conferido só no último quadro. Numa placa
## em que o MSAA falha, a arena seguia sem ele numa imagem que nenhum
## quadro do aquecimento tinha usado: no PC, 1,5 s de tela parada no
## primeiro quadro da primeira luta, e nunca mais. Agora o ensaio termina
## com a arena NO AR atrás do carregador: câmera andando, luzes, lutador e
## a tela da luta por cima, do jeito que ela vai aparecer.
##
## E O DEGRAU DE UMA BUILD NOVA SAI DAQUI. Cada build nova recomeça no
## degrau completo, e ele só descia DURANTE a primeira luta — com o tamanho
## novo esperando a luta seguinte: a primeira luta depois de instalar
## andava inteira no gráfico mais pesado, aos trancos. Na build nova estes
## mesmos quadros medem a velocidade (`PROVA_MEDIR` quadros por degrau) e
## descem o degrau antes da primeira luta. O carregador ainda está por
## cima (uma tela inteira a mais que na luta): a meta daqui é um pouco
## mais baixa que a da luta, que continua conferindo em janelas de 4 s.
##
## E SÓ DESCE O QUE ADIANTA (build 126). Um degrau que não deixou a arena
## pelo menos `PROVA_GANHO` mais rápida volta para o de cima, e a prova
## acaba: o que pesa ali é o processador, não os pixels, e encolher o 3D
## só deixaria o lutador borrado sem ganhar nada.
const PROVA_QUADROS = 4
const PROVA_ASSENTAR = 6
const PROVA_MEDIR = 24
const PROVA_META = 0.80
const PROVA_GANHO = 1.08
var _prova = -1
var _prova_q = 0
var _prova_us = 0
var _prova_tempos: Array = []
var _prova_qps_antes = 0.0
## Build nova (ou instalação nova): a prova mede e escolhe o degrau.
var _degrau_a_medir = true

## Um quadro da prova; true quando ela acabou.
func _passo_da_prova() -> bool:
	if arena == null or arena.lutador == null:
		return true
	var agora = OS.get_ticks_usec()
	var dt = float(agora - _prova_us) / 1000000.0
	_prova_us = agora
	_prova += 1
	if _prova == 0:
		Diario.marca("PROVA: arena no ar atrás do carregador%s" % (" (medindo o degrau)" if _degrau_a_medir else ""))
		return false
	if not _degrau_a_medir:
		return _prova >= PROVA_QUADROS
	_prova_q += 1
	if _prova_q <= PROVA_ASSENTAR:
		return false
	_prova_tempos.append(dt)
	if _prova_tempos.size() < PROVA_MEDIR:
		return false
	# a média sem o pior quadro: um soluço do Android não derruba o degrau
	var tempos = _prova_tempos.duplicate()
	tempos.sort()
	tempos.pop_back()
	var soma = 0.0
	for t in tempos:
		soma += t
	var qps = float(tempos.size()) / max(soma, 0.001)
	_prova_tempos.clear()
	_prova_q = 0
	var meta = float(Perfil.fps())
	var ultimo = Arena3D.DEGRAUS.size() - 1
	if _prova_qps_antes > 0.0 and qps < _prova_qps_antes * PROVA_GANHO:
		Diario.marca("PROVA: %.0f qps no degrau %d contra %.0f no %d — não adiantou, volta" % [
			qps, degrau_grafico, _prova_qps_antes, degrau_grafico - 1])
		_mudar_degrau_na_prova(degrau_grafico - 1)
		degrau_travado = true
		return _fim_da_prova()
	if qps >= meta * PROVA_META or degrau_grafico >= ultimo:
		Diario.marca("PROVA: %.0f qps no degrau %d (%s), fica" % [qps, degrau_grafico, Arena3D.DEGRAUS[degrau_grafico]])
		return _fim_da_prova()
	Diario.marca("PROVA: %.0f qps (meta %.0f), degrau %d → %d (%s)" % [
		qps, meta, degrau_grafico, degrau_grafico + 1, Arena3D.DEGRAUS[degrau_grafico + 1]])
	_prova_qps_antes = qps
	_mudar_degrau_na_prova(degrau_grafico + 1)
	return false

## Um instante fora do ar: o tamanho novo entra já.
func _mudar_degrau_na_prova(n: int) -> void:
	degrau_grafico = n
	arena.ligar(false)
	arena.aplicar_degrau(degrau_grafico)
	arena.ligar(true)

## O degrau está escolhido e guardado. Se o tamanho mudou no último passo,
## a arena ainda fica `PROVA_QUADROS` quadros no ar com ele: o primeiro
## quadro do tamanho novo também acontece atrás do carregador.
func _fim_da_prova() -> bool:
	_degrau_a_medir = false
	_salvar()
	_prova = 0
	return false

## A tela da luta por cima da arena no ar, com o estado real devolvido.
func _tela_da_prova() -> void:
	var guardado = {}
	for nome in ENSAIO_SALVA:
		var valor = get(nome)
		guardado[nome] = valor.duplicate() if (valor is Array or valor is Dictionary) else valor
	fundo.visible = true
	state = GameDef.State.ARMED
	_draw_partida()
	_draw_logo_do_alto()
	_logo_do_alto = false
	for nome in guardado:
		set(nome, guardado[nome])

func _draw_ensaio() -> void:
	if _prova >= 0:
		_tela_da_prova()
		return
	# os dois primeiros quadros são o da montagem: só a abertura, leve;
	# depois, `ENSAIO_TELAS_POR_QUADRO` telas novas por quadro; depois das
	# telas, a abertura leve
	if _ensaio < 2:
		_tela_do_ensaio(ENSAIO_TELAS)
		return
	var primeira = (_ensaio - 2) * ENSAIO_TELAS_POR_QUADRO
	if primeira >= ENSAIO_TELAS:
		_tela_do_ensaio(ENSAIO_TELAS)
		return
	for i in range(primeira, int(min(primeira + ENSAIO_TELAS_POR_QUADRO, ENSAIO_TELAS))):
		_tela_do_ensaio(i)

## Uma tela do ensaio, com dados de mentira, devolvendo o estado real.
func _tela_do_ensaio(i: int) -> void:
	var guardado = {}
	for nome in ENSAIO_SALVA:
		var valor = get(nome)
		guardado[nome] = valor.duplicate() if (valor is Array or valor is Dictionary) else valor
	if _ensaio_ranking.empty():
		var lista: Array = []
		for k in 14:
			Compat.atribuir(lista, RankingStore.insert(lista, 9400 - k * 290, "", "ENSAIO")["entries"])
		_ensaio_ranking = lista
	var nota: int = ENSAIO_NOTAS[i % ENSAIO_NOTAS.size()]
	socos = [
		{"pontos": nota, "velocidade": 5.0, "pico_g": 0.0, "duracao_ms": 0.0, "simulado": true},
		{"pontos": int(max(1, nota - 1234)), "velocidade": 4.0, "pico_g": 0.0, "duracao_ms": 0.0, "simulado": true},
	]
	ultimo_soco_em = animation_time - 0.1
	if ranking.size() < 8:
		Compat.atribuir(ranking, _ensaio_ranking)
	fundo.visible = true
	if i < 8:
		# O resultado de cada nível: número, nome, cor e o círculo.
		state = GameDef.State.RESULT
		result_score = nota
		rodada_score = nota
		displayed_score = float(nota)
		verdict_time = 0.4
		result_time = 1.0
		pancada_nivel = ScoreTier.de(nota)
		pancada_tempo = 0.12
		pancada_forca = float(nota) / float(GameDef.SCORE_MAX)
		clarao = 0.5
		_draw_partida()
		_draw_pancada()
		_draw_clarao()
		if i == 1:
			var nivel = ScoreTier.de(9999)
			ImpactDirector.golpe(fx, _alvo(), nivel, CORES_FESTA)
			ImpactDirector.festa(fx, _alvo(), nivel, CORES_FESTA)
	elif i < 16:
		# O anúncio e a tabela, em várias posições e momentos.
		state = GameDef.State.RESULT
		posicao_no_ranking = ENSAIO_POSICOES[i - 8]
		result_score = nota
		rodada_score = nota
		ranking_announced = true
		ranking_started_at = 0.0
		verdict_time = [0.3, 1.0, 1.8, 2.3, 2.7, 3.2, 4.5, 2.0][i - 8]
		_draw_ranking_reveal()
		if i == 9:
			fx.chuva_de_confete(1080.0, 30, CORES_FESTA, 1.0)
			fx.confete(Vector2(540.0, 1880.0), 28, CORES_FESTA, 900.0)
			fx.fogos(Vector2(540.0, 700.0), CORES_FESTA)
	elif i < 20:
		# A espera do soco, com a rachadura e a vista escurecendo.
		state = GameDef.State.ARMED
		if i == 16:
			_montar_rachadura(ALVO_DO_SOCO)
		_rachadura_t = 0.2
		_cambaleio_t = 0.3
		_draw_partida()
		_draw_soco_na_tela()
		if i == 19:
			_ko_t = 0.6
			_draw_ko()
	elif i < 23:
		state = GameDef.State.COUNTDOWN
		countdown_left = 2.4
		pose_finished = i == 22
		_draw_partida()
	else:
		state = GameDef.State.IDLE
		_draw_show_idle()
	_draw_logo_do_alto()
	_logo_do_alto = false
	for nome in guardado:
		set(nome, guardado[nome])

# ======================================================================
# O SOCO NA TELA E O CAMBALEIO
# ======================================================================
## A luva do lutador "acertou" o vidro: som, tranco, rachadura e o
## cambaleio sorteado.
## Perdeu por nocaute sem ter dado nenhum soco que valesse.
func _perdeu_sem_soco() -> bool:
	return _jogador_nocauteado and socos.empty()

## A vida do jogador acabou: o lutador vem para o soco final.
func _nocaute_do_jogador() -> void:
	if _jogador_nocauteado:
		return
	_jogador_nocauteado = true
	# NOCAUTE: o saco sobe JÁ, enquanto a queda é mostrada.
	_subir_saco_no_fim("jogador nocauteado")
	vida_jogador = 0.0
	golpe_registrado = true   # nenhum soco conta mais nesta rodada
	sons.stop("torcida_incentivo")
	arena_frase = "VOCÊ DEMOROU… E ELE NÃO PERDOOU!"
	_ko_em = 0.15
	# luva a caminho (até 2,2 s) + "K.O." + a queda assentando
	_fim_por_nocaute = 0.15 + 2.2 + KO_DURACAO + 0.6

func _levar_soco_na_tela() -> void:
	# CADA SOCO DO LUTADOR TIRA VIDA DE QUEM ESTÁ DEMORANDO.
	if state == GameDef.State.ARMED and not _jogador_nocauteado:
		vida_jogador = max(0.0, vida_jogador - DANO_DO_SOCO_NA_TELA)
		if vida_jogador <= 0.0:
			_nocaute_do_jogador()
	sons.play("hit", 2.0)
	sons.play("subgrave", -2.0)
	sons.play("arena_corpo", 0.0)
	sons.duck(12.0, 1.4)
	tremor = max(tremor, rand_range(24.0, 36.0))
	clarao = max(clarao, 0.14)
	var centro = ArenaQuadro.TELA.get_center() + Vector2(rand_range(-160.0, 160.0), rand_range(-200.0, 120.0))
	fx.faiscas(centro, 22, Paleta.CREME, 1100.0)
	fx.onda(centro, 40.0, 520.0, Paleta.CREME, 10.0, 0.45)
	_montar_rachadura(centro)
	_montar_cambaleio()

func _montar_cambaleio() -> void:
	# O CAMBALEIO É DA CÂMERA DA ARENA, e é liso: um balanço que morre
	# devagar, com frequências e fases sorteadas a cada vez (nunca sai
	# igual). Nada de congelar a imagem — travada lê como defeito.
	_cambaleio_t = 0.0
	_cambaleio_dur = rand_range(1.3, 2.0)
	if arena != null:
		arena.cambalear(_cambaleio_dur)

func _passo_do_cambaleio(passo: float) -> void:
	if _cambaleio_t >= 0.0:
		_cambaleio_t += passo
		if _cambaleio_t > _cambaleio_dur:
			_cambaleio_t = -1.0
	if _rachadura_t >= 0.0:
		_rachadura_t += passo
		if _rachadura_t > 1.4:
			_rachadura_t = -1.0

## O tremor do golpe, em pixels, aplicado só à imagem da arena.
func _tremor_da_arena() -> Vector2:
	if tremor <= 0.1:
		return Vector2.ZERO
	var t = min(tremor * 0.6, 22.0)
	return Vector2(rand_range(-t, t), rand_range(-t, t))

## A rachadura: galhos quebrados saindo do ponto do soco, sorteados.
func _montar_rachadura(centro: Vector2) -> void:
	_rachadura.clear()
	_rachadura_t = 0.0
	var galhos = Compat.randi_range(6, 9)
	for i in galhos:
		var ang = float(i) / float(galhos) * TAU + rand_range(-0.3, 0.3)
		var p = centro
		var linha = PoolVector2Array([p])
		for k in Compat.randi_range(3, 6):
			ang += rand_range(-0.45, 0.45)
			p += polar2cartesian(1.0, ang) * rand_range(40.0, 110.0)
			p = Compat.vclamp(p, ArenaQuadro.TELA.position + Vector2(6, 6), ArenaQuadro.TELA.end - Vector2(6, 6))
			linha.append(p)
			if randf() < 0.3:
				var q = p + polar2cartesian(1.0, ang + rand_range(0.6, 1.2) * (1.0 if randf() < 0.5 else -1.0)) * rand_range(30.0, 70.0)
				q = Compat.vclamp(q, ArenaQuadro.TELA.position + Vector2(6, 6), ArenaQuadro.TELA.end - Vector2(6, 6))
				_rachadura.append(PoolVector2Array([p, q]))
		_rachadura.append(linha)
	# o anel quebrado em volta do impacto
	var anel = PoolVector2Array()
	var raio = rand_range(34.0, 52.0)
	for k in 13:
		anel.append(centro + polar2cartesian(1.0, float(k) / 12.0 * TAU) * raio * rand_range(0.8, 1.2))
	_rachadura.append(anel)

func _draw_soco_na_tela() -> void:
	# Tudo DENTRO do quadro da arena: é o vidro dela que racha.
	var tela = ArenaQuadro.TELA
	if _rachadura_t >= 0.0 and not _rachadura.empty():
		var a = 1.0 - clamp((_rachadura_t - 0.5) / 0.9, 0.0, 1.0)
		for linha in _rachadura:
			Lote.borda(self, linha, Color(0.0, 0.0, 0.0, 0.35 * a), 6.0)
			Lote.borda(self, linha, Color(1.0, 0.98, 0.95, 0.85 * a), 2.5)
	if _cambaleio_t >= 0.0:
		# a vista escurece nas bordas do quadro, avermelhada, e volta
		var v = pow(1.0 - clamp(_cambaleio_t / _cambaleio_dur, 0.0, 1.0), 2.0) * 0.5
		var cor = Color(0.35, 0.0, 0.08, v)
		var borda = 110.0
		draw_rect(Rect2(tela.position, Vector2(tela.size.x, borda)), cor)
		draw_rect(Rect2(tela.position.x, tela.end.y - borda, tela.size.x, borda), cor)
		draw_rect(Rect2(tela.position.x, tela.position.y + borda, borda, tela.size.y - borda * 2.0), cor)
		draw_rect(Rect2(tela.end.x - borda, tela.position.y + borda, borda, tela.size.y - borda * 2.0), cor)

# ======================================================================
# ASSISTENTE DE CALIBRAÇÃO
# ======================================================================
## CALIBRAR É MEDIR A MÁQUINA, NÃO ADIVINHAR NÚMEROS.
##
## Cada gabinete responde diferente: o saco, a mola, onde o sensor foi
## parafusado, o quanto o pé da máquina cede. Regular isso por tentativa
## e erro nos passos de − e + significa descobrir que errou depois de a
## fila reclamar. O assistente mede: quatro passos, cinco golpes fracos,
## cinco fortes, e a conta sai por percentis em `Calibracao`.
const CALIB_PASSOS = ["REPOUSO", "GOLPES FRACOS", "GOLPES FORTES", "SUGESTÃO"]
const CALIB_REPOUSO_S = 4.0
const CALIB_BOTOES = {
	"calib_avancar": Rect2(560, 1600, 400, 72),
	"calib_repetir": Rect2(120, 1600, 400, 72),
	"calib_salvar": Rect2(560, 1690, 400, 72),
	"calib_cancelar": Rect2(120, 1690, 400, 72),
}

var calib_ativo = false
var calib_passo = 0
var calib_repouso_left = 0.0
var calib_ruido = 0.0
var calib_fracos: Array = []
var calib_fortes: Array = []
## O NÍVEL DE SINAL VISTO EM CADA GOLPE — só para a tela mostrar.
##
## No firmware óptico este campo é a leitura de A0, de 0 a 1: um nível de
## luz, NÃO uma aceleração. Ele já entrou em conta como se fosse g, e foi
## assim que um "ruído" virou gatilho e a máquina se estrangulou. Agora
## ele é o que sempre foi — um número para conferir a olho se o sensor
## está enxergando — e `Calibracao.sugerir` não o recebe mais.
var calib_sinais: Array = []
var calib_sugestao: Dictionary = {}

## O ASSISTENTE PELO CONTROLE REMOTO. Os quatro botões são uma grade 2x2:
## setas trocam de botão, OK aperta, Voltar cancela.
const CALIB_ORDEM = ["calib_repetir", "calib_avancar", "calib_cancelar", "calib_salvar"]
var _foco_calib = 1

func _navegar_calibracao(tecla: int, repetindo: bool) -> bool:
	match tecla:
		KEY_LEFT, KEY_RIGHT:
			_foco_calib ^= 1
		KEY_UP, KEY_DOWN:
			_foco_calib ^= 2
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not repetindo:
				_click_calibracao(CALIB_BOTOES[CALIB_ORDEM[_foco_calib]].get_center())
		KEY_BACK, KEY_ESCAPE:
			if not repetindo:
				_fechar_calibracao()
				_show_notice("CALIBRAÇÃO CANCELADA — NADA FOI MUDADO")
		_:
			return false
	sons.play("tick", -12.0)
	return true

func _abrir_calibracao() -> void:
	_foco_calib = 1
	calib_ativo = true
	calib_passo = 0
	calib_repouso_left = CALIB_REPOUSO_S
	calib_ruido = 0.0
	calib_fracos.clear()
	calib_fortes.clear()
	calib_sinais.clear()
	calib_sugestao = {}
	_show_notice("CALIBRAÇÃO: DEIXE O SACO PARADO")

func _fechar_calibracao() -> void:
	calib_ativo = false
	calib_sugestao = {}

## O relógio do passo de repouso. Só ele corre sozinho; os outros esperam
## golpe, e golpe não tem hora.
func _processar_calibracao(delta: float) -> void:
	if not calib_ativo or calib_passo != 0:
		return
	calib_repouso_left = max(0.0, calib_repouso_left - delta)
	if calib_repouso_left <= 0.0:
		calib_passo = 1
		sons.play("menu", -8.0)

## Um golpe chegou durante a calibração.
##
## Ele NÃO vira pontuação, não conta partida e não entra no ranking: a
## Central está aberta e a máquina está sendo medida, não jogada.
func _calibracao_recebeu(velocidade: float, pico: float) -> void:
	match calib_passo:
		0:
			# Em repouso, qualquer coisa que chegue é ruído — e o ruído é
			# justamente o que se quer medir.
			calib_ruido = max(calib_ruido, pico)
		1:
			calib_fracos.append(velocidade)
			calib_sinais.append(pico)
			sons.play("tick", -6.0)
			if calib_fracos.size() >= Calibracao.AMOSTRAS:
				calib_passo = 2
				sons.play("menu", -8.0)
		2:
			calib_fortes.append(velocidade)
			calib_sinais.append(pico)
			sons.play("tick", -3.0)
			if calib_fortes.size() >= Calibracao.AMOSTRAS:
				calib_passo = 3
				calib_sugestao = Calibracao.sugerir(calib_fracos, calib_fortes, calib_ruido, sensor_raio)
				_foco_calib = 3
				sons.play("record", -6.0)

func _click_calibracao(p: Vector2) -> void:
	if CALIB_BOTOES["calib_cancelar"].has_point(p):
		_fechar_calibracao()
		_show_notice("CALIBRAÇÃO CANCELADA — NADA FOI MUDADO")
	elif CALIB_BOTOES["calib_repetir"].has_point(p):
		_abrir_calibracao()
	elif CALIB_BOTOES["calib_avancar"].has_point(p):
		# Pular à mão serve para quem já tem o número na cabeça e só quer
		# a parte seguinte. Nunca inventa amostra: pular deixa o passo com
		# o que colheu, e a sugestão sai do que existe.
		if calib_passo == 0:
			calib_repouso_left = 0.0
		elif calib_passo < 3:
			calib_passo += 1
			if calib_passo == 3:
				calib_sugestao = Calibracao.sugerir(calib_fracos, calib_fortes, calib_ruido, sensor_raio)
				_foco_calib = 3
	elif CALIB_BOTOES["calib_salvar"].has_point(p):
		if calib_sugestao.empty():
			return
		hit_min_speed = float(calib_sugestao["vmin"])
		hit_max_speed = float(calib_sugestao["vmax"])
		# O SOCO DE REFERÊNCIA VEM DA MEDIÇÃO, e não de uma fração fixa
		# da faixa. É ele que decide quanto vale um soco comum NESTA
		# montagem, então é a parte da calibração que mais se sente na
		# fila — e a que mais depende de como este saco responde.
		score_ref_speed = float(calib_sugestao["vref"])
		sensor_vmin = hit_min_speed
		# O pulso não é escolhido: `_aplicar_faixas`, logo abaixo, o
		# recalcula com a mesma função que a sugestão usou. Copiar aqui
		# só mantém tela e disco em dia caso a ordem das chamadas mude.
		sensor_pulso_ms = float(calib_sugestao["pulso_ms"])
		_aplicar_faixas()
		_salvar()
		# O firmware precisa saber também: é ele que decide o que virar
		# HIT antes de qualquer coisa chegar ao jogo.
		_enviar_config()
		_fechar_calibracao()
		_show_notice("CALIBRAÇÃO SALVA E ENVIADA AO SENSOR")

func _draw_calibracao() -> void:
	var caixa = Rect2(60, 300, 960, 1500)
	_placa(caixa, 22.0, Paleta.CARTAO_BORDA)
	_placa(caixa.grow(-5.0), 19.0, Color("170c29"))
	_texto_arcade("CALIBRAÇÃO", 396.0, 62, Paleta.AMBAR, LARGURA_UTIL)

	# A trilha dos quatro passos, com o atual aceso.
	for i in range(CALIB_PASSOS.size()):
		var r = Rect2(110.0 + float(i) * 220.0, 440.0, 200.0, 54.0)
		var feito = i < calib_passo
		var atual = i == calib_passo
		var cor: Color = Paleta.VERDE if feito else (Paleta.AMBAR if atual else Color("321d55"))
		_cartao(r, cor if (feito or atual) else Color("120920"), Paleta.CARTAO_BORDA, 1.0, 2.0)
		_texto(
			str(CALIB_PASSOS[i]), r.position.y + 34.0, 15,
			Color("1c0f31") if (feito or atual) else Paleta.TINTA_LEVE,
			Compat.CENTRO, r.position.x, r.size.x
		)

	match calib_passo:
		0:
			_texto_arcade("NÃO ENCOSTE NO SACO", 620.0, 56, Color.white, LARGURA_UTIL)
			_rotulo("medindo o ruído de repouso do sensor", 690.0, Paleta.TINTA_FRACA)
			_texto_arcade("%.1f s" % calib_repouso_left, 820.0, 96, Paleta.AMBAR, LARGURA_UTIL)
			# O NÚMERO TEM DE DIZER A UNIDADE CERTA. Aqui ele vinha
			# escrito em "g", e no sensor óptico não é aceleração
			# nenhuma: é o nível de luz em A0, de 0 a 1. Rotular errado
			# é o começo de usar errado — foi assim que este valor foi
			# parar num campo de milissegundos.
			_rotulo("maior nível visto: %.3f (sinal de A0)" % calib_ruido, 900.0, Paleta.CIANO)
		1:
			_passo_de_golpes("CINCO GOLPES FRACOS", "bata de leve, como quem testa", calib_fracos)
		2:
			_passo_de_golpes("CINCO GOLPES FORTES", "bata com tudo, como o melhor cliente", calib_fortes)
		_:
			_resultado_da_calibracao()

	var pode_avancar = calib_passo < 3
	_botao(CALIB_BOTOES["calib_avancar"], "PULAR ESTE PASSO" if pode_avancar else "—", false, Paleta.CIANO, 19)
	_botao(CALIB_BOTOES["calib_repetir"], "COMEÇAR DE NOVO", false, Paleta.ROXO, 19)
	_botao(
		CALIB_BOTOES["calib_salvar"], "SALVAR E ENVIAR AO SENSOR",
		not calib_sugestao.empty(), Paleta.VERDE, 18
	)
	_botao(CALIB_BOTOES["calib_cancelar"], "CANCELAR", false, Paleta.VERMELHO, 19)
	var foco: Rect2 = CALIB_BOTOES[CALIB_ORDEM[_foco_calib]]
	var pulso = 0.6 + 0.4 * sin(animation_time * 6.0)
	draw_rect(foco.grow(6.0), Compat.cor(Paleta.AMBAR, 0.18 * pulso))
	draw_rect(foco.grow(6.0), Compat.cor(Paleta.AMBAR, pulso), false, 5.0)
	_rotulo("setas escolhem  •  OK aperta  •  VOLTAR cancela", 1566.0, Paleta.TINTA_FRACA)

func _passo_de_golpes(titulo: String, dica: String, amostras: Array) -> void:
	_texto_arcade(titulo, 600.0, 52, Color.white, LARGURA_UTIL)
	_rotulo(dica, 664.0, Paleta.TINTA_FRACA)
	# Uma casa por golpe: a pessoa que está batendo vê quantos faltam sem
	# precisar contar de cabeça enquanto bate.
	for i in range(Calibracao.AMOSTRAS):
		var r = Rect2(180.0 + float(i) * 148.0, 730.0, 128.0, 128.0)
		var tem = i < amostras.size()
		_cartao(r, Paleta.AMBAR if tem else Color("120920"), Paleta.CARTAO_BORDA, 1.0, 2.0)
		_texto(
			"%.1f" % float(amostras[i]) if tem else "—", r.position.y + 76.0, 26,
			Color("1c0f31") if tem else Paleta.TINTA_LEVE,
			Compat.CENTRO, r.position.x, r.size.x
		)
	_rotulo("m/s medidos pelo sensor", 900.0, Paleta.CIANO)

func _resultado_da_calibracao() -> void:
	if calib_sugestao.empty():
		_texto_arcade("SEM AMOSTRAS SUFICIENTES", 620.0, 44, Paleta.VERMELHO, LARGURA_UTIL)
		_rotulo("volte e registre os golpes", 690.0, Paleta.TINTA_FRACA)
		return
	_texto_arcade("SUGESTÃO", 580.0, 52, Paleta.VERDE, LARGURA_UTIL)
	# AS QUATRO LINHAS, NA ORDEM EM QUE SE LÊ A MÁQUINA: onde começa a
	# pontuar, quanto vale um soco comum, onde está o topo — e só então o
	# número que é consequência dos outros três.
	var linhas = [
		["VELOCIDADE MÍNIMA", "%.1f m/s" % float(calib_sugestao["vmin"]), str(calib_sugestao["porque_vmin"])],
		[
			"SOCO DE REFERÊNCIA (%d)" % ScoreCurve.PONTOS_DE_REFERENCIA,
			"%.1f m/s" % float(calib_sugestao["vref"]), str(calib_sugestao["porque_vref"]),
		],
		["VELOCIDADE MÁXIMA", "%.1f m/s" % float(calib_sugestao["vmax"]), str(calib_sugestao["porque_vmax"])],
		# ESTA LINHA DIZIA "SENSIBILIDADE, %.1f g" — e o número ia para
		# um campo que o firmware lê em MILISSEGUNDOS. Ver `Calibracao`.
		["PULSO MÍNIMO", "%.2f ms" % float(calib_sugestao["pulso_ms"]), str(calib_sugestao["porque_pulso"])],
	]
	for i in range(linhas.size()):
		var y = 640.0 + float(i) * 104.0
		_cartao(Rect2(120, y - 38.0, 840, 92), Color("120920"), Paleta.CARTAO_BORDA, 1.0, 1.5)
		_texto(str(linhas[i][0]), y, 20, Paleta.TINTA_FRACA, Compat.ESQUERDA, 150.0, 430.0)
		_texto(str(linhas[i][1]), y, 30, Paleta.AMBAR, Compat.DIREITA, 150.0, 780.0)
		_texto(str(linhas[i][2]), y + 28.0, 14, Paleta.TINTA_LEVE, Compat.ESQUERDA, 150.0, 780.0)

	# A CURVA QUE VAI VALER, desenhada antes de salvar. É o único jeito de
	# alguém discordar da sugestão com fundamento.
	_rotulo("A CURVA COM ESTES NÚMEROS", 1080.0, Paleta.CREME)
	var antes_min = hit_min_speed
	var antes_max = hit_max_speed
	var antes_ref = score_ref_speed
	hit_min_speed = float(calib_sugestao["vmin"])
	hit_max_speed = float(calib_sugestao["vmax"])
	score_ref_speed = float(calib_sugestao["vref"])
	_curva_desenhada(Rect2(120, 1110, 840, 170))
	hit_min_speed = antes_min
	hit_max_speed = antes_max
	score_ref_speed = antes_ref
	_apoio(
		"salvando, os valores vão para a máquina E para o firmware do sensor",
		1352.0, Paleta.TINTA_FRACA
	)

# ======================================================================
# SERIAL (MPU-6050 via GdSerial — protocolo V2)
# ======================================================================
func _iniciar_serial() -> void:
	_soltar_link()
	link = SerialLink.create_best()
	link.connect("line_received", self, "_on_serial_line")
	link.connect("opened", self, "_on_serial_opened")
	link.connect("closed", self, "_on_serial_closed")
	# Cada caminho novo começa com a ficha limpa: fila do zero, porta
	# fixada com crédito de novo, e o relógio da vigilância zerado.
	porta_atual = ""
	ultimo_sinal_ms = -1
	placa_respondeu = false
	sensor_presente = false
	firmware_optico_identificado = false
	placa_calibrando = false
	progresso_calibracao = 0
	_porta_da_vez = 0
	_varreduras = 0
	_falhas_da_porta_fixa = 0
	_porta_confirmada = false
	_caminho_provado = false
	_fila_de_portas = PoolStringArray()
	_caminho_desde = animation_time
	_proxima_escolha_de_caminho = animation_time + SEGUNDOS_ATE_TROCAR_DE_CAMINHO
	if not link.available():
		# NEM A EXTENSÃO NATIVA, NEM A PONTE POR PROCESSO.
		#
		# Antes desta mensagem o jogo dizia apenas "SEM EXTENSÃO SERIAL" e
		# calava — e quem estava na frente da máquina não tinha como saber
		# se faltava um arquivo, se o Windows recusou o PowerShell ou se o
		# cabo estava solto. Agora a frase diz o que a tentativa devolveu.
		#
		# E não é mais o fim da linha: `_poll_serial` continua batendo, e
		# passado o prazo o jogo REFAZ a escolha do caminho. Uma máquina
		# em que o PowerShell demorou a subir, ou em que o cabo USB chegou
		# depois, se conserta sozinha em vez de esperar por alguém.
		var motivo = link.motivo_da_falta()
		serial_status = "SEM CAMINHO ATÉ O ARDUINO — PROCURANDO OUTRO…"
		if not motivo.empty():
			serial_status += " (%s)" % motivo
		proxima_tentativa = animation_time + 1.0
		return
	_tentar_conectar()

## Desliga o backend anterior antes de escolher outro. Sem isto os sinais
## do backend velho continuariam chegando no jogo depois da troca, e duas
## camadas seriais falariam ao mesmo tempo sobre portas diferentes.
func _soltar_link() -> void:
	if link == null:
		return
	if link.is_connected("line_received", self, "_on_serial_line"):
		link.disconnect("line_received", self, "_on_serial_line")
	if link.is_connected("opened", self, "_on_serial_opened"):
		link.disconnect("opened", self, "_on_serial_opened")
	if link.is_connected("closed", self, "_on_serial_closed"):
		link.disconnect("closed", self, "_on_serial_closed")
	link.close_port()
	link.encerrar()
	link = null

## O sensor está falando com a máquina? Decide o que o cliente vê: com o
## Arduino ligado, a tela não mostra tecla nenhuma; na bancada, mostra.
func _sensor_ligado() -> bool:
	if link == null or not link.is_open() or not placa_respondeu or not sensor_presente:
		return false
	# STATUS/TELEMETRY chegam quatro vezes por segundo. Dois segundos sem
	# uma linha já não são conexão pronta para vender uma partida.
	return ultimo_sinal_ms >= 0 and OS.get_ticks_msec() - ultimo_sinal_ms <= 2000

## A PORTA CERTA SE DESCOBRE TENTANDO — não abrindo a primeira da lista.
##
## AQUI ESTAVA O "O ARDUINO NÃO FAZ NADA". O jogo pegava
## `portas_visiveis[0]`, abria, e ficava esperando. Num PC de gabinete
## quase nunca há uma porta só: o Windows inventa COM3 e COM4 para o
## Bluetooth, o leitor de cartão traz a dele. Abrindo a errada, o READY
## nunca chega — e o jogo NUNCA TENTAVA OUTRA. Ficava a noite inteira em
## "AGUARDANDO READY" numa porta que não tem placa nenhuma, com START e
## CRÉDITO mortos.
##
## Agora a lista é uma fila: abre, espera o tempo de a placa se
## apresentar, e se ela não se apresentar, passa para a próxima. A porta
## que responder fica.
##
## TRÊS SEGUNDOS VIROU CINCO, E CINCO VIROU OITO — E O RELÓGIO MUDOU DE
## LUGAR, que é a parte que importa.
##
## Abrir a porta RESETA o Arduino (é o DTR fazendo isso, não o jogo), e
## nem todo par placa/driver reseta e reinicia depressa: um bootloader
## clássico soma até dois segundos de espera própria antes de sequer
## começar o `setup()`, e um driver CH340 genérico pode demorar mais para
## o Windows terminar de enumerar a porta. Uma paciência curta cria um
## LAÇO: a porta reseta, o Arduino ainda está de pé quando o jogo desiste
## e fecha, o fechar-reabrir reseta de novo, e a placa NUNCA tem os dois
## segundos inteiros para chegar ao `Serial.println(F("READY..."))`.
##
## Mas o relógio estava contando a coisa errada. Ele começava quando o
## jogo PEDIA a abertura — e pela ponte por processo, entre o pedido e a
## porta aberta há um cano, um PowerShell e um driver. Num PC lento, ou
## com antivírus no meio, isso sozinho passa de cinco segundos: a
## paciência acabava ANTES de a porta existir, e a máquina varria a lista
## inteira sem nunca dar a nenhuma placa a chance de responder. É o
## retrato exato de "funciona no meu PC, não funciona no outro, com a
## mesma porta": a diferença não está na porta, está em quanto tempo
## aquela máquina leva para abrir uma.
##
## Agora são dois relógios. `ESPERA_DA_CONFIRMACAO` cobra o ENCANAMENTO:
## do pedido até a porta confirmar que abriu. `PORTA_PACIENCIA` cobra a
## PLACA: da porta aberta até a primeira linha válida. Nenhum dos dois
## desconta do outro.
## QUANTO SE ESPERA UMA PORTA FALAR, e por que o numero caiu.
##
## Oito segundos foram escolhidos quando o firmware so se apresentava
## DEPOIS de achar e calibrar o sensor -- dois segundos de bootloader mais
## dois de calibracao, e margem para um PC lento. Desde a V9 o `READY` sai
## como PRIMEIRA linha do `setup()`, antes do I2C e antes da calibracao:
## a placa se anuncia em pouco mais de dois segundos depois do reset do
## DTR, e a partir dai manda PINS quatro vezes por segundo.
##
## Quatro segundos e meio cobrem isso com o dobro de margem. E a conta que
## importa e a da FILA: com quatro portas antes da certa, oito segundos
## cada davam mais de meio minuto de "PROCURANDO ARDUINO..." com a placa
## espetada e falando. Era essa a demora.
const PORTA_PACIENCIA = 4.5
const ESPERA_DA_CONFIRMACAO = 15.0
## Uma ausência curta pode ser o Windows atendendo câmera e vídeo no mesmo
## controlador USB. Só reiniciamos a COM depois de silêncio realmente
## prolongado; durante COUNTDOWN/ARMED damos margem ainda maior para não
## resetar o Arduino exatamente quando o jogador vai socar.
const SERIAL_SILENCIO_NORMAL_MS = 20000
const SERIAL_SILENCIO_EM_JOGO_MS = 30000
## Calibrar e recuperar o barramento nunca deve fazer o jogo abandonar a
## COM que ja se identificou. O prazo grande e apenas uma rede de seguranca;
## o firmware V10 tem prazos internos de milissegundos em cada leitura.
const SERIAL_SILENCIO_CALIBRANDO_MS = 90000
## A PACIENCIA CURTA, para porta que o sistema NAO chama de placa.
##
## Bluetooth, leitor de cartao, porta virtual de impressora: elas ABREM
## normalmente e nunca dizem nada, e e nelas que a espera longa era
## desperdicada. Quando o gerenciador de dispositivos sabe distinguir (ver
## `SerialLink.portas_promissoras`), a porta anonima ganha um segundo e
## meio -- tempo de sobra para uma placa que ja estava ligada responder --
## e a fila anda.
##
## Se o sistema NAO souber distinguir nenhuma, a lista de promissoras vem
## vazia e TODAS ganham a paciencia inteira: "nao sei" nunca vira pressa.
const PORTA_PACIENCIA_ANONIMA = 1.5
## Depois de tantas falhas seguidas, a porta fixada na Central deixa de
## ser exclusiva e a varredura volta a incluir todas. Ver
## `_fila_de_tentativas`.
const FALHAS_ATE_SOLTAR_A_PORTA_FIXA = 2
## Tanto tempo sem uma única linha válida e o jogo TROCA DE CAMINHO até a
## placa. É o que faz a máquina funcionar num PC onde o caminho preferido
## não presta, sem ninguém para mexer em arquivo. Ver
## `SerialLink.create_best`.
const SEGUNDOS_ATE_TROCAR_DE_CAMINHO = 40.0
var _porta_da_vez = 0

## A PORTA FIXADA É PREFERÊNCIA, NÃO CADEADO — e este foi o "gato" que
## deixou a máquina presa numa porta que não existia.
##
## Fixar a porta na Central gravava o nome no disco, e a partir dali o
## jogo tentava SÓ AQUELA PORTA, para sempre, em qualquer máquina. Num PC
## onde o Nano aparece como COM3, um "COM5" gravado noutro dia é uma
## máquina morta com a placa espetada e funcionando do lado: a fila tinha
## um item só, e esse item estava errado. Pior: o arquivo de ajustes
## sobrevive à atualização do jogo, então o defeito atravessava versões.
##
## Agora a porta fixada vai na FRENTE da fila e ganha duas tentativas
## exclusivas — o bastante para ela vencer o sorteio quando está certa. Se
## não responder nessas duas, a varredura volta a incluir todas as portas
## e a máquina acha a placa onde ela estiver. A preferência continua
## valendo (ela é sempre a primeira tentada), mas deixou de ser um
## cadeado.
func _fila_de_tentativas() -> PoolStringArray:
	var fila = PoolStringArray()
	# Identificada nesta sessao vence qualquer preferencia antiga. Depois
	# de READY nao ha mais descoberta: esta e a placa que deve ser reaberta.
	if not porta_arduino_identificada.empty():
		fila.append(porta_arduino_identificada)
	# A PORTA QUE ACABOU DE APARECER entra antes da fixada — e por isso
	# sobrevive ao `return` da porta fixa logo abaixo. Um gabinete com a
	# porta travada na Central continua honrando a escolha do operador,
	# mas dá uma chance ao cabo que acabou de ser espetado, que é o gesto
	# que ele está fazendo enquanto olha para a tela.
	#
	# E ela só entra se AINDA estiver à vista: uma porta que apareceu e
	# sumiu no intervalo (o cabo que deu um mau contato) não pode
	# continuar furando a fila de uma busca que já seguiu em frente.
	if (
		not _porta_recem_chegada.empty()
		and portas_visiveis.has(_porta_recem_chegada)
		and not fila.has(_porta_recem_chegada)
	):
		fila.append(_porta_recem_chegada)
	if not porta_configurada.empty():
		if not fila.has(porta_configurada):
			fila.append(porta_configurada)
		if _falhas_da_porta_fixa < FALHAS_ATE_SOLTAR_A_PORTA_FIXA:
			return fila
	if not porta_serial_conhecida.empty() and not fila.has(porta_serial_conhecida):
		fila.append(porta_serial_conhecida)
	for porta in portas_visiveis:
		if not fila.has(porta):
			fila.append(porta)
	# A VARREDURA CEGA, o último recurso — e o que responde de vez a
	# "funcione em qualquer porta, em qualquer PC".
	#
	# Toda a fila acima depende de UMA coisa dar certo: o sistema
	# ENUMERAR as portas. E é exatamente essa a peça que falha de máquina
	# para máquina, sempre de um jeito diferente — que é por que o
	# diagnóstico não bate entre dois PCs com a mesma placa. O
	# `GetPortNames()` do Windows lê o registro e devolve vazio quando o
	# driver CH340 registrou a porta noutro lugar; a extensão nativa
	# devolve o dicionário num formato que a versão dela mudou; o
	# gerenciador de dispositivos está ocupado e a consulta volta seca.
	# Em todos esses casos a porta EXISTE, a placa está falando nela — e o
	# jogo nunca a tenta, porque ninguém lhe contou que ela está ali. Isso
	# é, ao pé da letra, a busca que nunca termina.
	#
	# A saída é não perguntar. Passada a primeira volta sem sucesso, o
	# jogo tenta os nomes de porta que EXISTEM NESTE SISTEMA POR
	# CONVENÇÃO, um por um, enumeração ou não. Porta que não existe recusa
	# na hora e sai da frente em fração de segundo, então a varredura
	# inteira custa poucos segundos — e ao fim dela não sobrou porta
	# nenhuma onde a placa pudesse estar escondida.
	return fila

## DÁ PARA PROCURAR AGORA SEM ATRAPALHAR QUEM ESTÁ JOGANDO?
##
## Só não dá enquanto o golpe está no ar — do 3-2-1 até o veredito sair.
## Ver o comentário de `TETO_DA_ESPERA_DO_SOCO`: a pausa é curta, tem
## teto, e nunca vira desistência.
## Pede a lista de portas. No Android ela vem do cache do plugin (a
## enumeração USB roda numa thread de lá), então não custa nada aqui.
func _pedir_a_lista() -> void:
	if link == null or not link.available():
		return
	if animation_time - _lista_pedida_em >= _espera_da_lista():
		_adotar_lista(link.list_ports())


## DE QUANTO EM QUANTO TEMPO SE OLHA PARA A LISTA DE PORTAS.
func _espera_da_lista() -> float:
	return ESPERA_DA_LISTA_NA_CENTRAL if central_aberta else ESPERA_DA_LISTA

## RECEBE A LISTA NOVA E REPARA NO QUE MUDOU.
##
## Trocar a lista em silêncio era o que fazia a máquina parecer burra: o
## cabo entrava, o sistema anunciava uma porta nova, o jogo guardava a
## porta nova numa variável e continuava a volta de onde estava — podia
## faltar meia fila até chegar nela, e até lá a tela dizia
## "DESCONECTADO". Uma porta que NASCE agora é a melhor pista que esta
## máquina vai ter, e agora ela fura a fila.
func _adotar_lista(novas: PoolStringArray) -> void:
	var antes = portas_visiveis
	portas_visiveis = novas
	_lista_ja_veio = true
	_lista_pedida_em = animation_time
	if not _lista_comparavel:
		# A primeira lista é o retrato de partida, não uma novidade.
		_lista_comparavel = true
		return
	# A porta que sumiu da lista não vai responder: dizer isso é melhor
	# do que continuar esperando por ela até a paciência acabar.
	if not porta_atual.empty() and antes.has(porta_atual) and not novas.has(porta_atual):
		serial_status = "%s SUMIU DA LISTA — O CABO SAIU?" % porta_atual
	# A porta que acabou de nascer fura a fila.
	for porta in novas:
		if antes.has(porta):
			continue
		_porta_recem_chegada = porta
		_porta_da_vez = 0
		# Largar a porta muda em que estávamos. Só a muda: se a placa já
		# está falando, uma porta nova é outro aparelho e não interessa.
		if link != null and link.is_open() and not placa_respondeu:
			link.close_port()
		serial_status = "PORTA NOVA: %s — ABRINDO AGORA" % porta
		proxima_tentativa = animation_time
		break

func _hora_de_procurar() -> bool:
	var no_meio_do_golpe = state in [
		GameDef.State.COUNTDOWN, GameDef.State.ARMED,
		GameDef.State.MEASURING, GameDef.State.RESULT,
	]
	if not no_meio_do_golpe:
		_busca_adiada_desde = -1.0
		return true
	if _busca_adiada_desde < 0.0:
		_busca_adiada_desde = animation_time
		return false
	return animation_time - _busca_adiada_desde >= TETO_DA_ESPERA_DO_SOCO

## O PASSO DO MOTOR, UMA VEZ POR QUADRO — e quase sempre sem dizer nada.
##
## `SacoMotor.passo()` devolve uma linha só quando há de fato algo novo a
## pedir: o saco não está onde deveria, o pedido ainda vale e já passou o
## intervalo mínimo desde a última vez. Na esmagadora maioria dos quadros
## ele devolve vazio e isto custa uma comparação.
##
## E ele vem ANTES de tudo o mais no `_poll_serial` de propósito: se a
## porta cair no meio de um curso, a placa desliga o motor sozinha pelo
## tempo, e este lado apenas para de pedir.
func _passo_do_motor() -> void:
	if link == null or not link.is_open() or not _firmware_do_motor_ok():
		return
	# SEM SUBIDA FORÇADA AO LIGAR (build 112). A build 111 mandava, na
	# primeira tela da ficha, a subida do curso INTEIRO (RECOLHE) mesmo com
	# o saco já em cima — o motor puxava 1,8 s contra o batente a cada vez
	# que a máquina era ligada (podia queimar o fusível da ponte H ou
	# embolar a corda). A volta da energia já é da placa: ela guarda na
	# EEPROM onde o saco estava e, ao ligar, sobe SÓ o que falta. A tela da
	# ficha continua mandando SUBIR (a placa anda só o que falta).
	var linha = saco.passo()
	if not linha.empty():
		link.send_line(linha)

func _tentar_conectar() -> void:
	# FALHA SILENCIOSA ERA O PIOR JEITO DE FALHAR.
	#
	# A conversa com o Arduino depende de uma extensão nativa (a
	# `gdserial`, um .dll ao lado do executável). Se ela não carregar —
	# arquivo faltando na exportação, arquitetura errada, antivírus que
	# apagou o .dll, ou o runtime do Visual C++ que ela precisa e que não
	# vem no Windows limpo —, `available()` volta falso e ESTA FUNÇÃO SAÍA
	# CALADA. O resultado é uma máquina em que START e CRÉDITO simplesmente
	# não existem, sem uma palavra na tela dizendo por quê: quem está do
	# outro lado procura fio solto durante horas por causa de um arquivo.
	#
	# É também o defeito que aparece SÓ NO COMPUTADOR NOVO, porque no PC
	# de quem desenvolve a extensão está sempre lá.
	if link == null or not link.available():
		# A FRASE PRECISA DIZER O QUE FAZER, e não só que deu errado.
		#
		# "SEM CAMINHO ATÉ O ARDUINO" é o estado em que NENHUM dos dois
		# caminhos subiu — nem a extensão nativa, nem a ponte por
		# processo. Num PC de destino a causa quase sempre é uma das duas
		# do arquivo docs/QUANDO_NAO_ACHA_O_ARDUINO.md, e as duas se
		# conferem em um minuto. Mandar a pessoa ler o protocolo serial
		# inteiro era mandá-la para o lugar errado.
		serial_status = "SEM CAMINHO ATÉ O ARDUINO — %s" % (
			link.motivo_da_falta() if link != null and not link.motivo_da_falta().empty()
			else "VEJA docs/QUANDO_NAO_ACHA_O_ARDUINO.md"
		)
		proxima_tentativa = animation_time + 1.0
		return
	# A PRIMEIRA LISTA É PEDIDA NA HORA, as seguintes no fundo. Na
	# primeira o jogo ainda está subindo e não há quadro para estragar; e
	# sem ela a fila nasceria vazia, o que ligaria a varredura cega antes
	# de a máquina ter olhado para as portas que o sistema anuncia.
	#
	# E O QUE MARCA "JÁ VEIO" É UMA BANDEIRA, NÃO A LISTA ESTAR VAZIA.
	# Numa máquina sem nenhuma serial ligada — que é o caso mais comum de
	# todos, e justamente aquele em que a busca roda a noite inteira — a
	# lista vazia É a resposta certa. Olhando para ela, o jogo concluía
	# que a lista nunca tinha chegado e refazia a enumeração no laço
	# principal a cada tentativa, que é exatamente o que esta thread veio
	# evitar.
	if not _lista_ja_veio:
		_adotar_lista(link.list_ports())
	else:
		_pedir_a_lista()
	_fila_de_portas = _fila_de_tentativas()
	if _fila_de_portas.empty():
		# PROCURAR TEM DE PARECER PROCURAR. A frase era só
		# "PROCURANDO ARDUINO…", parada, igual a si mesma minuto após
		# minuto — e para quem está na frente da máquina uma frase que não
		# muda é uma busca que travou. Com o caminho em uso e o número da
		# varredura à mostra, dá para ver a máquina trabalhando, e dá para
		# dizer ao telefone o que está escrito.
		_varreduras += 1
		# Sem porta nenhuma à vista já na primeira busca, a enumeração
		# desta máquina não está servindo: solta a varredura cega agora.
		serial_status = "PROCURANDO ARDUINO… (%s, busca %d, nenhuma porta à vista)" % [
			link.descricao(), _varreduras
		]
		proxima_tentativa = animation_time + 1.5
		_porta_da_vez = 0
		return
	# Dá a volta na lista: a placa pode ter sido espetada depois de a
	# máquina ligar, e a porta dela entra no fim.
	if _porta_da_vez >= _fila_de_portas.size():
		_porta_da_vez = 0
		_varreduras += 1
		_fila_de_portas = _fila_de_tentativas()
	var porta = _fila_de_portas[_porta_da_vez]
	_porta_da_vez += 1
	# Furar a fila vale UMA vez. Se a placa não estava ali, a porta nova
	# volta a ser uma porta como as outras e a fila segue normalmente —
	# senão um adaptador Bluetooth recém-pareado prenderia a busca.
	var acabou_de_chegar = porta == _porta_recem_chegada
	if acabou_de_chegar:
		_porta_recem_chegada = ""
	var marcada = link.portas_promissoras().has(porta)
	if acabou_de_chegar:
		serial_status = "ABRINDO %s — PORTA RECÉM-CONECTADA" % porta
	else:
		serial_status = "CONECTANDO %s%s (%d de %d, busca %d)" % [
			porta, " •" if marcada else "",
			_porta_da_vez, _fila_de_portas.size(), _varreduras + 1
		]
	_porta_confirmada = false
	_porta_pedida_em = animation_time
	_porta_aberta_em = animation_time
	Diario.marca("ARDUINO: abrindo %s" % porta)
	var abriu = link.open_port(porta, GameDef.SERIAL_BAUD)
	Diario.marca("ARDUINO: %s" % ("aberta" if abriu else "nao abriu (%s)" % link.motivo_da_falta()))
	if abriu:
		porta_atual = porta
		ultimo_sinal_ms = -1
		proximo_ping = animation_time + 1.0
	else:
		serial_status = "FALHA AO ABRIR %s" % porta
		# Nome inventado pela varredura cega costuma recusar na hora; não
		# se paga quase um segundo por cada uma das 64 possibilidades.
		var era_conhecida = portas_visiveis.has(porta) \
			or porta == porta_configurada or porta == porta_serial_conhecida
		proxima_tentativa = animation_time + (0.8 if era_conhecida else 0.15)

## QUANTO ESPERAR ESTA PORTA, especificamente.
##
## A porta que o Windows chama de Arduino/CH340/FTDI ganha a paciência
## inteira. A que ele não sabe nomear ganha a curta — é quase sempre
## Bluetooth ou leitor de cartão, que abre e nunca diz nada.
##
## E a regra de ouro: quando o sistema não sabe distinguir NENHUMA (lista
## de promissoras vazia), todas ganham a paciência inteira. Falta de
## informação não pode virar pressa, senão a máquina passa a descartar a
## porta certa num PC onde a enumeração é cega — que é justamente o PC
## onde tudo isso já é mais difícil.
func _paciencia_da_porta() -> float:
	if link == null:
		return PORTA_PACIENCIA
	var promissoras = link.portas_promissoras()
	if promissoras.empty():
		return PORTA_PACIENCIA
	# A porta fixada pelo operador é escolha de gente: paciência inteira.
	if not porta_configurada.empty() and porta_atual == porta_configurada:
		return PORTA_PACIENCIA
	return PORTA_PACIENCIA if promissoras.has(porta_atual) else PORTA_PACIENCIA_ANONIMA

## DESISTIR DESTA PORTA E PASSAR PARA A PRÓXIMA, num lugar só.
##
## Eram dois trechos parecidos e um deles esquecia de contar a falha da
## porta fixada. Um lugar só é o que garante que desistir signifique
## sempre a mesma coisa, venha a desistência do encanamento ou da placa.
func _desistir_da_porta(motivo: String) -> void:
	if not porta_configurada.empty() and porta_atual == porta_configurada:
		_falhas_da_porta_fixa += 1
		if _falhas_da_porta_fixa == FALHAS_ATE_SOLTAR_A_PORTA_FIXA:
			_show_notice(
				"%s NÃO RESPONDE — VARRENDO TODAS AS PORTAS" % porta_configurada
			)
	var tem_outras = _fila_de_tentativas().size() > 1
	var recado = "%s EM %s%s" % [
		motivo, porta_atual, " — TENTANDO A PRÓXIMA" if tem_outras else ""
	]
	if link != null:
		# `close_port` emite `closed`, e `_on_serial_closed` escreve
		# "DESCONECTADO" por cima. A frase que explica é a que fica.
		link.close_port()
	serial_status = recado
	proxima_tentativa = animation_time + (0.3 if tem_outras else 2.0)

func _poll_serial(_delta: float) -> void:
	if link == null:
		return
	_passo_do_motor()
	# O BATIMENTO VEM ANTES DE QUALQUER PERGUNTA, E É INCONDICIONAL.
	#
	# AQUI ESTAVA O DEFEITO QUE MATAVA A MÁQUINA PARA SEMPRE. Estava
	# assim:
	#
	#     if link == null or not link.available():
	#         return
	#     link.poll()
	#
	# `poll()` é o único batimento do backend — é DENTRO dele que a ponte
	# por processo ressuscita o ajudante que morreu. E `available()` da
	# ponte responde falso exatamente no intervalo em que ela está caída.
	# Ou seja: no instante em que o batimento passava a ser necessário,
	# ele parava. Um ajudante que caísse uma única vez (o PowerShell
	# morrendo, o cabo USB dando uma soluçada, a troca de receita) nunca
	# mais voltava, e a tela ficava congelada em "PROCURANDO ARDUINO…" até
	# alguém reiniciar o jogo. O código de ressurreição existia, estava
	# certo, e era inalcançável.
	link.poll()
	if _troca_de_caminho_pendente:
		_troca_de_caminho_pendente = false
		_trocar_de_caminho("conexão oscilou %d vezes em dois minutos" % QUEDAS_ATE_TROCAR_CAMINHO)
		return
	if not link.available():
		_sem_caminho_ate_a_placa()
		return
	# NA CENTRAL, A LISTA É VIGIADA MESMO COM UMA PORTA JÁ ABERTA.
	#
	# Abaixo, a lista só é pedida no ramo em que NENHUMA porta está
	# aberta. Mas o caso do técnico é o contrário: o jogo está sentado
	# numa porta muda, esperando os quatro segundos e meio de paciência,
	# e é bem nesse intervalo que o cabo entra. Sem isto, a porta nova só
	# seria notada depois de a paciência acabar — e a tela ficava parada
	# dizendo que não havia nada. Só enquanto a placa não respondeu: com
	# a placa falando, mexer na lista não serve para nada.
	if central_aberta and not placa_respondeu:
		_pedir_a_lista()
	if not link.is_open():
		# Nada de USB durante o carregamento, com uma janela do Android na
		# frente, ou antes de a janela da câmera ter sido respondida (uma
		# janela de cada vez).
		var pode = not entrada_segurada and animation_time >= _perifericos_em and Porteiro.livre() \
			and (camera_service == null or camera_service.permissao_resolvida())
		if animation_time >= proxima_tentativa and _hora_de_procurar() and pode:
			_tentar_conectar()
		return
	if not _porta_confirmada and animation_time - _porta_pedida_em > ESPERA_DA_CONFIRMACAO:
		# O PEDIDO DE ABERTURA SUMIU NO ENCANAMENTO. Não é a placa: é o
		# ajudante, o cano ou o driver. Ver `ESPERA_DA_CONFIRMACAO`.
		_desistir_da_porta("NÃO ABRIU")
		return
	if _porta_confirmada and ultimo_sinal_ms < 0 and animation_time - _porta_aberta_em > _paciencia_da_porta():
		# CALADA DESDE QUE ABRIU: NÃO É O ENCANAMENTO. Ver o comentário de
		# `PORTA_PACIENCIA`, acima, para o motivo do número.
		_desistir_da_porta("SEM RESPOSTA")
		return
	if not _porta_confirmada:
		return
	if ultimo_sinal_ms < 0 and animation_time >= proximo_ping:
		# Ainda não vimos o READY: cutuca a placa.
		link.send_line("PING")
		proximo_ping = animation_time + 1.0
	elif ultimo_sinal_ms >= 0 and animation_time >= proximo_ping:
		link.send_line("PING")
		proximo_ping = animation_time + 5.0
	var limite_silencio = SERIAL_SILENCIO_NORMAL_MS
	if placa_calibrando:
		limite_silencio = SERIAL_SILENCIO_CALIBRANDO_MS
	elif state in [GameDef.State.COUNTDOWN, GameDef.State.ARMED]:
		limite_silencio = SERIAL_SILENCIO_EM_JOGO_MS
	var silencio_ms = OS.get_ticks_msec() - ultimo_sinal_ms if ultimo_sinal_ms >= 0 else 0
	if ultimo_sinal_ms >= 0 and silencio_ms > 6000 and animation_time >= proximo_ping:
		# Antes de tocar na porta, confirma com pings rápidos. A ponte segue
		# lendo em paralelo e qualquer resposta cancela naturalmente o prazo.
		link.send_line("PING")
		proximo_ping = animation_time + 1.0
		serial_status = "VERIFICANDO SINAL — %s" % porta_atual
	if ultimo_sinal_ms >= 0 and silencio_ms > limite_silencio:
		# SILÊNCIO PROLONGADO NÃO PODE SER SÓ UM AVISO NA TELA.
		#
		# Antes disto, "SEM RESPOSTA" era só texto: a porta continuava
		# aberta, o PING continuava saindo a cada cinco segundos, e se o
		# Arduino tivesse de fato travado ou o cabo USB tivesse dado uma
		# soluçada, NADA nunca mais chegava — o jogo ficava com aquele
		# aviso na tela e o soco morto até alguém reiniciar a máquina. É
		# exatamente o "se demorar um pouco, ele não lê mais": não é o
		# firmware que esquece de responder, é o jogo que nunca tenta de
		# novo depois de perceber o silêncio.
		#
		# Agora o silêncio fecha a porta e entra na MESMA fila de conexão
		# do início — reabre a mesma porta (ou a próxima, se houver mais
		# de uma), do zero, com toda a lógica de PORTA_PACIENCIA de novo.
		# Uma reconexão automática devolve a máquina sem intervenção;
		# não reconectar nunca é que perde a máquina a noite inteira.
		serial_status = "SEM RESPOSTA HÁ %d s — %s — RECONECTANDO" % [int(silencio_ms / 1000), porta_atual]
		var recado = serial_status
		link.close_port()
		serial_status = recado
		return

## Sem plugin USB (APK gerado sem o addon, ou fora do Android): diz o
## motivo e tenta montar o caminho de novo a cada tanto.
func _sem_caminho_ate_a_placa() -> void:
	porta_atual = ""
	_porta_confirmada = false
	serial_status = "SEM CAMINHO ATÉ O ARDUINO"
	var motivo = link.motivo_da_falta()
	if not motivo.empty():
		serial_status += " (%s)" % motivo
	if animation_time >= _proxima_escolha_de_caminho:
		_trocar_de_caminho("nenhum caminho respondeu")

func _trocar_de_caminho(motivo: String) -> void:
	_trocas_de_caminho += 1
	_iniciar_serial()
	var agora = link.descricao() if link != null else "nenhum"
	serial_status = "TROCANDO DE CAMINHO — %s → %s" % [motivo, agora]

func _on_serial_opened(porta: String) -> void:
	porta_atual = porta
	placa_calibrando = false
	progresso_calibracao = 0
	# A PORTA CONFIRMOU. É daqui que a paciência com a PLACA começa a
	# contar, e não de quando o jogo pediu. Ver `PORTA_PACIENCIA`.
	_porta_confirmada = true
	_porta_aberta_em = animation_time
	serial_status = "AGUARDANDO READY — %s" % porta

func _on_serial_closed(_porta: String) -> void:
	# PORTA QUE NUNCA FALOU NÃO MERECE ESPERA. A fila só anda quando esta
	# pausa termina: três segundos por porta (o valor antigo) numa máquina
	# com seis portas COM é meio minuto de máquina morta em cada volta, e
	# com a varredura cega seria minutos. Uma porta que recusou ou que
	# nunca disse nada sai da frente em um terço de segundo; só a que
	# ESTAVA falando e caiu ganha o segundo inteiro, porque nesse caso a
	# pausa é para o driver soltar a porta antes de reabri-la.
	var estava_falando = ultimo_sinal_ms >= 0
	if estava_falando:
		var agora_ms = OS.get_ticks_msec()
		var recentes: Array = []
		for instante in _quedas_do_caminho:
			if agora_ms - instante <= JANELA_DE_QUEDAS_MS:
				recentes.append(instante)
		_quedas_do_caminho = recentes
		_quedas_do_caminho.append(agora_ms)
		if _quedas_do_caminho.size() >= QUEDAS_ATE_TROCAR_CAMINHO:
			_caminho_provado = false
			_troca_de_caminho_pendente = true
			_quedas_do_caminho.clear()
	# "DESCONECTADO" ERA A FRASE ERRADA, E ERA A QUE MAIS SE VIA.
	#
	# Ela é um veredito — soa como fim de linha, como se não houvesse
	# nada acontecendo — e era o que a Central mostrava justamente nos
	# segundos em que a máquina mais trabalha: logo depois de a porta
	# cair, com a reconexão já marcada para daqui a um décimo de
	# segundo. Quem estava com o cabo na mão lia "desconectado" e
	# concluía que o jogo tinha desistido.
	#
	# Estas duas dizem o que aconteceu e o que vem a seguir, que é a
	# única coisa que alguém na frente do gabinete quer saber.
	if _porta.empty():
		serial_status = "PROCURANDO A PLACA…"
	elif estava_falando:
		serial_status = "A PLACA CAIU EM %s — RECONECTANDO" % _porta
	else:
		serial_status = "%s FECHOU — SEGUINDO A BUSCA" % _porta
	# Se esta porta ja disse READY,PUNCH_MPU6050, o problema nao e
	# descoberta. Reabre a mesma COM primeiro, sem reiniciar a varredura em
	# portas que sabemos nao serem a placa.
	if not _porta.empty() and _porta == porta_arduino_identificada:
		porta_serial_conhecida = _porta
		_porta_da_vez = 0
	porta_atual = ""
	ultimo_sinal_ms = -1
	_porta_confirmada = false
	placa_respondeu = false
	sensor_presente = false
	firmware_optico_identificado = false
	placa_calibrando = false
	progresso_calibracao = 0
	proxima_tentativa = animation_time + (1.0 if estava_falando else 0.18)
	# ESPERANDO A AUTORIZAÇÃO, NÃO SE INSISTE. Reabrir a porta 5 vezes por
	# segundo enquanto a janela do Android está na tela era USB sendo
	# enumerada sem parar — processador ocupado à toa.
	if link != null and link.aguardando_permissao():
		proxima_tentativa = animation_time + 2.5
	if estava_falando:
		sons.play("disconnect_alert", -4.0)
	# A PLACA CAIU NO MEIO DA RODADA (build 130): o relógio do soco PARA e a
	# rodada espera a placa voltar (`_esperando_o_sensor_voltar`). Um soco
	# forte sacode o gabinete — o cabo, a fonte do motor — e o Arduino
	# reinicia em dois ou três segundos; encerrar a rodada na hora jogava o
	# jogador de volta para a abertura no meio da luta.
	var rodada_no_meio = state in [GameDef.State.COUNTDOWN, GameDef.State.ARMED, GameDef.State.MEASURING] \
		or (state == GameDef.State.RESULT and not _rodada_terminou())
	if not central_aberta and rodada_no_meio:
		if _sensor_caiu_em < 0.0:
			_sensor_caiu_em = animation_time
		_show_notice("SENSOR RECONECTANDO — AGUARDE")

func _on_serial_line(line: String) -> void:
	var msg = ArduinoProtocol.parse(line)
	if msg.empty() or str(msg.get("type", "")) == "":
		return
	ultimo_sinal_ms = OS.get_ticks_msec()
	# Uma linha válida prova que este caminho funciona.
	_caminho_desde = animation_time
	_caminho_provado = true
	# QUALQUER LINHA VÁLIDA JÁ PROVA A PORTA — não só o `READY`.
	#
	# O jogo esperava o `READY` para dizer "CONECTADO", e o `READY` sai
	# UMA vez, no arranque da placa. Quando o jogo reinicia e o Arduino
	# não — a máquina ligada, o operador fechando e abrindo o jogo, ou o
	# driver que não reseta a placa ao abrir a porta — esse `READY` já
	# passou há muito. A porta certa ficava então em "AGUARDANDO READY"
	# para sempre, mesmo com a placa despejando TELEMETRY e PINS quatro
	# vezes por segundo naquela mesma porta: a máquina estava vendo os
	# dados e dizendo que não havia ninguém.
	#
	# Uma linha que o protocolo entendeu só pode ter vindo do firmware.
	# Isso é a prova, e é o bastante.
	if not placa_respondeu:
		placa_respondeu = true
		Porteiro.arduino_resolvido()
		serial_status = "CONECTADO %s" % porta_atual
		# O MOMENTO EM QUE A PLACA FALA MERECE SER VISTO E OUVIDO.
		#
		# É o instante que o técnico está esperando de olho na tela, e
		# até aqui ele era uma linha de status trocando em corpo 14 —
		# invisível se a pessoa estava olhando para o conector, que é
		# exatamente onde ela está olhando. `_show_notice` não serve:
		# a faixa de aviso foi removida da tela do jogo a pedido, e a
		# chamada não desenha mais nada.
		#
		# O que serve é marcar a HORA e deixar o seletor da Central
		# comemorar por um segundo e meio (ver `_seletor_porta_refinado`),
		# com um toque curto para quem não estava olhando.
		#
		# E é honesto: nada disso sai antes daqui, porque antes daqui não
		# há prova nenhuma de que o que está na porta seja a placa.
		_placa_achada_em = animation_time
		sons.play("menu", -10.0)
	match str(msg["type"]):
		"READY":
			serial_status = "CONECTADO %s" % porta_atual
			var ja_identificado = firmware_optico_identificado
			var dispositivo = str(msg.get("device", "")).strip_edges().to_upper()
			firmware_versao = str(msg.get("version", "")).strip_edges().to_upper()
			# Aceita as identificações das revisões do firmware MH/LM393. O
			# hardware óptico não deve ser rejeitado apenas porque a etiqueta
			# mudou entre PUNCH_OPTICAL, PUNCH_MH e PUNCH_LM393.
			firmware_optico_identificado = dispositivo in ["PUNCH_OPTICAL", "PUNCH_MH", "PUNCH_LM393"] \
				or "OPTICAL" in dispositivo or "LM393" in dispositivo
			# O firmware responde READY também a cada PING. Só o PRIMEIRO
			# READY põe a máquina em "calibrando"; os seguintes só marcam a
			# hora, e viram religamento se um CALIBRATING vier logo atrás
			# (ver "CALIBRATING"). Antes, cada PING deixava o jogo preso em
			# "calibrando" até a próxima calibração, que nunca vinha.
			if firmware_optico_identificado and ja_identificado:
				_ready_repetido_em = animation_time
			elif firmware_optico_identificado:
				# A placa acabou de aparecer: o jogo repete na hora o que
				# quer do saco (fora da partida: enrolado em cima).
				saco.reafirmar()
				_motor_identificado_em = animation_time
				porta_arduino_identificada = porta_atual
				placa_calibrando = true
				progresso_calibracao = 0
				mensagem_sensor_publica = "MANTENHA O ALVO PARADO"
				# Grava a COM assim que a PLACA se identifica. Esperar o sensor
				# terminar de calibrar era o que fazia o jogo esquecer a COM
				# certa justamente quando ela travava aos 70%.
				var rota_mudou = false
				if not porta_atual.empty() and porta_serial_conhecida != porta_atual:
					porta_serial_conhecida = porta_atual
					rota_mudou = true
				if link != null and caminho_serial_conhecido != link.nome_do_caminho():
					caminho_serial_conhecido = link.nome_do_caminho()
					rota_mudou = true
				if rota_mudou:
					_salvar()
			# PLACA ENCONTRADA NÃO É SENSOR ENCONTRADO.
			#
			# O firmware passou a mandar o `READY` ANTES de procurar o
			# MPU-6050, para que a máquina se apresente mesmo com o sensor
			# solto — foi assim que os botões voltaram a funcionar sem
			# sensor. Mas a chave da bancada não pode mais desligar aqui:
			# desligaria a barra de espaço numa máquina em que NÃO HÁ como
			# socar, e aí não sobraria jeito nenhum de jogar.
			#
			# Quem desliga a bancada agora é a prova de que o sensor
			# existe: o `OK,MPU` do firmware, ou o primeiro golpe medido.
			if firmware_optico_identificado and not ja_identificado:
				sensor_presente = false
				_enviar_config()
			elif not firmware_optico_identificado:
				sensor_presente = false
				placa_calibrando = false
				serial_status = "FIRMWARE INCOMPATÍVEL — USE O ÓPTICO"
		"PINS":
			pino_start = bool(msg["start"])
			pino_credito = bool(msg["credit"])
		"FIM":
			saco.receber_fim(msg)
		"SENSOR_CIMA":
			saco.receber_sensor(int(msg["estado"]))
		"MOTOR":
			# A PLACA É QUEM SABE ONDE O SACO ESTÁ. O jogo só pede; quem
			# conta o curso, lê o fim de curso e desliga o motor é o
			# firmware — inclusive se este programa fechar no meio.
			saco.receber(msg)
			_motor_relatos += 1
			_motor_ultimo_relato_em = animation_time
		"SACO":
			saco.permil = int(msg["permil"])
			# A LINHA SACO SÓ EXISTE NO FIRMWARE DE MOTOR (V10 em diante): é
			# a prova de que a placa tem o motor por tempo, mesmo que o READY
			# com o número da versão tenha se perdido ao ligar. O motor nunca
			# fica parado por falta de uma linha de apresentação.
			_firmware_por_saco = true
			saco.placa_tem_motor = true
		"AVISO":
			if str(msg.get("code", "")) == "DESCE_SO_DO_TOPO":
				print("SACO: a placa sobe ate o topo antes de descer (AVISO,DESCE_SO_DO_TOPO)")
				Diario.marca("SACO: placa subiu ate o topo antes de descer")
		"TESTE":
			# O TESTE DO MOTOR (firmware V9): desce 1,5 s, pausa, sobe.
			_motor_teste_fase = str(msg.get("fase", ""))
			_motor_ultimo_relato_em = animation_time
			match _motor_teste_fase:
				"DESCE": _show_notice("TESTE: O MOTOR ESTÁ DESCENDO — OLHE O SACO")
				"SOBE": _show_notice("TESTE: O MOTOR ESTÁ SUBINDO — OLHE O SACO")
				"FIM": _show_notice("TESTE TERMINADO — SE O SACO NÃO MEXEU, É LIGAÇÃO OU FONTE")
		"PONG":
			if not porta_atual.empty() and not serial_status.begins_with("CONECTADO"):
				serial_status = "CONECTADO %s" % porta_atual
		"CALIBRATING":
			if not firmware_optico_identificado:
				return
			# READY seguido de calibração = a placa religou sozinha (queda
			# de energia, reset). Ela voltou com a configuração de fábrica:
			# a nossa é reenviada assim que a calibração terminar.
			# A MEDIDA DO REPOUSO COM O SACO EMBAIXO (firmware V12, ver
			# `_preparar_o_feixe_embaixo`) é do jogo, dura meio segundo e não
			# é religamento: a tela não pisca "MANTENHA O ALVO PARADO".
			if _remedindo_repouso:
				return
			if animation_time - _ready_repetido_em < 1.5 and animation_time - _config_enviada_em > 3.0:
				_reenviar_config = true
				# Religou sozinha: perdeu o pedido do saco junto.
				saco.reafirmar()
			_ready_repetido_em = -99.0
			placa_calibrando = true
			progresso_calibracao = int(msg["percent"])
			mensagem_sensor_publica = "MANTENHA O ALVO PARADO"
			serial_status = "CALIBRANDO %d%%" % int(msg["percent"])
		"CALIBRATED":
			if not firmware_optico_identificado:
				return
			# Só existe calibração concluída se o MPU respondeu e forneceu
			# amostras; isto também reconhece firmwares V9 anteriores, que
			# ainda não mandavam OK,MPU no primeiro arranque.
			placa_calibrando = false
			progresso_calibracao = 100
			mensagem_sensor_publica = ""
			# A calibração desarma a placa (o firmware zera o arme nela).
			_placa_desarmou()
			var silenciosa = _remedindo_repouso
			_remedindo_repouso = false
			if _reenviar_config:
				_reenviar_config = false
				_enviar_config()
			_sensor_apareceu()
			serial_status = "CONECTADO %s" % porta_atual
			# REARMA SÓ SE O SACO DEIXA: com o saco ainda em cima (esperando
			# descer), um arme agora deixaria o feixe ouvindo lá no alto, e um
			# balanço qualquer gastaria o arme do primeiro soco.
			if state == GameDef.State.ARMED and not central_aberta and _pode_armar_agora():
				_armar_sensor_optico()
			if not silenciosa:
				_show_notice("SENSOR CALIBRADO")
		"BUTTON":
			var nome_botao = str(msg["button"])
			# CONFIG e o F9 fisico: funciona tanto com a Central aberta quanto
			# fechada e nunca consome credito nem inicia partida.
			if nome_botao == "CONFIG":
				_toggle_central()
				return
			# O CONTADOR SOBE SEMPRE, inclusive com a Central aberta.
			#
			# É ele que prova ao técnico que o fio está certo: aperta o
			# botão, o número sobe. Sem isso, "o botão não funciona" pode
			# ser fio solto, pino errado, placa muda ou o jogo ignorando —
			# quatro problemas com o mesmo sintoma. Com o contador, dois
			# deles se descartam em um segundo.
			if nome_botao == "CREDIT":
				serial_credito += 1
			else:
				serial_start += 1
			if central_aberta:
				return
			if nome_botao == "CREDIT":
				_add_credit()
			else:
				_pressionou_start()
		"HIT":
			if firmware_optico_identificado:
				# Um HIT medido gasta o arme na placa (ela volta a esperar ARM).
				_placa_desarmou()
				_receber_hit(msg)
		"TELEMETRY":
			if not firmware_optico_identificado:
				return
			_sensor_apareceu()
			telemetria = "feixe %s  •  A0 %.0f%%  •  última %.2f m/s" % [
				"INTERROMPIDO" if msg["accel"].x > 0.5 else "LIVRE",
				msg["accel"].y * 100.0, msg["velocity"],
			]
		"REJECT":
			_recusa_da_placa(msg)
		"NOISE":
			_sensor_apareceu()
		"STATUS":
			sensor_forca = float(msg["force_g"])
			sensor_gatilho = float(msg["trigger_g"])
			if sensor_forca > sensor_forca_maxima:
				sensor_forca_maxima = sensor_forca
		"SATURATION":
			# SATURAÇÃO NÃO VIRA 9999. O sensor chegou ao fim da escala e
			# parou de medir: a máquina não sabe quanto aquele golpe valeu,
			# e chutar o teto seria inventar. Fica registrado para a
			# Central, que é onde alguém pode aumentar a faixa do MPU.
			saturacao_recente = "%s às %s" % [
				str(msg["source"]), Time.get_time_string_from_system(true)
			]
			_show_notice("SATURAÇÃO NO %s — AUMENTE A FAIXA DO SENSOR" % str(msg["source"]))
		"OK":
			# OK,MPU prova que o componente respondeu, mas START so e
			# liberado por CALIBRATED/TELEMETRY. Firmwares antigos podiam
			# enviar OK mesmo quando a calibracao acabava de falhar.
			var detalhe = str(msg.get("detail", ""))
			if detalhe == "OPTICAL" and not sensor_presente:
				serial_status = "SENSOR ENCONTRADO — PREPARANDO"
			elif detalhe == "ARM":
				# A PLACA CONFIRMOU O ARME: é isto que libera o "VAI!" depois
				# da descida (ver `_esperando_o_saco`).
				if _arme_enviado:
					_arme_confirmado = true
			elif detalhe == "RESET":
				_placa_desarmou()
		"ERROR":
			if str(msg["code"]) in ["NO_MPU", "MPU_LEITURA"]:
				# SEM SENSOR A MÁQUINA CONTINUA DE PÉ: botões e crédito
				# seguem funcionando pela serial; só o soco depende do
				# MPU-6050. Dizer isso é melhor do que dizer "erro".
				sensor_presente = false
				placa_calibrando = false
				mensagem_sensor_publica = "SENSOR DE SOCO INDISPONÍVEL"
				serial_status = "PLACA OK, SEM SENSOR — CONFIRA SDA/SCL"
				_show_notice("SENSOR DE SOCO INDISPONÍVEL")
			elif str(msg["code"]) == "CALIB_MOVIMENTO":
				sensor_presente = false
				placa_calibrando = true
				progresso_calibracao = 0
				mensagem_sensor_publica = "MANTENHA O ALVO PARADO"
				serial_status = "CALIBRAÇÃO INTERROMPIDA POR MOVIMENTO"
				_show_notice("MANTENHA O ALVO PARADO")
			elif str(msg["code"]) == "FIM_CIMA":
				# O saco subiu o tempo de curso inteiro e a chave de cima
				# não abriu: a placa cortou o motor e travou a subida, para
				# o mecanismo não ficar forçando o topo rodada após rodada.
				saco.travou()
				_show_notice("O SENSOR DE CIMA NÃO VIU O SACO — A PLACA SOBE PELO TEMPO")
			elif str(msg["code"]) == "SENSOR_CIMA_PRESO":
				# Firmware V8: o saco desceu o curso todo e o sensor de cima
				# nunca ficou livre. A placa passa a subir pelo tempo.
				saco.receber_sensor(1)
				_show_notice("SENSOR DE CIMA PRESO — A PLACA SOBE PELO TEMPO")
			elif str(msg["code"]) == "CALIB_LEITURA":
				sensor_presente = false
				placa_calibrando = true
				progresso_calibracao = 0
				mensagem_sensor_publica = "PREPARANDO O SENSOR — AGUARDE"
				serial_status = "FALHA DE LEITURA DURANTE A CALIBRAÇÃO"
			else:
				_show_notice("NÃO FOI POSSÍVEL PREPARAR O SENSOR")
			sons.play("error", -8.0)

## TEMPO MORTO ENTRE DOIS GOLPES ACEITOS, em milissegundos.
##
## Depois do impacto o saco balança, e o MPU-6050 vê o balanço como uma
## sequência de eventos menores. Sem tempo morto, um soco vira três — e o
## segundo, mais fraco, seria o que ficaria no placar.
const TEMPO_MORTO_MS = 900
## Um soco de verdade dura dezenas de milissegundos. Um toque, um esbarrão
## ou um tranco no gabinete duram muito menos.
const DURACAO_MINIMA_MS = 12.0

## O SENSOR SE ANUNCIOU. É o único momento em que a máquina sabe, sozinha,
## que saiu da montagem e entrou em operação.
func _sensor_apareceu() -> void:
	if not firmware_optico_identificado:
		return
	if sensor_presente:
		return
	sensor_presente = true
	serial_status = "CONECTADO %s" % porta_atual
	# Só guardamos uma rota depois de chegar até o sensor de verdade. Uma
	# porta Bluetooth que respondeu lixo ou uma placa sem MPU não contamina
	# a próxima inicialização. O valor é preferência e pode ser abandonado.
	var mudou = false
	if not porta_atual.empty() and porta_serial_conhecida != porta_atual:
		porta_serial_conhecida = porta_atual
		mudou = true
	if link != null and caminho_serial_conhecido != link.nome_do_caminho():
		caminho_serial_conhecido = link.nome_do_caminho()
		mudou = true
	if mudou:
		_salvar()

## A PLACA VIU ALGO E DESCARTOU — E AGORA ISSO APARECE NA TELA.
##
## Este é o buraco que fez este projeto andar em círculos. Quando a
## máquina não marcava o soco, não havia como saber SE a placa tinha
## visto alguma coisa nem POR QUE descartou: "nada acontece" é o mesmo
## sintoma para sensor sem sinal, evento abaixo do gatilho, forma
## recusada, giro de menos e velocidade abaixo do piso. Sem distinguir
## entre elas, só resta adivinhar um limiar por vez — que é exatamente o
## que se fez, versão após versão.
##
## Cada motivo aponta um ajuste diferente, e a frase diz qual:
const RECUSAS = {
	"CURTO": "EVENTO CURTO DEMAIS — VIBRAÇÃO, NÃO SOCO",
	"LENTO": "SUBIDA LENTA — EMPURRÃO, NÃO IMPACTO",
	"SUSTENTADO": "ISSO FOI EMPURRÃO — SOQUE!",
	"GIRO": "O ALVO NÃO SE MOVEU — BAIXE O GIRO MÍNIMO",
	"FRACO": "MAIS FORTE! SOCO LENTO NÃO CONTA",
}

## O SOCO FORTE DEMAIS VOLTAVA PARA A ABERTURA (build 130).
##
## A palheta atravessa o feixe tanto mais depressa quanto mais forte o
## soco. O firmware recusa como `CURTO` o pulso mais rápido que o teto
## (`ArduinoProtocol.velocidade_teto`) — pensado para descartar vibração —
## e o soco MAIS FORTE da noite caía justamente ali: não contava, a tela
## dizia "vibração", o tempo acabava sem soco nenhum e a máquina devolvia
## a ficha e voltava para a abertura.
##
## Agora, com a máquina esperando o soco, um `CURTO` com duração de soco de
## verdade (não um cisco elétrico de microssegundos) conta como o soco no
## teto da régua — passando pelas MESMAS travas do HIT (tempo morto, um
## golpe por tentativa, saco descendo). Sem regravar o Arduino.
const CURTO_MINIMO_MS = 0.30

func _curto_vira_golpe(msg: Dictionary) -> bool:
	if state != GameDef.State.ARMED or central_aberta or calib_ativo:
		return false
	var ms = float(msg.get("duration_ms", 0.0))
	if ms < CURTO_MINIMO_MS:
		return false
	ultima_recusa = "CURTO aceito como soco no teto (%.2f ms)" % ms
	_receber_hit({
		"speed": hit_max_speed,
		"accel": float(msg.get("peak_g", 0.0)),
		"duration_ms": ms,
		"axis": "O",
		# A velocidade real dele não foi medida: não entra na régua
		# automática (entrando no teto, ela empurraria o teto para cima a
		# cada soco assim, e a máquina ficaria mais difícil sozinha).
		"fora_da_regua": true,
	})
	return true

## TODO SOCO CONTA (build 131), como numa máquina de soco comum. A placa
## chama de FRACO o soco que passou pela palheta mais devagar que o piso da
## régua; até a 130 ele não contava ("MAIS FORTE! SOCO LENTO NÃO CONTA") e
## a pessoa ficava sem número. Agora ele é um soco, com a nota que a
## velocidade dele dá (baixa: ver `ScoreCurve.nota_abaixo_do_piso`), pelas
## mesmas travas do HIT. Não entra na régua automática: ela descreve os
## socos de dentro da faixa.
##
## A ÚNICA EXCEÇÃO É O BALANÇO DO SACO: depois de um soco ele vai e volta
## pelo feixe, e as últimas passadas (devagar) chegam como FRACO. Contadas,
## elas dariam o segundo soco sozinhas. Nos `SACO_BALANCANDO_MS` depois do
## soco anterior um FRACO é tomado como balanço (só fica anotado na
## Central). O HIT não tem essa exceção.
const SACO_BALANCANDO_MS = 4000

func _fraco_vira_golpe(msg: Dictionary) -> bool:
	if state != GameDef.State.ARMED or central_aberta or calib_ativo:
		return false
	var desde = OS.get_ticks_msec() - ultimo_golpe_ms
	if desde < SACO_BALANCANDO_MS:
		ultima_recusa = "FRACO tomado como balanço do saco (%d ms depois do soco anterior)" % desde
		return true
	var v = float(msg.get("speed", 0.0))
	ultima_recusa = "FRACO contado como soco fraco (%.2f m/s)" % v
	_receber_hit({
		"speed": v,
		"accel": float(msg.get("peak_g", 0.0)),
		"duration_ms": float(msg.get("duration_ms", 0.0)),
		"axis": "O",
		"fora_da_regua": true,
	})
	return true

func _recusa_da_placa(msg: Dictionary) -> void:
	# Golpe recusado ainda é prova de que o sensor está vivo e medindo.
	_sensor_apareceu()
	# NA CALIBRAÇÃO, O SOCO FRACO É JUSTAMENTE O QUE SE QUER MEDIR. A placa
	# recusa como FRACO tudo abaixo do piso em vigor — e o passo "golpes
	# fracos" ficava esperando para sempre. Com velocidade medida, vira
	# amostra.
	if calib_ativo and central_aberta and str(msg["reason"]) == "FRACO" and float(msg["speed"]) > 0.0:
		_calibracao_recebeu(float(msg["speed"]), float(msg["peak_g"]))
		return
	var motivo = str(msg["reason"])
	ultima_recusa = "%s  •  %.1f g, %.0f ms, %.0f °/s, %.2f m/s" % [
		motivo, float(msg["peak_g"]), float(msg["duration_ms"]),
		float(msg["gyro_dps"]), float(msg["speed"]),
	]
	telemetria = "RECUSADO: %s" % ultima_recusa
	# O SOCO RÁPIDO DEMAIS É O MAIS FORTE (build 130).
	if motivo == "CURTO" and _curto_vira_golpe(msg):
		return
	# E O SOCO LENTO É UM SOCO FRACO (build 131): conta, marcando pouco.
	if motivo == "FRACO" and _fraco_vira_golpe(msg):
		return
	# Só incomoda quem está jogando quando ele está esperando um soco —
	# fora daí a informação fica na Central, que é onde se regula.
	# (O CURTO que sobra aqui é ruído elétrico de microssegundos, não um
	# soco: fica só na Central. Dizer "não contou" a quem nem bateu confunde.)
	if state == GameDef.State.ARMED and not central_aberta and motivo != "CURTO":
		_show_notice(str(RECUSAS.get(motivo, "GOLPE RECUSADO: %s" % motivo)))
		if motivo == "FRACO":
			_fraco_ate = animation_time + 1.8

func _receber_hit(msg: Dictionary) -> void:
	# Golpe medido é a prova definitiva de que o sensor está lá, mesmo que
	# o `OK,MPU` tenha se perdido no cabo.
	_sensor_apareceu()
	var speed = float(msg["speed"])
	var pico = float(msg.get("accel", 0.0))
	var duracao = float(msg.get("duration_ms", 0.0))
	telemetria = "último evento: %.2f m/s, %.1fg, %.0f ms, eixo %s" % [
		speed, pico, duracao, str(msg.get("axis", "?"))
	]
	# 0) CALIBRANDO: o golpe vira AMOSTRA, e não pontuação. Não conta
	#    partida, não entra no ranking, não gasta ficha.
	#
	#    E A CALIBRAÇÃO SÓ EXISTE COM A CENTRAL ABERTA. Esta segunda
	#    condição é cinto e suspensório: a calibração acontece dentro da
	#    Central e em lugar nenhum mais, então um `calib_ativo` ligado com
	#    a Central FECHADA é, por definição, estado inconsistente — e não
	#    pode ser o motivo de uma partida inteira não pontuar. Sem ela, um
	#    único caminho esquecido (foi o F9) mata a máquina em silêncio.
	if calib_ativo and central_aberta:
		_calibracao_recebeu(speed, pico)
		return
	# AS TRAVAS ABAIXO DEIXAM RASTRO, e isso não é luxo de diagnóstico.
	#
	# Elas eram quatro `return` mudos. Quando uma delas prendia um soco
	# legítimo — e uma prendeu, por meses —, não havia NADA, em lugar
	# nenhum, dizendo que o golpe tinha chegado e sido descartado. O
	# sintoma era idêntico ao de sensor quebrado, e mandou procurar defeito
	# na placa, no cabo e no firmware, que estavam certos.
	#
	# Agora cada uma escreve por que recusou. Fica na Central, que é onde
	# se olha quando a máquina não faz o que devia.
	# 1) FORA DE ARMED NÃO PONTUA. Nem na abertura, nem na foto, nem no
	#    resultado, nem com a Central aberta.
	if state != GameDef.State.ARMED or central_aberta:
		ultima_recusa = "o jogo ignorou: %s" % (
			"a Central está aberta" if central_aberta
			else "a máquina não está esperando soco (estado %d)" % state
		)
		return
	# 1b) O SACO AINDA ESTÁ DESCENDO: o soco ainda não vale — A NÃO SER
	#     que a placa já tenha dito que o saco parou embaixo. Aí o golpe é
	#     o primeiro soco de verdade, dado assim que o saco chegou (o
	#     natural), e a luta começa com ele (build 138).
	if _lutar_quando_descer and not _soco_vale_antes_do_vai():
		ultima_recusa = "o jogo ignorou: o saco ainda está descendo"
		Diario.marca("SENSOR: " + ultima_recusa)
		return
	# 1c) O SACO ACABOU DE CHEGAR EMBAIXO. O feixe volta a ouvir 0,3 s depois
	#     do motor (firmware V13), e o saco ainda pode encostar na tábua ao
	#     assentar. Essa passada é LENTA; o soco de verdade não é. No
	#     primeiro segundo do saco embaixo, o que vier mais devagar que um
	#     quarto do caminho entre o piso e o soco de referência é o saco
	#     assentando: não vira nota, e a placa é armada de novo (um HIT
	#     gasta o arme dela).
	if _saco_assentando() and speed < _velocidade_do_assentar():
		ultima_recusa = "o jogo ignorou: o saco assentando (%.2f m/s, %.1f s depois de parar)" % [
			speed, animation_time - _saco_em_baixo_desde]
		Diario.marca("SENSOR: " + ultima_recusa)
		if not bool(msg.get("fora_da_regua", false)):
			_armar_sensor_optico()
		return
	if _lutar_quando_descer:
		_comecar_a_luta(true)
		_mudar_ciclo(CicloSaco.EM_BAIXO, "o primeiro soco chegou assim que o saco parou")
	# 2) UM GOLPE POR RODADA.
	if golpe_registrado:
		ultima_recusa = "o jogo ignorou: esta tentativa já teve o golpe dela"
		return
	# 3) TEMPO MORTO: o balanço do saco depois do impacto não é um golpe.
	var desde = OS.get_ticks_msec() - ultimo_golpe_ms
	if desde < TEMPO_MORTO_MS:
		ultima_recusa = "o jogo ignorou: tempo morto (%d ms de %d)" % [desde, TEMPO_MORTO_MS]
		return
	# 4) A FÍSICA DO SOCO NÃO SE JULGA AQUI. Ver abaixo.
	#
	# AS TRAVAS DE FÍSICA SAÍRAM DESTE PONTO, e é isso que torna o caminho
	# único de verdade.
	#
	# O jogo repetia, com números próprios, a mesma validação que o
	# firmware já faz: duração mínima e pico mínimo. Dois juízes para o
	# mesmo julgamento — e o segundo com valores GRAVADOS NO DISCO,
	# portanto capazes de sobreviver a uma atualização e de discordar do
	# primeiro para sempre.
	#
	# Era por aí que a máquina morria de vez: um pulso mínimo envenenado
	# por uma calibração ruim recusava, em silêncio, golpes que a placa
	# tinha acabado de aprovar. Do lado de fora, "o sensor parou de
	# funcionar" — e nenhuma reinstalação resolvia, porque o número estava
	# no arquivo de ajustes e não no programa. Hoje ele nem é mais
	# escolhido: sai da geometria, em `_aplicar_faixas`.
	#
	# Agora há um dono só para cada coisa:
	#   A PLACA decide SE FOI UM SOCO — ela tem os 250 Hz, a linha de base
	#   viva e a forma do impacto.
	#   O JOGO decide SE ESTE SOCO CONTA AGORA — que é regra de jogo, não
	#   de física.
	#
	# `sensor_pulso_ms` continua existindo, mas só como o que sempre
	# deveria ter sido: um número que o jogo MANDA à placa no CONFIG,
	# nunca um segundo filtro deste lado.
	golpe_registrado = true
	ultimo_golpe_ms = OS.get_ticks_msec()
	# O SOCO ENTRA NA MEMÓRIA DA RÉGUA ANTES DE VIRAR NOTA, mas a régua
	# só é recalculada no fim da rodada. Um soco nunca muda a régua que
	# ele mesmo está usando — senão dois socos iguais na mesma rodada
	# pagariam diferente, e é impossível explicar isso a quem jogou.
	if not bool(msg.get("fora_da_regua", false)):
		auto_escala.registrar(speed)
	_processar_golpe(speed, false, pico, duracao)

## Sensor e teclado passam obrigatoriamente por esta única porta. Assim a
## régua mostrada na Central é a mesma que decide o resultado real.
func _processar_golpe(
	speed: float, simulado: bool, pico_g := 0.0, duracao_ms := 0.0
) -> void:
	var tabela = ScoreCurve.points_from_speed(
		speed, hit_min_speed, hit_max_speed, score_contraste, score_dead_zone,
		score_ref_speed
	)
	var pontos = tabela
	# O teclado de manutenção conserva o 9999 para testar toda a cerimônia.
	# No sensor real a nota é a VERDADEIRA (build 138): função só da
	# velocidade medida, sem sorteio — a mesma força dá a mesma nota e a
	# mais forte dá mais, sempre (ver `ScoreCurve.nota_verdadeira`).
	if not simulado:
		pontos = ScoreCurve.nota_verdadeira(
			speed, hit_min_speed, hit_max_speed, score_contraste, score_dead_zone,
			score_ref_speed
		)
	# TODO SOCO CONTA (build 131): o que fica abaixo do piso da régua marca
	# pouco, mas marca. Até a 130 ele "não chegava a pontuar" e a tentativa
	# voltava — a pessoa batia e a máquina não dizia número nenhum.
	if pontos <= 0:
		pontos = ScoreCurve.nota_abaixo_do_piso(speed, hit_min_speed)
	ultima_velocidade = speed
	ultima_nota = pontos
	_registrar_impacto(pontos, speed, simulado, pico_g, duracao_ms)

## AS FITAS DA MÁQUINA ACOMPANHANDO O PLACAR.
##
## Vinte mensagens por segundo entupiriam a serial e atrasariam o que
## importa, que é a linha do próximo golpe. Doze é o bastante: a coluna
## sobe suave porque a própria placa interpola entre um comando e o
## seguinte.
const FITAS_INTERVALO = 0.08
var _fitas_relogio = 0.0
var _fitas_ultimo = -1.0

func _mandar_fitas(fracao: float, agora := true) -> void:
	if link == null or not link.is_open():
		return
	var f = clamp(fracao, 0.0, 1.0)
	# Sem repetir o mesmo valor: com o placar parado no fim da contagem,
	# repetir gasta serial para não dizer nada.
	if not agora and is_equal_approx(f, _fitas_ultimo):
		return
	var t = float(OS.get_ticks_msec()) / 1000.0
	if t - _fitas_relogio < FITAS_INTERVALO:
		return
	_fitas_relogio = t
	_fitas_ultimo = f
	link.send_line(ArduinoProtocol.build_leds(f))

var _ready_repetido_em = -99.0
var _config_enviada_em = -99.0
var _reenviar_config = false

func _enviar_config() -> void:
	_config_enviada_em = animation_time
	if link != null and link.is_open():
		# O CONFIG recalibra a placa, e a calibração desarma o sensor.
		_placa_desarmou()
		link.send_line(ArduinoProtocol.build_config(
			sensor_eixo, sensor_raio, hit_min_speed, sensor_pulso_ms, hit_max_speed
		))
		# O AJUSTE DO MOTOR VIAJA JUNTO. Ele é do mesmo tipo de coisa que
		# a largura da palheta: um número que o operador regula uma vez e
		# a placa precisa conhecer. Mandar junto garante que a placa
		# nunca fica com um curso antigo depois de uma reconexão.
		if _firmware_do_motor_ok():
			link.send_line(ArduinoProtocol.build_motor_config(
				saco.curso_ms, saco.pausa_ms, saco.curso_sobe_ms, saco.vel_sobe, saco.vel_desce
			))
		link.send_line(ArduinoProtocol.build_motor("ESTADO"))

## SÓ O AJUSTE DO MOTOR, sem arrastar junto a config do sensor.
##
## Mexer no tempo de curso não pode reenviar a calibração do golpe: a
## placa reabre a janela de medida ao receber CONFIG, e fazer isso no
## meio de uma partida perderia o soco de quem está batendo.
func _mandar_config_do_motor() -> void:
	if link != null and link.is_open() and _firmware_do_motor_ok():
		link.send_line(ArduinoProtocol.build_motor_config(
			saco.curso_ms, saco.pausa_ms, saco.curso_sobe_ms, saco.vel_sobe, saco.vel_desce
		))

## O NÚMERO DA VERSÃO do firmware ("V8-MH-LM393" → 8; -1 = não disse).
func _numero_do_firmware() -> int:
	var v = firmware_versao.trim_prefix("V")
	var n = ""
	for c in v:
		if c in "0123456789":
			n += c
		else:
			break
	return int(n) if not n.empty() else -1

## POR QUE O MOTOR NÃO ANDA — em uma frase, para a Central e a abertura.
##
## Devolve [o que há, o que a máquina faz por conta, o que conferir, grave].
## "Grave" = o motor não vai andar até alguém mexer. Os defeitos do sensor
## de cima não são graves: a placa V8 sobe o saco pelo tempo.
## A ordem é a ordem do conserto: do que impede tudo ao que só atrapalha.
func _diagnostico_do_motor() -> Array:
	if not saco.ligado:
		return ["MOTOR DESLIGADO NESTA PÁGINA", "o jogo não mexe no saco", "Toque em LIGADO (MOTOR DO SACO, no alto da página).", true]
	if link == null or not link.available() or not link.is_open():
		return ["SEM ARDUINO CONECTADO", "nenhum comando chega ao motor", "Confira o cabo USB do Nano e se o Android liberou o Arduino.", true]
	if not firmware_optico_identificado:
		return ["O ARDUINO NÃO SE IDENTIFICOU", "aguardando o READY da placa", "Grave no Nano o ARDUINO_SENSOR_DE_FEIXE_LM393.ino (V14).", true]
	var n = _numero_do_firmware()
	if n >= 0 and n < FIRMWARE_DO_MOTOR and not _firmware_por_saco:
		return [
			"FIRMWARE ANTIGO NO ARDUINO (V%d)" % n, "grave o V14",
			"Grave no Nano o ARDUINO_SENSOR_DE_FEIXE_LM393.ino V14 (sem sensor: descida e subida por tempo).", true
		]
	if not saco.placa_tem_motor and animation_time - _motor_identificado_em > 5.0:
		return ["A PLACA NÃO RESPONDE AO MOTOR", "nenhuma linha MOTOR veio", "Grave o firmware V14 no Nano.", true]
	if saco.desistiu():
		return ["A PLACA NÃO CONFIRMOU O CURSO", "o jogo parou de pedir", "Confira o cabo USB e toque em TENTAR DE NOVO.", true]
	# Funciona, mas o V12 deixa o feixe surdo 0,9 s depois do motor e o
	# V13 deixa a bola prensada no topo. Só a Central diz isso (o [1]
	# vazio não vira recado na tela do jogador).
	if n >= 0 and n < FIRMWARE_FEIXE_RAPIDO:
		return [
			"MOTOR OK — FIRMWARE V%d" % n, "",
			"Grave o V14 no Nano: 1º soco lido 0,3 s após o saco parar (no V%d: 0,9 s) e bola solta no topo." % n, false
		]
	if n >= 0 and n < FIRMWARE_ALIVIO_NO_TOPO:
		return [
			"MOTOR OK — FIRMWARE V%d" % n, "",
			"Grave o V14 no Nano: a bola deixa de ficar prensada no topo (o saco emperrava para descer).", false
		]
	return [
		"MOTOR OK — A PLACA ESTÁ MANDANDO", "",
		"Placa diz SUBINDO e o saco parado? R_EN/L_EN no 5V, GND comum, fonte em B+/B-, D9→RPWM, D10→LPWM.", false
	]

## FORA DA PARTIDA O SACO FICA RECOLHIDO — e a abertura confere isso.
##
## De tempos em tempos (e não a cada quadro), se o saco não está em cima
## e o motor está parado, pede de novo. Pega o saco baixado à mão, a
## placa que religou, e a fonte do motor que foi ligada depois do jogo.
func _vigiar_saco_recolhido(delta: float) -> void:
	_vigia_saco += delta
	if _vigia_saco < VIGIA_DO_SACO_SEGUNDOS:
		return
	_vigia_saco = 0.0
	if not _motor_em_uso() or saco.andando() or saco.recolhido():
		return
	saco.exigir(SacoMotor.Onde.EM_CIMA)

## O MANDO À MÃO, para montar a máquina e para o conserto.
##
## `SacoMotor` trabalha por INTENÇÃO — o jogo diz onde o saco deve
## estar, não "liga o motor" —, e é isso que impede o laço infinito. O
## botão da Central usa a mesma porta: ele muda a intenção, e o passo de
## sempre é que fala com a placa. Não há um segundo caminho até o motor,
## e por isso não há um segundo jeito de deixá-lo ligado.
func _mando_do_motor(onde: int) -> void:
	if not saco.ligado:
		_show_notice("LIGUE O MOTOR NESTA PÁGINA ANTES")
		return
	if link == null or not link.is_open():
		_show_notice("SEM PLACA — O MOTOR NÃO RESPONDE")
		return
	if not _firmware_do_motor_ok():
		_show_notice("GRAVE O FIRMWARE V14 NO ARDUINO — O MOTOR SÓ ANDA COM ELE")
		return
	# EXIGIR, não QUERER: o botão sempre manda o comando, mesmo que o
	# jogo ache que o saco já está lá. Era aqui que o SUBIR "não fazia
	# nada" e o motor parecia morto.
	saco.exigir(onde)
	_show_notice("DESCENDO O SACO" if onde == SacoMotor.Onde.EM_BAIXO else "SUBINDO O SACO")

## Cada tentativa abre uma janela nova também na placa. Isto elimina estado
## residual do retorno da palheta e garante o mesmo caminho para soco 1 e 2.
func _armar_sensor_optico() -> void:
	if link != null and link.is_open() and firmware_optico_identificado:
		link.send_line("ARM")
		_arme_enviado = true
		_arme_confirmado = false

func _teste_de_golpe() -> void:
	## Na Central Técnica (tecla T ou botão TESTAR): se a placa está
	## ligada, pede um golpe sintético a ela; senão, simula um aqui.
	if link != null and link.is_open():
		link.send_line("TEST")
		_show_notice("TESTE SOLICITADO AO ARDUINO")
	else:
		# O GOLPE SIMULADO TEM DE CAIR DENTRO DA FAIXA CALIBRADA.
		#
		# Era `rand_range(vmin + 1,0, vmax * 0,9)`, e o `+ 1,0` é um
		# metro por segundo fixo num número que pode valer 1,2 no total:
		# numa montagem lenta o piso do sorteio passava do teto, e o
		# botão de testar da Central mostrava um soco fora da escala da
		# própria máquina. Em fração da faixa, ele cai sempre onde deve —
		# de um golpe médio a um golpe forte.
		var speed = lerp(hit_min_speed, hit_max_speed, rand_range(0.45, 0.88))
		_show_notice("GOLPE SIMULADO — %.1f m/s" % speed)
		if state == GameDef.State.ARMED:
			_receber_hit({
				"speed": speed, "accel": 0.5,
				"duration_ms": 45.0, "axis": sensor_eixo,
			})

# ======================================================================
# CENTRAL TÉCNICA (F9)
# ======================================================================
func _contar_ok_segurado(delta: float) -> void:
	if _ok_segurado < 0.0:
		return
	if central_aberta or state != GameDef.State.IDLE:
		_ok_segurado = -1.0
		return
	var antes = int(ceil(SEGURAR_OK_S - _ok_segurado))
	_ok_segurado += delta
	var agora = int(ceil(SEGURAR_OK_S - _ok_segurado))
	if agora != antes and agora > 0 and _ok_segurado > 0.5:
		sons.play("menu", -10.0)
	if _ok_segurado >= SEGURAR_OK_S:
		_ok_segurado = -1.0
		_toggle_central()

## A CONTAGEM DE ENTRADA NA CENTRAL: anel que fecha e o número no meio.
## Desenhada numa camada própria, por cima do letreiro e de tudo mais.
## Só aparece depois de meio segundo segurando — um toque não pisca nada.
var _camada_ok: Node2D = null

func _montar_camada_ok() -> void:
	_camada_ok = Node2D.new()
	_camada_ok.name = "ContagemDaCentral"
	Compat.z(_camada_ok, 100)
	add_child(_camada_ok)
	_camada_ok.connect("draw", self, "_desenhar_ok_segurado")

func _draw_ok_segurado() -> void:
	if _camada_ok != null:
		move_child(_camada_ok, get_child_count() - 1)
		_camada_ok.update()

func _desenhar_ok_segurado() -> void:
	if _ok_segurado < 0.5 or central_aberta:
		return
	var ci = _camada_ok
	var aparece = clamp((_ok_segurado - 0.5) / 0.25, 0.0, 1.0)
	ci.draw_rect(Rect2(Vector2.ZERO, TELA), Color(0.02, 0.0, 0.03, 0.92 * aparece))
	var centro = Vector2(TELA.x * 0.5, 880.0)
	var fracao = clamp(_ok_segurado / SEGURAR_OK_S, 0.0, 1.0)
	Traco.arco(ci, centro, 190.0, Color(1, 1, 1, 0.12 * aparece), 18.0)
	Traco.setor(ci, centro, 190.0, -PI * 0.5, -PI * 0.5 + TAU * fracao, Compat.cor(Paleta.AMBAR, aparece), 18.0)
	var resta = int(ceil(SEGURAR_OK_S - _ok_segurado))
	var pulso = 1.0 + 0.08 * (1.0 - fmod(_ok_segurado, 1.0))
	Compat.transformar(ci, centro, 0.0, Vector2.ONE * pulso)
	Compat.texto(ci, fonte, Vector2(-200.0, 62.0), str(resta), Compat.CENTRO, 400.0, 170, Compat.cor(Paleta.CREME, aparece))
	Compat.transformar(ci, Vector2.ZERO, 0.0, Vector2.ONE)
	Compat.texto(ci, fonte, Vector2(0.0, 1170.0), "CONFIGURAÇÕES", Compat.CENTRO, TELA.x, 52, Compat.cor(Paleta.AMBAR, aparece))
	Compat.texto(ci, fonte_texto, Vector2(0.0, 1236.0), "CONTINUE SEGURANDO OK  •  SOLTE PARA CANCELAR", Compat.CENTRO, TELA.x, _corpo(28), Compat.cor(Paleta.CREME, 0.85 * aparece))

func _toggle_central() -> void:
	if central_aberta:
		_fechar_central()
	else:
		if state != GameDef.State.IDLE and state != GameDef.State.RESULT:
			_entrar_em_abertura()
		if camera_service != null:
			camera_service.retomar()
		central_aberta = true
		_inicio_estado = InicioDaTv.abrir_ao_ligar()
		_inicio_passo = "-"
		# O foco do controle remoto começa na aba da página aberta.
		_foco_central = central_pagina
		sons.silence()
		if link != null and link.available():
			portas_visiveis = link.list_ports()
		sons.play("menu", -4.0)

func _fechar_central() -> void:
	central_aberta = false
	# Fechou a Central fora da partida: o saco volta a ficar enrolado,
	# mesmo que o operador o tenha baixado à mão para acertar a altura.
	# (O PARAR desliga a intenção; aqui ela volta a valer.)
	if state == GameDef.State.IDLE or state == GameDef.State.RESULT:
		if saco.desistiu() and not saco.trava_cima:
			saco.destravar()
		saco.quero(SacoMotor.Onde.EM_CIMA)
	# O F9 FECHA O ASSISTENTE DE CALIBRAÇÃO JUNTO, e a falta disto era o
	# defeito que fazia a máquina parecer saudável e não pontuar nada.
	#
	# `_fechar_calibracao` só era chamado pelos botões do próprio
	# assistente. Quem abrisse a calibração e saísse pelo F9 — em vez de
	# percorrer os quatro passos — deixava `calib_ativo` ligado para
	# sempre. E `_receber_hit` decide, ANTES de qualquer outra coisa, que
	# golpe recebido durante a calibração vira AMOSTRA e não pontuação.
	#
	# Resultado: a placa media, a serial entregava, a Central mostrava os
	# números subindo, e no jogo NENHUM soco pontuava. Em silêncio, até
	# alguém reiniciar o jogo. Era indistinguível de "o sensor não
	# funciona", e foi por isso que se procurou tanto tempo no lugar
	# errado — na placa, no cabo, no firmware.
	_fechar_calibracao()
	if state == GameDef.State.RESULT:
		sons.music(-28.0)
		if verdict_time < 0.0:
			sons.start_score_loop()
	_aplicar_faixas()
	_salvar()
	_enviar_config()
	sons.play("menu", -8.0)

## Retângulo do botão "−" de um passo.
func _passo_menos(chave: String) -> Rect2:
	var r: Rect2 = PASSOS[chave]
	return Rect2(r.position, Vector2(LADO_BOTAO, r.size.y))

## Retângulo do botão "+" de um passo.
func _passo_mais(chave: String) -> Rect2:
	var r: Rect2 = PASSOS[chave]
	return Rect2(Vector2(r.end.x - LADO_BOTAO, r.position.y), Vector2(LADO_BOTAO, r.size.y))

## Espaço livre entre os dois botões — onde o valor cabe sem encostar.
func _passo_visor(chave: String) -> Rect2:
	var r: Rect2 = PASSOS[chave]
	return Rect2(
		Vector2(r.position.x + LADO_BOTAO + 8.0, r.position.y),
		Vector2(r.size.x - LADO_BOTAO * 2.0 - 16.0, r.size.y)
	)

## Um controle só responde se estiver NA PÁGINA ABERTA. Os retângulos
## continuam existindo mesmo quando não estão desenhados, e um botão
## invisível que responde é a pior espécie de defeito: o técnico clica
## num lugar vazio e a máquina muda de comportamento.
func _visivel_na_pagina(chave: String) -> bool:
	var pagina = int(PAGINA_DO_CONTROLE.get(chave, -1))
	return pagina < 0 or pagina == central_pagina

## A JANELA QUE ROLA, dentro da Central.
##
## O cabeçalho (título, abas) e o rodapé (RESTAURAR, SALVAR, carimbo da
## build) ficam PARADOS; o miolo entre os dois é que anda. É assim que um
## aplicativo se comporta, e é a única forma de a página caber quando a
## letra cresce: sem rolagem, cada rótulo maior empurra a última seção
## para fora do painel — que é exatamente a sobreposição que se via.
const CENTRAL_TOPO = 332.0
const CENTRAL_BASE = 1762.0
const CENTRAL_JANELA = CENTRAL_BASE - CENTRAL_TOPO
## Quanto anda um giro da roda, uma seta, uma página.
const ROLA_RODA = 90.0
const ROLA_SETA = 60.0

var central_rolagem = 0.0
## A base da última seção desenhada. Medida durante o desenho, e não
## anotada numa tabela: uma tabela de alturas por página envelhece na
## primeira seção que alguém mover, e envelhece em silêncio.
var central_fundo = 0.0

## Quanto ainda há para rolar na página atual.
func _rolagem_maxima() -> float:
	return max(0.0, central_fundo + 30.0 - CENTRAL_BASE)

func _rolar(quanto: float) -> void:
	central_rolagem = clamp(central_rolagem + quanto, 0.0, _rolagem_maxima())

## O ponto do clique NO ESPAÇO DA PÁGINA.
##
## Controles de página vivem num papel que rolou; os três de fora
## (fechar, restaurar, salvar) estão colados na moldura. Sem esta
## distinção, rolar a página faria o clique acertar o botão de cima.
func _ponto_do_controle(chave: String, p: Vector2) -> Vector2:
	if int(PAGINA_DO_CONTROLE.get(chave, -1)) < 0:
		return p
	return p + Vector2(0.0, central_rolagem)

## Um clique acertou este controle? Junta as três perguntas que sempre
## andavam juntas: está nesta página, o papel rolou, e o ponto caiu dentro.
func _tocou(chave: String, p: Vector2) -> bool:
	if not _visivel_na_pagina(chave) or not _na_janela(chave, p):
		return false
	var r: Rect2 = BOTOES_SIMPLES[chave]
	return r.has_point(_ponto_do_controle(chave, p))

## UM CONTROLE QUE ROLA SÓ É TOCADO DENTRO DA JANELA QUE ROLA (build 137).
##
## O que passou para baixo do rodapé (ou para cima do cabeçalho) está
## ESCONDIDO, e o clique naquele ponto é do botão fixo que está por cima.
## Sem isto, na página GOLPE o ENVIAR CONFIG — escondido atrás do rodapé —
## respondia no lugar do RESTAURAR PADRÕES, pelo controle e pelo toque.
func _na_janela(chave: String, p: Vector2) -> bool:
	if int(PAGINA_DO_CONTROLE.get(chave, -1)) < 0:
		return true
	return p.y >= CENTRAL_TOPO and p.y <= CENTRAL_BASE

## ============================================================ CONTROLE
## A Central era só de mouse, e a TV Box só tem o controle remoto. Cada
## botão visível da página vira um ALVO; as setas levam ao alvo mais
## próximo naquela direção, OK clica no centro dele (pelo mesmo
## `_click_central` do mouse) e a página rola sozinha para mostrar o foco.
var _foco_central = 0

func _alvos_da_central() -> Array:
	var alvos = []
	for i in range(PAGINAS.size()):
		alvos.append({"r": Rect2(ABA_RECT.position.x + float(i) * ABA_LARGURA, ABA_RECT.position.y, ABA_LARGURA, ABA_RECT.size.y), "fixo": true})
	for chave in PASSOS:
		if _visivel_na_pagina(chave):
			var fixo = int(PAGINA_DO_CONTROLE.get(chave, -1)) < 0
			alvos.append({"r": _passo_menos(chave), "fixo": fixo})
			alvos.append({"r": _passo_mais(chave), "fixo": fixo})
	for chave in BOTOES_SIMPLES:
		if _visivel_na_pagina(str(chave)):
			alvos.append({"r": BOTOES_SIMPLES[chave], "fixo": int(PAGINA_DO_CONTROLE.get(chave, -1)) < 0})
	return alvos

func _centro_na_pagina(alvo: Dictionary) -> Vector2:
	var c = (alvo["r"] as Rect2).get_center()
	if bool(alvo["fixo"]) and c.y > 1000.0:
		# Rodapé fixo: fica sempre abaixo do fim da página.
		c.y += _rolagem_maxima() + 400.0
	return c

## Retângulo do alvo NA TELA (descontada a rolagem do miolo).
func _rect_na_tela(alvo: Dictionary) -> Rect2:
	var r: Rect2 = alvo["r"]
	if not bool(alvo["fixo"]):
		r.position.y -= central_rolagem
	return r

## Retângulo do alvo NO ESPAÇO DA PÁGINA (o rodapé fixo vai para baixo do
## fim da página, como em `_centro_na_pagina`).
func _rect_na_pagina(alvo: Dictionary) -> Rect2:
	var r: Rect2 = alvo["r"]
	var c = _centro_na_pagina(alvo)
	return Rect2(c - r.size * 0.5, r.size)

## A SETA LEVA AO VIZINHO DE VERDADE (build 131).
##
## Era "o centro mais perto naquela direção", com o desvio de lado pesando
## pouco: para baixo podia ir para o botão da outra coluna na MESMA linha,
## para o lado podia subir para as abas, e (medido em
## tools/testes/navegacao_teste) 98 setas das cinco páginas iam para onde
## o técnico não esperava. Agora é a busca de foco do Android para TV
## (FocusFinder), a que todo controle remoto já ensinou:
##   • PARA O LADO: só na mesma linha (os botões que dividem a altura com o
##     atual); sem vizinho na linha, o foco fica onde está.
##   • PARA CIMA/BAIXO: vence o botão da próxima linha que está na mesma
##     coluna (dividem a largura com o atual). Um botão de outra coluna só
##     ganha se a linha dele inteira vier antes — aí é ele o "logo abaixo".
##     Empate: a distância pesada (13 × ao longo² + de lado²).
##   • Subindo para as abas, o foco cai na aba da página aberta.
func _vizinho_na_central(lista: Array, de: int, direcao: Vector2) -> int:
	var a = _rect_na_pagina(lista[de])
	var horizontal = direcao.x != 0.0
	var melhor = -1
	var melhor_r = Rect2()
	for i in range(lista.size()):
		if i == de:
			continue
		var b = _rect_na_pagina(lista[i])
		if not _foco_candidato(a, b, direcao):
			continue
		if horizontal and not _foco_no_feixe(a, b, direcao):
			continue
		if melhor < 0 or _foco_melhor(a, b, melhor_r, direcao):
			melhor = i
			melhor_r = b
	# As abas: entrar nelas por baixo é ir para a aba da página aberta.
	if melhor >= 0 and melhor < PAGINAS.size() and de >= PAGINAS.size() and direcao == Vector2.UP:
		melhor = central_pagina
	return melhor

## Está naquela direção (as regras do FocusFinder do Android).
static func _foco_candidato(a: Rect2, b: Rect2, d: Vector2) -> bool:
	if d == Vector2.LEFT:
		return (a.end.x > b.end.x or a.position.x >= b.end.x) and a.position.x > b.position.x
	if d == Vector2.RIGHT:
		return (a.position.x < b.position.x or a.end.x <= b.position.x) and a.end.x < b.end.x
	if d == Vector2.UP:
		return (a.end.y > b.end.y or a.position.y >= b.end.y) and a.position.y > b.position.y
	return (a.position.y < b.position.y or a.end.y <= b.position.y) and a.end.y < b.end.y

## Divide a faixa com o atual: a mesma linha (para o lado) ou a mesma
## coluna (para cima/baixo).
static func _foco_no_feixe(a: Rect2, b: Rect2, d: Vector2) -> bool:
	if d.x != 0.0:
		return b.end.y > a.position.y and b.position.y < a.end.y
	return b.end.x > a.position.x and b.position.x < a.end.x

static func _foco_inteiro_naquela_direcao(a: Rect2, b: Rect2, d: Vector2) -> bool:
	if d == Vector2.LEFT:
		return a.position.x >= b.end.x
	if d == Vector2.RIGHT:
		return a.end.x <= b.position.x
	if d == Vector2.UP:
		return a.position.y >= b.end.y
	return a.end.y <= b.position.y

static func _foco_ao_longo(a: Rect2, b: Rect2, d: Vector2) -> float:
	var v = 0.0
	if d == Vector2.LEFT:
		v = a.position.x - b.end.x
	elif d == Vector2.RIGHT:
		v = b.position.x - a.end.x
	elif d == Vector2.UP:
		v = a.position.y - b.end.y
	else:
		v = b.position.y - a.end.y
	return max(0.0, v)

static func _foco_ate_a_borda_de_la(a: Rect2, b: Rect2, d: Vector2) -> float:
	var v = 0.0
	if d == Vector2.LEFT:
		v = a.position.x - b.position.x
	elif d == Vector2.RIGHT:
		v = b.end.x - a.end.x
	elif d == Vector2.UP:
		v = a.position.y - b.position.y
	else:
		v = b.end.y - a.end.y
	return max(1.0, v)

static func _foco_de_lado(a: Rect2, b: Rect2, d: Vector2) -> float:
	if d.x != 0.0:
		return abs(a.get_center().y - b.get_center().y)
	return abs(a.get_center().x - b.get_center().x)

## `b1` (o que está na mesma faixa) ganha de `b2` (fora dela) — a não ser
## que `b2` esteja inteiro antes de `b1` começar.
static func _foco_faixa_ganha(a: Rect2, b1: Rect2, b2: Rect2, d: Vector2) -> bool:
	var f1 = _foco_no_feixe(a, b1, d)
	var f2 = _foco_no_feixe(a, b2, d)
	if f2 or not f1:
		return false
	if not _foco_inteiro_naquela_direcao(a, b2, d):
		return true
	if d.x != 0.0:
		return true
	return _foco_ao_longo(a, b1, d) < _foco_ate_a_borda_de_la(a, b2, d)

static func _foco_melhor(a: Rect2, b1: Rect2, b2: Rect2, d: Vector2) -> bool:
	if _foco_faixa_ganha(a, b1, b2, d):
		return true
	if _foco_faixa_ganha(a, b2, b1, d):
		return false
	var l1 = _foco_ao_longo(a, b1, d)
	var l2 = _foco_ao_longo(a, b2, d)
	var s1 = _foco_de_lado(a, b1, d)
	var s2 = _foco_de_lado(a, b2, d)
	return 13.0 * l1 * l1 + s1 * s1 < 13.0 * l2 * l2 + s2 * s2

func _navegar_central_pelo_controle(tecla: int, repetindo: bool) -> bool:
	var direcao = Vector2.ZERO
	match tecla:
		KEY_UP: direcao = Vector2.UP
		KEY_DOWN: direcao = Vector2.DOWN
		KEY_LEFT: direcao = Vector2.LEFT
		KEY_RIGHT: direcao = Vector2.RIGHT
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if repetindo:
				return true
			var alvos = _alvos_da_central()
			if alvos.empty():
				return true
			_foco_central = int(clamp(_foco_central, 0, alvos.size() - 1))
			# O foco pode estar fora da janela (trocou de aba, a página
			# voltou ao topo): rola até ele antes de apertar, para o OK
			# cair no botão que o anel mostra.
			_rolar_ate_o_foco(alvos[_foco_central])
			_click_central(_rect_na_tela(alvos[_foco_central]).get_center())
			return true
		KEY_BACK, KEY_ESCAPE:
			if repetindo:
				return true
			_fechar_central()
			return true
		_:
			return false
	var lista = _alvos_da_central()
	if lista.empty():
		return true
	_foco_central = int(clamp(_foco_central, 0, lista.size() - 1))
	var melhor = _vizinho_na_central(lista, _foco_central, direcao)
	if melhor >= 0:
		_foco_central = melhor
		sons.play("tick", -14.0)
	# A página rola para o foco ficar à vista.
	_rolar_ate_o_foco(lista[_foco_central])
	return true

func _rolar_ate_o_foco(alvo: Dictionary) -> void:
	if bool(alvo["fixo"]):
		return
	var r: Rect2 = alvo["r"]
	if r.position.y - central_rolagem < 380.0:
		central_rolagem = clamp(r.position.y - 380.0, 0.0, _rolagem_maxima())
	elif r.end.y - central_rolagem > 1740.0:
		central_rolagem = clamp(r.end.y - 1740.0, 0.0, _rolagem_maxima())

## O anel do foco, por cima de tudo na Central.
func _draw_foco_da_central() -> void:
	var alvos = _alvos_da_central()
	if alvos.empty():
		return
	_foco_central = int(clamp(_foco_central, 0, alvos.size() - 1))
	var r = _rect_na_tela(alvos[_foco_central]).grow(6.0)
	var pulso = 0.6 + 0.4 * sin(animation_time * 6.0)
	draw_rect(r, Compat.cor(Paleta.AMBAR, 0.18 * pulso))
	draw_rect(r, Compat.cor(Paleta.AMBAR, pulso), false, 5.0)

func _click_central(p: Vector2) -> void:
	# As abas primeiro: elas ficam por cima de tudo.
	if ABA_RECT.has_point(p):
		central_pagina = int(clamp(int((p.x - ABA_RECT.position.x) / ABA_LARGURA), 0, PAGINAS.size() - 1))
		# A aba da câmera já abre com o relatório na tela: é a foto dele que
		# resolve, e ninguém precisa descobrir que existe um botão para isso.
		if central_pagina == 2 and (medico == null or not medico.rodando):
			_examinar_camera(false)
		# Cada aba começa do começo. Chegar numa página nova já rolada até
		# o meio é o tipo de coisa que faz o técnico achar que faltou
		# conteúdo em cima.
		central_rolagem = 0.0
		mapeando = ""
		return
	# Passos depois: são a maioria dos cliques.
	for chave in PASSOS:
		if not _visivel_na_pagina(chave) or not _na_janela(chave, p):
			continue
		if _passo_menos(chave).has_point(_ponto_do_controle(chave, p)):
			_ajustar(chave, -1)
			_salvar()
			return
		if _passo_mais(chave).has_point(_ponto_do_controle(chave, p)):
			_ajustar(chave, 1)
			_salvar()
			return

	# Um clique fora de qualquer botão cancela um mapeamento em curso:
	# quem desistiu não fica com a máquina esperando um aperto para sempre.
	var acertou = false
	for chave in BOTOES_SIMPLES:
		if _tocou(str(chave), p):
			acertou = true
			break
	if not acertou:
		mapeando = ""
		return

	if _tocou("fechar", p) or _tocou("salvar", p):
		_fechar_central()
		return
	elif _tocou("mapear_start", p):
		mapeando = "" if mapeando == "start" else "start"
		return
	elif _tocou("mapear_credito", p):
		mapeando = "" if mapeando == "credito" else "credito"
		return
	elif _tocou("inicio_tv", p):
		_inicio_estado = InicioDaTv.abrir_ao_ligar()
		if _inicio_estado == "":
			_show_notice("SÓ NA TV BOX (ANDROID)")
		elif _inicio_estado == "sim":
			_show_notice("A TV JÁ ABRE O JOGO SOZINHA AO LIGAR")
		else:
			_inicio_passo = InicioDaTv.pedir_sobrepor()
			Diario.marca("JOGO: Central abriu 'sobrepor a outros apps' (%s)" % _inicio_passo)
		return
	elif _tocou("sair_tv", p):
		if InicioDaTv.sair_para_tv() == "":
			_show_notice("SÓ NA TV BOX (ANDROID)" if OS.get_name() != "Android" else "A TV NÃO ABRIU A TELA DELA")
		return
	elif _tocou("motor_ligado", p):
		saco.ligado = not saco.ligado
		if not saco.ligado:
			# DESLIGAR TEM DE PARAR O MOTOR, e não só o jogo de falar com
			# ele. Um motor descendo quando o operador desliga a função e
			# vai embora é a correia no chão de manhã.
			var freio = saco.parar()
			if link != null and link.is_open() and not freio.empty():
				link.send_line(freio)
		_salvar()
		_show_notice("MOTOR DO SACO LIGADO" if saco.ligado else "MOTOR DO SACO DESLIGADO")
	elif _tocou("motor_zerar", p):
		# "O SACO ESTÁ EM CIMA AGORA": a placa zera a conta (só parado).
		if link == null or not link.is_open():
			_show_notice("SEM ARDUINO")
		elif not _firmware_do_motor_ok():
			_show_notice("GRAVE O FIRMWARE V14 NO ARDUINO")
		elif saco.andando():
			_show_notice("ESPERE O MOTOR PARAR PARA MARCAR EM CIMA")
		else:
			link.send_line(ArduinoProtocol.build_motor("ZERA"))
			saco.exigir(SacoMotor.Onde.EM_CIMA)
			_show_notice("MARCADO: O SACO ESTÁ EM CIMA")
	elif _tocou("motor_ajuste_sobe", p) or _tocou("motor_ajuste_desce", p):
		# UM TOQUE de 0,2 s que NÃO mexe na conta: para alinhar o saco no
		# topo antes de marcar EM CIMA.
		if link == null or not link.is_open():
			_show_notice("SEM ARDUINO")
		elif not _firmware_do_motor_ok():
			_show_notice("GRAVE O FIRMWARE V14 NO ARDUINO")
		elif saco.andando():
			_show_notice("ESPERE O MOTOR PARAR")
		else:
			var sobe = _tocou("motor_ajuste_sobe", p)
			link.send_line(ArduinoProtocol.build_motor("AJUSTE,SOBE" if sobe else "AJUSTE,DESCE"))
			_show_notice("AJUSTE: UM TOQUE PARA " + ("CIMA" if sobe else "BAIXO"))
	elif _tocou("motor_desce", p):
		_mando_do_motor(SacoMotor.Onde.EM_BAIXO)
	elif _tocou("motor_teste", p):
		# O TESTE DA LIGAÇÃO: vai direto à placa, sem passar pela lógica
		# de posição. Se ele não mexe o saco, o defeito é de fio ou fonte.
		if link == null or not link.is_open():
			_show_notice("SEM ARDUINO — USE O AUTOTESTE: SEGURE START E LIGUE O ARDUINO")
		else:
			link.send_line(ArduinoProtocol.build_motor("TESTE"))
			_motor_teste_fase = "PEDIDO"
			_show_notice("TESTE PEDIDO: DESCE 1,5 s E SOBE — OLHE O SACO")
	elif _tocou("motor_sobe", p):
		_mando_do_motor(SacoMotor.Onde.EM_CIMA)
	elif _tocou("motor_para", p):
		# PARAR VALE MESMO COM A FUNÇÃO DESLIGADA e mesmo sem intenção
		# aberta: é o botão de emergência da página, e um botão de
		# emergência que às vezes não responde não é botão de emergência.
		var freio = saco.parar()
		if link != null and link.is_open() and not freio.empty():
			link.send_line(freio)
		_show_notice("MOTOR PARADO")
	elif _tocou("motor_destrava", p):
		# DESISTIU não é um defeito a esconder: é a placa não tendo
		# confirmado o curso. Destravar é o operador dizendo "arrumei o
		# fio, pode tentar de novo" — e sem isso a única saída seria
		# fechar o jogo.
		saco.destravar()
		_show_notice("MOTOR LIBERADO PARA TENTAR DE NOVO")
	elif _tocou("modo_livre", p):
		game_mode = "free"
	elif _tocou("modo_ficha", p):
		game_mode = "credit"
	elif _tocou("eixo", p):
		var eixos = ["A", "H", "L"]
		sensor_eixo = eixos[(eixos.find(sensor_eixo) + 1) % 3]
	elif _tocou("enviar_config", p):
		_enviar_config()
		_show_notice("CONFIG ENVIADA AO ARDUINO")
	elif _tocou("calibrar", p):
		_abrir_calibracao()
		return
	elif _tocou("testar", p):
		_teste_de_golpe()
	elif _tocou("camera", p):
		camera_enabled = not camera_enabled
		camera_service.set_enabled(camera_enabled)
		_show_notice(camera_service.status)
	elif _tocou("camera_obrigatoria", p):
		camera_obrigatoria = false
		_show_notice("FOTO AUTOMÁTICA QUANDO A CÂMERA ESTIVER DISPONÍVEL")
	elif _tocou("espelhar_camera", p):
		camera_mirrored = not camera_mirrored
		camera_service.mirrored = camera_mirrored
		_salvar()
		_show_notice("PRÉVIA ESPELHADA" if camera_mirrored else "PRÉVIA SEM ESPELHO")
	elif _tocou("diagnosticar", p):
		_examinar_camera(false)
	elif _tocou("instalar_camera", p):
		_examinar_camera(true)
	elif _tocou("sondar_camera", p):
		# PROCURAR DE NOVO, e não só religar: `refresh` zera a desistência
		# e refaz a enumeração inteira. É o botão de quem acabou de
		# espetar a webcam com o jogo já aberto.
		camera_service.procurar_de_novo()
		_show_notice(camera_service.estado_curto())
	elif _tocou("trocar_camera", p):
		camera_service.cycle_camera()
		# A escolha do técnico também é descoberta e também fica guardada:
		# senão o próximo boot volta ao índice antigo e ele troca de novo.
		camera_index = camera_service.selected_index
		_salvar()
		_show_notice(camera_service.status)
	elif _tocou("testar_som", p):
		# O SOCO DE TESTE DA MESA toca o impacto e o nível mais alto por
		# cima da trilha: é o pior caso de mistura, e é nele que se regula.
		sons.play("hit", 1.5)
		sons.play("subgrave", -4.0)
		sons.play("nivel_peso", 0.5)
		sons.duck(16.0, 2.5)
		_show_notice("SOCO DE TESTE — CONFIRA A MISTURA")
	elif _tocou("foto_teste", p):
		var test_path = camera_service.capture_photo()
		if test_path.empty():
			_show_notice(camera_service.status)
		else:
			if camera_service.ultima_foto != null:
				foto_teste_texture = Compat.textura(camera_service.ultima_foto)
				foto_teste_ate_ms = OS.get_ticks_msec() + 650
			RankingStore.delete_photo(test_path)
			_show_notice("CAPTURA DA CÂMERA APROVADA")
	elif _tocou("zerar_starts", p):
		if not _confirmar("starts"):
			return
		starts_livre = 0
		starts_ficha = 0
		starts_desde = _data_e_hora()
		_salvar()
		_show_notice("STARTS ZERADOS — CONTANDO DE NOVO")
	elif _tocou("zerar", p):
		if not _confirmar("contadores"):
			return
		credits = 0
		plays = 0
		_show_notice("CONTADORES ZERADOS")
	elif _tocou("zerar_stats", p):
		if not _confirmar("estatisticas"):
			return
		statistics = {}
		_show_notice("ESTATÍSTICAS ZERADAS")
	elif _tocou("zerar_ranking", p) or _tocou("zerar_ranking_op", p):
		# O mesmo reset nas duas páginas (DADOS e OPERAÇÃO): uma ação só,
		# uma confirmação só.
		if not _confirmar("ranking"):
			return
		if faxina.rodando:
			_show_notice("A FAXINA ANTERIOR AINDA ESTÁ CORRENDO")
			return
		# A ORDEM AQUI É O QUE IMPEDE O RESET DE QUEBRAR O JOGO.
		#
		# Primeiro a pasta é LIDA (as vinte da lista e todas as órfãs que
		# ninguém apagava), depois a lista some e o arquivo é gravado, e
		# só então os arquivos começam a sair — algumas por quadro, por
		# fora deste clique.
		#
		# Gravar antes de apagar é deliberado: se a energia cair no meio
		# da faxina, sobra foto órfã na pasta, que a próxima faxina leva.
		# Ao contrário, sobraria um ranking apontando para fotos que não
		# existem mais — e aí a tela de recordes quebra de verdade.
		var fotos = RankingStore.listar_fotos()
		ranking.clear()
		_photo_cache.clear()
		_salvar()
		faxina.comecar(fotos)
		_ranking_zerado_em = animation_time
		_show_notice(
			"RANKING ZERADO — APAGANDO %d FOTOS AO FUNDO" % fotos.size()
			if fotos.size() > 0 else "RANKING ZERADO — NÃO HAVIA FOTOS"
		)
	elif _tocou("usar_min", p) or _tocou("usar_ref", p) or _tocou("usar_max", p):
		# REGULAR A MÁQUINA COM UM SOCO E UM TOQUE.
		#
		# O assistente pede dez golpes e quatro passos, e continua sendo o
		# jeito certo de calibrar do zero. Mas quando a queixa é "todo
		# mundo tira mil pontos", o conserto é de um número só: o teto
		# está longe demais do que esta máquina mede. Bater uma vez e
		# dizer "este é o máximo" resolve na hora, com a fila esperando.
		if ultima_velocidade <= 0.0:
			_show_notice("BATA UMA VEZ PRIMEIRO — OU USE TESTAR SENSOR")
			return
		if _tocou("usar_min", p):
			hit_min_speed = ultima_velocidade
			_show_notice("MÍNIMO = %.2f m/s" % ultima_velocidade)
		elif _tocou("usar_ref", p):
			score_ref_speed = ultima_velocidade
			_show_notice("SOCO MÉDIO = %.2f m/s  •  vale %d pontos" % [
				ultima_velocidade, ScoreCurve.PONTOS_DE_REFERENCIA
			])
		else:
			# O TETO FICA UM POUCO ACIMA DO SOCO DADO, e não em cima dele.
			# Com o teto exatamente no soco, quem acabou de bater tiraria
			# 9999 — e um teto que a primeira pessoa encosta deixa de ser
			# teto. Doze por cento é o bastante para 9999 continuar sendo
			# conquistado por quem bate melhor do que este soco.
			hit_max_speed = ultima_velocidade * 1.12
			_show_notice("MÁXIMO = %.2f m/s  •  este soco vale quase 9999" % hit_max_speed)
		# Mexer à mão manda na máquina: o aprendizado recomeça a partir
		# do que acabou de ser dito, em vez de puxar de volta para a
		# média antiga e desfazer o ajuste em algumas rodadas.
		auto_escala.esquecer()
		_aplicar_faixas()
		_enviar_config()
		# A nota do soco mostrado é recalculada na régua nova: sem isto a
		# leitura ao lado continuaria mostrando o número velho, e quem
		# regulou não veria o efeito do próprio toque.
		ultima_nota = ScoreCurve.points_from_speed(
			ultima_velocidade, hit_min_speed, hit_max_speed, score_contraste,
			score_dead_zone, score_ref_speed
		)
	elif _tocou("auto_escala", p):
		auto_escala.ligada = not auto_escala.ligada
		_show_notice(
			"APRENDIZADO LIGADO — A RÉGUA SE AJUSTA SOZINHA" if auto_escala.ligada
			else "APRENDIZADO DESLIGADO — A RÉGUA FICA COMO ESTÁ"
		)
	elif _tocou("esquecer_escala", p):
		auto_escala.esquecer()
		_show_notice("MEMÓRIA DA RÉGUA APAGADA — APRENDENDO DO ZERO")
	elif _tocou("teto_efeitos", p):
		desempenho.teto = desempenho.proximo_teto()
		desempenho.aplicar_teto()
		teto_efeitos = desempenho.teto
		_show_notice("TETO DE EFEITOS: %s" % desempenho.teto)
	elif _tocou("reconectar", p):
		# RECONECTAR REFAZ A ESCOLHA INTEIRA, e não só reabre a porta.
		#
		# Era só um `close_port` seguido de `_tentar_conectar`: reabria a
		# MESMA porta pelo MESMO caminho, que é justamente o par que
		# acabou de não funcionar. Para o técnico que apertou o botão, o
		# pedido é "esquece tudo e procura de novo" — e agora é isso que
		# acontece: caminho escolhido do zero (extensão nativa ou ponte),
		# porta fixada com crédito de novo, fila inteira revarrida.
		_iniciar_serial()
		_show_notice("PROCURANDO O ARDUINO DE NOVO, DO ZERO")
	elif _tocou("padroes", p):
		# BUILD 137: DOIS APERTOS, como o ZERAR RANKING. Era um OK só, e o
		# aviso "PADRÕES RESTAURADOS" não aparece mais em lugar nenhum: um
		# toque sem querer no rodapé (ele fica sempre à vista, ao lado do
		# SALVAR) apagava em silêncio a regulagem do golpe e do sensor.
		if not _confirmar("padroes"):
			return
		game_mode = "free"
		porta_configurada = ""
		hit_min_speed = ScoreCurve.DEFAULT_MIN_SPEED
		hit_max_speed = ScoreCurve.DEFAULT_MAX_SPEED
		score_contraste = ScoreCurve.DEFAULT_CONTRASTE
		score_ref_speed = ScoreCurve.REFERENCIA_AUTOMATICA
		score_dead_zone = ScoreCurve.DEFAULT_DEAD_ZONE
		sensor_eixo = "A"
		sensor_raio = 0.020
		sensor_vmin = ScoreCurve.DEFAULT_MIN_SPEED
		# O pulso mínimo não aparece aqui porque não é um padrão: é uma
		# conta. `_aplicar_faixas`, no fim desta função, o refaz a partir
		# da palheta e do teto que acabaram de voltar ao padrão.
		_show_notice("PADRÕES RESTAURADOS")
	else:
		return
	_aplicar_faixas()
	_salvar()

## Um clique num − ou + . Cada valor tem o seu passo e os seus limites,
## e o saneamento fica com `ScoreCurve.sanitize`, chamado por
## `_aplicar_faixas` logo depois de qualquer ajuste.
func _ajustar(chave: String, direcao: int) -> void:
	match chave:
		"vmin":
			hit_min_speed = clamp(
				hit_min_speed + direcao * 0.1,
				ScoreCurve.MIN_SPEED_MIN, min(ScoreCurve.MIN_SPEED_MAX, hit_max_speed - 0.5)
			)
		"vmax":
			hit_max_speed = clamp(
				hit_max_speed + direcao * 0.5,
				max(ScoreCurve.MAX_SPEED_MIN, hit_min_speed + 0.5), ScoreCurve.MAX_SPEED_MAX
			)
		"curva":
			score_contraste = clamp(
				score_contraste + direcao * 0.05,
				ScoreCurve.CONTRASTE_MIN, ScoreCurve.CONTRASTE_MAX
			)
		"referencia":
			# O SOCO DE REFERÊNCIA ANDA EM m/s, como tudo mais nesta
			# página. Um passo de 0,1 é o mesmo do piso: quem regula
			# compara os três números na mesma unidade e na mesma escala.
			score_ref_speed = clamp(
				_referencia_efetiva() + direcao * 0.1,
				hit_min_speed + (hit_max_speed - hit_min_speed) * ScoreCurve.REFERENCIA_MIN,
				hit_min_speed + (hit_max_speed - hit_min_speed) * ScoreCurve.REFERENCIA_MAX
			)
		# "zona" não tem mais passo na Central — ver `_central_golpe`. O
		# ajuste continua no arquivo e continua valendo na curva; o que
		# saiu foi a segunda maneira de dizer o que a VELOCIDADE MÍNIMA
		# já diz.
		"vol_musica":
			volume_musica = clamp(volume_musica + direcao, -40.0, 6.0)
			sons.set_volumes(volume_musica, volume_efeitos)
		"vol_efeitos":
			volume_efeitos = clamp(volume_efeitos + direcao, -40.0, 6.0)
			sons.set_volumes(volume_musica, volume_efeitos)
		"porta":
			_girar_porta(direcao)
		"raio":
			sensor_raio = clamp(sensor_raio + direcao * 0.001, 0.005, 0.100)
		# O TEMPO DE CURSO É O FREIO DE SEGURANÇA DO MOTOR, não um gosto.
		#
		# É ele que a placa usa para desligar sozinha quando o fim de
		# curso não responde: passou do tempo, para. O teto de 15 s vem
		# do firmware (MOTOR_CURSO_MAX_MS) e é repetido aqui porque um
		# número maior na Central viraria uma promessa que a placa não
		# cumpre — e o operador confiaria nela.
		"curso_motor":
			saco.curso_ms = int(clamp(saco.curso_ms + direcao * 100, 500, 15000))
			_mandar_config_do_motor()
		# A SUBIDA É O INVERSO DA DESCIDA: o tempo de subir o curso inteiro.
		# Ajuste até o saco voltar exatamente ao mesmo ponto em cima.
		"sobe_motor":
			saco.curso_sobe_ms = int(clamp(saco.curso_sobe_ms + direcao * 100, 500, 15000))
			_mandar_config_do_motor()
		"pausa_motor":
			saco.pausa_ms = int(clamp(saco.pausa_ms + direcao * 50, 100, 2000))
			_mandar_config_do_motor()
		# A VELOCIDADE do motor (firmware V6), de 10 em 10%. O piso de 20%
		# é o do firmware: abaixo disso o motor só zumbe e não tira o saco
		# do lugar.
		"vel_sobe":
			saco.vel_sobe = int(clamp(saco.vel_sobe + direcao * 10, 20, 100))
			_mandar_config_do_motor()
		"vel_desce":
			saco.vel_desce = int(clamp(saco.vel_desce + direcao * 10, 20, 100))
			_mandar_config_do_motor()

	_aplicar_faixas()

## AS PORTAS QUE SE PODE FIXAR — e não só as que estão à vista.
##
## A lista era só `portas_visiveis`, e isso tornava a opção inútil
## justamente quando ela é mais necessária: com a placa desligada ou o
## driver ainda sem carregar, a COM do Nano não aparece, e não havia como
## deixá-la escolhida ESPERANDO a placa chegar. Fixar uma porta é dizer
## "é aqui que ela vai estar" — uma decisão sobre o futuro, não sobre o
## presente.
##
## No Windows entram COM1 a COM12 sempre; no Linux e no macOS a
## enumeração é confiável e a lista real basta.
func _opcoes_de_porta() -> PoolStringArray:
	var opcoes = PoolStringArray(["AUTO"])
	for porta in portas_visiveis:
		if not opcoes.has(porta):
			opcoes.append(porta)
	# A porta guardada entra na lista mesmo que hoje ninguém a veja: sem
	# isso, abrir a Central com a placa fora do ar apagaria a escolha.
	if not porta_configurada.empty() and not opcoes.has(porta_configurada):
		opcoes.append(porta_configurada)
	return opcoes

func _girar_porta(direcao: int) -> void:
	var opcoes = _opcoes_de_porta()
	var atual = opcoes.find(porta_configurada if not porta_configurada.empty() else "AUTO")
	if atual < 0:
		atual = 0
	atual = (atual + direcao + opcoes.size()) % opcoes.size()
	var escolha = opcoes[atual]
	porta_configurada = "" if escolha == "AUTO" else escolha
	# Trocar a porta à mão vale agora, não na próxima varredura.
	if link != null and link.is_open():
		link.close_port()
	proxima_tentativa = animation_time
	_porta_da_vez = 0

func _show_notice(message: String) -> void:
	notice = message
	notice_left = 2.8

func _confirmar(action: String) -> bool:
	if confirm_action == action and animation_time <= confirm_until:
		confirm_action = ""
		return true
	confirm_action = action
	confirm_until = animation_time + 4.0
	_show_notice("CONFIRME: CLIQUE NOVAMENTE EM ATÉ 4 SEGUNDOS")
	return false

# ======================================================================
# ESTADO EM DISCO
# ======================================================================
func _carregar() -> void:
	var data = SettingsStore.load_data()
	if data.empty():
		return
	game_mode = str(data.get("mode", game_mode))
	# Build 111: o padrão passou a ser o MODO LIVRE. Quem atualiza vem com
	# "credit" gravado só porque era o padrão antigo: vira livre UMA vez;
	# depois vale o que o operador escolher na Central.
	if not bool(data.get("modo_livre_padrao", false)):
		game_mode = "free"
	saco.carregar(data.get("saco_motor", {}))
	credits = int(data.get("credits", credits))
	plays = int(data.get("plays", plays))
	starts_livre = int(data.get("starts_livre", 0))
	starts_ficha = int(data.get("starts_ficha", 0))
	starts_desde = str(data.get("starts_desde", ""))
	# MIGRAÇÃO: instalações antigas guardavam um recorde só. Ele vira a
	# primeira linha do ranking, para o dono não perder a marca da casa
	# ao atualizar o software.
	var antigo = int(data.get("best_score", 0))
	# A versão gravada decide se as marcas ainda estão na escala antiga.
	# Ausente quer dizer "arquivo de antes de existir versão", ou seja,
	# escala 0 a 999 — e é essa a única vez que a conversão acontece.
	var esquema = int(data.get("ranking_schema", RankingStore.ESQUEMA_LEGADO))
	ranking = RankingStore.migrate(data.get("ranking", []), antigo, esquema)
	if esquema < RankingStore.ESQUEMA:
		# Grava a nova versão já, e não só no próximo `_salvar`: uma queda
		# de energia entre a conversão e o primeiro salvamento converteria
		# tudo de novo no religar.
		# Grava a versão nova AGORA, e não só no próximo `_salvar`: uma
		# queda de energia entre a conversão e o primeiro salvamento
		# converteria tudo outra vez no religar.
		_converteu_esquema = true
	porta_configurada = str(data.get("port", porta_configurada))
	porta_serial_conhecida = str(data.get("serial_last_good_port", porta_serial_conhecida))
	caminho_serial_conhecido = str(data.get("serial_last_good_backend", caminho_serial_conhecido))
	if caminho_serial_conhecido != SerialLink.CAMINHO_ANDROID_USB:
		caminho_serial_conhecido = ""
	# OS AJUSTES DO SENSOR SÓ VALEM NA ESCALA EM QUE FORAM MEDIDOS.
	# Ver `ESCALA_DO_SENSOR`. Fora dela, ficam os padrões desta versão.
	var escala_salva = int(data.get("sensor_escala", 0))
	if escala_salva >= ESCALA_DO_SENSOR:
		hit_min_speed = float(data.get("hit_min_speed", hit_min_speed))
		hit_max_speed = float(data.get("hit_max_speed", hit_max_speed))
		if int(data.get("score_schema", 0)) >= ESQUEMA_DA_PONTUACAO:
			score_contraste = float(data.get("score_contraste", score_contraste))
			score_ref_speed = float(data.get("score_ref_speed", score_ref_speed))
			score_dead_zone = float(data.get("score_dead_zone", score_dead_zone))
		else:
			# Atualiza a curva sem elevar o teto medido nem alterar a montagem.
			# ESQUEMA ANTIGO: a dificuldade era um expoente de 1,5 a 4,5 e
			# o campo de mesmo espírito agora vai de 0,70 a 1,80. Ler um
			# pelo outro entregaria a máquina no contraste máximo sem
			# ninguém ter pedido. A faixa medida no gabinete continua
			# valendo, então a âncora volta para o automático e é
			# recalculada a partir dela.
			score_contraste = ScoreCurve.DEFAULT_CONTRASTE
			score_ref_speed = ScoreCurve.REFERENCIA_AUTOMATICA
			score_dead_zone = ScoreCurve.DEFAULT_DEAD_ZONE
			# O teto de cada esquema antigo era fácil demais para um jogo de
			# soco: o do esquema 8 vale para todos.
			hit_max_speed = max(hit_max_speed, ScoreCurve.DEFAULT_MAX_SPEED)
			hit_min_speed = min(hit_min_speed, 0.60)
			_converteu_esquema = true
		sensor_eixo = str(data.get("sensor_eixo", sensor_eixo))
		sensor_raio = float(data.get("sensor_raio", sensor_raio))
		# A MEMÓRIA DA RÉGUA SOBREVIVE AO DESLIGAR. Sem isto a máquina
		# reaprenderia do zero toda manhã, e a primeira meia hora de cada
		# dia teria a escala errada — justamente o horário em que menos
		# gente está olhando para consertar.
		auto_escala.carregar(data.get("auto_escala", {}))
		if _converteu_esquema:
			# A memória da régua antiga puxaria o teto de volta para baixo.
			auto_escala.esquecer()
		sensor_vmin = float(data.get("sensor_vmin", sensor_vmin))
		# O PULSO MÍNIMO NÃO É LIDO DO DISCO, e isto é de propósito.
		#
		# Ele é consequência da largura da palheta e do teto de
		# velocidade, e as duas acabaram de ser carregadas: `_aplicar_faixas`
		# o recalcula em seguida. Ler um valor gravado seria justamente o
		# que fez a máquina se estrangular e permanecer estrangulada —
		# um número errado, salvo em disco, sobrevivendo a reinstalação.
		# O `sensor_amin` de versões antigas fica no arquivo e é ignorado.
	else:
		# Valores antigos do MPU nao servem para o sensor optico.
		sensor_eixo = "A"
		sensor_raio = 0.020
		ajustes_do_sensor_zerados = not data.empty()
	volume_musica = float(data.get("volume_musica", volume_musica))
	volume_efeitos = float(data.get("volume_efeitos", volume_efeitos))
	botao_start = _mapa_de_botao(data.get("botao_start", {}), 6)
	botao_credito = _mapa_de_botao(data.get("botao_credito", {}), 4)
	camera_enabled = bool(data.get("camera_enabled", camera_enabled))
	# Migração deliberada: versões antigas podiam salvar `true` e bloquear
	# todas as partidas seguintes. A câmera agora é sempre não bloqueante.
	camera_obrigatoria = false
	camera_index = int(data.get("camera_index", camera_index))
	teto_efeitos = str(data.get("teto_efeitos", teto_efeitos))
	# O degrau medido numa build antiga não vale para esta: recomeça.
	var build_do_degrau = int(data.get("degrau_da_build", -1))
	var degrau_salvo = int(data.get("degrau_grafico", degrau_grafico))
	if build_do_degrau == Versao.NUMERO:
		degrau_grafico = int(clamp(degrau_salvo, 0, Arena3D.DEGRAUS.size() - 1))
		degrau_travado = bool(data.get("degrau_travado", false))
	# ...e é medido de novo antes da primeira luta (`_passo_da_prova`)
	_degrau_a_medir = build_do_degrau != Versao.NUMERO
	degrau_da_build = Versao.NUMERO
	# Aplicado na arena em `_montar_arena`, antes do ensaio que compila os
	# shaders.
	desempenho.teto = teto_efeitos
	desempenho.aplicar_teto()
	# Nova preferencia: a versao anterior espelhava a previa e a foto parecia
	# trocar de lado no clique. O padrao agora e orientacao normal; a chave v2
	# impede um `true` antigo de reintroduzir o defeito apos a atualizacao.
	camera_mirrored = bool(data.get("camera_preview_mirrored_v2", false))
	statistics = StatisticsStore.sanitize(data.get("statistics", {}))

## O DISCO SAIU DA LINHA DO JOGO — ver `SettingsStore.save_data_async`.
##
## Este método é chamado ao fechar a rodada, no mesmo quadro em que o
## número começa a subir. Escrever o arquivo ali era um engasgo garantido
## em qualquer aparelho com memória lenta, e o TV box é exatamente isso.
func _salvar() -> void:
	SettingsStore.save_data_async({
		"mode": game_mode,
		"modo_livre_padrao": true,
		"credits": credits,
		"plays": plays,
		"starts_livre": starts_livre,
		"starts_ficha": starts_ficha,
		"starts_desde": starts_desde,
		"ranking": ranking,
		"ranking_schema": RankingStore.ESQUEMA,
		"sensor_escala": ESCALA_DO_SENSOR,
		"score_schema": ESQUEMA_DA_PONTUACAO,
		# Mantido para uma eventual volta a uma versão anterior do jogo.
		"best_score": _melhor(),
		"port": porta_configurada,
		"serial_last_good_port": porta_serial_conhecida,
		"serial_last_good_backend": caminho_serial_conhecido,
		"hit_min_speed": hit_min_speed,
		"hit_max_speed": hit_max_speed,
		"score_contraste": score_contraste,
		"score_ref_speed": score_ref_speed,
		"score_dead_zone": score_dead_zone,
		"sensor_eixo": sensor_eixo,
		"sensor_raio": sensor_raio,
		"sensor_vmin": sensor_vmin,
		"sensor_pulso_ms": sensor_pulso_ms,
		"auto_escala": auto_escala.para_salvar(),
		"saco_motor": saco.para_salvar(),
		"volume_musica": volume_musica,
		"volume_efeitos": volume_efeitos,
		"botao_start": botao_start,
		"botao_credito": botao_credito,
		"camera_enabled": camera_enabled,
		"camera_obrigatoria": false,
		"camera_index": camera_index,
		"teto_efeitos": teto_efeitos,
		"degrau_grafico": degrau_grafico,
		"degrau_da_build": degrau_da_build,
		"degrau_travado": degrau_travado,
		"camera_preview_mirrored_v2": camera_mirrored,
		"statistics": statistics,
	})

# ======================================================================
# DESENHO
# ======================================================================
## Chama a cortina. `_process` cuida do resto. Com a cortina já passando
## (a troca foi feita por `_trocar_com_cortina`), ela não recomeça.
func _iniciar_transicao() -> void:
	if transicao >= 0.0:
		return
	transicao = 0.0

## A TROCA DE TELA ACONTECE COM A CORTINA FECHADA.
##
## Até a build 204 a tela nova entrava no MESMO quadro em que a cortina
## começava a passar: a pessoa via o ringue (ou a pose) aparecer, e só
## depois a cortina vinha por cima — a ordem invertida. Agora a cortina
## entra primeiro; no meio do caminho, com a tela inteira coberta, `troca`
## é chamada e a tela nova já está pronta quando a cortina sai. O quadro
## mais pesado da troca (a arena 3D ligando, o saco descendo, a música
## mudando) também fica escondido atrás dela.
## (O nome do método a chamar: o Godot 3 não tem `Callable`. "" = nada.)
var _troca_pendente = ""
## Em que fração da cortina a tela está toda coberta (ver `_draw_transicao`).
const CORTINA_FECHADA := 0.5

func _trocar_com_cortina(troca: String) -> void:
	if not _troca_pendente.empty():
		return
	_troca_pendente = troca
	transicao = 0.0

func _draw() -> void:
	if _ensaio >= 0:
		_draw_ensaio()
		return
	fundo.visible = true
	moldura.visible = false
	_arena_no_quadro = false
	# Fora da tela de atração o letreiro não participa. Na própria abertura
	# `_nome_do_jogo` decide quando mostrar/esconder; não o limpamos todo
	# quadro porque isso anulava o cache do CanvasItem e rasterizava as
	# letras grandes de novo 60 vezes por segundo.
	if not _titulo_da_abertura_visivel():
		letreiro_do_nome.esconder()
	# TREMOR E ZOOM SACODEM A TELA INTEIRA: uma transformação só, antes de
	# tudo. O zoom cresce a partir do PONTO DO SOCO e não do centro da
	# tela — crescer pelo centro afastaria a imagem justamente do lugar
	# onde a pessoa está olhando.
	# A TELA INTEIRA NÃO TREME MAIS. O tremor e o zoom do impacto vivem
	# só DENTRO do quadro da arena (ver `_draw_arena`): letreiros, placar e
	# cartões ficam parados, que é o que dá a sensação de jogo liso — e a
	# imagem que balança continua sendo a do soco.
	_deslocamento = Vector2.ZERO
	fx.seguir(Vector2.ZERO, Vector2.ONE)
	_logo_do_alto = false

	if state == GameDef.State.IDLE:
		if intro_active:
			ArcadeStage.intro(self, intro_time)
		else:
			_draw_show_idle()
	elif _tabela_no_ar():
		_draw_ranking_reveal()
	else:
		_draw_partida()

	# (As ondas de choque não são mais desenhadas aqui: desde a build 121
	# elas são nós da camada de efeitos, desenhados pela placa — ver `fx.gd`.)
	_draw_marca_pedida()
	_draw_pancada()
	_draw_clarao()
	_draw_soco_na_tela()
	_draw_ko()
	# A FAIXA ZEBRADA POR CIMA DE TUDO o que é efeito: clarão, pancada,
	# rachadura e K.O. cobriam e apagavam a tarja amarela e preta. Ela é o
	# limite do quadro e fica sempre nítida.
	if _arena_no_quadro:
		ArenaQuadro.tarjas(self, ScoreTier.cor_de(result_score), clarao)
	_draw_logo_do_alto()
	_draw_alertas_graves()
	_draw_transicao()
	_draw_ok_segurado()

	# A FAIXA DE AVISO SAIU DA TELA DO JOGO. Pedido explícito: um cartão
	# de "CÂMERA CONECTADA" ou "CRÉDITO ADICIONADO" surgindo por cima da
	# partida é informação de bancada, não de vitrine — quem joga não
	# precisa ler isso, e numa máquina de salão de verdade não deveria
	# ver texto de diagnóstico nenhum. `_show_notice` continua existindo
	# (a Central Técnica e o rodapé de alertas graves, logo acima, ainda
	# falam quando algo realmente importante precisa ser dito), só o
	# cartão avulso no meio da tela é que não aparece mais.

	Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
	if central_aberta:
		_draw_central()
		# O ASSISTENTE COBRE A CENTRAL. Enquanto ele está no ar, mexer nos
		# passos por baixo mudaria justamente os números que ele está
		# medindo — e o técnico veria a sugestão brigar com o que ele
		# acabou de ajustar.
		if calib_ativo:
			_draw_calibracao()

## O IMPACTO NA TELA, entregue ao diretor de efeitos.
##
## Cada nível tem o seu desenho — estrelão, rachaduras, túnel de luz,
## palco reagindo — e a receita mora em `ScoreTier`. Aqui só se decide
## QUANDO desenhar; o QUE desenhar é do diretor.
func _draw_pancada() -> void:
	if pancada_tempo < 0.0 or pancada_nivel.empty():
		return
	ImpactDirector.desenhar(
		self, pancada_nivel,
		clamp(pancada_tempo / ImpactDirector.PANCADA_DURACAO, 0.0, 1.0),
		_alvo(), pancada_forca
	)

## A CORTINA: uma faixa diagonal cruzando a tela, com o alvo montado nela.
##
## POR QUE DIAGONAL E POR QUE ATRAVESSANDO. Um esmaecer para o preto
## esconde a troca, mas também esconde meio segundo de máquina — e numa
## fila de fliperama meio segundo de tela preta parece travamento. Uma
## faixa que ENTRA por um lado e SAI pelo outro cobre a troca e ainda diz
## para que lado o jogo está indo.
##
## O corte é oblíquo porque o fundo do jogo já é feito de faixas
## oblíquas: a cortina passa a parecer uma peça do cenário se movendo, e
## não um retângulo estranho aparecendo por cima.
const COR_DA_CORTINA := Color("1c0b33")

func _draw_transicao() -> void:
	if transicao < 0.0:
		return
	var t = clamp(transicao / TRANSICAO_DURACAO, 0.0, 1.0)
	# Rápida nas pontas e DEVAGAR NO MEIO: o logo para no centro o tempo
	# de ser lido, e a faixa passa sem borrão.
	var u = t * 2.0 - 1.0
	var avanco = 0.5 + 0.5 * sign(u) * pow(abs(u), 2.4)
	# A faixa é mais larga que a tela para cobrir o corte inteiro no meio
	# do caminho; sem isso apareceria uma fresta do jogo antigo. Com a
	# inclinação de 260 px para cada lado, 1500 deixava uma fresta de 100 px
	# no meio; com 1800 a tela inteira fica coberta de 36% a 64% da cortina
	# — e é no meio (`CORTINA_FECHADA`) que a tela é trocada.
	var largura := 1800.0
	var x = lerp(-largura, TELA.x + largura, avanco)
	var inclinacao = 260.0
	var topo = -20.0
	var base = TELA.y + 20.0
	var e = x - largura * 0.5
	var d = x + largura * 0.5
	# UMA COR SÓ, O ROXO ESCURO DA ABERTURA. O degradê magenta → roxo
	# lia como um "card rosa" passando; liso e escuro, a cortina some atrás
	# do logo e das bordas zebradas.
	draw_colored_polygon(PoolVector2Array([
		Vector2(e + inclinacao, topo), Vector2(d + inclinacao, topo),
		Vector2(d - inclinacao, base), Vector2(e - inclinacao, base),
	]), COR_DA_CORTINA)
	# As duas bordas com a FAIXA ZEBRADA amarela e preta da moldura da
	# arena, e um fio de ouro — a cortina é da mesma máquina.
	for borda in [[e, 1.0], [d, -1.0]]:
		_zebra_diagonal(float(borda[0]), float(borda[1]), inclinacao, topo, base)
	# O LOGO DO JOGO viaja montado na faixa, nítido (versão do tamanho
	# certo).
	var centro = Vector2(x, TELA.y * 0.5)
	if centro.x > -400.0 and centro.x < TELA.x + 400.0:
		ArcadeStage.imagem(self, ArcadeStage.LOGO, centro, 600.0)

## Uma borda zebrada (amarelo/preto) ao longo da diagonal da cortina.
## `lado` 1 = a faixa fica à direita da linha; -1 = à esquerda.
func _zebra_diagonal(x_borda: float, lado: float, inclinacao: float, topo: float, base: float) -> void:
	var LARG = 34.0
	# A FAIXA É A MESMA IMAGEM DAS TARJAS DA ARENA (build 120), esticada
	# na diagonal da cortina: um quadrilátero com textura, e não 31
	# listras montadas no script a cada quadro, em cada borda.
	var a = Vector2(x_borda + inclinacao, topo)
	var b = Vector2(x_borda - inclinacao, base)
	var largura = Vector2(LARG * lado, 0.0)
	draw_primitive(PoolVector2Array([a, a + largura, b + largura, b]),
		PoolColorArray([Paleta.AMBAR, Paleta.AMBAR, Paleta.AMBAR, Paleta.AMBAR]),
		PoolVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), ArenaQuadro.ZEBRA_V)
	Lote.traco(self, a, b, Paleta.AMBAR, 5.0)

## O CLARÃO DO SOCO NUM FUNDO CLARO. Lavar a tela de branco não funciona
## aqui — branco sobre quase-branco não é clarão, é nada. O golpe acende
## em ÂMBAR e escurece as bordas ao mesmo tempo: é o contraste que o olho
## lê como flash, não o brilho absoluto.
func _draw_clarao() -> void:
	if clarao <= 0.01:
		return
	draw_rect(Rect2(Vector2.ZERO, TELA), Compat.cor(Paleta.LUZ, clarao * 0.45))
	var borda = 150.0 * clarao
	var escuro = Compat.cor(Paleta.MARINHO, clarao * 0.30)
	draw_rect(Rect2(0.0, 0.0, TELA.x, borda), escuro)
	draw_rect(Rect2(0.0, TELA.y - borda, TELA.x, borda), escuro)
	draw_rect(Rect2(0.0, 0.0, borda, TELA.y), escuro)
	draw_rect(Rect2(TELA.x - borda, 0.0, borda, TELA.y), escuro)
	# Dois ecos deslocados por poucos pixels criam a separação cromática
	# curta do impacto sem exigir shader ou deixar o placar ilegível.
	if clarao > 0.18 and state == GameDef.State.MEASURING:
		var alvo = _alvo()
		var raio = 100.0 + (1.0 - clarao) * 120.0
		Lote.aro(self, alvo + Vector2(-9.0, 0.0), raio, Compat.cor(Paleta.CIANO, clarao * 0.65), 7.0)
		Lote.aro(self, alvo + Vector2(9.0, 0.0), raio, Compat.cor(Paleta.VERMELHO, clarao * 0.60), 7.0)

# ---------------------------------------------------------------- abertura
## A ABERTURA NÃO É UMA TELA SÓ.
##
## Uma máquina de fliperama parada não fica repetindo o mesmo cartaz: ela
## conta o jogo em capítulos, e é o rodízio que segura quem está passando
## no corredor por tempo suficiente para a pessoa decidir jogar. Três
## páginas alternando sozinhas — a marca, os melhores da casa e como
## jogar — e, fixos em todas, o convite e os números da máquina, porque
## esses dois não podem depender de a pessoa ter chegado na página certa.
const ABERTURA_PAGINAS = 4
const ABERTURA_SEGUNDOS = 7.0

## Página 2 — as cinco melhores marcas.
func _pagina_recordes(alpha: float) -> void:
	_texto_arcade("TOP 20 • MELHORES", 392.0, 62, Compat.cor(Paleta.CIANO, alpha), LARGURA_UTIL)
	if ranking.empty():
		_texto("AINDA NINGUÉM SOCOU ESTA MÁQUINA", 780.0, 32, Compat.cor(Paleta.TINTA_FRACA, alpha))
		_texto("O PRIMEIRO NOME DA LISTA PODE SER O SEU", 832.0, 24, Compat.cor(Paleta.TINTA_LEVE, alpha))
		return
	# SÓ AS PÁGINAS QUE TÊM GENTE, e só as linhas ocupadas: um quadro de
	# recordes cheio de "—" diz que ninguém joga aqui.
	var paginas = int(clamp(int(ceil(float(ranking.size()) / 5.0)), 1, 4))
	var page = int(state_time / 16.0) % paginas
	for row in range(5):
		var i = page * 5 + row
		if i >= ranking.size():
			break
		# LINHAS GRANDES: a foto de quem está no TOP 20 tem de ser vista de
		# longe (160 px), e a nota também.
		var y = 440.0 + row * 196.0
		var cor = _cor_da_posicao(i + 1)
		var linha = Rect2(MARGEM + 30.0, y, LARGURA_UTIL - 60.0, 182.0)
		var vazia = i >= ranking.size()
		_cartao(linha, Paleta.CARTAO if not vazia else Paleta.VAZIO, Paleta.CARTAO_BORDA, alpha, 2.0)
		# Tarja lateral colorida: identifica a posição sem pintar a linha.
		draw_rect(Rect2(linha.position, Vector2(9.0, linha.size.y)), Compat.cor(cor, alpha))
		var meio = linha.position.y + 110.0
		_texto("%dº" % (i + 1), meio, 58, Compat.cor(cor, alpha), Compat.CENTRO, linha.position.x + 16.0, 118.0)
		if i < 3:
			Icones.trofeu(self, Vector2(linha.position.x + 74.0, linha.position.y + 34.0), 22.0, Compat.cor(cor, alpha))
		if vazia:
			_texto("—", meio, 34, Compat.cor(Paleta.TINTA_LEVE, alpha), Compat.DIREITA, linha.position.x, linha.size.x - 40.0)
		else:
			_draw_player_photo(Rect2(linha.position + Vector2(146.0, 11.0), Vector2(160.0, 160.0)), str(ranking[i].get("photo_path", "")), alpha)
			var nota = RankingStore.score_at(ranking, i)
			_texto(ScoreTier.nome_de(nota), meio - 10.0, _tamanho_que_cabe(ScoreTier.nome_de(nota), 34, 230.0), Compat.cor(Paleta.texto_sobre(Paleta.CARTAO, ScoreTier.cor_de(nota)), alpha), Compat.ESQUERDA, linha.position.x + 328.0, 230.0)
			_texto("%04d" % nota, meio + 10.0, 76, Compat.cor(Paleta.TINTA, alpha), Compat.DIREITA, linha.position.x, linha.size.x - 30.0)
			_texto("PONTOS", meio + 46.0, 24, Compat.cor(Paleta.TINTA_LEVE, alpha), Compat.DIREITA, linha.position.x, linha.size.x - 30.0)
	_texto("POSIÇÕES %02d–%02d" % [page * 5 + 1, int(min(page * 5 + 5, ranking.size()))], 1462.0, 30, Compat.cor(Paleta.CIANO, alpha))

## Página 3 — os três passos, do tamanho de quem lê de longe.
func _pagina_como_jogar(alpha: float) -> void:
	_texto_arcade("COMO JOGAR", 392.0, 62, Compat.cor(Paleta.CIANO, alpha), LARGURA_UTIL)
	var passos = [
		["ficha", "INSIRA A FICHA" if game_mode == "credit" else "MÁQUINA LIBERADA", Paleta.ROSA],
		["botao", "APERTE START", Paleta.VERDE],
		["alvo", "SOQUE O ALVO COM FORÇA", Paleta.VERMELHO],
	]
	for i in range(passos.size()):
		var y = 428.0 + i * 236.0
		var cor: Color = passos[i][2]
		var centro = Vector2(MARGEM + 110.0, y + 60.0)
		Compat.circulo(self, centro, 62.0, Paleta.tinta_clara(cor, 0.20), true, -1.0, true)
		Lote.aro(self, centro, 62.0, Compat.cor(cor, 0.55 * alpha), 4.0)
		_icone(str(passos[i][0]), centro, 38.0, Compat.cor(Paleta.para_texto(cor), alpha))
		_texto(
			"%d." % (i + 1), centro.y - 4.0, 26, Compat.cor(cor, alpha),
			Compat.ESQUERDA, MARGEM + 210.0, 80.0
		)
		# Alinhados à ESQUERDA e não centrados: três frases de comprimentos
		# diferentes, centradas cada uma na sua caixa, não formam uma
		# coluna — e é a coluna que faz a lista ser lida como três passos.
		var texto = str(passos[i][1])
		_texto(
			texto, centro.y + 14.0, _tamanho_que_cabe(texto, 44, LARGURA_UTIL - 340.0),
			Compat.cor(Paleta.TINTA, alpha), Compat.ESQUERDA,
			MARGEM + 270.0, LARGURA_UTIL - 340.0
		)

# ---------------------------------------------------------------- partida
## Todos os momentos da partida compartilham o mesmo visor. O que muda é
## o que está escrito nele, a cor do anel e quanto do anel está aceso.
func _draw_partida() -> void:
	# O LOGO DO ALTO sai depois das tarjas (ver `_draw_logo_do_alto`).
	_logo_do_alto = true
	# A MARCA LAZER & SPORT acompanha a rodada inteira, à direita, GRANDE e
	# inteira (sem transparência) — menos na contagem, onde ela é desenhada
	# ao lado do visor da foto.
	if state != GameDef.State.COUNTDOWN:
		_marca_lateral(MARCA_NA_LUTA_Y, 1.0, MARCA_ALTURA)
	match state:
		GameDef.State.COUNTDOWN:
			_texto_arcade("FAÇA SUA POSE", 340.0, 72, Paleta.CIANO, LARGURA_UTIL)
			var rect = Rect2(180, 470, 720, 720)
			_cartao(Rect2(170, 460, 740, 740), Color("21123b"), Paleta.CIANO, 1.0, 4.0)
			# A MARCA DA CASA LOGO ABAIXO DO VISOR, à direita e grande o
			# bastante para se ler de pé na frente da máquina. Fora da
			# foto: dentro dela o carimbo some na miniatura do ranking e
			# atrapalha no retrato grande.
			_marca_lateral(1214.0, 1.0, MARCA_ALTURA)
			if pose_finished:
				# SEM FOTO, A CÂMERA CONTINUA À VISTA. Cair no boneco
				# desenhado com a webcam acesa na frente da pessoa é o
				# que dá a impressão de a câmera ter desligado justamente
				# na hora de fotografar.
				if result_photo_path.empty() and camera_service != null and camera_service.tem_imagem():
					_draw_texture_cover(camera_service.preview_texture(), rect, 1.0, camera_mirrored)
					draw_rect(rect, Compat.cor(Paleta.CIANO, 1.0), false, 3.0)
				else:
					_draw_player_photo(rect, result_photo_path, 1.0)
			elif camera_service != null and camera_service.tem_imagem():
				# `tem_imagem`, e não `available`: a segunda pergunta se a
				# imagem é DESTE instante, e um atraso de meio segundo na
				# ponte fazia a prévia voltar a ser o boneco com a webcam
				# acesa na frente da pessoa.
				_draw_texture_cover(camera_service.preview_texture(), rect, 1.0, camera_mirrored)
			else:
				_draw_avatar(rect, 1.0)
				# A CÂMERA PODE ESTAR SÓ ABRINDO. O boneco desenhado
				# sozinho diz "não há câmera"; com o anel girando por
				# cima ele diz "espera, estou chegando", que é a verdade
				# nos primeiros segundos de qualquer rodada.
				if camera_enabled:
					_carregando(rect.get_center() + Vector2(0.0, 210.0), 30.0, Paleta.CIANO)
			if _espera_da_camera >= 0.0:
				# A webcam conectada ainda abrindo: a contagem espera por ela
				# (ver `ESPERA_DA_CAMERA`).
				_carregando(Vector2(540.0, 1400.0), 40.0, Paleta.CIANO)
				_rotulo("PREPARANDO A CÂMERA…", 1490.0, Paleta.CIANO)
			elif _recolhendo_saco:
				# O saco ainda está subindo para a foto: a contagem espera.
				_carregando(Vector2(540.0, 1400.0), 40.0, Paleta.AMBAR)
				_rotulo("AGUARDE: RECOLHENDO O SACO", 1490.0, Paleta.AMBAR)
			elif not pose_finished:
				_texto_arcade(str(int(clamp(int(ceil(countdown_left)), 1, 3))), 1400.0, 150, Color.white, LARGURA_UTIL)
				_rotulo("OLHE PARA A CÂMERA", 1490.0, Paleta.AMBAR)
			else:
				# O MOTIVO DE VERDADE, e não "SEM CÂMERA" para tudo. A
				# mesma frase servia para câmera desligada na Central,
				# privacidade bloqueada, webcam ocupada e dispositivo ausente —
				# e quem estava na frente da máquina não tinha como saber
				# qual das quatro era.
				var recado = "FOTO PRONTA"
				var cor_recado = Paleta.AMBAR
				if result_photo_path.empty():
					recado = camera_service.motivo_curto() if camera_service != null else "SEM CÂMERA"
					cor_recado = Paleta.VERMELHO
				_rotulo(recado, 1390.0, cor_recado)
				_texto_arcade("PREPARE O SOCO", 1480.0, 56, Color.white, LARGURA_UTIL)
		GameDef.State.ARMED:
			_draw_espera_do_soco()
		GameDef.State.MEASURING, GameDef.State.RESULT:
			_draw_score_hero()

## O LOGO DO JOGO NO ALTO DA PARTIDA, GRANDE.
##
## O mesmo letreiro da abertura: são a mesma máquina, e a pessoa não deve
## sentir que trocou de programa ao apertar START. Até a build 117 ele
## tinha 160 px para caber acima da tarja zebrada de cima (y 100) e ficava
## miúdo; agora tem 290 px e é desenhado POR CIMA da tarja e do alto do
## painel de luta, entre "VOCÊ" e "ADVERSÁRIO", sem chegar nas barras de
## vida (y 178). Um retângulo com textura: não custa nada na Mali-450.
const LOGO_DO_ALTO_CENTRO = Vector2(540.0, 88.0)
const LOGO_DO_ALTO_LARGURA = 290.0
var _logo_do_alto := false

func _draw_logo_do_alto() -> void:
	if _logo_do_alto:
		ArcadeStage.imagem(self, ArcadeStage.LOGO, LOGO_DO_ALTO_CENTRO, LOGO_DO_ALTO_LARGURA)

## O QUADRO NA PAREDE: a arena 3D, a moldura e as barras de dano.
##
## Tudo o que vem do mundo 3D entra na tela por AQUI, numa chamada só, e
## é de propósito: se a imagem da arena pudesse ser desenhada de três
## lugares diferentes, um deles acabaria desenhando sem a moldura ou com
## as barras trocadas. Um caminho só, usado pelas duas telas do soco.
var _vida_fantasma = 1.0
## A arena foi desenhada neste quadro (ver `_draw`: as tarjas voltam por
## cima dos efeitos).
var _arena_no_quadro := false
## A altura do degradê escuro do rodapé, sobre o 3D (ver `_draw_arena`).
const RODAPE_ESCURO = 420.0

func _draw_arena() -> void:
	_arena_no_quadro = true
	# A imagem da arena é opaca e cobre a tela inteira: o fundo escuro por
	# baixo dela só é pintado quando ela não está no ar (era uma tela
	# inteira de pixels pintados à toa em todo quadro da luta).
	if arena != null and arena.ativa():
		ArenaQuadro.imagem(self, arena.get_texture(), 1.0, _tremor_da_arena(), zoom_impacto)
	else:
		ArenaQuadro.fundo(self)
	# O RODAPÉ ESCURECE para os textos grandes ("SOQUE AGORA!", o nível do
	# golpe) e a marca da casa, que agora ficam por cima do 3D: um
	# degradê de quatro pontos, uma chamada só.
	var topo_r = ArenaQuadro.TELA.end.y - RODAPE_ESCURO
	draw_polygon(PoolVector2Array([
		Vector2(0.0, topo_r), Vector2(TELA.x, topo_r), Vector2(TELA.x, TELA.y), Vector2(0.0, TELA.y)
	]), PoolColorArray([
		Color(0.03, 0.01, 0.08, 0.0), Color(0.03, 0.01, 0.08, 0.0),
		Color(0.03, 0.01, 0.08, 0.86), Color(0.03, 0.01, 0.08, 0.86)
	]))
	# A MOLDURA (as tarjas zebradas) é desenhada uma vez só, no fim do
	# quadro, por cima de tudo (ver `_draw`). Ela acende com o golpe:
	# `clarao` já é o clarão do impacto caindo de 1 a 0.
	var dano = arena.dano() if arena != null else 0.0
	# A VIDA NO LUGAR DAS COLUNAS. A barra real cai na hora; o rastro
	# branco desce devagar atrás dela, mostrando o tamanho do estrago.
	var vida_real = 1.0 - clamp(dano, 0.0, 1.0)
	if vida_real > _vida_fantasma:
		_vida_fantasma = vida_real
	_vida_fantasma = move_toward(_vida_fantasma, vida_real, get_process_delta_time() * 0.45)
	# A PLAQUETA DE CIMA DIZ O QUE AS BARRAS MEDEM. Duas colunas
	# coloridas sem legenda são bonitas e mudas: quem está na frente da
	# máquina não tem como saber se aquilo é tempo, força ou vida.
	# NA LONA, A PERCENTAGEM NÃO É MAIS A NOTÍCIA. Um nível alto derruba
	# por si, sem encher o medidor — e ler "CAMBALEANDO 61%" ao lado de um
	# corpo deitado no chão é a plaqueta discordando da imagem.
	var estado = ArenaFrases.de_dano(dano)
	if arena != null and arena.na_lona():
		estado = "NA LONA"
	# O PAINEL DE LUTA DENTRO DO QUADRO: faixa escura no alto, a vida do
	# JOGADOR à esquerda (o tempo dele — ver `vida_jogador`) e a do
	# ADVERSÁRIO à direita, espelhada, de frente uma para a outra.
	var alto = ArenaQuadro.FAIXA_DO_ALTO
	draw_rect(alto, Color(0.02, 0.0, 0.06, 0.55))
	draw_rect(Rect2(alto.position.x, alto.end.y, alto.size.x, 18.0), Color(0.02, 0.0, 0.06, 0.25))
	if vida_jogador > _vida_jogador_fantasma:
		_vida_jogador_fantasma = vida_jogador
	_vida_jogador_fantasma = move_toward(_vida_jogador_fantasma, vida_jogador, get_process_delta_time() * 0.45)
	var eu = "VOCÊ" if not _jogador_nocauteado else "VOCÊ  •  NOCAUTEADO"
	ArenaQuadro.vida(self, fonte, vida_jogador, _vida_jogador_fantasma, animation_time, eu,
		ArenaQuadro.VIDA_JOGADOR, false, Color("3ec8ff"))
	ArenaQuadro.vida(self, fonte, vida_real, _vida_fantasma, animation_time, "ADVERSÁRIO  •  %s" % estado,
		ArenaQuadro.VIDA, true)
	# o round no meio, entre as duas barras
	_texto_cabendo("R%d" % int(min(socos.size() + 1, SOCOS_POR_RODADA)), 214.0, 36, Paleta.AMBAR, 64.0, 508.0)

## A TELA QUE ESPERA O SOCO.
##
## Não há saco desenhado, não há barra de tempo e — desde a escala de
## quatro dígitos — não há mais CÍRCULO DE PLACAR aqui. O círculo é o
## objeto que revela a nota; mostrá-lo antes do golpe, mesmo vazio,
## promete um número que ainda não existe e ensina a pessoa a olhar para
## o lugar errado justamente quando ela deveria estar olhando para o saco
## de verdade.
##
## O que fica é um ALVO: anéis concêntricos respirando no ponto onde o
## soco aterrissa, com o farol mandando anéis para fora. Chamada, e não
## instrumento.
func _draw_espera_do_soco() -> void:
	var entrada = 1.0
	var saida = 1.0
	if _troca >= 0.0:
		saida = clamp(_troca / TROCA_SAIDA, 0.0, 1.0)
		entrada = clamp((_troca - TROCA_ENTRADA_ATRASO) / (TROCA_DURACAO - TROCA_ENTRADA_ATRASO), 0.0, 1.0)
	var chega = ease(entrada, 0.4)
	# (O FAROL — os anéis saindo de trás do quadro — não é mais desenhado:
	# com a arena na tela inteira ele ficaria todo escondido atrás dela,
	# pintando pixels que ninguém vê.)
	_draw_arena()
	if saida < 1.0:
		_draw_troca_saindo(saida)
	# Tudo o que é desta tela entra pela direita, junto, num gesto só.
	var base_x = (1.0 - chega) * TELA.x
	Compat.transformar(self, Vector2(base_x, 0.0), 0.0, Vector2.ONE)
	# O ROUND, na barra de baixo da moldura. É a única informação que
	# cabe ali e a única que a pessoa quer no instante anterior ao soco.
	var piscada = 0.78 + 0.22 * sin(animation_time * 4.4)
	var chamada = "SOQUE AGORA!" if socos.empty() else "AGORA O SEGUNDO!"
	var fraco = animation_time < _fraco_ate
	if _jogador_nocauteado:
		_texto_arcade("VOCÊ CAIU!", 1738.0, 88, Paleta.VERMELHO, LARGURA_UTIL)
		_rotulo("A VIDA ACABOU  •  ELE NÃO ESPEROU", 1790.0, Color.white)
	elif fraco:
		var tremor = sin(animation_time * 60.0) * 6.0 * clamp(_fraco_ate - animation_time - 1.4, 0.0, 1.0)
		Compat.transformar(self, Vector2(base_x + tremor, 0.0), 0.0, Vector2.ONE)
		_texto_arcade("MAIS FORTE!", 1738.0, 88, Paleta.AMBAR, LARGURA_UTIL)
		Compat.transformar(self, Vector2(base_x, 0.0), 0.0, Vector2.ONE)
		_rotulo("ESSE NÃO PONTUOU  •  BATA DE NOVO", 1790.0, Color.white)
	else:
		_texto_arcade(chamada, 1738.0, 84, Compat.cor(Color.white, piscada), LARGURA_UTIL)
	# A PROVOCAÇÃO DA ARENA. Ela não repete a instrução de cima: a
	# instrução diz o que fazer, esta diz por que vale a pena. É a voz do
	# jogo, e é o que um cartaz de console antigo teria aqui.
	if not _jogador_nocauteado:
		# UMA linha embaixo da chamada, e não três: a instrução "acerte o
		# alvo" e o recorde da casa saíram (o recorde mora na abertura).
		_texto_cabendo(
			ArenaFrases.de_espera(socos.size() + int(plays)), 1800.0, 36,
			Paleta.AMBAR, LARGURA_UTIL
		)
	Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
	# Os dois socos ficam à vista DURANTE a espera: é enquanto se prepara
	# para bater que saber o que o primeiro valeu muda alguma coisa. Na
	# MESMA altura do resultado: na troca eles não se mexem.
	_draw_cartoes_dos_socos(ArenaQuadro.PAINEIS_Y, false)

	# O RELÓGIO SÓ APARECE NO FIM, e vem acompanhado da promessa.
	#
	# Nos primeiros setenta e cinco segundos não há relógio nenhum: a
	# máquina espera calada, que é o que se pediu. Só quando ela vai mesmo
	# desistir é que avisa — e avisa dizendo que a ficha volta, senão o
	# aviso vira ameaça.
	if espera_left <= GameDef.AVISO_DE_VOLTA:
		var segundos = int(max(0, int(ceil(espera_left))))
		_apoio("VOLTANDO EM %02d  •  O CRÉDITO É DEVOLVIDO" % segundos, 1908.0, Color.white)

## O FAROL E O ALVO: anéis saindo do ponto do soco, em batidas.
##
## Três anéis defasados, sempre no mesmo compasso, e o alvo respirando no
## meio. Tudo se move para FORA — na direção de quem está olhando,
## chamando o punho. Anéis entrando leriam como contagem regressiva, que
## é exatamente o que esta tela deixou de ter.
func _draw_farol(cor: Color, forca := 1.0) -> void:
	if forca <= 0.01:
		return
	var centro = ALVO_DO_SOCO
	var compasso = 1.15
	# OS ANÉIS SAEM DE TRÁS DO QUADRO.
	#
	# Na versão original eles nasciam pequenos, no meio do alvo desenhado.
	# Aqui o meio é ocupado pela arena, e um anel cruzando a imagem do
	# lutador leria como falha de desenho. Começando FORA da moldura eles
	# viram o que sempre quiseram ser: luz escapando por trás do quadro.
	var lote := Lote.new()
	for i in range(3):
		var fase = fmod(animation_time / compasso + float(i) / 3.0, 1.0)
		var raio = lerp(470.0, 760.0, ease(fase, 0.45))
		lote.anel(centro, raio, Compat.cor(cor, (1.0 - fase) * 0.50 * forca), 10.0)
	lote.descarregar(self)
	# (Os CANTOS DE MIRA em volta da moldura saíram na build 204: com a
	# arena de ponta a ponta eles sobravam como pedaços amarelos soltos
	# acima e abaixo da tarja zebrada, parecendo a faixa fora do lugar.)

## A SAÍDA DO PRIMEIRO SOCO na troca: a plaqueta encolhe no próprio
## centro e o veredito escorrega para a esquerda. `s` vai de 0 a 1.
func _draw_troca_saindo(s: float) -> void:
	var vai = ease(s, 2.2)
	var k = 1.0 - vai
	if k > 0.01:
		var c = MEDIDOR_CENTRO
		Compat.transformar(self, c * (1.0 - k), 0.0, Vector2(k, k))
		_medidor_do_impacto(_troca_progresso, _troca_cor, MEDIDOR_PRONTO, _troca_placar.lstrip("0") if _troca_placar.lstrip("0") != "" else "0",
			1.0, 0.0, "PONTOS CONFIRMADOS")
	if not _troca_nome.empty():
		Compat.transformar(self, Vector2(-vai * TELA.x, 0.0), 0.0, Vector2.ONE)
		var topo_f = VEREDITO_TOPO
		var base_f = VEREDITO_BASE
		draw_colored_polygon(PoolVector2Array([
			Vector2(0.0, topo_f + 18.0), Vector2(TELA.x, topo_f - 18.0),
			Vector2(TELA.x, base_f - 18.0), Vector2(0.0, base_f + 18.0),
		]), Compat.cor("0c0615", 0.80))
		Lote.traco(self, Vector2(0.0, topo_f + 18.0), Vector2(TELA.x, topo_f - 18.0), Compat.cor(_troca_cor, 0.9), 3.0)
		Lote.traco(self, Vector2(0.0, base_f + 18.0), Vector2(TELA.x, base_f - 18.0), Compat.cor(_troca_cor, 0.9), 3.0)
		# Na MESMA altura do veredito (`_draw_score_hero`): em 1490 o nome
		# saía por trás dos cartões dos socos durante a troca.
		_texto_arcade(_troca_nome, 1740.0, 78, _troca_cor, LARGURA_UTIL)
		if not _troca_frase.empty():
			_texto_cabendo(_troca_frase, 1800.0, 40, Paleta.AMBAR, LARGURA_UTIL)
	Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)

## A ABERTURA GIRA EM TRÊS CAPÍTULOS.
##
## Uma máquina de fliperama parada não fica repetindo o mesmo cartaz: ela
## conta o jogo em partes, e é o rodízio que segura quem passa no
## corredor por tempo suficiente para decidir jogar. A marca, os melhores
## da casa e como jogar — e, FIXOS nos três, o convite e os créditos,
## porque um botão que muda de lugar a cada oito segundos é um botão que
## ninguém acha.
const ABERTURA_CAPITULOS = 3
const ABERTURA_DURACAO = 8.0

## O LAÇO DE ATRAÇÃO: a apresentação volta sozinha.
##
## Uma máquina de salão passa a maior parte da noite sem ninguém na
## frente, e o que ela mostra nessas horas é o que trás gente. O rodízio
## de capítulos (marca, recordes, como jogar) prende quem já parou; quem
## está passando a dez metros só olha se alguma coisa MEXER — e a cut
## scene do soco é o que a máquina tem de mais chamativo.
##
## Um minuto e vinte é o intervalo: curto o bastante para pegar quem
## passa duas vezes pelo corredor, longo o bastante para os três
## capítulos rodarem inteiros antes de a entrada recomeçar.
const ATRACAO_INTERVALO = 80.0

func _laco_de_atracao(delta: float) -> void:
	# Só na tela de espera, e nunca com a Central aberta: reiniciar a
	# entrada por baixo do técnico que está configurando é o tipo de
	# surpresa que faz ele perder o que estava fazendo.
	if state != GameDef.State.IDLE or intro_active or central_aberta or calib_ativo:
		atracao_relogio = 0.0
		return
	atracao_relogio += delta
	if atracao_relogio < ATRACAO_INTERVALO:
		return
	atracao_relogio = 0.0
	# A ENTRADA DE NOVO, do primeiro quadro: o selo da casa, os facões de
	# luz, o soco chegando de lado e a montagem do letreiro.
	intro_active = true
	intro_time = 0.0
	abertura_chegada = 1.0
	fx.limpar()
	sons.music(-18.0)

func _titulo_da_abertura_visivel() -> bool:
	return state == GameDef.State.IDLE and not intro_active \
		and int(state_time / ABERTURA_DURACAO) % ABERTURA_CAPITULOS == 0 \
		and not central_aberta and not calib_ativo and transicao < 0.0

## O MOTOR NÃO VAI ANDAR — E A ABERTURA DIZ ISSO GRANDE (build 112).
##
## Qualquer motivo grave do diagnóstico (motor desligado na Central,
## Arduino sem conexão, firmware antigo, placa que não responde ao motor)
## vira um painel vermelho na tela da ficha, com o motivo e o que fazer —
## para ninguém achar que "só o sensor funciona" sem saber por quê. Espera
## a máquina terminar de ligar e o motivo durar alguns segundos.
var _motor_grave_desde := -1.0

func _aviso_do_firmware_antigo() -> void:
	var diag = _diagnostico_do_motor()
	if not bool(diag[3]) or animation_time < 20.0:
		_motor_grave_desde = -1.0
		return
	if _motor_grave_desde < 0.0:
		_motor_grave_desde = animation_time
	if animation_time - _motor_grave_desde < 6.0:
		return
	var caixa = Rect2(60.0, 1236.0, 960.0, 250.0)
	var pisca = 0.75 + 0.25 * sin(animation_time * 4.0)
	_cartao(caixa, Color("2a0610"), Compat.cor(Paleta.VERMELHO, pisca), 1.0, 5.0)
	var titulo = "MOTOR DO SACO: " + str(diag[0])
	_texto(titulo, caixa.position.y + 64.0, _tamanho_que_cabe(titulo, 36, caixa.size.x - 40.0), Paleta.VERMELHO, Compat.CENTRO, caixa.position.x, caixa.size.x)
	_texto("O SACO NÃO VAI DESCER NEM SUBIR", caixa.position.y + 120.0, 34, Paleta.CREME, Compat.CENTRO, caixa.position.x, caixa.size.x)
	var dica = str(diag[2])
	_texto(dica, caixa.position.y + 172.0, _tamanho_que_cabe(dica, 24, caixa.size.x - 40.0), Paleta.AMBAR, Compat.CENTRO, caixa.position.x, caixa.size.x)
	_texto("Central (segure OK), aba SACO: diagnóstico completo e o TESTE do motor", caixa.position.y + 214.0, 22, Paleta.TINTA_LEVE, Compat.CENTRO, caixa.position.x, caixa.size.x)

func _draw_show_idle() -> void:
	var chegada = ease(abertura_chegada, 0.4)
	_marca_da_casa(80.0, MARCA_ALTURA, chegada)
	var capitulo = int(state_time / ABERTURA_DURACAO) % ABERTURA_CAPITULOS
	# Cada capítulo entra com o seu próprio esmaecer; sem isso só o
	# primeiro teria entrada e os outros dariam um salto seco.
	var entrada = ease(clamp(fmod(state_time, ABERTURA_DURACAO) / 0.5, 0.0, 1.0), 0.35)
	match capitulo:
		1:
			_pagina_recordes(entrada)
		2:
			_pagina_como_jogar(entrada)
		_:
			_capitulo_da_marca(entrada)
	_pontos_do_capitulo(capitulo, chegada)
	_aviso_do_firmware_antigo()
	var pulse = 0.8 + 0.2 * sin(animation_time * 2.6)
	# A MÁQUINA NÃO CONVIDA PARA O QUE ELA NÃO PODE FAZER.
	#
	# Enquanto o Arduino não responde, "PRESSIONE START" é
	# uma promessa que a máquina vai negar no toque seguinte — e quem
	# está na frente dela conclui que o botão quebrou. O convite só
	# aparece quando a rodada pode mesmo começar; até lá, o mesmo cartão
	# diz o que está faltando, com o anel girando para provar que a
	# máquina está trabalhando nisso e não travada.
	var liberado = rodada_liberada()
	# O START NO ESTILO DO PAINEL DE LUTA: placa inclinada com aro de ouro,
	# acesa em magenta e respirando — a coisa mais visível da tela.
	var botao = Rect2(150, 1552, 780, 124)
	if liberado:
		var chama = 0.55 + 0.45 * (0.5 + 0.5 * sin(animation_time * 3.2))
		_placa_arcade(botao, Paleta.ROSA, chegada, chama)
		_texto_arcade("PRESSIONE START", 1640.0, 62, Compat.cor(Color.white, chegada), botao.size.x - 60.0, botao.position.x + 30.0)
	else:
		_placa_arcade(botao, Paleta.CIANO, chegada, 0.0)
	if not liberado:
		_texto("PREPARANDO O JOGO", 1608.0, 34, Compat.cor(Paleta.CIANO, chegada))
		_texto(motivo_da_recusa(), 1652.0, 18, Compat.cor(Color.white, 0.85 * chegada))
		_carregando(Vector2(880.0, 1616.0), 22.0, Paleta.CIANO)
	# O LUGAR DO CRÉDITO PISCA quando alguém aperta START sem saldo.
	var cor_credito = Compat.cor(Paleta.CIANO, chegada)
	if aviso_de_credito >= 0.0:
		var bate = 0.5 + 0.5 * sin(aviso_de_credito * 16.0)
		cor_credito = Compat.cor(Paleta.VERMELHO.linear_interpolate(Paleta.AMBAR, bate), chegada)
		_cartao(
			Rect2(300, 1700, 480, 62), Compat.cor(Paleta.VERMELHO, 0.20 * bate),
			Compat.cor(Paleta.AMBAR, bate), chegada, 3.0
		)
	_draw_placa_de_creditos(cor_credito, chegada)
	_draw_moedas()
	# SE A ABERTURA ANTERIOR TRAVOU, a tela diz onde (por 2 minutos). É o
	# que permite corrigir sem cabo nem computador: basta uma foto.
	# (O "a última abertura parou em…" saiu da tela do jogador: ele fica
	# gravado na caixa-preta e aparece na Central.)

## A PLACA DE CRÉDITOS. Era uma linha amarela miúda solta sobre a faixa
## vermelha do rodapé — cor quente em cima de cor quente, e pequena: de
## longe virava um borrão. Agora é uma placa escura com a ficha desenhada,
## o rótulo em branco e o número grande na letra do placar.
func _draw_placa_de_creditos(cor: Color, alpha: float) -> void:
	var caixa = Rect2(330.0, 1690.0, 420.0, 76.0)
	# O BATE DA FICHA: a placa pula, acende em ouro e o número estufa.
	var bate = 0.0
	if _placa_bateu >= 0.0:
		bate = exp(-_placa_bateu * 5.0)
		caixa = caixa.grow(10.0 * bate * abs(cos(_placa_bateu * 22.0)))
		cor = cor.linear_interpolate(Paleta.AMBAR, bate)
	_placa_arcade(caixa, Compat.cor(cor, 0.9), alpha, 0.5 * bate)
	var meio_y = caixa.position.y + caixa.size.y * 0.5
	if game_mode == "free":
		_letreiro_centrado("JOGO LIVRE", meio_y + 15.0, 40, Compat.cor(cor, alpha))
		return
	Icones.ficha(self, Vector2(caixa.position.x + 44.0, meio_y), 24.0, Compat.cor(Paleta.AMBAR, alpha))
	Compat.texto(self, fonte_texto, Vector2(caixa.position.x + 84.0, meio_y + 13.0), "CRÉDITOS", Compat.ESQUERDA, 200.0, _corpo(36), Compat.cor(Color.white, alpha))
	var numero = "%02d" % int(max(0, credits - _moedas_no_ar()))
	if bate > 0.01:
		# "+1" subindo da placa
		var sobe = 1.0 - bate
		_letreiro("+1", Vector2(caixa.end.x + 22.0, caixa.position.y + 52.0 - 60.0 * sobe), 48, Compat.cor(Paleta.AMBAR, bate * alpha), Compat.cor(Paleta.AMBAR, 0.3 * bate * alpha))
	Compat.contorno(self, fonte, Vector2(caixa.position.x, meio_y + 20.0), numero, Compat.DIREITA, caixa.size.x - 26.0, 52, 8, Compat.cor(Paleta.CONTORNO, alpha))
	Compat.texto(self, fonte, Vector2(caixa.position.x, meio_y + 20.0), numero, Compat.DIREITA, caixa.size.x - 26.0, 52, Compat.cor(cor, alpha))

func _capitulo_da_marca(alpha: float) -> void:
	var flutuar = smoothstep(0.5, 1.3, state_time)
	var centro = Vector2(540, 560 + sin(animation_time * 1.4) * 8 * flutuar)
	# O BRILHO ATRÁS DO ESCUDO CHEGA DEVAGAR. Ele nascia aceso no quadro
	# em que a entrada acabava — o logo parecia sumir e voltar com o efeito.
	var brilho = alpha * smoothstep(0.5, 1.9, state_time)
	_raios_do_escudo(centro, brilho)
	# O ESCUDO É UM NÓ COM SHADER (brilho varrendo, pulso): aqui só se diz
	# onde ele fica neste quadro. Ver `_posicionar_escudo`.
	_escudo_pedido = {"centro": centro, "largura": 924.0, "alpha": alpha,
		"quadro": Engine.get_idle_frames(), "vida": flutuar}
	# E JÁ NESTE QUADRO: esperar o próximo `_process` deixava um quadro
	# sem logo nenhum entre a entrada e a abertura (o "piscar").
	_posicionar_escudo()
	_faiscas_do_escudo(centro, brilho)
	ArcadeStage.titulo(self, alpha, animation_time)
	# O NOME É DESENHADO PELO NÓ DO SHADER, e não aqui. Ele continua no
	# mesmo lugar, no mesmo corpo e com a mesma entrada esmaecida — o que
	# muda é quem passa a tinta, porque só um nó pode carregar material.
	_nome_do_jogo(alpha)
	_texto("QUAL É A SUA FORÇA?", 1150.0, 32, Compat.cor(Color.white, alpha))
	_texto("RECORDE DA CASA", 1270.0, 24, Compat.cor(Color("b2a6d8"), alpha))
	_texto("%04d" % _melhor(), 1400.0, 98, Compat.cor(Paleta.AMBAR, alpha))

## ENTREGA O NOME AO NÓ QUE TEM O SHADER.
##
## O reflexo que corre dentro das letras precisa de um material, material
## é propriedade do nó, e o resto da tela é desenhado à mão num Control
## só — pôr o shader ali aplicaria o brilho ao fundo, aos cartões e ao
## placar. Então o nome mora num nó próprio, e esta função é a ponte:
## a tela continua mandando quando, onde e com que opacidade.
## Raios girando atrás do escudo, magenta e ciano, achatados como a estrela.
var _RAIOS_INDICES = PoolIntArray([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
	20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47])

func _raios_do_escudo(centro: Vector2, alpha: float) -> void:
	var giro = animation_time * 0.22
	var n = 16
	# Os dezesseis raios num desenho só (build 120): eram dezesseis
	# polígonos, cada um com a sua chamada.
	var pontos = PoolVector2Array()
	var cores = PoolColorArray()
	for i in n:
		var a0 = giro + float(i) * TAU / float(n)
		var a1 = a0 + TAU / float(n) * 0.5
		var r = 700.0
		var cor = Paleta.ROSA if i % 2 == 0 else Paleta.CIANO
		var pulso = 0.08 + 0.05 * sin(animation_time * 1.7 + float(i) * 0.8)
		var c = Compat.cor(cor, pulso * alpha)
		pontos.append_array(PoolVector2Array([
			centro,
			centro + Vector2(cos(a0), sin(a0) * 0.72) * r,
			centro + Vector2(cos(a1), sin(a1) * 0.72) * r,
		]))
		cores.append_array(PoolColorArray([c, c, c]))
	VisualServer.canvas_item_add_triangle_array(get_canvas_item(), _RAIOS_INDICES, pontos, cores)

## Brilhos nas pontas da estrela: acendem e apagam, cada um no seu tempo.
func _faiscas_do_escudo(centro: Vector2, alpha: float) -> void:
	# As cruzes num lote só e os miolos por textura (build 120).
	var inicios = PoolVector2Array()
	var fins = PoolVector2Array()
	var cores = PoolColorArray()
	var miolos = []
	for i in 7:
		var fase = fmod(animation_time * 0.9 + float(i) * 0.37, 1.0)
		var v = sin(fase * PI)
		if v < 0.05:
			continue
		var ang: float = float(i) * 2.39 + floor(animation_time * 0.9 + float(i) * 0.37) * 1.7
		var p = centro + Vector2(cos(ang) * 430.0, sin(ang) * 250.0)
		var t = 26.0 * v
		var cor = Color(1.0, 0.97, 0.88, v * alpha)
		inicios.append_array(PoolVector2Array([p - Vector2(t, 0), p - Vector2(0, t)]))
		fins.append_array(PoolVector2Array([p + Vector2(t, 0), p + Vector2(0, t)]))
		cores.append_array(PoolColorArray([cor, cor]))
		miolos.append([p, 4.0 * v, cor])
	if miolos.empty():
		return
	var lote = Lote.new()
	lote.segmentos(inicios, fins, Color.white, 3.0, cores)
	lote.descarregar(self)
	for m in miolos:
		Formas.disco(self, m[0], m[1], m[2])

## O nó do escudo (TextureRect com `escudo_vivo.shader`). Aparece só no
## quadro em que a abertura pediu, respira e balança de leve.
var _escudo: TextureRect = null
var _escudo_pedido = {}

func _montar_escudo() -> void:
	_escudo = TextureRect.new()
	_escudo.name = "EscudoVivo"
	_escudo.texture = ArcadeStage.LOGO
	_escudo.expand = true
	_escudo.stretch_mode = TextureRect.STRETCH_SCALE
	_escudo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/escudo_vivo.shader")
	_escudo.material = mat
	_escudo.visible = false
	add_child(_escudo)

func _posicionar_escudo() -> void:
	if _escudo == null:
		return
	var pedido_agora = not _escudo_pedido.empty() \
		and Engine.get_idle_frames() - int(_escudo_pedido["quadro"]) <= 2 \
		and transicao < 0.0 and not central_aberta and not intro_active
	_escudo.visible = pedido_agora
	if not pedido_agora:
		return
	var largura: float = _escudo_pedido["largura"]
	var altura = largura * float(ArcadeStage.LOGO.get_height()) / float(ArcadeStage.LOGO.get_width())
	# O balanço também entra aos poucos (a entrada pousa o logo PARADO).
	var vida: float = _escudo_pedido.get("vida", 1.0)
	var respira = 1.0 + 0.028 * sin(animation_time * 2.2) * vida
	_escudo.rect_size = Vector2(largura, altura)
	_escudo.rect_pivot_offset = _escudo.rect_size * 0.5
	_escudo.rect_position = (_escudo_pedido["centro"] as Vector2) - _escudo.rect_size * 0.5
	_escudo.rect_scale = Vector2(respira, respira)
	_escudo.rect_rotation = rad2deg(sin(animation_time * 0.8) * 0.022 * vida)
	_escudo.modulate = Color(1, 1, 1, float(_escudo_pedido["alpha"]))
	# Os relógios do shader, prontos e pequenos (meia precisão na Mali-450).
	var agora = Compat.agora()
	(_escudo.material as ShaderMaterial).set_shader_param("fases", Vector2(Compat.fracao(agora, 0.24), Compat.fase(agora, 2.6)))

func _nome_do_jogo(alpha: float) -> void:
	# O NÓ FICA ACIMA DO DESENHO PRINCIPAL — é o que faz o reflexo passar
	# por cima do letreiro em vez de ficar embaixo do fundo. O preço é
	# que a Central, a calibração e a cortina de transição, desenhadas
	# pelo nó de baixo, NÃO cobrem o nome: sem esta guarda, o
	# "PUNCH CHALLENGE" aparecia atravessado no meio da Central Técnica.
	if alpha <= 0.01 or central_aberta or calib_ativo or transicao >= 0.0:
		letreiro_do_nome.esconder()
		return
	# O NOME AGORA É IMAGEM (ver `ArcadeStage.titulo`): o nó do letreiro
	# fica sempre vazio.
	letreiro_do_nome.esconder()

## Quantos capítulos existem e em qual estamos. Sem isso o rodízio parece
## a tela trocando sozinha por defeito.
func _pontos_do_capitulo(capitulo: int, alpha := 1.0) -> void:
	var largura = float(ABERTURA_CAPITULOS) * 30.0
	for i in range(ABERTURA_CAPITULOS):
		var atual = i == capitulo
		var centro = Vector2(540.0 - largura * 0.5 + 15.0 + i * 30.0, 1500.0)
		var cor: Color = Paleta.AMBAR if atual else Color("50367d")
		Compat.circulo(self, centro, 8.0 if atual else 5.0, Compat.cor(cor, alpha), true, -1.0, true)

## A PLAQUETA DO PLACAR, montada a cavaleiro na borda de baixo da moldura.
## NO ALTO DA ARENA, logo abaixo das barras de vida, em cima da torcida:
## no meio do quadro ela cobria o corpo e o rosto do lutador.
const PLACA_DO_PLACAR := Rect2(300.0, 280.0, 480.0, 178.0)
## O centro do número dentro da plaqueta.
const CENTRO_DO_PLACAR := Vector2(540.0, 334.0)
## A faixa do veredito, abaixo do quadro.
const VEREDITO_TOPO := 1668.0
const VEREDITO_BASE := 1830.0
const PLACAR_NA_ARENA = 112

func _draw_score_hero() -> void:
	var measuring = state == GameDef.State.MEASURING
	# O ANEL MEDE A FORÇA, NÃO O RELÓGIO — e nesta versão ele deixou de
	# ser anel.
	#
	# O medalhão redondo de 326 px de raio ocupava exatamente o lugar que
	# a arena ocupa agora, e as duas coisas não cabem: ou se vê o número
	# ou se vê quem levou o soco. A leitura da força não se perdeu, ela
	# MUDOU DE OBJETO — quem conta agora são as barras de dano na lateral
	# (quanto o adversário aguentou) e o trilho dentro da plaqueta (quanto
	# este soco valeu na escala). Dois instrumentos honestos no lugar de
	# um redondo que disputava espaço com a cena.
	var progresso_contagem = clamp(result_time / GameDef.CONTAGEM_DURACAO, 0.0, 1.0)
	var progresso = 0.0 if measuring else clamp(displayed_score / float(GameDef.SCORE_MAX), 0.0, 1.0)
	var cor_final: Color = GameDef.classificar(result_score)["cor_faixa"] as Color
	# A cor também chega, em vez de saltar no último quadro: ciano de
	# leitura durante a análise, cor da faixa conforme o valor assenta.
	var cor = Paleta.CIANO.linear_interpolate(cor_final, progresso_contagem * 0.82)
	if verdict_time >= 0.0:
		cor = cor_final
	# (O CAMPO DE FORÇA — 36 raios em volta do placar — saiu na build 120:
	# desde a arena em tela cheia ele era desenhado POR BAIXO da imagem 3D,
	# que é opaca, e custava meio milissegundo por quadro sem aparecer.)
	# O anel enche numa curva de raiz: na escala reta até 9999 um soco
	# comum (800–2000) acendia só a pontinha e parecia fraco.
	progresso = sqrt(progresso)
	_draw_arena()
	# A SAÍDA DO PLACAR DO ÚLTIMO SOCO quando o mais forte é apresentado.
	if _revelando_o_mais_forte and _troca >= 0.0:
		var saida = clamp(_troca / TROCA_SAIDA, 0.0, 1.0)
		if saida < 1.0:
			_draw_troca_saindo(saida)

	# A plaqueta: metade sobre a moldura, metade fora. É o que a faz
	# parecer pregada no quadro em vez de flutuando embaixo dele.
	if _perdeu_sem_soco():
		# NOCAUTEADO SEM SOCAR: nada de placar "0000" (lia como um soco
		# fraco contado). O mostrador diz o que aconteceu.
		_medidor_do_impacto(0.0, Paleta.VERMELHO, MEDIDOR_PRONTO, "K.O.", 1.0, 0.0, "NENHUM SOCO CONTADO")
	else:
		# A CONTAGEM EM ESCALA: o número nasce pequeno e cresce junto com
		# o valor, e no fim dá um tranco para fora e volta — o "pá!" do
		# placar. A onda que sai do anel acompanha o tranco.
		var escala := 1.0
		var pop := 0.0
		if not measuring:
			escala = lerp(0.55, 1.0, ease(progresso_contagem, 0.6))
			if verdict_time >= 0.0 and verdict_time < MEDIDOR_POP_S:
				pop = sin(PI * verdict_time / MEDIDOR_POP_S)
				escala += 0.24 * pop
		var rotulo = "LENDO SENSOR" if measuring else ("PONTOS" if verdict_time >= 0.0 else "CONTANDO")
		if _revelando_o_mais_forte and not measuring:
			rotulo = "O MAIS FORTE" if verdict_time >= 0.0 else "SEU MELHOR SOCO"
		_medidor_do_impacto(progresso, cor, MEDIDOR_LENDO if measuring else MEDIDOR_PRONTO,
			"- - -" if measuring else "%d" % int(round(displayed_score)), escala, pop, rotulo)

	if verdict_time >= 0.0:
		# A FAIXA ESCURA DO VEREDITO. O nome do nível vem na cor do nível —
		# e os níveis altos são vermelhos, em cima do rodapé vermelho. A
		# faixa inclinada por trás dá contraste a qualquer cor, sem mudar
		# a identidade de nenhum nível.
		var abre_faixa = clamp(verdict_time / 0.25, 0.0, 1.0)
		var topo_f = VEREDITO_TOPO
		var base_f = VEREDITO_BASE
		draw_colored_polygon(PoolVector2Array([
			Vector2(0.0, topo_f + 18.0), Vector2(TELA.x, topo_f - 18.0),
			Vector2(TELA.x, base_f - 18.0), Vector2(0.0, base_f + 18.0),
		]), Compat.cor("0c0615", 0.80 * abre_faixa))
		Lote.traco(self, Vector2(0.0, topo_f + 18.0), Vector2(TELA.x, topo_f - 18.0), Compat.cor(cor, 0.9 * abre_faixa), 3.0)
		Lote.traco(self, Vector2(0.0, base_f + 18.0), Vector2(TELA.x, base_f - 18.0), Compat.cor(cor, 0.9 * abre_faixa), 3.0)
		# O NOME DO NÍVEL VEM ANTES DA COLOCAÇÃO. A pessoa quer saber o
		# que ela fez — "NOCAUTE" — e só depois onde isso a coloca. A
		# ordem inversa transformava o veredito numa tabela.
		if _jogador_nocauteado:
			_texto_arcade("VOCÊ PERDEU", 1740.0, 78, Paleta.VERMELHO, LARGURA_UTIL)
		else:
			_texto_arcade(ScoreTier.nome_de(result_score), 1740.0, 78, cor, LARGURA_UTIL)
		# E A FRASE VEM DEPOIS DO NOME. O nome é a nota; a frase é o
		# locutor. Sem ela o veredito volta a ser uma etiqueta — com ela
		# a máquina parece ter visto o soco acontecer.
		if not arena_frase.empty():
			_texto_cabendo(arena_frase, 1800.0, 40, Paleta.AMBAR, LARGURA_UTIL)
		# OS DOIS SOCOS CONTINUAM À VISTA NO RESULTADO, com o que deu a
		# nota marcado. MELHOR só existe quando há com quem comparar: no
		# resultado do primeiro soco ele é o melhor porque é o único.
		_draw_cartoes_dos_socos(ArenaQuadro.PAINEIS_Y, socos.size() >= SOCOS_POR_RODADA)
		if posicao_no_ranking > 0:
			_apoio("%dº LUGAR NO TOP 20" % posicao_no_ranking, 1878.0, Paleta.AMBAR)
		elif _rodada_terminou() and rodada_score < RankingStore.MINIMO:
			_apoio("O TOP 20 COMEÇA EM %d PONTOS" % RankingStore.MINIMO, 1878.0, Paleta.TINTA_FRACA)

## O MOSTRADOR DE IMPACTO: REDONDO, NO CANTO, CONTANDO EM ESCALA.
##
## A plaqueta retangular no alto da arena saiu. No lugar dela, um
## mostrador de vidro escuro à esquerda, sobre a torcida — o meio da tela
## é do lutador. Um arco de 270° fechado embaixo, com gomos que acendem
## até a força do soco, como o ponteiro de um medidor de verdade; o
## número no meio sobe de 0 até a nota CRESCENDO, e quando assenta dá um
## tranco para fora com uma onda saindo do anel.
const MEDIDOR_CENTRO := Vector2(196.0, 640.0)
const MEDIDOR_RAIO := 158.0
const MEDIDOR_INICIO := PI * 0.75
const MEDIDOR_VOLTA := PI * 1.5
const MEDIDOR_GOMOS := 40
const MEDIDOR_POP_S := 0.42
const MEDIDOR_CORPO := 86
enum { MEDIDOR_LENDO, MEDIDOR_PRONTO }

func _medidor_do_impacto(fracao: float, cor: Color, modo: int, numero: String,
		escala: float, pop: float, rotulo: String) -> void:
	var c = MEDIDOR_CENTRO
	var r = MEDIDOR_RAIO
	var lendo = modo == MEDIDOR_LENDO
	# Em degraus de 1/1024: o placar que já assentou não muda mais de um
	# quadro para o outro (a conta chega perto do fim aos pouquinhos), e os
	# lotes com nome não refazem nada.
	fracao = stepify(clamp(fracao, 0.0, 1.0), 1.0 / 1024.0)
	# O MOSTRADOR EM POUCOS LOTES (ver `Lote`): eram mais de 50 chamadas à
	# placa de vídeo — um círculo, um arco e QUARENTA linhas de gomo —,
	# justamente no instante do soco. Cada lote se lembra do quadro
	# anterior e refaz só o que mudou; por isso o que muda de jeito
	# diferente fica em lotes diferentes (build 116, para a TV Box): o vidro
	# só muda no tranco final, os gomos mudam a cada quadro, e os arcos que
	# giram lendo o sensor são desenhados parados e girados pela tela.
	# O VIDRO E OS ARCOS QUE GIRAM SÃO TEXTURAS (build 120, ver `Formas`):
	# o vidro mudava de cor a cada quadro da contagem e refazia centenas de
	# pontos; os arcos eram dois lotes com transformação.
	# o halo na cor do nível, maior no tranco
	Formas.disco(self, c, r + 30.0 + 14.0 * pop, Compat.cor(cor, 0.10 + 0.14 * pop))
	# o vidro escuro, com a luz da cor por dentro e um aro fino
	Formas.disco(self, c, r + 12.0, Compat.cor("0b0616", 0.90))
	Formas.disco(self, c, r - 34.0, Compat.cor(cor, 0.08 + 0.10 * fracao))
	Formas.peca(self, Formas.MEDIDOR_ARO, c, 1.0, Compat.cor(cor, 0.60))
	# os gomos do medidor (forma fixa, só as cores mudam: ver `_desenhar_gomos`)
	_desenhar_gomos(lendo, fracao, cor)
	var lote = Lote.new("medidor")
	# o arco contínuo da força por fora dos gomos, com a ponta brilhando
	if lendo:
		var giro = animation_time * 3.4
		Compat.transformar(self, c, giro, Vector2.ONE)
		Formas.peca(self, Formas.MEDIDOR_GIRO_FORA, Vector2.ZERO, 1.0, Paleta.CIANO)
		Compat.transformar(self, c, -giro * 0.7, Vector2.ONE)
		Formas.peca(self, Formas.MEDIDOR_GIRO_DENTRO, Vector2.ZERO, 1.0, Compat.cor(Paleta.CIANO, 0.5))
		Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
	elif fracao > 0.0:
		var fim = MEDIDOR_INICIO + MEDIDOR_VOLTA * fracao
		lote.arco(c, r + 2.0, MEDIDOR_INICIO, fim, Compat.cor(cor, 0.30), 12.0)
		lote.arco(c, r + 2.0, MEDIDOR_INICIO, fim, cor, 5.0)
		var ponta_xy = c + Vector2.RIGHT.rotated(fim) * (r + 2.0)
		lote.circulo(ponta_xy, 15.0, Compat.cor(cor, 0.35))
		lote.circulo(ponta_xy, 8.0, Color.white)
	# a onda que sai do anel no tranco final
	if pop > 0.0:
		lote.anel(c, r + 16.0 + 90.0 * (1.0 - pop * pop), Compat.cor(cor, 0.55 * pop), 2.0 + 6.0 * pop)
	lote.descarregar(self)
	# o número, em escala, centrado no mostrador
	var corpo = 112 if numero.length() <= 3 else (MEDIDOR_CORPO if numero.length() == 4 else int(MEDIDOR_CORPO * 4.0 / float(numero.length())))
	Compat.transformar(self, c, 0.0, Vector2(escala, escala))
	_placar(numero, Vector2(0.0, -6.0), Paleta.CIANO if lendo else Color.white, corpo)
	Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
	# o rótulo no vão de baixo do arco
	_texto(rotulo, c.y + r * 0.70, _tamanho_que_cabe(rotulo, 20, r * 1.3, fonte_texto), Compat.cor(cor.lightened(0.25), 0.95),
		Compat.CENTRO, c.x - r, r * 2.0)

## OS QUARENTA GOMOS DO MEDIDOR NUMA FORMA FIXA (build 116, para a TV Box).
## Cada gomo tem três pedaços — a base (15 px), o meio (até 19 px, aceso) e
## a ponta (até 25 px, a do fim da contagem) —, montados uma vez só. A
## cada quadro muda só a COR de cada pedaço (o apagado some): um vetor de
## cores e uma chamada à placa de vídeo, sem refazer um ponto nem um
## triângulo. Refazer os 40 gomos a cada quadro era o maior gasto do
## processador na luta.
const GOMO_PEDACOS = [[0.0, 15.0], [15.0, 19.0], [19.0, 25.0]]
var _gomos_forma = []
var _gomos_chave = []
var _gomos_cores = PoolColorArray()

func _desenhar_gomos(lendo: bool, fracao: float, cor: Color) -> void:
	if _gomos_forma.empty():
		var molde = Lote.new()
		for g in MEDIDOR_GOMOS:
			var dir: Vector2 = _direcoes_dos_gomos()[g]
			var base = MEDIDOR_CENTRO + dir * (MEDIDOR_RAIO - 26.0)
			for p in GOMO_PEDACOS:
				molde.linha(base + dir * float(p[0]), base + dir * float(p[1]), Color.white, 7.0)
		_gomos_forma = molde.forma_pronta()
	var varredura = fposmod(animation_time * 1.4, 1.0)
	var chave = [lendo, varredura if lendo else 0.0, fracao, cor]
	if chave != _gomos_chave:
		_gomos_chave = chave
		# O GOMO APAGADO É SEMPRE O MESMO: as 24 cores dele saem prontas e só
		# os acesos (uns dez) são montados (build 120) — eram 40 listas de 24
		# cores refeitas em todo quadro da leitura do sensor.
		_gomos_cores = PoolColorArray()
		for g in MEDIDOR_GOMOS:
			var f = (float(g) + 0.5) / float(MEDIDOR_GOMOS)
			if lendo:
				var atras = fposmod(varredura - f, 1.0)
				if atras < 0.22:
					_gomos_cores.append_array(_cores_do_gomo(Compat.cor(Paleta.CIANO, 0.95 - atras * 3.8), 1.0, 0.0))
				else:
					_gomos_cores.append_array(_GOMO_APAGADO)
			elif f <= fracao:
				# a ponta acesa é mais clara e mais comprida
				var p = clamp(1.0 - (fracao - f) * 9.0, 0.0, 1.0)
				_gomos_cores.append_array(_cores_do_gomo(cor.linear_interpolate(Color.white, 0.45 * p), 1.0, p))
			else:
				_gomos_cores.append_array(_GOMO_APAGADO)
	VisualServer.canvas_item_add_triangle_array(get_canvas_item(), _gomos_forma[1], _gomos_forma[0], _gomos_cores)

## As 24 cores de um gomo: três pedaços de oito pontos, cada um com borda
## lisa, cor, cor, borda lisa (ver `Lote`). `meio` e `ponta` acendem o
## segundo e o terceiro pedaço.
static func _cores_do_gomo(tinta: Color, meio: float, ponta: float) -> PoolColorArray:
	var t0 = Color(tinta.r, tinta.g, tinta.b, 0.0)
	var t1 = Color(tinta.r, tinta.g, tinta.b, tinta.a * meio)
	var t2 = Color(tinta.r, tinta.g, tinta.b, tinta.a * ponta)
	return PoolColorArray([t0, t0, tinta, tinta, tinta, tinta, t0, t0,
		t0, t0, t1, t1, t1, t1, t0, t0, t0, t0, t2, t2, t2, t2, t0, t0])

var _GOMO_APAGADO = _cores_do_gomo(Color("2a1b43"), 0.0, 0.0)

## A direção de cada gomo do medidor, calculada uma vez.
var _direcoes_gomos = PoolVector2Array()

func _direcoes_dos_gomos() -> PoolVector2Array:
	if _direcoes_gomos.empty():
		for g in MEDIDOR_GOMOS:
			var f = (float(g) + 0.5) / float(MEDIDOR_GOMOS)
			_direcoes_gomos.append(Vector2.RIGHT.rotated(MEDIDOR_INICIO + MEDIDOR_VOLTA * f))
	return _direcoes_gomos

## Barra segmentada de leitura instantânea. Segmentos são mais fáceis de
## comparar à distância que um retângulo contínuo e não criam partículas,
## shaders ou nós novos por quadro.
func _draw_barra_de_pontuacao(valor: float, contagem: float, cor: Color, medindo: bool) -> void:
	var trilho = Rect2(PLACA_DO_PLACAR.position.x + 40.0, PLACA_DO_PLACAR.position.y + 112.0,
		PLACA_DO_PLACAR.size.x - 80.0, 22.0)
	_cartao(trilho.grow(6.0), Color("0f0a18"), Compat.cor(cor, 0.34), 1.0, 2.0)
	var segmentos = 24
	var vao = 3.0
	var largura = (trilho.size.x - vao * float(segmentos - 1)) / float(segmentos)
	for i in range(segmentos):
		var caixa = Rect2(trilho.position.x + float(i) * (largura + vao), trilho.position.y, largura, trilho.size.y)
		var aceso = float(i + 1) / float(segmentos) <= valor
		var tinta = Color("271a3d")
		if medindo:
			var scanner = int(animation_time * 22.0) % segmentos
			var distancia = posmod(i - scanner, segmentos)
			if distancia <= 4:
				tinta = Compat.cor(Paleta.CIANO, 0.30 + (4.0 - float(distancia)) * 0.14)
		elif aceso:
			tinta = cor
		draw_rect(caixa, tinta)
	# Um cursor branco curto dá precisão ao ponto que ainda está subindo.
	if not medindo and valor > 0.0 and valor < 1.0:
		var cursor_x = trilho.position.x + trilho.size.x * valor
		draw_rect(Rect2(cursor_x - 2.0, trilho.position.y - 4.0, 4.0, trilho.size.y + 8.0), Color.white)
	var rotulo = "LENDO SENSOR" if medindo else ("PONTOS CONFIRMADOS" if verdict_time >= 0.0 else "ANALISANDO • %02d%%" % int(contagem * 100.0))
	_apoio(rotulo, PLACA_DO_PLACAR.end.y - 18.0, cor)

## O CARREGANDO: UM ANEL QUE GIRA E UMA FRASE DO QUE ESTÁ ACONTECENDO.
##
## Toda espera desta máquina era silenciosa. O diagnóstico da câmera podia
## consultar o Windows e a tela ficava idêntica à de antes de apertar; a
## câmera podia estar subindo enquanto a tela da pose já mostrava o boneco
## desenhado, como se não houvesse câmera nenhuma.
## Espera sem sinal é indistinguível de defeito — e quem está na frente
## do gabinete conclui, sempre, que apertou e não aconteceu nada.
##
## O anel não é enfeite: ele GIRA, e é o giro que prova que o programa
## está vivo. Uma barra parada em 40% diria menos do que este anel.
func _carregando(centro: Vector2, raio: float, cor: Color, texto := "") -> void:
	Traco.arco(self, centro, raio, Compat.cor(cor, 0.16), 5.0)
	var comeco = animation_time * 3.4
	Traco.setor(self, centro, raio, comeco, comeco + 1.5, cor, 5.0)
	# Um segundo arco, mais lento e no sentido contrário: com um só, em
	# giro constante, o olho perde a referência e o anel parece parado.
	Traco.setor(self, centro, raio * 0.62, -comeco * 0.7, -comeco * 0.7 + 0.9, Compat.cor(cor, 0.55), 4.0)
	if not texto.empty():
		_texto(texto, centro.y + raio + 40.0, 18, cor, Compat.CENTRO, centro.x - 300.0, 600.0)

## O PLACAR: QUATRO ALGARISMOS, E NADA DISPUTANDO COM ELES.
##
## Aqui havia um visor de sete segmentos desenhado traço a traço. A ideia
## era boa no papel — num fliperama o placar é um painel de LED atrás de
## um vidro, e o que denuncia isso é o segmento APAGADO atrás do número.
## Na tela ela não fecha: sete traços com catorze junções em bisel, mais
## os apagados por baixo, produzem uma grade, e a três metros a grade
## ganha do algarismo. Foram três desenhos diferentes e os três leram
## como grade.
##
## Então o placar é tipográfico, na letra do cartaz — a mesma do
## logotipo, a mesma do PUNCH CHALLENGE. Um número é uma forma que a
## pessoa reconhece antes de ler, e é isso que um placar precisa ser.
## O tratamento é o de fliperama, em quatro passadas:
##
##   1. um halo largo na cor da faixa, que é o vidro espalhando a luz;
##   2. um contorno grosso quase preto, que segura o número sobre o anel
##      aceso e sobre o clarão do soco;
##   3. uma cópia clara alguns pixels acima, que vira o brilho do topo;
##   4. o número.
##
## `tabular` importa: sem ele, cada algarismo tem a sua largura e o
## placar DANÇA de lado enquanto sobe de 0000 a 9999.
const PLACAR_CORPO = 190

## A chegada do cartão de um soco: quanto dura e de quanto abaixo ele sobe.
const CARTAO_CHEGADA_S = 0.5
const CARTAO_SOBE = 90.0
## No veredito, um cartão entra este tanto depois do anterior.
const CARTAO_CASCATA_S = 0.10

## Há quanto tempo o cartão `i` está chegando (negativo: ainda não entrou).
## No veredito os cartões nascem com ele, em cascata; na espera do segundo
## soco eles já estão lá (o do soco novo conta do soco).
func _idade_do_cartao(i: int, novo: bool) -> float:
	if verdict_time >= 0.0 and state != GameDef.State.ARMED:
		return verdict_time - CARTAO_CASCATA_S * float(i)
	return animation_time - ultimo_soco_em if novo else 1000.0

## OS DOIS SOCOS, LADO A LADO E CADA UM COM O SEU NÚMERO.
##
## Este é o pedido "dois socos apresentados individualmente", e ele é uma
## exigência de JOGO antes de ser de tela: entre o primeiro e o segundo
## golpe a pessoa precisa saber o que já fez para decidir como bater de
## novo. Um total sozinho não diz isso — some com a informação que a
## segunda tentativa existe para usar.
##
## Três estados por cartão, e os três se leem de longe:
##   • VAZIO   — ainda não aconteceu: contorno apagado e travessão.
##   • À ESPERA— é este que a máquina está esperando agora: borda âmbar
##               pulsando, no mesmo compasso do "SOQUE AGORA!".
##   • FEITO   — pontos em quatro dígitos e a velocidade crua embaixo.
##
## No resultado, o cartão que deu a nota da rodada ganha a cor do nível e
## a palavra MELHOR. É o que explica, sem texto de ajuda, por que a nota
## final é aquela.
func _draw_cartoes_dos_socos(y: float, marcar_melhor: bool) -> void:
	# 4.6 PRO: CARTÕES DE TRANSMISSÃO. Vidro escuro sobre a frente do
	# ringue, a pontuação grande, o nome do nível na cor dele e uma régua de
	# força — o que um placar de TV mostra, e nada que ninguém lê de longe.
	var altura = ArenaQuadro.PAINEIS_ALTURA
	var VAO = 18.0
	var largura = (ArenaQuadro.PAINEIS_LARGURA - VAO) * 0.5
	# Qual soco vale a nota da rodada: o primeiro dos empatados, para a
	# marca não pular de um cartão para o outro entre dois quadros.
	var melhor_i = -1
	var melhor_p = -1
	for i in socos.size():
		if int(socos[i]["pontos"]) > melhor_p:
			melhor_p = int(socos[i]["pontos"])
			melhor_i = i

	for i in SOCOS_POR_RODADA:
		var rect = Rect2(ArenaQuadro.PAINEIS_X + float(i) * (largura + VAO), y, largura, altura)
		var feito = i < socos.size()
		var esperando = (not feito) and i == socos.size() and state == GameDef.State.ARMED \
			and not _jogador_nocauteado
		var eh_melhor = marcar_melhor and feito and i == melhor_i
		var pontos = int(socos[i]["pontos"]) if feito else 0
		var cor_nivel: Color = GameDef.classificar(pontos)["cor_faixa"] if feito else Paleta.TINTA_LEVE

		var cor = Paleta.TINTA_LEVE
		if eh_melhor:
			cor = cor_nivel
		elif feito:
			cor = cor_nivel.linear_interpolate(Paleta.TINTA_FRACA, 0.35)
		elif esperando:
			cor = Paleta.AMBAR

		# A CHEGADA DO CARTÃO (build 122): o soco recém-chegado SOBE de baixo,
		# passa do ponto e assenta (batida), maior no começo, com um clarão
		# branco por cima e um halo na cor do nível se abrindo para fora. Até
		# a 121 ele só crescia 10 px no lugar — de longe, nem se via chegar.
		# NO RESULTADO os cartões só aparecem quando o veredito abre: é dali
		# que a chegada conta, em cascata (até a 121 ela contava do soco, e
		# acabava escondida, durante a contagem do placar).
		var crescer = 0.0
		var clarao = 0.0
		var halo = -1.0
		var novo = feito and i == _cartao_em_destaque()
		var idade = _idade_do_cartao(i, novo)
		if idade < 0.0:
			continue
		if idade < CARTAO_CHEGADA_S:
			var e = idade / CARTAO_CHEGADA_S
			rect.position.y += (1.0 - _passo_com_batida(e)) * CARTAO_SOBE
			if novo:
				crescer = (1.0 - e) * 18.0
				clarao = pow(1.0 - clamp(idade / 0.26, 0.0, 1.0), 2.0)
				halo = e
		var caixa = rect.grow(crescer)
		if halo >= 0.0:
			Formas.pilula_brilho(self, caixa.grow(12.0 + 46.0 * halo), Compat.cor(cor_nivel, 0.55 * (1.0 - halo)))
		var pulso = 1.0
		if esperando:
			pulso = 0.62 + 0.38 * sin(animation_time * 4.4)

		# O CARTÃO É UMA PÍLULA, e a pontuação mora num ANEL à esquerda: o
		# anel enche até a força do soco, na cor do nível. Nada de caixa.
		# A PÍLULA, O BRILHO, A BORDA E O ANEL SÃO TEXTURAS (build 120, ver
		# `Formas`): o cartão que pulsa refazia as cores de centenas de
		# pontos a cada quadro. Só os arcos do soco feito ainda são lote.
		var raio_cartao = caixa.size.y * 0.5
		if eh_melhor or esperando:
			Formas.pilula_brilho(self, caixa.grow(10.0), Compat.cor(cor, (0.22 if eh_melhor else 0.16) * pulso))
		Formas.pilula(self, caixa, Compat.cor("0b0616", 0.86))
		if clarao > 0.0:
			Formas.pilula(self, caixa, Color(1, 1, 1, 0.38 * clarao))
		Formas.pilula_borda(self, caixa, Compat.cor(cor, (0.95 if eh_melhor else 0.65) * pulso), eh_melhor)

		var anel_c = Vector2(caixa.position.x + raio_cartao, caixa.get_center().y)
		var anel_r = raio_cartao - 22.0
		Formas.peca_do_cartao(self, Formas.CARTAO_HALO, anel_c, anel_r, Compat.cor(cor, 0.10 if (feito or esperando) else 0.04))
		Formas.peca_do_cartao(self, Formas.CARTAO_TRILHO, anel_c, anel_r, Color("2a1b43"))
		var esq = anel_c.x + raio_cartao + 6.0
		var dentro = caixa.end.x - 30.0 - esq

		if feito:
			# A CONTAGEM DO CARTÃO: o soco que acabou de chegar sobe de 0
			# até os pontos dele, crescendo, enquanto o anel enche.
			var subida := 1.0
			if i == _cartao_em_destaque() and idade >= 0.0 and idade < 0.6:
				subida = 1.0 - pow(1.0 - idade / 0.6, 3.0)
			var fracao = sqrt(clamp(float(pontos) / float(GameDef.SCORE_MAX), 0.0, 1.0)) * subida
			var de = -PI * 0.5
			var lote = Lote.new("cartao_%d" % i)
			lote.arco(anel_c, anel_r, de, de + TAU * max(fracao, 0.001), Compat.cor(cor_nivel, 0.30), 15.0)
			lote.arco(anel_c, anel_r, de, de + TAU * max(fracao, 0.001), cor_nivel, 8.0)
			var ponta = anel_c + Vector2.RIGHT.rotated(de + TAU * fracao) * anel_r
			lote.circulo(ponta, 6.0, Color.white)
			lote.descarregar(self)
			var mostrado = int(round(float(pontos) * subida))
			var escala = lerp(0.6, 1.0, subida) + (0.18 * sin(PI * clamp((idade - 0.6) / 0.3, 0.0, 1.0)) if i == _cartao_em_destaque() else 0.0)
			var texto_n = "%d" % mostrado
			var corpo_n = 42 if texto_n.length() <= 3 else 34
			Compat.transformar(self, anel_c, 0.0, Vector2(escala, escala))
			_placar(texto_n, Vector2(0.0, -4.0), Color.white if not eh_melhor else cor_nivel.lightened(0.4), corpo_n)
			Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
			# à direita: SOCO n, o selo, o nível na cor dele e "PONTOS"
			_texto("SOCO %d" % (i + 1), caixa.position.y + 52.0, 26, Compat.cor(cor.lightened(0.25), 0.95),
				Compat.ESQUERDA, esq, dentro)
			var nivel = ScoreTier.nome_de(pontos)
			_texto(nivel, caixa.position.y + 104.0, _tamanho_que_cabe(nivel, 34, dentro, fonte_texto),
				Paleta.texto_sobre(Color("0b0616"), cor_nivel), Compat.ESQUERDA, esq, dentro)
			_texto("%d PONTOS" % pontos, caixa.position.y + 140.0, 20, Compat.cor(Paleta.TINTA_LEVE, 0.9),
				Compat.ESQUERDA, esq, dentro)
		elif esperando:
			# o anel gira chamando o soco e a luva pulsa no meio
			Compat.transformar(self, anel_c, animation_time * 3.0, Vector2.ONE)
			Formas.peca_do_cartao(self, Formas.CARTAO_GIRO, Vector2.ZERO, anel_r, Compat.cor(Paleta.AMBAR, pulso))
			Compat.transformar(self, Vector2.ZERO, 0.0, Vector2.ONE)
			Icones.luva(self, anel_c, 30.0 + 4.0 * pulso, Compat.cor(Paleta.AMBAR, pulso))
			_texto("SOCO %d" % (i + 1), caixa.position.y + 52.0, 26, Compat.cor(cor.lightened(0.25), 0.95),
				Compat.ESQUERDA, esq, dentro)
			_letreiro("SOQUE!", Vector2(esq, caixa.position.y + 128.0), 60, Compat.cor(Paleta.AMBAR, pulso), Compat.cor(Paleta.AMBAR, 0.25 * pulso))
		else:
			_placar("–", anel_c + Vector2(0.0, -4.0), Compat.cor(Paleta.TINTA_LEVE, 0.55), 40)
			_texto("SOCO %d" % (i + 1), caixa.position.y + 52.0, 26, Compat.cor(cor.lightened(0.25), 0.8),
				Compat.ESQUERDA, esq, dentro)
			_texto("ESPERA O SOCO %d" % i, caixa.position.y + 112.0, 20, Compat.cor(Paleta.TINTA_LEVE, 0.6),
				Compat.ESQUERDA, esq, dentro)
		if eh_melhor:
			var selo := "★ MELHOR"
			var largura_selo = float(Compat.medida(fonte_texto, selo, _corpo(20)).x) + 26.0
			var chip = Rect2(caixa.end.x - 34.0 - largura_selo, caixa.position.y + 24.0, largura_selo, 34.0)
			_placa(chip, 17.0, Compat.cor(Paleta.AMBAR, 0.95))
			_texto(selo, chip.position.y + 25.0, 20, Color("100818"), Compat.CENTRO, chip.position.x, chip.size.x)

## O PLACAR ACEITA UM CORPO DE LETRA porque agora há dois tamanhos: a
## plaqueta da arena (menor, porque a arena ficou com o meio da tela) e o
## corpo cheio de antes. Um número escrito duas vezes por dois códigos
## diferentes é como os dois deixam de ter o mesmo contorno.
func _placar(texto: String, centro: Vector2, cor: Color, corpo := PLACAR_CORPO) -> void:
	var medida = Compat.medida(fonte, texto, corpo)
	var pos = Vector2(centro.x - medida.x * 0.5, centro.y + corpo * 0.36)
	# Um halo, em vez de três atlas de contorno sobrepostos a cada número.
	Compat.contorno(self, fonte, pos, texto, Compat.ESQUERDA, -1, corpo, int(corpo * 0.25), Compat.cor(cor, 0.22))
	Compat.contorno(self, fonte, pos, texto, Compat.ESQUERDA, -1, corpo, int(corpo * 0.085), Compat.cor(Paleta.CONTORNO, 0.95))
	Compat.texto(self, fonte, pos - Vector2(0.0, corpo * 0.045), texto, Compat.ESQUERDA, -1, corpo, cor.lightened(0.5))
	Compat.texto(self, fonte, pos, texto, Compat.ESQUERDA, -1, corpo, cor)

func _cor_da_posicao(posicao: int) -> Color:
	match posicao:
		1:
			return Paleta.AMBAR
		2:
			return Color("8fa3bd")
		3:
			return Color("c1783a")
	return Paleta.CIANO

## A TABELA DE RECORDES, EM TRÊS ATOS.
##
##   1. O ANÚNCIO (só para quem entrou): o selo com a posição, sozinho.
##   2. A TABELA: as linhas entram em cascata curta, deslizando pouco e
##      sem quique — uma montagem rápida, e não vinte animações.
##   3. O DESTAQUE: a linha de quem jogou acende no próprio lugar (não
##      cai por cima das outras) e o confete começa, POR TRÁS dos cartões.
##
## Nada é desenhado por cima da tabela depois que ela aparece: os fogos
## do resultado param (ver `_manter_festa`) e o confete mora na camada
## de fundo dos efeitos.
## Build 110: linhas maiores (mais visíveis de longe) — 7 por vez.
const LINHA_ALTURA = 176.0
const LISTA_TOPO = 336.0
const LINHAS_VISIVEIS = 6
const LISTA_RECORTE_TOPO = 330.0
const LISTA_RECORTE_BASE = 1400.0
const LINHA_CASCATA = 0.05
## Build 122: cada linha chega da direita, de mais longe, passa do ponto e
## assenta (batida) — antes deslizava 36 px e só esmaecia.
const LINHA_ENTRADA = 0.34
const LINHA_DESLIZE = 160.0

const ATO_ANUNCIO = 1.70
const ATO_TABELA = 0.60
const ATO_ASSENTA = 0.35

func _tempo_do_ranking() -> float:
	if not ranking_announced or ranking_started_at < 0.0:
		return 0.0
	return max(0.0, verdict_time - ranking_started_at)

## Saída suave, sem passar do ponto: é o que tira o "tranco" das linhas.
static func _suave(t: float) -> float:
	var u = 1.0 - clamp(t, 0.0, 1.0)
	return 1.0 - u * u * u

func _draw_ranking_reveal() -> void:
	var t = _tempo_do_ranking()
	var entrou = posicao_no_ranking > 0
	var anuncio = ATO_ANUNCIO if entrou else 0.0
	if entrou and t < anuncio:
		_ranking_anuncio(t / anuncio)
		return

	var tabela = t - anuncio
	var destaque = clamp((tabela - ATO_TABELA) / ATO_ASSENTA, 0.0, 1.0)
	var celebracao = RankingCelebration.para(posicao_no_ranking)
	_ranking_cabecalho(entrou, celebracao, tabela)

	# A janela já chega rolada para a vizinhança da posição conquistada,
	# com a linha dela na quinta posição visível (do 1º ao 5º lugar a
	# tabela aparece desde o topo).
	var ocupadas = int(min(ranking.size(), RANKING_TAMANHO))
	var foco = int(clamp(posicao_no_ranking - 5, 0, int(max(ocupadas - LINHAS_VISIVEIS, 0))))
	var offset = float(foco) * LINHA_ALTURA
	for i in range(ocupadas):
		var y = LISTA_TOPO + float(i) * LINHA_ALTURA - offset
		if y < LISTA_RECORTE_TOPO or y + LINHA_ALTURA - 18.0 > LISTA_RECORTE_BASE:
			continue
		var atraso = float(i - foco) * LINHA_CASCATA
		var entrada = clamp((tabela - atraso) / LINHA_ENTRADA, 0.0, 1.0)
		if entrada <= 0.0:
			continue
		var do_jogador = posicao_no_ranking == i + 1
		_ranking_linha(i, y, entrada, do_jogador, destaque if do_jogador else 0.0)
	_ranking_rodape()

## O cabeçalho: título, faixa da colocação e o fio.
func _ranking_cabecalho(entrou: bool, celebracao: Dictionary, tabela: float) -> void:
	var chegada = _suave(tabela / 0.30)
	var a = chegada
	_texto_arcade("TOP 20", 206.0 - (1.0 - chegada) * 16.0, 104, Compat.cor(Paleta.CIANO, a), LARGURA_UTIL)
	draw_rect(Rect2(MARGEM + 40.0, 236.0, LARGURA_UTIL - 80.0, 3.0), Compat.cor(Paleta.CIANO, 0.5 * a))
	if not entrou:
		var recado = "TENTE SUPERAR ESSAS MARCAS"
		if rodada_score < RankingStore.MINIMO:
			recado = "SÓ ENTRA QUEM FAZ %d PONTOS OU MAIS" % RankingStore.MINIMO
		_texto_cabendo(recado, 296.0, 34, Compat.cor(Paleta.TINTA_FRACA, a), LARGURA_UTIL)
		return
	var cor: Color = celebracao.get("cor", Paleta.AMBAR)
	var faixa = Rect2(MARGEM + 150.0, 258.0, LARGURA_UTIL - 300.0, 56.0)
	_placa(faixa, 12.0, Compat.cor("10081e", 0.92 * a))
	draw_rect(faixa, Compat.cor(cor, 0.85 * a), false, 2.0)
	draw_rect(Rect2(faixa.position, Vector2(7.0, faixa.size.y)), Compat.cor(cor, a))
	_texto(
		str(celebracao.get("subtitulo", "%dº LUGAR" % posicao_no_ranking)),
		faixa.position.y + 38.0, 30, Compat.cor(cor, a),
		Compat.CENTRO, faixa.position.x, faixa.size.x
	)

## "23/09 • 14:32" a partir do `created_at` gravado (ISO do sistema).
static func _data_curta(iso: String) -> String:
	if iso.length() < 16 or iso[4] != "-":
		return ""
	return "%s/%s  •  %s" % [iso.substr(8, 2), iso.substr(5, 2), iso.substr(11, 5)]

## UMA LINHA DA TABELA. `entrada` (0–1) é a chegada dela; `destaque`
## (0–1) acende a linha de quem acabou de jogar.
##
## O texto de cada linha diz algo DE VERDADE sobre a marca: o nível
## alcançado (na cor do nível) e quando ela foi feita. "JOGADOR" em todas
## as linhas não dizia nada.
func _ranking_linha(i: int, y: float, entrada: float, e_do_jogador: bool, destaque := 0.0) -> void:
	var vazia = i >= ranking.size()
	var posicao = i + 1
	var cor = _cor_da_posicao(posicao)
	var passo = _passo_com_batida(entrada)
	var tinta = _suave(entrada * 1.4)
	var card = Rect2(78.0 + (1.0 - passo) * LINHA_DESLIZE, y, 924.0, LINHA_ALTURA - 16.0)

	if vazia:
		# Vaga sem ninguém não vira ladrilho: a tabela termina onde
		# terminam os nomes.
		return
		_placa(card, 10.0, Compat.cor("0f081a", tinta * 0.85))
		draw_rect(card, Compat.cor("291846", tinta * 0.8), false, 1.5)
		_texto("%02d" % posicao, y + 78.0, 44, Compat.cor(Paleta.TINTA_LEVE, tinta), Compat.CENTRO, card.position.x + 24.0, 104.0)
		_texto("VAGA ABERTA", y + 64.0, 26, Compat.cor(Paleta.TINTA_FRACA, tinta * 0.8), Compat.ESQUERDA, card.position.x + 232.0)
		return

	var alta = posicao <= 3
	var nota = RankingStore.score_at(ranking, i)
	var fundo = Color("251443") if alta else Color("170c29")
	if e_do_jogador:
		# A linha de quem jogou ACENDE no lugar: brilho que chega e fica
		# num tom quente, e um halo que só pulsa uma vez.
		fundo = fundo.linear_interpolate(Color("b2106c"), destaque)
		if destaque > 0.0 and destaque < 1.0:
			var halo = sin(destaque * PI)
			_placa(card.grow(6.0 + 10.0 * halo), 16.0, Compat.cor(Paleta.AMBAR, 0.16 * halo))
	_placa(card, 10.0, Compat.cor(fundo, tinta))
	var borda = 3.0 if alta or e_do_jogador else 1.5
	var borda_cor = Paleta.AMBAR if e_do_jogador and destaque > 0.0 else cor
	draw_rect(card, Compat.cor(borda_cor, tinta * (0.95 if alta or e_do_jogador else 0.45)), false, borda)
	draw_rect(Rect2(card.position, Vector2(8.0, card.size.y)), Compat.cor(cor, tinta))

	# A ficha do número: no pódio é a medalha cheia; abaixo, neutra.
	var ficha = Rect2(card.position.x + 20.0, y + 20.0, 120.0, 120.0)
	_placa(ficha, 10.0, Compat.cor(cor, tinta) if alta else Compat.cor("0c0517", tinta * 0.92))
	if not alta:
		draw_rect(ficha, Compat.cor(cor, tinta * 0.35), false, 1.5)
	_texto(
		"%02d" % posicao, ficha.position.y + 80.0, 56,
		Compat.cor(Color("0f071e") if alta else cor, tinta),
		Compat.CENTRO, ficha.position.x, ficha.size.x
	)
	# A FOTO GRANDE: 140 px, para reconhecer quem está na tabela.
	_draw_player_photo(Rect2(card.position + Vector2(154.0, 10.0), Vector2(140.0, 140.0)), str(ranking[i].get("photo_path", "")), tinta)

	var x_texto = card.position.x + 314.0
	var nivel = ScoreTier.nome_de(nota)
	var cor_nivel = Paleta.texto_sobre(fundo, ScoreTier.cor_de(nota))
	if e_do_jogador:
		_texto("VOCÊ", y + 68.0, 46, Compat.cor(Paleta.CREME, tinta), Compat.ESQUERDA, x_texto, 300.0)
		_texto(nivel, y + 116.0, 28, Compat.cor(cor_nivel, tinta), Compat.ESQUERDA, x_texto, 300.0)
	else:
		_texto(nivel, y + 70.0, _tamanho_que_cabe(nivel, 36, 300.0), Compat.cor(cor_nivel, tinta), Compat.ESQUERDA, x_texto, 300.0)
		var quando = _data_curta(str(ranking[i].get("created_at", "")))
		if not quando.empty():
			_texto(quando, y + 116.0, 26, Compat.cor(Paleta.TINTA_LEVE, tinta), Compat.ESQUERDA, x_texto, 300.0)
	_texto(
		"%04d" % nota, y + 108.0, 84 if (alta or e_do_jogador) else 74,
		Compat.cor(Paleta.TINTA, tinta), Compat.DIREITA,
		card.position.x, card.size.x - 32.0
	)

## O rodapé: a nota da rodada e o convite para jogar de novo.
func _ranking_rodape() -> void:
	if _perdeu_sem_soco():
		# Nocauteado sem ter socado: não houve soco para mostrar.
		_rotulo("VOCÊ FOI NOCAUTEADO", 1456.0, Paleta.TINTA_FRACA)
		_texto_arcade("K.O.", 1570.0, 100, Paleta.VERMELHO, LARGURA_UTIL)
	else:
		_rotulo("SEU SOCO MAIS FORTE" if socos.size() > 1 else "SEU SOCO", 1456.0, Paleta.TINTA_FRACA)
		_texto_arcade("%04d" % rodada_score, 1570.0, 100, ScoreTier.cor_de(rodada_score), LARGURA_UTIL)
	_rotulo("START • JOGAR NOVAMENTE", 1720.0, Paleta.AMBAR)
	_marca_lateral(1760.0, 1.0, MARCA_ALTURA)

## Chegada com batida (passa do ponto e volta). Só o selo do anúncio usa.
func _passo_com_batida(t: float) -> float:
	if t >= 1.0:
		return 1.0
	var p = t - 1.0
	return p * p * ((1.6 + 1.0) * p + 1.6) + 1.0

## ATO 1 — O ANÚNCIO: o selo com o número da posição, sozinho na tela.
func _ranking_anuncio(t: float) -> void:
	var centro = Vector2(540.0, 810.0)
	var celebracao = RankingCelebration.para(posicao_no_ranking)
	var abre = clamp(t * 3.0, 0.0, 1.0)
	# O SELO DESPENCA: nasce grande e bate no lugar, como um carimbo.
	var escala = lerp(2.4, 1.0, _suave(abre)) * (1.0 + 0.08 * sin(clamp((t * 3.0 - 1.0) * 3.0, 0.0, 1.0) * PI))
	var cor_do_anuncio: Color = celebracao.get("cor", Paleta.AMBAR)
	# O clarão da batida e as duas ondas de choque saindo do selo.
	var batida = clamp(t * 3.0 - 1.0, 0.0, 1.0)
	if batida > 0.0:
		draw_rect(Rect2(Vector2.ZERO, TELA), Compat.cor(Color.white, 0.55 * (1.0 - batida) * (1.0 - batida)))
		for onda in range(2):
			var o = clamp(batida * 1.3 - float(onda) * 0.25, 0.0, 1.0)
			if o > 0.0 and o < 1.0:
				var r_onda = lerp(280.0, 900.0, _suave(o))
				Traco.arco(self, centro, r_onda, Compat.cor(cor_do_anuncio, 0.7 * (1.0 - o)), lerp(26.0, 4.0, o))
	# O leque de luz girando atrás, longo e alternado.
	var feixes = 24
	for f in range(feixes):
		var ang_f = float(f) * TAU / float(feixes) - animation_time * 0.5
		var comprimento = lerp(0.0, 900.0, _suave(abre)) * (1.0 if f % 2 == 0 else 0.6)
		if comprimento < 4.0:
			continue  # raio sem comprimento é um triângulo achatado
		var ponta = centro + polar2cartesian(1.0, ang_f) * comprimento
		var lado_f = polar2cartesian(1.0, ang_f + PI * 0.5) * 34.0 * (1.0 if f % 2 == 0 else 0.5)
		draw_colored_polygon(PoolVector2Array([centro, ponta + lado_f, ponta - lado_f]), Compat.cor(cor_do_anuncio, 0.10 * abre))
	var raio = float(celebracao.get("raio_selo", 280.0)) * escala
	var cor_selo: Color = celebracao.get("cor", Paleta.AMBAR)

	var quantidade_raios = int(celebracao.get("raios", 12))
	for i in range(quantidade_raios):
		var ang = float(i) * TAU / float(quantidade_raios) + animation_time * 0.35
		var perto = raio * 1.12
		Lote.traco(self, centro + polar2cartesian(1.0, ang) * perto, centro + polar2cartesian(1.0, ang) * (perto + lerp(30.0, 150.0, abre)), Compat.cor(cor_selo, 0.26 * abre), 6.0 if posicao_no_ranking <= 3 else 4.0)
	Compat.circulo(self, centro, raio, Compat.cor(Paleta.VERMELHO, 0.92), true, -1.0, true)
	Traco.arco(self, centro, raio, cor_selo, 10.0 if posicao_no_ranking == 1 else 7.0)
	for anel in range(int(celebracao.get("aneis", 1))):
		Traco.arco(self, centro, raio * (0.86 - float(anel) * 0.075), Compat.cor(Paleta.CREME, 0.40 - float(anel) * 0.09), 3.0)
	if posicao_no_ranking == 1:
		Icones.cinturao(self, centro + Vector2(0.0, -raio * 0.57), raio * 0.23, cor_selo)
	else:
		Icones.trofeu(self, centro + Vector2(0.0, -raio * 0.57), raio * 0.16, cor_selo)
	# Todos os textos usam uma caixa centrada no próprio selo. Antes a
	# caixa começava em x=230 e terminava fora da tela; por isso palavras
	# escapavam do círculo e a composição parecia desmontada.
	var texto_largura = raio * 1.52
	var texto_x = centro.x - texto_largura * 0.5
	_texto_arcade(str(celebracao.get("titulo", "VOCÊ ENTROU")), centro.y - raio * 0.20, 62, Paleta.CREME, texto_largura, texto_x)
	# O número ocupa o centro óptico e não a borda inferior.
	_texto_arcade("%dº" % posicao_no_ranking, centro.y + raio * 0.25, 126, Paleta.CREME, texto_largura, texto_x)
	_texto_arcade(str(celebracao.get("subtitulo", "NO TOP 20")), centro.y + raio * 0.56, 43, cor_selo, texto_largura, texto_x)

# ---------------------------------------------------------------- central
const CENTRAL_FUNDO = Color("1c0f31")

func _draw_central() -> void:
	var caixa = Rect2(40, 96, 1000, 1790)
	_placa(caixa, 22.0, Paleta.CARTAO_BORDA)
	_placa(caixa.grow(-5.0), 19.0, CENTRAL_FUNDO)
	# A AUDITORIA COMEÇA AQUI, e não antes.
	#
	# Tudo o que foi desenhado até esta linha está ATRÁS de um painel
	# opaco — o letreiro da abertura, o placar, o ringue. Contar aquilo
	# como "texto que tapa outro texto" seria acusar a tela de um defeito
	# que ninguém vê: o painel já cobriu. A auditoria mede o que está por
	# cima dele, que é o que o operador lê.
	if auditoria_de_layout:
		auditoria.clear()
		_auditando_o_miolo = true

	# ---- O MIOLO, deslocado pela rolagem.
	#
	# O Godot não recorta o que um `_draw` desenha, então a página inteira
	# é desenhada e as duas faixas — cabeçalho e rodapé — são REPINTADAS
	# por cima logo depois. O efeito é o de uma janela com rolagem, sem
	# precisar de um Viewport só para isso.
	central_fundo = 0.0
	Compat.transformar(self, _deslocamento - Vector2(0.0, central_rolagem), 0.0, Vector2.ONE)
	match central_pagina:
		1:
			_central_golpe()
		2:
			_central_camera()
		3:
			_central_dados()
		4:
			_central_maquina()
		_:
			_central_operacao()
	Compat.transformar(self, _deslocamento, 0.0, Vector2.ONE)
	_auditando_o_miolo = false

	# ---- As faixas paradas, cobrindo o que a página passou por baixo.
	draw_rect(Rect2(45, 101, 990, CENTRAL_TOPO - 101.0), CENTRAL_FUNDO)
	draw_rect(Rect2(45, CENTRAL_BASE, 990, 1881.0 - CENTRAL_BASE), CENTRAL_FUNDO)
	_letreiro("CENTRAL TÉCNICA", Vector2(110.0, 204.0), 44, Paleta.CREME)
	# A VERSÃO À VISTA: é o primeiro número a conferir quando algo não bate
	# com o que foi prometido — foto da Central já diz qual APK está rodando.
	_texto("VERSÃO %d" % Versao.NUMERO, 240.0, 20, Paleta.AMBAR, Compat.DIREITA, 110.0, 860.0)
	_texto("Configuração, diagnóstico e calibração", 240.0, 18, Paleta.TINTA_FRACA, Compat.ESQUERDA, 110.0)
	_botao(BOTOES_SIMPLES["fechar"], "×", false, Paleta.VERMELHO, 32)
	_abas_da_central()
	_barra_de_rolagem()

	var restaurando = _confirmando("padroes")
	_botao(
		BOTOES_SIMPLES["padroes"],
		"APERTE DE NOVO  •  %d" % int(max(1.0, ceil(confirm_until - animation_time))) if restaurando else "RESTAURAR PADRÕES",
		restaurando, Paleta.AMBAR, 19
	)
	_botao(BOTOES_SIMPLES["salvar"], "SALVAR E FECHAR", true, Paleta.VERDE, 21)
	_texto(
		"Controle remoto: setas escolhem  •  OK aperta  •  Voltar fecha",
		1872.0, 14, Paleta.TINTA_LEVE
	)
	_draw_foco_da_central()

## A BARRA DE ROLAGEM, à direita do miolo.
##
## Ela não é enfeite: sem ela ninguém sabe que a página continua abaixo
## do que está à vista, e a informação que sobrou embaixo é exatamente a
## que faz falta — o diagnóstico da câmera, o saldo, as ações do
## firmware. Some sozinha quando a página cabe inteira.
func _barra_de_rolagem() -> void:
	var maxima = _rolagem_maxima()
	if maxima <= 1.0:
		return
	var trilho = Rect2(1014, CENTRAL_TOPO + 6.0, 8, CENTRAL_JANELA - 12.0)
	draw_rect(trilho, Compat.cor(Paleta.CREME, 0.10))
	var proporcao = CENTRAL_JANELA / (CENTRAL_JANELA + maxima)
	var altura = max(60.0, trilho.size.y * proporcao)
	var topo = trilho.position.y + (trilho.size.y - altura) * (central_rolagem / maxima)
	draw_rect(Rect2(trilho.position.x, topo, trilho.size.x, altura), Compat.cor(Paleta.AMBAR, 0.85))

func _abas_da_central() -> void:
	for i in range(PAGINAS.size()):
		var r = Rect2(
			ABA_RECT.position + Vector2(float(i) * ABA_LARGURA, 0.0),
			Vector2(ABA_LARGURA - 6.0, ABA_RECT.size.y)
		)
		var atual = i == central_pagina
		_cartao(r, Paleta.AMBAR if atual else Color("21123b"), Paleta.CARTAO_BORDA, 1.0, 2.0)
		# `_texto_cabendo`, e não `_texto`: com cinco abas em 920 px o
		# rótulo mais longo não cabe em corpo 20, e letra transbordando
		# a aba ao lado é exatamente o que esta revisão foi caçar.
		_texto_cabendo(
			str(PAGINAS[i]), r.position.y + 40.0, 20,
			Color("1c0f31") if atual else Paleta.TINTA_FRACA,
			r.size.x - 16.0, r.position.x + 8.0
		)

# ---------------------------------------------------------- OPERAÇÃO
func _central_operacao() -> void:
	_secao(Rect2(80, 350, 920, 138), "MODO DE OPERAÇÃO", Paleta.ROSA)
	_botao(BOTOES_SIMPLES["modo_livre"], "LIVRE", game_mode == "free", Paleta.CIANO, 22)
	_botao(BOTOES_SIMPLES["modo_ficha"], "1 FICHA", game_mode == "credit", Paleta.ROSA, 22)

	# ---- os dois botões físicos do gabinete
	_secao(Rect2(80, 504, 920, 400), "BOTÕES DO GABINETE (ZERO DELAY)", Paleta.CIANO)
	_texto(
		"A placa aparece como controle USB e o índice muda de porta para porta. Mapeie aqui.",
		578.0, 15, Paleta.TINTA_FRACA
	)
	_botao(
		BOTOES_SIMPLES["mapear_start"],
		"AGUARDANDO START" if mapeando == "start" else "MAPEAR START",
		mapeando == "start", Paleta.VERDE, 19
	)
	_botao(
		BOTOES_SIMPLES["mapear_credito"],
		"AGUARDANDO CRÉDITO" if mapeando == "credito" else "MAPEAR CRÉDITO",
		mapeando == "credito", Paleta.AMBAR, 19
	)
	_ficha_do_botao(botao_start, "START", Rect2(110, 706, 400, 150), contador_start)
	_ficha_do_botao(botao_credito, "CRÉDITO", Rect2(570, 706, 400, 150), contador_credito)

	_secao(Rect2(80, 920, 920, 225), "PERSONAGEM DA ARENA", Paleta.VERDE)
	var avancado = arena != null and arena.modelo_avancado()
	_texto(
		"LUTADOR HD • NOVE POSES" if avancado else "FALTAM POSES NA FOLHA",
		1000.0, 24, Paleta.VERDE if avancado else Paleta.AMBAR
	)
	_texto(
		"Pronto para o salão" if avancado else "Confira assets/personagem/sprites",
		1045.0, 17, Paleta.CREME
	)
	_texto(
		"Nove ilustrações e o movimento por cima delas — sem modelo 3D para faltar.",
		1086.0, 14, Paleta.TINTA_FRACA
	)

	_secao(Rect2(80, 1170, 920, 130), "SALDO", Paleta.AMBAR)
	_texto(
		"Créditos %02d  •  partidas contadas %d  •  modo %s" % [
			credits, plays, "livre" if game_mode == "free" else "1 ficha"
		],
		1244.0, 20, Paleta.CREME
	)
	_central_ranking_operacao()
	_central_inicio_da_tv()

## O RANKING NA OPERAÇÃO (build 135): quantos estão na lista, a melhor
## marca e o ZERAR RANKING. Pede confirmação (clicar de novo em até 4 s) e
## leva junto as fotos, como o "RANKING + FOTOS" da página DADOS.
##
## A CONFIRMAÇÃO APARECE NO PRÓPRIO BOTÃO (build 136). O aviso da tela
## (`_show_notice`) não desenha mais nada, então o primeiro aperto não
## mudava nada à vista e parecia que o botão não funcionava. Agora ele
## acende e conta "APERTE DE NOVO • 4, 3, 2, 1"; zerado, a linha de cima
## diz "RANKING ZERADO" por alguns segundos.
var _ranking_zerado_em = -100.0

## Uma confirmação pendente desta ação, ainda dentro do prazo?
func _confirmando(acao: String) -> bool:
	return confirm_action == acao and animation_time <= confirm_until

func _central_ranking_operacao() -> void:
	var y = RANKING_OP_Y
	_secao(Rect2(80, y, 920, RANKING_OP_H), "RANKING", Paleta.VERMELHO)
	var confirmando = _confirmando("ranking")
	var resumo = "LISTA VAZIA"
	var cor_resumo = Paleta.CREME
	if ranking.size() > 0:
		resumo = "%d NA LISTA  •  MELHOR %d" % [ranking.size(), _melhor()]
	elif animation_time - _ranking_zerado_em < 5.0:
		resumo = "RANKING ZERADO"
		cor_resumo = Paleta.VERDE
	_texto_cabendo(resumo, y + 100.0, 20, cor_resumo, 420.0, 110.0)
	var linha = "zerar pede confirmação e apaga as fotos"
	var cor_linha = Paleta.TINTA_FRACA
	if faxina.rodando:
		linha = "apagando as fotos…"
		cor_linha = Paleta.AMBAR
	elif confirmando:
		linha = "aperte de novo para apagar o ranking"
		cor_linha = Paleta.AMBAR
	elif SettingsStore.recuperou():
		# BUILD 137: o arquivo principal chegou estragado (energia cortada
		# no meio de uma gravação) e o ranking voltou de uma das cópias.
		linha = "ranking e ajustes recuperados da cópia de segurança"
		cor_linha = Paleta.VERDE
	_texto_cabendo(linha, y + 140.0, 15, cor_linha, 420.0, 110.0)
	var rotulo = "ZERAR RANKING"
	if faxina.rodando:
		rotulo = "APAGANDO…"
	elif confirmando:
		rotulo = "APERTE DE NOVO  •  %d" % int(max(1.0, ceil(confirm_until - animation_time)))
	_botao(BOTOES_SIMPLES["zerar_ranking_op"], rotulo, confirmando, Paleta.VERMELHO, 19, faxina.rodando)

## ABRIR O JOGO AO LIGAR A TV (build 133, o padrão do Strike Kids 8.8): o
## jogo não é mais a tela inicial da TV. O botão da esquerda só existe no
## Android 10+ ("sobrepor a outros apps"); o da direita sai para a tela da
## própria TV.
func _central_inicio_da_tv() -> void:
	var y = INICIO_TV_Y
	_secao(Rect2(80, y, 920, 340), "ABRIR O JOGO AO LIGAR A TV", Paleta.VERDE)
	var largura = 840.0
	var x = 120.0
	var linhas = [
		"Ao ligar, o Android abre o jogo sozinho (tenta de novo até 25 s). O AUTO START também pode.",
		"Arduino: na 1ª vez marque USAR POR PADRÃO e OK — vale depois de desligar.",
		"Voltando da espera (controle remoto), o jogo reinicia sozinho.",
	]
	if _inicio_estado == "":
		_texto("SÓ NA TV BOX (ANDROID)", y + 92.0, 24, Paleta.TINTA_FRACA)
	elif _inicio_estado == "sim":
		_texto("SIM — AO LIGAR, O SUPER BOXING ABRE SOZINHO", y + 92.0, 24, Paleta.VERDE)
	else:
		_texto("FALTA: PERMITIR \"SOBREPOR A OUTROS APPS\"", y + 92.0, 24, Paleta.AMBAR)
		linhas[2] = "Android 10+: OK em PERMITIR, ligue SUPER BOXING e volte (sem isso, só o AUTO START abre)."
		if _inicio_passo == "":
			linhas[2] = "Esta TV não abriu a página: use o AUTO START (Launch on Boot) para abrir o jogo."
	for i in range(linhas.size()):
		if linhas[i] != "":
			_texto_cabendo(linhas[i], y + 138.0 + 34.0 * float(i), 15, Paleta.CREME, largura, x)
	_botao(
		BOTOES_SIMPLES["inicio_tv"], "JÁ ABRE SOZINHO" if _inicio_estado != "sobrepor" else "PERMITIR ABRIR SOZINHO",
		_inicio_estado == "sim", Paleta.VERDE, 18, _inicio_estado == ""
	)
	_botao(BOTOES_SIMPLES["sair_tv"], "SAIR PARA A TELA DA TV", false, Paleta.CIANO, 18, _inicio_estado == "")
	_texto_cabendo(
		"HOME no controle também vai para a tela da TV. Para voltar: abra o SUPER BOXING.",
		y + 318.0, 14, Paleta.TINTA_FRACA, largura, x
	)

## A ficha de um botão mapeado: qual controle, qual índice, e um contador
## que sobe a cada aperto. O contador é o que prova que o mapeamento
## pegou — sem ele, o técnico aperta o botão e não sabe se o problema é a
## placa, o índice ou o jogo.
func _ficha_do_botao(mapa: Dictionary, titulo: String, rect: Rect2, contador: int) -> void:
	_cartao(rect, Color("170c29"), Paleta.CARTAO_BORDA, 1.0, 2.0)
	_texto(titulo, rect.position.y + 34.0, 20, Paleta.CREME, Compat.CENTRO, rect.position.x, rect.size.x)
	var indice = int(mapa.get("index", -1))
	_texto(
		"BOTÃO %d" % indice if indice >= 0 else "NÃO MAPEADO",
		rect.position.y + 68.0, 18,
		Paleta.AMBAR if indice >= 0 else Paleta.VERMELHO,
		Compat.CENTRO, rect.position.x, rect.size.x
	)
	var nome = str(mapa.get("nome", ""))
	_texto(
		nome if not nome.empty() else "controle não identificado",
		rect.position.y + 98.0, 14, Paleta.TINTA_LEVE,
		Compat.CENTRO, rect.position.x + 8.0, rect.size.x - 16.0
	)
	_texto(
		"apertado %d ×" % contador, rect.position.y + 128.0, 16, Paleta.VERDE,
		Compat.CENTRO, rect.position.x, rect.size.x
	)

# ------------------------------------------------------------- GOLPE
func _central_golpe() -> void:
	# AS TRÊS ÂNCORAS, NA MESMA UNIDADE E NA MESMA CAIXA.
	#
	# Piso, soco médio e teto são a régua inteira, em m/s. Quem regula lê
	# os três de uma vez e sabe o que a máquina vai pagar — era isso que
	# faltava enquanto a dificuldade era um expoente adimensional numa
	# caixa ao lado, que só dizia alguma coisa a quem já sabia a conta.
	# Ver `ScoreCurve`.
	_secao(Rect2(80, 350, 920, 452), "A RÉGUA DO SOCO", Paleta.CIANO)
	_stepper("vmin", "%.1f m/s" % hit_min_speed, "MÍNIMA  =  0000 PONTOS", Paleta.CIANO)
	_stepper("vmax", "%.1f m/s" % hit_max_speed, "MÁXIMA  =  9999 PONTOS", Paleta.CIANO)
	_stepper(
		"referencia", "%.1f m/s" % _referencia_efetiva(),
		"SOCO MÉDIO = %04d  •  %s" % [
			ScoreCurve.PONTOS_DE_REFERENCIA,
			ScoreCurve.difficulty_name(hit_min_speed, hit_max_speed, score_ref_speed),
		],
		Paleta.AMBAR
	)
	_stepper(
		"curva", "%.2f ×" % score_contraste,
		"CONTRASTE — não mexe nas âncoras", Paleta.ROXO
	)
	# A ZONA MORTA SAIU DESTA PÁGINA, e não é economia de espaço.
	#
	# Ela era um segundo jeito de dizer a mesma coisa que a VELOCIDADE
	# MÍNIMA já diz: "abaixo disto não pontua". Uma em fração da faixa, a
	# outra em m/s, cada uma com o seu passo, as duas somando. Dois
	# controles para uma ideia só é como eles acabam discordando — e quem
	# regula não tinha como saber qual dos dois estava recusando o golpe
	# fraco que ele acabou de dar.
	#
	# O ajuste continua existindo no arquivo de configuração e continua
	# sendo respeitado pela curva, para não mudar de comportamento numa
	# máquina que já tinha um valor gravado. O que saiu foi a segunda
	# maneira de mexer nele.

	# A LEITURA AO VIVO — E POR QUE ELA FALTAVA TANTO.
	#
	# A tela nunca mostrou a velocidade. Quando a régua está errada para
	# o gabinete, o sintoma é "todo mundo tira mil pontos" e não há como
	# descobrir por quê: a nota baixa parece dificuldade, não escala
	# errada. Com o número em m/s ao lado da nota, uma batida responde a
	# pergunta inteira — e os três botões abaixo consertam na mesma hora.
	_leitura_do_ultimo_soco(666.0)
	_botao(BOTOES_SIMPLES["usar_min"], "É O MÍNIMO", false, Paleta.CIANO, 17)
	_botao(BOTOES_SIMPLES["usar_ref"], "É O SOCO MÉDIO", false, Paleta.AMBAR, 17)
	_botao(BOTOES_SIMPLES["usar_max"], "É O MÁXIMO", false, Paleta.VERMELHO, 17)
	_texto(
		"bata uma vez e toque no que aquele soco deve valer — a régua se ajusta na hora",
		790.0, 15, Paleta.TINTA_FRACA
	)

	# ------------------------------------------------- aprende sozinha
	_secao(Rect2(80, 826, 920, 190), "A RÉGUA APRENDE SOZINHA", Paleta.VERDE)
	_botao(
		BOTOES_SIMPLES["auto_escala"],
		"APRENDIZADO: LIGADO" if auto_escala.ligada else "APRENDIZADO: DESLIGADO",
		auto_escala.ligada, Paleta.VERDE, 18
	)
	_botao(BOTOES_SIMPLES["esquecer_escala"], "ESQUECER E RECOMEÇAR", false, Paleta.ROXO, 18)
	var memoria = auto_escala.quantos()
	var estado = "aprendendo — %d socos na memória (precisa de %d)" % [
		memoria, AutoEscala.MINIMO_PARA_VALER
	]
	if not auto_escala.ligada:
		estado = "desligado — a régua fica exatamente onde você deixou"
	elif auto_escala.pronta():
		estado = "ativo — %d socos na memória, ajustando aos poucos" % memoria
	_texto(estado, 968.0, 16, Paleta.CREME if auto_escala.pronta() else Paleta.TINTA_FRACA)
	var destino = auto_escala.alvo()
	if destino.empty():
		_texto(
			"só os 30%% mais fortes passam de %d pontos, em qualquer gabinete" % (
				ScoreCurve.PONTOS_DE_REFERENCIA
			),
			1004.0, 14, Paleta.TINTA_LEVE
		)
	else:
		_texto(
			"indo para  %.2f  /  %.2f  /  %.2f m/s   (mínimo / médio / máximo)" % [
				float(destino["vmin"]), float(destino["vref"]), float(destino["vmax"])
			],
			1004.0, 14, Paleta.CIANO
		)

	_secao(Rect2(80, 1042, 920, 240), "OS OITO NÍVEIS (0000 – 9999)", Paleta.AMBAR)
	# A régua engordou e a legenda desceu: com a letra no corpo novo, o
	# nome do nível dentro da faixa e a legenda logo abaixo escreviam um
	# por cima do outro.
	_regua_dos_niveis(Rect2(110, 1092, 860, 46))
	_texto(
		"As faixas são fixas. Quem decide quanta gente chega a cada uma é o soco médio.",
		1166.0, 15, Paleta.TINTA_FRACA
	)
	_curva_desenhada(Rect2(110, 1180, 860, 56))
	_botao(BOTOES_SIMPLES["calibrar"], "ASSISTENTE DE CALIBRAÇÃO", false, Paleta.VERDE, 20)

	_secao(Rect2(80, 1380, 920, 330), "SENSOR ÓPTICO DE FENDA (LM393)", Paleta.ROXO)
	_seletor_porta_refinado()
	var nome_polaridade: String = str({"A":"AUTO", "H":"ALTO", "L":"BAIXO"}.get(sensor_eixo, "AUTO"))
	_botao(BOTOES_SIMPLES["eixo"], "SINAL  %s" % nome_polaridade, false, Paleta.ROXO, 20)
	_texto("POLARIDADE DO BLOQUEIO", 1562.0, 15, Paleta.TINTA_FRACA, Compat.CENTRO, BOTOES_SIMPLES["eixo"].position.x, BOTOES_SIMPLES["eixo"].size.x)
	_stepper("raio", "%.0f mm" % (sensor_raio * 1000.0), "LARGURA DA PALHETA", Paleta.CIANO)
	# O PULSO MÍNIMO PERDEU O − E O +, E ISSO É O CONSERTO.
	#
	# Ele é um teto de velocidade escrito ao contrário: aumentá-lo
	# ESTREITA o que a máquina aceita. Foi por ser um passo como os
	# outros que uma calibração conseguiu gravar gravidades num campo de
	# milissegundos e a máquina passou a recusar justamente os socos
	# fortes, em silêncio. Agora é leitura — sai da palheta e do teto
	# calibrado — e ao lado vem a única frase que o torna conferível a
	# olho: até que velocidade esta montagem enxerga, e se a régua cabe
	# dentro disso.
	var janela = ArduinoProtocol.janela_medivel(sensor_raio, sensor_pulso_ms)
	# OS DOIS SUBIRAM VINTE PIXELS. A legenda "LARGURA DA PALHETA" e a
	# frase que confere a janela do sensor estavam na mesma faixa de
	# altura, uma centrada na coluna da esquerda e a outra na largura
	# inteira: elas se cruzavam no meio. Subindo o par de visores, a
	# frase ganha a linha inteira para ela.
	var caixa_pulso = Rect2(570, 1566, 400, LADO_BOTAO)
	_cartao(caixa_pulso, Color("120920"), Paleta.CARTAO_BORDA, 1.0, 1.5)
	_texto(
		"%.2f ms" % sensor_pulso_ms, caixa_pulso.position.y + 42.0, 26, Paleta.CIANO,
		Compat.CENTRO, caixa_pulso.position.x, caixa_pulso.size.x
	)
	_texto(
		"PULSO MÍNIMO — CALCULADO", caixa_pulso.end.y + 20.0, 15, Paleta.TINTA_FRACA,
		Compat.CENTRO, caixa_pulso.position.x, caixa_pulso.size.x
	)
	_texto(
		"o sensor mede de %.2f a %.1f m/s  •  a régua vai até %.1f" % [
			janela.x, janela.y, hit_max_speed
		],
		1700.0, 15,
		Paleta.VERMELHO if janela.y < hit_max_speed else Paleta.TINTA_LEVE,
		Compat.CENTRO, 120.0, 840.0
	)

	_secao(Rect2(80, 1734, 920, 124), "AÇÕES NO FIRMWARE", Paleta.VERDE)
	_botao(BOTOES_SIMPLES["enviar_config"], "ENVIAR CONFIG", false, Paleta.VERDE, 19)
	_botao(BOTOES_SIMPLES["testar"], "TESTAR SENSOR", false, Paleta.AMBAR, 19)

	_texto(
		telemetria if telemetria != "" else "sem telemetria ainda",
		1890.0, 15, Paleta.TINTA_FRACA, Compat.ESQUERDA, 120.0, 860.0
	)
	if not saturacao_recente.empty():
		_texto(
			"SATURAÇÃO DO SENSOR: %s" % saturacao_recente,
			1922.0, 15, Paleta.VERMELHO, Compat.ESQUERDA, 120.0, 860.0
		)

## A ÚLTIMA BATIDA, EM VELOCIDADE E EM PONTOS, LADO A LADO.
##
## Duas informações e uma conclusão. A velocidade diz o que o sensor
## entregou; a nota diz o que a régua fez com ela; e a barra embaixo
## mostra ONDE aquele soco caiu dentro da régua. Quando todo mundo tira
## mil pontos, a barra fica colada na esquerda — e aí a resposta deixa de
## ser "o pessoal bate fraco" e passa a ser "o máximo da régua está longe
## demais do que esta máquina mede", que é o que de fato acontecia.
func _leitura_do_ultimo_soco(y: float) -> void:
	var caixa = Rect2(110, y - 26.0, 860, 62)
	_cartao(caixa, Color("0d0617"), Paleta.CARTAO_BORDA, 1.0, 1.5)
	if ultima_velocidade <= 0.0:
		_texto(
			"nenhum soco ainda — bata uma vez, ou use TESTAR SENSOR",
			y + 12.0, 16, Paleta.TINTA_LEVE, Compat.CENTRO, caixa.position.x, caixa.size.x
		)
		return
	_texto(
		"ÚLTIMO SOCO", y - 2.0, 14, Paleta.TINTA_FRACA,
		Compat.ESQUERDA, caixa.position.x + 18.0, 200.0
	)
	_texto(
		"%.2f m/s" % ultima_velocidade, y + 24.0, 26, Paleta.CIANO,
		Compat.ESQUERDA, caixa.position.x + 18.0, 240.0
	)
	_texto(
		"%04d" % ultima_nota, y + 24.0, 30, ScoreTier.cor_de(ultima_nota),
		Compat.DIREITA, caixa.position.x, caixa.size.x - 20.0
	)
	_texto(
		ScoreTier.nome_de(ultima_nota), y - 2.0, 14, Paleta.TINTA_FRACA,
		Compat.DIREITA, caixa.position.x, caixa.size.x - 20.0
	)
	# ONDE AQUELE SOCO CAIU NA RÉGUA. É a linha que denuncia a escala.
	var trilho = Rect2(caixa.position.x + 300.0, y + 6.0, 260.0, 10.0)
	draw_rect(trilho, Color("271743"))
	var fracao = ScoreCurve.normalized(
		ultima_velocidade, hit_min_speed, hit_max_speed, score_dead_zone
	)
	draw_rect(
		Rect2(trilho.position, Vector2(max(trilho.size.x * fracao, 3.0), trilho.size.y)),
		ScoreTier.cor_de(ultima_nota)
	)
	_texto(
		"%d%% da régua" % int(round(fracao * 100.0)), y + 34.0, 13, Paleta.TINTA_LEVE,
		Compat.CENTRO, trilho.position.x, trilho.size.x
	)

## A CURVA DESENHADA, do jeito que ela vai pagar.
##
## Um expoente é um número abstrato: a diferença entre 2,80 e 3,20 só
## existe no traço. Quem regula precisa VER o que a mudança faz antes de
## salvar, senão regula por tentativa e erro em cima da fila do salão.
func _curva_desenhada(rect: Rect2) -> void:
	_cartao(rect, Color("120920"), Paleta.CARTAO_BORDA, 1.0, 1.5)
	var amostras = ScoreCurve.amostrar(
		hit_min_speed, hit_max_speed, score_contraste, score_dead_zone, 64, score_ref_speed
	)
	if amostras.empty():
		return
	var v_max: float = (amostras[amostras.size() - 1] as Vector2).x
	var pontos = PoolVector2Array()
	for a in amostras:
		var p: Vector2 = a
		pontos.append(Vector2(
			rect.position.x + rect.size.x * clamp(p.x / max(v_max, 0.01), 0.0, 1.0),
			rect.end.y - rect.size.y * clamp(p.y / float(GameDef.SCORE_MAX), 0.0, 1.0)
		))
	Lote.borda(self, pontos, Paleta.AMBAR, 3.0)
	_texto("0 m/s", rect.end.y + 20.0, 13, Paleta.TINTA_LEVE, Compat.ESQUERDA, rect.position.x, rect.size.x)
	_texto("%.0f m/s" % v_max, rect.end.y + 20.0, 13, Paleta.TINTA_LEVE, Compat.DIREITA, rect.position.x, rect.size.x)

# ------------------------------------------------------------ CÂMERA
func _central_camera() -> void:
	_secao(Rect2(80, 350, 920, 500), "CÂMERA DAS FOTOS DO RANKING", Paleta.ROSA)
	_botao(BOTOES_SIMPLES["camera"], "CÂMERA ON" if camera_enabled else "CÂMERA OFF", camera_enabled, Paleta.ROXO, 16)
	_botao(BOTOES_SIMPLES["trocar_camera"], "TROCAR CÂMERA", false, Paleta.CIANO, 16)
	_botao(BOTOES_SIMPLES["foto_teste"], "TESTAR FOTO", false, Paleta.ROSA, 16)
	_botao(
		BOTOES_SIMPLES["espelhar_camera"],
		"ESPELHO: SIM" if camera_mirrored else "ESPELHO: NÃO",
		camera_mirrored, Paleta.VERDE, 15
	)
	_botao(BOTOES_SIMPLES["sondar_camera"], "PROCURAR DE NOVO", false, Paleta.CIANO, 15)
	# A REGRA QUE DECIDE SE A MÁQUINA JOGA SEM WEBCAM — ver
	# `_rodada_com_foto` em `_comecar_contagem`.
	_botao(
		BOTOES_SIMPLES["camera_obrigatoria"],
		"FOTO AUTOMÁTICA",
		false, Paleta.AMBAR, 15
	)
	var previa = Rect2(340, 556, 400, 220)
	_cartao(previa, Color("120920"), Paleta.CARTAO_BORDA, 1.0, 2.0)
	if camera_service != null and camera_service.estado == CameraService.Estado.EXAME:
		# DURANTE O EXAME A PRÉVIA FICA VAZIA DE PROPÓSITO — a webcam é do
		# diagnóstico, e só um programa por vez a abre. Sem dizer isso na
		# tela, o vazio lê como a câmera tendo caído de novo.
		_draw_avatar(previa, 1.0)
		_carregando(previa.get_center(), 34.0, Paleta.CIANO)
		_texto(
			"EXAMINANDO — A CÂMERA VOLTA NO FIM", previa.end.y + 34.0, 17,
			Paleta.CIANO, Compat.CENTRO, previa.position.x - 100.0, previa.size.x + 200.0
		)
	elif foto_teste_texture != null and OS.get_ticks_msec() < foto_teste_ate_ms:
		_draw_texture_cover(foto_teste_texture, previa, 1.0, camera_mirrored)
	elif camera_service != null and camera_service.tem_imagem():
		_draw_texture_cover(camera_service.preview_texture(), previa, 1.0, camera_mirrored)
	else:
		_texto("SEM IMAGEM", previa.position.y + previa.size.y * 0.5, 22, Paleta.TINTA_LEVE)
	var cam_status = camera_service.status if camera_service != null else "SEM SERVIÇO"
	# DUAS FRASES, DUAS LINHAS. As duas eram desenhadas na MESMA linha de
	# base — uma centrada e a outra à esquerda —, então elas se cruzavam
	# no meio da tela e ninguém conseguia ler nenhuma das duas. É o tipo
	# de defeito que passa despercebido enquanto as duas estão curtas.
	_texto(cam_status, 806.0, 16, Paleta.TINTA_FRACA)
	if camera_service != null:
		_texto(
			camera_service.ficha_da_ponte(), 840.0, 16, Paleta.CIANO,
			Compat.ESQUERDA, 120.0, 860.0
		)
	# ---- o relatório, na tela, e não numa janela que abre atrás do jogo
	_secao(Rect2(80, 866, 920, 620), "DIAGNÓSTICO DA CÂMERA", Paleta.AMBAR)
	var ocupado = medico != null and medico.rodando
	_botao(BOTOES_SIMPLES["diagnosticar"], "AGUARDE…" if ocupado else "DIAGNOSTICAR", ocupado, Paleta.CIANO, 18)
	_botao(BOTOES_SIMPLES["instalar_camera"], "RESOLVER ACESSO", false, Paleta.VERDE, 18)
	if ocupado:
		# O exame roda numa linha à parte e pode levar dois minutos. Sem
		# este anel, os dois minutos são indistinguíveis de um botão que
		# não fez nada — que foi exatamente a queixa que trouxe até aqui.
		_carregando(Vector2(540.0, 1010.0), 26.0, Paleta.CIANO)
	if medico == null or medico.linhas.empty():
		_texto(
			"Webcam USB/UVC aberta direto pelo plugin Android do jogo.",
			1018.0, 15, Paleta.CIANO
		)
		# TRINTA E QUATRO PIXELS ENTRE LINHAS, e não vinte e quatro. O
		# piso de corpo de letra subiu para 20 quando a tipografia foi
		# unificada, e estas três linhas continuaram com o espaçamento de
		# quando o corpo era 15: cada uma invadia a de baixo por oito
		# pixels, e o texto de ajuda da câmera virou um borrão.
		_texto(
			"Conecte a câmera USB: o jogo reconhece, mantém o vídeo ao vivo e só congela a foto.",
			1052.0, 15, Paleta.TINTA_FRACA
		)
		_texto(
			"DIAGNOSTICAR só consulta. RESOLVER ACESSO libera a privacidade do usuário.",
			1086.0, 15, Paleta.TINTA_FRACA
		)
	else:
		# Trinta pixels por linha e a linha encolhe até caber: o relatório
		# da ponte tem frases longas (USB, Camera2) e nenhuma pode invadir
		# a de baixo nem sair da caixa. Cabem até catorze.
		for i in range(int(min(medico.linhas.size(), 14))):
			var linha = str(medico.linhas[i])
			# Aviso em vermelho, resposta comum em creme: quem olha de
			# relance precisa achar o problema sem ler tudo.
			var grave = linha == linha.to_upper() and linha.length() > 12
			_texto_cabendo(
				linha, 1010.0 + float(i) * 30.0, 16,
				Paleta.VERMELHO if grave else Paleta.CREME, 860.0, 120.0
			)
	if medico != null and not medico.indices.empty():
		_texto(
			"CÂMERAS ENCONTRADAS NOS ÍNDICES: %s" % _lista_de_indices(medico.indices),
			1456.0, 17, Paleta.VERDE
		)
	# A caixa-preta embaixo, quando o relatório do exame deixa espaço.
	var usadas = 3 if medico == null or medico.linhas.empty() else medico.linhas.size()
	if usadas <= 4 and not ocupado:
		_caixa_preta_na_central(1150.0)

	_secao(Rect2(80, 1502, 920, 290), "MESA DE SOM", Paleta.VERDE)
	_stepper("vol_musica", "%+.0f dB" % volume_musica, "TRILHA", Paleta.CIANO)
	_stepper("vol_efeitos", "%+.0f dB" % volume_efeitos, "EFEITOS E VOZ", Paleta.AMBAR)
	_botao(BOTOES_SIMPLES["testar_som"], "TOCAR SOCO DE TESTE", false, Paleta.VERDE, 19)

## A CAIXA-PRETA NA CENTRAL: a sessão anterior e os últimos erros que o
## Android registrou do jogo. É a página que o operador já fotografa.
func _caixa_preta_na_central(y: float) -> void:
	var anterior: Array = CaixaPreta.anterior()
	_texto_cabendo("SESSÃO ANTERIOR (caixa-preta):", y, 16, Paleta.AMBAR, 860.0, 120.0)
	if anterior.empty():
		_texto_cabendo("nenhuma gravada ainda (primeira abertura desta build)", y + 28.0, 15, Paleta.TINTA_FRACA, 860.0, 120.0)
	for i in range(int(min(anterior.size(), 4))):
		_texto_cabendo(str(anterior[i]), y + 30.0 + float(i) * 30.0, 15, Paleta.CREME, 860.0, 120.0)
	var erros = CaixaPreta.erros()
	if erros.empty() or OS.get_name() != "Android":
		return
	var linhas = erros.split("\n")
	_texto_cabendo("ÚLTIMOS ERROS DO ANDROID NA SESSÃO ANTERIOR:", y + 160.0, 15, Paleta.AMBAR, 860.0, 120.0)
	for i in range(int(min(linhas.size(), 4))):
		_texto_cabendo(str(linhas[i]), y + 190.0 + float(i) * 28.0, 13, Paleta.VERMELHO if linhas[i] != "NENHUM" else Paleta.VERDE, 860.0, 120.0)

# ------------------------------------------------------------- DADOS
func _central_dados() -> void:
	_secao(Rect2(80, 350, 920, 220), "MELHORES DA CASA", Paleta.VERMELHO)
	# O CARTÃO TINHA 42 PX e guardava duas linhas de texto que somam 74.
	# A nota era desenhada com a linha de base ABAIXO da borda de baixo do
	# cartão, por cima da colocação — "1º" e "9999" no mesmo pixel nas
	# cinco células. Medido pela auditoria de layout, não por acaso.
	_lista_do_ranking(Rect2(110, 410, 860, 74))
	var resumo = StatisticsStore.summary(statistics)
	_texto(
		"Hoje %d  •  7 dias %d  •  média %04d  •  Top 5: %d" % [resumo["today"], resumo["last7"], resumo["average"], resumo["top5_entries"]],
		522.0, 16, Paleta.TINTA_LEVE, Compat.ESQUERDA, 120.0, 860.0
	)
	_texto("Recorde da casa: %04d" % _melhor(), 552.0, 18, Paleta.AMBAR, Compat.ESQUERDA, 120.0, 860.0)
	_central_starts()

	# A SEÇÃO CRESCEU PORQUE AS LINHAS NÃO CABIAM — e não caber não era
	# um detalhe de estética: as três últimas linhas do diagnóstico
	# ("portas vistas", "sensor" e "caminho até a placa") eram desenhadas
	# em 832, 860 e 888, dentro de uma caixa que terminava em 780. Elas
	# caíam POR CIMA das linhas da seção seguinte, que começa em 796 e
	# escreve em 858 e 888. Duas frases no mesmo pixel, e qual das duas
	# fica por cima depende da fonte e da escala da tela — que é
	# exatamente por que o diagnóstico saía DIFERENTE em cada PC, com a
	# mesma placa e o mesmo jogo. Quem lê a tela para contar ao telefone
	# o que está escrito estava lendo duas frases embaralhadas.
	# A CENTRAL DEIXOU DE TRAZER O `y` DE CADA LINHA ESCRITO À MÃO.
	#
	# Enquanto trouxe, esta página escondia cinco sobreposições de uma vez
	# — e a pior delas era invisível para quem só olhava o código: as
	# quatro linhas do RITMO eram desenhadas em 1152…1242, ACIMA da
	# moldura que as devia conter (1186). Alguém mexeu na moldura, as
	# linhas ficaram onde estavam, e a seção passou a escrever por cima da
	# seção de cima. Nenhuma das duas frases some — elas se misturam, e
	# qual fica por cima muda com a fonte e a escala da TV. É por isso que
	# o diagnóstico saía DIFERENTE em cada PC com a mesma placa.
	#
	# Agora a linha seguinte nasce da anterior (`_linha`) e a moldura
	# nasce da contagem (`_altura_da_pilha`). Não sobrou número para
	# errar, e o teste tests/test_central_legivel.gd mede o resultado.
	var caixa_diag = Rect2(80, DADOS_DIAG_Y, 920, _altura_da_pilha(15))
	_secao(caixa_diag, "DIAGNÓSTICO DA PLACA", Paleta.CIANO)
	_pilha(caixa_diag)
	_linha(serial_status, 16, Paleta.TINTA_FRACA)
	_linha(telemetria if telemetria != "" else "sem telemetria ainda", 15, Paleta.TINTA_LEVE)
	_linha(
		"Zero Delay:  START %d apertos  •  CRÉDITO %d apertos" % [contador_start, contador_credito],
		15, Paleta.TINTA_LEVE
	)
	# APERTE O BOTÃO E OLHE ESTES DOIS NÚMEROS.
	#
	# O primeiro é o pino CRU, como a placa o lê agora — o fio. O segundo
	# é quantos apertos o jogo aceitou. "O botão não funciona" tem quatro
	# causas com o mesmo sintoma: fio solto, pino errado, placa muda, ou o
	# jogo ignorando. Estas duas linhas separam as quatro em dez segundos:
	# pino que não muda é problema ANTES do firmware, e aí não adianta
	# mexer em código.
	_linha(
		"pinos agora:  D2 START %s  •  D3 CRÉDITO %s" % [
			"APERTADO" if pino_start else "solto",
			"APERTADO" if pino_credito else "solto",
		],
		17, Paleta.VERDE if (pino_start or pino_credito) else Paleta.TINTA_LEVE
	)
	_linha(
		"Arduino (D2/D3):  START %d apertos  •  CRÉDITO %d apertos" % [serial_start, serial_credito],
		17, Paleta.VERDE if (serial_start + serial_credito) > 0 else Paleta.TINTA_LEVE
	)
	_linha(
		"portas vistas: %s" % (PoolStringArray(portas_visiveis).join(", ") if not portas_visiveis.empty() else "nenhuma"),
		15, Paleta.TINTA_LEVE
	)
	# POR ONDE O JOGO ESTÁ FALANDO COM A PLACA.
	#
	# Deixou de ser uma pergunta de sim ou não quando a ponte por processo
	# entrou: hoje há dois caminhos, e saber QUAL está em uso é o que
	# separa "o .dll não veio" de "o PowerShell recusou".
	var tem_serial = link != null and link.available()
	var recado_serial = link.descricao() if tem_serial else "NENHUM"
	if link != null and not link.motivo_da_falta().empty():
		recado_serial += " — %s" % link.motivo_da_falta()
	_linha(
		"caminho até a placa: %s" % recado_serial,
		17, Paleta.VERDE if tem_serial else Paleta.VERMELHO
	)
	# AS DUAS PERGUNTAS, SEPARADAS. "A placa respondeu" e "o sensor
	# respondeu" deixaram de ser a mesma coisa quando o firmware parou de
	# travar sem sensor — e é justamente essa separação que diz ao técnico
	# se ele deve olhar o cabo USB ou os fios do I2C.
	var sensor_online = _sensor_ligado()
	_linha(
		"sensor óptico: %s" % (
			"PRONTO — sinal atual" if sensor_online
			else ("SEM SINAL RECENTE — reconectando" if sensor_presente
			else "NÃO ENCONTRADO — confira D0=D4, A0=A0, VCC e GND")
		),
		17, Paleta.VERDE if sensor_online else Paleta.AMBAR
	)
	# O NÚMERO QUE RESPONDE "O SENSOR ESTÁ VIVO?" SEM INTERPRETAR NADA.
	#
	# Parado, perto de 0,00. Batendo no alvo, passa de 3. Se o MAIOR
	# nunca sobe quando alguém soca, o problema está antes do jogo — é
	# sensor ou fio, e nenhuma regulagem aqui resolve.
	_linha(
		"força agora: %.2f g   •   maior já visto: %.2f g   •   conta acima de %.2f g" % [
			sensor_forca, sensor_forca_maxima, sensor_gatilho
		],
		17,
		Paleta.VERDE if sensor_forca_maxima >= sensor_gatilho and sensor_gatilho > 0.0 else Paleta.AMBAR
	)
	# A ÚLTIMA RECUSA, COM OS NÚMEROS DO EVENTO. É o que diz QUAL limiar
	# está errado nesta montagem, em vez de deixar adivinhar um por vez.
	#
	# A linha aparece SEMPRE, mesmo sem recusa nenhuma. Aparecer só às
	# vezes fazia a moldura e todas as linhas abaixo dela subirem e
	# descerem 34 px sozinhas, na frente do técnico, no instante em que
	# ele lê — e uma tela que se mexe enquanto se lê é uma tela em que não
	# se confia.
	_linha(
		"última recusa: %s" % (ultima_recusa if not ultima_recusa.empty() else "nenhuma nesta sessão"),
		15, Paleta.AMBAR if not ultima_recusa.empty() else Paleta.TINTA_LEVE
	)
	# A EXTENSÃO NATIVA CARREGOU? A PERGUNTA QUE FALTAVA, e a que explica
	# o "funciona no meu PC" inteiro.
	#
	# A `gdserial` é um .dll que viaja AO LADO do executável, não dentro
	# dele — copiar só o .exe para outra máquina deixa a extensão para
	# trás. E, mesmo indo junto, ela precisa do runtime do Visual C++
	# 2015-2022 (o VCRUNTIME140.dll), que NÃO vem numa instalação limpa do
	# Windows: no PC de quem desenvolve ele está sempre lá, no PC do
	# cliente quase nunca. Nos dois casos o Windows recusa o .dll em
	# silêncio, sem erro nenhum na tela.
	#
	# Isso não derruba mais a máquina — a ponte assume e o jogo trabalha
	# igual. Mas o técnico precisa poder LER isso, porque é a diferença
	# entre "esta máquina está usando o plano B" e "esta máquina está
	# quebrada".
	# O ANDAMENTO DA BUSCA, EM NÚMEROS.
	#
	# "PROCURANDO ARDUINO…" parado na tela não diz se a máquina está
	# procurando ou travada — e essa dúvida sozinha já custou noites de
	# gabinete. O número da volta subindo é a prova de que a busca está
	# viva, e é o que se lê ao telefone.
	_linha(
		"busca: volta %d  •  porta %d de %d" % [
			_varreduras + 1, _porta_da_vez, _fila_de_portas.size(),
		],
		15, Paleta.TINTA_LEVE
	)
	# O backend Android e unico; quedas repetidas indicam cabo, hub ou fonte.
	var religadas_da_ponte: int = _quedas_do_caminho.size()
	_linha(
		"quedas USB %d ×  •  backend recriado %d ×" % [religadas_da_ponte, _trocas_de_caminho],
		15, Paleta.TINTA_LEVE if (religadas_da_ponte + _trocas_de_caminho) < 4 else Paleta.AMBAR
	)
	# A PORTA FIXADA, E QUANTO CRÉDITO AINDA RESTA A ELA. Fixar uma porta
	# errada era o jeito mais fácil de matar a máquina, e não havia como
	# ver isso em lugar nenhum.
	_linha(
		"porta escolhida: %s" % (
			"automática (varre todas)" if porta_configurada.empty()
			else "%s — %d falha(s); %s" % [
				porta_configurada, _falhas_da_porta_fixa,
				"ainda exclusiva" if _falhas_da_porta_fixa < FALHAS_ATE_SOLTAR_A_PORTA_FIXA
				else "liberada, varrendo todas"
			]
		),
		15, Paleta.TINTA_LEVE if porta_configurada.empty() else Paleta.CIANO
	)
	_linha(
		"sistema: %s  •  velocidade %d bauds" % [OS.get_name(), GameDef.SERIAL_BAUD],
		15, Paleta.TINTA_LEVE
	)

	# ---- O QUE A MÁQUINA ESTÁ ENTREGANDO DE VERDADE
	#
	# "A animação está travada" é a queixa mais difícil de consertar,
	# porque quem programa nunca vê: aqui roda liso, e o gabinete tem
	# outro vídeo, outra TV, outra resolução. Sem número, o conserto vira
	# palpite. Estas quatro linhas são o número — e é o que se manda para
	# quem for consertar, em vez de "está travado".
	var caixa_ritmo = Rect2(80, DADOS_RITMO_Y, 920, _altura_da_pilha(6) + 76.0)
	_secao(caixa_ritmo, "RITMO DA MÁQUINA", Paleta.VERDE)
	_pilha(caixa_ritmo)
	var fps = desempenho.fps()
	var cor_fps = Paleta.VERDE if fps >= 55.0 else (Paleta.AMBAR if fps >= 40.0 else Paleta.VERMELHO)
	_linha(
		"%.0f quadros por segundo  •  pior quadro %.1f ms  •  efeitos em %d%%" % [
			fps, desempenho.pior_ms(), int(round(desempenho.qualidade * 100.0))
		],
		20, cor_fps
	)
	# A luta medida no lugar das chamadas de desenho: com a Central aberta
	# a arena está parada, e é a luta que interessa (ver `_medir_a_luta`).
	# E COMO OS 30 QUADROS SÃO SEGURADOS (build 130): na batida da TV
	# (liso) ou pelo relógio do Godot (APK antigo, TV Box sem o recurso).
	_linha(_luta_resumo + ("  •  %d qps NA BATIDA DA TV" % Perfil.FPS if _ritmo_da_tv
		else "  •  %d qps pelo relógio do Godot" % Perfil.FPS), 17, Paleta.AMBAR)
	if not _luta_custos.empty():
		_linha(_luta_custos, 17, Paleta.AMBAR)
	# A ESCALA DENUNCIA A TELA DEITADA.
	#
	# O jogo é 1080x1920 em pé. Numa TV deitada, o Godot encolhe tudo
	# para caber na altura e sobra tarja preta dos dois lados: a letra
	# fica com metade dos pixels e a máquina parece de baixa qualidade
	# sem nada estar errado no jogo. Escala 1,00 é a TV girada certo.
	var escala = get_tree().root.get_final_transform().get_scale()
	var aviso = "" if abs(escala.y - 1.0) < 0.02 else "  ← GIRE A TELA PARA 1080x1920"
	_linha(
		"janela %dx%d  •  escala %.2f%s" % [
			OS.window_size.x, OS.window_size.y, escala.y, aviso
		],
		17, Paleta.TINTA_LEVE if aviso.empty() else Paleta.AMBAR
	)
	_linha(
		"câmera: %s" % (camera_service.status if camera_service != null else "—"),
		17, Paleta.CIANO
	)
	# O degrau é automático (pela velocidade da luta); junto, o tamanho em
	# que o 3D é desenhado e se o antisserrilhado está mesmo ligado.
	_linha("arena 3D: degrau %d de %d — %s  •  %dx%d  •  %s" % [
		degrau_grafico, Arena3D.DEGRAUS.size() - 1, Arena3D.DEGRAUS[degrau_grafico],
		int(arena.size.x) if arena != null else 0, int(arena.size.y) if arena != null else 0,
		arena.antisserrilhado() if arena != null else "—"], 17, Paleta.CIANO)
	# O TETO À MÃO, para quando o automático errar. Ele acerta na maioria
	# das máquinas e erra em duas: num PC que oscila, ficando subindo e
	# descendo a qualidade o tempo todo, e num PC bom em que o operador
	# prefere menos efeito por gosto.
	_botao(
		BOTOES_SIMPLES["teto_efeitos"], "EFEITOS: %s" % desempenho.teto,
		desempenho.teto != "AUTO", Paleta.ROXO, 17
	)

	# APAGAR MOSTRA O QUE ESTÁ FAZENDO.
	#
	# O clique sumia com o ranking e devolvia a tela; as fotos saíam de
	# fininho (ou nem saíam). Sem número na tela, "apagou tudo?" só tinha
	# uma resposta possível: abrir a pasta pelo Windows. Agora a linha e
	# a barra contam a faxina inteira, e continuam contando se o operador
	# sair da Central e voltar.
	_secao(Rect2(80, DADOS_APAGAR_Y, 920, 218), "APAGAR (PEDE CONFIRMAÇÃO)", Paleta.VERMELHO)
	_botao(BOTOES_SIMPLES["zerar"], "CONTADORES", false, Paleta.VERMELHO, 14)
	_botao(BOTOES_SIMPLES["zerar_stats"], "ESTATÍSTICAS", false, Paleta.ROXO, 14)
	_botao(
		BOTOES_SIMPLES["zerar_ranking"],
		"APAGANDO…" if faxina.rodando else ("APERTE DE NOVO" if _confirmando("ranking") else "RANKING + FOTOS"),
		_confirmando("ranking"), Paleta.VERMELHO, 13, faxina.rodando
	)
	_botao(BOTOES_SIMPLES["reconectar"], "RECONECTAR", false, Paleta.CIANO, 14)
	var base_faxina = DADOS_APAGAR_Y + 166.0
	_andamento(
		Rect2(110, base_faxina - 16.0, 860, 10), faxina.progresso(),
		Paleta.AMBAR if faxina.rodando else Paleta.VERDE
	)
	_texto(
		faxina.ficha() if faxina.total > 0 else "a pasta guarda a foto de quem já saiu do ranking; o RANKING + FOTOS leva todas",
		base_faxina + 24.0, 15,
		Paleta.AMBAR if faxina.rodando else Paleta.TINTA_LEVE,
		Compat.ESQUERDA, 120.0, 860.0
	)

## OS STARTS DA MÁQUINA (build 129): quantas partidas começaram em cada
## modo, desde quando, e o botão que zera (pede confirmação).
func _central_starts() -> void:
	var y = DADOS_STARTS_Y
	_secao(Rect2(80, y, 920, 220), "STARTS — PARTIDAS INICIADAS", Paleta.AMBAR)
	_ficha_de_starts(Rect2(110, y + 60.0, 270, 106), "MODO LIVRE", starts_livre, Paleta.CIANO, game_mode == "free")
	_ficha_de_starts(Rect2(395, y + 60.0, 270, 106), "MODO FICHA", starts_ficha, Paleta.ROSA, game_mode == "credit")
	_botao(BOTOES_SIMPLES["zerar_starts"], "ZERAR STARTS", false, Paleta.VERMELHO, 17)
	_texto_cabendo(
		"Total %d  •  contando desde %s  •  zerar pede confirmação" % [
			starts_livre + starts_ficha, starts_desde if not starts_desde.empty() else "agora"
		],
		y + 200.0, 15, Paleta.TINTA_LEVE, 860.0, 110.0
	)

func _ficha_de_starts(rect: Rect2, titulo: String, quantos: int, cor: Color, atual: bool) -> void:
	_cartao(rect, Color("170c29"), cor if atual else Paleta.CARTAO_BORDA, 1.0, 2.0)
	_texto(
		titulo + ("  (AGORA)" if atual else ""), rect.position.y + 32.0, 15,
		cor if atual else Paleta.TINTA_FRACA, Compat.CENTRO, rect.position.x, rect.size.x
	)
	_texto("%d" % quantos, rect.position.y + 86.0, 30, Paleta.CREME, Compat.CENTRO, rect.position.x, rect.size.x)

## UMA PILHA DE LINHAS DENTRO DE UMA SEÇÃO DA CENTRAL.
##
## Enquanto cada linha trouxe o seu `y` escrito à mão, esta tela escondeu
## sobreposições que ninguém via lendo o código: duas frases na mesma
## linha de base desenham UMA POR CIMA DA OUTRA, e qual delas fica por
## cima muda com a fonte e a escala da TV. O técnico lê duas frases
## embaralhadas e não tem como desconfiar da tela.
##
## Com a pilha, a linha seguinte nasce da anterior e a moldura nasce da
## contagem. `tests/test_central_legivel.gd` mede o resultado desenhando
## a Central de verdade e cruzando os retângulos de cada texto.
const PILHA_PASSO = 34.0    # de uma linha de base à seguinte
const PILHA_TOPO = 40.0     # do topo da moldura até o título da seção
const PILHA_RODAPE = 20.0   # da última linha até o fim da moldura

## Altura de uma moldura que vai guardar `linhas` linhas além do título.
func _altura_da_pilha(linhas: int, extra := 0.0) -> float:
	return PILHA_TOPO + PILHA_PASSO * float(linhas) + PILHA_RODAPE + extra

var _pilha_y = 0.0

## Abre a pilha no título da seção; a primeira `_linha` cai logo abaixo.
func _pilha(rect: Rect2) -> void:
	_pilha_y = rect.position.y + PILHA_TOPO

## Mais uma linha da pilha. Devolve a linha de base usada.
func _linha(texto: String, tamanho: int, cor: Color) -> float:
	_pilha_y += PILHA_PASSO
	_texto(texto, _pilha_y, tamanho, cor, Compat.ESQUERDA, 120.0, 860.0)
	return _pilha_y

# ------------------------------------------------------- SACO E MOTOR
## A PÁGINA DO MOTOR QUE BAIXA E LEVANTA O SACO.
##
## Ela existe porque um motor não é um LED. Um LED aceso por engano é um
## LED aceso; um motor ligado por engano é uma correia arrebentada, um
## saco no chão ou um fim de curso destruído — e isso acontece longe de
## quem programou, numa festa, às onze da noite, com o operador olhando
## uma tela que não conta nada.
##
## Então esta página conta tudo: se a função está ligada, onde o saco
## está AGORA, quanto falta do curso em uma barra que anda, o que a
## placa respondeu por último, e os três botões de mando à mão para quem
## está montando a máquina. O botão PARAR responde sempre, inclusive com
## a função desligada.
func _central_maquina() -> void:
	# ---- LIGAR, E DIZER O QUE ISSO MUDA
	_secao(Rect2(80, 350, 920, 200), "MOTOR DO SACO", Paleta.ROXO)
	_botao(
		BOTOES_SIMPLES["motor_ligado"],
		"LIGADO" if saco.ligado else "DESLIGADO",
		saco.ligado, Paleta.VERDE if saco.ligado else Paleta.TINTA_FRACA, 22
	)
	# O FIM DE CURSO É UMA ESCOLHA DE MONTAGEM, não um gosto.
	#
	# Com as duas chaves instaladas, a placa para no instante em que o
	# saco chega — é o certo. Sem elas (montagem mais simples, ou uma
	# chave que quebrou no meio da festa), sobra o tempo de curso, e a
	# máquina continua funcionando enquanto a peça não chega.
	# SEM SENSOR (build 110): a placa conta onde o saco está pelo tempo.
	# Se a conta e o saco se desencontrarem, AJUSTE alinha o saco no topo
	# (toques de 0,2 s que não mexem na conta) e ESTÁ EM CIMA zera a conta.
	var pode_mao = link != null and link.is_open() and not saco.andando()
	_botao(BOTOES_SIMPLES["motor_zerar"], "ESTÁ EM CIMA", false, Paleta.VERDE, 17, not pode_mao)
	_botao(BOTOES_SIMPLES["motor_ajuste_sobe"], "AJUSTE SOBE", false, Paleta.CIANO, 17, not pode_mao)
	_botao(BOTOES_SIMPLES["motor_ajuste_desce"], "AJUSTE DESCE", false, Paleta.CIANO, 17, not pode_mao)
	_texto(
		"Sem sensor: a placa conta o saco pelo tempo. Desalinhou? AJUSTE até o topo e toque ESTÁ EM CIMA.",
		522.0, 15, Paleta.TINTA_LEVE, Compat.ESQUERDA, 120.0, 860.0
	)

	# ---- OS DOIS NÚMEROS QUE A PLACA PRECISA CONHECER
	_secao(Rect2(80, 590, 920, 266), "TEMPOS DO CURSO", Paleta.AMBAR)
	_stepper("curso_motor", "%.1f s" % (saco.curso_ms / 1000.0), "DESCIDA (CURSO TODO)", Paleta.AMBAR)
	_stepper("sobe_motor", "%.1f s" % (saco.curso_sobe_ms / 1000.0), "SUBIDA (O INVERSO)", Paleta.AMBAR)
	_stepper("pausa_motor", "%d ms" % saco.pausa_ms, "PAUSA AO INVERTER", Paleta.CIANO)
	# ESTE É O FREIO DE SEGURANÇA, e o técnico precisa ler isso na tela.
	# Quem regula um "tempo" sem saber que ele DESLIGA o motor o encurta
	# achando que está acelerando a descida — e passa a ter um saco que
	# para no meio do caminho toda vez.
	_texto(
		"O saco sobe exatamente o que desceu. Ajuste a SUBIDA até ele parar sempre no mesmo ponto em cima.",
		826.0, 15, Paleta.TINTA_LEVE, Compat.ESQUERDA, 120.0, 860.0
	)

	# ---- MANDAR À MÃO, PARA MONTAR E PARA CONSERTAR
	_secao(Rect2(80, 890, 920, 190), "MANDO À MÃO", Paleta.CIANO)
	var pode = saco.ligado and link != null and link.is_open()
	_botao(BOTOES_SIMPLES["motor_desce"], "DESCER", false, Paleta.CIANO, 20, not pode)
	_botao(BOTOES_SIMPLES["motor_sobe"], "SUBIR", false, Paleta.CIANO, 20, not pode)
	_botao(BOTOES_SIMPLES["motor_teste"], "TESTE", false, Paleta.AMBAR, 20)
	# PARAR NUNCA FICA DESBOTADO. É o botão de emergência da página, e um
	# botão de emergência que às vezes não responde não é botão de
	# emergência — ele vale com a função desligada e sem curso em
	# andamento.
	_botao(BOTOES_SIMPLES["motor_para"], "PARAR", false, Paleta.VERMELHO, 20)
	_texto(
		"TESTE = desce 1,5 s e sobe, direto na placa. Sem o jogo: segure START e ligue o Arduino.",
		1052.0, 15, Paleta.TINTA_LEVE, Compat.ESQUERDA, 120.0, 860.0
	)

	# ---- O QUE ESTÁ ACONTECENDO AGORA
	var caixa_estado = Rect2(80, SACO_ESTADO_Y, 920, SACO_ESTADO_H)
	_secao(caixa_estado, "ONDE O SACO ESTÁ", Paleta.VERDE)
	var cor_estado = Paleta.TINTA_LEVE
	if saco.desistiu():
		cor_estado = Paleta.VERMELHO
	elif saco.andando():
		cor_estado = Paleta.AMBAR
	elif saco.ligado:
		cor_estado = Paleta.VERDE
	# A BARRA ANDA DE VERDADE: ela vem do `resta_ms` que a própria placa
	# manda a cada relatório, não de um relógio daqui. Uma barra animada
	# por conta própria continuaria andando com o cabo arrancado, e é
	# justamente aí que ela precisa parar.
	# A BARRA CHEIA SÓ QUANDO O SACO ESTÁ ONDE SE SABE QUE ELE ESTÁ.
	#
	# `progresso()` devolve 1 com o motor parado, o que é certo para o
	# fim de um curso e MENTIRA com a função desligada: uma barra cheia
	# embaixo de "MOTOR DESLIGADO" se lê como "pronto, chegou", quando o
	# jogo não faz ideia de onde o saco está.
	var quanto = 0.0
	if saco.andando():
		quanto = saco.progresso()
	elif saco.ligado and saco.posicao != ArduinoProtocol.POS_DESCONHECIDA:
		quanto = 1.0
	_andamento(Rect2(110, 1176, 860, 12), quanto, cor_estado)
	_pilha(caixa_estado)
	_pilha_y += 34.0
	_linha(saco.ficha(), 20, cor_estado)
	_linha("ciclo: " + NOMES_DO_CICLO[ciclo_saco], 16, Paleta.CIANO)
	_linha(
		"placa diz: %s  •  %s" % [
			ArduinoProtocol.nome_do_estado(saco.estado),
			ArduinoProtocol.nome_da_posicao(saco.posicao),
		],
		16, Paleta.TINTA_LEVE
	)
	_linha(
		"resta: %d ms  •  saco a %s do curso (0%% = em cima)" % [
			saco.resta_ms, ("%d%%" % int(round(saco.permil / 10.0))) if saco.permil >= 0 else "?",
		],
		15, Paleta.VERMELHO if saco.trava_cima else Paleta.TINTA_LEVE
	)
	_linha(
		"firmware: %s  •  respostas do motor: %d  •  última: %s%s" % [
			firmware_versao if not firmware_versao.empty() else "?",
			_motor_relatos,
			("há %d s" % int(animation_time - _motor_ultimo_relato_em)) if _motor_ultimo_relato_em > 0.0 else "NUNCA",
			("  •  teste: " + _motor_teste_fase) if not _motor_teste_fase.empty() else "",
		],
		15, Paleta.VERDE if _motor_relatos > 0 else Paleta.VERMELHO
	)
	_linha(
		"caminho até a placa: %s" % (
			link.descricao() if link != null and link.is_open() else "NENHUM — o motor não responde"
		),
		15, Paleta.VERDE if link != null and link.is_open() else Paleta.VERMELHO
	)

	# ---- QUANDO A PLACA NÃO CONFIRMA
	#
	# `SacoMotor` desiste depois de um tempo sem confirmação, de
	# propósito: insistir para sempre É o laço infinito com outro nome, e
	# foi exatamente o que se pediu para não existir aqui. Desistir, por
	# outro lado, não pode ser definitivo — senão um fio que alguém
	# reencaixa em dez segundos deixa o saco parado até alguém fechar o
	# jogo.
	# O MOTIVO, E NÃO SÓ O SINTOMA. Antes esta caixa só tinha o botão; o
	# técnico via o saco parado e não tinha por onde começar.
	var diag = _diagnostico_do_motor()
	var cor_diag = Paleta.VERMELHO if bool(diag[3]) else (
		Paleta.VERDE if str(diag[1]).empty() else Paleta.AMBAR
	)
	_secao(Rect2(80, SACO_SOCORRO_Y, 920, 176), "DIAGNÓSTICO — POR QUE O MOTOR NÃO ANDA", cor_diag)
	_botao(BOTOES_SIMPLES["motor_destrava"], "TENTAR DE NOVO", false, Paleta.AMBAR, 18, not saco.desistiu())
	var titulo_diag = str(diag[0])
	_texto(
		titulo_diag, SACO_SOCORRO_Y + 92.0, _tamanho_que_cabe(titulo_diag, 22, 440.0),
		Paleta.para_texto(cor_diag), Compat.ESQUERDA, 540.0, 440.0
	)
	if not str(diag[1]).empty():
		_texto(
			str(diag[1]).to_upper(), SACO_SOCORRO_Y + 122.0, 15, Paleta.TINTA_LEVE,
			Compat.ESQUERDA, 540.0, 440.0
		)
	var dica = str(diag[2])
	_texto(
		dica, SACO_SOCORRO_Y + 158.0, _tamanho_que_cabe(dica, 15, 860.0), Paleta.TINTA,
		Compat.ESQUERDA, 120.0, 860.0
	)

	# ---- A VELOCIDADE DO MOTOR (firmware V6)
	#
	# A placa aplica a velocidade com PWM na ponte H e parte em rampa. A
	# subida carrega o saco; a descida tem a gravidade a favor. Os
	# passos ficam em PASSOS (y = SACO_VEL_Y + 110).
	_secao(Rect2(80, SACO_VEL_Y, 920, 266), "VELOCIDADE DO MOTOR", Paleta.ROXO)
	_stepper("vel_sobe", "%d %%" % saco.vel_sobe, "SUBIDA", Paleta.ROXO)
	_stepper("vel_desce", "%d %%" % saco.vel_desce, "DESCIDA", Paleta.ROXO)
	_texto(
		"Mais rápido = mais tranco no topo. Comece com 80% na subida e 60% na descida.",
		SACO_VEL_Y + 236.0, 15, Paleta.TINTA_LEVE, Compat.ESQUERDA, 120.0, 860.0
	)

## Como a chave de fim de curso aparece na Central: aperte com a mão e
## veja a palavra mudar — é o teste da fiação sem ligar o motor.
func _nome_da_chave(v: int) -> String:
	if v < 0:
		return "?"
	return "ACIONADA" if v == 1 else "LIVRE"

## Os índices achados, em uma linha. Escrito à mão porque um `map` com
## lambda aqui não deixa o GDScript inferir o tipo, e tipo inferido é o
## que faz este arquivo compilar rápido.
func _lista_de_indices(valores: Array) -> String:
	var partes = PoolStringArray()
	for v in valores:
		partes.append(str(v))
	return PoolStringArray(partes).join(", ")

## Manda examinar a instalação da câmera. `instalar` autoriza mexer no
## sistema; sem ele o exame só olha e conta.
## O SOCORRO: A MÁQUINA SE EXAMINA SOZINHA.
##
## Até aqui o diagnóstico era um botão, e um botão só serve para quem
## sabe que ele existe, sabe abrir a Central e está na frente do
## gabinete. Quem liga a máquina no salão às oito da noite não é essa
## pessoa — e uma câmera que não sobe ficava sem imagem a noite inteira
## sem ninguém saber por quê.
##
## Doze segundos depois de ligar, se ainda não veio quadro nenhum, a
## máquina roda o exame por conta própria e ADOTA o que descobrir: o
## índice, o back-end e o interpretador. Uma vez por sessão — se o exame
## não resolveu, repeti-lo de minuto em minuto não resolve também, e
## ainda ocupa a linha de execução no meio das partidas.
const SOCORRO_ESPERA = 12.0
var _socorro_relogio = 0.0
var _socorro_feito = false

func _socorro_da_camera(delta: float) -> void:
	if _socorro_feito or camera_service == null or medico == null:
		return
	# No Android o exame (relatório da Camera2) só roda na Central: sozinho,
	# no meio do jogo, ele consultava o serviço de câmera na linha do jogo.
	if OS.get_name() == "Android":
		return
	if not camera_enabled or camera_service.available():
		# Já veio imagem: não há o que socorrer, e a contagem não recomeça
		# — uma câmera que caiu depois de funcionar é caso da religação
		# automática da ponte, não do exame.
		_socorro_feito = camera_service.available()
		return
	_socorro_relogio += delta
	if _socorro_relogio < SOCORRO_ESPERA or medico.rodando:
		return
	_socorro_feito = true
	_examinar_camera(false)

func _examinar_camera(resolver: bool) -> void:
	if medico == null or medico.rodando:
		return
	# A consulta PowerShell não abre o fluxo de vídeo; a prévia permanece
	# ligada durante o diagnóstico e não há disputa pelo dispositivo.
	medico.diagnosticar(resolver, "", camera_service.caminho_do_inspetor())
	_show_notice("EXAMINANDO — A RESPOSTA APARECE NA TELA")

## Terminado o exame, a máquina AGE com o que descobriu: se achou câmera
## num índice, passa a usar aquele índice e reabre. Um relatório que
## exige o técnico repetir à mão o que a máquina acabou de descobrir é
## meio relatório.
func _fim_do_exame() -> void:
	if medico.indices.empty():
		if camera_enabled and not medico.linhas.empty():
			_show_notice(str(medico.linhas[medico.linhas.size() - 1]))
		return
	camera_index = int(medico.indices[0])
	camera_service.selected_index = camera_index
	camera_enabled = true
	camera_service.enabled = true
	camera_service.procurar_de_novo()
	_salvar()
	_show_notice("CÂMERA USB SELECIONADA")

## As cinco marcas em uma linha só: o técnico precisa VER o que vai
## apagar antes de apertar ZERAR RANKING.
func _lista_do_ranking(rect: Rect2) -> void:
	var largura = (rect.size.x - 4.0 * 10.0) / 5.0
	for i in range(5):
		var celula = Rect2(rect.position + Vector2(i * (largura + 10.0), 0.0), Vector2(largura, rect.size.y))
		var cor = _cor_da_posicao(i + 1)
		var tem = i < ranking.size()
		_cartao(celula, Paleta.tinta_clara(cor, 0.14) if tem else Paleta.VAZIO, Paleta.CARTAO_BORDA, 1.0, 0.0)
		_texto("%dº" % (i + 1), celula.position.y + 26.0, 13, Color(Paleta.para_texto(cor)), Compat.CENTRO, celula.position.x, celula.size.x)
		_texto(
			"%04d" % RankingStore.score_at(ranking, i) if tem else "—", celula.position.y + 62.0, 22,
			Paleta.TINTA if tem else Paleta.TINTA_LEVE,
			Compat.CENTRO, celula.position.x, celula.size.x
		)

## Uma seção da Central: moldura e título, sempre no mesmo lugar em
## relação à caixa. Nenhuma seção precisa saber onde fica o seu rótulo.
func _secao(rect: Rect2, titulo: String, cor := Paleta.MARINHO) -> void:
	# A seção mais baixa da página é o que define até onde a rolagem vai.
	# Medir aqui, e não numa tabela de alturas, é o que faz a rolagem
	# continuar certa quando alguém mover uma seção daqui a seis meses.
	central_fundo = max(central_fundo, rect.end.y)
	_cartao(rect, Paleta.tinta_clara(Paleta.MARINHO, 0.045), Paleta.CARTAO_BORDA, 1.0, 0.0)
	# Tarja colorida na lateral: com sete seções empilhadas, é o que deixa
	# o técnico achar a que procura sem ler todos os títulos.
	draw_rect(Rect2(rect.position, Vector2(8.0, rect.size.y)), cor)
	_texto(titulo, rect.position.y + 40.0, 16, Paleta.para_texto(cor), Compat.ESQUERDA, rect.position.x + 40.0, rect.size.x - 80.0)

## Um par − / + com o valor no meio e a legenda embaixo. Os retângulos
## saem de `PASSOS`, os mesmos que o clique consulta — texto e área de
## toque não têm como divergir.
func _stepper(chave: String, valor: String, legenda: String, accent: Color) -> void:
	var visor = _passo_visor(chave)
	_cartao(visor, Paleta.CARTAO, Paleta.CARTAO_BORDA, 1.0, 0.0)
	_botao(_passo_menos(chave), "−", false, accent, 26)
	_botao(_passo_mais(chave), "+", false, accent, 26)
	_texto_cabendo(valor, visor.position.y + visor.size.y * 0.68, 30, Paleta.TINTA, visor.size.x - 12.0, visor.position.x + 6.0)
	var r: Rect2 = PASSOS[chave]
	_texto(legenda, r.end.y + 28.0, 15, Paleta.TINTA_FRACA, Compat.CENTRO, r.position.x, r.size.x)

## O seletor do Arduino mostra porta, modo e busca como um único componente.
## A lógica e as áreas de toque continuam sendo exatamente as do stepper.
func _seletor_porta_refinado() -> void:
	var r: Rect2 = PASSOS["porta"]
	var visor = _passo_visor("porta")
	# A COR E A ANIMAÇÃO VÊM DA FASE, e não de procurar palavras dentro
	# do texto da tela. Ver `fase_serial`.
	var fase = fase_serial()
	var procurando = fase in [FaseSerial.PROCURANDO, FaseSerial.OUVINDO]
	var cor = Paleta.AMBAR
	match fase:
		FaseSerial.LIGADA:
			cor = Paleta.VERDE if _sensor_ligado() else Paleta.CIANO
		FaseSerial.CALIBRANDO:
			cor = Paleta.AMBAR
		FaseSerial.PROCURANDO, FaseSerial.OUVINDO:
			cor = Paleta.CIANO
		FaseSerial.SEM_CAMINHO:
			cor = Paleta.VERMELHO

	_cartao(r.grow(7.0), Color("0d0915"), Compat.cor(cor, 0.42), 1.0, 1.5)
	draw_rect(Rect2(r.position.x - 7.0, r.position.y + 10.0, 3.0, r.size.y - 20.0), Compat.cor(cor, 0.90))
	_botao(_passo_menos("porta"), "‹", false, cor, 27)
	_botao(_passo_mais("porta"), "›", false, cor, 27)
	_cartao(visor, Color("140e1d"), Compat.cor(cor, 0.22), 1.0, 0.0)

	var centro = Vector2(visor.position.x + 27.0, visor.get_center().y)
	# A COMEMORAÇÃO: um anel que abre a partir da lâmpada no instante em
	# que a placa responde. Dura um segundo e meio e serve a uma coisa
	# só — quem estava olhando para o conector, e não para a tela, vê
	# pelo canto do olho que a máquina achou.
	var festa = clamp(1.0 - (animation_time - _placa_achada_em) / 1.5, 0.0, 1.0)
	if festa > 0.0:
		var onda = ease(1.0 - festa, 0.4)
		Lote.aro(self, centro, 9.0 + onda * 18.0, Compat.cor(Paleta.VERDE, festa * 0.75), 2.0 + festa * 1.5)
	Compat.circulo(self, centro, 5.0 + festa * 3.0, Compat.cor(cor, 0.20 + festa * 0.5), true, -1.0, true)
	Compat.circulo(self, centro, 2.4, cor, true, -1.0, true)
	if procurando:
		var inicio = fmod(animation_time * 3.2, TAU)
		Lote.aro(self, centro, 9.0, Compat.cor(cor, 0.82), 1.2, inicio, inicio + 1.75)

	var porta = porta_configurada if not porta_configurada.empty() else "AUTO"
	# O NOME DA PORTA E A LEGENDA DIVIDIAM UM VISOR DE 64 PX, a 16 px um
	# do outro, com o nome em corpo 25: a legenda entrava pela barriga
	# das letras de cima e nenhuma das duas se lia. Não era questão de
	# afastar mais — as duas linhas não cabem nessa altura, e insistir
	# nisso só trocaria a sobreposição por um rodapé colado na borda.
	#
	# A legenda desceu para a linha de ajuda, onde havia espaço e onde
	# ela ainda diz o que precisa dizer. O visor ficou com o nome da
	# porta, centrado, que é o que se lê de longe.
	#
	# Só apareceu quando a auditoria passou a enxergar `_texto_cabendo`:
	# até então, todo rótulo de botão e todo valor de visor eram um ponto
	# cego do teste.
	_texto_cabendo(porta, visor.position.y + 43.0, 25, Paleta.TINTA, visor.size.x - 72.0, visor.position.x + 46.0)

	Compat.circulo(self, Vector2(126.0, 1452.0), 4.0, cor, true, -1.0, true)
	_texto_cabendo(serial_status, 1459.0, 14, Paleta.para_texto(cor), 822.0, 140.0)
	_texto(
		(
			"BUSCA AUTOMÁTICA — reconecta sozinho"
			if porta_configurada.empty()
			else "PORTA PREFERENCIAL — reconecta sozinho"
		),
		r.end.y + 27.0, 13, Paleta.TINTA_FRACA,
		Compat.CENTRO, r.position.x, r.size.x
	)

## A RÉGUA DOS OITO NÍVEIS, na largura de cada um.
##
## Ela é de LEITURA: as faixas são fixas e não há o que arrastar aqui. O
## que ela mostra é a desproporção — os quatro níveis de cima ocupam um
## quinto da escala, e é vendo isso que o técnico entende por que quase
## ninguém chega ao topo, em vez de achar que a máquina está quebrada.
func _regua_dos_niveis(rect: Rect2) -> void:
	var teto = float(GameDef.SCORE_MAX + 1)
	for nivel in ScoreTier.NIVEIS:
		var x0 = rect.position.x + rect.size.x * (float(nivel["min"]) / teto)
		var x1 = rect.position.x + rect.size.x * (float(int(nivel["max"]) + 1) / teto)
		draw_rect(Rect2(x0, rect.position.y, x1 - x0, rect.size.y), nivel["cor"] as Color)
		if x1 - x0 > 96.0:
			# Preto sobre cor clara, branco sobre cor escura. A cor do
			# nível é dado de projeto e vai de creme a azul-acinzentado:
			# um contraste fixo apagaria metade dos nomes.
			var cor: Color = nivel["cor"]
			var tinta = Color.black if cor.get_luminance() > 0.55 else Color.white
			_texto(
				str(nivel["nome"]), rect.position.y + rect.size.y * 0.70, 14, tinta,
				Compat.CENTRO, x0, x1 - x0
			)
	draw_rect(rect, Paleta.CARTAO_BORDA, false, 2.0)
	# O teto da escala fica marcado à direita: é o único ponto da régua
	# que uma pessoa pode alcançar e não é uma faixa, é um alvo.
	_texto("9999", rect.end.y + 22.0, 15, Paleta.CREME, Compat.DIREITA, rect.position.x, rect.size.x)
	_texto("0000", rect.end.y + 22.0, 15, Paleta.TINTA_FRACA, Compat.ESQUERDA, rect.position.x, rect.size.x)

## Retângulo de cantos redondos. O Godot só desenha retângulo de canto
## vivo, e canto vivo em peça grande destoa do resto da tela — a placa,
## os cartões e os botões todos precisam da mesma família de formas.
##
## Por textura em "nove pedaços" quando há uma para o raio (build 120;
## ver `Formas`): um ou dois microssegundos, e não trinta.
func _placa(rect: Rect2, raio: float, cor: Color) -> void:
	if not Formas.placa(self, rect, raio, cor):
		Traco.poligono(self, _contorno_arredondado(rect, raio), cor)

## Os contornos já feitos, por retângulo e raio: os cartões pedem os mesmos
## a cada quadro.
var _contornos_feitos = {}

func _contorno_arredondado(rect: Rect2, raio: float) -> PoolVector2Array:
	var chave = [rect, raio]
	if _contornos_feitos.has(chave):
		return _contornos_feitos[chave]
	if _contornos_feitos.size() > 48:
		_contornos_feitos.clear()
	var pontos = _fazer_contorno_arredondado(rect, raio)
	_contornos_feitos[chave] = pontos
	return pontos

func _fazer_contorno_arredondado(rect: Rect2, raio: float) -> PoolVector2Array:
	var r = min(raio, min(rect.size.x, rect.size.y) * 0.5)
	var pontos = PoolVector2Array()
	var cantos = [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
	]
	# Os pontos de cada canto vêm do erro que se vê (ver `Lote.passos`): a
	# pílula de 84 px fica lisa com ~10, e não 16 — e cada ponto a menos é
	# conta a menos em todo quadro.
	var passos = Lote.passos(r, 0.25)
	for c in cantos:
		var meio: Vector2 = c[0]
		var a0: float = c[1]
		for i in range(passos + 1):
			var a = a0 + float(i) / float(passos) * PI * 0.5
			pontos.append(meio + Vector2(cos(a), sin(a)) * r)
	return pontos

func _photo_texture(path: String) -> Texture:
	if path.empty():
		return null
	if _photo_cache.has(path):
		return _photo_cache[path] as Texture
	if not Compat.existe(path):
		return null
	# NÃO DECODIFICADA AINDA: melhor um quadro sem foto (o contorno de
	# `_draw_avatar`) do que travar o quadro atual para decodificar na
	# hora. `_agendar_decodificacao` já deve ter posto isto a caminho;
	# se ainda não pôs (foto criada agora mesmo, fora do prewarm), põe.
	_agendar_decodificacao(path)
	return null

## Roda FORA da linha do jogo -- ver o comentário de `_fotos_decodificadas`.
##
## PODE CHEGAR CEDO DEMAIS: a foto do ranking agora é gravada em segundo
## plano por `camera_service.gd` (ver o comentário lá), e o prewarm daqui
## pode rodar antes de o arquivo existir. Por isso o "não encontrei"
## também é reportado -- com `false` em vez de uma imagem -- para
## `_colher_fotos_decodificadas` liberar uma NOVA tentativa, em vez de
## marcar este caminho como "em andamento" para sempre e nunca mais
## tentar de novo.
func _decodificar_foto(path: String) -> void:
	var imagem = false
	if Compat.existe(path):
		var candidata = Image.new()
		if candidata.load(ProjectSettings.globalize_path(path)) == OK and not candidata.is_empty():
			# As fotos são miniaturas na tabela (76 a 82 px na tela). Limita o
			# upload e a memória sem alterar o arquivo original; o resize
			# ocorre no worker. (`is_empty`, não `empty`: no Godot 3 a Image
			# não tem `empty()` e a foto nunca chegava à tabela.)
			var maior = int(max(candidata.get_width(), candidata.get_height()))
			if maior > FOTO_NA_TABELA:
				var fator = float(FOTO_NA_TABELA) / float(maior)
				candidata.resize(int(max(1, int(candidata.get_width() * fator))),
					int(max(1, int(candidata.get_height() * fator))), Image.INTERPOLATE_BILINEAR)
			imagem = candidata
	_mutex_fotos.lock()
	_fotos_decodificadas[path] = imagem
	_mutex_fotos.unlock()

## Põe uma foto na fila de decodificação, uma vez só por caminho.
##
## UMA FOTO POR VEZ. Antes cada foto ganhava a sua linha de processamento,
## todas ao mesmo tempo: com o ranking cheio eram vinte fotos sendo abertas
## juntas logo na abertura do jogo — na TV Box de 1 GB, um pico de memória
## que derrubava o launcher do Android e o próprio jogo. Agora há uma fila
## e uma linha só (`_andar_fila_de_fotos`, chamada todo quadro).
const FOTO_NA_TABELA = 256
var _fotos_em_andamento: Dictionary = {}
var _fila_de_fotos: Array = []
var _linha_da_foto: Thread = null
func _agendar_decodificacao(path: String) -> void:
	if path.empty() or _photo_cache.has(path) or _fotos_em_andamento.has(path):
		return
	_fotos_em_andamento[path] = true
	_fila_de_fotos.append(path)

func _andar_fila_de_fotos() -> void:
	if _linha_da_foto != null:
		if not Compat.terminou(_linha_da_foto):
			return
		Compat.esperar(_linha_da_foto)
		_linha_da_foto = null
	if _fila_de_fotos.empty():
		return
	var path = str(_fila_de_fotos.pop_front())
	_linha_da_foto = Compat.tarefa(self, "_decodificar_foto", [path])

## Chamada assim que uma pontuação entra no ranking: põe as fotos que
## ainda faltam no cache a caminho, com vários segundos de folga antes
## de a tabela do Top 20 precisar mostrá-las de verdade.
func _prewarm_fotos_do_ranking() -> void:
	for entry in ranking:
		_agendar_decodificacao(str(entry.get("photo_path", "")))

## Chamada todo quadro (barata: só olha se algo terminou). Cria a
## textura -- isso sim precisa ser na linha do jogo -- a partir da
## imagem que o pool de linhas já deixou pronta. Um `false` (arquivo
## ainda não gravado, ou corrompido) só libera o caminho para uma nova
## tentativa depois -- `_photo_texture` reagenda sozinho quando alguém
## pedir essa foto de novo.
func _colher_fotos_decodificadas() -> void:
	_andar_fila_de_fotos()
	_mutex_fotos.lock()
	if _fotos_decodificadas.empty():
		_mutex_fotos.unlock()
		return
	# A decodificação já acontece fora da linha principal; criar todas as
	# texturas prontas no mesmo quadro apenas transferia a travada para a
	# GPU. Publica uma por quadro e mantém as demais na fila.
	var path = str(_fotos_decodificadas.keys()[0])
	var imagem = _fotos_decodificadas[path]
	_fotos_decodificadas.erase(path)
	_mutex_fotos.unlock()
	_fotos_em_andamento.erase(path)
	if imagem is Image:
		_photo_cache[path] = Compat.textura(imagem)

func _draw_texture_cover(texture: Texture, rect: Rect2, alpha: float, mirror := false) -> void:
	if texture == null:
		return
	var source_size = texture.get_size()
	if source_size.x <= 0.0 or source_size.y <= 0.0:
		return
	var source = Rect2(Vector2.ZERO, source_size)
	var source_aspect = source_size.x / source_size.y
	var target_aspect = rect.size.x / rect.size.y
	if source_aspect > target_aspect:
		var wanted_width = source_size.y * target_aspect
		source.position.x = (source_size.x - wanted_width) * 0.5
		source.size.x = wanted_width
	else:
		var wanted_height = source_size.x / target_aspect
		source.position.y = (source_size.y - wanted_height) * 0.5
		source.size.y = wanted_height
	if mirror:
		Compat.transformar(self, _deslocamento + Vector2(rect.end.x, rect.position.y), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, rect.size), source, Color(1, 1, 1, alpha))
		Compat.transformar(self, _deslocamento, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(texture, rect, source, Color(1, 1, 1, alpha))

## O LUGAR DA FOTO QUE AINDA NÃO EXISTE.
##
## Um círculo amarelo sobre um trapézio roxo não lê como pessoa: lê como
## erro de desenho, e ainda por cima em duas cores que não são do tema.
## Aqui é uma silhueta de ombros e cabeça, na cor da moldura, com a
## mira de enquadramento por cima — a mesma que uma câmera mostra.
## Assim o quadro vazio diz "é aqui que o seu rosto vai aparecer".
## O LUGAR DA FOTO QUE AINDA NÃO EXISTE.
##
## Ele era um boneco de massa cheia num vinho forte, e vinte deles
## empilhados na tabela do Top 20 leem como uma parede marrom na frente
## do ranking — foi essa a queixa. O que a vaga precisa dizer é "aqui vai
## uma foto", e para isso basta um contorno: linha fina, sem miolo, na
## mesma cor do resto da moldura. Presente o bastante para não virar
## buraco, discreto o bastante para não competir com nada.
func _draw_avatar(rect: Rect2, alpha: float) -> void:
	draw_rect(rect, Compat.cor("120920", 0.70 * alpha))
	var center = rect.get_center()
	var unit = min(rect.size.x, rect.size.y)
	var tom = Compat.cor("50367d", 0.55 * alpha)

	# PEQUENO (a linha do TOP 20, um boneco por linha sem foto), ele é
	# duas texturas tingidas (build 120, ver `Formas`); grande (o visor da
	# pose), continua desenhado, com as cantoneiras sempre de 4 px.
	if rect.size.x <= 300.0 and is_equal_approx(rect.size.x, rect.size.y):
		draw_texture_rect(Formas.AVATAR_TRACO, rect, false, tom)
		draw_texture_rect(Formas.AVATAR_CANTOS, rect, false, Compat.cor(Paleta.AMBAR, 0.55 * alpha))
		return

	# Só o traço: cabeça e ombros em linha, sem massa.
	var lote = Lote.new()
	lote.anel(center + Vector2(0.0, -unit * 0.10), unit * 0.13, tom, unit * 0.035)
	lote.arco(center + Vector2(0.0, unit * 0.30), unit * 0.25, PI * 1.08, PI * 1.92, tom, unit * 0.035)

	# Cantoneiras de enquadramento, como as de um visor de câmera.
	var margem = unit * 0.10
	var braco = unit * 0.14
	var inicios = PoolVector2Array()
	var fins = PoolVector2Array()
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var canto = center + Vector2(sx * (rect.size.x * 0.5 - margem), sy * (rect.size.y * 0.5 - margem))
			inicios.append_array(PoolVector2Array([canto, canto]))
			fins.append_array(PoolVector2Array([canto - Vector2(sx * braco, 0.0), canto - Vector2(0.0, sy * braco)]))
	lote.segmentos(inicios, fins, Compat.cor(Paleta.AMBAR, 0.55 * alpha), 4.0)
	lote.descarregar(self)

func _draw_player_photo(rect: Rect2, path: String, alpha: float) -> void:
	var texture = _photo_texture(path)
	if texture == null:
		_draw_avatar(rect, alpha)
	else:
		_draw_texture_cover(texture, rect, alpha)
	draw_rect(rect, Compat.cor(Paleta.CIANO, alpha), false, 3.0)

## O aviso de operação ocupa o rodapé, e não o topo: no topo ele cairia
## em cima do cabeçalho, e no meio disputaria com o número.
## OS DOIS AVISOS QUE PRECISAM APARECER NA TELA DO JOGO, e não só na
## Central: sem eles a máquina não faz o que foi comprada para fazer, e
## quem está na frente dela não tem como saber por quê.
##
##   * a extensão da serial não carregou — sem ela NÃO HÁ Arduino: nem
##     botão, nem crédito, nem sensor. É o defeito que aparece só no
##     computador novo, porque no PC de quem desenvolve o .dll está
##     sempre lá;
##   * os acentos vieram duplicados — o arquivo foi corrompido na cópia,
##     e quem vê a tela procura o defeito na fonte durante horas.
##
## No rodapé, discretos, e só quando há o que dizer. Uma máquina em
## operação normal nunca os vê.
func _draw_alertas_graves() -> void:
	# Com a Central aberta o aviso sai: ele ficaria por baixo do rodapé
	# dela, e a própria Central já mostra o mesmo defeito por extenso.
	if central_aberta:
		return
	# SÓ NA ABERTURA. Na pose, no ringue e no resultado a caixa cobria o
	# veredito, os cartões dos socos e a frase — e o jogador não tem o que
	# fazer com "sem câmera" ou "motor do saco". O operador vê tudo na
	# abertura e na Central.
	if state != GameDef.State.IDLE or intro_active:
		return
	var recados: Array = []
	if not Versao.acentos_inteiros():
		recados.append(Versao.recado_do_estrago())
	if link != null and not link.available():
		recados.append("SEM CAMINHO ATÉ O ARDUINO — START, CRÉDITO E SENSOR MORTOS")
	# O MOTOR DO SACO: o motivo aparece também aqui, para quem não abre a
	# Central. Só depois que a placa se apresentou (a falta de placa já
	# tem o aviso dela) e só com o motor ligado.
	if saco.ligado and firmware_optico_identificado and link != null and link.is_open() \
			and animation_time - _motor_identificado_em > 6.0:
		var diag = _diagnostico_do_motor()
		if bool(diag[3]) or not str(diag[1]).empty():
			recados.append("MOTOR DO SACO: %s — VEJA NA CENTRAL, ABA SACO" % str(diag[0]))
	# Câmera é tratada na tela da pose com linguagem comum. O rodapé do jogo
	# nunca expõe DLL, pacote, backend ou instruções de manutenção ao jogador.
	if recados.empty():
		return
	var altura = 34.0 * float(recados.size()) + 16.0
	var caixa = Rect2(40.0, 1920.0 - altura - 8.0, 1000.0, altura)
	# Placa escura com letra âmbar: vermelho em cima do rodapé vermelho
	# some — o aviso tem de saltar do fundo, não se misturar a ele.
	draw_rect(caixa, Compat.cor("0c0615", 0.94))
	draw_rect(caixa, Paleta.AMBAR, false, 2.0)
	for i in range(recados.size()):
		_texto(
			recados[i], caixa.position.y + 26.0 + float(i) * 34.0, 17, Paleta.AMBAR,
			Compat.CENTRO, caixa.position.x, caixa.size.x
		)

## UMA BARRA DE ANDAMENTO. `quanto` vai de 0 a 1.
##
## Existe porque "está fazendo alguma coisa" e "travou" são a mesma
## imagem numa tela parada — e a diferença entre as duas é o que decide
## se o operador espera ou desliga a máquina no botão.
func _andamento(rect: Rect2, quanto: float, accent: Color) -> void:
	_cartao(rect, Paleta.VAZIO, Paleta.CARTAO_BORDA, 1.0, 0.0)
	var cheio = clamp(quanto, 0.0, 1.0) * rect.size.x
	if cheio > 1.0:
		draw_rect(Rect2(rect.position, Vector2(cheio, rect.size.y)), accent)

## A peça padrão da tela: retângulo branco com sombra e borda. Todo painel
## do jogo passa por aqui, então a "altura" das peças é a mesma em toda
## parte — e mudar a sombra do jogo inteiro é mudar uma função.
## A PLACA DO PAINEL DE LUTA: paralelogramo com aro de ouro, fundo
## escuro em degradê, vidro no alto e a borda na cor pedida. É o MESMO
## desenho das barras de vida — usado no START, nos painéis dos socos e na
## placa de créditos, para a tela inteira falar uma língua só.
## `acesa` (0..1) enche o fundo com a cor (o painel "chamando").
func _forma_da_placa(r: Rect2, inc: float, g: float) -> PoolVector2Array:
	return PoolVector2Array([
		Vector2(r.position.x + inc - g, r.position.y - g), Vector2(r.end.x + g, r.position.y - g),
		Vector2(r.end.x - inc + g, r.end.y + g), Vector2(r.position.x - g, r.end.y + g),
	])

func _placa_arcade(r: Rect2, cor: Color, alpha := 1.0, acesa := 0.0) -> void:
	if alpha <= 0.01:
		return
	var inc = min(22.0, r.size.y * 0.22)
	var ouro = ArenaQuadro.OURO
	var ouro_e = ArenaQuadro.OURO_ESC
	draw_colored_polygon(_forma_da_placa(r, inc, 12.0), Color(0, 0, 0, 0.45 * alpha))
	draw_polygon(_forma_da_placa(r, inc, 6.0), PoolColorArray([
		Compat.cor(ouro, alpha), Compat.cor(ouro, alpha), Compat.cor(ouro_e, alpha), Compat.cor(ouro_e, alpha)]))
	var topo = Color("241440").linear_interpolate(cor, 0.55 * acesa)
	var base = Color("0c0615").linear_interpolate(cor.darkened(0.45), 0.55 * acesa)
	draw_polygon(_forma_da_placa(r, inc, 0.0), PoolColorArray([
		Compat.cor(topo, alpha), Compat.cor(topo, alpha), Compat.cor(base, alpha), Compat.cor(base, alpha)]))
	# vidro: faixa clara na metade de cima
	var meio = r.position.y + r.size.y * 0.46
	var d = inc * (meio - r.position.y) / r.size.y
	draw_polygon(PoolVector2Array([
		Vector2(r.position.x + inc, r.position.y), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - d, meio), Vector2(r.position.x + inc - d, meio),
	]), PoolColorArray([Color(1, 1, 1, 0.14 * alpha), Color(1, 1, 1, 0.05 * alpha),
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
	var contorno: PoolVector2Array = _forma_da_placa(r, inc, 0.0)
	contorno.append(contorno[0])
	Lote.borda(self, contorno, Compat.cor(cor, 0.95 * alpha), 3.0)

func _cartao(rect: Rect2, fundo_c: Color, borda: Color, alpha := 1.0, largura_borda := 2.0) -> void:
	draw_rect(Rect2(rect.position + Vector2(0, 4.0), rect.size), Compat.cor(Paleta.SOMBRA, Paleta.SOMBRA.a * alpha))
	draw_rect(rect, Compat.cor(fundo_c, fundo_c.a * alpha))
	if largura_borda > 0.0:
		draw_rect(rect, Compat.cor(borda, borda.a * alpha), false, largura_borda)

## Botão: colorido e cheio quando ativo, branco com borda colorida quando
## não. Num tema claro é o PREENCHIMENTO que marca o estado ligado —
## borda mais grossa sozinha não se lê de longe.
##
## `desligado` desbota o botão enquanto ele não aceita clique. Um botão
## que não responde precisa PARECER que não responde: se continuar com a
## cara de sempre, o operador clica de novo, e de novo, e conclui que a
## máquina travou — bem na hora em que ela está trabalhando.
func _botao(rect: Rect2, texto: String, ativo: bool, accent: Color, tamanho: int, desligado := false) -> void:
	var cor = Paleta.tinta_clara(accent, 0.45) if desligado else accent
	var fundo_c = cor if ativo else Paleta.CARTAO
	var tinta = Paleta.texto_sobre(fundo_c, Paleta.CARTAO if ativo else Paleta.para_texto(cor))
	if desligado:
		tinta = Paleta.TINTA_LEVE
	draw_rect(Rect2(rect.position + Vector2(0, 3.0), rect.size), Paleta.SOMBRA)
	draw_rect(rect, fundo_c)
	draw_rect(rect, Compat.cor(cor, 0.9), false, 2.0)
	_texto_cabendo(
		texto, rect.position.y + rect.size.y * 0.68, tamanho, tinta,
		rect.size.x - 20.0, rect.position.x + 10.0
	)

## Despacha o ícone pelo nome. Um `match` num lugar só evita que cada
## chamada precise saber de qual arquivo o desenho vem.
func _icone(nome: String, centro: Vector2, raio: float, cor: Color) -> void:
	match nome:
		"trofeu":
			Icones.trofeu(self, centro, raio, cor)
		"luva":
			Icones.luva(self, centro, raio, cor)
		"ficha":
			Icones.ficha(self, centro, raio, cor)
		"raio":
			Icones.raio_eletrico(self, centro, raio, cor)
		"alvo":
			Icones.alvo(self, centro, raio, cor)
		"botao":
			Icones.botao(self, centro, raio, cor)
		"estrela":
			Icones.estrela(self, centro, raio, cor)

# ---------------------------------------------------------------- texto
## Todo texto da tela passa por aqui. `y` é a LINHA DE BASE, que é como o
## Godot desenha — e é por isso que as bandas do topo do arquivo falam em
## linha de base e não em topo de caixa.
## ------------------------------------------------------------------
## A AUDITORIA DE LAYOUT.
##
## "Nenhum texto pode tapar o outro" não é uma regra que se cumpre
## olhando: são quatro páginas de Central, dezenas de rótulos, e basta
## alguém acrescentar uma linha para empurrar outra por baixo de um
## cartão. Já aconteceu duas vezes neste arquivo, e nas duas o defeito só
## apareceu numa foto da tela.
##
## Ligando esta bandeira, todo texto desenhado registra o RETÂNGULO que
## ocupa de fato — largura medida na fonte, altura do topo da maiúscula à
## barriga da minúscula. `tests/test_central_legivel.gd` percorre as
## páginas, liga isto e falha se dois retângulos se cruzarem.
##
## Ela fica DESLIGADA no jogo e não custa nada: uma comparação por texto.
var auditoria_de_layout = false
## Liga enquanto o MIOLO que rola está sendo desenhado. O cabeçalho e o
## rodapé da Central são repintados opacos por cima dele: uma linha que
## caia fora da janela não é lida por ninguém, e acusá-la seria apontar
## um defeito que não existe — ao mesmo tempo em que os botões do rodapé,
## esses sim sempre visíveis, precisam continuar sendo medidos.
var _auditando_o_miolo = false
var auditoria: Array = []

func _anotar_texto(
	texto: String, y: float, corpo: int, alinhamento: int, x: float, largura: float
) -> void:
	if texto.strip_edges().empty():
		return
	var medida = Compat.medida(fonte_texto, texto, corpo)
	var esquerda = x
	if alinhamento == Compat.CENTRO:
		esquerda = x + (largura - medida.x) * 0.5
	elif alinhamento == Compat.DIREITA:
		esquerda = x + largura - medida.x
	# `y` é a LINHA DE BASE, e não o topo: o retângulo sobe pelo ascendente
	# e desce pelo descendente. Tratar `y` como topo — o erro natural —
	# daria uma caixa deslocada para baixo por quase um corpo inteiro, e a
	# auditoria acusaria sobreposições que não existem enquanto deixaria
	# passar as que existem.
	var acima = Compat.ascent(fonte_texto, corpo)
	# Godot 3: a fonte é um DynamicFontData; o descendente sai da altura.
	var abaixo = Compat.altura(fonte_texto, corpo) - acima
	if _auditando_o_miolo and (y - acima < CENTRAL_TOPO or y + abaixo > CENTRAL_BASE):
		# Fora da janela que rola: as faixas opacas cobrem esta linha
		# inteira. Ela volta à vista quando o operador rolar a página, e
		# aí já não há faixa nenhuma sobre ela.
		return
	auditoria.append({
		"rect": Rect2(esquerda, y - acima, medida.x, acima + abaixo),
		"texto": texto, "corpo": corpo,
	})

func _texto(
	texto: String, y: float, tamanho: int, cor: Color,
	alinhamento := Compat.CENTRO, x := MARGEM, largura := LARGURA_UTIL
) -> void:
	var corpo = _corpo(tamanho)
	if auditoria_de_layout:
		_anotar_texto(texto, y, corpo, alinhamento, x, largura)
	Compat.texto(self, fonte_texto, Vector2(x, y), texto, alinhamento, largura, corpo, cor)

## COMPENSAÇÃO DE ALTURA ENTRE AS DUAS LETRAS.
##
## "Tamanho 26" no Godot é a altura da CAIXA da fonte, não a altura da
## letra. A maiúscula da Bungee ocupa 0,720 dessa caixa; a da Saira
## Condensed, 0,688 (medido nas próprias tabelas dos arquivos). Pedir 26
## nas duas desenharia letras de alturas diferentes, e todas as posições
## desta tela foram acertadas com a altura da Bungee.
##
## Este fator devolve a altura: 0,720 / 0,688. Ele NÃO é um "deixa maior
## porque ficou pequeno" — é a conta que faz 26 continuar valendo 26.
const CAIXA_LEITURA = 1.047

## O PISO DO CORPO DE LETRA.
##
## Havia texto a 14 e a 15 px numa tela de 1080 de largura, vista de pé,
## a um metro e meio de distância. Isso não é letra miúda: é letra que
## não se lê, e a pessoa desiste antes de tentar. Dezoito é o menor corpo
## em que a Saira Condensed ainda separa o "0" do "O" nessa distância —
## abaixo disso não adianta melhorar o desenho, tem de crescer.
##
## Quem pede menos que o piso recebe o piso. É por isso que existe um
## piso e não uma revisão de cada chamada: com quarenta lugares pedindo
## tamanho, a próxima linha escrita com 14 voltaria a ser ilegível.
const CORPO_MINIMO = 20

## A ESCALA TIPOGRÁFICA — E POR QUE ELA PRECISA EXISTIR.
##
## Contados, havia TRINTA corpos de letra diferentes pedidos pela tela:
## 13, 14, 15, 16, 18, 20, 22, 24, 25, 26, 28, 30, 32, 34, 36, 38, 42, 44,
## 46, 50, 52, 54, 56, 58, 62, 72, 88, 96, 100, 104… Nenhum deles se
## relaciona com o vizinho; cada um nasceu de um ajuste solto num dia
## diferente. É exatamente isso que dá a impressão de "coisas novas que
## não estão uniformes": 15 e 16 são o MESMO tamanho para o olho, mas os
## dois juntos na mesma tela leem como desalinho, não como hierarquia.
##
## Uma escala resolve com poucos degraus, cada um claramente diferente do
## anterior. Esta cresce a cerca de 1,25× por passo — o intervalo em que
## dois tamanhos vizinhos se distinguem sem brigar:
##
##   MIÚDO 20 · APOIO 25 · RÓTULO 31 · CORPO 39 · DESTAQUE 48
##   TÍTULO 60 · CARTAZ 75 · PLACAR 94 · HERÓI 118
##
## COMO ELA É APLICADA SEM REESCREVER CENTO E CINQUENTA CHAMADAS. Todo
## texto do jogo passa por `_corpo`, e é aqui que o tamanho pedido é
## ENCAIXADO no degrau mais próximo. Um 15 e um 16 viram os dois 20; um 34
## e um 36 viram os dois 39. A tela inteira passa a falar em nove
## tamanhos, e uma linha nova escrita com um número solto continua caindo
## na escala sozinha — que é o único jeito de isto não se desfazer na
## próxima alteração.
const ESCALA = [20, 25, 31, 39, 48, 60, 75, 94, 118]

func _corpo(tamanho: int) -> int:
	var pedido = tamanho if fonte_texto == fonte else int(round(float(tamanho) * CAIXA_LEITURA))
	return _encaixar_na_escala(int(max(CORPO_MINIMO, pedido)))

## O degrau mais próximo, por distância relativa — em tipografia o que o
## olho compara é a RAZÃO entre dois tamanhos, não a diferença: de 20 para
## 25 é o mesmo salto que de 75 para 94.
func _encaixar_na_escala(tamanho: int) -> int:
	var melhor: int = ESCALA[0]
	var menor_erro = 1.0e30
	for degrau in ESCALA:
		var erro: float = abs(log(float(tamanho) / float(degrau)))
		if erro < menor_erro:
			menor_erro = erro
			melhor = degrau
	# Acima do maior degrau a escala não manda: o placar herói e os
	# números gigantes do impacto são desenhados no tamanho que couber na
	# largura da tela, e encaixá-los aqui os encolheria à toa.
	return int(max(melhor, tamanho)) if tamanho > int(ESCALA[ESCALA.size() - 1]) else melhor

## O CACHE DE `_tamanho_que_cabe`.
##
## Esta tela inteira é desenhada à mão, num `_draw()` só, chamado TODO
## quadro — e antes disso aqui era recalculado todo quadro também, para
## todo texto que encolhe: até a palavra "CALIBRAÇÃO", que nunca muda de
## letra nem de largura entre um quadro e o outro, media de novo a cada
## quadro. Cada medição é uma busca linear que pode chegar a quarenta e
## poucas chamadas a `get_string_size`, e a primeira vez que a fonte vê um
## tamanho novo ela ainda desenha o glifo (rasteriza), o que custa muito
## mais que uma medição comum. Era exatamente esse custo, repetido sem
## necessidade a cada quadro, que travava a entrada da tabela de
## classificação e a montagem do letreiro na abertura.
##
## A chave inclui o texto, o teto de tamanho, a largura disponível e a
## fonte usada: as quatro coisas de que o resultado da busca depende. Só
## se elas mudarem — outro placar, outra frase — o cálculo roda de novo.
## Um teto de entradas evita que a máquina, ligada o dia inteiro, acumule
## uma entrada por número de placar diferente para sempre: numa arcada o
## conjunto de textos é pequeno e se repete, então limpar de vez em quando
## custa perto de nada.
const CACHE_TAMANHO_TETO = 400
var _cache_tamanho: Dictionary = {}

## O maior corpo, até `tamanho_max`, em que o texto ainda cabe na
## largura. Sem isso, "PESO-PESADO" a 96 px sai pelos dois lados da tela
## e "FRACO!" fica pequeno demais no mesmo lugar.
func _tamanho_que_cabe(texto: String, tamanho_max: int, largura: float, letra: Resource = null) -> int:
	var usada: Resource = letra if letra != null else fonte
	var chave = [texto, tamanho_max, largura, usada]
	var em_cache = _cache_tamanho.get(chave)
	if em_cache != null:
		return em_cache

	# A MAIORIA DOS TEXTOS JÁ CABE NO TETO PEDIDO — um rótulo curto como
	# "PONTOS" a 30 px nunca precisou encolher, e pedia a mesma busca de
	# quem precisa. Medir uma vez no teto e só então decidir resolve o
	# caso comum com UMA chamada, não quarenta.
	var tamanho = tamanho_max
	var medido = Compat.medida(usada, texto, tamanho).x
	if medido > largura and medido > 0.0:
		# NÃO COUBE: em vez de descer de dois em dois a partir do teto, a
		# largura medida dá uma ESTIMATIVA direta de quanto encolher — a
		# largura do texto cresce quase linearmente com o corpo da letra.
		# Um chute perto do alvo mais um ajuste fino substitui a busca
		# inteira por poucas chamadas, e o efeito é o mesmo de sempre:
		# encolhido só o necessário para caber.
		tamanho = int(floor(float(tamanho_max) * largura / medido))
		tamanho = int(clamp(tamanho, 10, tamanho_max))
		tamanho -= tamanho % 2
		# O chute pode errar para os dois lados (a fonte não é
		# perfeitamente linear), então o ajuste fino cobre os dois: sobe
		# se o chute encolheu demais, desce se ainda não coube.
		while tamanho < tamanho_max and Compat.medida(usada, texto, tamanho + 2).x <= largura:
			tamanho += 2
		while tamanho > 10 and Compat.medida(usada, texto, tamanho).x > largura:
			tamanho -= 2

	if _cache_tamanho.size() >= CACHE_TAMANHO_TETO:
		_cache_tamanho.erase(_cache_tamanho.keys()[0])
	_cache_tamanho[chave] = tamanho
	return tamanho

## LETRA DE FLIPERAMA. Três passadas sobre a mesma palavra:
##
##   1. um contorno MUITO grosso, quase preto — é ele que segura a letra
##      sobre qualquer fundo, e é o que separa um letreiro de arcade de
##      um texto colorido qualquer;
##   2. a mesma palavra alguns pixels ACIMA, num tom claro: o que sobra
##      aparecendo por cima da borda vira o brilho do topo da letra, o
##      truque que dá volume sem precisar de degradê (o Godot desenha
##      texto de uma cor só);
##   3. o preenchimento, na cor da vez.
##
## Com `halo`, entra antes de tudo um contorno largo e transparente na
## cor de destaque — a luz que a letra joga no que está atrás dela.
func _letreiro(
	texto: String, pos: Vector2, tamanho: int, cor: Color,
	halo := Color(0, 0, 0, 0), letra: Resource = null
) -> void:
	var usada: Resource = letra if letra != null else fonte
	if halo.a > 0.001:
		Compat.contorno(self, usada, pos, texto, Compat.ESQUERDA, -1, tamanho, int(tamanho * 0.34), halo)
	# O CONTORNO ACOMPANHA O CORPO DA LETRA, e não o tamanho pedido.
	#
	# Um contorno de 17% do corpo é o que dá presença a PUNCH a 144 px.
	# Nos 22 px de um rótulo esse mesmo 17% engorda quatro pixels em cada
	# lado de um traço que tem três de largura: o contorno come a letra e
	# sobra a mancha. Abaixo de 34 px o contorno passa a ser fino e fixo,
	# apenas o bastante para descolar a letra do fundo.
	var grossura = int(max(6, int(tamanho * 0.17))) if tamanho >= 34 else int(max(3, int(tamanho * 0.11)))
	Compat.contorno(self, usada, pos, texto, Compat.ESQUERDA, -1, tamanho, grossura, Compat.cor(Paleta.CONTORNO, cor.a))
	# O realce de topo também é coisa de letra grande: a 22 px ele vira
	# uma segunda cópia deslocada meio pixel, que é a definição de borrão.
	if tamanho >= 34:
		var realce = Compat.cor(cor.lightened(0.42), cor.a)
		Compat.texto(self, usada, pos - Vector2(0.0, tamanho * 0.055), texto, Compat.ESQUERDA, -1, tamanho, realce)
	Compat.texto(self, usada, pos, texto, Compat.ESQUERDA, -1, tamanho, cor)

## OS TRÊS PAPÉIS DE TEXTO DA TELA DE JOGO.
##
## Antes cada linha escolhia o seu corpo na hora — 25, 26, 30, 32, 34, 46
## — e metade delas era `draw_string` cru, sem contorno, sobre um painel
## que muda de cor a cada faixa. O resultado era uma tela com sete
## tamanhos e dois acabamentos diferentes, e é isso que faz uma tela
## parecer amadora, mesmo quando cada peça sozinha está certa.
##
## Agora há três papéis e nada mais:
##
##   TÍTULO  o que a pessoa lê de longe. Letreiro com contorno e halo,
##           igual ao da abertura — é a mesma tipografia do cartaz.
##   RÓTULO  o que nomeia um número: "CALCULANDO", "PONTOS". Sempre 26,
##           sempre com contorno, porque ele cai sobre o painel escuro,
##           sobre a faixa vermelha e sobre o clarão do soco.
##   APOIO   a letra miúda de quem quiser conferir. Sempre 22.
##
## Todos com o mesmo contorno da abertura: é isso que "uniformiza com as
## iniciais" de verdade, e não só igualar o corpo da letra.
## A Saira Condensed é um terço mais estreita que a Bungee (0,474 contra
## 0,712 de largura média na maiúscula). Essa largura devolvida é o que
## permite subir o corpo dos dois papéis sem que nada estoure a linha: a
## tela ganha letra maior E linha mais curta ao mesmo tempo, que é o que
## faltava para ler de longe.
const CORPO_ROTULO = 31
const CORPO_APOIO = 25

func _rotulo(texto: String, y: float, cor: Color) -> void:
	_letreiro_centrado(texto, y, _corpo(CORPO_ROTULO), cor, fonte_texto)

func _apoio(texto: String, y: float, cor: Color) -> void:
	_letreiro_centrado(texto, y, _corpo(CORPO_APOIO), cor, fonte_texto)

## A MARCA DA CASA, DESENHADA E NÃO ESCRITA.
##
## Escrever "LAZER & SPORT GAMES" com a fonte do jogo não é a marca: é
## uma frase com o nome da marca. O alvo com o dardo é o que se reconhece
## a três metros, antes de conseguir ler qualquer coisa — e é ele que
## está no adesivo do gabinete, no cartão e na fachada.
##
## `y` é o TOPO do logotipo, e não a linha de base: aqui não há linha de
## base, há uma imagem com altura própria.
func _marca_da_casa(y: float, altura: float, alpha := 1.0) -> void:
	if logo == null:
		# Sem o arquivo, a frase volta — uma abertura sem marca nenhuma
		# seria pior do que uma abertura com a marca escrita.
		_texto("LAZER & SPORT GAMES", y + altura * 0.72, 28, Compat.cor(Paleta.CIANO, alpha))
		return
	Logos.desenhar(self, "lazersport", Vector2(540.0, y + altura * 0.5), altura, alpha)

## A MARCA DA CASA À DIREITA, discreta, na linha `y`.
##
## Ela NÃO entra na tela de contagem com o número grande: ali a atenção
## tem de ir para o 3-2-1 e para a câmera, e uma marca ao lado é uma
## segunda coisa pedindo o olho no segundo em que a pessoa está se
## ajeitando para a foto.
## A MARCA LATERAL É DESENHADA POR ÚLTIMO (em `_draw`, depois de efeitos e
## partículas): aqui só se anota onde ela vai. Nada passa por cima dela, e
## ela nunca fica menor que 90 px — abaixo disso a marca vira borrão.
var _marca_pedida = {}

## A altura da marca Lazer & Sport (até a build 203 eram 90 px e meio
## transparente; até a 121, 160 px). Build 122: 200 px, a versão pronta da
## logo nesse tamanho (`Logos`), pixel por pixel.
const MARCA_ALTURA := 200.0
## NA LUTA A MARCA FICA NO ALTO, À DIREITA (build 122), logo abaixo da vida
## do adversário: com 200 px no canto de baixo ela batia nas chamadas
## centrais ("SOQUE AGORA!", o nível do golpe). No alto ela faz par com o
## mostrador do impacto, à esquerda, e não cobre o lutador.
const MARCA_NA_LUTA_Y := 272.0

func _marca_lateral(y: float, alpha := 0.85, altura := 96.0) -> void:
	_marca_pedida = {"y": y, "alpha": alpha, "altura": max(altura, 90.0)}

func _draw_marca_pedida() -> void:
	if _marca_pedida.empty():
		return
	var altura: float = _marca_pedida["altura"]
	# Canto de baixo à direita, dentro da tela, com margem (curta: a marca
	# grande desce até perto da borda e não encosta na chamada de cima).
	var y = min(float(_marca_pedida["y"]), TELA.y - altura - 8.0)
	Logos.desenhar(self, "lazersport", Vector2(1040.0, y), altura, float(_marca_pedida["alpha"]), 1)
	_marca_pedida = {}

## Letreiro centrado na largura útil, sem encolher: o corpo dos rótulos é
## fixo de propósito, e um rótulo que não cabe é um rótulo comprido
## demais, não um rótulo que precisa diminuir.
func _letreiro_centrado(texto: String, y: float, tamanho: int, cor: Color, letra: Resource = null) -> void:
	var usada: Resource = letra if letra != null else fonte
	var medida = Compat.medida(usada, texto, tamanho)
	_letreiro(texto, Vector2(540.0 - medida.x * 0.5, y), tamanho, cor, Color(0, 0, 0, 0), usada)

## Letreiro centrado numa largura, encolhendo até caber.
func _texto_intro(texto: String, y: float, tamanho_visual: float, corpo_fixo: int, cor: Color, x := 60.0) -> void:
	# Rasteriza sempre o mesmo corpo. Só os vértices mudam durante o pouso.
	var fator = tamanho_visual / float(corpo_fixo)
	var base = Compat.t2d(0.0, Vector2.ONE * zoom_impacto, 0.0, _deslocamento + ALVO_DO_SOCO - ALVO_DO_SOCO * zoom_impacto)
	var local = Compat.t2d(0.0, Vector2.ONE * fator, 0.0, Vector2(x + 480.0, y))
	Compat.transformar_matriz(self, base * local)
	var medida = Compat.medida(fonte, texto, corpo_fixo)
	_letreiro(texto, Vector2(-medida.x * 0.5, 0.0), corpo_fixo, cor, Compat.cor(cor, cor.a * 0.28))
	Compat.transformar_matriz(self, base)

func _texto_arcade(texto: String, y: float, tamanho_max: int, cor: Color, largura: float, x := MARGEM) -> void:
	var tamanho = _tamanho_que_cabe(texto, tamanho_max, largura * 0.94)
	var medida = Compat.medida(fonte, texto, tamanho)
	_letreiro(texto, Vector2(x + (largura - medida.x) * 0.5, y), tamanho, cor, Compat.cor(cor, 0.28))

## A AUDITORIA PRECISA VER ESTA FUNÇÃO TAMBÉM.
##
## Enquanto ela desenhou direto, o teste de legibilidade tinha um ponto
## cego do tamanho da Central: TODO rótulo de botão e TODO valor de
## stepper sai por aqui, e nenhum deles passava por `_texto`. O primeiro
## defeito que isso escondeu foi na página nova — o botão TENTAR DE NOVO
## cobrindo, por inteiro, a linha que diz onde o saco está.
func _texto_cabendo(texto: String, y: float, tamanho_max: int, cor: Color, largura: float, x := MARGEM) -> void:
	var corpo = _tamanho_que_cabe(texto, _corpo(tamanho_max), largura, fonte_texto)
	Compat.texto(self, fonte_texto, Vector2(x, y), texto, Compat.CENTRO, largura, corpo, cor)
	if auditoria_de_layout:
		_anotar_texto(texto, y, corpo, Compat.CENTRO, x, largura)
