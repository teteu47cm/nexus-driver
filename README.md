# Nexus Driver

**Copiloto para motoristas de aplicativo** — app Flutter com camada nativa Android (overlay + acessibilidade) e API Node.js para cadastro, planos e pagamentos.

![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B?style=flat-square&logo=flutter)
![Node.js](https://img.shields.io/badge/API-Express-339933?style=flat-square&logo=node.js)

## Pré-visualização

<p align="center">
  <img src="docs/images/painel.png" alt="Painel admin Nexus Driver" width="900"/>
</p>

## O que faz

### App (`app/`)

- Interface **futurista** com painel, copiloto, planos, histórico, perfil e calculadora
- Lê ofertas de corrida na tela via **AccessibilityService** (Uber, 99, iFood — texto visível)
- **Overlay** flutuante com semáforo **BOM / MÉDIO / RUIM** conforme regras locais
- Persistência de histórico e metas no dispositivo
- Cadastro/login contra a API; URL configurável no build

### API (`backend/`)

- **Express** + JWT + bcrypt (cadastro e sessão)
- Painel **admin** web (HTML/JS em `backend/admin/`)
- Planos e integração **PIX** (Mistipay) — chaves só via `.env`
- Banco em arquivo JSON (`data/nexus-users.json`, gerado em runtime)

## Como funciona

```text
[App de corrida] → árvore a11y / notificação
        ↓
[OfferAccessibilityService + Kotlin] → parser de oferta
        ↓
[Overlay Nexus] → classificação da corrida
        ↓
[Flutter UI] → histórico + painel
        ↕ HTTP
[API :3847] → usuários, planos, webhook PIX
```

O motor nativo roda em **foreground service** quando o “Motor Nexus” está ligado. Toggles por app (Uber/99/iFood) são enviados do Flutter para o código Kotlin.

## Como rodar

### 1. API

```bash
cd backend
cp .env.example .env   # edite JWT, ADMIN_*, Mistipay
npm install
npm start
```

Painel admin: **http://127.0.0.1:3847/admin/**

### 2. App Flutter

```bash
cd app
flutter pub get
flutter run --dart-define=NEXUS_API_URL=http://SEU_IP:3847
```

No emulador/dispositivo, use o IP da máquina na LAN (não `localhost`).

### Build APK (debug)

```bash
flutter build apk --debug --dart-define=NEXUS_API_URL=http://192.168.0.10:3847
```

## Configuração

| Item | Onde |
|------|------|
| URL da API | `app/lib/config/api_config.dart` ou `--dart-define=NEXUS_API_URL` |
| Segredos | `backend/.env` (nunca commite) |
| Usuários | `backend/data/nexus-users.json` (criado ao cadastrar; use `nexus-users.example.json` como modelo vazio) |

## Estrutura

```text
app/                 # Flutter + android/ (Kotlin overlay, a11y)
backend/
  src/server.js      # rotas REST
  admin/             # painel administrativo
  data/              # JSON local (gitignored)
```

## Aviso legal

Ferramenta de **produtividade e análise de ofertas**. O uso deve respeitar os **termos de uso** dos aplicativos de mobilidade e a legislação local. Este repositório é para fins de portfólio e estudo.

## Autor

**[@teteu47cm](https://github.com/teteu47cm)**

## Licença

MIT