# DGTA Launcher

Launcher para jogar o GTA VI (arquivos de Xbox) pelo **CNF / larp** ([LarpCity](https://github.com/larpcity/larp)) no PC.

O que ele faz:

- Limpa a RAM antes de abrir o jogo (modos Normal / Fechar tudo / Fechar tudo menos RivaTuner).
- Abre o CNF como Series S usando a placa NVIDIA.
- Conta o tempo de jogo e guarda um histórico com o diagnóstico de FPS de cada partida.
- Escolhe o modo de controle (automático, controle ou teclado e mouse) e configura as teclas.
- Atalhos no D-pad do controle (tocar 3x: primeira pessoa, menu do CNF, tela cheia).
- Procura, baixa e instala atualizações do CNF. O download pode ser automático, mas a instalação é sempre você quem decide.
- Sabe atualizar ele mesmo: em **Atualizações > Atualizar launcher** ele baixa a versão nova deste repositório, guarda um backup em `dados\launcher-backup` e reabre. Suas configurações não são mexidas.

> O jogo e o CNF **não** vêm aqui. Este repositório tem só o launcher.

## O que precisa antes

1. Windows 10/11 com placa NVIDIA (o perfil padrão é "Series S • NVIDIA").
2. Os arquivos do jogo numa pasta, por exemplo `C:\Jogos\GTA6.Xbox.v1.0.2.1`.
3. O CNF instalado e funcionando numa pasta **`C:\Jogos\CNF-Larp-vX.Y.Z`** (exemplo: `C:\Jogos\CNF-Larp-v1.2.4`).
   Baixe o `larp-...-windows-FULL.zip` em https://github.com/larpcity/larp/releases, extraia com esse nome
   e rode o `configure.cmd` uma vez para indicar a pasta do jogo (isso cria o `game-dir.txt`).

O launcher usa sozinho a pasta `CNF-Larp-v*` mais nova que estiver em `C:\Jogos`.

**Sem CNF instalado?** O launcher mesmo instala: abra ele, vá em **Atualizações > Instalar** e escolha a pasta do jogo.
Ele usa o zip do CNF que estiver em `C:\Jogos\CNF-Launcher\cnf\` ou baixa a versão mais nova do GitHub da LarpCity.

**Mandar para um amigo com o CNF junto:** rode o `criar-pacote-amigo.ps1`. Ele cria `DGTA-Launcher-para-amigo.zip` na área de trabalho,
com o launcher, o zip do CNF da pasta `cnf\` e um `LEIA-ME.txt`. Suas configurações e histórico não vão junto.

## Instalação

**Jeito fácil:** baixe o `DGTA-Launcher-Instalador.exe` deste repositório e dê dois cliques. Ele instala o launcher em `C:\Jogos\CNF-Launcher`, cria os atalhos e, se não tiver CNF, instala o CNF (usa o `larp-vX.Y.Z-windows-FULL.zip` que estiver na mesma pasta do instalador, ou baixa do GitHub da LarpCity). Também oferece ajustar a memória virtual.
O código do instalador está em `instalador\` (compile com `instalador\compilar-instalador.ps1`). O guia completo para quem vai instalar é o `COMO-INSTALAR.html`.

**Jeito manual:**

1. Clique em **Code > Download ZIP** aqui no GitHub e extraia para `C:\Jogos\CNF-Launcher`.
2. Copie tudo da pasta `para-a-pasta-do-CNF` para dentro da pasta do CNF
   (ao lado do `configure.cmd`), mantendo a subpasta `bin`:
   - `series-s-nvidia.cmd`: abre o jogo como Series S na placa NVIDIA.
   - `controle-f7.ps1`: atalhos do D-pad, mira por clique e mira de perto automática.
   - `bin\xinput1_4.dll`: deixa o ajudante apertar o R3 do controle (mira de perto em primeira pessoa).
     Ela só repassa o controle para a DLL do Windows e acrescenta o R3 quando o ajudante pede.
     O código está em `xinput-r3` (compile com `compilar-xinput.ps1`). Para tirar, basta apagar o arquivo.
3. Crie um atalho na área de trabalho para o `Abrir-Launcher.vbs` e, se quiser, use o `icone.ico` como ícone.
4. Abra pelo atalho. As configurações e o histórico ficam em `C:\Jogos\CNF-Launcher\dados` (a pasta é criada sozinha).

Opcional:

- **`instalar-tarefa-overlay.ps1`**: rode uma vez como administrador. Ele permite que o launcher feche o MSI Afterburner e o RivaTuner antes de jogar. Para desfazer, use o `remover-tarefa-overlay.cmd`.
- **Placa NVIDIA:** se o jogo abrir na placa integrada, vá em Configurações do Windows > Sistema > Tela > Elementos gráficos, adicione o `bin\larp.exe` do CNF e escolha **Alto desempenho**.

## Se o Windows bloquear

Arquivos baixados da internet podem vir bloqueados. Abra o PowerShell na pasta do launcher e rode este comando:

```powershell
Get-ChildItem -Recurse | Unblock-File
```

O `vigia.exe` é compilado a partir do `vigia.cs`. Se preferir gerar o seu, rode o `compilar-vigia.ps1`.
