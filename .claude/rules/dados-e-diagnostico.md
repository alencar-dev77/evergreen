---
paths:
  - "lib/core/storage/**"
  - "lib/core/diagnostics/**"
  - "lib/core/system/uninstall_service.dart"
  - "lib/features/home/data/diagnostics_service.dart"
  - "test/core/{storage,diagnostics}/**"
  - "test/core/{app_database,backup_service,export_service,safety_copy_index}_test.dart"
  - "macos/Runner/MainFlutterWindow.swift"
---
# Dados e diagnóstico

## Migração

- **Só acrescente entrada com chave nova em `_migrations`** (`app_database.dart`).
  Nunca edite nem reaproveite uma publicada. É chave, e não número, porque duas
  branches escrevem "a próxima" ao mesmo tempo.

## Backup

- Descobre as tabelas pelo `sqlite_master`: módulo novo entra sozinho. Só
  `schema_migrations` fica de fora.
- O snapshot é `VACUUM INTO`, nunca cópia do arquivo, que não tem o WAL.
- Imagens do Pin e áudio do Echo ficam fora. **O que uma cópia "antes de restaurar"
  cita não é lixo** (`SafetyCopyIndex`, #207).
- **Nome de arquivo lido do banco passa pelo `PlainFileName`** antes de virar caminho:
  o banco pode ter vindo de um backup de fora (#222).
- É um `.db` que só o Evergreen lê, em `Backups/`, na pasta do aplicativo. Não há
  exportação do banco em outro formato.
- Detalhes: [backup-do-banco.md](../../docs/arquitetura/backup-do-banco.md).

## Exportação

- Só pelo `ExportService`: **um documento por vez, pedido no botão, do texto que está
  na tela** (`MeetingDocument`), em `.md`, na
  pasta `Exportações/` do aplicativo (`~/Documents` pediria permissão no clique).
  Nada é lido de volta.
- Termina mostrando no Finder; nome ocupado ganha sufixo. Sem `NSSavePanel`.

## Registro de erros (`AppLog`)

- Local, em `Diagnóstico/`: três arquivos de 1 MB, escritos pelos dois engines. A
  rotação é só da janela 0; linha repetida é contada.
- O `ErrorCapture` vem depois do `KeyboardStateGuard`, cujo assert fica fora.
- **Não leva nada de quem usa, e quem garante é o `AppLog.describe`, nunca quem
  chama.** O `toString` dos erros traz o texto copiado, o caminho ou a mensagem do
  nativo; erro novo assim é tratado lá por tipo, e o resto passa pelo `redact`.
- Do canal vai o método e o código, nunca a mensagem. `AppLog.info` só recebe texto
  do próprio app. Canal novo que falhe calado ganha `AppLog.channelError`.
- "Copiar diagnóstico" é o `DiagnosticsService`, interface.
- Teste: `test/core/diagnostics/app_log_test.dart`.

## Desinstalar (`UninstallChannel`)

- Um canal só: item de início, permissões, pastas em `~/Library` com o identificador,
  preferências, app para o Lixo, `exit(0)`.
- **Lugar novo no disco fora dessas pastas entra na lista dele.**
- As permissões (`tccutil`) saem antes de o app sair do lugar.
- Cada passo é tentativa. **As pastas saem por último**, senão o Echo recriaria a dele.
- A linha em Ajustes → Notificações fica: não há API.
