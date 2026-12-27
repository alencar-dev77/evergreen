# Segurança

## Como avisar de uma falha

**Não abra uma issue pública.** Use o relato privado do GitHub:
[Report a vulnerability](https://github.com/alencar-dev77/evergreen/security/advisories/new).
Só quem mantém o projeto o lê.

Conte o que der:

- o que a falha permite fazer, e a quem;
- os passos para reproduzir;
- a versão do Evergreen (Configurações → Aplicativo) e a do macOS.

Não mande dados reais seus nem de outras pessoas: um exemplo inventado basta.

O Evergreen é mantido por uma pessoa, no tempo livre, sem prazo de resposta
garantido. A conversa segue no próprio relato, e a falha é divulgada depois que a
correção sair.

## Versões atendidas

Só a [mais recente](https://github.com/alencar-dev77/evergreen/releases/latest). A
correção sai numa versão nova, que o app oferece sozinho a quem deixa a procura por
atualizações ligada.

## O que interessa saber

- Tudo roda no seu Mac, e as conexões que o app faz estão na
  [PRIVACY.md](PRIVACY.md). Uma conexão fora dessa lista é uma falha.
- Também é falha: o que você guardou no app saindo do Mac, conteúdo seu no registro de erros, uma
  atualização aceita sem a assinatura certa, ou um arquivo de fora (backup, print,
  item copiado) que faça o app ler, apagar ou executar o que não devia.
