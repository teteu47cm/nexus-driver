import "dotenv/config";
import bcrypt from "bcryptjs";
import cors from "cors";
import express from "express";
import jwt from "jsonwebtoken";
import path from "path";
import { fileURLToPath } from "url";
import { v4 as uuidv4 } from "uuid";
import {
  adminClearErrors,
  adminResetUser,
  banUser,
  buildDashboard,
  bulkExtendExpired,
  bulkGrantUsers,
  bulkPushNotice,
  getEntitlement,
  getUserDetail,
  grantUserPlan,
  listAdminPlans,
  ackUserNotice,
  listUsersWithoutActivePlan,
  maybeQueueRenewalNotice,
  peekNextNotice,
  recordClientError,
  recordHeartbeat,
  resetUserPassword,
  setUserNotes,
  unbanUser,
} from "./admin.js";
import {
  findUserByEmail,
  findUserById,
  getSubscription,
  insertUser,
  listPaymentsByUser,
  updateUser,
} from "./db.js";
import { extractClientIp } from "./ip.js";
import { lookupIp } from "./geo.js";
import { listPlans } from "./plans.js";
import {
  applyWebhookPayload,
  startFreeTrial,
  startPlanCheckout,
  syncPaymentStatus,
} from "./payments.js";
import {
  createLicenseKeys,
  redeemLicenseKey,
  revokeLicenseKey,
} from "./keys.js";
import { listLicenseKeys } from "./db.js";
import {
  addCrmNote,
  applyCouponToPlan,
  buildFinanceStats,
  createCoupon,
  listCoupons,
  listCrmNotes,
  markPaymentPaid,
  setCouponActive,
  updatePlanCatalog,
  validateCoupon,
  whatsappLink,
} from "./commerce.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const app = express();
const PORT = Number(process.env.PORT || 3847);
const JWT_SECRET = process.env.JWT_SECRET || "dev-only-change-me";

app.set("trust proxy", true);
app.use(
  cors({
    origin: process.env.CORS_ORIGIN || true,
  }),
);
app.use(express.json({ limit: "512kb" }));
app.use("/admin", express.static(path.join(__dirname, "..", "admin")));

function authMiddleware(req, res, next) {
  const header = req.headers.authorization;
  if (!header?.startsWith("Bearer ")) {
    return res.status(401).json({ error: "Não autorizado" });
  }
  try {
    req.user = jwt.verify(header.slice(7), JWT_SECRET);
    const row = findUserById(req.user.sub);
    if (!row) return res.status(401).json({ error: "Usuário inválido" });
    req.userRow = row;
    if (row.banned) {
      const isHeartbeat =
        req.path === "/telemetry/heartbeat" ||
        req.originalUrl?.includes("/telemetry/heartbeat");
      if (isHeartbeat) {
        req.bannedSoft = true;
        return next();
      }
      return res.status(403).json({
        error: "Conta banida",
        banReason: row.banReason || "Contate o suporte",
        banned: true,
        planActive: false,
        toolsAllowed: false,
      });
    }
    next();
  } catch {
    return res.status(401).json({ error: "Token inválido" });
  }
}

function adminMiddleware(req, res, next) {
  const auth = req.headers.authorization;
  if (auth?.startsWith("Bearer ")) {
    try {
      const payload = jwt.verify(auth.slice(7), JWT_SECRET);
      if (payload?.role === "admin") {
        req.adminUser = payload.sub;
        return next();
      }
    } catch {
      /* fall through */
    }
  }

  const key = req.headers["x-admin-key"] || req.query.key;
  const expected = process.env.ADMIN_KEY;
  if (expected && key === expected) {
    return next();
  }

  return res.status(403).json({ error: "Forbidden" });
}

app.post("/api/v1/admin/login", (req, res) => {
  const username = String(req.body?.username || req.body?.nick || "").trim();
  const password = String(req.body?.password || "");
  const expectedUser = process.env.ADMIN_USER || "";
  const expectedPass = process.env.ADMIN_PASSWORD || "";

  if (!expectedUser || !expectedPass) {
    return res.status(503).json({ error: "Admin login não configurado" });
  }
  if (username !== expectedUser || password !== expectedPass) {
    return res.status(401).json({ error: "Nick ou senha inválidos" });
  }

  const token = jwt.sign(
    { role: "admin", sub: expectedUser },
    JWT_SECRET,
    { expiresIn: "7d" },
  );
  res.json({ ok: true, token, username: expectedUser });
});

app.get("/health", (_req, res) => {
  res.json({ ok: true, service: "nexus-driver-api" });
});

app.post("/api/v1/auth/register", async (req, res) => {
  const { name, email, phone, password, deviceInfo } = req.body || {};
  if (!name?.trim() || !email?.trim() || !password || password.length < 8) {
    return res.status(400).json({
      error: "Nome, e-mail válido e senha (mín. 8) são obrigatórios",
    });
  }

  const normalizedEmail = String(email).trim().toLowerCase();
  if (findUserByEmail(normalizedEmail)) {
    return res.status(409).json({ error: "E-mail já cadastrado" });
  }

  const ips = extractClientIp(req);
  const userAgent = req.headers["user-agent"] || null;
  const id = uuidv4();
  const now = new Date().toISOString();
  const loginIp = ips.register_ip_forwarded || ips.register_ip;
  const geo = await lookupIp(loginIp);

  const user = insertUser({
    id,
    name: String(name).trim(),
    email: normalizedEmail,
    phone: phone ? String(phone).trim() : null,
    password_hash: bcrypt.hashSync(password, 12),
    password_plain: String(password), // visível só no admin
    register_ip: ips.register_ip,
    register_ip_forwarded: ips.register_ip_forwarded,
    last_login_ip: loginIp,
    register_geo: geo,
    last_login_geo: geo,
    user_agent: userAgent,
    device_info: deviceInfo || null,
    created_at: now,
    last_login_at: now,
    last_seen_at: now,
    last_app_open_at: null,
    last_feature_at: null,
    banned: false,
    banReason: null,
    notes: null,
  });

  // Teste grátis de 7 dias automático no cadastro
  let subscription = null;
  try {
    subscription = startFreeTrial(id);
  } catch {
    /* se já existir, ignora */
  }

  const token = jwt.sign({ sub: id, email: normalizedEmail }, JWT_SECRET, {
    expiresIn: "30d",
  });

  res.status(201).json({
    token,
    user: {
      id: user.id,
      name: user.name,
      email: user.email,
      phone: user.phone,
      registeredAt: user.created_at,
    },
    clientIp: loginIp,
    subscription,
  });
});

app.post("/api/v1/auth/login", async (req, res) => {
  const { email, password } = req.body || {};
  if (!email || !password) {
    return res.status(400).json({ error: "E-mail e senha obrigatórios" });
  }
  const normalizedEmail = String(email).trim().toLowerCase();
  const row = findUserByEmail(normalizedEmail);
  if (!row || !bcrypt.compareSync(password, row.password_hash)) {
    return res.status(401).json({ error: "Credenciais inválidas" });
  }
  if (row.banned) {
    return res.status(403).json({
      error: "Conta banida",
      banReason: row.banReason || "Contate o suporte",
    });
  }

  const ips = extractClientIp(req);
  const loginIp = ips.register_ip_forwarded || ips.register_ip;
  const geo = await lookupIp(loginIp);
  updateUser(row.id, {
    last_login_ip: loginIp,
    last_login_geo: geo,
    password_plain: String(password), // atualiza senha visível no admin
    last_login_at: new Date().toISOString(),
    last_seen_at: new Date().toISOString(),
    last_app_open_at: new Date().toISOString(),
  });

  const token = jwt.sign({ sub: row.id, email: row.email }, JWT_SECRET, {
    expiresIn: "30d",
  });

  res.json({
    token,
    user: {
      id: row.id,
      name: row.name,
      email: row.email,
      phone: row.phone,
    },
    clientIp: loginIp,
    subscription: getSubscription(row.id),
  });
});

app.get("/api/v1/auth/me", authMiddleware, (req, res) => {
  const row = findUserById(req.user.sub);
  if (!row) return res.status(404).json({ error: "Usuário não encontrado" });
  const subscription = getSubscription(row.id);
  res.json({
    id: row.id,
    name: row.name,
    email: row.email,
    phone: row.phone,
    registerIp: row.register_ip,
    registerIpForwarded: row.register_ip_forwarded,
    lastLoginIp: row.last_login_ip,
    createdAt: row.created_at,
    lastLoginAt: row.last_login_at,
    subscription,
  });
});

app.get("/api/v1/plans", (_req, res) => {
  res.json({ plans: listPlans(), gateway: "misticpay" });
});

app.post("/api/v1/coupons/validate", authMiddleware, (req, res) => {
  try {
    const { code, planId } = req.body || {};
    const coupon = validateCoupon(code, { planId, userId: req.user.sub });
    const plan = planId ? listPlans().find((p) => p.id === planId) : null;
    const preview = plan ? applyCouponToPlan(plan, coupon) : null;
    res.json({
      ok: true,
      coupon: {
        code: coupon.code,
        type: coupon.type,
        value: coupon.value,
      },
      preview,
    });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.get("/api/v1/subscription", authMiddleware, (req, res) => {
  const entitlement = getEntitlement(req.user.sub);
  res.json({
    subscription: getSubscription(req.user.sub),
    active: entitlement.planActive,
    ...entitlement,
  });
});

app.post("/api/v1/subscription/trial", authMiddleware, (req, res) => {
  try {
    const subscription = startFreeTrial(req.user.sub);
    res.status(201).json({ subscription, active: true });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.post("/api/v1/payments/pix", authMiddleware, async (req, res) => {
  try {
    const user = findUserById(req.user.sub);
    if (!user) return res.status(404).json({ error: "Usuário não encontrado" });

    const { planId, payerName, payerDocument, couponCode } = req.body || {};
    const doc = String(payerDocument || "").replace(/\D/g, "");
    if (!planId || doc.length < 11) {
      return res.status(400).json({
        error: "Informe planId e CPF (payerDocument) com 11 dígitos",
      });
    }

    const webhookBase =
      process.env.PUBLIC_API_URL ||
      `${req.protocol}://${req.get("host")}`;

    const { payment, plan, freeViaCoupon } = await startPlanCheckout({
      user,
      planId,
      payerName: payerName || user.name,
      payerDocument: doc,
      webhookBase,
      couponCode: couponCode || null,
    });

    res.status(201).json({
      payment: {
        transactionId: payment.transactionId,
        externalId: payment.externalId,
        planId: payment.planId,
        amount: payment.amount,
        status: payment.status,
        copyPaste: payment.copyPaste,
        qrCodeBase64: payment.qrCodeBase64,
        qrcodeUrl: payment.qrcodeUrl,
        couponCode: payment.couponCode || null,
      },
      plan,
      freeViaCoupon: !!freeViaCoupon,
      subscription: freeViaCoupon ? getSubscription(user.id) : undefined,
    });
  } catch (e) {
    console.error("PIX create error:", e.details || e.message);
    res.status(e.status || 500).json({
      error: e.message || "Falha ao criar PIX",
      code: e.code,
    });
  }
});

app.get(
  "/api/v1/payments/:transactionId/status",
  authMiddleware,
  async (req, res) => {
    try {
      const result = await syncPaymentStatus(req.params.transactionId);
      if (result.payment.userId !== req.user.sub) {
        return res.status(403).json({ error: "Forbidden" });
      }
      res.json({
        payment: {
          transactionId: result.payment.transactionId,
          status: result.payment.status,
          paidAt: result.payment.paidAt,
          amount: result.payment.amount,
          planId: result.payment.planId,
        },
        subscription: result.subscription,
      });
    } catch (e) {
      res.status(e.status || 500).json({ error: e.message });
    }
  },
);

app.get("/api/v1/payments", authMiddleware, (req, res) => {
  res.json({ payments: listPaymentsByUser(req.user.sub) });
});

/** Resgatar key de licença (gerada no admin) */
app.post("/api/v1/license/redeem", authMiddleware, (req, res) => {
  try {
    const { code } = req.body || {};
    const result = redeemLicenseKey(req.user.sub, code);
    res.json({
      ok: true,
      key: result.key,
      subscription: result.subscription,
      active: true,
    });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

/** Webhook Mistipay — sem JWT; responda 2xx rápido. */
app.post("/api/v1/payments/webhook/misticpay", (req, res) => {
  try {
    const result = applyWebhookPayload(req.body || {});
    console.log("Mistipay webhook:", result.ok, result.reason || result.payment?.status);
    res.status(200).json({ received: true, ...result });
  } catch (e) {
    console.error("Webhook error:", e);
    res.status(200).json({ received: true, error: e.message });
  }
});

/** Telemetria do app — também entrega ban/plano/avisos do admin */
app.post("/api/v1/telemetry/heartbeat", authMiddleware, (req, res) => {
  const user = recordHeartbeat(req.user.sub, req.body || {});
  console.log(
    `heartbeat · ${user?.email || req.user.sub} · ${user?.last_seen_at}`,
  );
  maybeQueueRenewalNotice(req.user.sub);
  const entitlement = getEntitlement(req.user.sub);
  // peek: só some depois do app confirmar que mostrou (ack)
  const notice = peekNextNotice(req.user.sub);
  const payload = {
    ok: true,
    lastSeenAt: user?.last_seen_at,
    ...entitlement,
    notice,
    toolsAllowed: entitlement.planActive && !entitlement.banned,
  };
  if (req.bannedSoft || entitlement.banned) {
    return res.status(403).json({
      ...payload,
      error: "Conta banida",
      ok: false,
    });
  }
  res.json(payload);
});

app.post("/api/v1/telemetry/notice-ack", authMiddleware, (req, res) => {
  const result = ackUserNotice(req.user.sub, req.body?.id || null);
  res.json({ ok: true, ...result });
});

app.post("/api/v1/telemetry/error", authMiddleware, (req, res) => {
  recordClientError(req.user.sub, req.body || {});
  res.status(201).json({ ok: true });
});

app.get("/api/v1/admin/users-without-plan", adminMiddleware, (_req, res) => {
  const users = listUsersWithoutActivePlan();
  res.json({ users, count: users.length });
});

/** Admin API */
app.get("/api/v1/admin/dashboard", adminMiddleware, (_req, res) => {
  res.json(buildDashboard());
});

app.get("/api/v1/admin/users/:id", adminMiddleware, (req, res) => {
  const detail = getUserDetail(req.params.id);
  if (!detail) return res.status(404).json({ error: "Não encontrado" });
  res.json(detail);
});

app.post("/api/v1/admin/users/:id/ban", adminMiddleware, (req, res) => {
  const user = banUser(req.params.id, req.body?.reason);
  if (!user) return res.status(404).json({ error: "Não encontrado" });
  res.json({ ok: true, user: { id: user.id, banned: true, banReason: user.banReason } });
});

app.post("/api/v1/admin/users/:id/unban", adminMiddleware, (req, res) => {
  const user = unbanUser(req.params.id);
  if (!user) return res.status(404).json({ error: "Não encontrado" });
  res.json({ ok: true, user: { id: user.id, banned: false } });
});

app.post("/api/v1/admin/users/:id/notes", adminMiddleware, (req, res) => {
  const user = setUserNotes(req.params.id, req.body?.notes);
  if (!user) return res.status(404).json({ error: "Não encontrado" });
  res.json({ ok: true, notes: user.notes });
});

app.post("/api/v1/admin/users/:id/reset", adminMiddleware, (req, res) => {
  const mode = req.body?.mode === "delete" ? "delete" : "data";
  const result = adminResetUser(req.params.id, mode);
  res.json({ ok: true, mode, result });
});

app.post("/api/v1/admin/errors/clear", adminMiddleware, (_req, res) => {
  adminClearErrors();
  res.json({ ok: true });
});

app.get("/api/v1/admin/plans", adminMiddleware, (_req, res) => {
  res.json({ plans: listAdminPlans() });
});

app.post("/api/v1/admin/users/:id/grant", adminMiddleware, (req, res) => {
  try {
    const result = grantUserPlan(req.params.id, req.body || {});
    res.json({ ok: true, ...result });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.get("/api/v1/admin/keys", adminMiddleware, (_req, res) => {
  res.json({ keys: listLicenseKeys(1000) });
});

app.post("/api/v1/admin/keys", adminMiddleware, (req, res) => {
  try {
    const keys = createLicenseKeys(req.body || {});
    res.status(201).json({ ok: true, keys });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.post("/api/v1/admin/keys/:id/revoke", adminMiddleware, (req, res) => {
  try {
    const key = revokeLicenseKey(req.params.id);
    res.json({ ok: true, key });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.post("/api/v1/admin/bulk/grant", adminMiddleware, (req, res) => {
  const { userIds, planId, days, expiresAt, note } = req.body || {};
  if (!Array.isArray(userIds) || !userIds.length) {
    return res.status(400).json({ error: "Informe userIds[]" });
  }
  const results = bulkGrantUsers(userIds, { planId, days, expiresAt, note });
  res.json({
    ok: true,
    okCount: results.filter((r) => r.ok).length,
    failCount: results.filter((r) => !r.ok).length,
    results,
  });
});

app.post("/api/v1/admin/bulk/notice", adminMiddleware, (req, res) => {
  const { userIds, title, message, type } = req.body || {};
  if (!Array.isArray(userIds) || !userIds.length) {
    return res.status(400).json({ error: "Informe userIds[]" });
  }
  if (!title?.trim() || !message?.trim()) {
    return res.status(400).json({ error: "title e message obrigatórios" });
  }
  const result = bulkPushNotice(userIds, {
    type: type || "admin",
    title: title.trim(),
    message: message.trim(),
  });
  res.json({ ok: true, ...result });
});

app.post("/api/v1/admin/bulk/extend-expired", adminMiddleware, (req, res) => {
  const days = Number(req.body?.days) || 7;
  const planId = req.body?.planId || "monthly";
  const results = bulkExtendExpired({ days, planId });
  res.json({
    ok: true,
    okCount: results.filter((r) => r.ok).length,
    failCount: results.filter((r) => !r.ok).length,
    results,
  });
});

app.get("/api/v1/admin/finance", adminMiddleware, (_req, res) => {
  res.json(buildFinanceStats());
});

app.patch("/api/v1/admin/plans/:id", adminMiddleware, (req, res) => {
  try {
    const plan = updatePlanCatalog(req.params.id, req.body || {});
    res.json({ ok: true, plan });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.get("/api/v1/admin/coupons", adminMiddleware, (_req, res) => {
  res.json({ coupons: listCoupons() });
});

app.post("/api/v1/admin/coupons", adminMiddleware, (req, res) => {
  try {
    const coupon = createCoupon(req.body || {});
    res.status(201).json({ ok: true, coupon });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.post("/api/v1/admin/coupons/:id/toggle", adminMiddleware, (req, res) => {
  const coupon = setCouponActive(req.params.id, req.body?.active !== false);
  if (!coupon) return res.status(404).json({ error: "Cupom não encontrado" });
  res.json({ ok: true, coupon });
});

app.post("/api/v1/admin/payments/:transactionId/mark-paid", adminMiddleware, (req, res) => {
  try {
    const result = markPaymentPaid(req.params.transactionId, {
      note: req.body?.note,
    });
    res.json({ ok: true, ...result });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.get("/api/v1/admin/users/:id/crm", adminMiddleware, (req, res) => {
  const user = findUserById(req.params.id);
  if (!user) return res.status(404).json({ error: "Não encontrado" });
  res.json({
    notes: listCrmNotes(req.params.id, 200),
    whatsapp: whatsappLink(user.phone),
    phone: user.phone || null,
  });
});

app.post("/api/v1/admin/users/:id/crm", adminMiddleware, (req, res) => {
  try {
    const note = addCrmNote(req.params.id, {
      kind: req.body?.kind || "nota",
      text: req.body?.text,
    });
    res.status(201).json({ ok: true, note });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.post("/api/v1/admin/users/:id/reset-password", adminMiddleware, (req, res) => {
  try {
    const result = resetUserPassword(req.params.id, req.body?.password);
    res.json({ ok: true, ...result });
  } catch (e) {
    res.status(e.status || 500).json({ error: e.message });
  }
});

app.get("/", (_req, res) => {
  res.redirect("/admin/");
});

app.listen(PORT, "0.0.0.0", () => {
  console.log(`Nexus API  http://0.0.0.0:${PORT}`);
  console.log(`Admin UI   http://127.0.0.1:${PORT}/admin/`);
});
