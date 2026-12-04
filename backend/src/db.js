import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataDir = path.join(__dirname, "..", "data");
fs.mkdirSync(dataDir, { recursive: true });
const dbPath =
  process.env.DATABASE_PATH || path.join(dataDir, "nexus-users.json");

function emptyDb() {
  return {
    users: [],
    payments: [],
    subscriptions: [],
    errors: [],
    events: [],
    licenseKeys: [],
    coupons: [],
    planOverrides: {},
    crmNotes: [],
  };
}

function load() {
  if (!fs.existsSync(dbPath)) {
    return emptyDb();
  }
  const raw = JSON.parse(fs.readFileSync(dbPath, "utf8"));
  return {
    users: raw.users || [],
    payments: raw.payments || [],
    subscriptions: raw.subscriptions || [],
    errors: raw.errors || [],
    events: raw.events || [],
    licenseKeys: raw.licenseKeys || [],
    coupons: raw.coupons || [],
    planOverrides:
      raw.planOverrides && typeof raw.planOverrides === "object"
        ? raw.planOverrides
        : {},
    crmNotes: raw.crmNotes || [],
  };
}

function save(data) {
  fs.writeFileSync(dbPath, JSON.stringify(data, null, 2), "utf8");
}

export function findUserByEmail(email) {
  const db = load();
  return db.users.find((u) => u.email === email) || null;
}

export function findUserById(id) {
  const db = load();
  return db.users.find((u) => u.id === id) || null;
}

export function insertUser(user) {
  const db = load();
  db.users.push(user);
  save(db);
  return user;
}

export function updateUser(id, patch) {
  const db = load();
  const idx = db.users.findIndex((u) => u.id === id);
  if (idx < 0) return null;
  db.users[idx] = { ...db.users[idx], ...patch };
  save(db);
  return db.users[idx];
}

export function deleteUserCompletely(userId) {
  const db = load();
  db.users = db.users.filter((u) => u.id !== userId);
  db.payments = db.payments.filter((p) => p.userId !== userId);
  db.subscriptions = db.subscriptions.filter((s) => s.userId !== userId);
  db.errors = db.errors.filter((e) => e.userId !== userId);
  db.events = db.events.filter((e) => e.userId !== userId);
  save(db);
  return true;
}

export function resetUserData(userId, { keepAccount = true } = {}) {
  const db = load();
  const user = db.users.find((u) => u.id === userId);
  if (!user) return null;

  db.payments = db.payments.filter((p) => p.userId !== userId);
  db.subscriptions = db.subscriptions.filter((s) => s.userId !== userId);
  db.errors = db.errors.filter((e) => e.userId !== userId);
  db.events = db.events.filter((e) => e.userId !== userId);

  if (keepAccount) {
    const idx = db.users.findIndex((u) => u.id === userId);
    db.users[idx] = {
      ...user,
      banned: false,
      banReason: null,
      bannedAt: null,
      trialUsed: false,
      last_seen_at: null,
      last_app_open_at: null,
      last_feature_at: null,
      online: false,
      pendingNotices: [],
      notes: user.notes || null,
      resetAt: new Date().toISOString(),
    };
  } else {
    db.users = db.users.filter((u) => u.id !== userId);
  }
  save(db);
  return keepAccount ? findUserById(userId) : true;
}

export function listUsers(limit = 2000) {
  const db = load();
  return db.users
    .slice()
    .sort((a, b) => (b.created_at || "").localeCompare(a.created_at || ""))
    .slice(0, limit)
    .map(({ password_hash, password_plain, ...rest }) => ({
      ...rest,
      // lista não expõe senha; detalhe do admin sim
      hasPassword: !!(password_hash || password_plain),
    }));
}

export function insertPayment(payment) {
  const db = load();
  db.payments.push(payment);
  save(db);
  return payment;
}

export function findPaymentByTransactionId(transactionId) {
  const db = load();
  return (
    db.payments.find(
      (p) =>
        p.transactionId === String(transactionId) ||
        p.externalId === String(transactionId),
    ) || null
  );
}

export function updatePayment(transactionId, patch) {
  const db = load();
  const idx = db.payments.findIndex(
    (p) =>
      p.transactionId === String(transactionId) ||
      p.externalId === String(transactionId),
  );
  if (idx < 0) return null;
  db.payments[idx] = { ...db.payments[idx], ...patch };
  save(db);
  return db.payments[idx];
}

export function listPaymentsByUser(userId) {
  const db = load();
  return db.payments
    .filter((p) => p.userId === userId)
    .sort((a, b) => (b.createdAt || "").localeCompare(a.createdAt || ""));
}

export function listAllPayments(limit = 500) {
  const db = load();
  return db.payments
    .slice()
    .sort((a, b) => (b.createdAt || "").localeCompare(a.createdAt || ""))
    .slice(0, limit);
}

export function upsertSubscription(sub) {
  const db = load();
  const idx = db.subscriptions.findIndex((s) => s.userId === sub.userId);
  if (idx >= 0) {
    db.subscriptions[idx] = { ...db.subscriptions[idx], ...sub };
  } else {
    db.subscriptions.push(sub);
  }
  save(db);
  return idx >= 0 ? db.subscriptions[idx] : sub;
}

export function getSubscription(userId) {
  const db = load();
  return db.subscriptions.find((s) => s.userId === userId) || null;
}

export function listSubscriptions() {
  return load().subscriptions;
}

export function insertError(err) {
  const db = load();
  db.errors.unshift(err);
  db.errors = db.errors.slice(0, 2000);
  save(db);
  return err;
}

export function listErrors(limit = 200) {
  return load().errors.slice(0, limit);
}

export function clearErrors() {
  const db = load();
  db.errors = [];
  save(db);
}

export function insertEvent(event) {
  const db = load();
  db.events.unshift(event);
  db.events = db.events.slice(0, 5000);
  save(db);
  return event;
}

export function listEvents(limit = 300) {
  return load().events.slice(0, limit);
}

export function getRawDb() {
  return load();
}

export function insertLicenseKeys(keys) {
  const db = load();
  db.licenseKeys.push(...keys);
  save(db);
  return keys;
}

export function findLicenseKeyByCode(code) {
  const db = load();
  const normalized = String(code || "").trim().toUpperCase();
  return (
    db.licenseKeys.find((k) => String(k.code).toUpperCase() === normalized) ||
    null
  );
}

export function updateLicenseKey(id, patch) {
  const db = load();
  const idx = db.licenseKeys.findIndex((k) => k.id === id);
  if (idx < 0) return null;
  db.licenseKeys[idx] = { ...db.licenseKeys[idx], ...patch };
  save(db);
  return db.licenseKeys[idx];
}

export function listLicenseKeys(limit = 1000) {
  const db = load();
  return db.licenseKeys
    .slice()
    .sort((a, b) => (b.createdAt || "").localeCompare(a.createdAt || ""))
    .slice(0, limit);
}

export function getPlanOverrides() {
  return { ...(load().planOverrides || {}) };
}

export function setPlanOverride(planId, patch) {
  const db = load();
  db.planOverrides = db.planOverrides || {};
  db.planOverrides[planId] = {
    ...(db.planOverrides[planId] || {}),
    ...patch,
    updatedAt: new Date().toISOString(),
  };
  save(db);
  return db.planOverrides[planId];
}

export function listCoupons() {
  return (load().coupons || [])
    .slice()
    .sort((a, b) => (b.createdAt || "").localeCompare(a.createdAt || ""));
}

export function findCouponByCode(code) {
  const normalized = String(code || "").trim().toUpperCase();
  if (!normalized) return null;
  return (
    (load().coupons || []).find(
      (c) => String(c.code || "").toUpperCase() === normalized,
    ) || null
  );
}

export function insertCoupon(coupon) {
  const db = load();
  db.coupons = db.coupons || [];
  db.coupons.unshift(coupon);
  save(db);
  return coupon;
}

export function updateCoupon(id, patch) {
  const db = load();
  const idx = (db.coupons || []).findIndex((c) => c.id === id);
  if (idx < 0) return null;
  db.coupons[idx] = { ...db.coupons[idx], ...patch };
  save(db);
  return db.coupons[idx];
}

export function listCrmNotes(userId, limit = 100) {
  return (load().crmNotes || [])
    .filter((n) => !userId || n.userId === userId)
    .sort((a, b) => (b.createdAt || "").localeCompare(a.createdAt || ""))
    .slice(0, limit);
}

export function insertCrmNote(note) {
  const db = load();
  db.crmNotes = db.crmNotes || [];
  db.crmNotes.unshift(note);
  db.crmNotes = db.crmNotes.slice(0, 5000);
  save(db);
  return note;
}

export const databaseFile = dbPath;
