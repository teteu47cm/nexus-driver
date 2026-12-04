import { v4 as uuidv4 } from "uuid";
import {
  findPaymentByTransactionId,
  getSubscription,
  insertPayment,
  updatePayment,
  upsertSubscription,
} from "./db.js";
import { createPixCharge, checkTransaction, isPaidStatus } from "./misticpay.js";
import { getPlan } from "./plans.js";

/** Dias corridos de calendário (conta mesmo se o cliente não abrir o app). */
export function addCalendarDays(iso, days) {
  const d = new Date(iso);
  const n = Math.max(0, Math.floor(Number(days) || 0));
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString();
}

/** Dias corridos restantes até expiresAt (ceil — 1h sobrando = 1 dia). */
export function calendarDaysRemaining(expiresAt) {
  if (!expiresAt) return null;
  const ms = new Date(expiresAt).getTime() - Date.now();
  if (Number.isNaN(ms)) return null;
  if (ms <= 0) return 0;
  return Math.ceil(ms / (24 * 60 * 60 * 1000));
}

function addDays(iso, days) {
  return addCalendarDays(iso, days);
}

export function activatePlan(
  userId,
  plan,
  payment,
  {
    isTrial = false,
    daysOverride = null,
    expiresAtOverride = null,
    source = null,
    licenseKeyId = null,
  } = {},
) {
  const now = new Date().toISOString();
  const current = getSubscription(userId);

  let expiresAt;
  if (expiresAtOverride) {
    expiresAt = new Date(expiresAtOverride).toISOString();
  } else {
    const days = daysOverride != null ? Number(daysOverride) : plan.days;
    // Trial não empilha em cima de plano pago; planos pagos podem estender
    const base =
      !isTrial &&
      current?.expiresAt &&
      new Date(current.expiresAt) > new Date()
        ? current.expiresAt
        : now;
    expiresAt = addDays(base, days);
  }

  const daysGranted =
    daysOverride != null
      ? Number(daysOverride)
      : expiresAtOverride
        ? null
        : plan.days;
  const stacking =
    !isTrial &&
    current?.expiresAt &&
    new Date(current.expiresAt) > new Date();

  return upsertSubscription({
    userId,
    planId: plan.id,
    planName: plan.name,
    status: "active",
    isTrial: !!isTrial || !!plan.isTrial,
    startedAt: stacking ? current.startedAt || now : now,
    expiresAt,
    daysGranted,
    calendarDays: true,
    trialUsed: isTrial || current?.trialUsed || false,
    lastPaymentId: payment?.transactionId || current?.lastPaymentId || null,
    source: source || (payment ? "pix" : current?.source || "manual"),
    licenseKeyId: licenseKeyId || current?.licenseKeyId || null,
    updatedAt: now,
  });
}

/** 7 dias grátis — uma vez por conta. */
export function startFreeTrial(userId) {
  const plan = getPlan("free");
  if (!plan) {
    const err = new Error("Plano gratuito indisponível");
    err.status = 500;
    throw err;
  }
  const current = getSubscription(userId);
  if (current?.trialUsed) {
    const err = new Error("Você já usou o teste grátis de 7 dias");
    err.status = 409;
    throw err;
  }
  if (
    current?.status === "active" &&
    current.expiresAt &&
    new Date(current.expiresAt) > new Date() &&
    !current.isTrial
  ) {
    const err = new Error("Você já tem um plano pago ativo");
    err.status = 409;
    throw err;
  }
  return activatePlan(userId, plan, null, { isTrial: true });
}

export async function startPlanCheckout({
  user,
  planId,
  payerName,
  payerDocument,
  webhookBase,
  couponCode = null,
}) {
  const plan = getPlan(planId);
  if (!plan) {
    const err = new Error("Plano inválido");
    err.status = 400;
    throw err;
  }
  if (plan.isFree || plan.amount <= 0) {
    const err = new Error(
      "Plano gratuito não usa PIX — use o teste de 7 dias",
    );
    err.status = 400;
    throw err;
  }

  let amount = Number(plan.amount);
  let couponBonusDays = 0;
  let appliedCoupon = null;
  if (couponCode) {
    const { validateCoupon, applyCouponToPlan } = await import("./commerce.js");
    const coupon = validateCoupon(couponCode, {
      planId: plan.id,
      userId: user.id,
    });
    const applied = applyCouponToPlan(plan, coupon);
    amount = applied.amount;
    couponBonusDays = applied.bonusDays;
    appliedCoupon = coupon;
    // reserva uso no create; se quiser só no pago, comente bump aqui
    // bump no markPaid/webhook — aqui só guarda o código
  }

  if (amount <= 0 && couponBonusDays <= 0) {
    const err = new Error("Valor do PIX inválido após cupom");
    err.status = 400;
    throw err;
  }

  // Cupom 100% off → libera direto sem PIX
  if (amount <= 0) {
    const payment = insertPayment({
      id: uuidv4(),
      userId: user.id,
      planId: plan.id,
      amount: 0,
      currency: "BRL",
      status: "COMPLETO",
      transactionId: `nexus_free_${uuidv4().slice(0, 8)}`,
      externalId: null,
      payerName: payerName || user.name,
      payerDocument: String(payerDocument || "").replace(/\D/g, ""),
      gateway: "coupon",
      couponCode: appliedCoupon?.code || null,
      couponBonusDays,
      createdAt: new Date().toISOString(),
      paidAt: new Date().toISOString(),
    });
    const { bumpCouponUse } = await import("./commerce.js");
    if (appliedCoupon) bumpCouponUse(appliedCoupon.code);
    activatePlan(user.id, plan, payment, {
      daysOverride:
        couponBonusDays > 0 ? plan.days + couponBonusDays : plan.days,
      source: "coupon_100",
    });
    return { payment, plan, misti: null, freeViaCoupon: true };
  }

  const transactionId = `nexus_${user.id.slice(0, 8)}_${uuidv4().slice(0, 8)}`;
  const projectWebhook = webhookBase
    ? `${webhookBase.replace(/\/$/, "")}/api/v1/payments/webhook/misticpay`
    : process.env.MISTICPAY_WEBHOOK_URL || undefined;

  const misti = await createPixCharge({
    amount,
    payerName: payerName || user.name,
    payerDocument,
    transactionId,
    description: `${plan.name} — Nexus Driver${appliedCoupon ? ` · cupom ${appliedCoupon.code}` : ""}`,
    projectWebhook,
  });

  const data = misti.data || misti;
  const externalId = String(data.transactionId || transactionId);
  const payment = insertPayment({
    id: uuidv4(),
    userId: user.id,
    planId: plan.id,
    amount,
    listAmount: plan.amount,
    currency: "BRL",
    status: "PENDENTE",
    transactionId,
    externalId,
    payerName: payerName || user.name,
    payerDocument: String(payerDocument).replace(/\D/g, ""),
    copyPaste: data.copyPaste || null,
    qrCodeBase64: data.qrCodeBase64 || null,
    qrcodeUrl: data.qrcodeUrl || null,
    gateway: "misticpay",
    couponCode: appliedCoupon?.code || null,
    couponBonusDays,
    rawCreate: data,
    createdAt: new Date().toISOString(),
    paidAt: null,
  });

  return { payment, plan, misti: data };
}

export async function syncPaymentStatus(transactionId) {
  let payment = findPaymentByTransactionId(transactionId);
  if (!payment) {
    const err = new Error("Pagamento não encontrado");
    err.status = 404;
    throw err;
  }

  const misti = await checkTransaction(payment.externalId || payment.transactionId);
  const data = misti.data || misti;
  const state = data.transactionState || data.status || payment.status;

  payment = updatePayment(payment.transactionId, {
    status: state,
    rawCheck: data,
    updatedAt: new Date().toISOString(),
  });

  if (isPaidStatus(state) && !payment.paidAt) {
    const plan = getPlan(payment.planId);
    payment = updatePayment(payment.transactionId, {
      status: "COMPLETO",
      paidAt: new Date().toISOString(),
    });
    if (plan) {
      const bonus = Number(payment.couponBonusDays) || 0;
      activatePlan(payment.userId, plan, payment, {
        daysOverride: bonus > 0 ? plan.days + bonus : null,
      });
    }
    if (payment.couponCode) {
      const { bumpCouponUse } = await import("./commerce.js");
      bumpCouponUse(payment.couponCode);
    }
  }

  return {
    payment,
    subscription: getSubscription(payment.userId),
  };
}

export function applyWebhookPayload(body) {
  const transactionId =
    body.transactionId ||
    body.clientTransactionId ||
    body?.transaction?.clientTransactionId ||
    body?.transaction?.transactionId;
  const status = body.status || body.transactionState || body?.transaction?.status;

  if (!transactionId) {
    return { ok: false, reason: "missing_transaction_id" };
  }

  let payment = findPaymentByTransactionId(String(transactionId));
  if (!payment) {
    // Mistipay às vezes manda o ID interno; tenta externalId
    payment = findPaymentByTransactionId(String(body.id || ""));
  }
  if (!payment) {
    return { ok: false, reason: "payment_not_found", transactionId };
  }

  payment = updatePayment(payment.transactionId, {
    status: status || payment.status,
    webhookAt: new Date().toISOString(),
    rawWebhook: body,
  });

  if (isPaidStatus(status) && !payment.paidAt) {
    const plan = getPlan(payment.planId);
    payment = updatePayment(payment.transactionId, {
      status: "COMPLETO",
      paidAt: new Date().toISOString(),
    });
    if (plan) {
      const bonus = Number(payment.couponBonusDays) || 0;
      activatePlan(payment.userId, plan, payment, {
        daysOverride: bonus > 0 ? plan.days + bonus : null,
      });
    }
    if (payment.couponCode) {
      import("./commerce.js").then(({ bumpCouponUse }) =>
        bumpCouponUse(payment.couponCode),
      );
    }
  }

  return {
    ok: true,
    payment,
    subscription: getSubscription(payment.userId),
  };
}
