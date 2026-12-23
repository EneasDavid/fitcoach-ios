# Música e compartilhamento

## O que funciona com cada serviço

| Serviço | Música por link | Histórico automático |
|---|---|---|
| Spotify | Sim, sem conta nem chave | Sim, com login (precisa do Client ID) |
| Deezer | Sim, sem conta nem chave | Só pelo Last.fm |
| YouTube Music | Sim, sem conta nem chave | Só pelo Last.fm, com um programa que envie as músicas para lá |
| Last.fm | Não se aplica | Sim, com o nome de usuário (precisa da API key) |

O app lê uma fonte de histórico por vez: Spotify, se estiver conectado; senão, Last.fm. Assim uma música enviada aos dois não conta em dobro.

## Ligar o Spotify

1. Crie um app em <https://developer.spotify.com/dashboard> (exige conta Premium).
2. Em *Redirect URIs*, cadastre exatamente `fitcoach://spotify`.
3. Copie o **Client ID**. O *Client Secret* não é usado: o login é Authorization Code com PKCE.
4. No GitHub: *Settings → Secrets and variables → Actions → Variables* → `SPOTIFY_CLIENT_ID`.
5. Cadastre no painel do Spotify os e-mails de quem vai testar: o nível pessoal aceita até 5 pessoas e é só para uso não comercial.

## Ligar o Last.fm

1. Crie uma API key em <https://www.last.fm/api/account/create>.
2. Salve só a **API key** na variável `LASTFM_API_KEY`. O *shared secret* não é necessário e não deve entrar no app.
3. No app, o aluno digita o nome de usuário. O perfil precisa mostrar as músicas recentes publicamente.

Como não há login no Last.fm, o app não prova que o perfil é de quem o digitou.

## Instagram direto no Story (opcional)

Com um App ID da Meta em `FACEBOOK_APP_ID`, o card abre direto no editor de Story. Sem ele, o Instagram recebe a mesma imagem pela folha de
compartilhamento do iOS. O WhatsApp sempre usa essa folha, porque o endereço `whatsapp://send` só aceita texto.

## Verificação com os serviços reais

`.github/workflows/music-live.yml` consulta Spotify, Deezer e YouTube Music de verdade, com o mesmo código do app, toda semana e sempre que esse código muda.
O teste do Last.fm só roda com `LASTFM_API_KEY` configurada. O login do Spotify precisa de uma pessoa e não é testado ali: use
**Conexões → Testar a conexão** no aparelho.
