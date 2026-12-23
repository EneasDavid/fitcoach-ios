# Relatório da revisão · dezembro de 2026

O pedido original descrevia um site em Java + Spring Boot na Vercel. O FitCoach é um app iOS com Firebase, então, por decisão do autor, as exigências
foram aplicadas ao app e às Cloud Functions existentes. Nada foi portado para Java e não há site nem deploy na Vercel.

## Arquitetura
Módulos `Domain`, `DataKit`, `SyncKit`, `SecurityKit` e `PresentationKit`, com o app só montando as peças. A música por link, o Last.fm, os estilos de card
e a privacidade entraram nesses limites, sem dependência nova.

**gRPC: não adotar.** O SDK do Firestore já usa gRPC por baixo entre o app e o banco. As Cloud Functions recebem poucas chamadas, curtas e sem streaming:
JSON sobre HTTPS é mais simples de depurar e de proteger com App Check. Valeria reavaliar com vários serviços internos conversando entre si em grande volume.

**.NET SDK:** não se aplica; não há código .NET.

## Segurança
| Verificação | Resultado |
|---|---|
| Segredos em todo o histórico do Git (gitleaks) | Nenhum |
| Arquivos sensíveis já versionados (`.env`, `.p8`, plist do Firebase) | Nenhum |
| Dependências das Cloud Functions e das ferramentas de teste (`npm audit`) | 0 vulnerabilidades conhecidas |
| SAST (Semgrep, OWASP Top 10) | Sem achados |
| Regras estáticas MASVS e API Top 10 | Sem achados |
| Regras do Firestore no emulador | Passaram, incluindo o novo tipo de card |
| OWASP Dependency-Check | **Não roda** sem a chave `NVD_API_KEY` |

Corrigido nesta revisão:
- Ao sair da conta, a sessão do Spotify continuava no aparelho para a próxima pessoa.
- "Salvar imagem" na folha de compartilhamento encerraria o app, por faltar o texto de permissão.
- Imagem copiada para o Instagram agora fica só neste aparelho e expira em 5 minutos.

Já existiam e foram mantidos: HTTPS com TLS 1.2+, limite de tentativas, App Check, autorização por vínculo no servidor, tokens no Keychain e dados locais cifrados.
Cookies de sessão, CSRF, CORS e CSP não se aplicam: não há site nem sessão por cookie.

## LGPD
Entraram o consentimento para dados de saúde, a cópia dos dados, a exclusão de conta e a checagem na CI. **Parecer: tecnicamente encaminhado, ainda não pronto para
lançamento.** O que falta está em [`lgpd/README.md`](lgpd/README.md); não substitui a análise de um advogado.

## Desempenho
| Item | Situação |
|---|---|
| Listas longas | Feed desenha 15 cards por vez |
| Imagens | Decodificadas uma vez e guardadas em memória (até 40 MB); capas reduzidas a 240 px |
| Rede | Pausa de 350 ms ao digitar; link repetido não consulta de novo; pedidos independentes em paralelo; tempo limite em todas as chamadas |
| Resposta imediata | Chaves mudam na hora e voltam se a gravação falhar |
| Redis, pool de conexões, N+1, CDN, Brotli | Não se aplicam ao Firestore e a um app nativo |
| OpenTelemetry e medição de usuários reais | **Não implementado:** exige escolher um serviço para receber os dados e declará-lo na LGPD |

Não houve medição em aparelho, então não há números de antes e depois.

## Experiência
- **Hick e Miller:** quatro estilos, cinco cores e quatro destinos por tela.
- **Fitts:** alvos de pelo menos 44 pt nos controles novos; compartilhar é o botão maior do card.
- **Von Restorff:** um único botão preenchido por card.
- **Zeigarnik e gradiente de meta:** "Primeiros passos", com barra de progresso.
- **Postel:** aceita o texto inteiro que o app de música copia, links curtos e regionais.
- **Doherty:** a espera por uma música mostra a forma do resultado.
- **Murphy:** cada falha de link tem mensagem própria e um "Tentar de novo".

Os movimentos (varredura, máscara, recuo, paralaxe, granulação, brilho e um glitch curto no ícone de recorde) ficam em `Motion.swift` e respeitam *Reduzir Movimento*.

## Não verificado
- Login real do Spotify e perfil real do Last.fm: faltam o Client ID e a API key.
- Entrega do card dentro do WhatsApp e do Instagram: exige um iPhone com os dois instalados.
- `deleteAccount` e o consentimento no servidor: as decisões têm teste, mas nunca rodaram em um projeto Firebase real.
