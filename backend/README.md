# Nexus Driver API

Cadastro com **IP gravado no servidor** (não confie no IP enviado pelo app).

## Subir local

```powershell
cd backend
copy .env.example .env
# Edite JWT_SECRET e opcional ADMIN_KEY
npm install
npm start
```

API: `http://localhost:3847`

## Endpoints

| Método | Rota | Descrição |
|--------|------|-----------|
| POST | `/api/v1/auth/register` | Cria usuário + IP |
| POST | `/api/v1/auth/login` | Login + atualiza `last_login_ip` |
| GET | `/api/v1/auth/me` | Bearer token + assinatura |
| GET | `/api/v1/plans` | Lista planos |
| GET | `/api/v1/subscription` | Assinatura ativa do usuário |
| POST | `/api/v1/payments/pix` | Gera PIX Mistipay (planId + CPF) |
| GET | `/api/v1/payments/:id/status` | Consulta / libera plano |
| POST | `/api/v1/payments/webhook/misticpay` | Webhook Mistipay |
| GET | `/api/v1/admin/dashboard` | Painel completo (stats + listas) |
| GET | `/api/v1/admin/users/:id` | Detalhe do cliente |
| POST | `/api/v1/admin/users/:id/ban` | Banir |
| POST | `/api/v1/admin/users/:id/unban` | Desbanir |
| POST | `/api/v1/admin/users/:id/reset` | Resetar / apagar |
| POST | `/api/v1/telemetry/heartbeat` | Online / uso |
| POST | `/api/v1/telemetry/error` | Erros do app |
| POST | `/api/v1/license/redeem` | Resgata license key |
| GET | `/api/v1/admin/keys` | Lista keys |
| POST | `/api/v1/admin/keys` | Gera key(s) (plano + data ou dias) |
| POST | `/api/v1/admin/keys/:id/revoke` | Revoga key não usada |

## Painel Admin

Abra no navegador:

```
http://127.0.0.1:3847/admin/
```

Entre com a `ADMIN_KEY` do `.env` (padrão local: `nexus-admin-local-key`).

Funções: online agora, vencidos, ban/desban, reset, erros, pagamentos, notas.

## Mistipay

1. Crie chave em [docs.misticpay.com](https://docs.misticpay.com/) → painel **API → Chaves de Acesso**
2. Escopos: `TRANSACTION_CREATE` + `TRANSACTION_READ`
3. Preencha `MISTICPAY_CLIENT_ID` (`pk_`) e `MISTICPAY_CLIENT_SECRET` (`sk_`) no `.env`
4. Em produção, `PUBLIC_API_URL` deve ser HTTPS acessível (webhook)
5. Se usar **IPs autorizados** no painel Mistipay, libere o IP da sua VPS

## Banco

JSON em `backend/data/nexus-users.json` — migre para MySQL/Postgres quando for para VPS.

Colunas de IP:

- `register_ip` — conexão direta
- `register_ip_forwarded` — `X-Forwarded-For` / `X-Real-IP` (nginx, Cloudflare)
- `last_login_ip` — último acesso

## VPS (produção)

1. Node 20 + PM2 ou Docker  
2. Nginx com `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;`  
3. `app.set('trust proxy', 1)` já está no server  
4. No app Flutter: `lib/config/api_config.dart` → URL pública  

## Consultar por IP

```sql
SELECT * FROM users WHERE register_ip = '...' OR register_ip_forwarded = '...';
```

Ou: `GET /api/v1/admin/users` com `ADMIN_KEY` no `.env`.
