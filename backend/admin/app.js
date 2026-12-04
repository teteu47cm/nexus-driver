(() => {
  const $ = (id) => document.getElementById(id);
  let data = null;
  let keysData = [];
  let plansData = [];
  let selectedUserId = null;
  let lastGeneratedKeys = "";
  const selectedIds = new Set();
  let bulkGrantTargetIds = null;

  const TAB_META = {
    overview: ["Visão geral", "Resumo ao vivo da base"],
    users: ["Clientes", "Toda a base — clique no nome para gerenciar"],
    online: ["Online agora", "Heartbeat nos últimos 2 minutos"],
    expired: ["Vencidos", "Sem renovação ativa"],
    unused: ["Baixou / não usou", "Cadastrou e pouco engajou"],
    finance: ["Caixa / Receita", "Dinheiro que entrou · conversão · pendentes"],
    payments: ["Pagamentos", "PIX / gateway Mistipay · marcar pago"],
    coupons: ["Cupons", "Desconto % · R$ · dias bônus"],
    keys: ["License Keys", "Geração e revogação"],
    plans: ["Planos", "Edite preço e dias sem deploy"],
    expiring: ["Vence em 3 dias", "Cobrar antes de expirar"],
    errors: ["Erros / Relatos", "Telemetria e tickets do app"],
    banned: ["Banidos", "Contas bloqueadas"],
    tools: ["Ferramentas", "Saúde da API e atalhos"],
  };

  let finance = null;
  let couponsData = [];

  function money(v) {
    return Number(v || 0).toLocaleString("pt-BR", {
      style: "currency",
      currency: "BRL",
    });
  }

  function cfg() {
    return {
      api: localStorage.getItem("nexus_admin_api") || location.origin,
      token: localStorage.getItem("nexus_admin_token") || "",
    };
  }

  async function api(path, opts = {}) {
    const { api, token } = cfg();
    const res = await fetch(`${api}${path}`, {
      ...opts,
      headers: {
        "Content-Type": "application/json",
        Authorization: token ? `Bearer ${token}` : "",
        ...(opts.headers || {}),
      },
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
    return body;
  }

  function toast(msg, ok = true) {
    const el = $("toast");
    el.textContent = msg;
    el.classList.remove("hidden", "ok", "bad");
    el.classList.add(ok ? "ok" : "bad");
    clearTimeout(toast._t);
    toast._t = setTimeout(() => el.classList.add("hidden"), 2800);
  }

  function fmt(dt) {
    if (!dt) return "—";
    try {
      return new Date(dt).toLocaleString("pt-BR");
    } catch {
      return dt;
    }
  }

  function esc(s) {
    return String(s ?? "")
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;")
      .replaceAll('"', "&quot;");
  }

  function table(el, headers, rowsHtml) {
    el.innerHTML = `<thead><tr>${headers.map((h) => `<th>${h}</th>`).join("")}</tr></thead><tbody>${
      rowsHtml || `<tr><td colspan="${headers.length}">Nenhum registro</td></tr>`
    }</tbody>`;
  }

  function planBadge(u) {
    if (u.banned) return '<span class="badge bad">Ban</span>';
    if (u.planActive) {
      const name = u.subscription?.planName || "Ativo";
      const left =
        u.daysRemaining != null ? ` · ${u.daysRemaining}d` : "";
      return `<span class="badge ok">${esc(name)}${esc(left)}</span>`;
    }
    if (u.planExpired) return '<span class="badge warn">Vencido</span>';
    return '<span class="badge bad">Sem plano</span>';
  }

  function syncBulkCount() {
    const el = $("bulkCount");
    if (el) el.textContent = `${selectedIds.size} selecionados`;
  }

  function userRow(u) {
    const checked = selectedIds.has(u.id) ? "checked" : "";
    const sel = selectedIds.has(u.id) ? " selected" : "";
    const ip = u.register_ip_forwarded || u.register_ip || u.last_login_ip || "—";
    const city = u.cityLabel || u.last_login_geo?.city || u.register_geo?.city || "—";
    return `<tr class="${sel}">
      <td><input type="checkbox" data-select="${u.id}" ${checked} /></td>
      <td><button class="btn-link" data-user="${u.id}">${esc(u.name || "—")}</button></td>
      <td>${esc(u.email || "")}</td>
      <td>${esc(u.phone || "—")}</td>
      <td><code>${esc(ip)}</code><br/><span class="hint" style="margin:0">${esc(city)}</span></td>
      <td>${u.online ? '<span class="badge ok">Online</span>' : '<span class="badge warn">Offline</span>'}${u.last_seen_at ? `<br/><span class="hint" style="margin:0">${esc(fmt(u.last_seen_at))}</span>` : ""}</td>
      <td>${planBadge(u)}</td>
      <td>${fmt(u.created_at)}</td>
      <td>${fmt(u.last_seen_at)}</td>
      <td><button class="ghost sm" data-user="${u.id}">Abrir</button></td>
    </tr>`;
  }

  const USER_HEADERS = [
    "",
    "Nome",
    "E-mail",
    "Tel",
    "IP / Cidade",
    "Status",
    "Plano",
    "Cadastro",
    "Visto",
    "",
  ];

  function goTab(name) {
    document.querySelectorAll("aside nav button").forEach((b) => {
      b.classList.toggle("active", b.dataset.tab === name);
    });
    document.querySelectorAll(".tab").forEach((t) => t.classList.add("hidden"));
    const sec = $(name);
    if (sec) sec.classList.remove("hidden");
    const meta = TAB_META[name] || [name, ""];
    $("tabTitle").textContent = meta[0];
    $("tabHint").textContent = meta[1];
  }

  function renderStats() {
    const s = data.stats;
    $("stats").innerHTML = [
      ["Clientes", s.totalUsers, ""],
      ["Online", s.onlineNow, "ok"],
      ["Planos ativos", s.activePlans, "accent"],
      ["Dias grátis", s.onTrial, ""],
      ["Vencidos", s.expiredNoRenew, "warn"],
      ["Nunca abriu", s.neverOpened, ""],
      ["Abriu sem usar", s.openedNeverUsed, ""],
      ["Banidos", s.banned, "bad"],
      ["Pagamentos", s.payments, ""],
      ["Erros 24h", s.errors24h, s.errors24h > 0 ? "bad" : ""],
    ]
      .map(
        ([label, val, cls]) =>
          `<div class="stat ${cls}"><b>${val ?? 0}</b><span>${label}</span></div>`,
      )
      .join("");

    if ($("heroSide")) {
      $("heroSide").innerHTML = [
        ["Online agora", s.onlineNow],
        ["Planos ativos", s.activePlans],
        ["Vencidos", s.expiredNoRenew],
        ["Dias grátis ativos", s.onTrial],
      ]
        .map(
          ([label, val]) =>
            `<div class="hero-metric"><span>${label}</span><b>${val ?? 0}</b></div>`,
        )
        .join("");
    }

    $("recentEvents").innerHTML =
      (data.events || [])
        .slice(0, 18)
        .map(
          (e) =>
            `<div><b>${esc(e.type)}</b> · ${esc(e.userId?.slice(0, 8) || "—")} · ${fmt(e.createdAt)}</div>`,
        )
        .join("") || "<div>Sem eventos</div>";

    $("recentErrors").innerHTML =
      (data.errors || [])
        .slice(0, 18)
        .map((e) => {
          const tag =
            e.kind === "user_report" || e.meta?.kind === "user_report"
              ? "RELATO"
              : "ERRO";
          const who = e.meta?.userEmail || e.userId?.slice(0, 8) || "—";
          return `<div><b>[${esc(tag)}]</b> ${esc(e.message)}<br/><span>${fmt(e.createdAt)} · ${esc(who)} · ${esc(e.category || e.screen || "")}</span></div>`;
        })
        .join("") || "<div>Sem erros</div>";
  }

  function filteredUsers() {
    const q = ($("userSearch")?.value || "").trim().toLowerCase();
    const plan = $("userFilterPlan")?.value || "all";
    return (data.users || []).filter((u) => {
      if (plan === "active" && !u.planActive) return false;
      if (plan === "expired" && !u.planExpired) return false;
      if (plan === "none" && (u.planActive || u.planExpired)) return false;
      if (plan === "trial" && !(u.subscription?.isTrial && u.planActive)) return false;
      if (plan === "banned" && !u.banned) return false;
      if (!q) return true;
      const blob = `${u.name} ${u.email} ${u.phone} ${u.register_ip} ${u.register_ip_forwarded}`.toLowerCase();
      return blob.includes(q);
    });
  }

  function renderUsers() {
    table($("usersTable"), USER_HEADERS, filteredUsers().map(userRow).join(""));
  }

  function renderLists() {
    table($("onlineTable"), USER_HEADERS, (data.online || []).map(userRow).join(""));
    table(
      $("expiredTable"),
      USER_HEADERS,
      (data.expiredNoRenew || []).map(userRow).join(""),
    );
    const unused = [...(data.neverOpened || []), ...(data.openedNeverUsed || [])];
    const seen = new Set();
    const unusedUnique = unused.filter((u) => {
      if (seen.has(u.id)) return false;
      seen.add(u.id);
      return true;
    });
    table($("unusedTable"), USER_HEADERS, unusedUnique.map(userRow).join(""));
    table($("bannedTable"), USER_HEADERS, (data.banned || []).map(userRow).join(""));
    renderPayments();
    renderErrors();
    renderPlans();
  }

  function renderPayments() {
    const q = ($("paySearch")?.value || "").trim().toLowerCase();
    const st = $("payFilterStatus")?.value || "all";
    const rows = (data.payments || []).filter((p) => {
      const status = String(p.status || "").toLowerCase();
      const paid = !!p.paidAt || status === "completo" || status === "pago";
      if (st === "paid" && !paid) return false;
      if (st === "pending" && paid) return false;
      if (st === "expired" && !status.includes("expir")) return false;
      if (
        st === "failed" &&
        !(status.includes("fail") || status.includes("cancel"))
      )
        return false;
      if (!["all", "paid", "pending", "expired", "failed"].includes(st)) {
        if (status !== st) return false;
      }
      if (!q) return true;
      const blob =
        `${p.userId} ${p.planId} ${p.transactionId} ${p.status} ${p.couponCode || ""}`.toLowerCase();
      return blob.includes(q);
    });
    table(
      $("paymentsTable"),
      ["Quando", "Cliente", "Plano", "Valor", "Cupom", "Status", "TX", ""],
      rows
        .map((p) => {
          const paid =
            !!p.paidAt ||
            String(p.status || "").toUpperCase() === "COMPLETO";
          return `<tr>
          <td>${fmt(p.createdAt)}</td>
          <td><button class="btn-link" data-user="${p.userId}">${esc(p.userId?.slice(0, 8))}</button></td>
          <td>${esc(p.planId)}</td>
          <td>${money(p.amount)}</td>
          <td>${esc(p.couponCode || "—")}</td>
          <td><span class="badge ${paid ? "ok" : "warn"}">${esc(p.status)}</span></td>
          <td><code>${esc(p.transactionId)}</code></td>
          <td>${
            paid
              ? "—"
              : `<button class="chip ok" type="button" data-mark-paid="${esc(p.transactionId)}">Marcar pago</button>`
          }</td>
        </tr>`;
        })
        .join(""),
    );
  }

  function renderFinance() {
    if (!$("financeStats") || !finance) return;
    const f = finance;
    $("financeStats").innerHTML = [
      ["Hoje", money(f.revenueToday), "ok"],
      ["Mês", money(f.revenueMonth), "accent"],
      ["Total pago", money(f.revenueTotal), ""],
      ["Pendentes", money(f.pendingAmount), "warn"],
      ["Ticket médio (mês)", money(f.ticketMedio), ""],
      ["Pagos no mês", f.paidMonthCount, ""],
      ["Conversão trial→pago", `${f.conversionTrialToPaid}%`, ""],
      ["Vence em 3d", f.expiringSoonCount, "warn"],
    ]
      .map(
        ([label, val, cls]) =>
          `<div class="stat ${cls}"><b>${val ?? 0}</b><span>${label}</span></div>`,
      )
      .join("");

    $("financePaid").innerHTML =
      (f.recentPaid || [])
        .map(
          (p) =>
            `<div><b>${money(p.amount)}</b> · ${esc(p.planId)} · ${esc((p.transactionId || "").slice(0, 18))}<br/><span>${fmt(p.paidAt || p.createdAt)}</span></div>`,
        )
        .join("") || "<div>Nenhum pago ainda</div>";

    $("financePending").innerHTML =
      (f.recentPending || [])
        .map(
          (p) =>
            `<div><b>${money(p.amount)}</b> · ${esc(p.planId)} · <button class="btn-link" type="button" data-mark-paid="${esc(p.transactionId)}">marcar pago</button><br/><span>${fmt(p.createdAt)} · ${esc(p.status)}</span></div>`,
        )
        .join("") || "<div>Sem pendentes</div>";

    if ($("expiringTable")) {
      table(
        $("expiringTable"),
        USER_HEADERS,
        (f.expiringSoon || []).map(userRow).join(""),
      );
    }
  }

  function renderCoupons() {
    if (!$("couponsTable")) return;
    table(
      $("couponsTable"),
      ["Código", "Tipo", "Valor", "Usos", "Ativo", "Expira", "Nota", ""],
      couponsData
        .map((c) => {
          const uses =
            c.maxUses != null
              ? `${c.usedCount || 0}/${c.maxUses}`
              : `${c.usedCount || 0}/∞`;
          return `<tr>
            <td><code>${esc(c.code)}</code></td>
            <td>${esc(c.type)}</td>
            <td>${esc(c.value)}</td>
            <td>${uses}</td>
            <td><span class="badge ${c.active !== false ? "ok" : "bad"}">${c.active !== false ? "sim" : "não"}</span></td>
            <td>${fmt(c.expiresAt)}</td>
            <td>${esc(c.note || "—")}</td>
            <td><button class="ghost sm" type="button" data-toggle-coupon="${c.id}" data-active="${c.active === false}">${c.active === false ? "Ativar" : "Desativar"}</button></td>
          </tr>`;
        })
        .join(""),
    );
  }

  function renderErrors() {
    const q = ($("errSearch")?.value || "").trim().toLowerCase();
    const kind = $("errFilterKind")?.value || "all";
    const rows = (data.errors || []).filter((e) => {
      const isReport =
        e.kind === "user_report" || e.meta?.kind === "user_report";
      if (kind === "error" && isReport) return false;
      if (kind === "user_report" && !isReport) return false;
      if (!q) return true;
      const who = `${e.meta?.userEmail || ""} ${e.meta?.userName || ""} ${e.userId || ""}`;
      const blob = `${e.message} ${e.category} ${e.screen} ${who}`.toLowerCase();
      return blob.includes(q);
    });
    table(
      $("errorsTable"),
      ["Quando", "Tipo", "Cliente", "Categoria", "Mensagem"],
      rows
        .map((e) => {
          const isReport =
            e.kind === "user_report" || e.meta?.kind === "user_report";
          const who =
            e.meta?.userEmail ||
            e.meta?.userName ||
            (e.userId ? e.userId.slice(0, 8) : "—");
          return `<tr>
          <td>${fmt(e.createdAt)}</td>
          <td>${isReport ? "Relato" : "Erro"}</td>
          <td>${e.userId ? `<button class="btn-link" data-user="${e.userId}">${esc(who)}</button>` : esc(who)}</td>
          <td>${esc(e.category || e.meta?.category || e.screen || "—")}</td>
          <td title="${esc(e.message)}">${esc((e.message || "").slice(0, 120))}</td>
        </tr>`;
        })
        .join(""),
    );
  }

  function renderKeys() {
    const q = ($("keySearch")?.value || "").trim().toLowerCase();
    const st = $("keyFilterStatus")?.value || "all";
    const rows = keysData.filter((k) => {
      if (st !== "all" && k.status !== st) return false;
      if (!q) return true;
      const blob = `${k.code} ${k.note} ${k.status} ${k.planName}`.toLowerCase();
      return blob.includes(q);
    });
    table(
      $("keysTable"),
      ["Código", "Plano", "Validade", "Status", "Nota", "Criada", "Usada por", ""],
      rows
        .map((k) => {
          const validity =
            k.mode === "days" ? `${k.days} dias (no resgate)` : fmt(k.expiresAt);
          const statusBadge =
            k.status === "unused"
              ? '<span class="badge ok">Livre</span>'
              : k.status === "used"
                ? '<span class="badge warn">Usada</span>'
                : '<span class="badge bad">Revogada</span>';
          const revokeBtn =
            k.status === "unused"
              ? `<button class="ghost danger sm" data-revoke-key="${k.id}">Revogar</button>`
              : "—";
          return `<tr>
            <td><code>${esc(k.code)}</code> <button class="btn-link" data-copy="${esc(k.code)}">copiar</button></td>
            <td>${esc(k.planName || k.planId)}</td>
            <td>${esc(validity)}</td>
            <td>${statusBadge}</td>
            <td>${esc(k.note || "—")}</td>
            <td>${fmt(k.createdAt)}</td>
            <td>${k.usedByUserId ? `<button class="btn-link" data-user="${k.usedByUserId}">${esc(k.usedByUserId.slice(0, 8))}</button>` : "—"}</td>
            <td>${revokeBtn}</td>
          </tr>`;
        })
        .join(""),
    );
  }

  function renderPlans() {
    const list = plansData.length ? plansData : [];
    $("plansGrid").innerHTML = list
      .map(
        (p) => `<div class="plan-card" data-plan-id="${esc(p.id)}">
        <h4>${esc(p.name)} <span class="badge info">${esc(p.id)}</span></h4>
        <label>Nome<input data-plan-field="name" value="${esc(p.name)}" ${p.isFree ? "readonly" : ""} /></label>
        <label>Preço R$<input data-plan-field="amount" type="number" min="0" step="0.01" value="${p.amount}" ${p.isFree ? "readonly" : ""} /></label>
        <label>Dias corridos<input data-plan-field="days" type="number" min="1" value="${p.days}" /></label>
        <label>Descrição<input data-plan-field="description" value="${esc(p.description || "")}" /></label>
        <p style="margin-top:8px" class="hint">${p.isFree ? "Plano grátis (preço fixo 0)" : "Salva no banco · app pega na hora"}</p>
        <button type="button" class="primary" data-save-plan="${esc(p.id)}" style="width:100%;margin-top:8px">Salvar plano</button>
      </div>`,
      )
      .join("") || '<p class="hint">Sem planos</p>';
  }

  function downloadCsv(filename, rows) {
    const csv = rows
      .map((r) =>
        r
          .map((c) => `"${String(c ?? "").replaceAll('"', '""')}"`)
          .join(","),
      )
      .join("\n");
    const blob = new Blob(["\ufeff" + csv], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = filename;
    a.click();
    URL.revokeObjectURL(a.href);
  }

  function exportUsers(list, name) {
    downloadCsv(name, [
      ["id", "name", "email", "phone", "ip", "online", "plan", "banned", "created", "last_seen"],
      ...list.map((u) => [
        u.id,
        u.name,
        u.email,
        u.phone,
        u.register_ip_forwarded || u.register_ip,
        u.online,
        u.subscription?.planName || "",
        u.banned,
        u.created_at,
        u.last_seen_at,
      ]),
    ]);
    toast(`Exportado ${list.length} registro(s)`);
  }

  async function refreshKeys() {
    const body = await api("/api/v1/admin/keys");
    keysData = body.keys || [];
    renderKeys();
  }

  async function refreshPlans() {
    try {
      const body = await api("/api/v1/admin/plans");
      plansData = body.plans || [];
      renderPlans();
    } catch {
      /* ignore */
    }
  }

  async function refreshCoupons() {
    const body = await api("/api/v1/admin/coupons");
    couponsData = body.coupons || [];
    renderCoupons();
  }

  async function refreshFinance() {
    finance = await api("/api/v1/admin/finance");
    renderFinance();
  }

  async function refresh() {
    data = await api("/api/v1/admin/dashboard");
    renderStats();
    renderUsers();
    renderLists();
    $("clock").textContent = `Atualizado ${fmt(data.generatedAt)}`;
    await Promise.all([
      refreshKeys().catch(() => {}),
      refreshPlans().catch(() => {}),
      refreshCoupons().catch(() => {}),
      refreshFinance().catch(() => {}),
    ]);
  }

  async function openUser(id) {
    selectedUserId = id;
    const detail = await api(`/api/v1/admin/users/${id}`);
    const crm = await api(`/api/v1/admin/users/${id}/crm`).catch(() => ({
      notes: [],
      whatsapp: null,
    }));
    const u = detail.user;
    $("modalTitle").textContent = u.name || u.email;
    $("modalSub").textContent = u.email || "";
    const wa = $("btnWhatsapp");
    if (wa) {
      if (crm.whatsapp) {
        wa.href = crm.whatsapp;
        wa.classList.remove("hidden");
        wa.textContent = "WhatsApp";
      } else {
        wa.href = "#";
        wa.textContent = "Sem WhatsApp";
      }
    }
    $("crmList").innerHTML =
      (crm.notes || [])
        .map(
          (n) =>
            `<div><b>${esc(n.kind)}</b> · ${esc(n.text)}<br/><span>${fmt(n.createdAt)}</span></div>`,
        )
        .join("") || "<div>Sem histórico CRM</div>";

    const pendingPays = (detail.payments || []).filter(
      (p) => !p.paidAt && String(p.status || "").toUpperCase() !== "COMPLETO",
    );
    const geo =
      u.last_login_geo || u.register_geo || null;
    const geoLabel =
      u.cityLabel ||
      [geo?.city, geo?.region, geo?.country].filter(Boolean).join(" · ") ||
      "—";
    const device =
      typeof u.device_info === "string"
        ? u.device_info
        : JSON.stringify(u.device_info || {}, null, 0);
    $("modalBody").innerHTML = `
      <div class="kv">
        <span>Nome</span><b>${esc(u.name || "—")}</b>
        <span>E-mail</span><b>${esc(u.email || "—")}</b>
        <span>Senha</span><b><code id="modalPassword">${esc(u.password || u.password_plain || "— (cadastro antigo; use Reset senha)")}</code></b>
        <span>Telefone</span><b>${esc(u.phone || "—")}${crm.whatsapp ? ` · <a href="${esc(crm.whatsapp)}" target="_blank">abrir Zap</a>` : ""}</b>
        <span>IP cadastro</span><b>${esc(u.register_ip_forwarded || u.register_ip || "—")}</b>
        <span>Último login IP</span><b>${esc(u.last_login_ip || "—")}</b>
        <span>Cidade</span><b>${esc(geoLabel)}${geo?.isp ? ` · ${esc(geo.isp)}` : ""}</b>
        <span>User-Agent</span><b style="word-break:break-all">${esc(u.user_agent || "—")}</b>
        <span>Device</span><b style="word-break:break-all">${esc(device || "—")}</b>
        <span>Online</span><b>${u.online ? "sim" : "não"}</b>
        <span>Ban</span><b>${u.banned ? esc(u.banReason || "sim") : "não"}</b>
        <span>Cadastro</span><b>${fmt(u.created_at)}</b>
        <span>Visto</span><b>${fmt(u.last_seen_at)}</b>
        <span>Abriu app</span><b>${fmt(u.last_app_open_at)}</b>
        <span>Usou feature</span><b>${fmt(u.last_feature_at)}</b>
        <span>Plano</span><b>${esc(detail.subscription?.planName || "—")} · expira ${fmt(detail.subscription?.expiresAt)} · ${detail.subscription?.daysRemaining != null ? detail.subscription.daysRemaining + "d corridos" : "—"} · src=${esc(detail.subscription?.source || "—")}</b>
      </div>
      ${
        pendingPays.length
          ? `<p class="hint">PIX pendentes: ${pendingPays
              .map(
                (p) =>
                  `${money(p.amount)} <button type="button" class="btn-link" data-mark-paid="${esc(p.transactionId)}">marcar pago</button>`,
              )
              .join(" · ")}</p>`
          : ""
      }
      <label>Notas internas</label>
      <textarea id="modalNotes">${esc(u.notes || "")}</textarea>
      <h4 style="margin:14px 0 6px">Pagamentos (${(detail.payments || []).length})</h4>
      <pre>${esc(JSON.stringify(detail.payments || [], null, 2))}</pre>
      <h4 style="margin:14px 0 6px">Erros (${(detail.errors || []).length})</h4>
      <pre>${esc(JSON.stringify(detail.errors || [], null, 2))}</pre>
      <h4 style="margin:14px 0 6px">Eventos (últimos 30)</h4>
      <pre>${esc(JSON.stringify((detail.events || []).slice(0, 30), null, 2))}</pre>
    `;
    $("userModal").showModal();
  }

  function showApp() {
    $("login").classList.add("hidden");
    $("app").classList.remove("hidden");
  }

  function syncKeyModeUi() {
    const mode = $("keyMode").value;
    $("keyExpiresWrap").classList.toggle("hidden", mode !== "date");
    $("keyDaysWrap").classList.toggle("hidden", mode !== "days");
  }

  function syncGrantModeUi() {
    const mode = $("grantMode").value;
    $("grantDaysWrap").classList.toggle("hidden", mode !== "days");
    $("grantDateWrap").classList.toggle("hidden", mode !== "date");
  }

  $("btnLogin").onclick = async () => {
    const apiUrl = $("apiUrl").value.trim().replace(/\/$/, "") || location.origin;
    const username = $("adminNick").value.trim();
    const password = $("adminPass").value;
    localStorage.setItem("nexus_admin_api", apiUrl);
    $("loginErr").textContent = "";
    try {
      const res = await fetch(`${apiUrl}/api/v1/admin/login`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ username, password }),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
      localStorage.setItem("nexus_admin_token", body.token);
      localStorage.setItem("nexus_admin_nick", username);
      localStorage.removeItem("nexus_admin_key");
      await refresh();
      showApp();
      toast("Painel conectado");
    } catch (e) {
      localStorage.removeItem("nexus_admin_token");
      $("loginErr").textContent = e.message;
    }
  };

  $("btnLogout").onclick = () => {
    localStorage.removeItem("nexus_admin_token");
    localStorage.removeItem("nexus_admin_key");
    location.reload();
  };

  $("btnRefresh").onclick = () =>
    refresh()
      .then(() => toast("Atualizado"))
      .catch((e) => toast(e.message, false));

  document.querySelectorAll("aside nav button").forEach((btn) => {
    btn.onclick = () => goTab(btn.dataset.tab);
  });

  $("btnJumpErrors").onclick = () => goTab("errors");
  document.body.addEventListener("click", (e) => {
    const jump = e.target.closest("[data-tab-jump]");
    if (jump) goTab(jump.dataset.tabJump);
  });

  $("userSearch").oninput = () => renderUsers();
  $("userFilterPlan").onchange = () => renderUsers();
  $("paySearch").oninput = () => renderPayments();
  $("payFilterStatus").onchange = () => renderPayments();
  $("errSearch").oninput = () => renderErrors();
  $("errFilterKind").onchange = () => renderErrors();
  $("keySearch").oninput = () => renderKeys();
  $("keyFilterStatus").onchange = () => renderKeys();

  $("btnExportCsv").onclick = () => {
    if (!data) return;
    exportUsers(filteredUsers(), `nexus-clientes-${Date.now()}.csv`);
  };
  $("btnExportExpired").onclick = () => {
    if (!data) return;
    exportUsers(data.expiredNoRenew || [], `nexus-vencidos-${Date.now()}.csv`);
  };

  document.body.addEventListener("click", (e) => {
    const btn = e.target.closest("[data-user]");
    if (btn) openUser(btn.dataset.user).catch((err) => toast(err.message, false));

    const copy = e.target.closest("[data-copy]");
    if (copy) {
      navigator.clipboard.writeText(copy.dataset.copy).then(
        () => toast("Key copiada"),
        () => prompt("Copie a key:", copy.dataset.copy),
      );
    }

    const rev = e.target.closest("[data-revoke-key]");
    if (rev) {
      if (!confirm("Revogar esta key?")) return;
      api(`/api/v1/admin/keys/${rev.dataset.revokeKey}/revoke`, {
        method: "POST",
        body: "{}",
      })
        .then(() => refreshKeys())
        .then(() => toast("Key revogada"))
        .catch((err) => toast(err.message, false));
    }

    const mark = e.target.closest("[data-mark-paid]");
    if (mark) {
      const tx = mark.dataset.markPaid;
      const note = prompt("Nota (opcional):", "Pago confirmado manualmente") || "";
      api(`/api/v1/admin/payments/${encodeURIComponent(tx)}/mark-paid`, {
        method: "POST",
        body: JSON.stringify({ note }),
      })
        .then(() => refresh())
        .then(() => toast("Pagamento marcado como pago"))
        .catch((err) => toast(err.message, false));
    }

    const savePlan = e.target.closest("[data-save-plan]");
    if (savePlan) {
      const card = savePlan.closest(".plan-card");
      const payload = {};
      card.querySelectorAll("[data-plan-field]").forEach((inp) => {
        payload[inp.dataset.planField] =
          inp.type === "number" ? Number(inp.value) : inp.value;
      });
      api(`/api/v1/admin/plans/${savePlan.dataset.savePlan}`, {
        method: "PATCH",
        body: JSON.stringify(payload),
      })
        .then(() => refreshPlans())
        .then(() => toast("Plano salvo"))
        .catch((err) => toast(err.message, false));
    }

    const tog = e.target.closest("[data-toggle-coupon]");
    if (tog) {
      const active = tog.dataset.active === "true";
      api(`/api/v1/admin/coupons/${tog.dataset.toggleCoupon}/toggle`, {
        method: "POST",
        body: JSON.stringify({ active }),
      })
        .then(() => refreshCoupons())
        .then(() => toast(active ? "Cupom ativado" : "Cupom desativado"))
        .catch((err) => toast(err.message, false));
    }
  });

  $("btnCreateCoupon")?.addEventListener("click", async () => {
    try {
      const expires = $("couponExpires")?.value;
      await api("/api/v1/admin/coupons", {
        method: "POST",
        body: JSON.stringify({
          code: $("couponCode").value,
          type: $("couponType").value,
          value: Number($("couponValue").value || 0),
          maxUses: $("couponMax").value
            ? Number($("couponMax").value)
            : null,
          expiresAt: expires ? new Date(expires).toISOString() : null,
          note: $("couponNote").value.trim() || null,
        }),
      });
      $("couponCode").value = "";
      await refreshCoupons();
      toast("Cupom criado");
    } catch (e) {
      toast(e.message, false);
    }
  });
  $("btnRefreshCoupons")?.addEventListener("click", () =>
    refreshCoupons()
      .then(() => toast("Cupons atualizados"))
      .catch((e) => toast(e.message, false)),
  );

  $("btnCrmAdd")?.addEventListener("click", async () => {
    try {
      if (!selectedUserId) return;
      const text = $("crmText")?.value?.trim();
      if (!text) throw new Error("Escreva o registro");
      await api(`/api/v1/admin/users/${selectedUserId}/crm`, {
        method: "POST",
        body: JSON.stringify({ kind: $("crmKind").value, text }),
      });
      $("crmText").value = "";
      await openUser(selectedUserId);
      toast("CRM salvo");
    } catch (e) {
      toast(e.message, false);
    }
  });

  $("btnNotifyExpiring")?.addEventListener("click", async () => {
    try {
      const ids = (finance?.expiringSoon || []).map((u) => u.id);
      if (!ids.length) throw new Error("Ninguém vencendo em 3 dias");
      const result = await noticeToIds(
        ids,
        "Seu Nexus vence em breve",
        "Faltam poucos dias corridos. Renove agora e não fique sem o copiloto nas ofertas — ferramenta de serviço pra proteger seu lucro.",
      );
      toast(`Avisos: ${result.sent}`);
    } catch (e) {
      toast(e.message, false);
    }
  });

  $("btnGrant").onclick = () => {
    bulkGrantTargetIds = null;
    syncGrantModeUi();
    $("grantModal").showModal();
  };

  $("grantMode").onchange = syncGrantModeUi;

  async function grantToIds(ids, payload) {
    if (!ids?.length) throw new Error("Nenhum cliente selecionado");
    if (ids.length === 1) {
      await api(`/api/v1/admin/users/${ids[0]}/grant`, {
        method: "POST",
        body: JSON.stringify(payload),
      });
      return { okCount: 1, failCount: 0 };
    }
    return api("/api/v1/admin/bulk/grant", {
      method: "POST",
      body: JSON.stringify({ userIds: ids, ...payload }),
    });
  }

  async function noticeToIds(ids, title, message) {
    if (!ids?.length) throw new Error("Nenhum cliente");
    return api("/api/v1/admin/bulk/notice", {
      method: "POST",
      body: JSON.stringify({ userIds: ids, title, message, type: "admin" }),
    });
  }

  $("btnGrantConfirm").onclick = async () => {
    try {
      const mode = $("grantMode").value;
      const payload = {
        planId: $("grantPlan").value,
        note: $("grantNote").value.trim() || undefined,
      };
      if (mode === "days") payload.days = Number($("grantDays").value || 30);
      if (mode === "date") {
        const local = $("grantExpiresAt").value;
        if (!local) throw new Error("Informe a data final");
        payload.expiresAt = new Date(local).toISOString();
      }
      const ids = bulkGrantTargetIds?.length
        ? bulkGrantTargetIds
        : selectedUserId
          ? [selectedUserId]
          : [...selectedIds];
      const result = await grantToIds(ids, payload);
      bulkGrantTargetIds = null;
      $("grantModal").close();
      await refresh();
      if (selectedUserId && ids.length === 1) await openUser(selectedUserId);
      toast(
        `Grant ok: ${result.okCount ?? ids.length}` +
          (result.failCount ? ` · falhas ${result.failCount}` : ""),
      );
    } catch (e) {
      toast(e.message, false);
    }
  };

  document.body.addEventListener("change", (e) => {
    const box = e.target.closest("[data-select]");
    if (!box) return;
    const id = box.dataset.select;
    if (box.checked) selectedIds.add(id);
    else selectedIds.delete(id);
    syncBulkCount();
    renderUsers();
  });

  $("btnSelectFiltered")?.addEventListener("click", () => {
    filteredUsers().forEach((u) => selectedIds.add(u.id));
    syncBulkCount();
    renderUsers();
    toast(`${selectedIds.size} selecionados`);
  });
  $("btnClearSelection")?.addEventListener("click", () => {
    selectedIds.clear();
    syncBulkCount();
    renderUsers();
  });

  async function bulkDays(days) {
    try {
      const ids = [...selectedIds];
      const result = await grantToIds(ids, {
        planId: "monthly",
        days,
        note: `bulk +${days}d corridos`,
      });
      await refresh();
      toast(`+${days}d · ok ${result.okCount ?? ids.length}`);
    } catch (e) {
      toast(e.message, false);
    }
  }
  $("btnBulk7")?.addEventListener("click", () => bulkDays(7));
  $("btnBulk30")?.addEventListener("click", () => bulkDays(30));
  $("btnBulk90")?.addEventListener("click", () => bulkDays(90));
  $("btnBulkGrant")?.addEventListener("click", () => {
    if (!selectedIds.size) return toast("Selecione clientes", false);
    bulkGrantTargetIds = [...selectedIds];
    $("grantMode").value = "days";
    syncGrantModeUi();
    $("grantModal").showModal();
  });
  $("btnBulkNotice")?.addEventListener("click", async () => {
    try {
      const title = prompt("Título do aviso:", "Aviso Nexus") || "Aviso Nexus";
      const message = prompt("Mensagem:", "Renove seu plano para continuar usando o copiloto.");
      if (!message) return;
      const result = await noticeToIds([...selectedIds], title, message);
      toast(`Avisos enfileirados: ${result.sent}`);
    } catch (e) {
      toast(e.message, false);
    }
  });
  $("btnBulkBan")?.addEventListener("click", async () => {
    const ids = [...selectedIds];
    if (!ids.length) return toast("Selecione clientes", false);
    const reason = prompt("Motivo do ban em lote:", "Banido pelo admin");
    if (reason == null) return;
    let ok = 0;
    for (const id of ids) {
      try {
        await api(`/api/v1/admin/users/${id}/ban`, {
          method: "POST",
          body: JSON.stringify({ reason }),
        });
        ok += 1;
      } catch {
        /* continue */
      }
    }
    await refresh();
    toast(`Banidos: ${ok}/${ids.length}`);
  });

  async function extendExpired(days) {
    try {
      if (!confirm(`Dar +${days} dias corridos a TODOS os vencidos?`)) return;
      const result = await api("/api/v1/admin/bulk/extend-expired", {
        method: "POST",
        body: JSON.stringify({ days, planId: "monthly" }),
      });
      await refresh();
      toast(`Vencidos estendidos · ok ${result.okCount}`);
    } catch (e) {
      toast(e.message, false);
    }
  }
  $("btnExtendExpired7")?.addEventListener("click", () => extendExpired(7));
  $("btnExtendExpired30")?.addEventListener("click", () => extendExpired(30));
  $("btnToolExtend7")?.addEventListener("click", () => extendExpired(7));
  $("btnToolExtend30")?.addEventListener("click", () => extendExpired(30));

  async function notifyExpiredDefault() {
    try {
      const ids = (data?.expiredNoRenew || []).map((u) => u.id);
      if (!ids.length) throw new Error("Nenhum vencido na base");
      const title = $("broadcastTitle")?.value?.trim() || "Renove o Nexus";
      const message =
        $("broadcastMsg")?.value?.trim() ||
        "Seu acesso expirou. Renove e volte a filtrar ofertas com critério.";
      const result = await noticeToIds(ids, title, message);
      toast(`Avisos aos vencidos: ${result.sent}`);
    } catch (e) {
      toast(e.message, false);
    }
  }

  async function notifyNoPlanDefault() {
    try {
      const body = await api("/api/v1/admin/users-without-plan");
      const ids = (body.users || []).map((u) => u.id);
      if (!ids.length) throw new Error("Todos já têm plano ativo");
      const title =
        $("broadcastTitle")?.value?.trim() || "Contrate o Nexus";
      const message =
        $("broadcastMsg")?.value?.trim() ||
        "Você está sem plano ativo. Assine e volte a usar o copiloto nas ofertas.";
      const result = await noticeToIds(ids, title, message);
      toast(`Avisos (sem plano): ${result.sent}`);
    } catch (e) {
      toast(e.message, false);
    }
  }

  $("btnNotifyExpired")?.addEventListener("click", notifyExpiredDefault);
  $("btnToolNotifyExpired")?.addEventListener("click", notifyExpiredDefault);
  $("btnBroadcastExpired")?.addEventListener("click", notifyExpiredDefault);
  $("btnBroadcastNoPlan")?.addEventListener("click", notifyNoPlanDefault);
  $("btnToolNotifyNoPlan")?.addEventListener("click", notifyNoPlanDefault);
  $("btnBroadcastSelected")?.addEventListener("click", async () => {
    try {
      const title = $("broadcastTitle")?.value?.trim() || "Aviso Nexus";
      const message = $("broadcastMsg")?.value?.trim();
      if (!message) throw new Error("Escreva a mensagem");
      const result = await noticeToIds([...selectedIds], title, message);
      toast(`Enviados: ${result.sent}`);
    } catch (e) {
      toast(e.message, false);
    }
  });

  document.body.addEventListener("click", (e) => {
    const q = e.target.closest("[data-quick-grant]");
    if (q && selectedUserId) {
      const days = Number(q.dataset.quickGrant);
      grantToIds([selectedUserId], {
        planId: "monthly",
        days,
        note: `quick +${days}d corridos`,
      })
        .then(() => refresh())
        .then(() => openUser(selectedUserId))
        .then(() => toast(`+${days} dias corridos`))
        .catch((err) => toast(err.message, false));
    }
  });

  $("btnPushNoticeOne")?.addEventListener("click", async () => {
    try {
      if (!selectedUserId) return;
      const title = prompt("Título:", "Aviso Nexus") || "Aviso Nexus";
      const message = prompt("Mensagem:");
      if (!message) return;
      await noticeToIds([selectedUserId], title, message);
      toast("Aviso enfileirado — aparece no app em ~12s");
    } catch (e) {
      toast(e.message, false);
    }
  });

  $("btnResetPassword")?.addEventListener("click", async () => {
    try {
      if (!selectedUserId) return;
      const custom = prompt(
        "Nova senha (deixe vazio pra gerar automaticamente):",
        "",
      );
      if (custom === null) return;
      const result = await api(
        `/api/v1/admin/users/${selectedUserId}/reset-password`,
        {
          method: "POST",
          body: JSON.stringify({ password: custom || undefined }),
        },
      );
      const pwd = result.password;
      const el = $("modalPassword");
      if (el) el.textContent = pwd;
      await openUser(selectedUserId);
      toast(`Senha resetada: ${pwd}`);
      try {
        await navigator.clipboard.writeText(pwd);
      } catch {
        /* ignore */
      }
    } catch (e) {
      toast(e.message, false);
    }
  });

  $("btnBan").onclick = async () => {
    const reason = prompt("Motivo do ban:") || "Banido pelo admin";
    await api(`/api/v1/admin/users/${selectedUserId}/ban`, {
      method: "POST",
      body: JSON.stringify({ reason }),
    });
    await refresh();
    await openUser(selectedUserId);
    toast("Cliente banido");
  };

  $("btnUnban").onclick = async () => {
    await api(`/api/v1/admin/users/${selectedUserId}/unban`, {
      method: "POST",
      body: "{}",
    });
    await refresh();
    await openUser(selectedUserId);
    toast("Cliente desbanido");
  };

  $("btnReset").onclick = async () => {
    if (!confirm("Resetar pagamentos, assinatura e telemetria deste cliente?")) return;
    await api(`/api/v1/admin/users/${selectedUserId}/reset`, {
      method: "POST",
      body: JSON.stringify({ mode: "data" }),
    });
    await refresh();
    await openUser(selectedUserId);
    toast("Dados resetados");
  };

  $("btnDelete").onclick = async () => {
    if (!confirm("APAGAR a conta permanentemente?")) return;
    await api(`/api/v1/admin/users/${selectedUserId}/reset`, {
      method: "POST",
      body: JSON.stringify({ mode: "delete" }),
    });
    $("userModal").close();
    await refresh();
    toast("Conta apagada");
  };

  $("btnSaveNotes").onclick = async () => {
    const notes = $("modalNotes")?.value || "";
    await api(`/api/v1/admin/users/${selectedUserId}/notes`, {
      method: "POST",
      body: JSON.stringify({ notes }),
    });
    toast("Notas salvas");
  };

  $("btnClearErrors").onclick = async () => {
    if (!confirm("Limpar log de erros?")) return;
    await api("/api/v1/admin/errors/clear", { method: "POST", body: "{}" });
    await refresh();
    toast("Erros limpos");
  };

  $("keyMode").onchange = syncKeyModeUi;
  syncKeyModeUi();
  syncGrantModeUi();

  (() => {
    const d = new Date();
    d.setDate(d.getDate() + 30);
    const local = new Date(d.getTime() - d.getTimezoneOffset() * 60000)
      .toISOString()
      .slice(0, 16);
    $("keyExpiresAt").value = local;
    $("grantExpiresAt").value = local;
  })();

  $("btnCreateKeys").onclick = async () => {
    try {
      const mode = $("keyMode").value;
      const payload = {
        planId: $("keyPlan").value,
        mode,
        quantity: Number($("keyQty").value || 1),
        note: $("keyNote").value.trim() || undefined,
      };
      if (mode === "days") {
        payload.days = Number($("keyDays").value || 30);
      } else {
        const local = $("keyExpiresAt").value;
        if (!local) throw new Error("Informe a data final");
        payload.expiresAt = new Date(local).toISOString();
      }
      const body = await api("/api/v1/admin/keys", {
        method: "POST",
        body: JSON.stringify(payload),
      });
      const codes = (body.keys || []).map((k) => k.code).join("\n");
      lastGeneratedKeys = codes;
      $("keyCreatedOut").textContent = codes || "Nenhuma key";
      await refreshKeys();
      toast(`Gerada(s) ${(body.keys || []).length} key(s)`);
    } catch (e) {
      toast(e.message, false);
    }
  };

  $("btnRefreshKeys").onclick = () =>
    refreshKeys()
      .then(() => toast("Keys atualizadas"))
      .catch((e) => toast(e.message, false));

  $("btnCopyLastKeys").onclick = () => {
    if (!lastGeneratedKeys) {
      toast("Nenhuma key gerada nesta sessão", false);
      return;
    }
    navigator.clipboard.writeText(lastGeneratedKeys).then(
      () => toast("Keys copiadas"),
      () => prompt("Copie:", lastGeneratedKeys),
    );
  };

  $("btnHealth").onclick = async () => {
    try {
      const { api } = cfg();
      const res = await fetch(`${api}/health`);
      const body = await res.json().catch(() => ({}));
      $("healthBox").textContent = JSON.stringify(
        { status: res.status, ...body, checkedAt: new Date().toISOString() },
        null,
        2,
      );
      toast(res.ok ? "API OK" : "API com problema", res.ok);
    } catch (e) {
      $("healthBox").textContent = String(e);
      toast(e.message, false);
    }
  };

  $("apiUrl").value = localStorage.getItem("nexus_admin_api") || location.origin;
  const savedNick = localStorage.getItem("nexus_admin_nick");
  if (savedNick) $("adminNick").value = savedNick;
  $("adminNick").addEventListener("change", () => {
    localStorage.setItem("nexus_admin_nick", $("adminNick").value.trim());
  });
  if (localStorage.getItem("nexus_admin_token")) {
    refresh()
      .then(showApp)
      .catch(() => {
        localStorage.removeItem("nexus_admin_token");
      });
  }

  setInterval(() => {
    if (!$("app").classList.contains("hidden")) {
      refresh().catch(() => {});
    }
  }, 20000);
})();
