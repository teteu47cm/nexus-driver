import crypto from "crypto";
import { v4 as uuidv4 } from "uuid";
import {
  findLicenseKeyByCode,
  insertLicenseKeys,
  listLicenseKeys,
  updateLicenseKey,
} from "./db.js";
import { getPlan } from "./plans.js";
import { activatePlan } from "./payments.js";

const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

function chunk(len = 4) {
  const bytes = crypto.randomBytes(len);
  let out = "";
  for (let i = 0; i < len; i++) {
    out += ALPHABET[bytes[i] % ALPHABET.length];
  }
  return out;
}

export function generateLicenseCode() {
  return `NEXUS-${chunk()}-${chunk()}-${chunk()}`;
}

export function normalizeLicenseCode(raw) {
  const cleaned = String(raw || "")
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "");
  if (cleaned.startsWith("NEXUS") && cleaned.length >= 17) {
    const body = cleaned.slice(5);
    return `NEXUS-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}`;
  }
  return cleaned;
}

/**
 * Cria keys no admin.
 * mode=date → expiresAt fixa (data que você escolher)
 * mode=days → validade em dias a partir do resgate
 */
export function createLicenseKeys({
  planId,
  mode = "date",
  expiresAt,
  days,
  quantity = 1,
  note,
} = {}) {
  const plan = getPlan(planId);
  if (!plan || plan.isFree) {
    const err = new Error("Escolha um plano pago (mensal / trimestral / anual)");
    err.status = 400;
    throw err;
  }

  const qty = Math.min(Math.max(Number(quantity) || 1, 1), 50);
  const now = new Date().toISOString();
  const keys = [];

  for (let i = 0; i < qty; i++) {
    let code = generateLicenseCode();
    while (findLicenseKeyByCode(code)) {
      code = generateLicenseCode();
    }

    const row = {
      id: uuidv4(),
      code,
      planId: plan.id,
      planName: plan.name,
      mode: mode === "days" ? "days" : "date",
      days: null,
      expiresAt: null,
      status: "unused",
      note: note ? String(note).trim() : null,
      createdAt: now,
      usedAt: null,
      usedByUserId: null,
      revokedAt: null,
    };

    if (row.mode === "days") {
      const d = Number(days);
      if (!d || d < 1 || d > 3660) {
        const err = new Error("Informe days entre 1 e 3660");
        err.status = 400;
        throw err;
      }
      row.days = Math.floor(d);
    } else {
      if (!expiresAt) {
        const err = new Error("Informe expiresAt (data final do plano)");
        err.status = 400;
        throw err;
      }
      const exp = new Date(expiresAt);
      if (Number.isNaN(exp.getTime())) {
        const err = new Error("expiresAt inválida");
        err.status = 400;
        throw err;
      }
      if (exp.getTime() <= Date.now()) {
        const err = new Error("A data de validade precisa ser no futuro");
        err.status = 400;
        throw err;
      }
      row.expiresAt = exp.toISOString();
    }

    keys.push(row);
  }

  insertLicenseKeys(keys);
  return keys;
}

export function redeemLicenseKey(userId, rawCode) {
  const code = normalizeLicenseCode(rawCode);
  if (!code.startsWith("NEXUS-") || code.length < 18) {
    const err = new Error("Key inválida");
    err.status = 400;
    throw err;
  }

  const key = findLicenseKeyByCode(code);
  if (!key) {
    const err = new Error("Key não encontrada");
    err.status = 404;
    throw err;
  }
  if (key.status === "revoked") {
    const err = new Error("Key revogada");
    err.status = 410;
    throw err;
  }
  if (key.status === "used") {
    const err = new Error("Key já foi resgatada");
    err.status = 409;
    throw err;
  }

  const plan = getPlan(key.planId);
  if (!plan) {
    const err = new Error("Plano da key não existe mais");
    err.status = 500;
    throw err;
  }

  let subscription;
  if (key.mode === "days") {
    subscription = activatePlan(userId, plan, null, {
      isTrial: false,
      daysOverride: key.days,
      source: "license_key",
      licenseKeyId: key.id,
    });
  } else {
    if (new Date(key.expiresAt).getTime() <= Date.now()) {
      const err = new Error("Key expirada (data já passou)");
      err.status = 410;
      throw err;
    }
    subscription = activatePlan(userId, plan, null, {
      isTrial: false,
      expiresAtOverride: key.expiresAt,
      source: "license_key",
      licenseKeyId: key.id,
    });
  }

  updateLicenseKey(key.id, {
    status: "used",
    usedAt: new Date().toISOString(),
    usedByUserId: userId,
  });

  return {
    key: {
      code: key.code,
      planId: key.planId,
      planName: key.planName,
      mode: key.mode,
    },
    subscription,
  };
}

export function revokeLicenseKey(id) {
  const list = listLicenseKeys(5000);
  const key = list.find((k) => k.id === id);
  if (!key) {
    const err = new Error("Key não encontrada");
    err.status = 404;
    throw err;
  }
  if (key.status === "used") {
    const err = new Error("Não dá para revogar key já usada");
    err.status = 409;
    throw err;
  }
  return updateLicenseKey(id, {
    status: "revoked",
    revokedAt: new Date().toISOString(),
  });
}
