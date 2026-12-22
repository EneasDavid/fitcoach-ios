# Publicar no TestFlight sem Xcode no seu computador

O GitHub Actions compila o app numa máquina macOS na nuvem, assina com o **fastlane match** e envia para o **TestFlight**. Você não precisa de Mac nem de Xcode.

## Uma vez só

1. **Conta Apple Developer** (US$ 99/ano): developer.apple.com/programs.
2. **App no App Store Connect**: Apps → “+” → bundle id `com.fitcoach.app`.
3. **Chave da API** (App Store Connect → Usuários e acesso → Integrações → Chaves, papel *App Manager*). Baixe o `.p8` (só dá para baixar uma vez).
4. **Repositório privado para os certificados**, por exemplo `EneasDavid/fitcoach-certificados` (vazio, privado).
5. **Token do GitHub** com acesso só a esse repositório (fine-grained, Contents: read/write).
6. **Segredos** em *Settings → Secrets and variables → Actions* deste repositório:

| Segredo | O que colocar |
|---|---|
| `DEVELOPMENT_TEAM` | Team ID de 10 caracteres (developer.apple.com → Membership) |
| `ASC_KEY_ID` | Key ID da chave da API |
| `ASC_ISSUER_ID` | Issuer ID (mesma página) |
| `ASC_KEY_P8_BASE64` | conteúdo do `.p8` em base64: `base64 -i AuthKey_XXXX.p8` |
| `MATCH_GIT_URL` | `https://github.com/EneasDavid/fitcoach-certificados.git` |
| `MATCH_PASSWORD` | uma senha forte que você inventa (criptografa os certificados) |
| `MATCH_GIT_BASIC_AUTHORIZATION` | `base64` de `EneasDavid:SEU_TOKEN` |
| `GOOGLE_SERVICE_INFO_PLIST_BASE64` | `GoogleService-Info.plist` de produção em base64 |
| `BACKEND_BASE_URL` | URL das Cloud Functions (opcional) |

7. **Criar os certificados** (uma vez): na aba *Actions → TestFlight → Run workflow*, escolha **certificados**. Depois disso, use sempre **beta**.

## Toda vez que quiser uma build nova

- *Actions → TestFlight → Run workflow* (opção **beta**), **ou**
- crie uma tag: `git tag v0.3.0 && git push --tags`.

Em 5 a 30 minutos a build aparece em App Store Connect → TestFlight. Convide testadores por e-mail ou link público; eles instalam pelo app **TestFlight** no iPhone.

## Segurança

- Nenhum segredo fica no código: tudo vem de *Secrets* do GitHub, e o plist do Firebase é apagado ao fim do job.
- O workflow só roda quando você pede ou cria uma tag, e falha antes de tudo se faltar algum segredo.
- Os certificados ficam criptografados no repositório privado do match.
