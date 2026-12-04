import { v4 as uuidv4 } from "uuid";
import {
  findCouponByCode,
  findPaymentByTransactionId,
  findUserById,
  getSubscription as getSub,
  insertCoupon,
  insertCrmNote,
  insertEvent,
  listAllPayments,
  listCoupons,
  listCrmNotes,
  listUsers,
  updateCoupon,
  updatePayment,
  updateUser,
} from "./db.js";
import { activatePlan, calendarDaysRemaining } from "./payments.js";
import { getPlan, listPlans, updatePlanCatalog } from "./plans.js";
import {
  displayPlanName,
  enrichUser,
  isActiveSub,
  pushUserNotice,
} from "./admin.js";

function isPaid(status) {
  const s = String(status || "").toUpperCase();
  return (
    s === "COMPLETO" ||
    s === "PAGO" ||
    s === "PAID" ||
    s === "APPROVED" ||
    s === "COMPLETE"
  );
}

function isPending(status) {
  const s = String(status || "").toUpperCase();
  return s.includes("PEND") || s === "WAITING" || s === "CREATED";
}

function startOfDay(d = new Date()) {
  return new Date(d.getFullYear(), d.getMonth(), d.getDate());
}

function startOfMonth(d = new Date()) {
  return new Date(d.getFullYear(), d.getMonth(), 1);
}

export function buildFinanceStats() {
  const payments = listAllPayments(5000);
  const paid = payments.filter((p) => isPaid(p.status) || p.paidAt);
  const pending = payments.filter(
    (p) => !p.paidAt && isPending(p.status) && !isPaid(p.status),
  );

  const day0 = startOfDay().getTime();
  const month0 = startOfMonth().getTime();

  const paidToday = paid.filter(
    (p) => new Date(p.paidAt || p.updatedAt || p.createdAt).getTime() >= day0,
  );
  const paidMonth = paid.filter(
    (p) => new Date(p.paidAt || p.updatedAt || p.createdAt).getTime() >= month0,
  );

  const sum = (arr) =>
    arr.reduce((acc, p) => acc + (Number(p.amount) || 0), 0);

  const revenueToday = sum(paidToday);
  const revenueMonth = sum(paidMonth);
  const revenueTotal = sum(paid);
  const pendingAmount = sum(pending);
  const ticketMedio =
    paidMonth.length > 0 ? revenueMonth / paidMonth.length : 0;

  const users = listUsers().map(enrichUser);
  const everTrial = users.filter(
    (u) => u.subscription?.isTrial || u.subscription?.trialUsed || u.trialUsed,
  ).length;
  const paidCustomers = users.filter(
    (u) =>
      u.subscription &&
      !u.subscription.isTrial &&
      (u.planActive || u.planExpired),
  ).length;
  const conversion =
    everTrial > 0 ? Math.round((paidCustomers / everTrial) * 1000) / 10 : 0;

  const expiringSoon = users.filter((u) => {
    if (!u.planActive || u.banned) return false;
    const left = u.daysRemaining;
    return left != null && left >= 0 && left <= 3;
  });

  return {
    revenueToday,
    revenueMonth,
    revenueTotal,
    pendingCount: pending.length,
    pendingAmount,
    paidTodayCount: paidToday.length,
    paidMonthCount: paidMonth.length,
    paidTotalCount: paid.length,
    ticketMedio,
    conversionTrialToPaid: conversion,
    everTrial,
    paidCustomers,
    expiringSoonCount: expiringSoon.length,
    expiringSoon: expiringSoon.slice(0, 100),
    recentPaid: paid.slice(0, 20),
    recentPending: pending.slice(0, 20),
    plans: listPlans(),
  };
}

export function validateCoupon(code, { planId, userId } = {}) {
  const coupon = findCouponByCode(code);
  if (!coupon || coupon.active === false) {
    const err = new Error("Cupom inválido ou inativo");
    err.status = 404;
    throw err;
  }
  if (coupon.expiresAt && new Date(coupon.expiresAt) <= new Date()) {
    const err = new Error("Cupom expirado");
    err.status = 410;
    throw err;
  }
  if (
    coupon.maxUses != null &&
    Number(coupon.usedCount || 0) >= Number(coupon.maxUses)
  ) {
    const err = new Error("Cupom esgotado");
    err.status = 409;
    throw err;
  }
  if (
    Array.isArray(coupon.planIds) &&
    coupon.planIds.length &&
    planId &&
    !coupon.planIds.includes(planId)
  ) {
    const err = new Error("Cupom não vale para este plano");
    err.status = 400;
    throw err;
  }
  return coupon;
}

/** Aplica cupom sobre o valor do plano. Retorna amount final + bônus de dias. */
export function applyCouponToPlan(plan, coupon) {
  let amount = Number(plan.amount) || 0;
  let bonusDays = 0;
  const type = coupon.type || "percent";
  const value = Number(coupon.value) || 0;

  if (type === "percent") {
    amount = amount * (1 - Math.min(100, Math.max(0, value)) / 100);
  } else if (type === "fixed") {
    amount = Math.max(0, amount - value);
  } else if (type === "days") {
    bonusDays = Math.floor(value);
  }

  amount = Math.round(amount * 100) / 100;
  return { amount, bonusDays, coupon };
}

export function createCoupon({
  code,
  type = "percent",
  value = 10,
  maxUses = null,
  expiresAt = null,
  planIds = null,
  note = null,
} = {}) {
  const normalized = String(code || "")
    .trim()
    .toUpperCase()
    .replace(/\s+/g, "");
  if (!normalized || normalized.length < 3) {
    const err = new Error("Código do cupom muito curto");
    err.status = 400;
    throw err;
  }
  if (findCouponByCode(normalized)) {
    const err = new Error("Cupom já existe");
    err.status = 409;
    throw err;
  }
  const allowed = ["percent", "fixed", "days"];
  if (!allowed.includes(type)) {
    const err = new Error("type deve ser percent|fixed|days");
    err.status = 400;
    throw err;
  }
  return insertCoupon({
    id: uuidv4(),
    code: normalized,
    type,
    value: Number(value),
    maxUses: maxUses != null ? Number(maxUses) : null,
    usedCount: 0,
    expiresAt: expiresAt || null,
    planIds: Array.isArray(planIds) ? planIds : null,
    note: note || null,
    active: true,
    createdAt: new Date().toISOString(),
  });
}

export function setCouponActive(id, active) {
  return updateCoupon(id, { active: !!active });
}

export function bumpCouponUse(code) {
  const c = findCouponByCode(code);
  if (!c) return null;
  return updateCoupon(c.id, { usedCount: Number(c.usedCount || 0) + 1 });
}

export function markPaymentPaid(transactionId, { note } = {}) {
  let payment = findPaymentByTransactionId(transactionId);
  if (!payment) {
    const err = new Error("Pagamento não encontrado");
    err.status = 404;
    throw err;
  }
  if (payment.paidAt && isPaid(payment.status)) {
    return {
      payment,
      subscription: getSub(payment.userId),
      alreadyPaid: true,
    };
  }

  const plan = getPlan(payment.planId);
  payment = updatePayment(payment.transactionId, {
    status: "COMPLETO",
    paidAt: new Date().toISOString(),
    markedPaidManual: true,
    markPaidNote: note || null,
    updatedAt: new Date().toISOString(),
  });

  let subscription = getSub(payment.userId);
  if (plan) {
    const bonus = Number(payment.couponBonusDays) || 0;
    subscription = activatePlan(payment.userId, plan, payment, {
      daysOverride: bonus > 0 ? plan.days + bonus : null,
      source: "manual_mark_paid",
    });
  }

  if (payment.couponCode) bumpCouponUse(payment.couponCode);

  pushUserNotice(payment.userId, {
    type: "grant",
    title: "Pagamento confirmado",
    message: `Seu plano ${plan?.name || ""} foi liberado. Bom lucro na rua!`,
  });

  insertEvent({
    id: uuidv4(),
    userId: payment.userId,
    type: "admin_mark_paid",
    meta: { transactionId: payment.transactionId, note: note || null },
    createdAt: new Date().toISOString(),
  });

  addCrmNote(payment.userId, {
    kind: "pagamento",
    text: note || `PIX marcado como pago · ${payment.transactionId}`,
  });

  return { payment, subscription, alreadyPaid: false };
}

export function addCrmNote(userId, { kind = "nota", text } = {}) {
  if (!findUserById(userId)) {
    const err = new Error("Cliente não encontrado");
    err.status = 404;
    throw err;
  }
  const note = insertCrmNote({
    id: uuidv4(),
    userId,
    kind: kind || "nota",
    text: String(text || "").trim(),
    createdAt: new Date().toISOString(),
  });
  // espelho curto no user.notes
  const user = findUserById(userId);
  const line = `[${new Date().toISOString().slice(0, 16)}] ${kind}: ${note.text}`;
  const prev = user.notes ? `${user.notes}\n` : "";
  updateUser(userId, { notes: `${prev}${line}`.slice(-4000) });
  return note;
}

export function whatsappLink(phone) {
  const digits = String(phone || "").replace(/\D/g, "");
  if (!digits) return null;
  const withCountry = digits.startsWith("55") ? digits : `55${digits}`;
  return `https://wa.me/${withCountry}`;
}

export { listPlans, updatePlanCatalog, listCoupons, listCrmNotes, displayPlanName, calendarDaysRemaining, isActiveSub };
