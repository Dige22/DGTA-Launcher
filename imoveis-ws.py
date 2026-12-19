# Instala o Wardrobe Studio (guarda-roupa do pacote "Imoveis") sem as janelas de escolher pasta. Chamado pelo
# instalar-imoveis.ps1 com o python que vem no zip do Wardrobe Studio:
#   python.exe -I -B imoveis-ws.py <pasta setup do zip> <pasta mods do motor> <pasta do jogo>
# - as pastas vem do launcher (o motor do DGTA usa bin\mods e o larp.exe renomeado, que o setup nao acha sozinho)
# - o Homestead foi posto direto em mods (homestead.dll, sem o HomesteadStart.dll do instalador dele): diz ao setup
#   que ele esta la, para a linha Wardrobe ir para Pausa > Jogo e a linha Homestead continuar no menu
# - responde "sim" as perguntas; cada etapa continua mostrando o que vai fazer
import builtins, os, sys

# sem janela a saida vai para um arquivo: letra que ele nao conhece vira "?" em vez de parar a instalacao
for s in (sys.stdout, sys.stderr):
    if s: s.reconfigure(errors='replace')

SETUP, MODS, GAME = sys.argv[1:4]
sys.path.insert(0, SETUP)
import easy
import setup as S

if not os.path.isfile(os.path.join(MODS, 'ViceHook.dll')): sys.exit('falta o ViceHook.dll na pasta de mods')
if not os.path.isfile(os.path.join(GAME, S.EXE)): sys.exit('a pasta do jogo nao tem o ' + S.EXE)
easy.mods_folder = lambda: MODS
easy.game_folder = lambda mods, given=None: GAME
if os.path.isfile(os.path.join(MODS, 'homestead.dll')):
    S.homestead_start = lambda mods: os.path.join(MODS, 'homestead.dll')


def sim(q):
    print(q + ' -> sim (DGTA Launcher)', flush=True)
    return True


easy.yes = sim


# nao ha quem responda: uma pergunta que sobrar vira erro, em vez de esperar para sempre
def sem_resposta(q=''):
    sys.exit('o instalador pediu uma resposta: ' + q.strip())


builtins.input = sem_resposta
sys.argv = ['easy.py', 'install']
sys.exit(easy.main())
