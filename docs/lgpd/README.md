# LGPD no FitCoach

`inventory.json` é o registro das operações de tratamento: que dado, para quê, com que base legal, por quanto tempo, e se sai com a conta.
`scripts/ci/lgpd_check.py` compara esse arquivo com o código em todo pull request e antes de gerar o `.ipa` ou enviar ao TestFlight.

## O que reprova o build
- Coleção nova no Firestore sem descrição no inventário.
- Dado de saúde sem consentimento específico como base legal.
- Coleção marcada para sair com a conta que a exclusão não cobre.
- Versão do aviso diferente entre app, servidor e inventário, ou conta criada sem aceite.
- Fim da exportação ou da exclusão de conta.
- Servidor externo não declarado.
- SDK de análise, anúncio ou rastreio; dado pessoal em log.
- No envio ao TestFlight: controlador ou contato em branco.

## Direitos do titular (art. 18)
| Direito | Onde |
|---|---|
| Acesso e portabilidade | Configurações → Privacidade e meus dados → Preparar uma cópia |
| Eliminação | Mesma tela → Excluir minha conta (pede a senha) |
| Revogar compartilhamento | Conexões: cada chave liga e desliga |
| Correção | Pelo personal, que cadastra e mede |

## O que falta, e só o responsável pode resolver
1. Definir **controlador e contato** em `inventory.json`. O envio ao TestFlight fica bloqueado até lá.
2. Publicar uma **política de privacidade** e revisá-la com um advogado.
3. **Excluir a conta do personal** ainda é manual: os treinos dos alunos dependem dela.
4. Ativar a **limpeza automática (TTL)** do Firestore em `stravaStates`, `stravaEvents`, `claimTokens`, `passwordResets`, `mail` e `rateLimits`.
5. O cadastro aceita **a partir de 12 anos**. Decidir como tratar adolescentes (art. 14).
6. Contas criadas **antes** deste aviso não têm aceite registrado. Hoje não há nenhuma, porque não existe projeto Firebase.

Esta checagem é evidência técnica, não parecer jurídico.
