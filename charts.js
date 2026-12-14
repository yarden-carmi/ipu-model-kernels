/* Zero-dependency interactive SVG/Canvas charting library for SQLite Visualizer */

(function (global) {
  const PALETTE = [
    "#38bdf8", "#2dd4bf", "#f59e0b", "#a78bfa", "#fb7185",
    "#34d399", "#60a5fa", "#f472b6", "#facc15", "#22d3ee",
    "#c084fc", "#fb923c", "#4ade80", "#818cf8"
  ];

  function formatCompact(n) {
    if (n === null || n === undefined || Number.isNaN(n)) return "—";
    const abs = Math.abs(n);
    if (abs >= 1e9) return (n / 1e9).toFixed(2) + "B";
    if (abs >= 1e6) return (n / 1e6).toFixed(2) + "M";
    if (abs >= 1e3) return (n / 1e3).toFixed(1) + "K";
    if (Number.isInteger(n)) return n.toLocaleString();
    return n.toFixed(2);
  }

  function formatExact(n) {
    if (n === null || n === undefined || Number.isNaN(n)) return "null";
    if (Number.isInteger(n)) return n.toLocaleString();
    return Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 });
  }

  function truncateLabel(str, maxLen = 28) {
    const s = String(str ?? "");
    return s.length > maxLen ? s.slice(0, maxLen - 1) + "…" : s;
  }

  function createSvgEl(tag, attrs = {}) {
    const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [k, v] of Object.entries(attrs)) {
      el.setAttribute(k, String(v));
    }
    return el;
  }

  function showTooltip(evt, html) {
    const tt = document.getElementById("chartTooltip");
    if (!tt) return;
    tt.innerHTML = html;
    tt.classList.remove("hidden");
    const pad = 14;
    const rect = tt.getBoundingClientRect();
    let x = evt.clientX + pad;
    let y = evt.clientY + pad;
    if (x + rect.width > window.innerWidth - 8) x = evt.clientX - rect.width - pad;
    if (y + rect.height > window.innerHeight - 8) y = evt.clientY - rect.height - pad;
    tt.style.left = Math.max(8, x) + "px";
    tt.style.top = Math.max(8, y) + "px";
  }

  function hideTooltip() {
    const tt = document.getElementById("chartTooltip");
    if (tt) tt.classList.add("hidden");
  }

  function colorForKey(key, map) {
    if (!map.has(key)) {
      map.set(key, PALETTE[map.size % PALETTE.length]);
    }
    return map.get(key);
  }

  function renderEmpty(container, msg = "No data matching current filters") {
    container.innerHTML = `<div class="chart-empty">${msg}</div>`;
  }

  /**
   * Horizontal stacked or single bar chart.
   * items: [{ label, primary, secondary, total, meta... }]
   */
  function renderStackedHorizontalBar(container, items, opts = {}) {
    hideTooltip();
    if (!items || !items.length) return renderEmpty(container);

    const width = Math.max(container.clientWidth || 540, 360);
    const rowH = opts.rowHeight || 26;
    const labelW = opts.labelWidth || 195;
    const valueW = opts.valueWidth || 72;
    const padTop = 24;
    const padBottom = 16;
    const plotW = Math.max(120, width - labelW - valueW - 18);
    const height = padTop + items.length * rowH + padBottom;

    const maxVal = Math.max(
      1e-9,
      ...items.map((d) => Number(opts.stacked ? (d.primary + d.secondary) : d.total) || 0)
    );

    const svg = createSvgEl("svg", {
      width: "100%",
      height,
      viewBox: `0 0 ${width} ${height}`,
      xmlns: "http://www.w3.org/2000/svg"
    });

    // Legend at top if stacked
    if (opts.stacked) {
      const leg = createSvgEl("g", { transform: `translate(${labelW}, 14)` });
      const r1 = createSvgEl("rect", { x: 0, y: -8, width: 10, height: 10, rx: 2, fill: opts.primaryColor || "#2dd4bf" });
      const t1 = createSvgEl("text", { x: 15, y: 0, class: "svg-label" });
      t1.textContent = opts.primaryLabel || "Optimal / Base";
      const r2 = createSvgEl("rect", { x: 140, y: -8, width: 10, height: 10, rx: 2, fill: opts.secondaryColor || "#f59e0b" });
      const t2 = createSvgEl("text", { x: 155, y: 0, class: "svg-label" });
      t2.textContent = opts.secondaryLabel || "SOL Gap";
      leg.append(r1, t1, r2, t2);
      svg.appendChild(leg);
    }

    items.forEach((item, idx) => {
      const y = padTop + idx * rowH;
      const g = createSvgEl("g", { class: "bar-row" });

      const bg = createSvgEl("rect", {
        class: "row-bg",
        x: 0,
        y: y,
        width: width,
        height: rowH - 2,
        rx: 4,
        fill: "transparent"
      });
      g.appendChild(bg);

      const lbl = createSvgEl("text", {
        x: labelW - 10,
        y: y + rowH / 2 + 3,
        "text-anchor": "end",
        class: "svg-label"
      });
      lbl.textContent = truncateLabel(item.label, Math.floor(labelW / 7.2));
      g.appendChild(lbl);

      const barY = y + 5;
      const barH = Math.max(10, rowH - 12);

      if (opts.stacked) {
        const w1 = Math.max(0, (item.primary / maxVal) * plotW);
        const w2 = Math.max(0, (item.secondary / maxVal) * plotW);
        if (w1 > 0) {
          g.appendChild(createSvgEl("rect", {
            x: labelW,
            y: barY,
            width: Math.max(1, w1),
            height: barH,
            rx: w2 > 0 ? 0 : 3,
            fill: opts.primaryColor || "#2dd4bf"
          }));
        }
        if (w2 > 0) {
          g.appendChild(createSvgEl("rect", {
            x: labelW + w1,
            y: barY,
            width: Math.max(1, w2),
            height: barH,
            rx: 2,
            fill: opts.secondaryColor || "#f59e0b"
          }));
        }
      } else {
        const w = Math.max(0, (item.total / maxVal) * plotW);
        g.appendChild(createSvgEl("rect", {
          x: labelW,
          y: barY,
          width: item.total > 0 ? Math.max(2, w) : 0,
          height: barH,
          rx: 3,
          fill: item.color || opts.primaryColor || "#38bdf8"
        }));
      }

      const valText = createSvgEl("text", {
        x: labelW + plotW + 8,
        y: y + rowH / 2 + 3,
        class: "svg-label"
      });
      valText.textContent = opts.formatValue ? opts.formatValue(item.total, item) : formatCompact(item.total);
      g.appendChild(valText);

      g.addEventListener("mousemove", (evt) => {
        if (opts.tooltipHtml) showTooltip(evt, opts.tooltipHtml(item));
      });
      g.addEventListener("mouseleave", hideTooltip);
      if (opts.onClick) {
        g.addEventListener("click", () => opts.onClick(item));
      }

      svg.appendChild(g);
    });

    container.innerHTML = "";
    container.appendChild(svg);
  }

  /**
   * Vertical bar chart or histogram.
   */
  function renderVerticalBar(container, items, opts = {}) {
    hideTooltip();
    if (!items || !items.length) return renderEmpty(container);

    const width = Math.max(container.clientWidth || 540, 360);
    const height = Math.max(container.clientHeight || 320, 260);
    const margin = { top: 20, right: 20, bottom: 68, left: 64 };
    const plotW = width - margin.left - margin.right;
    const plotH = height - margin.top - margin.bottom;

    const isLog = opts.scale === "log";
    const maxVal = Math.max(1e-9, ...items.map((d) => Number(d.value) || 0));
    const yTrans = (v) => (isLog ? Math.log10(Math.max(1, v + 1)) : v);
    const maxTrans = Math.max(1e-9, yTrans(maxVal));

    const svg = createSvgEl("svg", {
      width: "100%",
      height,
      viewBox: `0 0 ${width} ${height}`,
      xmlns: "http://www.w3.org/2000/svg"
    });

    // Y gridlines
    for (let i = 0; i <= 4; i++) {
      const f = i / 4;
      const val = isLog ? Math.max(0, Math.pow(10, f * maxTrans) - 1) : maxVal * f;
      const y = margin.top + plotH - f * plotH;
      svg.appendChild(createSvgEl("line", { x1: margin.left, y1: y, x2: width - margin.right, y2: y, class: "svg-grid-line" }));
      const lbl = createSvgEl("text", { x: margin.left - 8, y: y + 4, "text-anchor": "end", class: "svg-label" });
      lbl.textContent = formatCompact(val);
      svg.appendChild(lbl);
    }

    const step = plotW / items.length;
    const barW = Math.max(3, step * 0.72);

    items.forEach((d, idx) => {
      const h = d.value > 0 ? Math.max(2, (yTrans(d.value) / maxTrans) * plotH) : 0;
      const x = margin.left + idx * step + (step - barW) / 2;
      const y = margin.top + plotH - h;
      const rect = createSvgEl("rect", {
        x,
        y,
        width: barW,
        height: d.value > 0 ? Math.max(2, h) : 0,
        rx: 2,
        fill: d.color || "#38bdf8",
        style: "cursor:pointer"
      });
      rect.addEventListener("mousemove", (evt) => {
        const html = opts.tooltipHtml
          ? opts.tooltipHtml(d)
          : `<div class="tt-title">${d.label}</div><div class="tt-row"><span class="tt-k">Value</span><span class="tt-v">${formatExact(d.value)}</span></div>`;
        showTooltip(evt, html);
      });
      rect.addEventListener("mouseleave", hideTooltip);
      if (opts.onClick) rect.addEventListener("click", () => opts.onClick(d));
      svg.appendChild(rect);

      if (opts.showValues && d.value > 0) {
        const vt = createSvgEl("text", {
          x: x + barW / 2,
          y: Math.max(12, y - 5),
          "text-anchor": "middle",
          class: "svg-label"
        });
        vt.textContent = formatCompact(d.value);
        svg.appendChild(vt);
      }

      // Show subset of labels if crowded
      const stride = Math.max(1, Math.ceil(items.length / 16));
      if (idx % stride === 0) {
        const tx = margin.left + idx * step + step / 2;
        const ty = margin.top + plotH + 14;
        const lbl = createSvgEl("text", {
          x: tx,
          y: ty,
          "text-anchor": "end",
          transform: `rotate(-32 ${tx} ${ty})`,
          class: "svg-label"
        });
        lbl.textContent = truncateLabel(d.label, 14);
        svg.appendChild(lbl);
      }
    });

    container.innerHTML = "";
    container.appendChild(svg);
  }

  /**
   * Interactive SVG Scatter Plot with Log/Linear scale and color legend.
   * points: [{ x, y, colorKey, sizeVal, ... }]
   */
  function renderScatterPlot(container, points, opts = {}) {
    hideTooltip();
    if (!points || !points.length) return renderEmpty(container);

    const width = Math.max(container.clientWidth || 540, 360);
    const height = Math.max(container.clientHeight || 340, 280);
    const margin = { top: 24, right: 20, bottom: 44, left: 66 };
    const plotW = width - margin.left - margin.right;
    const plotH = height - margin.top - margin.bottom;
    const isLog = opts.scale === "log";

    const tx = (v) => (isLog ? Math.log10(Math.max(1, v + 1)) : v);
    const ty = (v) => (isLog ? Math.log10(Math.max(1, v + 1)) : v);

    const xs = points.map((p) => tx(Number(p.x) || 0));
    const ys = points.map((p) => ty(Number(p.y) || 0));
    let xMin = Math.min(...xs);
    let xMax = Math.max(...xs);
    let yMin = Math.min(...ys);
    let yMax = Math.max(...ys);
    if (xMin === xMax) { xMin -= 1; xMax += 1; }
    if (yMin === yMax) { yMin -= 1; yMax += 1; }

    const sx = (v) => margin.left + ((tx(v) - xMin) / (xMax - xMin)) * plotW;
    const sy = (v) => margin.top + plotH - ((ty(v) - yMin) / (yMax - yMin)) * plotH;

    const svg = createSvgEl("svg", {
      width: "100%",
      height,
      viewBox: `0 0 ${width} ${height}`,
      xmlns: "http://www.w3.org/2000/svg"
    });

    // Grid & axes
    for (let i = 0; i <= 4; i++) {
      const f = i / 4;
      const gy = margin.top + plotH - f * plotH;
      const yRaw = yMin + f * (yMax - yMin);
      const yLabelVal = isLog ? Math.max(0, Math.pow(10, yRaw) - 1) : yRaw;
      svg.appendChild(createSvgEl("line", { x1: margin.left, y1: gy, x2: width - margin.right, y2: gy, class: "svg-grid-line" }));
      const yt = createSvgEl("text", { x: margin.left - 8, y: gy + 4, "text-anchor": "end", class: "svg-label" });
      yt.textContent = formatCompact(yLabelVal);
      svg.appendChild(yt);

      const gx = margin.left + f * plotW;
      const xRaw = xMin + f * (xMax - xMin);
      const xLabelVal = isLog ? Math.max(0, Math.pow(10, xRaw) - 1) : xRaw;
      svg.appendChild(createSvgEl("line", { x1: gx, y1: margin.top, x2: gx, y2: margin.top + plotH, class: "svg-grid-line" }));
      const xt = createSvgEl("text", { x: gx, y: margin.top + plotH + 16, "text-anchor": "middle", class: "svg-label" });
      xt.textContent = formatCompact(xLabelVal);
      svg.appendChild(xt);
    }

    // Axis titles
    if (opts.xLabel) {
      const xl = createSvgEl("text", { x: margin.left + plotW / 2, y: height - 6, "text-anchor": "middle", class: "svg-label" });
      xl.textContent = opts.xLabel + (isLog ? " (log10)" : "");
      svg.appendChild(xl);
    }
    if (opts.yLabel) {
      const yl = createSvgEl("text", {
        x: 14,
        y: margin.top + plotH / 2,
        "text-anchor": "middle",
        transform: `rotate(-90 14 ${margin.top + plotH / 2})`,
        class: "svg-label"
      });
      yl.textContent = opts.yLabel + (isLog ? " (log10)" : "");
      svg.appendChild(yl);
    }

    const colorMap = new Map();
    const maxSize = Math.max(1, ...points.map((p) => Number(p.sizeVal) || 1));

    // Draw smaller points first so larger/hotspots stay visible
    const sorted = [...points].sort((a, b) => (a.y || 0) - (b.y || 0));
    sorted.forEach((p) => {
      const cx = sx(Number(p.x) || 0);
      const cy = sy(Number(p.y) || 0);
      const col = colorForKey(p.colorKey || "default", colorMap);
      const r = opts.sizeVal ? (3 + 5 * Math.sqrt((Number(p.sizeVal) || 1) / maxSize)) : 4.2;

      const circle = createSvgEl("circle", {
        cx,
        cy,
        r: r.toFixed(1),
        fill: col,
        "fill-opacity": "0.78",
        stroke: "#0b101b",
        "stroke-width": "0.8",
        style: "cursor:pointer"
      });
      circle.addEventListener("mousemove", (evt) => {
        if (opts.tooltipHtml) showTooltip(evt, opts.tooltipHtml(p));
      });
      circle.addEventListener("mouseleave", hideTooltip);
      if (opts.onClick) circle.addEventListener("click", () => opts.onClick(p));
      svg.appendChild(circle);
    });

    // Top compact legend (max 6 entries)
    const entries = [...colorMap.entries()].slice(0, 6);
    if (entries.length > 1) {
      let lx = margin.left;
      entries.forEach(([key, col]) => {
        const dot = createSvgEl("circle", { cx: lx + 4, cy: 11, r: 4, fill: col });
        const txt = createSvgEl("text", { x: lx + 12, y: 14, class: "svg-label" });
        const short = truncateLabel(key, 16);
        txt.textContent = short;
        svg.append(dot, txt);
        lx += Math.min(130, 22 + short.length * 6.5);
      });
    }

    container.innerHTML = "";
    container.appendChild(svg);
  }

  /**
   * Model Sequence Execution Timeline (seq 0..N).
   * steps: [{ seq, kernel, weighted_cycles, weighted_sol_gap, ... }]
   */
  function renderSeqTimeline(container, steps, opts = {}) {
    hideTooltip();
    if (!steps || !steps.length) return renderEmpty(container, "Select a model to view its execution sequence");

    const width = Math.max(container.clientWidth || 900, 500);
    const height = Math.max(container.clientHeight || 260, 220);
    const margin = { top: 26, right: 18, bottom: 38, left: 66 };
    const plotW = width - margin.left - margin.right;
    const plotH = height - margin.top - margin.bottom;
    const isLog = opts.scale === "log";

    const valFn = (s) => {
      const v = Math.max(0, Number(s.weighted_cycles) || 0);
      return isLog ? Math.log10(Math.max(1, v + 1)) : v;
    };
    const maxVal = Math.max(1e-9, ...steps.map(valFn));

    const svg = createSvgEl("svg", {
      width: "100%",
      height,
      viewBox: `0 0 ${width} ${height}`,
      xmlns: "http://www.w3.org/2000/svg"
    });

    for (let i = 0; i <= 4; i++) {
      const f = i / 4;
      const y = margin.top + plotH - f * plotH;
      const raw = isLog ? Math.max(0, Math.pow(10, f * maxVal) - 1) : f * maxVal;
      svg.appendChild(createSvgEl("line", { x1: margin.left, y1: y, x2: width - margin.right, y2: y, class: "svg-grid-line" }));
      const lbl = createSvgEl("text", { x: margin.left - 8, y: y + 4, "text-anchor": "end", class: "svg-label" });
      lbl.textContent = formatCompact(raw);
      svg.appendChild(lbl);
    }

    const familyMap = new Map();
    const barSlot = plotW / steps.length;
    const barW = Math.max(1.2, barSlot * 0.85);

    steps.forEach((s, idx) => {
      const family = String(s.kernel || "").split("__")[0] || "op";
      const col = colorForKey(family, familyMap);
      const h = Math.max(1.5, (valFn(s) / maxVal) * plotH);
      const x = margin.left + idx * barSlot;
      const y = margin.top + plotH - h;

      const hasHighGap = s.weighted_sol_gap && s.weighted_cycles > 0 && (s.weighted_sol_gap / s.weighted_cycles) > 0.5;
      const bar = createSvgEl("rect", {
        x,
        y,
        width: barW,
        height: h,
        fill: col,
        stroke: hasHighGap ? "#f59e0b" : "none",
        "stroke-width": hasHighGap ? "1" : "0",
        style: "cursor:pointer"
      });
      bar.addEventListener("mousemove", (evt) => {
        if (opts.tooltipHtml) showTooltip(evt, opts.tooltipHtml(s));
      });
      bar.addEventListener("mouseleave", hideTooltip);
      if (opts.onClick) bar.addEventListener("click", () => opts.onClick(s));
      svg.appendChild(bar);
    });

    // X-axis seq ticks
    const tickCount = Math.min(8, steps.length);
    for (let i = 0; i < tickCount; i++) {
      const idx = Math.min(steps.length - 1, Math.round((i / Math.max(1, tickCount - 1)) * (steps.length - 1)));
      const x = margin.left + idx * barSlot + barW / 2;
      const lbl = createSvgEl("text", { x, y: margin.top + plotH + 16, "text-anchor": "middle", class: "svg-label" });
      lbl.textContent = `seq ${steps[idx].seq}`;
      svg.appendChild(lbl);
    }

    // Top legend for top 6 kernel families
    let lx = margin.left;
    [...familyMap.entries()].slice(0, 6).forEach(([fam, col]) => {
      const r = createSvgEl("rect", { x: lx, y: 6, width: 9, height: 9, rx: 2, fill: col });
      const t = createSvgEl("text", { x: lx + 13, y: 14, class: "svg-label" });
      t.textContent = fam;
      svg.append(r, t);
      lx += 24 + fam.length * 6.8;
    });

    container.innerHTML = "";
    container.appendChild(svg);
  }

  /**
   * HiDPI Canvas renderer for plotting ALL matching kernel calls (zero sampling).
   * chartData: { kernels: string[], points: [[call_id, kidx, ver, stCode, cycles, sol_gap, plan_id, seq, models_count], ...] }
   */
  function renderAllCallsChart(container, chartData, opts = {}) {
    hideTooltip();
    const pts = chartData && chartData.points ? chartData.points : [];
    const kernels = chartData && chartData.kernels ? chartData.kernels : [];
    if (!pts.length) return renderEmpty(container, "No kernel calls match the current filters");

    const view = opts.view || "pareto";
    const scale = opts.scale || "log";
    const colorBy = opts.colorBy || "state";
    const isLog = scale === "log";

    const css = getComputedStyle(document.documentElement);
    const textCol = css.getPropertyValue("--text").trim() || "#e6edf7";
    const mutedCol = css.getPropertyValue("--text-muted").trim() || "#8fa3c4";
    const borderCol = css.getPropertyValue("--border").trim() || "#25334d";
    const accentCol = css.getPropertyValue("--accent").trim() || "#38bdf8";
    const tealCol = css.getPropertyValue("--teal").trim() || "#2dd4bf";
    const violetCol = css.getPropertyValue("--violet").trim() || "#a78bfa";
    const amberCol = css.getPropertyValue("--amber").trim() || "#f59e0b";

    const STATE_NAMES = ["active", "complete", "active + complete"];
    const STATE_COLORS = [tealCol, violetCol, amberCol];

    const width = Math.max(container.clientWidth || 760, 400);
    const height = Math.max(container.clientHeight || 310, 260);
    const dpr = Math.min(window.devicePixelRatio || 1, 2);

    container.innerHTML = "";
    const canvas = document.createElement("canvas");
    canvas.className = "calls-chart-canvas";
    canvas.style.width = "100%";
    canvas.style.height = height + "px";
    canvas.width = Math.round(width * dpr);
    canvas.height = Math.round(height * dpr);
    container.appendChild(canvas);

    const ctx = canvas.getContext("2d");
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const familyOf = (kidx) => {
      const k = kernels[kidx] || "";
      return k.split("__")[0] || k || "op";
    };

    const famTotals = new Map();
    for (const p of pts) {
      const fam = familyOf(p[1]);
      famTotals.set(fam, (famTotals.get(fam) || 0) + (p[4] || 0));
    }
    const topFamilies = [...famTotals.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 12)
      .map((e) => e[0]);
    const famColorMap = new Map();
    topFamilies.forEach((f, i) => famColorMap.set(f, PALETTE[i % PALETTE.length]));

    const colorForPoint = (p) => {
      if (colorBy === "family") {
        return famColorMap.get(familyOf(p[1])) || "#64748b";
      }
      return STATE_COLORS[p[3]] || accentCol;
    };

    const toPtObj = (p, rankIdx, cumPct) => ({
      rank: rankIdx !== undefined ? rankIdx + 1 : null,
      call_id: p[0],
      kernel: kernels[p[1]] || "",
      family: familyOf(p[1]),
      version: p[2],
      state: STATE_NAMES[p[3]] || "active",
      cycles: p[4],
      sol_gap: p[5],
      plan_id: p[6],
      seq: p[7],
      models_count: p[8],
      cumPct
    });

    const tooltipForPt = (o) => {
      const solEff = (o.sol_gap !== null && o.sol_gap !== undefined && o.cycles > 0)
        ? Math.max(0, ((o.cycles - o.sol_gap) / o.cycles) * 100)
        : null;
      return `
        <div class="tt-title">${o.rank ? `#${o.rank} · ` : ""}${o.kernel} (v${o.version})</div>
        <div class="tt-row"><span class="tt-k">Call ID</span><span class="tt-v">${o.call_id}</span></div>
        <div class="tt-row"><span class="tt-k">Call Cycles</span><span class="tt-v">${formatExact(o.cycles)}</span></div>
        <div class="tt-row"><span class="tt-k">SOL Gap</span><span class="tt-v">${o.sol_gap === null ? "null" : formatExact(o.sol_gap)}</span></div>
        ${solEff !== null ? `<div class="tt-row"><span class="tt-k">SOL Efficiency</span><span class="tt-v">${solEff.toFixed(1)}%</span></div>` : ""}
        <div class="tt-row"><span class="tt-k">State / Models</span><span class="tt-v">${o.state} · ${o.models_count}</span></div>
        ${o.cumPct !== undefined && o.cumPct !== null ? `<div class="tt-row"><span class="tt-k">Cumulative Share</span><span class="tt-v">${o.cumPct.toFixed(1)}%</span></div>` : ""}
      `;
    };

    function getLogDecades(loExp, hiExp) {
      const span = Math.max(1, hiExp - loExp);
      const step = span > 8 ? 2 : 1;
      const exps = [];
      for (let e = Math.ceil(loExp); e <= Math.floor(hiExp); e += step) {
        exps.push(e);
      }
      return exps;
    }

    let screenNodes = [];
    let paretoMeta = null;
    let dragRect = null;

    function drawLegend(items, xStart, yPos) {
      ctx.font = "11px JetBrains Mono, monospace";
      ctx.textBaseline = "middle";
      let lx = xStart;
      for (const [label, col] of items) {
        const w = 18 + ctx.measureText(label).width + 12;
        if (lx + w > width - 16) break;
        ctx.fillStyle = col;
        ctx.beginPath();
        ctx.arc(lx + 4, yPos, 4, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = mutedCol;
        ctx.textAlign = "left";
        ctx.fillText(label, lx + 12, yPos);
        lx += w;
      }
    }

    function drawFrame(hoverIdx = -1, hoverNode = null) {
      ctx.clearRect(0, 0, width, height);

      if (view === "pareto") {
        const margin = { top: 26, right: 54, bottom: 38, left: 64 };
        const plotW = Math.max(80, width - margin.left - margin.right);
        const plotH = Math.max(80, height - margin.top - margin.bottom);

        let totalSum = 0;
        for (const p of pts) totalSum += Number(p[4]) || 0;
        totalSum = Math.max(1, totalSum);
        const cumPcts = new Float64Array(pts.length);
        let run = 0;
        for (let i = 0; i < pts.length; i++) {
          run += Number(pts[i][4]) || 0;
          cumPcts[i] = (run / totalSum) * 100;
        }

        const start = opts.zoomRange ? Math.max(0, Math.min(pts.length - 1, opts.zoomRange[0])) : 0;
        const end = opts.zoomRange ? Math.max(start + 1, Math.min(pts.length - 1, opts.zoomRange[1])) : pts.length - 1;
        const sliceLen = Math.max(1, end - start + 1);

        let yMaxVal = 1;
        let yMinVal = pts[end][4] || 1;
        for (let i = start; i <= end; i++) {
          if (pts[i][4] > yMaxVal) yMaxVal = pts[i][4];
          if (pts[i][4] < yMinVal) yMinVal = pts[i][4];
        }
        const yTrans = (v) => (isLog ? Math.log10(Math.max(1, v)) : v);
        const yLo = isLog ? Math.max(0, Math.floor(Math.log10(Math.max(1, yMinVal)))) : 0;
        const yHi = isLog ? Math.max(yLo + 1, Math.ceil(Math.log10(Math.max(10, yMaxVal)))) : Math.max(1, yMaxVal);
        const yToPx = (v) => margin.top + plotH - ((yTrans(v) - yLo) / Math.max(1e-9, yHi - yLo)) * plotH;
        const idxToPx = (relIdx) => margin.left + (sliceLen === 1 ? plotW / 2 : (relIdx / (sliceLen - 1)) * plotW);

        ctx.font = "11px JetBrains Mono, monospace";
        ctx.lineWidth = 1;
        if (isLog) {
          for (const exp of getLogDecades(yLo, yHi)) {
            const rawVal = Math.pow(10, exp);
            const gy = yToPx(rawVal);
            ctx.strokeStyle = borderCol;
            ctx.setLineDash([2, 3]);
            ctx.beginPath();
            ctx.moveTo(margin.left, gy);
            ctx.lineTo(margin.left + plotW, gy);
            ctx.stroke();
            ctx.fillStyle = mutedCol;
            ctx.textAlign = "right";
            ctx.textBaseline = "middle";
            ctx.fillText(formatCompact(rawVal), margin.left - 8, gy);
          }
          for (let i = 0; i <= 4; i++) {
            const f = i / 4;
            const gy = margin.top + plotH - f * plotH;
            ctx.textAlign = "left";
            ctx.textBaseline = "middle";
            ctx.fillStyle = accentCol;
            ctx.fillText(Math.round(f * 100) + "%", margin.left + plotW + 8, gy);
          }
        } else {
          for (let i = 0; i <= 4; i++) {
            const f = i / 4;
            const gy = margin.top + plotH - f * plotH;
            ctx.strokeStyle = borderCol;
            ctx.setLineDash([2, 3]);
            ctx.beginPath();
            ctx.moveTo(margin.left, gy);
            ctx.lineTo(margin.left + plotW, gy);
            ctx.stroke();

            const rawVal = yLo + f * (yHi - yLo);
            ctx.fillStyle = mutedCol;
            ctx.textAlign = "right";
            ctx.textBaseline = "middle";
            ctx.fillText(formatCompact(rawVal), margin.left - 8, gy);

            ctx.textAlign = "left";
            ctx.fillStyle = accentCol;
            ctx.fillText(Math.round(f * 100) + "%", margin.left + plotW + 8, gy);
          }
        }
        ctx.setLineDash([]);

        const xTicks = Math.min(6, sliceLen);
        ctx.fillStyle = mutedCol;
        ctx.textAlign = "center";
        ctx.textBaseline = "top";
        for (let i = 0; i < xTicks; i++) {
          const rel = Math.round((i / Math.max(1, xTicks - 1)) * (sliceLen - 1));
          const gx = idxToPx(rel);
          ctx.fillText(`#${start + rel + 1}`, gx, margin.top + plotH + 8);
        }
        ctx.fillText(`Call Rank (1 = highest cycles · ${sliceLen.toLocaleString()} shown)`, margin.left + plotW / 2, margin.top + plotH + 22);

        const barW = Math.max(1, Math.min(8, (plotW / sliceLen) * 0.78));
        for (let rel = 0; rel < sliceLen; rel++) {
          const p = pts[start + rel];
          const gx = idxToPx(rel);
          const gy = yToPx(p[4]);
          ctx.fillStyle = colorForPoint(p);
          ctx.globalAlpha = sliceLen > 1200 ? 0.8 : 0.88;
          ctx.fillRect(gx - barW / 2, gy, barW, Math.max(1.5, margin.top + plotH - gy));
        }
        ctx.globalAlpha = 1;

        ctx.strokeStyle = accentCol;
        ctx.lineWidth = 2;
        ctx.beginPath();
        for (let rel = 0; rel < sliceLen; rel++) {
          const gx = idxToPx(rel);
          const cy = margin.top + plotH - (cumPcts[start + rel] / 100) * plotH;
          if (rel === 0) ctx.moveTo(gx, cy);
          else ctx.lineTo(gx, cy);
        }
        ctx.stroke();

        if (start === 0 && end === pts.length - 1 && pts.length >= 20) {
          const markers = [
            { idx: Math.max(0, Math.floor(pts.length * 0.01) - 1), labelFn: (i) => `Top 1%: ${cumPcts[i].toFixed(0)}%` },
            { idx: Math.max(0, Math.floor(pts.length * 0.10) - 1), labelFn: (i) => `Top 10%: ${cumPcts[i].toFixed(0)}%` },
            { idx: Math.floor(pts.length * 0.50), labelFn: (i) => `P50: ${formatCompact(pts[i][4])}` }
          ];
          ctx.font = "10.5px JetBrains Mono, monospace";
          markers.forEach((m, mIdx) => {
            const mx = idxToPx(m.idx);
            ctx.strokeStyle = mutedCol;
            ctx.globalAlpha = 0.55;
            ctx.setLineDash([3, 3]);
            ctx.beginPath();
            ctx.moveTo(mx, margin.top + 14);
            ctx.lineTo(mx, margin.top + plotH);
            ctx.stroke();
            ctx.setLineDash([]);
            ctx.globalAlpha = 0.95;
            ctx.fillStyle = textCol;
            ctx.textAlign = mIdx === 0 ? "left" : "center";
            ctx.textBaseline = "top";
            ctx.fillText(m.labelFn(m.idx), mIdx === 0 ? mx + 4 : mx, margin.top + 6 + (mIdx === 1 ? 14 : 0));
          });
          ctx.globalAlpha = 1;
        }

        const legItems = colorBy === "family"
          ? [...famColorMap.entries()].slice(0, 6)
          : [["active", tealCol], ["complete", violetCol], ["both", amberCol], ["Cumulative %", accentCol]];
        drawLegend(legItems, margin.left, 11);

        if (dragRect) {
          const rx = Math.min(dragRect.x0, dragRect.x1);
          const rw = Math.abs(dragRect.x1 - dragRect.x0);
          ctx.fillStyle = "rgba(56, 189, 248, 0.18)";
          ctx.strokeStyle = accentCol;
          ctx.lineWidth = 1;
          ctx.fillRect(rx, margin.top, rw, plotH);
          ctx.strokeRect(rx, margin.top, rw, plotH);
        }

        if (hoverIdx >= 0 && hoverIdx < sliceLen) {
          const absIdx = start + hoverIdx;
          const p = pts[absIdx];
          const gx = idxToPx(hoverIdx);
          const gy = yToPx(p[4]);
          ctx.strokeStyle = textCol;
          ctx.lineWidth = 1;
          ctx.setLineDash([3, 3]);
          ctx.beginPath();
          ctx.moveTo(gx, margin.top);
          ctx.lineTo(gx, margin.top + plotH);
          ctx.stroke();
          ctx.setLineDash([]);

          ctx.fillStyle = colorForPoint(p);
          ctx.strokeStyle = textCol;
          ctx.lineWidth = 2;
          ctx.beginPath();
          ctx.arc(gx, gy, 5, 0, Math.PI * 2);
          ctx.fill();
          ctx.stroke();
        }

        paretoMeta = { margin, plotW, plotH, start, end, sliceLen, cumPcts };
        return;
      }

      if (view === "family") {
        const famRows = [...topFamilies];
        if (famTotals.size > topFamilies.length) famRows.push("other");
        const famSet = new Set(topFamilies);
        const famCounts = new Map();
        for (const p of pts) {
          const f = famSet.has(familyOf(p[1])) ? familyOf(p[1]) : "other";
          famCounts.set(f, (famCounts.get(f) || 0) + 1);
        }

        const margin = { top: 24, right: 24, bottom: 36, left: 148 };
        const plotW = Math.max(120, width - margin.left - margin.right);
        const plotH = Math.max(100, height - margin.top - margin.bottom);
        const rowH = plotH / famRows.length;

        let xMax = 1;
        let xMin = pts[0][4] || 1;
        for (const p of pts) {
          if (p[4] > xMax) xMax = p[4];
          if (p[4] < xMin) xMin = p[4];
        }
        const xTrans = (v) => (isLog ? Math.log10(Math.max(1, v)) : v);
        const xLo = isLog ? Math.max(0, Math.floor(Math.log10(Math.max(1, xMin)))) : 0;
        const xHi = isLog ? Math.max(xLo + 1, Math.ceil(Math.log10(Math.max(10, xMax)))) : Math.max(1, xMax);
        const xToPx = (v) => margin.left + ((xTrans(v) - xLo) / Math.max(1e-9, xHi - xLo)) * plotW;

        ctx.font = "11px JetBrains Mono, monospace";
        if (isLog) {
          for (const exp of getLogDecades(xLo, xHi)) {
            const rawVal = Math.pow(10, exp);
            const gx = xToPx(rawVal);
            ctx.strokeStyle = borderCol;
            ctx.setLineDash([2, 3]);
            ctx.beginPath();
            ctx.moveTo(gx, margin.top);
            ctx.lineTo(gx, margin.top + plotH);
            ctx.stroke();
            ctx.fillStyle = mutedCol;
            ctx.textAlign = "center";
            ctx.textBaseline = "top";
            ctx.fillText(formatCompact(rawVal), gx, margin.top + plotH + 7);
          }
        } else {
          for (let i = 0; i <= 4; i++) {
            const f = i / 4;
            const gx = margin.left + f * plotW;
            ctx.strokeStyle = borderCol;
            ctx.setLineDash([2, 3]);
            ctx.beginPath();
            ctx.moveTo(gx, margin.top);
            ctx.lineTo(gx, margin.top + plotH);
            ctx.stroke();

            const rawVal = xLo + f * (xHi - xLo);
            ctx.fillStyle = mutedCol;
            ctx.textAlign = "center";
            ctx.textBaseline = "top";
            ctx.fillText(formatCompact(rawVal), gx, margin.top + plotH + 7);
          }
        }
        ctx.setLineDash([]);
        ctx.fillStyle = mutedCol;
        ctx.textAlign = "center";
        ctx.fillText(`Call Cycles (${isLog ? "log10" : "linear"})`, margin.left + plotW / 2, margin.top + plotH + 22);

        const rowIndexMap = new Map(famRows.map((f, i) => [f, i]));
        famRows.forEach((f, i) => {
          const cy = margin.top + (i + 0.5) * rowH;
          ctx.strokeStyle = borderCol;
          ctx.globalAlpha = 0.35;
          ctx.beginPath();
          ctx.moveTo(margin.left, margin.top + (i + 1) * rowH);
          ctx.lineTo(margin.left + plotW, margin.top + (i + 1) * rowH);
          ctx.stroke();
          ctx.globalAlpha = 1;

          ctx.fillStyle = mutedCol;
          ctx.textAlign = "right";
          ctx.textBaseline = "middle";
          ctx.fillText(`${truncateLabel(f, 12)} (${famCounts.get(f) || 0})`, margin.left - 8, cy);
        });

        screenNodes = [];
        for (let i = 0; i < pts.length; i++) {
          const p = pts[i];
          const fam = famSet.has(familyOf(p[1])) ? familyOf(p[1]) : "other";
          const rIdx = rowIndexMap.get(fam);
          const seed = ((p[0] * 2654435761 + p[7] * 40503) >>> 0) % 1000;
          const jitter = ((seed / 1000) - 0.5) * (rowH * 0.68);
          const cx = xToPx(p[4]);
          const cy = margin.top + (rIdx + 0.5) * rowH + jitter;

          ctx.fillStyle = colorForPoint(p);
          ctx.globalAlpha = 0.72;
          ctx.beginPath();
          ctx.arc(cx, cy, 2.7, 0, Math.PI * 2);
          ctx.fill();
          screenNodes.push({ x: cx, y: cy, p, idx: i });
        }
        ctx.globalAlpha = 1;

        const legItems = colorBy === "family"
          ? [...famColorMap.entries()].slice(0, 6)
          : [["active", tealCol], ["complete", violetCol], ["active + complete", amberCol]];
        drawLegend(legItems, margin.left, 10);

        if (hoverNode) {
          ctx.fillStyle = colorForPoint(hoverNode.p);
          ctx.strokeStyle = textCol;
          ctx.lineWidth = 2;
          ctx.beginPath();
          ctx.arc(hoverNode.x, hoverNode.y, 5.5, 0, Math.PI * 2);
          ctx.fill();
          ctx.stroke();
        }
        return;
      }

      const margin = { top: 24, right: 24, bottom: 38, left: 64 };
      const plotW = Math.max(120, width - margin.left - margin.right);
      const plotH = Math.max(100, height - margin.top - margin.bottom);
      const validPts = pts.filter((p) => p[5] !== null && p[5] !== undefined);
      if (!validPts.length) {
        ctx.fillStyle = mutedCol;
        ctx.font = "13px sans-serif";
        ctx.textAlign = "center";
        ctx.fillText("No calls with non-null SOL gap in current filter", width / 2, height / 2);
        return;
      }

      let xMax = 1, yMax = 1;
      for (const p of validPts) {
        if (p[4] > xMax) xMax = p[4];
        if (p[5] > yMax) yMax = p[5];
      }
      const tVal = (v) => (isLog ? Math.log10(Math.max(1, v + 1)) : v);
      const xLo = 0, yLo = 0;
      const xHi = isLog ? Math.max(1, Math.ceil(Math.log10(xMax + 1))) : Math.max(1, xMax);
      const yHi = isLog ? Math.max(1, Math.ceil(Math.log10(yMax + 1))) : Math.max(1, yMax);
      const xToPx = (v) => margin.left + ((tVal(v) - xLo) / Math.max(1e-9, xHi - xLo)) * plotW;
      const yToPx = (v) => margin.top + plotH - ((tVal(v) - yLo) / Math.max(1e-9, yHi - yLo)) * plotH;

      ctx.font = "11px JetBrains Mono, monospace";
      if (isLog) {
        for (const exp of getLogDecades(yLo, yHi)) {
          const rawVal = Math.pow(10, exp);
          const gy = yToPx(rawVal);
          ctx.strokeStyle = borderCol;
          ctx.setLineDash([2, 3]);
          ctx.beginPath();
          ctx.moveTo(margin.left, gy);
          ctx.lineTo(margin.left + plotW, gy);
          ctx.stroke();
          ctx.fillStyle = mutedCol;
          ctx.textAlign = "right";
          ctx.textBaseline = "middle";
          ctx.fillText(formatCompact(rawVal), margin.left - 8, gy);
        }
        for (const exp of getLogDecades(xLo, xHi)) {
          const rawVal = Math.pow(10, exp);
          const gx = xToPx(rawVal);
          ctx.strokeStyle = borderCol;
          ctx.setLineDash([2, 3]);
          ctx.beginPath();
          ctx.moveTo(gx, margin.top);
          ctx.lineTo(gx, margin.top + plotH);
          ctx.stroke();
          ctx.fillStyle = mutedCol;
          ctx.textAlign = "center";
          ctx.textBaseline = "top";
          ctx.fillText(formatCompact(rawVal), gx, margin.top + plotH + 7);
        }
      } else {
        for (let i = 0; i <= 4; i++) {
          const f = i / 4;
          const gy = margin.top + plotH - f * plotH;
          const gx = margin.left + f * plotW;
          ctx.strokeStyle = borderCol;
          ctx.setLineDash([2, 3]);
          ctx.beginPath();
          ctx.moveTo(margin.left, gy);
          ctx.lineTo(margin.left + plotW, gy);
          ctx.moveTo(gx, margin.top);
          ctx.lineTo(gx, margin.top + plotH);
          ctx.stroke();

          const yRaw = f * yHi;
          const xRaw = f * xHi;
          ctx.fillStyle = mutedCol;
          ctx.textAlign = "right";
          ctx.textBaseline = "middle";
          ctx.fillText(formatCompact(yRaw), margin.left - 8, gy);
          ctx.textAlign = "center";
          ctx.textBaseline = "top";
          ctx.fillText(formatCompact(xRaw), gx, margin.top + plotH + 7);
        }
      }
      ctx.setLineDash([]);
      ctx.fillStyle = mutedCol;
      ctx.textAlign = "center";
      ctx.fillText(`Call Cycles (${isLog ? "log10" : "linear"})`, margin.left + plotW / 2, margin.top + plotH + 22);

      const diagMax = Math.min(xMax, yMax);
      ctx.strokeStyle = amberCol;
      ctx.globalAlpha = 0.45;
      ctx.setLineDash([5, 4]);
      ctx.beginPath();
      ctx.moveTo(xToPx(0), yToPx(0));
      ctx.lineTo(xToPx(diagMax), yToPx(diagMax));
      ctx.stroke();
      ctx.fillStyle = amberCol;
      ctx.font = "10px JetBrains Mono, monospace";
      ctx.textAlign = "right";
      ctx.fillText("100% gap (y=x)", xToPx(diagMax) - 4, yToPx(diagMax) + 10);

      const diag10Max = Math.min(xMax, yMax * 10);
      ctx.strokeStyle = tealCol;
      ctx.beginPath();
      ctx.moveTo(xToPx(0), yToPx(0));
      ctx.lineTo(xToPx(diag10Max), yToPx(diag10Max * 0.1));
      ctx.stroke();
      ctx.fillStyle = tealCol;
      ctx.fillText("10% gap (90% eff)", xToPx(diag10Max) - 4, yToPx(diag10Max * 0.1) + 10);
      ctx.setLineDash([]);
      ctx.globalAlpha = 1;

      screenNodes = [];
      for (let i = 0; i < validPts.length; i++) {
        const p = validPts[i];
        const cx = xToPx(p[4]);
        const cy = yToPx(p[5]);
        ctx.fillStyle = colorForPoint(p);
        ctx.globalAlpha = 0.72;
        ctx.beginPath();
        ctx.arc(cx, cy, 2.9, 0, Math.PI * 2);
        ctx.fill();
        screenNodes.push({ x: cx, y: cy, p, idx: i });
      }
      ctx.globalAlpha = 1;

      const legItems = colorBy === "family"
        ? [...famColorMap.entries()].slice(0, 6)
        : [["active", tealCol], ["complete", violetCol], ["active + complete", amberCol]];
      drawLegend(legItems, margin.left, 10);

      if (hoverNode) {
        ctx.fillStyle = colorForPoint(hoverNode.p);
        ctx.strokeStyle = textCol;
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.arc(hoverNode.x, hoverNode.y, 5.5, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    }

    drawFrame();

    function findNearestNode(mx, my) {
      let best = null;
      let bestDist = 14 * 14;
      for (const n of screenNodes) {
        const dx = n.x - mx;
        const dy = n.y - my;
        const d2 = dx * dx + dy * dy;
        if (d2 < bestDist) {
          bestDist = d2;
          best = n;
        }
      }
      return best;
    }

    let dragging = false;
    let dragStartX = 0;

    canvas.addEventListener("mousedown", (evt) => {
      if (view !== "pareto" || !paretoMeta) return;
      const rect = canvas.getBoundingClientRect();
      const mx = evt.clientX - rect.left;
      if (mx >= paretoMeta.margin.left && mx <= paretoMeta.margin.left + paretoMeta.plotW) {
        dragging = true;
        dragStartX = mx;
        dragRect = { x0: mx, x1: mx };
      }
    });

    canvas.addEventListener("mousemove", (evt) => {
      const rect = canvas.getBoundingClientRect();
      const mx = evt.clientX - rect.left;
      const my = evt.clientY - rect.top;

      if (view === "pareto" && paretoMeta) {
        if (dragging) {
          dragRect = {
            x0: dragStartX,
            x1: Math.max(paretoMeta.margin.left, Math.min(paretoMeta.margin.left + paretoMeta.plotW, mx))
          };
          drawFrame();
          return;
        }
        if (mx < paretoMeta.margin.left || mx > paretoMeta.margin.left + paretoMeta.plotW) {
          hideTooltip();
          drawFrame(-1);
          return;
        }
        const f = Math.max(0, Math.min(1, (mx - paretoMeta.margin.left) / paretoMeta.plotW));
        const relIdx = Math.min(paretoMeta.sliceLen - 1, Math.round(f * (paretoMeta.sliceLen - 1)));
        const absIdx = paretoMeta.start + relIdx;
        drawFrame(relIdx);
        showTooltip(evt, tooltipForPt(toPtObj(pts[absIdx], absIdx, paretoMeta.cumPcts[absIdx])));
        return;
      }

      const nearest = findNearestNode(mx, my);
      if (nearest) {
        canvas.style.cursor = "pointer";
        drawFrame(-1, nearest);
        showTooltip(evt, tooltipForPt(toPtObj(nearest.p)));
      } else {
        canvas.style.cursor = "default";
        drawFrame(-1, null);
        hideTooltip();
      }
    });

    canvas.addEventListener("mouseup", (evt) => {
      const rect = canvas.getBoundingClientRect();
      const mx = evt.clientX - rect.left;
      const my = evt.clientY - rect.top;

      if (view === "pareto" && paretoMeta && dragging) {
        dragging = false;
        const x0 = Math.min(dragStartX, mx);
        const x1 = Math.max(dragStartX, mx);
        dragRect = null;
        if (x1 - x0 > 12 && opts.onZoom) {
          const f0 = Math.max(0, Math.min(1, (x0 - paretoMeta.margin.left) / paretoMeta.plotW));
          const f1 = Math.max(0, Math.min(1, (x1 - paretoMeta.margin.left) / paretoMeta.plotW));
          const s = paretoMeta.start + Math.floor(f0 * (paretoMeta.sliceLen - 1));
          const e = paretoMeta.start + Math.ceil(f1 * (paretoMeta.sliceLen - 1));
          if (e > s) opts.onZoom([s, e]);
          return;
        }
        drawFrame();
        if (Math.abs(mx - dragStartX) <= 5 && opts.onClick) {
          const f = Math.max(0, Math.min(1, (mx - paretoMeta.margin.left) / paretoMeta.plotW));
          const relIdx = Math.min(paretoMeta.sliceLen - 1, Math.round(f * (paretoMeta.sliceLen - 1)));
          const absIdx = paretoMeta.start + relIdx;
          opts.onClick(toPtObj(pts[absIdx], absIdx, paretoMeta.cumPcts[absIdx]));
        }
        return;
      }

      if (view !== "pareto" && opts.onClick) {
        const nearest = findNearestNode(mx, my);
        if (nearest) opts.onClick(toPtObj(nearest.p));
      }
    });

    canvas.addEventListener("mouseleave", () => {
      if (dragging) {
        dragging = false;
        dragRect = null;
      }
      hideTooltip();
      drawFrame(-1, null);
    });
  }

  global.Charts = {
    PALETTE,
    formatCompact,
    formatExact,
    truncateLabel,
    renderEmpty,
    renderStackedHorizontalBar,
    renderVerticalBar,
    renderScatterPlot,
    renderSeqTimeline,
    renderAllCallsChart
  };
})(window);
