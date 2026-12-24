// ============================================================================
// Cloudflare Pages Function: /api/* -> Cloudflare D1 Backend
// Enforces HMAC-SHA256 Auth + Mechanical/Civil Division Locks
// ============================================================================

const DEFAULT_SECRET = "WRD_LIS_SCADA_CHANGE_ME_SECRET_2026_!@#";

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" }
  });

const nowIST = () =>
  new Date().toLocaleString("sv-SE", { timeZone: "Asia/Kolkata" });

async function signToken(payload, secret) {
  const data = btoa(unescape(encodeURIComponent(JSON.stringify(payload))));
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]
  );
  const sigBuf = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(data));
  const sig = btoa(String.fromCharCode(...new Uint8Array(sigBuf)));
  return `${data}.${sig}`;
}

async function verifyToken(authHeader, secret) {
  if (!authHeader || !authHeader.startsWith("Bearer ")) return null;
  const parts = authHeader.slice(7).split(".");
  if (parts.length !== 2) return null;
  const [data, sig] = parts;
  try {
    const key = await crypto.subtle.importKey(
      "raw", new TextEncoder().encode(secret),
      { name: "HMAC", hash: "SHA-256" }, false, ["verify"]
    );
    const sigBytes = Uint8Array.from(atob(sig), c => c.charCodeAt(0));
    const valid = await crypto.subtle.verify("HMAC", key, sigBytes, new TextEncoder().encode(data));
    if (!valid) return null;
    return JSON.parse(decodeURIComponent(escape(atob(data))));
  } catch {
    return null;
  }
}

export async function onRequest(context) {
  const { request, env } = context;
  const url = new URL(request.url);
  const path = url.pathname.replace(/^\/api/, "");
  const method = request.method;
  const secret = env.JWT_SECRET || DEFAULT_SECRET;

  if (!env.DB) {
    return json({ ok: false, message: "D1 Database binding 'DB' is missing in Cloudflare Pages Settings." }, 500);
  }

  try {
    // 1. PUBLIC DASHBOARD DATA (No Passwords Exposed)
    if (path === "/data" && method === "GET") {
      const [districts, divisions, schemes, stages, pumps, canals, trends, logs] = await env.DB.batch([
        env.DB.prepare("SELECT * FROM districts ORDER BY name"),
        env.DB.prepare("SELECT * FROM divisions ORDER BY department, name"),
        env.DB.prepare("SELECT * FROM schemes ORDER BY name"),
        env.DB.prepare("SELECT * FROM stages ORDER BY scheme_id, stage_number"),
        env.DB.prepare("SELECT * FROM pumps ORDER BY stage_id, pump_no"),
        env.DB.prepare("SELECT * FROM canals ORDER BY scheme_id, canal_name"),
        env.DB.prepare("SELECT * FROM trends ORDER BY date DESC LIMIT 450"),
        env.DB.prepare("SELECT * FROM logs ORDER BY timestamp DESC LIMIT 200")
      ]);
      return json({
        districts: districts.results,
        divisions: divisions.results,
        schemes: schemes.results,
        stages: stages.results,
        pumps: pumps.results,
        canals: canals.results,
        trends: trends.results.reverse(),
        logs: logs.results,
        serverTime: nowIST()
      });
    }

    // 2. LOGIN
    if (path === "/login" && method === "POST") {
      const { username, passcode } = await request.json();
      const user = await env.DB.prepare(
        "SELECT username, display_name, role, assigned_division_id FROM users WHERE LOWER(username) = LOWER(?) AND passcode = ? AND active = 1"
      ).bind(String(username || "").trim(), String(passcode || "").trim()).first();

      if (!user) return json({ ok: false, message: "Invalid username or passcode." }, 401);
      const token = await signToken(user, secret);
      return json({ ok: true, token, user });
    }

    // --- AUTH REQUIRED BELOW ---
    const user = await verifyToken(request.headers.get("Authorization"), secret);
    if (!user) return json({ ok: false, message: "Session expired or unauthorized. Please sign in." }, 401);

    // 3. SAVE PUMP OPERATIONS (MECHANICAL DIVISION LOCKED)
    if (path === "/operations/pumps" && method === "POST") {
      if (user.role !== "ADMIN" && user.role !== "MECH_DIV_OPERATOR") {
        return json({ ok: false, message: "Access Denied: Mechanical Division login required." }, 403);
      }
      const { stageId, avgCurrentDischargePerPump, remarks, pumps } = await request.json();
      const st = await env.DB.prepare(
        `SELECT st.*, sc.name AS scheme_name, sc.mech_division_id
         FROM stages st JOIN schemes sc ON sc.id = st.scheme_id
         WHERE st.id = ?`
      ).bind(stageId).first();
      if (!st) return json({ ok: false, message: "Stage not found." }, 404);

      if (user.role === "MECH_DIV_OPERATOR" && st.mech_division_id !== user.assigned_division_id) {
        return json({ ok: false, message: "Cross-Division Entry Blocked: This project belongs to another Mechanical Division." }, 403);
      }

      const avg = Math.max(0, Number(avgCurrentDischargePerPump) || 0);
      const runNos = [];
      const brkNos = [];
      const stmts = [];

      for (const p of pumps) {
        const status = ["RUNNING", "STANDBY", "BREAKDOWN"].includes(p.status) ? p.status : "STANDBY";
        if (status === "RUNNING") runNos.push("P-" + p.pump_no);
        if (status === "BREAKDOWN") brkNos.push("P-" + p.pump_no);
        stmts.push(
          env.DB.prepare("UPDATE pumps SET status = ? WHERE stage_id = ? AND pump_no = ?")
            .bind(status, stageId, Number(p.pump_no))
        );
      }

      const curDis = Math.round(runNos.length * avg * 100) / 100;
      const ts = nowIST();
      const today = ts.slice(0, 10);

      stmts.push(
        env.DB.prepare("UPDATE stages SET avg_current_discharge_per_pump = ?, last_updated_by = ?, last_updated_at = ? WHERE id = ?")
          .bind(avg, user.display_name, ts, stageId)
      );

      if (Number(st.stage_number) === 1) {
        stmts.push(
          env.DB.prepare(
            `INSERT INTO trends (date, scheme_id, pump_cumecs, canal_cumecs) VALUES (?, ?, ?, 0)
             ON CONFLICT(date, scheme_id) DO UPDATE SET pump_cumecs = excluded.pump_cumecs`
          ).bind(today, st.scheme_id, curDis)
        );
      }

      const details = `${runNos.length}/${st.installed_pumps} Running (${runNos.join(",") || "None"}) | Brk: ${brkNos.join(",") || "None"}`;
      stmts.push(
        env.DB.prepare("INSERT INTO logs (id, timestamp, module, unit, details, cumecs, officer, remarks) VALUES (?, ?, 'PUMP (MECH)', ?, ?, ?, ?, ?)")
          .bind("LOG-" + crypto.randomUUID().slice(0, 8).toUpperCase(), ts, `${st.scheme_name} · ${st.stage_name}`, details, curDis, user.display_name, String(remarks || "").trim())
      );

      await env.DB.batch(stmts);
      return json({ ok: true, message: `Saved ${st.stage_name}: ${runNos.length}/${st.installed_pumps} pumps running.` });
    }

    // 4. SAVE CANAL FLOW OPERATIONS (CIVIL DIVISION LOCKED)
    if (path === "/operations/canals" && method === "POST") {
      if (user.role !== "ADMIN" && user.role !== "CIVIL_DIV_OPERATOR") {
        return json({ ok: false, message: "Access Denied: Civil Division login required." }, 403);
      }
      const { entries, remarks } = await request.json();
      if (!Array.isArray(entries) || !entries.length) {
        return json({ ok: false, message: "No canal entries provided." }, 400);
      }

      const ts = nowIST();
      const today = ts.slice(0, 10);
      const stmts = [];
      const touchedSchemes = new Set();

      for (const item of entries) {
        const canal = await env.DB.prepare(
          `SELECT c.*, sc.name AS scheme_name FROM canals c JOIN schemes sc ON sc.id = c.scheme_id WHERE c.id = ?`
        ).bind(item.id).first();
        if (!canal) continue;

        if (user.role === "CIVIL_DIV_OPERATOR" && canal.civil_division_id !== user.assigned_division_id) {
          return json({ ok: false, message: `Cross-Division Entry Blocked for canal: ${canal.canal_name}` }, 403);
        }

        const flow = Math.max(0, Number(item.current_cumecs) || 0);
        const gauge = Math.max(0, Number(item.gauge_m) || 0);
        const status = ["FLOWING", "CLOSED", "MAINTENANCE"].includes(item.status) ? item.status : "CLOSED";

        stmts.push(
          env.DB.prepare("UPDATE canals SET current_cumecs = ?, gauge_m = ?, status = ?, updated_by = ?, updated_at = ? WHERE id = ?")
            .bind(flow, gauge, status, user.display_name, ts, canal.id)
        );
        stmts.push(
          env.DB.prepare("INSERT INTO logs (id, timestamp, module, unit, details, cumecs, officer, remarks) VALUES (?, ?, 'CANAL (CIVIL)', ?, ?, ?, ?, ?)")
            .bind("LOG-" + crypto.randomUUID().slice(0, 8).toUpperCase(), ts, `${canal.scheme_name} · ${canal.canal_name}`, `${status} (Gauge: ${gauge.toFixed(2)} m)`, flow, user.display_name, String(remarks || "").trim())
        );
        touchedSchemes.add(canal.scheme_id);
      }

      if (stmts.length) await env.DB.batch(stmts);

      // Recalculate today's canal trend totals per touched project
      for (const sid of touchedSchemes) {
        const sumRow = await env.DB.prepare("SELECT COALESCE(SUM(current_cumecs), 0) AS tot FROM canals WHERE scheme_id = ?").bind(sid).first();
        await env.DB.prepare(
          `INSERT INTO trends (date, scheme_id, pump_cumecs, canal_cumecs) VALUES (?, ?, 0, ?)
           ON CONFLICT(date, scheme_id) DO UPDATE SET canal_cumecs = excluded.canal_cumecs`
        ).bind(today, sid, Math.round((sumRow?.tot || 0) * 100) / 100).run();
      }

      return json({ ok: true, message: "Canal flow data saved successfully." });
    }

    // --- SUPER ADMIN ROUTES BELOW ---
    if (user.role !== "ADMIN") {
      return json({ ok: false, message: "Super Admin access required." }, 403);
    }

    if (path === "/users" && method === "GET") {
      const res = await env.DB.prepare("SELECT username, display_name, role, assigned_division_id, active FROM users ORDER BY role, username").all();
      return json({ ok: true, users: res.results });
    }

    if (path === "/divisions" && method === "POST") {
      const { name, department, district_id } = await request.json();
      const id = "DIV-" + crypto.randomUUID().slice(0, 5).toUpperCase();
      await env.DB.prepare("INSERT INTO divisions (id, name, department, district_id) VALUES (?, ?, ?, ?)")
        .bind(id, name.trim(), department, district_id).run();
      return json({ ok: true, message: "Division added to master." });
    }

    if (path === "/schemes" && method === "POST") {
      const { district_id, name, mech_division_id, civil_division_id } = await request.json();
      const id = "S-" + crypto.randomUUID().slice(0, 5).toUpperCase();
      await env.DB.prepare("INSERT INTO schemes (id, district_id, name, mech_division_id, civil_division_id) VALUES (?, ?, ?, ?, ?)")
        .bind(id, district_id, name.trim(), mech_division_id, civil_division_id).run();
      return json({ ok: true, message: "Project added with Mechanical & Civil divisions." });
    }

    if (path === "/stages" && method === "POST") {
      const b = await request.json();
      const id = "ST-" + crypto.randomUUID().slice(0, 5).toUpperCase();
      const inst = Math.max(1, Number(b.installed_pumps) || 1);
      const stmts = [
        env.DB.prepare(
          `INSERT INTO stages (id, scheme_id, stage_number, stage_name, pump_house_name, installed_pumps, design_discharge_per_pump, avg_current_discharge_per_pump, last_updated_by, last_updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?)`
        ).bind(id, b.scheme_id, Number(b.stage_number) || 1, b.stage_name.trim(), (b.pump_house_name || "").trim(), inst, Number(b.design_discharge_per_pump) || 0, user.display_name, nowIST())
      ];
      for (let i = 1; i <= inst; i++) {
        stmts.push(env.DB.prepare("INSERT INTO pumps (id, stage_id, pump_no, status) VALUES (?, ?, ?, 'STANDBY')").bind(`${id}-P${i}`, id, i));
      }
      await env.DB.batch(stmts);
      return json({ ok: true, message: `Stage added with ${inst} physical pumps.` });
    }

    if (path === "/canals" && method === "POST") {
      const b = await request.json();
      const id = "CAN-" + crypto.randomUUID().slice(0, 5).toUpperCase();
      await env.DB.prepare(
        `INSERT INTO canals (id, scheme_id, civil_division_id, canal_name, design_cumecs, current_cumecs, gauge_m, status, updated_by, updated_at)
         VALUES (?, ?, ?, ?, ?, 0, 0, 'CLOSED', ?, ?)`
      ).bind(id, b.scheme_id, b.civil_division_id, b.canal_name.trim(), Number(b.design_cumecs) || 0, user.display_name, nowIST()).run();
      return json({ ok: true, message: "Canal added to Civil Master." });
    }

    if (path === "/users" && method === "POST") {
      const b = await request.json();
      await env.DB.prepare(
        `INSERT OR REPLACE INTO users (username, display_name, role, passcode, assigned_division_id, active)
         VALUES (?, ?, ?, ?, ?, 1)`
      ).bind(b.username.trim().toLowerCase(), b.display_name.trim(), b.role, b.passcode.trim(), b.assigned_division_id || null).run();
      return json({ ok: true, message: `Division-locked user '${b.username}' saved.` });
    }

    return json({ ok: false, message: "API route not found." }, 404);
  } catch (err) {
    return json({ ok: false, message: err.message }, 500);
  }
}
