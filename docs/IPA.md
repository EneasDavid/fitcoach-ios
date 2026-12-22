# Instalar o FitCoach no iPhone (grátis)

**[⬇️ Baixar a última versão (.ipa)](https://github.com/EneasDavid/fitcoach-ios/releases/download/ipa/FitCoach-demo-sem-assinatura.ipa)** · [ver data, commit e SHA-256](https://github.com/EneasDavid/fitcoach-ios/releases/tag/ipa)

O link acima aponta **sempre para a build mais recente**: a cada mudança no app, o GitHub Actions compila de novo numa máquina macOS e troca o arquivo.

> É a versão de **demonstração**: abre com dados de exemplo e não envia nada para a nuvem.
> O arquivo vem **sem assinatura**; você assina com o seu Apple ID gratuito no passo 2.

## 1. Baixe o arquivo

Use o botão acima no computador (Windows ou Mac). Se quiser conferir a integridade, compare com o SHA-256 da página da build.

## 2. Instale com um destes programas

### Opção A — Sideloadly (mais simples, com cabo)
1. Instale o **Sideloadly** (sideloadly.io) e o **iTunes** (no Windows).
2. Ligue o iPhone no cabo e toque em **Confiar** no aparelho.
3. Arraste o `.ipa` para o Sideloadly, digite seu **Apple ID** e clique em **Start**.

### Opção B — AltStore ou SideStore (renova sozinho pelo Wi-Fi)
1. Instale o **AltServer** no computador (altstore.io) ou siga o guia do **SideStore** (sidestore.io).
2. Instale o AltStore/SideStore no iPhone pelo computador.
3. No iPhone, abra o AltStore/SideStore → **My Apps → +** → escolha o `.ipa`.

## 3. Libere o app no iPhone

1. **Ajustes → Geral → VPN e Gerenciamento de Dispositivos** → toque no seu Apple ID → **Confiar**.
2. **Ajustes → Privacidade e Segurança → Modo de Desenvolvedor** → ative e reinicie.
3. Abra o FitCoach. Entradas da demonstração: **aluno** CPF `390.533.447-05` / senha `demo123`; **personal** CREF `012345-G/AL` / qualquer senha (dados fictícios).

## Atualizações

Quando sai uma build nova, o próprio app avisa ao ser aberto (“Nova versão disponível”) com botões para **reinstalar pelo AltStore ou SideStore** em um toque, ou abrir esta página. A conferência só lê a página pública da release; nenhum dado seu é enviado.

## Limites da conta gratuita da Apple

- O app **expira em 7 dias**: renove pelo AltStore/SideStore ou instale de novo.
- No máximo **3 apps** instalados assim ao mesmo tempo.
- Só funciona nos **seus** aparelhos. Para distribuir a outras pessoas existe o TestFlight ([docs/TESTFLIGHT.md](TESTFLIGHT.md)), que exige a conta paga.
- Se preferir, use um Apple ID secundário nesses programas.

## Problemas comuns

| Mensagem | O que fazer |
|---|---|
| “Desenvolvedor não confiável” | Passo 3.1 |
| “Este app não está mais disponível” | Passaram os 7 dias: renove ou reinstale |
| Limite de apps / IDs | Remova outro app instalado por sideload |
| O iPhone não aparece no Sideloadly | Instale o iTunes (Windows), troque o cabo e toque em Confiar |
