import { chromium } from "playwright";
import { spawn, execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const contextName = "kind-releaseshield-lab";
const evidenceRoot = path.resolve("evidence/phase5");
const stamp = new Date().toISOString()
  .replace(/[-:]/g, "")
  .replace(/\.\d+Z$/, "Z");

const output = path.join(
  evidenceRoot, "slo", stamp, "screenshots"
);
fs.mkdirSync(output, { recursive: true });

const processes = [];

function portForward(service, servicePort) {
  return new Promise((resolve, reject) => {
    const proc = spawn("kubectl", [
      "--context", contextName,
      "-n", "monitoring",
      "port-forward",
      "--address=127.0.0.1",
      `svc/${service}`,
      `:${servicePort}`
    ]);

    processes.push(proc);
    let log = "";
    let finished = false;

    const timer = setTimeout(() => {
      if (!finished) {
        finished = true;
        reject(new Error(`Port-forward timeout: ${service}\n${log}`));
      }
    }, 30000);

    proc.stdout.on("data", data => {
      log += data.toString();
      const match = log.match(
        /Forwarding from 127\.0\.0\.1:(\d+) ->/
      );

      if (match && !finished) {
        finished = true;
        clearTimeout(timer);
        resolve(`http://127.0.0.1:${match[1]}`);
      }
    });

    proc.stderr.on("data", data => {
      log += data.toString();
    });

    proc.on("exit", code => {
      if (!finished) {
        finished = true;
        clearTimeout(timer);
        reject(new Error(`Port-forward exited ${code}: ${log}`));
      }
    });
  });
}

let browser;

try {
  console.log("=== START LOCAL CONNECTIONS ===");

  const grafana = await portForward(
    "monitoring-grafana", 80
  );
  const prometheus = await portForward(
    "monitoring-kube-prometheus-prometheus", 9090
  );

  console.log("=== READ GRAFANA PASSWORD PRIVATELY ===");

  const encoded = execFileSync("kubectl", [
    "--context", contextName,
    "-n", "monitoring",
    "get", "secret", "monitoring-grafana",
    "-o", "jsonpath={.data.admin-password}"
  ], { encoding: "utf8" }).trim();

  const password = Buffer.from(
    encoded, "base64"
  ).toString("utf8");

  browser = await chromium.launch({ headless: true });

  const ctx = await browser.newContext({
    viewport: { width: 1600, height: 1600 },
    deviceScaleFactor: 1,
    colorScheme: "light"
  });

  const page = await ctx.newPage();

  console.log("=== AUTHENTICATE TO GRAFANA ===");

  await page.goto(`${grafana}/login`);
  await page.locator('input[name="user"]').fill("admin");
  await page.locator('input[name="password"]').fill(password);
  await page.locator('button[type="submit"]').click();

  await page.waitForTimeout(2000);

  console.log("=== VERIFY DASHBOARD API ===");

  const response = await ctx.request.get(
    `${grafana}/api/dashboards/uid/releaseshield-phase5`
  );

  if (!response.ok()) {
    throw new Error(
      `Grafana dashboard API returned HTTP ${response.status()}`
    );
  }

  const dashboard = (await response.json()).dashboard;

  const panels = dashboard.panels.map(p => p.title);

  if (panels.length !== 6) {
    throw new Error(
      `Expected six dashboard panels; found ${panels.length}`
    );
  }

  console.log("Dashboard:", dashboard.title);
  console.log("Panels:", panels.join(" | "));

  console.log("=== CAPTURE GRAFANA SCREENSHOT ===");

  await page.goto(
    `${grafana}/d/releaseshield-phase5/releaseshield` +
    `?orgId=1&from=now-30m&to=now&refresh=off`
  );

  await page.getByText(
    "Checkout requests / second", { exact: true }
  ).first().waitFor({ timeout: 30000 });

  
  console.log("=== WAIT FOR REAL PANEL VALUES ===");

  await page.waitForFunction(() => {
    const panels = [
      ...document.querySelectorAll(
        '[data-testid="data-testid panel content"]'
      )
    ];

    if (panels.length < 6) return false;

    const stats = panels.slice(3, 6).map(
      panel => panel.textContent.trim()
    );

    return stats.every(value =>
      /[0-9]/.test(value) &&
      !/No data|Loading|Query error/i.test(value)
    );
  }, null, { timeout: 90000 });

  console.log("PASS: Stat panels contain values");

  await page.waitForTimeout(1500);


  const grafanaFile = path.join(
    output, "grafana-dashboard.png"
  );

  await page.screenshot({
    path: grafanaFile,
    fullPage: true
  });

  console.log("Saved:", grafanaFile);

  console.log("=== VERIFY PROMETHEUS TARGETS ===");

  const targetResponse = await ctx.request.get(
    `${prometheus}/api/v1/targets?state=active`
  );

  if (!targetResponse.ok()) {
    throw new Error("Prometheus target API failed");
  }

  const targets = (await targetResponse.json())
    .data.activeTargets.filter(t =>
      t.labels?.namespace === "releaseshield" &&
      t.labels?.service === "releaseshield-canary-metrics"
    );

  const healthy = targets.filter(t => t.health === "up");

  if (healthy.length !== 4) {
    throw new Error(
      `Expected 4 healthy canary targets, found ${healthy.length}`
    );
  }

  console.log("PASS: 4/4 Prometheus targets UP");

  console.log("=== CAPTURE PROMETHEUS SCREENSHOT ===");

  const promPage = await ctx.newPage();

  await promPage.goto(`${prometheus}/targets`);
  await promPage.waitForTimeout(6000);

  const prometheusFile = path.join(
    output, "prometheus-targets.png"
  );

  await promPage.screenshot({
    path: prometheusFile,
    fullPage: true
  });

  const sha256 = file => crypto.createHash("sha256")
    .update(fs.readFileSync(file))
    .digest("hex");

  const proof = {
    captured_at_utc: new Date().toISOString(),
    dashboard_uid: dashboard.uid,
    dashboard_title: dashboard.title,
    panel_titles: panels,
    prometheus_healthy_canary_targets: healthy.length,
    screenshots: {
      "grafana-dashboard.png": sha256(grafanaFile),
      "prometheus-targets.png": sha256(prometheusFile)
    }
  };

  fs.writeFileSync(
    path.join(output, "capture-metadata.json"),
    JSON.stringify(proof, null, 2) + "\n"
  );

  console.log("=== SCREENSHOT EVIDENCE COMPLETE ===");
  console.log(JSON.stringify(proof, null, 2));

} finally {
  if (browser) await browser.close();
  for (const proc of processes) proc.kill();
}
