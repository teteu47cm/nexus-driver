const BASE = process.env.MISTICPAY_BASE_URL || "https://api.misticpay.com/api";

function authHeader() {
  const id = process.env.MISTICPAY_CLIENT_ID;
  const secret = process.env.MISTICPAY_CLIENT_SECRET;
  if (!id || !secret) {
    throw new Error(
      "Configure MISTICPAY_CLIENT_ID e MISTICPAY_CLIENT_SECRET no .env",
    );
  }
  const token = Buffer.from(`${id}:${secret}`).toString("base64");
  return `Basic ${token}`;
}

async function mistiFetch(path, { method = "GET", body } = {}) {
  const res = await fetch(`${BASE}${path}`, {
    method,
    headers: {
      Authorization: authHeader(),
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = new Error(json.message || json.code || `Mistipay ${res.status}`);
    err.status = res.status;
    err.code = json.code;
    err.details = json;
    throw err;
  }
  return json;
}

export async function createPixCharge({
  amount,
  payerName,
  payerDocument,
  transactionId,
  description,
  projectWebhook,
}) {
  return mistiFetch("/transactions/create", {
    method: "POST",
    body: {
      amount,
      payerName,
      payerDocument: String(payerDocument).replace(/\D/g, ""),
      transactionId,
      description,
      ...(projectWebhook ? { projectWebhook } : {}),
    },
  });
}

export async function checkTransaction(transactionId) {
  return mistiFetch("/transactions/check", {
    method: "POST",
    body: { transactionId: String(transactionId) },
  });
}

export function isPaidStatus(status) {
  const s = String(status || "").toUpperCase();
  return s === "COMPLETO" || s === "COMPLETED" || s === "PAID" || s === "APPROVED";
}
