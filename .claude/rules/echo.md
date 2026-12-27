---
paths:
  - "lib/features/echo/**"
  - "test/features/echo/**"
  - "macos/Runner/Echo*.swift"
  - "lib/shared/utils/text_fold.dart"
---
# Echo

`ScreenCaptureKit`, `Speech` e `FoundationModels`: tudo nativo e local, e o único
módulo que exige o macOS 26 (abaixo dele o canal responde `unsupported_os`).
Porquês: [transcrição](../../docs/arquitetura/echo-transcricao.md),
[vozes](../../docs/arquitetura/echo-separacao-de-vozes.md),
[áudio guardado](../../docs/arquitetura/echo-audio-da-reuniao.md).

## Captura

- **O microfone é aberto cru, nunca com `setVoiceProcessingEnabled`**: ligado, ele
  estraga a voz e abaixa o som em todos os apps. Já entrou e saiu duas vezes. No
  lugar, o `EchoMicGain` escolhe uma cápsula e dá ganho, só na faixa do Echo.
- **O `AVAudioEngine` para sozinho** quando o microfone muda de formato. O
  `EchoRecorder` o religa num motor novo, só se a gravação for a mesma
  (`micGeneration`).
- **As duas faixas contam do mesmo zero**, e buraco vira silêncio pelo relógio do
  bloco. A do computador religa quando a saída de som muda ou a `SCStream` cai; o
  `EchoRecorder.watch` religa a que passar segundos sem bloco.
- **Microfone Bluetooth não é aberto quando há um embutido** (`EchoAudioDevices`):
  abrir o do AirPods põe o Mac inteiro em perfil de chamada.
- **Pausar não para a captura**: os blocos são descartados, e o `stop` desconta o
  tempo. Recomeçar a `SCStream` criaria um segundo arquivo por faixa.
- **O eco sai no `stop`** (`EchoCanceller`), com a faixa do computador de referência,
  nunca ao vivo. O `CrossTalkFilter` é a rede.
- `onLevels` manda o espectro dez vezes por segundo. É medida, nunca animação.

- **Reunião interrompida é transcrita na abertura seguinte** (`EchoOrphans`, #239):
  o `.caf` sem fechar abre inteiro, e nada segura o desligar do Mac. Ela não ocupa a
  fase, para dar para gravar enquanto isso; a hora do nome das faixas é a da reunião,
  e evita guardá-la duas vezes. A que falha fica no disco, por cinco tentativas no
  máximo, e o painel diz (em repouso, para o Enter gravar). Encerrar no meio não
  gasta tentativa. Roda também com o Echo desligado, senão o áudio não teria prazo.
  Com o Mac desligando, o `deleteAudio` espera um minuto.

## Vozes

- A faixa diz o lado, e é certeza; a voz (`MeetingSegment.voice`, "Pessoa 1") é
  palpite, e mora num campo à parte.
- O `EchoDiarizer` (FluidAudio) roda só na faixa do computador, depois da reunião;
  quem casa vozes e palavras é o `VoiceSeparation`, em Dart. Falhou, sai "Reunião",
  sem aviso.
- O modelo é baixado do Hugging Face uma vez; o de transcrição, o macOS baixa.

## Áudio guardado

- **14 dias**, ou até a reunião sair pelo teto; a estrela guarda os dois. É uma cópia
  AAC mono em `Reuniões`, fora do banco e do backup.
- Quem apaga é só o `EchoAudioJanitor`, só na janela 0, e nunca durante a
  transcrição. Arquivo que nenhuma linha quer é lixo, salvo o citado por uma cópia
  "antes de restaurar" (e ali o prazo continua valendo).
- O player é `AVAudioPlayer`, um por engine: fechar o Hub para o áudio.
- `MeetingWord` guarda o relógio da palavra; o que já foi dito fica aceso, cumulativo.

## Busca (`MeetingSearch`)

- Todas as reuniões, no domínio. Ignora acento e maiúscula (`TextFold`, **sem mudar o
  comprimento**), casa pelo começo da palavra, e todas as palavras precisam estar na
  reunião. O índice dobra o texto uma vez por lista. Uma letra só não busca.
- Abrir um resultado é um `EchoJump`, obedecido uma vez, com o áudio **parado** no
  trecho. `⌘F` leva à busca de qualquer aba.
- Fora de propósito: busca por sentido e filtro por pessoa.

## Resumo

- Roda na janela 0 (`LocalEchoSummaryRunner`); o Hub pede pelo
  `WindowEchoSummaryRunner` e pergunta o andamento de meio em meio segundo.
- O modelo e as regras do texto: [track-e-modelo-local](track-e-modelo-local.md).
