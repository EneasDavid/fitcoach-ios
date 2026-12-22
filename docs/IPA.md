# IPA grátis (sem conta paga da Apple)

## 1. Gerar o .ipa

- Aba **Actions → IPA (sem assinatura) → Run workflow**, ou crie uma tag: `git tag v0.3.0 && git push --tags`.
- Em ~10 minutos, baixe o arquivo em **Artifacts** (`FitCoach-ipa`) ou, se foi por tag, na página da **Release**.

O build é **Debug** e abre no **modo demonstração** (dados de exemplo, nada vai para a nuvem). Nenhum segredo é usado.

## 2. Instalar no seu iPhone com Apple ID gratuito

Use um destes, no Windows ou no Mac:

- **Sideloadly** (sideloadly.io): conecte o iPhone no cabo, arraste o .ipa, entre com seu Apple ID e clique em *Start*.
- **AltStore** (altstore.io) ou **SideStore** (sidestore.io): instalam e **renovam pelo Wi-Fi**.

Depois, no iPhone: *Ajustes → Geral → VPN e Gerenciamento de Dispositivos* → confie no seu Apple ID, e ative o *Modo de Desenvolvedor* em *Ajustes → Privacidade e Segurança*.

## Limites da conta gratuita

- O app **expira em 7 dias** (renove pelo AltStore/SideStore ou reinstale).
- No máximo **3 apps** instalados assim ao mesmo tempo.
- Funciona só nos **seus** aparelhos: não serve para distribuir a outras pessoas (para isso existe o TestFlight, que exige a conta paga).
- Use uma senha de app ou um Apple ID secundário nessas ferramentas, se preferir não usar o principal.
