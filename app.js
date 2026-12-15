/* SQLite Kernel Visualizer SPA Controller */

(function () {
  const state = {
    status: null,
    schema: null,
    activeTab: "calls",
    calls: {
      scope: "all",
      mode: "distinct",
      model: "__ALL__",
      search: "",
      minCycles: "",
      maxCycles: "",
      sortCol: "cycles",
      sortDir: "desc",
      page: 1,
      pageSize: 100,
      chartMode: "pareto",
      chartScale: "log",
      chartColor: "state",
      zoomRange: null,
      lastData: null
    },
    kc: {
      overview: null,
      modelSort: "total_cycles",
      kernelMetric: "total_cycles",
      scatterColor: "category",
      scatterScale: "log",
      breakdownMode: "categories",
      selectedModel: "",
      modelData: null,
      seqScale: "log"
    },
    explorer: {
      objectName: "",
      page: 1,
      pageSize: 50,
      sortCol: "",
      sortDir: "asc",
      search: "",
      filterCol: "",
      filterVal: "",
      lastData: null
    },
    sql: {
      lastResult: null,
      viewMode: "table"
    },
    drawerJson: null
  };

  const $ = (id) => document.getElementById(id);

  function escapeHtml(str) {
    return String(str ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function formatBytes(bytes) {
    if (!bytes && bytes !== 0) return "—";
    if (bytes >= 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(2) + " MB";
    if (bytes >= 1024) return (bytes / 1024).toFixed(1) + " KB";
    return bytes + " B";
  }

  async function apiGet(url) {
    if (window.ClientDbEngine) {
      return await window.ClientDbEngine.handleGet(url);
    }
    const res = await fetch(url);
    const data = await res.json();
    if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);
    return data;
  }

  async function apiPost(url, body, headers = { "Content-Type": "application/json" }) {
    if (window.ClientDbEngine) {
      return await window.ClientDbEngine.handlePost(url, body, headers);
    }
    const res = await fetch(url, {
      method: "POST",
      headers,
      body: typeof body === "string" || body instanceof ArrayBuffer || body instanceof Blob ? body : JSON.stringify(body)
    });
    const data = await res.json();
    if (!res.ok) throw new Error(data.error || `Request failed (${res.status})`);
    return data;
  }

  function debounce(fn, ms = 240) {
    let t = null;
    return (...args) => {
      clearTimeout(t);
      t = setTimeout(() => fn(...args), ms);
    };
  }

  function downloadFile(filename, content, mime) {
    const blob = new Blob([content], { type: mime });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  }

  function toCsv(columns, rows) {
    const esc = (v) => {
      if (v === null || v === undefined) return "";
      const s = String(v);
      return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
    };
    return [columns.map(esc).join(","), ...rows.map((r) => r.map(esc).join(","))].join("\n");
  }

  /* ==================== THEME & NAVIGATION ==================== */

  function initTheme() {
    const saved = localStorage.getItem("sqlite_viz_theme") || "dark";
    document.documentElement.setAttribute("data-theme", saved);
    $("btnTheme").addEventListener("click", () => {
      const cur = document.documentElement.getAttribute("data-theme");
      const next = cur === "dark" ? "light" : "dark";
      document.documentElement.setAttribute("data-theme", next);
      localStorage.setItem("sqlite_viz_theme", next);
    });
  }

  function switchTab(tab) {
    if ((tab === "calls" || tab === "analytics") && state.status && !state.status.has_kernel_calls) {
      tab = "explorer";
    }
    state.activeTab = tab;
    document.querySelectorAll(".nav-tab").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.tab === tab);
    });
    document.querySelectorAll(".view").forEach((sec) => {
      sec.classList.toggle("active", sec.id === `view-${tab}`);
    });
    if (tab === "calls" && state.calls.lastData) renderCallsDistribution();
    if (tab === "analytics" && state.kc.overview) renderAllKcCharts();
    if (tab === "explorer" && !state.explorer.lastData && state.explorer.objectName) loadExplorerTable();
  }

  /* ==================== BOOTSTRAP / DB SWITCH ==================== */

  async function refreshAllForDatabase() {
    state.status = await apiGet("/api/status");
    state.schema = await apiGet("/api/schema");

    const st = state.status;
    $("dbBadge").textContent = st.loaded
      ? `${st.filename} · ${formatBytes(st.size_bytes)} · ${st.table_count} tables, ${st.view_count} views`
      : "No database loaded";

    $("tabCalls").disabled = !st.has_kernel_calls;
    $("tabAnalytics").disabled = !st.has_kernel_calls;

    renderInfoBanner(st);
    populateSchemaSidebar();
    populateChartBuilder();
    populateSqlPresets();

    if (st.has_kernel_calls) {
      switchTab("calls");
      await loadActiveCalls(true);
      await loadKcOverview(true);
    } else {
      switchTab("explorer");
    }
  }

  function renderInfoBanner(st) {
    const banner = $("infoBanner");
    const body = $("infoBannerBody");
    const summary = $("infoSummaryText");
    if (!st.info_rows || !st.info_rows.length) {
      banner.classList.add("hidden");
      return;
    }
    banner.classList.remove("hidden");
    const map = Object.fromEntries(st.info_rows.map((r) => [r.key, r.value]));
    summary.textContent = [
      map.made_at_utc ? `Snapshot ${map.made_at_utc}` : "",
      map.models || "",
      map.cycles || ""
    ].filter(Boolean).join(" · ");

    body.innerHTML = st.info_rows
      .map((r) => `<div class="info-kv"><strong>${escapeHtml(r.key)}:</strong> ${escapeHtml(r.value)}</div>`)
      .join("");
  }

  /* ==================== ACTIVE KERNEL CALLS ==================== */

  function buildCallsQueryString(includePagination = true) {
    const c = state.calls;
    const q = new URLSearchParams({
      scope: c.scope,
      mode: c.mode,
      model: c.model,
      search: c.search,
      min_cycles: c.minCycles,
      max_cycles: c.maxCycles,
      sort_col: c.sortCol,
      sort_dir: c.sortDir
    });
    if (includePagination) {
      q.set("page", String(c.page));
      q.set("page_size", String(c.pageSize));
    }
    return q.toString();
  }

  async function loadActiveCalls(updateModelDropdown = false) {
    const data = await apiGet(`/api/kc/calls?${buildCallsQueryString(true)}`);
    state.calls.lastData = data;
    state.calls.zoomRange = null;
    $("btnResetCallsZoom").classList.add("hidden");

    $("callsTiming").textContent = `${data.elapsed_ms} ms`;

    if (updateModelDropdown) {
      const sel = $("callsModelFilter");
      const prev = state.calls.model || "__ALL__";
      sel.innerHTML = `<option value="__ALL__">All Models (${(data.models_in_scope || []).length})</option>`;
      (data.models_in_scope || []).forEach((m) => {
        const opt = document.createElement("option");
        opt.value = m;
        opt.textContent = m;
        sel.appendChild(opt);
      });
      if ([...sel.options].some((o) => o.value === prev)) {
        sel.value = prev;
      } else {
        sel.value = "__ALL__";
        state.calls.model = "__ALL__";
      }
    }

    const s = data.summary;
    const scopeText =
      data.scope === "active"
        ? "active models"
        : data.scope === "complete"
          ? "complete models"
          : "all current plans";
    $("callsKpiCount").textContent = Charts.formatExact(s.total_calls);
    $("callsKpiCountSub").textContent =
      (data.mode === "distinct" ? "Distinct (kernel_ver, call_id)" : "Per-model call rows") +
      ` · ${scopeText}`;

    $("callsKpiModels").textContent = `${s.total_base_models} / ${s.total_models}`;
    $("callsKpiModelsSub").textContent = `${s.total_base_models} base models · ${s.total_models} plans · ${s.total_kernels} kernels`;

    $("callsKpiMaxAvg").textContent = `${Charts.formatCompact(s.max_cycles)} / ${Charts.formatCompact(s.avg_cycles)}`;
    $("callsKpiMaxAvgSub").textContent = `Min ${Charts.formatExact(s.min_cycles)} · Max ${Charts.formatExact(s.max_cycles)}`;

    $("callsKpiSum").textContent = Charts.formatCompact(s.sum_cycles);
    $("callsKpiSumSub").textContent = `${Charts.formatExact(s.sum_cycles)} total cycles`;

    const totalPages = Math.max(1, Math.ceil(data.total / data.page_size));
    $("callsTableBadge").textContent = `${Charts.formatExact(data.total)} calls`;
    $("callsPageInfo").textContent = `Page ${data.page} of ${totalPages}`;
    $("btnCallsPrevPage").disabled = data.page <= 1;
    $("btnCallsNextPage").disabled = data.page >= totalPages;

    renderCallsDistribution();
    renderCallsTable();
  }

  function renderCallsDistribution() {
    const data = state.calls.lastData;
    const container = $("chartCallsBuckets");
    if (!data) return Charts.renderEmpty(container);

    const mode = state.calls.chartMode;
    const isBuckets = mode === "buckets";
    $("callsChartScaleToggle").classList.remove("hidden");
    $("callsChartColorToggle").classList.toggle("hidden", isBuckets);

    if (isBuckets) {
      $("btnResetCallsZoom").classList.add("hidden");
      $("callsChartSub").textContent = "Click any bucket bar to filter calls by cycle range";
      if (!data.buckets) return Charts.renderEmpty(container);
      const items = data.buckets.map((b) => ({
        label: b.label,
        value: b.count,
        min: b.min,
        max: b.max,
        color: "#38bdf8"
      }));
      Charts.renderVerticalBar(container, items, {
        showValues: true,
        scale: state.calls.chartScale,
        tooltipHtml: (d) => `
          <div class="tt-title">Cycles: ${escapeHtml(d.label)}</div>
          <div class="tt-row"><span class="tt-k">Calls</span><span class="tt-v">${Charts.formatExact(d.value)}</span></div>
        `,
        onClick: (d) => {
          state.calls.minCycles = d.min !== null ? String(d.min) : "";
          state.calls.maxCycles = d.max !== null ? String(d.max) : "";
          $("callsMinCycles").value = state.calls.minCycles;
          $("callsMaxCycles").value = state.calls.maxCycles;
          state.calls.page = 1;
          loadActiveCalls(false);
        }
      });
      return;
    }

    const totalPts = data.chart_data?.points?.length || 0;
    $("callsChartSub").textContent =
      mode === "pareto"
        ? `Plotting all ${Charts.formatExact(totalPts)} calls ranked by cycles · Hover for details · Click to inspect · Drag to zoom`
        : mode === "family"
          ? `All ${Charts.formatExact(totalPts)} individual calls grouped by kernel family · Hover for details · Click to inspect`
          : `All ${Charts.formatExact(totalPts)} calls: Call Cycles vs SOL Gap (dashed line = 100% gap) · Click to inspect`;

    Charts.renderAllCallsChart(container, data.chart_data, {
      view: mode,
      scale: state.calls.chartScale,
      colorBy: state.calls.chartColor,
      zoomRange: state.calls.zoomRange,
      onZoom: (range) => {
        state.calls.zoomRange = range;
        $("btnResetCallsZoom").classList.remove("hidden");
        renderCallsDistribution();
      },
      onClick: (pt) => openCallInspector(pt.plan_id, pt.seq, pt.call_id)
    });
  }

  function renderCallsTable() {
    const data = state.calls.lastData;
    const thead = document.querySelector("#callsTable thead");
    const tbody = document.querySelector("#callsTable tbody");
    if (!data) {
      thead.innerHTML = "";
      tbody.innerHTML = "";
      return;
    }

    const isDistinct = data.mode === "distinct";
    const maxCycles = Math.max(1, data.summary?.max_cycles || 1);
    const cols = isDistinct
      ? [
          { key: "call_id", label: "Call ID", sortable: true },
          { key: "kernel", label: "Kernel", sortable: true },
          { key: "version", label: "Ver", sortable: true },
          { key: "model_state", label: "State", sortable: true },
          { key: "formula", label: "Computes", sortable: true },
          { key: "op_summary", label: "Op & Shape", sortable: false },
          { key: "cycles", label: "Call Cycles", sortable: true },
          { key: "sol_gap", label: "SOL Gap", sortable: true },
          { key: "models_count", label: "Models", sortable: true },
          { key: "uses", label: "Uses", sortable: true },
          { key: "total_repeats", label: "Repeats", sortable: true },
          { key: "program_words", label: "Words", sortable: true },
          { key: "_action", label: "", sortable: false }
        ]
      : [
          { key: "model", label: "Model", sortable: true },
          { key: "model_state", label: "State", sortable: true },
          { key: "seq", label: "Seq", sortable: true },
          { key: "call_id", label: "Call ID", sortable: true },
          { key: "kernel", label: "Kernel", sortable: true },
          { key: "version", label: "Ver", sortable: true },
          { key: "formula", label: "Computes", sortable: true },
          { key: "op_summary", label: "Op & Shape", sortable: false },
          { key: "cycles", label: "Call Cycles", sortable: true },
          { key: "repeat", label: "Repeat", sortable: true },
          { key: "weighted_cycles", label: "Weighted Cycles", sortable: true },
          { key: "sol_gap", label: "SOL Gap", sortable: true },
          { key: "program_words", label: "Words", sortable: true },
          { key: "_action", label: "", sortable: false }
        ];

    thead.innerHTML = `<tr>${cols
      .map((col) => {
        if (!col.sortable) return `<th>${escapeHtml(col.label)}</th>`;
        const arrow = state.calls.sortCol === col.key ? (state.calls.sortDir === "asc" ? " ▲" : " ▼") : "";
        return `<th class="sortable" data-sort-col="${escapeHtml(col.key)}">${escapeHtml(col.label)}${arrow}</th>`;
      })
      .join("")}</tr>`;

    thead.querySelectorAll("th[data-sort-col]").forEach((th) => {
      th.addEventListener("click", () => {
        const key = th.dataset.sortCol;
        if (state.calls.sortCol === key) {
          state.calls.sortDir = state.calls.sortDir === "asc" ? "desc" : "asc";
        } else {
          state.calls.sortCol = key;
          state.calls.sortDir = key === "kernel" || key === "model" || key === "seq" || key === "formula" ? "asc" : "desc";
        }
        state.calls.page = 1;
        loadActiveCalls(false);
      });
    });

    const renderCyclesCell = (cyclesVal) => {
      const pct = Math.min(100, Math.max(1.5, (Math.log10(Math.max(1, cyclesVal + 1)) / Math.log10(Math.max(10, maxCycles + 1))) * 100));
      return `
        <td>
          <div class="cycle-cell">
            <span class="cycle-num">${Charts.formatExact(cyclesVal)}</span>
            <div class="cycle-bar-track"><div class="cycle-bar-fill" style="width:${pct.toFixed(1)}%"></div></div>
          </div>
        </td>
      `;
    };

    if (!data.rows.length) {
      tbody.innerHTML = `<tr><td colspan="${cols.length}" class="null-val" style="text-align:center;padding:24px;">No kernel calls match the current filters.</td></tr>`;
      return;
    }

    const renderStateBadge = (st) => {
      const val = String(st || "");
      const cls = val === "active + complete" ? "state-both" : val === "active" ? "state-active" : "state-complete";
      return `<td><span class="state-pill ${cls}">${escapeHtml(val || "—")}</span></td>`;
    };

    tbody.innerHTML = data.rows
      .map((r) => {
        const planId = isDistinct ? r.sample_plan_id : r.plan_id;
        const seq = isDistinct ? r.sample_seq : r.seq;
        const gapHtml = r.sol_gap === null ? `<span class="null-val">null</span>` : Charts.formatExact(r.sol_gap);

        if (isDistinct) {
          const shownModels = (r.models_list || []).slice(0, 3);
          const extra = (r.models_list || []).length - shownModels.length;
          const modelsHtml = `
            <div class="models-pill-list" title="${escapeHtml((r.models_list || []).join(", "))}">
              <span class="badge">${r.models_count}</span>
              ${shownModels.map((m) => `<span class="model-pill">${escapeHtml(Charts.truncateLabel(m.split("/").pop(), 20))}</span>`).join("")}
              ${extra > 0 ? `<span class="model-pill">+${extra}</span>` : ""}
            </div>
          `;
          return `
            <tr class="clickable" data-plan="${planId}" data-seq="${seq}">
              <td class="mono">${r.call_id}</td>
              <td class="mono" title="${escapeHtml(r.kernel)}">${escapeHtml(r.kernel)}</td>
              <td class="mono">v${r.version}</td>
              ${renderStateBadge(r.model_state)}
              <td class="mono formula-cell" title="${escapeHtml(r.formula || '')}">${escapeHtml(r.formula || "—")}</td>
              <td class="mono" title="${escapeHtml(r.op_summary)}">${escapeHtml(r.op_summary || "—")}</td>
              ${renderCyclesCell(r.cycles)}
              <td class="mono">${gapHtml}</td>
              <td>${modelsHtml}</td>
              <td class="mono">${r.uses}</td>
              <td class="mono">${Charts.formatExact(r.total_repeats)}</td>
              <td class="mono">${r.program_words}</td>
              <td><button class="inspect-pill">Inspect</button></td>
            </tr>
          `;
        }
        return `
          <tr class="clickable" data-plan="${planId}" data-seq="${seq}">
            <td class="mono" title="${escapeHtml(r.model)}">${escapeHtml(r.model)}</td>
            ${renderStateBadge(r.model_state)}
            <td class="mono">${r.seq}</td>
            <td class="mono">${r.call_id}</td>
            <td class="mono" title="${escapeHtml(r.kernel)}">${escapeHtml(r.kernel)}</td>
            <td class="mono">v${r.version}</td>
            <td class="mono formula-cell" title="${escapeHtml(r.formula || '')}">${escapeHtml(r.formula || "—")}</td>
            <td class="mono" title="${escapeHtml(r.op_summary)}">${escapeHtml(r.op_summary || "—")}</td>
            ${renderCyclesCell(r.cycles)}
            <td class="mono">${r.repeat}</td>
            <td class="mono">${Charts.formatExact(r.weighted_cycles)}</td>
            <td class="mono">${gapHtml}</td>
            <td class="mono">${r.program_words}</td>
            <td><button class="inspect-pill">Inspect</button></td>
          </tr>
        `;
      })
      .join("");

    tbody.querySelectorAll("tr.clickable").forEach((tr) => {
      tr.addEventListener("click", () => openCallInspector(tr.dataset.plan, tr.dataset.seq));
    });
  }

  /* ==================== KERNEL ANALYTICS ==================== */

  function getKcFilterParams() {
    const q = new URLSearchParams();
    q.set("model_state", $("fModelState").value);
    q.set("variant", $("fVariant").value);
    q.set("category", $("fCategory").value);
    q.set("check_era", $("fCheckEra").value);
    q.set("search", $("fSearch").value.trim());
    return q.toString();
  }

  function populateKcFacets(facets) {
    const fill = (selectEl, values, allLabel) => {
      const prev = selectEl.value || "__ALL__";
      selectEl.innerHTML = `<option value="__ALL__">${allLabel}</option>`;
      values.forEach((v) => {
        const opt = document.createElement("option");
        opt.value = v;
        opt.textContent = v === "__NULL__" ? "(Uncategorized / NULL)" : v;
        selectEl.appendChild(opt);
      });
      if ([...selectEl.options].some((o) => o.value === prev)) {
        selectEl.value = prev;
      }
    };
    fill($("fModelState"), facets.model_state || [], "All States");
    fill($("fVariant"), facets.variant || [], "All Variants");
    fill($("fCategory"), facets.category || [], "All Categories");
    fill($("fCheckEra"), facets.check_era || [], "All Eras");
  }

  async function loadKcOverview(initFacets = false) {
    const data = await apiGet(`/api/kc/overview?${getKcFilterParams()}`);
    state.kc.overview = data;
    $("kcTiming").textContent = `${data.elapsed_ms} ms`;

    if (initFacets) populateKcFacets(data.facets);
    renderKcKpis(data.kpis);
    renderAllKcCharts();

    // Sync model selector
    const sel = $("modelInspectorSelect");
    const prev = state.kc.selectedModel;
    sel.innerHTML = "";
    data.models.forEach((m) => {
      const opt = document.createElement("option");
      opt.value = m.model;
      opt.textContent = `${m.model} (${Charts.formatCompact(m.total_cycles)} cyc)`;
      sel.appendChild(opt);
    });

    if (data.models.length) {
      const keep = data.models.some((m) => m.model === prev) ? prev : data.models[0].model;
      sel.value = keep;
      await loadKcModel(keep);
    } else {
      state.kc.selectedModel = "";
      state.kc.modelData = null;
      $("modelSummaryStrip").innerHTML = `<span class="null-val">No models match current filters.</span>`;
      Charts.renderEmpty($("chartSeqTimeline"));
      $("#modelHotspotsTable tbody");
      document.querySelector("#modelHotspotsTable tbody").innerHTML = "";
    }
  }

  function renderKcKpis(k) {
    $("kpiTotalCycles").textContent = Charts.formatCompact(k.total_weighted_cycles);
    $("kpiTotalCyclesSub").textContent = `${Charts.formatExact(k.total_weighted_cycles)} exact cycles`;

    $("kpiSolGap").textContent = Charts.formatCompact(k.total_weighted_sol_gap);
    const gapShare = k.sol_known_cycles > 0 ? ((k.total_weighted_sol_gap / k.sol_known_cycles) * 100).toFixed(1) : "0.0";
    $("kpiSolGapSub").textContent = `${gapShare}% of SOL-known cycles (${k.null_sol_gap_rows} null)`;

    $("kpiEfficiency").textContent = `${k.efficiency_pct.toFixed(1)}%`;
    $("kpiEfficiencySub").textContent = `Optimal ${Charts.formatCompact(k.optimal_cycles)} cyc`;

    $("kpiPlans").textContent = `${k.plan_count} / ${k.base_model_count}`;
    $("kpiPlansSub").textContent = `${Charts.formatExact(k.call_rows)} kernel call rows`;

    $("kpiKernels").textContent = `${k.distinct_kernels} / ${k.distinct_kernel_versions}`;
    $("kpiKernelsSub").textContent = `Unique kernels / versions`;

    $("kpiBoardPct").textContent = `${k.board_only_pct.toFixed(1)}%`;
    $("kpiBoardSub").textContent = k.board_only_pct >= 99.9 ? "100% FPGA board-only" : "Includes pre-board-only era";
  }

  function renderAllKcCharts() {
    const data = state.kc.overview;
    if (!data) return;

    // 1. Models stacked bar
    const sortedModels = [...data.models].sort((a, b) => {
      if (state.kc.modelSort === "efficiency_pct") return b.efficiency_pct - a.efficiency_pct;
      if (state.kc.modelSort === "total_sol_gap") return b.total_sol_gap - a.total_sol_gap;
      return b.total_cycles - a.total_cycles;
    });
    const modelItems = sortedModels.map((m) => ({
      label: m.model,
      primary: m.optimal_cycles,
      secondary: m.total_sol_gap,
      total: state.kc.modelSort === "efficiency_pct" ? m.efficiency_pct : m.total_cycles,
      raw: m
    }));
    Charts.renderStackedHorizontalBar($("chartModels"), modelItems, {
      stacked: state.kc.modelSort !== "efficiency_pct",
      primaryLabel: "Optimal (SOL)",
      secondaryLabel: "SOL Gap",
      labelWidth: 215,
      formatValue: (v, item) =>
        state.kc.modelSort === "efficiency_pct"
          ? `${item.raw.efficiency_pct.toFixed(1)}%`
          : Charts.formatCompact(v),
      tooltipHtml: (item) => {
        const m = item.raw;
        return `
          <div class="tt-title">${escapeHtml(m.model)}</div>
          <div class="tt-row"><span class="tt-k">Category / Variant</span><span class="tt-v">${escapeHtml(m.category)} · ${escapeHtml(m.variant)}</span></div>
          <div class="tt-row"><span class="tt-k">Total Cycles</span><span class="tt-v">${Charts.formatExact(m.total_cycles)}</span></div>
          <div class="tt-row"><span class="tt-k">SOL Gap</span><span class="tt-v">${Charts.formatExact(m.total_sol_gap)}</span></div>
          <div class="tt-row"><span class="tt-k">SOL Efficiency</span><span class="tt-v">${m.efficiency_pct.toFixed(2)}%</span></div>
          <div class="tt-row"><span class="tt-k">Calls / Kernels</span><span class="tt-v">${m.calls} / ${m.distinct_kernels}</span></div>
        `;
      },
      onClick: (item) => {
        $("modelInspectorSelect").value = item.raw.model;
        loadKcModel(item.raw.model);
        $("modelInspectorCard").scrollIntoView({ behavior: "smooth", block: "nearest" });
      }
    });

    // 2. Top Kernels leaderboard
    const metric = state.kc.kernelMetric;
    const kernelSource =
      metric === "total_sol_gap" ? data.kernels_by_gap :
      metric === "calls" ? data.kernels_by_calls :
      metric === "avg_program_words" ? data.kernels_by_words :
      data.kernels;

    const kernelItems = (kernelSource || []).slice(0, 20).map((k) => ({
      label: k.kernel,
      primary: k[metric],
      secondary: 0,
      total: k[metric],
      color: metric === "total_sol_gap" ? "#f59e0b" : metric === "calls" ? "#a78bfa" : metric === "avg_program_words" ? "#2dd4bf" : "#38bdf8",
      raw: k
    }));
    Charts.renderStackedHorizontalBar($("chartKernels"), kernelItems, {
      stacked: false,
      labelWidth: 225,
      formatValue: (v) => metric === "avg_program_words" ? v.toFixed(1) + "w" : Charts.formatCompact(v),
      tooltipHtml: (item) => {
        const k = item.raw;
        return `
          <div class="tt-title">${escapeHtml(k.kernel)}</div>
          ${k.formula ? `<div class="tt-row"><span class="tt-k">Computes</span><span class="tt-v">${escapeHtml(k.formula)}</span></div>` : ""}
          <div class="tt-row"><span class="tt-k">Weighted Cycles</span><span class="tt-v">${Charts.formatExact(k.total_cycles)}</span></div>
          <div class="tt-row"><span class="tt-k">SOL Gap</span><span class="tt-v">${Charts.formatExact(k.total_sol_gap)}</span></div>
          <div class="tt-row"><span class="tt-k">Calls / Models / Vers</span><span class="tt-v">${k.calls} / ${k.models} / ${k.versions}</span></div>
          <div class="tt-row"><span class="tt-k">Avg Program Words</span><span class="tt-v">${k.avg_program_words}</span></div>
        `;
      },
      onClick: (item) => {
        openExplorerFiltered("kernel_call", "kernel", item.raw.kernel);
      }
    });

    // 3. Scatter Plot
    const scatterPts = (data.scatter || []).map((p) => ({
      x: p.cycles,
      y: p.sol_gap ?? 0,
      colorKey: state.kc.scatterColor === "check_era" ? p.check_era : p.category,
      sizeVal: p.program_words,
      raw: p
    }));
    Charts.renderScatterPlot($("chartScatter"), scatterPts, {
      scale: state.kc.scatterScale,
      xLabel: "Call Cycles",
      yLabel: "SOL Gap",
      sizeVal: true,
      tooltipHtml: (pt) => {
        const r = pt.raw;
        return `
          <div class="tt-title">${escapeHtml(r.kernel)} (v${r.version})</div>
          <div class="tt-row"><span class="tt-k">Model</span><span class="tt-v">${escapeHtml(r.model)}</span></div>
          <div class="tt-row"><span class="tt-k">Seq / Repeat</span><span class="tt-v">${r.seq} × ${r.repeat}</span></div>
          <div class="tt-row"><span class="tt-k">Call Cycles</span><span class="tt-v">${Charts.formatExact(r.cycles)}</span></div>
          <div class="tt-row"><span class="tt-k">Weighted Cycles</span><span class="tt-v">${Charts.formatExact(r.weighted_cycles)}</span></div>
          <div class="tt-row"><span class="tt-k">SOL Gap</span><span class="tt-v">${r.sol_gap === null ? "null" : Charts.formatExact(r.sol_gap)}</span></div>
          <div class="tt-row"><span class="tt-k">Program Words</span><span class="tt-v">${r.program_words}</span></div>
        `;
      },
      onClick: (pt) => openCallInspector(pt.raw.plan_id, pt.raw.seq)
    });

    // 4. Category / Variant breakdown
    const isCat = state.kc.breakdownMode === "categories";
    $("breakdownTitle").textContent = isCat ? "Category Breakdown" : "Variant Breakdown";
    const src = isCat ? data.categories : data.variants;
    const bItems = src.map((d) => ({
      label: isCat ? d.category : d.variant,
      primary: Math.max(0, d.total_cycles - d.total_sol_gap),
      secondary: d.total_sol_gap,
      total: d.total_cycles,
      raw: d
    }));
    Charts.renderStackedHorizontalBar($("chartBreakdown"), bItems, {
      stacked: true,
      primaryLabel: "Optimal (SOL)",
      secondaryLabel: "SOL Gap",
      labelWidth: 195,
      tooltipHtml: (item) => {
        const d = item.raw;
        return `
          <div class="tt-title">${escapeHtml(item.label)}</div>
          <div class="tt-row"><span class="tt-k">Plans / Calls</span><span class="tt-v">${d.models} / ${d.calls}</span></div>
          <div class="tt-row"><span class="tt-k">Total Cycles</span><span class="tt-v">${Charts.formatExact(d.total_cycles)}</span></div>
          <div class="tt-row"><span class="tt-k">SOL Gap</span><span class="tt-v">${Charts.formatExact(d.total_sol_gap)}</span></div>
        `;
      },
      onClick: (item) => {
        if (isCat) {
          $("fCategory").value = item.label === "(Uncategorized)" ? "__NULL__" : item.label;
        } else {
          $("fVariant").value = item.label;
        }
        loadKcOverview(false);
      }
    });
  }

  async function loadKcModel(modelName) {
    state.kc.selectedModel = modelName;
    const data = await apiGet(`/api/kc/model?model=${encodeURIComponent(modelName)}`);
    state.kc.modelData = data;
    const s = data.summary;

    $("modelSummaryStrip").innerHTML = `
      <span class="summary-chip">Plan ID: <strong>${s.plan_id}</strong></span>
      <span class="summary-chip">Category: <strong>${escapeHtml(s.category)}</strong></span>
      <span class="summary-chip">State: <strong>${escapeHtml(s.model_state)}</strong></span>
      <span class="summary-chip">Variant: <strong>${escapeHtml(s.variant)}</strong></span>
      <span class="summary-chip">Calls: <strong>${s.calls}</strong></span>
      <span class="summary-chip">Distinct Kernels: <strong>${s.distinct_kernels}</strong></span>
      <span class="summary-chip">Total Cycles: <strong>${Charts.formatExact(s.total_weighted_cycles)}</strong></span>
      <span class="summary-chip">SOL Gap: <strong>${Charts.formatExact(s.total_weighted_sol_gap)}</strong></span>
      <span class="summary-chip">Efficiency: <strong>${s.efficiency_pct.toFixed(2)}%</strong></span>
    `;

    renderSeqTimelineChart();

    const hotspots = [...data.steps]
      .sort((a, b) => b.weighted_cycles - a.weighted_cycles)
      .slice(0, 15);
    const tbody = document.querySelector("#modelHotspotsTable tbody");
    tbody.innerHTML = hotspots
      .map((st) => `
        <tr class="clickable" data-plan="${st.plan_id}" data-seq="${st.seq}">
          <td class="mono">${st.seq}</td>
          <td class="mono">${st.call_id}</td>
          <td class="mono">${escapeHtml(st.kernel)}</td>
          <td class="mono">v${st.version}</td>
          <td class="mono formula-cell" title="${escapeHtml(st.formula || '')}">${escapeHtml(st.formula || "—")}</td>
          <td class="mono">${st.repeat}</td>
          <td class="mono">${Charts.formatExact(st.cycles)}</td>
          <td class="mono">${Charts.formatExact(st.weighted_cycles)}</td>
          <td class="mono">${st.sol_gap === null ? '<span class="null-val">null</span>' : Charts.formatExact(st.sol_gap)}</td>
          <td class="mono">${st.program_words}</td>
          <td>${escapeHtml(st.check_era)}</td>
          <td><button class="inspect-pill">Inspect</button></td>
        </tr>
      `)
      .join("");

    tbody.querySelectorAll("tr").forEach((tr) => {
      tr.addEventListener("click", () => openCallInspector(tr.dataset.plan, tr.dataset.seq));
    });
  }

  function renderSeqTimelineChart() {
    const data = state.kc.modelData;
    if (!data) return;
    Charts.renderSeqTimeline($("chartSeqTimeline"), data.steps, {
      scale: state.kc.seqScale,
      tooltipHtml: (st) => `
        <div class="tt-title">seq ${st.seq} · ${escapeHtml(st.kernel)}</div>
        ${st.formula ? `<div class="tt-row"><span class="tt-k">Computes</span><span class="tt-v">${escapeHtml(st.formula)}</span></div>` : ""}
        <div class="tt-row"><span class="tt-k">Call ID / Ver</span><span class="tt-v">${st.call_id} / v${st.version}</span></div>
        <div class="tt-row"><span class="tt-k">Cycles × Repeat</span><span class="tt-v">${Charts.formatExact(st.cycles)} × ${st.repeat}</span></div>
        <div class="tt-row"><span class="tt-k">Weighted Cycles</span><span class="tt-v">${Charts.formatExact(st.weighted_cycles)}</span></div>
        <div class="tt-row"><span class="tt-k">Weighted SOL Gap</span><span class="tt-v">${st.weighted_sol_gap === null ? "null" : Charts.formatExact(st.weighted_sol_gap)}</span></div>
        <div class="tt-row"><span class="tt-k">Program Words</span><span class="tt-v">${st.program_words}</span></div>
      `,
      onClick: (st) => openCallInspector(st.plan_id, st.seq)
    });
  }

  /* ==================== CALL / JSON INSPECTOR DRAWER ==================== */

  function openDrawer(title, subtitle, bodyHtml, rawJsonObj) {
    state.drawerJson = rawJsonObj;
    $("drawerTitle").textContent = title;
    $("drawerSubtitle").textContent = subtitle;
    $("drawerBody").innerHTML = bodyHtml;
    $("drawerBackdrop").classList.remove("hidden");
    $("inspectorDrawer").classList.remove("hidden");
  }

  function closeDrawer() {
    $("drawerBackdrop").classList.add("hidden");
    $("inspectorDrawer").classList.add("hidden");
  }

  async function openCallInspector(planId, seq, callId = null) {
    try {
      const qs = callId !== null ? `call_id=${encodeURIComponent(callId)}` : `plan_id=${encodeURIComponent(planId)}&seq=${encodeURIComponent(seq)}`;
      const d = await apiGet(`/api/kc/call?${qs}`);
      const cj = d.call_json || {};
      const chain = Array.isArray(cj.chain) ? cj.chain : [];
      const constants = Array.isArray(cj.constants) ? cj.constants : [];
      const formats = cj.formats || {};
      const shapes = cj.shapes || {};

      const bodyHtml = `
        <div class="drawer-metrics">
          <div class="drawer-metric"><div class="lbl">Model</div><div class="val">${escapeHtml(d.model)}</div></div>
          <div class="drawer-metric"><div class="lbl">Plan / Seq</div><div class="val">${d.plan_id} / #${d.seq}</div></div>
          <div class="drawer-metric"><div class="lbl">Call ID</div><div class="val">${d.call_id}</div></div>
          <div class="drawer-metric"><div class="lbl">Cycles × Repeat</div><div class="val">${Charts.formatExact(d.cycles)} × ${d.repeat}</div></div>
          <div class="drawer-metric"><div class="lbl">SOL Gap</div><div class="val">${d.sol_gap === null ? "null" : Charts.formatExact(d.sol_gap)}</div></div>
          <div class="drawer-metric"><div class="lbl">Program Words</div><div class="val">${d.program_words}</div></div>
          <div class="drawer-metric"><div class="lbl">Version</div><div class="val">v${d.version} (id ${d.kernel_version_id})</div></div>
          <div class="drawer-metric"><div class="lbl">Check Era</div><div class="val">${escapeHtml(d.check_era)}</div></div>
          <div class="drawer-metric"><div class="lbl">Checked At</div><div class="val">${escapeHtml(d.card_check_at)}</div></div>
        </div>

        <div class="drawer-section">
          <h4>Mathematical operation</h4>
          <div class="chain-step formula-box">${escapeHtml(d.formula || "—")}</div>
          ${d.formula_source === "fallback" ? `<div style="color:var(--text-muted);margin-top:3px">No formula known for this operation: showing the chain op names.</div>` : ""}
        </div>

        <div class="drawer-section">
          <h4>Kernel &amp; Commit</h4>
          <div class="chain-step">
            <div><strong>${escapeHtml(d.kernel)}</strong></div>
            <div style="color:var(--text-muted);margin-top:3px">SHA: ${escapeHtml(d.commit_sha || "—")}</div>
          </div>
        </div>

        ${chain.length ? `
        <div class="drawer-section">
          <h4>Operator Chain (${chain.length})</h4>
          ${chain.map((step, i) => `
            <div class="chain-step">
              <div><strong>[${i}] ${escapeHtml(step.op)}</strong> ← (${(step.in || []).map(escapeHtml).join(", ")})</div>
              <div style="color:var(--text-muted);margin-top:3px">${escapeHtml(JSON.stringify(step.params || {}))}</div>
            </div>
          `).join("")}
        </div>` : ""}

        ${(Object.keys(shapes).length || Object.keys(formats).length) ? `
        <div class="drawer-section">
          <h4>Tensor Shapes &amp; Formats</h4>
          <div class="format-chips">
            ${Object.keys({ ...shapes, ...formats }).map((k) => `
              <span class="format-chip"><strong>${escapeHtml(k)}</strong>: ${escapeHtml(JSON.stringify(shapes[k] || "?"))} · ${escapeHtml(formats[k] || "?")}</span>
            `).join("")}
          </div>
        </div>` : ""}

        ${constants.length ? `
        <div class="drawer-section">
          <h4>Constants (${constants.length})</h4>
          <div class="format-chips">
            ${constants.map((c) => `
              <span class="format-chip">${escapeHtml(c.what || "const")} ${escapeHtml(JSON.stringify(c.shape || []))} ${escapeHtml(c.format || "")}</span>
            `).join("")}
          </div>
        </div>` : ""}

        <div class="drawer-section">
          <h4>Raw Call JSON</h4>
          <pre class="json-pre">${escapeHtml(JSON.stringify(cj, null, 2) || String(d.call || ""))}</pre>
        </div>
      `;

      openDrawer(
        `${d.kernel} (call #${d.call_id})`,
        `${d.model} · seq ${d.seq}`,
        bodyHtml,
        cj && Object.keys(cj).length ? cj : d
      );
    } catch (err) {
      alert("Failed to load call details: " + err.message);
    }
  }

  async function openCellInspector(table, col, rowid) {
    try {
      const data = await apiGet(`/api/cell?table=${encodeURIComponent(table)}&col=${encodeURIComponent(col)}&rowid=${encodeURIComponent(rowid)}`);
      const pretty = data.parsed_json ? JSON.stringify(data.parsed_json, null, 2) : String(data.value ?? "");
      openDrawer(
        `Cell Inspector · ${col}`,
        `${table} (rowid ${rowid})`,
        `<div class="drawer-section"><h4>Full Value</h4><pre class="json-pre">${escapeHtml(pretty)}</pre></div>`,
        data.parsed_json || data.value
      );
    } catch (err) {
      alert("Failed to load cell: " + err.message);
    }
  }

  /* ==================== DATA EXPLORER ==================== */

  function populateSchemaSidebar() {
    const sc = state.schema;
    if (!sc) return;
    const allObjs = [...(sc.tables || []), ...(sc.views || [])];
    const objList = $("schemaObjectList");
    objList.innerHTML = allObjs
      .map((o) => `
        <li class="object-item" data-name="${escapeHtml(o.name)}">
          <span>${escapeHtml(o.name)}</span>
          <span class="obj-kind">${o.type === "view" ? "view" : (o.row_count ?? "?")}</span>
        </li>
      `)
      .join("");

    objList.querySelectorAll(".object-item").forEach((li) => {
      li.addEventListener("click", () => {
        state.explorer.filterCol = "";
        state.explorer.filterVal = "";
        state.explorer.page = 1;
        state.explorer.sortCol = "";
        selectExplorerObject(li.dataset.name);
      });
    });

    const idxList = $("schemaIndexList");
    idxList.innerHTML = (sc.indexes || []).length
      ? sc.indexes.map((ix) => `<li class="index-item"><span class="mono">${escapeHtml(ix.name)}</span><span class="col-type">${escapeHtml(ix.table)}</span></li>`).join("")
      : `<li class="null-val">No explicit indexes</li>`;

    const defaultObj = allObjs.find((o) => o.name === "kernel_call") || allObjs[0];
    if (defaultObj) {
      selectExplorerObject(defaultObj.name);
    }
  }

  function selectExplorerObject(name) {
    state.explorer.objectName = name;
    document.querySelectorAll("#schemaObjectList .object-item").forEach((el) => {
      el.classList.toggle("active", el.dataset.name === name);
    });

    const allObjs = [...(state.schema.tables || []), ...(state.schema.views || [])];
    const obj = allObjs.find((o) => o.name === name);
    if (obj) {
      $("schemaColCount").textContent = obj.columns.length;
      $("schemaColumnList").innerHTML = obj.columns
        .map((c) => `<li class="column-item"><span class="mono">${escapeHtml(c.name)}</span><span class="col-type">${escapeHtml(c.type)}${c.pk ? " PK" : ""}</span></li>`)
        .join("");
    }
    loadExplorerTable();
  }

  function openExplorerFiltered(tableName, col, val) {
    state.explorer.filterCol = col;
    state.explorer.filterVal = val;
    state.explorer.page = 1;
    state.explorer.search = "";
    $("explorerSearch").value = "";
    switchTab("explorer");
    selectExplorerObject(tableName);
  }

  async function loadExplorerTable() {
    const ex = state.explorer;
    if (!ex.objectName) return;

    const filterBadge = $("explorerActiveFilterBadge");
    if (ex.filterCol) {
      filterBadge.textContent = `${ex.filterCol} = ${ex.filterVal} ✕`;
      filterBadge.classList.remove("hidden");
    } else {
      filterBadge.classList.add("hidden");
    }

    const q = new URLSearchParams({
      name: ex.objectName,
      page: ex.page,
      page_size: ex.pageSize,
      sort_col: ex.sortCol,
      sort_dir: ex.sortDir,
      search: ex.search,
      filter_col: ex.filterCol,
      filter_val: ex.filterVal
    });

    const data = await apiGet(`/api/table?${q.toString()}`);
    ex.lastData = data;

    $("explorerTableTitle").textContent = data.name;
    $("explorerRowBadge").textContent = `${Charts.formatExact(data.total)} rows · ${data.elapsed_ms} ms`;

    const totalPages = Math.max(1, Math.ceil(data.total / data.page_size));
    $("explorerPageInfo").textContent = `Page ${data.page} of ${totalPages}`;
    $("btnPrevPage").disabled = data.page <= 1;
    $("btnNextPage").disabled = data.page >= totalPages;

    const thead = document.querySelector("#explorerTable thead");
    const tbody = document.querySelector("#explorerTable tbody");

    thead.innerHTML = `<tr>${data.columns
      .map((c) => {
        const arrow = ex.sortCol === c.name ? (ex.sortDir === "asc" ? " ▲" : " ▼") : "";
        return `<th class="sortable" data-col="${escapeHtml(c.name)}">${escapeHtml(c.name)}${arrow}</th>`;
      })
      .join("")}</tr>`;

    thead.querySelectorAll("th").forEach((th) => {
      th.addEventListener("click", () => {
        const col = th.dataset.col;
        if (ex.sortCol === col) {
          ex.sortDir = ex.sortDir === "asc" ? "desc" : "asc";
        } else {
          ex.sortCol = col;
          ex.sortDir = "asc";
        }
        ex.page = 1;
        loadExplorerTable();
      });
    });

    const planIdx = data.columns.findIndex((c) => c.name === "plan_id");
    const seqIdx = data.columns.findIndex((c) => c.name === "seq");

    tbody.innerHTML = data.rows
      .map((row, rIdx) => {
        const rid = data.rowids[rIdx];
        const truncFlags = data.truncated_cells[rIdx] || [];
        const cells = row
          .map((val, cIdx) => {
            const colName = data.columns[cIdx].name;
            if (val === null || val === undefined) {
              return `<td><span class="null-val">null</span></td>`;
            }
            const str = String(val);
            const isJsonLike = truncFlags[cIdx] || (str.trim().startsWith("{") && str.length > 40);
            let pill = "";
            if (isJsonLike && data.name === "kernel_call" && planIdx >= 0 && seqIdx >= 0) {
              pill = `<button class="inspect-pill" data-kc-plan="${row[planIdx]}" data-kc-seq="${row[seqIdx]}">JSON</button>`;
            } else if (isJsonLike && rid !== null) {
              pill = `<button class="inspect-pill" data-cell-col="${escapeHtml(colName)}" data-cell-rid="${rid}">View</button>`;
            }
            return `<td title="${escapeHtml(str)}">${escapeHtml(str)}${pill}</td>`;
          })
          .join("");
        return `<tr>${cells}</tr>`;
      })
      .join("");

    tbody.querySelectorAll("button[data-kc-plan]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        openCallInspector(btn.dataset.kcPlan, btn.dataset.kcSeq);
      });
    });
    tbody.querySelectorAll("button[data-cell-rid]").forEach((btn) => {
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        openCellInspector(data.name, btn.dataset.cellCol, btn.dataset.cellRid);
      });
    });
  }

  /* ==================== CHART BUILDER ==================== */

  function populateChartBuilder() {
    const sc = state.schema;
    if (!sc) return;
    const allObjs = [...(sc.tables || []), ...(sc.views || [])];
    const cbTable = $("cbTable");
    cbTable.innerHTML = allObjs.map((o) => `<option value="${escapeHtml(o.name)}">${escapeHtml(o.name)} (${o.type})</option>`).join("");
    const def = allObjs.find((o) => o.name === "kernel_call") || allObjs[0];
    if (def) {
      cbTable.value = def.name;
      updateChartBuilderColumns();
    }
  }

  function updateChartBuilderColumns() {
    const allObjs = [...(state.schema.tables || []), ...(state.schema.views || [])];
    const obj = allObjs.find((o) => o.name === $("cbTable").value);
    if (!obj) return;
    const cols = obj.columns;
    const fill = (el, includeStar = false, includeNone = false) => {
      el.innerHTML = "";
      if (includeNone) el.innerHTML += `<option value="">(None)</option>`;
      if (includeStar) el.innerHTML += `<option value="*">* (Row Count)</option>`;
      cols.forEach((c) => {
        el.innerHTML += `<option value="${escapeHtml(c.name)}">${escapeHtml(c.name)} (${escapeHtml(c.type)})</option>`;
      });
    };
    fill($("cbX"));
    fill($("cbY"), true);
    fill($("cbColor"), false, true);

    const type = $("cbType").value;
    $("cbYGroup").style.display = type === "histogram" ? "none" : "flex";
    $("cbAggGroup").style.display = type === "hbar" || type === "vbar" ? "flex" : "none";
    $("cbColorGroup").style.display = type === "scatter" ? "flex" : "none";
    $("cbXLabel").textContent = type === "scatter" ? "X Column" : type === "histogram" ? "Numeric Column" : "Group By Column";
    $("cbYLabel").textContent = type === "scatter" ? "Y Column" : "Metric Column";
    $("cbLimitLabel").textContent = type === "histogram" ? "Bins" : type === "scatter" ? "Max Points" : "Top N Groups";

    // Helpful defaults for kernel_call
    if (obj.name === "kernel_call") {
      if (cols.some((c) => c.name === "kernel")) $("cbX").value = type === "scatter" || type === "histogram" ? "cycles" : "kernel";
      if (cols.some((c) => c.name === "sol_gap") && type === "scatter") $("cbY").value = "sol_gap";
      else if (cols.some((c) => c.name === "cycles")) $("cbY").value = "cycles";
    }
  }

  async function renderBuilderChart() {
    const table = $("cbTable").value;
    const type = $("cbType").value;
    const x = $("cbX").value;
    const y = $("cbY").value;
    const agg = $("cbAgg").value;
    const color = $("cbColor").value;
    const limit = Math.max(3, parseInt($("cbLimit").value || "20", 10));
    const out = $("chartBuilderOutput");

    try {
      if (type === "scatter") {
        const res = await apiGet(`/api/aggregate?mode=scatter&table=${encodeURIComponent(table)}&x=${encodeURIComponent(x)}&y=${encodeURIComponent(y)}&color=${encodeURIComponent(color)}&limit=${Math.min(2000, limit)}`);
        $("cbTiming").textContent = `${res.points.length} points · ${res.elapsed_ms} ms`;
        Charts.renderScatterPlot(out, res.points.map((p) => ({ x: p.x, y: p.y, colorKey: p.color, label: p.label })), {
          scale: "linear",
          xLabel: x,
          yLabel: y,
          tooltipHtml: (p) => `<div class="tt-title">${escapeHtml(p.colorKey)}</div><div class="tt-row"><span class="tt-k">${escapeHtml(x)}</span><span class="tt-v">${Charts.formatExact(p.x)}</span></div><div class="tt-row"><span class="tt-k">${escapeHtml(y)}</span><span class="tt-v">${Charts.formatExact(p.y)}</span></div>`
        });
      } else if (type === "histogram") {
        const res = await apiGet(`/api/aggregate?mode=histogram&table=${encodeURIComponent(table)}&col=${encodeURIComponent(x)}&bins=${Math.min(60, limit)}`);
        $("cbTiming").textContent = `${res.count} numeric values · ${res.elapsed_ms} ms`;
        Charts.renderVerticalBar(out, res.bins.map((b) => ({
          label: `${Charts.formatCompact(b.start)}–${Charts.formatCompact(b.end)}`,
          value: b.count
        })));
      } else {
        const res = await apiGet(`/api/aggregate?mode=group&table=${encodeURIComponent(table)}&group_by=${encodeURIComponent(x)}&metric=${encodeURIComponent(y)}&agg=${encodeURIComponent(agg)}&limit=${Math.min(100, limit)}`);
        $("cbTiming").textContent = `${res.items.length} groups · ${res.elapsed_ms} ms`;
        if (type === "hbar") {
          Charts.renderStackedHorizontalBar(out, res.items.map((i) => ({ label: i.label, total: i.value, raw: i })), {
            stacked: false,
            tooltipHtml: (item) => `<div class="tt-title">${escapeHtml(item.label)}</div><div class="tt-row"><span class="tt-k">${agg}(${escapeHtml(y)})</span><span class="tt-v">${Charts.formatExact(item.total)}</span></div><div class="tt-row"><span class="tt-k">Rows</span><span class="tt-v">${item.raw.row_count}</span></div>`
          });
        } else {
          Charts.renderVerticalBar(out, res.items.map((i) => ({ label: i.label, value: i.value })));
        }
      }
    } catch (err) {
      Charts.renderEmpty(out, "Error: " + escapeHtml(err.message));
    }
  }

  /* ==================== SQL STUDIO ==================== */

  function populateSqlPresets() {
    const presets = state.status && state.status.has_kernel_calls ? [
      {
        name: "Models Ranked by Efficiency & SOL Gap",
        sql: `SELECT model, category, variant, model_state,\n  COUNT(*) AS calls,\n  SUM(cycles * repeat) AS total_cycles,\n  ROUND(SUM(COALESCE(sol_gap, 0) * repeat), 0) AS total_sol_gap,\n  ROUND(100.0 * (SUM(cycles * repeat) - SUM(COALESCE(sol_gap, 0) * repeat)) / NULLIF(SUM(cycles * repeat), 0), 2) AS efficiency_pct\nFROM kernel_call\nGROUP BY model\nORDER BY total_cycles DESC;`
      },
      {
        name: "Top 25 Kernel Calls by Weighted SOL Gap",
        sql: `SELECT model, seq, call_id, kernel, version, repeat, cycles, (cycles * repeat) AS weighted_cycles, sol_gap, (sol_gap * repeat) AS weighted_sol_gap, program_words\nFROM kernel_call\nWHERE sol_gap IS NOT NULL\nORDER BY weighted_sol_gap DESC\nLIMIT 25;`
      },
      {
        name: "Kernels Shared Across Most Models",
        sql: `SELECT kernel, COUNT(DISTINCT model) AS models, COUNT(DISTINCT kernel_version_id) AS versions, COUNT(*) AS calls, SUM(cycles * repeat) AS total_cycles\nFROM kernel_call\nGROUP BY kernel\nORDER BY models DESC, total_cycles DESC\nLIMIT 30;`
      },
      {
        name: "Pre-Board-Only Era Calls",
        sql: `SELECT model, kernel, version, cycles, sol_gap, card_check_at, check_era\nFROM kernel_call\nWHERE check_era != 'board-only'\nORDER BY cycles DESC\nLIMIT 50;`
      },
      {
        name: "Largest Program Words Kernels",
        sql: `SELECT kernel, MAX(program_words) AS max_words, ROUND(AVG(program_words), 1) AS avg_words, COUNT(DISTINCT model) AS models\nFROM kernel_call\nGROUP BY kernel\nORDER BY max_words DESC\nLIMIT 25;`
      },
      {
        name: "Schema Overview (sqlite_master)",
        sql: `SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name;`
      }
    ] : [
      {
        name: "Schema Overview (sqlite_master)",
        sql: `SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name;`
      }
    ];

    const sel = $("sqlPresets");
    sel.innerHTML = presets.map((p, i) => `<option value="${i}">${escapeHtml(p.name)}</option>`).join("");
    sel.onchange = () => {
      $("sqlInput").value = presets[Number(sel.value)].sql;
    };
    $("sqlInput").value = presets[0].sql;
  }

  async function runSqlQuery() {
    const sql = $("sqlInput").value;
    const errEl = $("sqlError");
    errEl.classList.add("hidden");
    try {
      const res = await apiPost("/api/query", { sql, limit: 1000 });
      state.sql.lastResult = res;
      $("sqlMeta").textContent = `${res.row_count} rows · ${res.elapsed_ms} ms${res.truncated ? " (capped at 1000)" : ""}`;
      $("sqlRowInfo").textContent = `${res.columns.length} columns · ${res.row_count} rows`;

      const thead = document.querySelector("#sqlResultTable thead");
      const tbody = document.querySelector("#sqlResultTable tbody");
      thead.innerHTML = `<tr>${res.columns.map((c) => `<th>${escapeHtml(c)}</th>`).join("")}</tr>`;
      tbody.innerHTML = res.rows
        .map((r) => `<tr>${r.map((v) => v === null ? `<td><span class="null-val">null</span></td>` : `<td title="${escapeHtml(v)}">${escapeHtml(v)}</td>`).join("")}</tr>`)
        .join("");

      renderSqlQuickChart();
    } catch (err) {
      errEl.textContent = err.message;
      errEl.classList.remove("hidden");
    }
  }

  function renderSqlQuickChart() {
    const res = state.sql.lastResult;
    const target = $("sqlQuickChart");
    if (!res || !res.rows.length || res.columns.length < 2) {
      Charts.renderEmpty(target, "Need at least 2 columns (label + numeric value) for Quick Chart");
      return;
    }
    // Find first numeric column after col 0
    let numColIdx = -1;
    for (let c = 1; c < res.columns.length; c++) {
      if (res.rows.some((r) => typeof r[c] === "number")) {
        numColIdx = c;
        break;
      }
    }
    if (numColIdx === -1) {
      Charts.renderEmpty(target, "No numeric column found in query result");
      return;
    }
    const items = res.rows.slice(0, 25).map((r) => ({
      label: String(r[0] ?? "(null)"),
      total: Number(r[numColIdx]) || 0,
      primary: Number(r[numColIdx]) || 0,
      secondary: 0
    }));
    Charts.renderStackedHorizontalBar(target, items, {
      stacked: false,
      labelWidth: 210,
      tooltipHtml: (item) => `<div class="tt-title">${escapeHtml(item.label)}</div><div class="tt-row"><span class="tt-k">${escapeHtml(res.columns[numColIdx])}</span><span class="tt-v">${Charts.formatExact(item.total)}</span></div>`
    });
  }

  /* ==================== FILE OPEN / UPLOAD & DRAG DROP ==================== */

  function openModal() {
    $("openModalError").classList.add("hidden");
    $("openPathInput").value = state.status?.original_path || "";
    $("openModalBackdrop").classList.remove("hidden");
  }

  function closeModal() {
    $("openModalBackdrop").classList.add("hidden");
  }

  async function openDbByPath(pathStr) {
    const err = $("openModalError");
    err.classList.add("hidden");
    try {
      await apiPost("/api/open", { path: pathStr });
      closeModal();
      await refreshAllForDatabase();
    } catch (e) {
      err.textContent = e.message;
      err.classList.remove("hidden");
    }
  }

  async function uploadDbFile(file) {
    if (!file) return;
    try {
      const buf = await file.arrayBuffer();
      await apiPost("/api/upload", buf, {
        "Content-Type": "application/octet-stream",
        "X-Filename": encodeURIComponent(file.name)
      });
      closeModal();
      await refreshAllForDatabase();
    } catch (e) {
      alert("Upload failed: " + e.message);
    }
  }

  /* ==================== EVENT WIRING ==================== */

  function bindEvents() {
    document.querySelectorAll(".nav-tab").forEach((btn) => {
      btn.addEventListener("click", () => switchTab(btn.dataset.tab));
    });

    $("infoToggle").addEventListener("click", () => {
      $("infoBanner").classList.toggle("open");
    });

    ["fModelState", "fVariant", "fCategory", "fCheckEra"].forEach((id) => {
      $(id).addEventListener("change", () => loadKcOverview(false));
    });
    $("fSearch").addEventListener("input", debounce(() => loadKcOverview(false), 260));
    $("btnResetFilters").addEventListener("click", () => {
      ["fModelState", "fVariant", "fCategory", "fCheckEra"].forEach((id) => ($(id).value = "__ALL__"));
      $("fSearch").value = "";
      loadKcOverview(false);
    });

    const wireSeg = (containerId, cb) => {
      const el = $(containerId);
      el.querySelectorAll(".seg-btn").forEach((btn) => {
        btn.addEventListener("click", () => {
          el.querySelectorAll(".seg-btn").forEach((b) => b.classList.remove("active"));
          btn.classList.add("active");
          cb(btn);
        });
      });
    };

    wireSeg("callsScopeToggle", (b) => {
      state.calls.scope = b.dataset.scope;
      state.calls.page = 1;
      loadActiveCalls(true);
    });
    wireSeg("callsModeToggle", (b) => {
      state.calls.mode = b.dataset.mode;
      state.calls.page = 1;
      if (state.calls.mode === "distinct" && ["model", "seq", "repeat", "weighted_cycles"].includes(state.calls.sortCol)) {
        state.calls.sortCol = "cycles";
        state.calls.sortDir = "desc";
      }
      loadActiveCalls(false);
    });
    $("callsModelFilter").addEventListener("change", (e) => {
      state.calls.model = e.target.value;
      state.calls.page = 1;
      loadActiveCalls(false);
    });
    $("callsSearch").addEventListener("input", debounce((e) => {
      state.calls.search = e.target.value.trim();
      state.calls.page = 1;
      loadActiveCalls(false);
    }, 240));
    $("callsMinCycles").addEventListener("input", debounce((e) => {
      state.calls.minCycles = e.target.value.trim();
      state.calls.page = 1;
      loadActiveCalls(false);
    }, 300));
    $("callsMaxCycles").addEventListener("input", debounce((e) => {
      state.calls.maxCycles = e.target.value.trim();
      state.calls.page = 1;
      loadActiveCalls(false);
    }, 300));
    $("btnResetCalls").addEventListener("click", () => {
      state.calls.model = "__ALL__";
      state.calls.search = "";
      state.calls.minCycles = "";
      state.calls.maxCycles = "";
      state.calls.page = 1;
      $("callsModelFilter").value = "__ALL__";
      $("callsSearch").value = "";
      $("callsMinCycles").value = "";
      $("callsMaxCycles").value = "";
      loadActiveCalls(false);
    });
    $("callsPageSize").addEventListener("change", (e) => {
      state.calls.pageSize = Number(e.target.value);
      state.calls.page = 1;
      loadActiveCalls(false);
    });
    $("btnCallsPrevPage").addEventListener("click", () => {
      if (state.calls.page > 1) {
        state.calls.page--;
        loadActiveCalls(false);
      }
    });
    $("btnCallsNextPage").addEventListener("click", () => {
      state.calls.page++;
      loadActiveCalls(false);
    });
    $("btnExportAllCallsCsv").addEventListener("click", () => {
      if (window.ClientDbEngine) {
        const exp = window.ClientDbEngine.exportCalls(buildCallsQueryString(false), "csv");
        downloadFile(exp.filename, exp.content, exp.mime);
        return;
      }
      window.location.href = `/api/kc/calls/export?${buildCallsQueryString(false)}&format=csv`;
    });
    $("btnExportAllCallsJson").addEventListener("click", () => {
      if (window.ClientDbEngine) {
        const exp = window.ClientDbEngine.exportCalls(buildCallsQueryString(false), "json");
        downloadFile(exp.filename, exp.content, exp.mime);
        return;
      }
      window.location.href = `/api/kc/calls/export?${buildCallsQueryString(false)}&format=json`;
    });

    wireSeg("callsChartModeToggle", (b) => {
      state.calls.chartMode = b.dataset.mode;
      state.calls.zoomRange = null;
      $("btnResetCallsZoom").classList.add("hidden");
      renderCallsDistribution();
    });
    wireSeg("callsChartScaleToggle", (b) => {
      state.calls.chartScale = b.dataset.scale;
      renderCallsDistribution();
    });
    wireSeg("callsChartColorToggle", (b) => {
      state.calls.chartColor = b.dataset.color;
      renderCallsDistribution();
    });
    $("btnResetCallsZoom").addEventListener("click", () => {
      state.calls.zoomRange = null;
      $("btnResetCallsZoom").classList.add("hidden");
      renderCallsDistribution();
    });

    wireSeg("modelSortToggle", (b) => { state.kc.modelSort = b.dataset.sort; renderAllKcCharts(); });
    wireSeg("kernelMetricToggle", (b) => { state.kc.kernelMetric = b.dataset.metric; renderAllKcCharts(); });
    wireSeg("scatterColorToggle", (b) => { state.kc.scatterColor = b.dataset.color; renderAllKcCharts(); });
    wireSeg("scatterScaleToggle", (b) => { state.kc.scatterScale = b.dataset.scale; renderAllKcCharts(); });
    wireSeg("breakdownToggle", (b) => { state.kc.breakdownMode = b.dataset.mode; renderAllKcCharts(); });
    wireSeg("seqScaleToggle", (b) => { state.kc.seqScale = b.dataset.scale; renderSeqTimelineChart(); });

    $("modelInspectorSelect").addEventListener("change", (e) => loadKcModel(e.target.value));

    // Drawer
    $("btnCloseDrawer").addEventListener("click", closeDrawer);
    $("drawerBackdrop").addEventListener("click", closeDrawer);
    $("btnCopyJson").addEventListener("click", () => {
      const txt = typeof state.drawerJson === "string" ? state.drawerJson : JSON.stringify(state.drawerJson, null, 2);
      navigator.clipboard?.writeText(txt);
      $("btnCopyJson").textContent = "Copied!";
      setTimeout(() => ($("btnCopyJson").textContent = "Copy JSON"), 1200);
    });

    // Explorer
    $("explorerSearch").addEventListener("input", debounce((e) => {
      state.explorer.search = e.target.value.trim();
      state.explorer.page = 1;
      loadExplorerTable();
    }, 260));
    $("explorerPageSize").addEventListener("change", (e) => {
      state.explorer.pageSize = Number(e.target.value);
      state.explorer.page = 1;
      loadExplorerTable();
    });
    $("btnPrevPage").addEventListener("click", () => {
      if (state.explorer.page > 1) {
        state.explorer.page--;
        loadExplorerTable();
      }
    });
    $("btnNextPage").addEventListener("click", () => {
      state.explorer.page++;
      loadExplorerTable();
    });
    $("explorerActiveFilterBadge").addEventListener("click", () => {
      state.explorer.filterCol = "";
      state.explorer.filterVal = "";
      state.explorer.page = 1;
      loadExplorerTable();
    });
    $("btnExportTableCsv").addEventListener("click", () => {
      const d = state.explorer.lastData;
      if (!d) return;
      downloadFile(`${d.name}_page${d.page}.csv`, toCsv(d.columns.map((c) => c.name), d.rows), "text/csv");
    });

    // Chart Builder
    $("cbTable").addEventListener("change", updateChartBuilderColumns);
    $("cbType").addEventListener("change", updateChartBuilderColumns);
    $("btnRenderChart").addEventListener("click", renderBuilderChart);
    $("btnExportSvg").addEventListener("click", () => {
      const svg = $("chartBuilderOutput").querySelector("svg");
      if (!svg) return alert("Render a chart first.");
      downloadFile("chart.svg", svg.outerHTML, "image/svg+xml");
    });

    // SQL Studio
    $("btnRunSql").addEventListener("click", runSqlQuery);
    $("sqlInput").addEventListener("keydown", (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key === "Enter") {
        e.preventDefault();
        runSqlQuery();
      }
    });
    wireSeg("sqlViewToggle", (b) => {
      state.sql.viewMode = b.dataset.mode;
      $("sqlTablePanel").classList.toggle("hidden", state.sql.viewMode !== "table");
      $("sqlChartPanel").classList.toggle("hidden", state.sql.viewMode !== "chart");
      if (state.sql.viewMode === "chart") renderSqlQuickChart();
    });
    $("btnExportSqlCsv").addEventListener("click", () => {
      const r = state.sql.lastResult;
      if (!r) return;
      downloadFile("query_result.csv", toCsv(r.columns, r.rows), "text/csv");
    });
    $("btnExportSqlJson").addEventListener("click", () => {
      const r = state.sql.lastResult;
      if (!r) return;
      const objs = r.rows.map((row) => Object.fromEntries(r.columns.map((c, i) => [c, row[i]])));
      downloadFile("query_result.json", JSON.stringify(objs, null, 2), "application/json");
    });

    // Modal & Upload
    $("btnOpenDb").addEventListener("click", openModal);
    $("btnCloseOpenModal").addEventListener("click", closeModal);
    $("btnOpenPathSubmit").addEventListener("click", () => openDbByPath($("openPathInput").value));
    $("btnTriggerUpload").addEventListener("click", () => $("fileUploadInput").click());
    $("fileUploadInput").addEventListener("change", (e) => uploadDbFile(e.target.files[0]));

    // Global Drag & Drop
    let dragDepth = 0;
    window.addEventListener("dragenter", (e) => {
      e.preventDefault();
      dragDepth++;
      $("dropOverlay").classList.remove("hidden");
    });
    window.addEventListener("dragover", (e) => e.preventDefault());
    window.addEventListener("dragleave", () => {
      dragDepth = Math.max(0, dragDepth - 1);
      if (dragDepth === 0) $("dropOverlay").classList.add("hidden");
    });
    window.addEventListener("drop", (e) => {
      e.preventDefault();
      dragDepth = 0;
      $("dropOverlay").classList.add("hidden");
      const file = e.dataTransfer?.files?.[0];
      if (file) uploadDbFile(file);
    });

    window.addEventListener("resize", debounce(() => {
      if (state.activeTab === "calls" && state.calls.lastData) {
        renderCallsDistribution();
      }
      if (state.activeTab === "analytics" && state.kc.overview) {
        renderAllKcCharts();
        renderSeqTimelineChart();
      }
    }, 200));
  }

  async function boot() {
    initTheme();
    bindEvents();
    try {
      if (window.ClientDbEngine) {
        $("dbBadge").textContent = "Loading SQLite WebAssembly & database…";
        await window.ClientDbEngine.init();
      }
      await refreshAllForDatabase();
    } catch (err) {
      $("dbBadge").textContent = "Error: " + err.message;
    }
  }

  document.addEventListener("DOMContentLoaded", boot);
})();
