# Servidor compartilhado

Ambiente único do Z-Barber: o n8n roda 24h num servidor, o time colabora pelo GitHub e ninguém precisa ter token no próprio computador.

## Arquitetura

```
Cliente (WhatsApp) -> Meta -> https://zebarber-bot.meuplayer.app.br/webhook/whatsapp ─┐
                                                                                     ├─ túnel Cloudflare -> servidor (n8n)
Time -> https://zebarber-n8n.meuplayer.app.br  (login pelo Cloudflare Access) ───────┘

GitHub: Pull Request -> merge na main -> deploy automático -> servidor roda scripts/servidor/atualizar.sh
```

| Peça | Função | Custo |
|---|---|---|
| Servidor (Hetzner, Ubuntu 24.04) | Roda n8n e túnel em Docker | ~R$ 30/mês |
| Subdomínios de `meuplayer.app.br` (já na Cloudflare) | Endereço fixo para o webhook e para o editor | Sem custo extra |
| Cloudflare Tunnel (named) | Liga o domínio ao servidor sem abrir porta nenhuma | Grátis |
| Cloudflare Access | Só e-mails autorizados abrem o editor do n8n | Grátis até 50 pessoas |
| n8n Community | Executa o bot | Grátis |
| GitHub Actions | Atualiza o servidor depois do merge | Grátis |

## Segurança

- **Contas pessoais** para cada pessoa (GitHub, Meta, Cloudflare, n8n), com verificação em duas etapas. O **e-mail do projeto** é dono dos recursos (domínio, Cloudflare, servidor, Google) e fica com duas pessoas.
- **Nenhuma porta aberta** além do SSH. O n8n só é alcançado pelo túnel.
- **Editor do n8n** atrás do Cloudflare Access. O webhook público expõe só `/webhook/*`.
- **SSH só com chave**, sem senha e sem login de root. *fail2ban* bane quem insistir.
- **Segredos só no servidor**: `.env` (chave do n8n, token de verificação, token do túnel) e credenciais do n8n (token da Meta). Nunca no Git, nunca no computador de cada um.
- **Token da Meta** de **usuário do sistema** do portfólio, não de pessoa.
- **Backup diário** às 3h em `/opt/zebarber/backups`, 14 dias. As credenciais saem criptografadas: guarde a `N8N_ENCRYPTION_KEY` num gerenciador de senhas, fora do servidor.
- **n8n gratuito**: cada usuário só vê o que criou. O dono (e-mail do projeto) vê tudo. O time trabalha pelo Git; o editor serve para configurar credenciais e investigar erros.

## Arquivos

| Arquivo | O que faz |
|---|---|
| `docker-compose.servidor.yml` | Complemento do `docker-compose.yml` para o servidor: HTTPS, versões fixas (n8n 2.47.4, cloudflared 2026.10.0), limpeza do histórico de execuções após 14 dias, limite de tamanho dos logs |
| `scripts/servidor/preparar.sh` | Roda uma vez no servidor novo: atualizações automáticas, firewall, SSH só com chave, fail2ban, Docker, usuário `zebarber`, clone do projeto em `/opt/zebarber`, backup diário |
| `scripts/servidor/atualizar.sh` | Traz a `main`, sobe os containers, importa e publica o roteador com o token de verificação e a credencial. Versão Linux do `importar-roteador.ps1` |
| `scripts/servidor/backup.sh` | Exporta workflows e credenciais (criptografadas) e apaga cópias com mais de 14 dias |
| `.github/workflows/deploy.yml` | Depois de um merge na `main` que mexa em `workflows/`, `scripts/servidor/` ou `docker-compose*.yml`, entra no servidor por SSH e roda o `atualizar.sh`. Também pode ser disparado à mão na aba Actions |
| `.gitattributes` | Mantém `.sh` e `.yml` com quebra de linha Linux, mesmo editados no Windows |

## Passo a passo

### Contas (dono: e-mail do projeto)

- [x] 1. E-mail do projeto criado: `contatozebarber@gmail.com` (ativar a verificação em duas etapas)
- [x] 2. Domínio: usar subdomínios do `meuplayer.app.br`, que já está na Cloudflare. Sem compra
  - `zebarber-bot.meuplayer.app.br` → webhook da Meta
  - `zebarber-n8n.meuplayer.app.br` → editor do n8n
  - Um nível só (`zebarber-bot.`, e não `bot.zebarber.`): o certificado HTTPS gratuito da Cloudflare cobre só um nível de subdomínio
- [ ] 3. Na conta da Cloudflare que tem o `meuplayer.app.br`, dar acesso ao e-mail do projeto (Manage Account → Members), para o túnel não depender de uma conta pessoal
- [ ] 4. Criar a conta na Hetzner e um servidor CX22, Ubuntu 24.04, com a chave SSH pública de quem vai administrar

### Servidor

- [ ] 5. `ssh root@<ip>` e rodar `bash preparar.sh` (baixado do repositório)
- [ ] 6. Como `zebarber`, criar `/opt/zebarber/.env` a partir do `.env.example`: nova `N8N_ENCRYPTION_KEY`, novo `WHATSAPP_VERIFY_TOKEN`, `N8N_WEBHOOK_URL=https://zebarber-bot.meuplayer.app.br/`, `N8N_EDITOR_HOST=zebarber-n8n.meuplayer.app.br`, `N8N_EDITOR_URL=https://zebarber-n8n.meuplayer.app.br/`, `CLOUDFLARE_TUNNEL_TOKEN`
- [ ] 7. Na Cloudflare (Zero Trust → Networks → Tunnels): criar o túnel, copiar o token para o `.env` e cadastrar dois endereços (Public hostnames), ambos apontando para `http://n8n:5678`. Não é Pages nem Workers:
  - `zebarber-bot.meuplayer.app.br` com path `webhook/*`
  - `zebarber-n8n.meuplayer.app.br` sem path, protegido por uma aplicação no Cloudflare Access com a lista de e-mails do time
- [ ] 8. Subir: `docker compose -f docker-compose.yml -f docker-compose.servidor.yml --profile named up -d`
- [ ] 9. Abrir `https://zebarber-n8n.meuplayer.app.br`, criar o usuário dono com o e-mail do projeto e convidar o time
- [ ] 10. Criar a credencial Header Auth com o token do usuário do sistema da Meta
- [ ] 11. `./scripts/servidor/atualizar.sh` (importa e publica o roteador)

### Meta

- [ ] 12. Webhook: URL `https://zebarber-bot.meuplayer.app.br/webhook/whatsapp` + o novo token de verificação → Verificar e salvar
- [ ] 13. Testar: "oi" para +55 21 99459-0830
- [ ] 14. Desligar o n8n do computador da Maria (`docker compose --profile quick down`), que deixa de receber mensagens

### Deploy automático

- [ ] 15. No servidor, gerar uma chave só para o deploy e autorizar no usuário `zebarber`
- [ ] 16. No GitHub (Settings → Secrets and variables → Actions): `SERVIDOR_HOST`, `SERVIDOR_CHAVE_SSH`, `SERVIDOR_KNOWN_HOSTS`
- [ ] 17. Proteger a `main` (Settings → Branches): só entra por Pull Request com uma aprovação
- [ ] 18. Rodar o deploy à mão uma vez (aba Actions → Deploy no servidor → Run workflow)

### Depois

- Repositório volta a ser **privado**. Nesse caso o servidor precisa de uma *deploy key* (somente leitura) para o `git fetch`.

## Registro do que foi feito

| Data | O quê |
|---|---|
| 18/11/2026 | Branch `infra/servidor` criada a partir da `main`. O roteador (menu e agendamento) não tinha entrado no merge do PR #1 e foi trazido para esta branch |
| 18/11/2026 | Criados os arquivos acima. `.env.example` ganhou `WHATSAPP_VERIFY_TOKEN`, `N8N_EDITOR_HOST` e `N8N_EDITOR_URL`. Versões das imagens conferidas no Docker Hub |
| 18/11/2026 | Testes: sintaxe dos três scripts bash, quebra de linha LF, e a etapa do `atualizar.sh` que injeta token e credencial, rodada no n8n local sem importar nada |
| 18/11/2026 | E-mail do projeto criado (`contatozebarber@gmail.com`). Decidido usar subdomínios do `meuplayer.app.br` em vez de comprar domínio. Conferido que o domínio usa os nameservers da Cloudflare e que os dois subdomínios estavam livres |
