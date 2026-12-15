/* Client-side SQLite WebAssembly (sql.js) adapter matching server.py API contracts */

(function (global) {
  const DEFAULT_DB_URL = "./data/active-kernel-calls-20261215-1027.sqlite";
  const READONLY_START_RE = /^\s*(?:SELECT|WITH|PRAGMA|EXPLAIN)\b/i;

  let SQL = null;
  let db = null;
  const state = {
    filename: "",
    original_path: "",
    size_bytes: 0,
    load_ms: 0,
    schema_objects: {},
    indexes: [],
    has_kernel_calls: false,
    info_rows: []
  };

  function quoteIdent(name) {
    return '"' + String(name).replace(/"/g, '""') + '"';
  }

  function serializeValue(val, truncateLen = null) {
    if (val === undefined || val === null) return null;
    if (val instanceof Uint8Array) return `<BLOB ${val.length} bytes>`;
    if (truncateLen && typeof val === "string" && val.length > truncateLen) {
      return val.slice(0, truncateLen) + "…";
    }
    return val;
  }

  function stripSqlCommentsAndStrings(sql) {
    let out = "";
    let i = 0;
    const n = sql.length;
    while (i < n) {
      const ch = sql[i];
      if (ch === "-" && i + 1 < n && sql[i + 1] === "-") {
        while (i < n && sql[i] !== "\n") i++;
        out += " ";
        continue;
      }
      if (ch === "/" && i + 1 < n && sql[i + 1] === "*") {
        i += 2;
        while (i + 1 < n && !(sql[i] === "*" && sql[i + 1] === "/")) i++;
        i += 2;
        out += " ";
        continue;
      }
      if (ch === "'" || ch === '"' || ch === "`") {
        const q = ch;
        i++;
        while (i < n) {
          if (sql[i] === q) {
            if (i + 1 < n && sql[i + 1] === q) {
              i += 2;
              continue;
            }
            i++;
            break;
          }
          i++;
        }
        out += "''";
        continue;
      }
      out += ch;
      i++;
    }
    return out;
  }

  function validateReadonlySql(sql) {
    if (!sql || !sql.trim()) return [false, "Query cannot be empty."];
    let stripped = stripSqlCommentsAndStrings(sql).trim();
    if (!stripped) return [false, "Query contains only comments."];
    if (stripped.endsWith(";")) stripped = stripped.slice(0, -1).trim();
    if (stripped.includes(";")) return [false, "Multiple SQL statements are not allowed."];
    if (!READONLY_START_RE.test(stripped)) {
      return [false, "Only read-only SELECT, WITH, PRAGMA, or EXPLAIN queries are permitted."];
    }
    if (/^\s*PRAGMA\b/i.test(stripped) && stripped.includes("=")) {
      return [false, "Mutating PRAGMA statements are not allowed."];
    }
    return [true, stripped];
  }

  function queryRows(sql, params = []) {
    if (!db) throw new Error("No SQLite database is currently loaded.");
    const stmt = db.prepare(sql);
    try {
      if (params && params.length) stmt.bind(params);
      const rows = [];
      while (stmt.step()) {
        rows.push(stmt.getAsObject());
      }
      return rows;
    } finally {
      stmt.free();
    }
  }

  function queryOne(sql, params = []) {
    const rows = queryRows(sql, params);
    return rows.length ? rows[0] : null;
  }

  function queryScalar(sql, params = []) {
    if (!db) throw new Error("No SQLite database is currently loaded.");
    const stmt = db.prepare(sql);
    try {
      if (params && params.length) stmt.bind(params);
      if (stmt.step()) {
        const vals = stmt.get();
        return vals[0];
      }
      return null;
    } finally {
      stmt.free();
    }
  }

  function queryTable(sql, params = [], limit = 1000) {
    if (!db) throw new Error("No SQLite database is currently loaded.");
    const stmt = db.prepare(sql);
    try {
      if (params && params.length) stmt.bind(params);
      const columns = stmt.getColumnNames();
      const rows = [];
      let truncated = false;
      while (stmt.step()) {
        if (rows.length >= limit) {
          truncated = true;
          break;
        }
        rows.push(stmt.get().map((v) => serializeValue(v)));
      }
      return { columns, rows, truncated };
    } finally {
      stmt.free();
    }
  }

  function activateDatabase(bytes, filename, originalPath) {
    const t0 = performance.now();
    if (!SQL) throw new Error("sql.js WebAssembly is not initialized.");
    if (!(bytes instanceof Uint8Array) || bytes.length < 16) {
      throw new Error("Invalid SQLite database file.");
    }
    const header = String.fromCharCode(...bytes.slice(0, 15));
    if (header !== "SQLite format 3") {
      throw new Error("File is not a valid SQLite 3 database.");
    }

    const nextDb = new SQL.Database(bytes);
    const prevDb = db;
    db = nextDb;
    state.kernel_formulas = {};

    try {
      const masterRows = queryRows(
        "SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name"
      );
      const objects = {};
      const indexes = [];

      for (const row of masterRows) {
        if (row.type === "table" || row.type === "view") {
          const colsRaw = queryRows(`PRAGMA table_info(${quoteIdent(row.name)})`);
          const columns = colsRaw.map((c) => ({
            cid: c.cid,
            name: c.name,
            type: c.type || "TEXT",
            notnull: Boolean(c.notnull),
            pk: Boolean(c.pk)
          }));
          let cnt = null;
          try {
            cnt = queryScalar(`SELECT COUNT(*) FROM ${quoteIdent(row.name)}`);
          } catch (_) {
            cnt = null;
          }
          objects[row.name] = {
            name: row.name,
            type: row.type,
            sql: row.sql || "",
            row_count: cnt,
            columns
          };
        } else if (row.type === "index") {
          indexes.push({
            name: row.name,
            table: row.tbl_name,
            sql: row.sql || ""
          });
        }
      }

      let hasKc = false;
      if (objects.kernel_call) {
        let colSet = new Set(objects.kernel_call.columns.map((c) => c.name));
        if (!colSet.has("formula")) {
          // older snapshot: keep the queries working, the formula just stays empty (in memory only)
          try { db.run("ALTER TABLE kernel_call ADD COLUMN formula TEXT"); colSet.add("formula"); } catch (_) {}
        }
        if (objects.kernel && objects.kernel.columns.some((c) => c.name === "formula")) {
          for (const r of queryRows("SELECT kernel, formula FROM kernel")) state.kernel_formulas[r.kernel] = r.formula;
        }
        hasKc = ["model", "kernel", "cycles", "repeat", "sol_gap", "seq"].every((k) => colSet.has(k));
      }

      const infoRows = [];
      if (objects.info) {
        const infoCols = objects.info.columns.map((c) => c.name);
        if (infoCols.includes("key") && infoCols.includes("value")) {
          for (const r of queryRows("SELECT key, value FROM info")) {
            infoRows.push({ key: String(r.key), value: String(r.value) });
          }
        }
      }

      state.filename = filename;
      state.original_path = originalPath;
      state.size_bytes = bytes.length;
      state.load_ms = Math.round((performance.now() - t0) * 10) / 10;
      state.schema_objects = objects;
      state.indexes = indexes;
      state.has_kernel_calls = hasKc;
      state.info_rows = infoRows;

      if (prevDb) {
        try { prevDb.close(); } catch (_) {}
      }
      return getStatus();
    } catch (err) {
      db = prevDb;
      try { nextDb.close(); } catch (_) {}
      throw err;
    }
  }

  function getStatus() {
    const objs = Object.values(state.schema_objects);
    return {
      loaded: Boolean(db),
      filename: state.filename,
      original_path: state.original_path,
      size_bytes: state.size_bytes,
      load_ms: state.load_ms,
      copied_to_cache: true,
      has_kernel_calls: state.has_kernel_calls,
      info_rows: state.info_rows,
      table_count: objs.filter((o) => o.type === "table").length,
      view_count: objs.filter((o) => o.type === "view").length,
      index_count: state.indexes.length
    };
  }

  function getSchema() {
    const objs = Object.values(state.schema_objects);
    return {
      tables: objs.filter((o) => o.type === "table"),
      views: objs.filter((o) => o.type === "view"),
      indexes: [...state.indexes]
    };
  }

  function validateObject(name) {
    const obj = state.schema_objects[name];
    if (!obj) throw new Error(`Unknown table or view: ${name}`);
    return obj;
  }

  function validateColumn(obj, colName) {
    const col = obj.columns.find((c) => c.name === colName);
    if (!col) throw new Error(`Unknown column '${colName}' on '${obj.name}'`);
    return col;
  }

  function summarizeCallJson(rawCall) {
    if (!rawCall) return "";
    let parsed = null;
    try {
      parsed = JSON.parse(rawCall);
    } catch (_) {
      return "";
    }
    if (!parsed || typeof parsed !== "object") return "";

    const parts = [];
    if (Array.isArray(parsed.chain)) {
      for (const step of parsed.chain.slice(0, 3)) {
        if (!step || typeof step !== "object") continue;
        const op = String(step.op || "op");
        const params = step.params;
        if (params && typeof params === "object" && !Array.isArray(params)) {
          const kv = [];
          for (const k of Object.keys(params).sort()) {
            const v = params[k];
            if (typeof v === "number" || typeof v === "boolean" || typeof v === "string") {
              kv.push(`${k}=${v}`);
            } else if (Array.isArray(v) && v.length <= 4) {
              kv.push(`${k}=[${v.join(",")}]`);
            }
            if (kv.length >= 4) break;
          }
          parts.push(kv.length ? `${op}(${kv.join(", ")})` : op);
        } else {
          parts.push(op);
        }
      }
      if (parsed.chain.length > 3) parts.push(`+${parsed.chain.length - 3} more`);
    }

    let summary = parts.join(" → ");
    const shapes = parsed.shapes;
    if (!summary && shapes && typeof shapes === "object") {
      summary = Object.entries(shapes).slice(0, 2).map(([k, v]) => `${k}:${JSON.stringify(v)}`).join(", ");
    } else if (summary && shapes && typeof shapes === "object" && shapes.in0 && summary.length < 48) {
      summary += ` · in0=${JSON.stringify(shapes.in0)}`;
    }
    return summary;
  }

  function buildKcWhere(params) {
    const clauses = [];
    const args = [];
    for (const field of ["model_state", "variant", "check_era", "base_model"]) {
      const val = (params.get(field) || "").trim();
      if (val && val !== "__ALL__") {
        clauses.push(`${quoteIdent(field)} = ?`);
        args.push(val);
      }
    }
    const cat = (params.get("category") || "").trim();
    if (cat && cat !== "__ALL__") {
      if (cat === "__NULL__") {
        clauses.push("category IS NULL");
      } else {
        clauses.push("category = ?");
        args.push(cat);
      }
    }
    const search = (params.get("search") || "").trim();
    if (search) {
      const like = `%${search}%`;
      clauses.push("(model LIKE ? OR kernel LIKE ? OR COALESCE(category, '') LIKE ? OR COALESCE(formula, '') LIKE ?)");
      args.push(like, like, like, like);
    }
    return [clauses.length ? "WHERE " + clauses.join(" AND ") : "", args];
  }

  function normalizeStatesCsv(statesCsv) {
    if (!statesCsv) return "";
    const parts = new Set(String(statesCsv).split(",").map((p) => p.trim()).filter(Boolean));
    if (parts.has("active") && parts.has("complete")) return "active + complete";
    return [...parts].sort().join(", ");
  }

  function buildKcCallsWhere(params) {
    let scope = (params.get("scope") || "all").trim().toLowerCase();
    if (!["active", "all", "complete"].includes(scope)) scope = "all";

    const clauses = [];
    const args = [];
    if (scope === "active") clauses.push("model_state = 'active'");
    else if (scope === "complete") clauses.push("model_state = 'complete'");

    const model = (params.get("model") || "").trim();
    if (model && model !== "__ALL__") {
      clauses.push("model = ?");
      args.push(model);
    }

    const search = (params.get("search") || "").trim();
    if (search) {
      const like = `%${search}%`;
      clauses.push("(kernel LIKE ? OR model LIKE ? OR CAST(call_id AS TEXT) LIKE ? OR COALESCE(formula, '') LIKE ?)");
      args.push(like, like, like, like);
    }

    const minC = (params.get("min_cycles") || "").trim();
    if (minC !== "") {
      const n = Number(minC);
      if (!Number.isFinite(n)) throw new Error(`Invalid min_cycles: ${minC}`);
      clauses.push("cycles >= ?");
      args.push(Math.trunc(n));
    }

    const maxC = (params.get("max_cycles") || "").trim();
    if (maxC !== "") {
      const n = Number(maxC);
      if (!Number.isFinite(n)) throw new Error(`Invalid max_cycles: ${maxC}`);
      clauses.push("cycles <= ?");
      args.push(Math.trunc(n));
    }

    return [clauses.length ? "WHERE " + clauses.join(" AND ") : "", args, scope];
  }

  function handleTable(params) {
    const t0 = performance.now();
    const name = params.get("name") || "";
    if (!name) throw new Error("Missing required query parameter: name");
    const obj = validateObject(name);
    const cols = obj.columns;
    const colNames = cols.map((c) => c.name);

    const page = Math.max(1, parseInt(params.get("page") || "1", 10) || 1);
    const pageSize = Math.min(200, Math.max(1, parseInt(params.get("page_size") || "50", 10) || 50));
    const sortCol = params.get("sort_col") || "";
    const sortDir = (params.get("sort_dir") || "asc").toLowerCase();
    const search = (params.get("search") || "").trim();
    const filterCol = (params.get("filter_col") || "").trim();
    const filterVal = params.get("filter_val") || "";

    const whereParts = [];
    const args = [];
    if (filterCol) {
      validateColumn(obj, filterCol);
      if (filterVal === "__NULL__") {
        whereParts.push(`${quoteIdent(filterCol)} IS NULL`);
      } else {
        whereParts.push(`CAST(${quoteIdent(filterCol)} AS TEXT) = ?`);
        args.push(filterVal);
      }
    }
    if (search) {
      const like = `%${search}%`;
      whereParts.push("(" + colNames.map((c) => `CAST(${quoteIdent(c)} AS TEXT) LIKE ?`).join(" OR ") + ")");
      for (let i = 0; i < colNames.length; i++) args.push(like);
    }

    const whereSql = whereParts.length ? "WHERE " + whereParts.join(" AND ") : "";
    let orderSql = "";
    if (sortCol) {
      validateColumn(obj, sortCol);
      orderSql = `ORDER BY ${quoteIdent(sortCol)} ${sortDir === "desc" ? "DESC" : "ASC"}`;
    }
    const offset = (page - 1) * pageSize;
    const qTable = quoteIdent(name);

    const selectCols = colNames
      .map((c) =>
        c === "call"
          ? `CASE WHEN LENGTH(CAST(${quoteIdent(c)} AS TEXT)) > 260 THEN SUBSTR(CAST(${quoteIdent(c)} AS TEXT), 1, 260) || '…' ELSE ${quoteIdent(c)} END AS ${quoteIdent(c)}`
          : quoteIdent(c)
      )
      .join(", ");

    const total = Number(queryScalar(`SELECT COUNT(*) FROM ${qTable} ${whereSql}`, args) || 0);
    const sql = obj.type === "table"
      ? `SELECT rowid AS __rowid__, ${selectCols} FROM ${qTable} ${whereSql} ${orderSql} LIMIT ? OFFSET ?`
      : `SELECT ${selectCols} FROM ${qTable} ${whereSql} ${orderSql} LIMIT ? OFFSET ?`;

    const rawRows = queryRows(sql, [...args, pageSize, offset]);
    const rows = [];
    const rowids = [];
    const truncatedCells = [];

    for (const r of rawRows) {
      rowids.push(r.__rowid__ !== undefined ? r.__rowid__ : null);
      const outRow = [];
      const truncRow = [];
      for (const c of colNames) {
        let v = r[c];
        let isTrunc = false;
        if (typeof v === "string" && v.length > 260) {
          v = v.slice(0, 260) + "…";
          isTrunc = true;
        } else if (c === "call" && typeof v === "string" && v.endsWith("…")) {
          isTrunc = true;
        }
        outRow.push(serializeValue(v));
        truncRow.push(isTrunc);
      }
      rows.push(outRow);
      truncatedCells.push(truncRow);
    }

    return {
      name,
      type: obj.type,
      columns: cols,
      rows,
      rowids,
      truncated_cells: truncatedCells,
      total,
      page,
      page_size: pageSize,
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  function handleCell(params) {
    const table = params.get("table") || "";
    const col = params.get("col") || "";
    const rowid = params.get("rowid") || "";
    if (!table || !col || !rowid) throw new Error("Missing table, col, or rowid parameter.");
    const obj = validateObject(table);
    if (obj.type !== "table") throw new Error("Full cell lookup is only supported on tables.");
    validateColumn(obj, col);
    const rid = parseInt(rowid, 10);
    const row = queryOne(`SELECT ${quoteIdent(col)} AS val FROM ${quoteIdent(table)} WHERE rowid = ?`, [rid]);
    if (!row) throw new Error("Row not found.");
    const val = row.val;
    let parsedJson = null;
    if (typeof val === "string") {
      const s = val.trim();
      if (s.startsWith("{") || s.startsWith("[")) {
        try { parsedJson = JSON.parse(s); } catch (_) {}
      }
    }
    return {
      table,
      col,
      rowid: rid,
      value: serializeValue(val),
      parsed_json: parsedJson
    };
  }

  function handleAggregate(params) {
    const t0 = performance.now();
    const table = params.get("table") || "";
    const mode = (params.get("mode") || "group").toLowerCase();
    if (!table) throw new Error("Missing required parameter: table");
    const obj = validateObject(table);
    const qTable = quoteIdent(table);

    if (mode === "scatter") {
      const xCol = params.get("x") || "";
      const yCol = params.get("y") || "";
      const labelCol = params.get("label") || "";
      const colorCol = params.get("color") || "";
      const limit = Math.min(2000, Math.max(10, parseInt(params.get("limit") || "500", 10) || 500));
      validateColumn(obj, xCol);
      validateColumn(obj, yCol);
      const qx = quoteIdent(xCol);
      const qy = quoteIdent(yCol);
      const selParts = [`CAST(${qx} AS REAL) AS x`, `CAST(${qy} AS REAL) AS y`];
      if (labelCol) {
        validateColumn(obj, labelCol);
        selParts.push(`CAST(${quoteIdent(labelCol)} AS TEXT) AS label`);
      } else {
        selParts.push("'' AS label");
      }
      if (colorCol) {
        validateColumn(obj, colorCol);
        selParts.push(`COALESCE(CAST(${quoteIdent(colorCol)} AS TEXT), '(null)') AS color`);
      } else {
        selParts.push("'series' AS color");
      }

      const rows = queryRows(
        `SELECT ${selParts.join(", ")} FROM ${qTable} WHERE ${qx} IS NOT NULL AND ${qy} IS NOT NULL ORDER BY ABS(CAST(${qy} AS REAL)) DESC LIMIT ?`,
        [limit]
      );
      const points = rows
        .map((r) => ({ x: Number(r.x), y: Number(r.y), label: r.label, color: r.color }))
        .filter((p) => Number.isFinite(p.x) && Number.isFinite(p.y));
      return {
        mode: "scatter",
        points,
        elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
      };
    }

    if (mode === "histogram") {
      const col = params.get("col") || "";
      const bins = Math.min(60, Math.max(3, parseInt(params.get("bins") || "20", 10) || 20));
      validateColumn(obj, col);
      const qc = quoteIdent(col);
      const stats = queryOne(
        `SELECT MIN(CAST(${qc} AS REAL)) AS mn, MAX(CAST(${qc} AS REAL)) AS mx, COUNT(${qc}) AS cnt FROM ${qTable} WHERE ${qc} IS NOT NULL AND typeof(${qc}) IN ('integer', 'real')`
      );
      const mn = stats?.mn;
      const mx = stats?.mx;
      const cnt = Number(stats?.cnt || 0);
      if (cnt === 0 || mn === null || mx === null) {
        return { mode: "histogram", bins: [], count: 0 };
      }
      if (mn === mx) {
        return {
          mode: "histogram",
          bins: [{ start: mn, end: mx, count: cnt }],
          count: cnt,
          elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
        };
      }
      const width = (mx - mn) / bins;
      const rows = queryRows(
        `SELECT MIN(${bins - 1}, MAX(0, CAST((CAST(${qc} AS REAL) - ?) / ? AS INTEGER))) AS b, COUNT(*) AS c FROM ${qTable} WHERE ${qc} IS NOT NULL AND typeof(${qc}) IN ('integer', 'real') GROUP BY b ORDER BY b`,
        [mn, width]
      );
      const counts = new Map(rows.map((r) => [Number(r.b), Number(r.c)]));
      const outBins = [];
      for (let i = 0; i < bins; i++) {
        outBins.push({ start: mn + i * width, end: mn + (i + 1) * width, count: counts.get(i) || 0 });
      }
      return {
        mode: "histogram",
        bins: outBins,
        count: cnt,
        elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
      };
    }

    const groupBy = params.get("group_by") || "";
    const metric = params.get("metric") || "";
    const agg = (params.get("agg") || "COUNT").toUpperCase();
    const limit = Math.min(100, Math.max(1, parseInt(params.get("limit") || "25", 10) || 25));
    if (!["COUNT", "SUM", "AVG", "MIN", "MAX"].includes(agg)) {
      throw new Error("agg must be one of COUNT, SUM, AVG, MIN, MAX");
    }
    validateColumn(obj, groupBy);
    const qg = quoteIdent(groupBy);
    let expr;
    if (agg === "COUNT") {
      if (metric && metric !== "*") {
        validateColumn(obj, metric);
        expr = `COUNT(${quoteIdent(metric)})`;
      } else {
        expr = "COUNT(*)";
      }
    } else {
      if (!metric) throw new Error(`metric column is required for ${agg}`);
      validateColumn(obj, metric);
      expr = `${agg}(CAST(${quoteIdent(metric)} AS REAL))`;
    }

    const rows = queryRows(
      `SELECT COALESCE(CAST(${qg} AS TEXT), '(null)') AS label, ${expr} AS value, COUNT(*) AS row_count FROM ${qTable} GROUP BY ${qg} ORDER BY value DESC LIMIT ?`,
      [limit]
    );
    return {
      mode: "group",
      items: rows.map((r) => ({
        label: r.label,
        value: r.value !== null && r.value !== undefined ? Number(r.value) : 0,
        row_count: Number(r.row_count || 0)
      })),
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  function requireKc() {
    if (!state.has_kernel_calls) {
      throw new Error("Active database does not contain a compatible 'kernel_call' table.");
    }
  }

  function handleKcOverview(params) {
    requireKc();
    const t0 = performance.now();
    const [whereSql, args] = buildKcWhere(params);

    const facets = {
      model_state: queryRows("SELECT DISTINCT model_state AS v FROM kernel_call WHERE model_state IS NOT NULL ORDER BY model_state").map((r) => r.v),
      variant: queryRows("SELECT DISTINCT variant AS v FROM kernel_call WHERE variant IS NOT NULL ORDER BY variant").map((r) => r.v),
      category: queryRows("SELECT DISTINCT category AS v FROM kernel_call ORDER BY category IS NULL, category").map((r) => r.v === null ? "__NULL__" : r.v),
      check_era: queryRows("SELECT DISTINCT check_era AS v FROM kernel_call WHERE check_era IS NOT NULL ORDER BY check_era").map((r) => r.v),
      base_model: queryRows("SELECT DISTINCT base_model AS v FROM kernel_call WHERE base_model IS NOT NULL ORDER BY base_model").map((r) => r.v)
    };

    const kpiRow = queryOne(
      `SELECT
        COALESCE(SUM(cycles * repeat), 0) AS total_weighted_cycles,
        COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_weighted_sol_gap,
        COALESCE(SUM(CASE WHEN sol_gap IS NOT NULL THEN cycles * repeat ELSE 0 END), 0) AS sol_known_cycles,
        COUNT(*) AS call_rows,
        COUNT(DISTINCT model) AS plan_count,
        COUNT(DISTINCT base_model) AS base_model_count,
        COUNT(DISTINCT kernel) AS distinct_kernels,
        COUNT(DISTINCT kernel_version_id) AS distinct_kernel_versions,
        SUM(CASE WHEN check_era = 'board-only' THEN 1 ELSE 0 END) AS board_only_rows,
        SUM(CASE WHEN sol_gap IS NULL THEN 1 ELSE 0 END) AS null_sol_gap_rows
      FROM kernel_call ${whereSql}`,
      args
    );

    const totalWc = Number(kpiRow.total_weighted_cycles || 0);
    const totalGap = Number(kpiRow.total_weighted_sol_gap || 0);
    const solKnown = Number(kpiRow.sol_known_cycles || 0);
    const optimalKnown = Math.max(0, solKnown - totalGap);
    const callRows = Number(kpiRow.call_rows || 0);

    const kpis = {
      total_weighted_cycles: Math.round(totalWc),
      total_weighted_sol_gap: Math.round(totalGap * 10) / 10,
      sol_known_cycles: Math.round(solKnown),
      optimal_cycles: Math.round(optimalKnown * 10) / 10,
      efficiency_pct: solKnown > 0 ? Math.round((optimalKnown / solKnown) * 10000) / 100 : 0,
      call_rows: callRows,
      plan_count: Number(kpiRow.plan_count || 0),
      base_model_count: Number(kpiRow.base_model_count || 0),
      distinct_kernels: Number(kpiRow.distinct_kernels || 0),
      distinct_kernel_versions: Number(kpiRow.distinct_kernel_versions || 0),
      board_only_pct: callRows > 0 ? Math.round((Number(kpiRow.board_only_rows || 0) / callRows) * 10000) / 100 : 0,
      null_sol_gap_rows: Number(kpiRow.null_sol_gap_rows || 0)
    };

    const models = queryRows(
      `SELECT
        model,
        MAX(base_model) AS base_model,
        MAX(variant) AS variant,
        COALESCE(MAX(category), '(Uncategorized)') AS category,
        MAX(model_state) AS model_state,
        COUNT(*) AS calls,
        COALESCE(SUM(cycles * repeat), 0) AS total_cycles,
        COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_sol_gap,
        COALESCE(SUM(CASE WHEN sol_gap IS NOT NULL THEN cycles * repeat ELSE 0 END), 0) AS sol_known_cycles,
        COUNT(DISTINCT kernel) AS distinct_kernels,
        ROUND(AVG(program_words), 1) AS avg_program_words
      FROM kernel_call ${whereSql}
      GROUP BY model
      ORDER BY total_cycles DESC`,
      args
    ).map((r) => {
      const tc = Number(r.total_cycles || 0);
      const gap = Number(r.total_sol_gap || 0);
      const known = Number(r.sol_known_cycles || 0);
      const optKnown = Math.max(0, known - gap);
      return {
        model: r.model,
        base_model: r.base_model,
        variant: r.variant,
        category: r.category,
        model_state: r.model_state,
        calls: Number(r.calls),
        total_cycles: Math.round(tc),
        total_sol_gap: Math.round(gap * 10) / 10,
        optimal_cycles: Math.round(Math.max(0, tc - gap) * 10) / 10,
        efficiency_pct: known > 0 ? Math.round((optKnown / known) * 10000) / 100 : 0,
        distinct_kernels: Number(r.distinct_kernels),
        avg_program_words: Number(r.avg_program_words || 0)
      };
    });

    const categories = queryRows(
      `SELECT
        COALESCE(category, '(Uncategorized)') AS category,
        COUNT(DISTINCT model) AS models,
        COUNT(*) AS calls,
        COALESCE(SUM(cycles * repeat), 0) AS total_cycles,
        COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_sol_gap
      FROM kernel_call ${whereSql}
      GROUP BY COALESCE(category, '(Uncategorized)')
      ORDER BY total_cycles DESC`,
      args
    ).map((r) => ({
      category: r.category,
      models: Number(r.models),
      calls: Number(r.calls),
      total_cycles: Math.round(Number(r.total_cycles || 0)),
      total_sol_gap: Math.round(Number(r.total_sol_gap || 0) * 10) / 10
    }));

    const variants = queryRows(
      `SELECT
        COALESCE(variant, '(Unknown)') AS variant,
        COUNT(DISTINCT model) AS models,
        COUNT(*) AS calls,
        COALESCE(SUM(cycles * repeat), 0) AS total_cycles,
        COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_sol_gap
      FROM kernel_call ${whereSql}
      GROUP BY COALESCE(variant, '(Unknown)')
      ORDER BY total_cycles DESC`,
      args
    ).map((r) => ({
      variant: r.variant,
      models: Number(r.models),
      calls: Number(r.calls),
      total_cycles: Math.round(Number(r.total_cycles || 0)),
      total_sol_gap: Math.round(Number(r.total_sol_gap || 0) * 10) / 10
    }));

    const fetchKernels = (orderExpr) =>
      queryRows(
        `SELECT
          kernel,
          COUNT(*) AS calls,
          COUNT(DISTINCT model) AS models,
          COUNT(DISTINCT kernel_version_id) AS versions,
          COALESCE(SUM(cycles * repeat), 0) AS total_cycles,
          COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_sol_gap,
          ROUND(AVG(cycles), 1) AS avg_cycles,
          MAX(cycles) AS max_cycles,
          ROUND(AVG(program_words), 1) AS avg_program_words
        FROM kernel_call ${whereSql}
        GROUP BY kernel
        ORDER BY ${orderExpr} DESC
        LIMIT 40`,
        args
      ).map((r) => ({
        kernel: r.kernel,
        formula: state.kernel_formulas[r.kernel] || null,
        calls: Number(r.calls),
        models: Number(r.models),
        versions: Number(r.versions),
        total_cycles: Math.round(Number(r.total_cycles || 0)),
        total_sol_gap: Math.round(Number(r.total_sol_gap || 0) * 10) / 10,
        avg_cycles: Number(r.avg_cycles || 0),
        max_cycles: Number(r.max_cycles || 0),
        avg_program_words: Number(r.avg_program_words || 0)
      }));

    const scatter = queryRows(
      `SELECT
        plan_id, seq, call_id, model,
        COALESCE(category, '(Uncategorized)') AS category,
        kernel, version, cycles, repeat,
        (cycles * repeat) AS weighted_cycles,
        sol_gap, program_words, check_era
      FROM kernel_call ${whereSql}
      ORDER BY (cycles * repeat) DESC
      LIMIT 600`,
      args
    );

    return {
      kpis,
      facets,
      models,
      categories,
      variants,
      kernels: fetchKernels("total_cycles"),
      kernels_by_gap: fetchKernels("total_sol_gap"),
      kernels_by_calls: fetchKernels("calls"),
      kernels_by_words: fetchKernels("avg_program_words"),
      scatter,
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  function handleKcModel(params) {
    requireKc();
    const model = params.get("model") || "";
    if (!model) throw new Error("Missing required parameter: model");
    const t0 = performance.now();

    const stepRows = queryRows(
      `SELECT
        plan_id, seq, repeat, call_id, kernel, version, formula,
        cycles, (cycles * repeat) AS weighted_cycles,
        sol_gap,
        CASE WHEN sol_gap IS NOT NULL THEN sol_gap * repeat ELSE NULL END AS weighted_sol_gap,
        program_words, check_era, card_check_at,
        base_model, variant, category, model_state
      FROM kernel_call WHERE model = ? ORDER BY seq ASC`,
      [model]
    );
    if (!stepRows.length) throw new Error(`Model not found: ${model}`);

    const kernelRows = queryRows(
      `SELECT
        kernel, COUNT(*) AS calls, SUM(repeat) AS total_repeats,
        SUM(cycles * repeat) AS total_cycles,
        COALESCE(SUM(COALESCE(sol_gap, 0.0) * repeat), 0.0) AS total_sol_gap,
        ROUND(AVG(program_words), 1) AS avg_program_words
      FROM kernel_call WHERE model = ? GROUP BY kernel ORDER BY total_cycles DESC`,
      [model]
    );

    const first = stepRows[0];
    const totalWc = stepRows.reduce((acc, r) => acc + Number(r.weighted_cycles || 0), 0);
    const totalGap = stepRows.reduce((acc, r) => acc + Number(r.weighted_sol_gap || 0), 0);
    const knownWc = stepRows.reduce((acc, r) => acc + (r.sol_gap !== null ? Number(r.weighted_cycles || 0) : 0), 0);
    const eff = knownWc > 0 ? Math.round(((knownWc - totalGap) / knownWc) * 10000) / 100 : 0;

    return {
      summary: {
        model,
        plan_id: first.plan_id,
        base_model: first.base_model,
        variant: first.variant,
        category: first.category || "(Uncategorized)",
        model_state: first.model_state,
        calls: stepRows.length,
        total_weighted_cycles: totalWc,
        total_weighted_sol_gap: Math.round(totalGap * 10) / 10,
        efficiency_pct: eff,
        distinct_kernels: kernelRows.length
      },
      steps: stepRows.map((r) => ({
        plan_id: r.plan_id,
        seq: r.seq,
        repeat: r.repeat,
        call_id: r.call_id,
        kernel: r.kernel,
        version: r.version,
        formula: r.formula,
        cycles: r.cycles,
        weighted_cycles: r.weighted_cycles,
        sol_gap: r.sol_gap,
        weighted_sol_gap: r.weighted_sol_gap !== null ? Math.round(Number(r.weighted_sol_gap) * 10) / 10 : null,
        program_words: r.program_words,
        check_era: r.check_era,
        card_check_at: r.card_check_at
      })),
      kernels: kernelRows.map((r) => ({
        kernel: r.kernel,
        formula: state.kernel_formulas[r.kernel] || null,
        calls: Number(r.calls),
        total_repeats: Number(r.total_repeats),
        total_cycles: Number(r.total_cycles),
        total_sol_gap: Math.round(Number(r.total_sol_gap || 0) * 10) / 10,
        avg_program_words: Number(r.avg_program_words || 0)
      })),
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  function handleKcCall(params) {
    requireKc();
    const planId = params.get("plan_id") || "";
    const seq = params.get("seq") || "";
    const callId = params.get("call_id") || "";
    let row = null;
    if (planId !== "" && seq !== "") {
      row = queryOne("SELECT * FROM kernel_call WHERE plan_id = ? AND seq = ? LIMIT 1", [parseInt(planId, 10), parseInt(seq, 10)]);
    } else if (callId !== "") {
      row = queryOne("SELECT * FROM kernel_call WHERE call_id = ? LIMIT 1", [parseInt(callId, 10)]);
    } else {
      throw new Error("Provide (plan_id and seq) or call_id.");
    }
    if (!row) throw new Error("Kernel call not found.");

    const data = {};
    for (const [k, v] of Object.entries(row)) data[k] = serializeValue(v);
    let callJson = null;
    if (typeof row.call === "string") {
      try { callJson = JSON.parse(row.call); } catch (_) {}
    }
    data.call_json = callJson;
    return data;
  }

  function handleKcCalls(params) {
    requireKc();
    const t0 = performance.now();
    const [whereSql, args, scope] = buildKcCallsWhere(params);
    let mode = (params.get("mode") || "distinct").trim().toLowerCase();
    if (mode !== "distinct" && mode !== "per_model") mode = "distinct";

    const sortDir = (params.get("sort_dir") || "desc").trim().toLowerCase() === "asc" ? "ASC" : "DESC";
    const page = Math.max(1, parseInt(params.get("page") || "1", 10) || 1);
    const pageSize = Math.min(500, Math.max(1, parseInt(params.get("page_size") || "100", 10) || 100));
    const offset = (page - 1) * pageSize;

    const distinctSortMap = {
      call_id: "call_id",
      kernel: "kernel",
      formula: "formula",
      version: "version",
      model_state: "states_csv",
      cycles: "cycles",
      sol_gap: "sol_gap",
      program_words: "program_words",
      models_count: "models_count",
      uses: "uses",
      total_repeats: "total_repeats",
      total_weighted_cycles: "total_weighted_cycles"
    };
    const perModelSortMap = {
      model: "model",
      model_state: "model_state",
      seq: "seq",
      call_id: "call_id",
      kernel: "kernel",
      formula: "formula",
      version: "version",
      cycles: "cycles",
      repeat: "repeat",
      weighted_cycles: "weighted_cycles",
      sol_gap: "sol_gap",
      program_words: "program_words"
    };
    const sortColReq = (params.get("sort_col") || "cycles").trim();

    const bucketDefs = [
      ["<100", null, 99],
      ["100–1K", 100, 999],
      ["1K–10K", 1000, 9999],
      ["10K–100K", 10000, 99999],
      ["100K–1M", 100000, 999999],
      ["1M–10M", 1000000, 9999999],
      ["10M+", 10000000, null]
    ];

    const scopeWhere = scope === "active"
      ? "WHERE model_state = 'active'"
      : scope === "complete"
        ? "WHERE model_state = 'complete'"
        : "";

    const modelsInScope = queryRows(`SELECT DISTINCT model FROM kernel_call ${scopeWhere} ORDER BY model ASC`).map((r) => r.model);
    const metaRow = queryOne(`SELECT COUNT(DISTINCT base_model) AS total_base_models, COUNT(DISTINCT model) AS total_models, COUNT(DISTINCT kernel) AS total_kernels FROM kernel_call ${whereSql}`, args);

    let statsRow;
    let rows;

    if (mode === "distinct") {
      const sortExpr = distinctSortMap[sortColReq] || "cycles";
      const groupedCte = `
        WITH grouped AS (
          SELECT
            kernel_version_id,
            call_id,
            MAX(kernel) AS kernel,
            MAX(version) AS version,
            MAX(cycles) AS cycles,
            MAX(sol_gap) AS sol_gap,
            MAX(program_words) AS program_words,
            MAX(formula) AS formula,
            COUNT(DISTINCT model) AS models_count,
            GROUP_CONCAT(DISTINCT model) AS models_csv,
            GROUP_CONCAT(DISTINCT model_state) AS states_csv,
            COUNT(*) AS uses,
            SUM(repeat) AS total_repeats,
            SUM(cycles * repeat) AS total_weighted_cycles,
            MAX(check_era) AS check_era,
            MIN(rowid) AS sample_rowid
          FROM kernel_call
          ${whereSql}
          GROUP BY kernel_version_id, call_id
        )
      `;
      statsRow = queryOne(
        groupedCte + `
        SELECT
          COUNT(*) AS total_calls,
          MIN(cycles) AS min_cycles,
          MAX(cycles) AS max_cycles,
          AVG(cycles) AS avg_cycles,
          COALESCE(SUM(cycles), 0) AS sum_cycles,
          SUM(CASE WHEN cycles < 100 THEN 1 ELSE 0 END) AS b0,
          SUM(CASE WHEN cycles >= 100 AND cycles < 1000 THEN 1 ELSE 0 END) AS b1,
          SUM(CASE WHEN cycles >= 1000 AND cycles < 10000 THEN 1 ELSE 0 END) AS b2,
          SUM(CASE WHEN cycles >= 10000 AND cycles < 100000 THEN 1 ELSE 0 END) AS b3,
          SUM(CASE WHEN cycles >= 100000 AND cycles < 1000000 THEN 1 ELSE 0 END) AS b4,
          SUM(CASE WHEN cycles >= 1000000 AND cycles < 10000000 THEN 1 ELSE 0 END) AS b5,
          SUM(CASE WHEN cycles >= 10000000 THEN 1 ELSE 0 END) AS b6
        FROM grouped`,
        args
      );

      const chartRows = queryRows(
        groupedCte + `
        SELECT
          g.call_id, g.kernel, g.version, g.states_csv,
          g.cycles, g.sol_gap, g.models_count,
          kc.plan_id, kc.seq
        FROM grouped g
        JOIN kernel_call kc ON kc.rowid = g.sample_rowid
        ORDER BY g.cycles DESC, g.call_id ASC
        LIMIT 20000`,
        args
      );

      const pageRows = queryRows(
        groupedCte + `
        SELECT g.*, kc.plan_id AS sample_plan_id, kc.seq AS sample_seq, kc.call AS sample_call
        FROM grouped g
        JOIN kernel_call kc ON kc.rowid = g.sample_rowid
        ORDER BY g.${sortExpr} ${sortDir}, g.call_id ASC
        LIMIT ? OFFSET ?`,
        [...args, pageSize, offset]
      );

      rows = pageRows.map((r) => ({
        call_id: r.call_id,
        kernel: r.kernel,
        version: r.version,
        kernel_version_id: r.kernel_version_id,
        formula: r.formula,
        cycles: r.cycles,
        sol_gap: r.sol_gap,
        program_words: r.program_words,
        models_count: r.models_count,
        models_list: r.models_csv ? [...new Set(String(r.models_csv).split(","))].sort() : [],
        model_state: normalizeStatesCsv(r.states_csv),
        uses: r.uses,
        total_repeats: r.total_repeats,
        total_weighted_cycles: r.total_weighted_cycles,
        check_era: r.check_era,
        sample_plan_id: r.sample_plan_id,
        sample_seq: r.sample_seq,
        op_summary: summarizeCallJson(r.sample_call)
      }));
      statsRow._chartRows = chartRows;
    } else {
      const sortExpr = perModelSortMap[sortColReq] || "cycles";
      statsRow = queryOne(
        `SELECT
          COUNT(*) AS total_calls,
          MIN(cycles) AS min_cycles,
          MAX(cycles) AS max_cycles,
          AVG(cycles) AS avg_cycles,
          COALESCE(SUM(cycles), 0) AS sum_cycles,
          SUM(CASE WHEN cycles < 100 THEN 1 ELSE 0 END) AS b0,
          SUM(CASE WHEN cycles >= 100 AND cycles < 1000 THEN 1 ELSE 0 END) AS b1,
          SUM(CASE WHEN cycles >= 1000 AND cycles < 10000 THEN 1 ELSE 0 END) AS b2,
          SUM(CASE WHEN cycles >= 10000 AND cycles < 100000 THEN 1 ELSE 0 END) AS b3,
          SUM(CASE WHEN cycles >= 100000 AND cycles < 1000000 THEN 1 ELSE 0 END) AS b4,
          SUM(CASE WHEN cycles >= 1000000 AND cycles < 10000000 THEN 1 ELSE 0 END) AS b5,
          SUM(CASE WHEN cycles >= 10000000 THEN 1 ELSE 0 END) AS b6
        FROM kernel_call ${whereSql}`,
        args
      );

      const chartRows = queryRows(
        `SELECT
          call_id, kernel, version, model_state AS states_csv,
          cycles, sol_gap, 1 AS models_count, plan_id, seq
        FROM kernel_call ${whereSql}
        ORDER BY cycles DESC, model ASC, seq ASC
        LIMIT 20000`,
        args
      );

      const orderCol = sortExpr === "weighted_cycles" ? "(cycles * repeat)" : quoteIdent(sortExpr);
      const outerOrderCol = sortExpr === "weighted_cycles" ? "p.weighted_cycles" : `p.${quoteIdent(sortExpr)}`;
      const pageRows = queryRows(
        `WITH paged AS (
          SELECT
            rowid AS rid,
            plan_id, seq, model, model_state, variant,
            call_id, kernel, version, kernel_version_id, formula,
            cycles, repeat, (cycles * repeat) AS weighted_cycles,
            sol_gap, program_words, check_era
          FROM kernel_call ${whereSql}
          ORDER BY ${orderCol} ${sortDir}, model ASC, seq ASC
          LIMIT ? OFFSET ?
        )
        SELECT p.*, kc.call AS sample_call
        FROM paged p
        JOIN kernel_call kc ON kc.rowid = p.rid
        ORDER BY ${outerOrderCol} ${sortDir}, p.model ASC, p.seq ASC`,
        [...args, pageSize, offset]
      );

      rows = pageRows.map((r) => ({
        plan_id: r.plan_id,
        seq: r.seq,
        model: r.model,
        model_state: r.model_state,
        formula: r.formula,
        variant: r.variant,
        call_id: r.call_id,
        kernel: r.kernel,
        version: r.version,
        kernel_version_id: r.kernel_version_id,
        cycles: r.cycles,
        repeat: r.repeat,
        weighted_cycles: r.weighted_cycles,
        sol_gap: r.sol_gap,
        program_words: r.program_words,
        check_era: r.check_era,
        op_summary: summarizeCallJson(r.sample_call)
      }));
      statsRow._chartRows = chartRows;
    }

    const kernelsList = [];
    const kernelIdxMap = new Map();
    const chartPoints = [];
    for (const cr of statsRow._chartRows || []) {
      let kidx = kernelIdxMap.get(cr.kernel);
      if (kidx === undefined) {
        kidx = kernelsList.length;
        kernelIdxMap.set(cr.kernel, kidx);
        kernelsList.push(cr.kernel);
      }
      const stNorm = normalizeStatesCsv(cr.states_csv);
      const stCode = stNorm === "active + complete" ? 2 : stNorm === "active" ? 0 : 1;
      const gapVal = cr.sol_gap !== null && cr.sol_gap !== undefined ? Math.round(Number(cr.sol_gap) * 10) / 10 : null;
      chartPoints.push([cr.call_id, kidx, cr.version, stCode, cr.cycles, gapVal, cr.plan_id, cr.seq, cr.models_count]);
    }

    const totalCalls = Number(statsRow?.total_calls || 0);
    return {
      mode,
      scope,
      total: totalCalls,
      page,
      page_size: pageSize,
      summary: {
        total_calls: totalCalls,
        total_base_models: Number(metaRow?.total_base_models || 0),
        total_models: Number(metaRow?.total_models || 0),
        total_kernels: Number(metaRow?.total_kernels || 0),
        min_cycles: statsRow?.min_cycles !== null && statsRow?.min_cycles !== undefined ? Number(statsRow.min_cycles) : 0,
        max_cycles: statsRow?.max_cycles !== null && statsRow?.max_cycles !== undefined ? Number(statsRow.max_cycles) : 0,
        avg_cycles: statsRow?.avg_cycles !== null && statsRow?.avg_cycles !== undefined ? Math.round(Number(statsRow.avg_cycles) * 10) / 10 : 0,
        sum_cycles: Number(statsRow?.sum_cycles || 0)
      },
      models_in_scope: modelsInScope,
      buckets: bucketDefs.map(([label, min, max], idx) => ({
        label,
        min,
        max,
        count: Number(statsRow?.[`b${idx}`] || 0)
      })),
      chart_data: { kernels: kernelsList, points: chartPoints },
      rows,
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  function exportCalls(queryString, format = "csv") {
    requireKc();
    const params = new URLSearchParams(queryString);
    const [whereSql, args, scope] = buildKcCallsWhere(params);
    let mode = (params.get("mode") || "distinct").trim().toLowerCase();
    if (mode !== "distinct" && mode !== "per_model") mode = "distinct";
    const fmt = format === "json" ? "json" : "csv";
    const sortDir = (params.get("sort_dir") || "desc").trim().toLowerCase() === "asc" ? "ASC" : "DESC";
    const sortColReq = (params.get("sort_col") || "cycles").trim();

    let columns;
    let rawRows;
    if (mode === "distinct") {
      const sortMap = {
        call_id: "call_id",
        kernel: "kernel",
        version: "version",
        model_state: "states_csv",
        cycles: "cycles",
        sol_gap: "sol_gap",
        program_words: "program_words",
        models_count: "models_count",
        uses: "uses",
        total_repeats: "total_repeats",
        total_weighted_cycles: "total_weighted_cycles"
      };
      const sortExpr = sortMap[sortColReq] || "cycles";
      columns = [
        "call_id", "kernel", "version", "kernel_version_id", "model_state",
        "cycles", "sol_gap", "program_words", "models_count",
        "models", "uses", "total_repeats", "total_weighted_cycles", "check_era"
      ];
      rawRows = queryRows(
        `SELECT
          call_id,
          MAX(kernel) AS kernel,
          MAX(version) AS version,
          kernel_version_id,
          GROUP_CONCAT(DISTINCT model_state) AS states_csv,
          MAX(cycles) AS cycles,
          MAX(sol_gap) AS sol_gap,
          MAX(program_words) AS program_words,
          COUNT(DISTINCT model) AS models_count,
          GROUP_CONCAT(DISTINCT model) AS models,
          COUNT(*) AS uses,
          SUM(repeat) AS total_repeats,
          SUM(cycles * repeat) AS total_weighted_cycles,
          MAX(check_era) AS check_era
        FROM kernel_call ${whereSql}
        GROUP BY kernel_version_id, call_id
        ORDER BY ${sortExpr} ${sortDir}, call_id ASC`,
        args
      );
    } else {
      const sortMap = {
        model: "model",
        model_state: "model_state",
        seq: "seq",
        call_id: "call_id",
        kernel: "kernel",
        version: "version",
        cycles: "cycles",
        repeat: "repeat",
        weighted_cycles: "weighted_cycles",
        sol_gap: "sol_gap",
        program_words: "program_words"
      };
      const sortExpr = sortMap[sortColReq] || "cycles";
      const orderCol = sortExpr === "weighted_cycles" ? "(cycles * repeat)" : quoteIdent(sortExpr);
      columns = [
        "plan_id", "seq", "model", "model_state", "variant",
        "call_id", "kernel", "version", "kernel_version_id",
        "cycles", "repeat", "weighted_cycles", "sol_gap",
        "program_words", "check_era"
      ];
      rawRows = queryRows(
        `SELECT
          plan_id, seq, model, model_state, variant,
          call_id, kernel, version, kernel_version_id,
          cycles, repeat, (cycles * repeat) AS weighted_cycles,
          sol_gap, program_words, check_era
        FROM kernel_call ${whereSql}
        ORDER BY ${orderCol} ${sortDir}, model ASC, seq ASC`,
        args
      );
    }

    const rowVal = (r, c) => (c === "model_state" && mode === "distinct" ? normalizeStatesCsv(r.states_csv) : r[c]);
    const filename = `${scope}_kernel_calls_${mode}.${fmt}`;
    if (fmt === "json") {
      const payload = rawRows.map((r) => {
        const o = {};
        for (const c of columns) o[c] = serializeValue(rowVal(r, c));
        return o;
      });
      return { filename, content: JSON.stringify(payload, null, 2), mime: "application/json" };
    }

    const esc = (v) => {
      if (v === null || v === undefined) return "";
      const s = String(v);
      return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
    };
    const csvLines = [columns.map(esc).join(",")];
    for (const r of rawRows) {
      csvLines.push(columns.map((c) => esc(rowVal(r, c))).join(","));
    }
    return { filename, content: csvLines.join("\n"), mime: "text/csv" };
  }

  function handleQuery(body) {
    const sql = body.sql || "";
    const limit = Math.min(10000, Math.max(1, parseInt(body.limit || "1000", 10) || 1000));
    const [ok, cleanSql] = validateReadonlySql(sql);
    if (!ok) throw new Error(cleanSql);

    const t0 = performance.now();
    const res = queryTable(cleanSql, [], limit);
    return {
      columns: res.columns,
      rows: res.rows,
      row_count: res.rows.length,
      truncated: res.truncated,
      elapsed_ms: Math.round((performance.now() - t0) * 10) / 10
    };
  }

  async function loadUrl(rawUrl) {
    const url = String(rawUrl || "").trim();
    if (!url) throw new Error("Missing database URL.");
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Failed to fetch SQLite database (${res.status} ${res.statusText})`);
    const buf = await res.arrayBuffer();
    const cleanPath = url.split("?")[0].split("#")[0];
    const fname = decodeURIComponent(cleanPath.split("/").pop() || "database.sqlite");
    return activateDatabase(new Uint8Array(buf), fname, url);
  }

  async function init() {
    if (!global.initSqlJs) throw new Error("sql-wasm.js is not loaded.");
    SQL = await global.initSqlJs({ locateFile: (file) => `./vendor/${file}` });
    const dbParam = new URLSearchParams(global.location.search).get("db");
    const targetUrl = dbParam || DEFAULT_DB_URL;
    return await loadUrl(targetUrl);
  }

  async function handleGet(url) {
    const parsed = new URL(url, global.location.href);
    const path = parsed.pathname;
    const params = parsed.searchParams;
    if (path.endsWith("/api/status")) return getStatus();
    if (path.endsWith("/api/schema")) return getSchema();
    if (path.endsWith("/api/table")) return handleTable(params);
    if (path.endsWith("/api/cell")) return handleCell(params);
    if (path.endsWith("/api/aggregate")) return handleAggregate(params);
    if (path.endsWith("/api/kc/overview")) return handleKcOverview(params);
    if (path.endsWith("/api/kc/calls")) return handleKcCalls(params);
    if (path.endsWith("/api/kc/model")) return handleKcModel(params);
    if (path.endsWith("/api/kc/call")) return handleKcCall(params);
    throw new Error(`Unknown API endpoint: ${path}`);
  }

  async function handlePost(url, body, headers = {}) {
    const parsed = new URL(url, global.location.href);
    const path = parsed.pathname;
    if (path.endsWith("/api/query")) {
      const payload = typeof body === "string" ? JSON.parse(body) : body;
      return handleQuery(payload);
    }
    if (path.endsWith("/api/upload")) {
      const rawName = headers["X-Filename"] || headers["x-filename"] || "uploaded.sqlite";
      const fname = decodeURIComponent(rawName);
      const bytes = body instanceof Uint8Array ? body : new Uint8Array(body);
      return activateDatabase(bytes, fname, `local://${fname}`);
    }
    if (path.endsWith("/api/open")) {
      const payload = typeof body === "string" ? JSON.parse(body) : body;
      return await loadUrl(payload.path);
    }
    throw new Error(`Unknown API endpoint: ${path}`);
  }

  global.ClientDbEngine = {
    init,
    handleGet,
    handlePost,
    exportCalls
  };
})(window);
