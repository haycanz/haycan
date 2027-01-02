# Haycan

Programa para Windows que instala drivers e programas e aplica presets, tudo em uma janela só.

- **Drivers:** detecta processador, placa-mãe e placa de vídeo e instala os drivers oficiais (NVIDIA, AMD, Intel e Windows Update).
- **Programas:** instala os programas escolhidos, a maioria pelo winget.
- **Presets:** perfil NVIDIA do Counter-Strike 2, OBS, Discord, Steam, Process Lasso, Winhance e plano de energia.
- **Debloat:** escolhe o que desligar ou ajustar no Windows (privacidade, IA, jogos, serviços, aparência). O botão Recomendado aplica o meu preset, sem precisar do Winhance.
- **Benchmark:** roda o mapa CS2 FPS BENCHMARK DUST2 sozinho quantas vezes você escolher, grava com o PresentMon e junta as runs em uma média (FPS médio, 1% low, latência do PC, stuttering time, GPU wait, GPU busy e GPU latency). Guarda os resultados com o gráfico do frame time e compara até 4 deles. Se faltar o PresentMon ou o mapa, ele baixa; se o console do CS2 estiver desativado, ele ativa.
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
- O Benchmark envia teclas ao CS2, como o [script em que se baseia](https://github.com/cs2kitchen/cs2_automated_benchmarks). Use no menu principal e fora de partida. Ele não inicia com o anticheat da FACEIT ou da Gamers Club aberto e para se um deles abrir.
- O uso da CPU, da RAM e da GPU vem dos contadores do próprio Windows: o programa não instala driver nem lê sensores.
- A fonte Plus Jakarta Sans (pasta `fonts`) usa a licença SIL OFL 1.1.
- Os ícones e as marcas pertencem aos seus respectivos donos.
