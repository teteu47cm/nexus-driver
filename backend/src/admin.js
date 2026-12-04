import bcrypt from "bcryptjs";
import { v4 as uuidv4 } from "uuid";
import {
  clearErrors,
  deleteUserCompletely,
  findUserById,
  getSubscription,
  insertError,
  insertEvent,
  listAllPayments,
  listErrors,
  listEvents,
  listSubscriptions,
  listUsers,
  resetUserData,
  updateUser,
} from "./db.js";
import { activatePlan, calendarDaysRemaining } from "./payments.js";
import { getPlan, listPlans } from "./plans.js";

const RENEWAL_COPY = [
  {
    title: "Seu Nexus expirou",
    message:
      "Sem o copiloto, você perde tempo em corrida ruim. Renove agora e volte a filtrar oferta com R$/km, R$/h e nota — ferramenta de serviço pra quem vive na rua.",
  },
  {
    title: "Volte a lucrar com critério",
    message:
      "Motoristas que usam o Nexus evitam corrida que não paga a gasolina. Renove o plano e mantenha o card nas ofertas Uber/99.",
  },
  {
    title: "Ferramenta de serviço parada",
    message:
      "O acesso acabou (dias corridos). Com o plano ativo você decide em segundos se a corrida vale. Abra Planos e renove em 1 minuto.",
  },
  {
    title: "Não dirija no escuro",
    message:
      "Sem cálculo na hora, o risco de aceitar corrida fraca sobe. O Nexus é seu copiloto — renove e proteja seu lucro do dia.",
  },
];

const ONLINE_MS = 3 * 60 * 1000; // 3 min = online (heartbeat ~12s)

/** Rótulos para o painel admin — não exibir códigos crus (heartbeat, admin_ban, …). */
const EVENT_LABELS = {
  app_open: "Abriu o app",
  feature_use: "Usou o copiloto / ferramentas",
  admin_ban: "Conta banida",
  admin_unban: "Conta desbanida",
  admin_grant_plan: "Plano liberado pelo admin",
  admin_mark_paid: "Pagamento confirmado (PIX)",
  reset: "Conta reiniciada",
  register: "Novo cadastro",
  login: "Login",
  payment_paid: "PIX pago (automático)",
};

function eventLabel(type) {
  if (!type) return "Evento";
  if (EVENT_LABELS[type]) return EVENT_LABELS[type];
  return String(type)
    .replaceAll("_", " ")
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

function describeEventMeta(type, meta) {
  if (!meta || typeof meta !== "object") return "";
  const parts = [];
  if (meta.planId) parts.push(`plano ${meta.planId}`);
  if (meta.transactionId) parts.push(`PIX ${String(meta.transactionId).slice(0, 12)}…`);
  if (meta.note) parts.push(String(meta.note).slice(0, 80));
  if (type === "admin_grant_plan" && meta.days) parts.push(`${meta.days} dias`);
  return parts.join(" · ");
}

/** Eventos legíveis para o dashboard (esconde heartbeat — só poluição). */
export function eventsForAdminPanel(events, users) {
  const byId = new Map(users.map((u) => [u.id, u]));
  return events
    .filter((e) => e.type !== "heartbeat")
    .slice(0, 80)
    .map((e) => {
      const u = byId.get(e.userId);
      const extra = describeEventMeta(e.type, e.meta);
      return {
        id: e.id,
        type: e.type,
        label: eventLabel(e.type),
        detail: extra || null,
        userId: e.userId,
        userName: u?.name || null,
        userEmail: u?.email || null,
        createdAt: e.createdAt,
      };
    });
}

export function isActiveSub(sub) {
  return (
    !!sub &&
    sub.status === "active" &&
    (!sub.expiresAt || new Date(sub.expiresAt) > new Date())
  );
}

/** Fila de avisos pro app (ban, grant, plano, etc.). */
export function pushUserNotice(userId, { type, title, message } = {}) {
  const user = findUserById(userId);
  if (!user) return null;
  const pending = Array.isArray(user.pendingNotices)
    ? [...user.pendingNotices]
    : [];
  pending.push({
    id: uuidv4(),
    type: type || "info",
    title: title || "Nexus",
    message: message || "",
    createdAt: new Date().toISOString(),
  });
  return updateUser(userId, { pendingNotices: pending.slice(-12) });
}

export function takeNextNotice(userId) {
  const user = findUserById(userId);
  const pending = Array.isArray(user?.pendingNotices)
    ? [...user.pendingNotices]
    : [];
  if (!pending.length) return null;
  const notice = pending.shift();
  updateUser(userId, { pendingNotices: pending });
  return notice;
}

/** Lê o próximo aviso sem remover — app confirma com ack depois de mostrar. */
export function peekNextNotice(userId) {
  const user = findUserById(userId);
  const pending = Array.isArray(user?.pendingNotices)
    ? user.pendingNotices
    : [];
  return pending.length ? pending[0] : null;
}

export function ackUserNotice(userId, noticeId) {
  const user = findUserById(userId);
  if (!user) return null;
  const pending = Array.isArray(user.pendingNotices)
    ? [...user.pendingNotices]
    : [];
  if (!pending.length) return { ok: true, remaining: 0 };
  const next = pending.filter((n) => !noticeId || n.id !== noticeId);
  // se não achou o id, remove o primeiro (compat)
  const updated =
    next.length === pending.length && noticeId ? pending.slice(1) : next;
  updateUser(userId, { pendingNotices: updated });
  return { ok: true, remaining: updated.length };
}

/** Usuários sem plano ativo (alvo de cobrança / contratar). */
export function listUsersWithoutActivePlan() {
  return listUsers()
    .map(enrichUser)
    .filter((u) => !u.banned && !u.planActive);
}

export function getEntitlement(userId) {
  const user = findUserById(userId);
  const sub = getSubscription(userId);
  const active = isActiveSub(sub);
  const banned = !!user?.banned;
  return {
    banned,
    banReason: user?.banReason || null,
    planActive: active && !banned,
    daysRemaining: calendarDaysRemaining(sub?.expiresAt),
    subscription: sub
      ? {
          planId: sub.planId,
          planName: displayPlanName(sub),
          status: sub.status,
          expiresAt: sub.expiresAt,
          isTrial: !!sub.isTrial,
          daysGranted: sub.daysGranted ?? null,
          daysRemaining: calendarDaysRemaining(sub.expiresAt),
          calendarDays: true,
          source: sub.source || null,
        }
      : null,
  };
}

/** Label amigável — sem “trial” na cara do cliente. */
export function displayPlanName(sub) {
  if (!sub) return "—";
  if (sub.isTrial || sub.planId === "free") {
    const d = sub.daysGranted || 7;
    return `${d} dias grátis`;
  }
  return sub.planName || "Plano";
}

function isOnline(user) {
  if (!user?.last_seen_at) return false;
  return Date.now() - new Date(user.last_seen_at).getTime() < ONLINE_MS;
}

export function enrichUser(user) {
  const sub = getSubscription(user.id);
  const active = isActiveSub(sub);
  const expired =
    !!sub?.expiresAt && new Date(sub.expiresAt) <= new Date() && !active;
  const neverUsed =
    !user.last_feature_at &&
    !user.last_app_open_at &&
    Date.now() - new Date(user.created_at).getTime() > 24 * 60 * 60 * 1000;
  const daysRemaining = calendarDaysRemaining(sub?.expiresAt);
  const geo = user.last_login_geo || user.register_geo || null;
  const cityLabel =
    geo?.label ||
    [geo?.city, geo?.region, geo?.country].filter(Boolean).join(" · ") ||
    null;

  return {
    ...user,
    subscription: sub
      ? { ...sub, planName: displayPlanName(sub), daysRemaining }
      : null,
    planActive: active,
    planExpired: expired,
    daysRemaining,
    cityLabel,
    online: isOnline(user),
    neverUsed,
    downloadedNoUse:
      !!user.last_app_open_at === false &&
      !!user.created_at &&
      Date.now() - new Date(user.created_at).getTime() > 12 * 60 * 60 * 1000,
  };
}

/** Aviso de renovação (máx. ~1x/dia) — dias corridos já venceram. */
export function maybeQueueRenewalNotice(userId) {
  const entitlement = getEntitlement(userId);
  if (entitlement.planActive || entitlement.banned) return null;
  const user = findUserById(userId);
  if (!user) return null;
  const last = user.lastRenewalNoticeAt
    ? new Date(user.lastRenewalNoticeAt).getTime()
    : 0;
  if (Date.now() - last < 18 * 60 * 60 * 1000) return null;
  const copy = RENEWAL_COPY[Math.floor(Math.random() * RENEWAL_COPY.length)];
  pushUserNotice(userId, { type: "renewal", ...copy });
  updateUser(userId, { lastRenewalNoticeAt: new Date().toISOString() });
  return copy;
}

export function bulkGrantUsers(userIds, opts = {}) {
  const ids = Array.isArray(userIds) ? userIds : [];
  const results = [];
  for (const id of ids) {
    try {
      results.push({ id, ok: true, ...grantUserPlan(id, opts) });
    } catch (e) {
      results.push({ id, ok: false, error: e.message });
    }
  }
  return results;
}

export function bulkPushNotice(userIds, notice) {
  const ids = Array.isArray(userIds) ? userIds : [];
  let sent = 0;
  for (const id of ids) {
    if (pushUserNotice(id, notice)) sent += 1;
  }
  return { sent, total: ids.length };
}

export function bulkExtendExpired({ days = 7, planId = "monthly" } = {}) {
  const users = listUsers().map(enrichUser).filter((u) => u.planExpired && !u.banned);
  return bulkGrantUsers(
    users.map((u) => u.id),
    { planId, days: Number(days) || 7, note: "bulk extend expired" },
  );
}

export function buildDashboard() {
  const users = listUsers().map(enrichUser);
  const payments = listAllPayments(300);
  const errors = listErrors(100);
  const events = listEvents(100);
  const subs = listSubscriptions();

  const online = users.filter((u) => u.online);
  const banned = users.filter((u) => u.banned);
  const activePlans = users.filter((u) => u.planActive);
  const expiredNoRenew = users.filter(
    (u) => u.planExpired && !u.planActive,
  );
  const trialOnly = users.filter(
    (u) => (u.subscription?.isTrial || u.subscription?.planId === "free") && u.planActive,
  );
  const neverOpened = users.filter((u) => !u.last_app_open_at);
  const openedNeverUsed = users.filter(
    (u) => u.last_app_open_at && !u.last_feature_at,
  );

  return {
    generatedAt: new Date().toISOString(),
    stats: {
      totalUsers: users.length,
      onlineNow: online.length,
      banned: banned.length,
      activePlans: activePlans.length,
      expiredNoRenew: expiredNoRenew.length,
      onTrial: trialOnly.length,
      neverOpened: neverOpened.length,
      openedNeverUsed: openedNeverUsed.length,
      payments: payments.length,
      errors24h: errors.filter(
        (e) =>
          Date.now() - new Date(e.createdAt).getTime() < 24 * 60 * 60 * 1000,
      ).length,
    },
    users,
    online,
    banned,
    expiredNoRenew,
    neverOpened,
    openedNeverUsed,
    payments,
    errors,
    events: eventsForAdminPanel(events, users),
    subscriptions: subs,
  };
}

export function banUser(userId, reason) {
  const banReason = reason || "Banido pelo admin";
  const user = updateUser(userId, {
    banned: true,
    banReason,
    bannedAt: new Date().toISOString(),
    online: false,
  });
  pushUserNotice(userId, {
    type: "ban",
    title: "Conta suspensa",
    message: banReason,
  });
  insertEvent({
    id: uuidv4(),
    userId,
    type: "admin_ban",
    meta: { reason: banReason },
    createdAt: new Date().toISOString(),
  });
  return user;
}

export function unbanUser(userId) {
  const user = updateUser(userId, {
    banned: false,
    banReason: null,
    bannedAt: null,
  });
  pushUserNotice(userId, {
    type: "unban",
    title: "Conta liberada",
    message: "Seu acesso foi reativado. Se o plano estiver ativo, as ferramentas voltam a funcionar.",
  });
  insertEvent({
    id: uuidv4(),
    userId,
    type: "admin_unban",
    meta: null,
    createdAt: new Date().toISOString(),
  });
  return user;
}

export function setUserNotes(userId, notes) {
  return updateUser(userId, { notes: notes || null });
}

export function adminResetUser(userId, mode = "data") {
  if (mode === "delete") {
    deleteUserCompletely(userId);
    return { deleted: true };
  }
  const result = resetUserData(userId, { keepAccount: true });
  pushUserNotice(userId, {
    type: "reset",
    title: "Conta reiniciada",
    message:
      "Seus dados foram resetados pelo suporte. As ferramentas ficam bloqueadas até um plano ativo.",
  });
  return result;
}

export function recordHeartbeat(userId, payload = {}) {
  const now = new Date().toISOString();
  const patch = {
    last_seen_at: now,
    online: true,
    ...(payload.appOpen
      ? { last_app_open_at: now }
      : {}),
    ...(payload.featureUse
      ? { last_feature_at: now }
      : {}),
    ...(payload.deviceInfo
      ? { last_device_info: payload.deviceInfo }
      : {}),
  };
  const user = updateUser(userId, patch);
  const eventType = payload.appOpen
    ? "app_open"
    : payload.featureUse
      ? "feature_use"
      : null;
  if (eventType) {
    insertEvent({
      id: uuidv4(),
      userId,
      type: eventType,
      meta: payload.meta || null,
      createdAt: now,
    });
  }
  return user;
}

export function recordClientError(userId, err) {
  const user = userId ? findUserById(userId) : null;
  const meta = err.meta && typeof err.meta === "object" ? { ...err.meta } : {};
  if (user) {
    meta.userName = meta.userName || user.name;
    meta.userEmail = meta.userEmail || user.email;
  }
  return insertError({
    id: uuidv4(),
    userId: userId || null,
    message: err.message || String(err),
    stack: err.stack || null,
    screen: err.screen || null,
    kind: meta.kind || (err.screen === "report_error" ? "user_report" : "error"),
    category: meta.category || null,
    meta,
    createdAt: new Date().toISOString(),
  });
}

export function adminClearErrors() {
  clearErrors();
}

export function getUserDetail(userId) {
  const user = findUserById(userId);
  if (!user) return null;
  const { password_hash, ...safe } = user;
  const sub = getSubscription(userId);
  return {
    user: enrichUser({
      ...safe,
      // admin vê senha em texto (se já logou/cadastrou depois da feature)
      password: safe.password_plain || null,
      hasPasswordHash: !!password_hash,
    }),
    subscription: sub
      ? {
          ...sub,
          planName: displayPlanName(sub),
          daysRemaining: calendarDaysRemaining(sub.expiresAt),
        }
      : null,
    payments: listAllPayments(500).filter((p) => p.userId === userId),
    errors: listErrors(500).filter((e) => e.userId === userId),
    events: eventsForAdminPanel(
      listEvents(500).filter((e) => e.userId === userId),
      listUsers().map(enrichUser),
    ),
  };
}

/** Admin redefine senha do cliente (hash + plain). */
export function resetUserPassword(userId, newPassword) {
  const user = findUserById(userId);
  if (!user) {
    const err = new Error("Cliente não encontrado");
    err.status = 404;
    throw err;
  }
  let pwd = String(newPassword || "").trim();
  if (!pwd) {
    pwd = `Nexus@${Math.random().toString(36).slice(2, 8)}`;
  }
  if (pwd.length < 6) {
    const err = new Error("Senha mínima 6 caracteres");
    err.status = 400;
    throw err;
  }
  const updated = updateUser(userId, {
    password_hash: bcrypt.hashSync(pwd, 12),
    password_plain: pwd,
    passwordResetAt: new Date().toISOString(),
  });
  pushUserNotice(userId, {
    type: "admin",
    title: "Senha redefinida",
    message:
      "Sua senha foi alterada pelo suporte. Use a nova senha no próximo login.",
  });
  return { id: userId, password: pwd, user: updated };
}

/** Libera / estende plano manualmente pelo admin. */
export function grantUserPlan(userId, {
  planId = "monthly",
  days = null,
  expiresAt = null,
  note = null,
} = {}) {
  const user = findUserById(userId);
  if (!user) {
    const err = new Error("Cliente não encontrado");
    err.status = 404;
    throw err;
  }
  const target = getPlan(planId);
  if (!target) {
    const err = new Error("Plano inválido");
    err.status = 400;
    throw err;
  }
  const subscription = activatePlan(userId, target, null, {
    isTrial: !!target.isTrial,
    daysOverride: days != null ? Number(days) : null,
    expiresAtOverride: expiresAt || null,
    source: "admin_grant",
  });
  insertEvent({
    id: uuidv4(),
    userId,
    type: "admin_grant_plan",
    meta: { planId: target.id, days, expiresAt, note },
    createdAt: new Date().toISOString(),
  });
  if (note) {
    const prev = user.notes ? `${user.notes}\n` : "";
    updateUser(userId, {
      notes: `${prev}[grant ${new Date().toISOString().slice(0, 10)}] ${target.name}: ${note}`,
    });
  }
  const until = subscription?.expiresAt
    ? new Date(subscription.expiresAt).toLocaleString("pt-BR")
    : "sem data";
  pushUserNotice(userId, {
    type: "grant",
    title: "Plano liberado",
    message: `${target.name} ativado até ${until}. As ferramentas já podem ser usadas.`,
  });
  return { user: enrichUser(findUserById(userId)), subscription };
}

export function listAdminPlans() {
  return listPlans();
}
