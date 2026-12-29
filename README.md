# Haycan

Programa para Windows que instala drivers e programas e aplica presets, tudo em uma janela só.

- **Drivers:** detecta processador, placa-mãe e placa de vídeo e instala os drivers oficiais (NVIDIA, AMD, Intel e Windows Update).
- **Programas:** instala os programas escolhidos, a maioria pelo winget.
- **Presets:** perfil NVIDIA do Counter-Strike 2, OBS, Discord, Steam, Process Lasso, Winhance e plano de energia.
- **Debloat:** escolhe o que desligar ou ajustar no Windows (privacidade, IA, jogos, serviços, aparência). O botão Recomendado aplica o meu preset, menos desligar o VBS, sem precisar do Winhance.
- **Backup:** Premiere Pro, After Effects e autoexec do CS2.

## Como usar

1. Baixe o `Haycan.exe` em [Releases](https://github.com/haycanz/haycan/releases/latest).
2. Abra e aceite o pedido de administrador.

É só esse arquivo. Ao abrir, ele coloca o que precisa em `Arquivos de Programas\Haycan`. Quando sair uma versão nova, o programa avisa na Visão geral e atualiza pelo botão **Atualizar agora**.

## Gerar o executável

1. Mude o `$AppVersion` no começo do `HaycanOptimizer.ps1`.
2. Rode `powershell -ExecutionPolicy Bypass -File build.ps1`.
3. Publique uma release com a tag da mesma versão (ex.: `v1.1.0`) e anexe o `Haycan.exe`, com esse nome.

Para testar sem compilar, abra o `Iniciar.bat`.

## Avisos

- Os presets são configurações pessoais e substituem as suas. Faça backup do que quiser manter.
- Deixe marcada a opção de criar ponto de restauração.
- As temperaturas, o uso e o clock da GPU são lidos com o LibreHardwareMonitor (MPL 2.0, pasta `lib`). A temperatura da CPU precisa do driver PawnIO, que o programa só instala se você pedir. O clock da CPU vem dos contadores do Windows, sem driver.
- O programa fecha sozinho quando um jogo é aberto (CS2, VALORANT, League of Legends, Fortnite e os instalados pela Steam, Epic, Riot, Xbox, EA, Ubisoft, GOG e Rockstar) ou o anticheat da FACEIT ou da Gamers Club. Se houver uma instalação em andamento, ele espera terminar.
- A fonte Plus Jakarta Sans (pasta `fonts`) usa a licença SIL OFL 1.1.
- Os ícones e as marcas pertencem aos seus respectivos donos.
