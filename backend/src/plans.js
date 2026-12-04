import { getPlanOverrides, setPlanOverride } from "./db.js";

/** Catálogo base — preços/dias podem ser sobrescritos pelo admin (planOverrides). */
export const PLAN_DEFAULTS = [
  {
    id: "free",
    name: "7 dias grátis",
    days: 7,
    amount: 0,
    description:
      "7 dias corridos com copiloto completo (conta a partir da ativação, mesmo sem abrir o app)",
    badge: "Grátis",
    isFree: true,
    isTrial: true,
  },
  {
    id: "monthly",
    name: "Mensal",
    days: 30,
    amount: 9.9,
    description: "30 dias corridos de copiloto completo",
    badge: "Popular",
    isFree: false,
    isTrial: false,
  },
  {
    id: "quarterly",
    name: "Trimestral",
    days: 90,
    amount: 27.99,
    description: "90 dias corridos · melhor custo-benefício",
    badge: "Economia",
    isFree: false,
    isTrial: false,
  },
  {
    id: "yearly",
    name: "Anual",
    days: 365,
    amount: 79.9,
    description: "365 dias corridos com o maior desconto",
    badge: "Melhor oferta",
    isFree: false,
    isTrial: false,
  },
];

/** @deprecated use listPlans() — mantido pra imports antigos */
export const PLANS = PLAN_DEFAULTS;

export function listPlans() {
  const overrides = getPlanOverrides();
  return PLAN_DEFAULTS.map((base) => {
    const o = overrides[base.id] || {};
    return {
      ...base,
      name: o.name != null ? String(o.name) : base.name,
      days:
        o.days != null && Number(o.days) > 0
          ? Math.floor(Number(o.days))
          : base.days,
      amount:
        o.amount != null && Number(o.amount) >= 0
          ? Number(o.amount)
          : base.amount,
      description:
        o.description != null ? String(o.description) : base.description,
      badge: o.badge != null ? String(o.badge) : base.badge,
      isFree: base.isFree,
      isTrial: base.isTrial,
      updatedAt: o.updatedAt || null,
    };
  });
}

export function getPlan(planId) {
  return listPlans().find((p) => p.id === planId) || null;
}

export function getTrialPlan() {
  return getPlan("free");
}

export function updatePlanCatalog(planId, patch = {}) {
  const base = PLAN_DEFAULTS.find((p) => p.id === planId);
  if (!base) {
    const err = new Error("Plano inválido");
    err.status = 404;
    throw err;
  }
  const clean = {};
  if (patch.name != null) clean.name = String(patch.name).trim();
  if (patch.description != null) clean.description = String(patch.description);
  if (patch.badge != null) clean.badge = String(patch.badge);
  if (patch.days != null) {
    const d = Number(patch.days);
    if (!(d >= 1 && d <= 3660)) {
      const err = new Error("days inválido");
      err.status = 400;
      throw err;
    }
    clean.days = Math.floor(d);
  }
  if (patch.amount != null) {
    const a = Number(patch.amount);
    if (!(a >= 0) || Number.isNaN(a)) {
      const err = new Error("amount inválido");
      err.status = 400;
      throw err;
    }
    // planos free continuam 0
    clean.amount = base.isFree ? 0 : Math.round(a * 100) / 100;
  }
  setPlanOverride(planId, clean);
  return getPlan(planId);
}
