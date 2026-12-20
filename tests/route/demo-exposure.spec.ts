import { test, expect } from "@playwright/test";
import { randomUUID } from "node:crypto";
import { mkdirSync, writeFileSync } from "node:fs";
import * as http from "node:http";
import * as https from "node:https";

// What the public demo shows of itself, through its edge (config/edge/): only Contrast's page and API answer, the
// edge's own limits hold for the routes that work a plan out, and nothing a visitor reads names an address inside the
// demo's host. Run against the edge (CONTRAST_BASE_URL, as playwright.config.ts reads it): the staging hostname, or an
// edge reached with no tunnel, where each client container names itself with CONTRAST_CLIENT_INDEX and
// CONTRAST_GATEWAY_URL gives the gateway's own address as a client would try it.
//
// "public paths": the instance's own portals, its other applications and the dashboard's application answer the edge's
// 404, never a page of the instance; the page and the API's health answer from the instance. "routes that work a plan
// out": a run of plan refreshes is cut short by the edge's limit for those routes, which the packs read and both
// previews share, while a read of health still passes. "task messages": every task a visitor reads gives the page's
// address as a path under the demo's own address, never an address with a host. The last needs demo mode; on a
// local install it is skipped and says why.

const throughEdge = (process.env.CONTRAST_BASE_URL || "") !== "";
const baseURL =
  process.env.CONTRAST_BASE_URL ||
  `http://localhost:${process.env.CONTRAST_WEB_PORT || "8080"}/contrast/`;
const origin = new URL(baseURL).origin;
const direct = (process.env.CONTRAST_CLIENT_INDEX || "") !== "";

// The edge's own words, exactly as it answers them.
const NOTHING_HERE =
  '<p>There is nothing to see at this address: the demo is at <a href="/contrast/">/contrast/</a>.</p>';
const TOO_MANY =
  "Too many requests from your address: wait a few seconds and try again.";

interface Answer {
  status: number;
  headers: http.IncomingHttpHeaders;
  body: string;
}

// One request with the path exactly as written, redirects not followed.
function send(
  method: string,
  path: string,
  headers: Record<string, string> = {},
  body?: string,
): Promise<Answer> {
  const url = new URL(origin);
  const open: typeof http.request =
    url.protocol === "https:" ? https.request : http.request;
  return new Promise((resolve, reject) => {
    const req = open(
      {
        host: url.hostname,
        port: url.port || undefined,
        method,
        path,
        headers,
        agent: false,
      },
      (res) => {
        const parts: Buffer[] = [];
        res.on("data", (c: Buffer) => parts.push(c));
        res.on("end", () =>
          resolve({
            status: res.statusCode ?? 0,
            headers: res.headers,
            body: Buffer.concat(parts).toString("utf8"),
          }),
        );
        res.on("error", reject);
      },
    );
    req.setTimeout(30_000, () =>
      req.destroy(new Error(`no answer to ${method} ${path} within 30 s`)),
    );
    req.on("error", reject);
    req.end(body);
  });
}

const header = (a: Answer, name: string) => {
  const v = a.headers[name.toLowerCase()];
  return Array.isArray(v) ? v.join(", ") : (v ?? "");
};

const json = (a: Answer) => {
  try {
    return JSON.parse(a.body);
  } catch {
    return null;
  }
};

async function demoMode(): Promise<boolean> {
  const body = json(await send("GET", "/contrast/api/v1/health/ready"));
  const mode = body?.checks?.find((c: { id: string }) => c.id === "mode")?.mode;
  return mode?.demo === true;
}

// What the instance's own pages are known by: none of it may reach a visitor through the edge.
const INSTANCE_PAGE =
  /InterSystems|Management Portal|CSPSESSIONID|IRIS|Atelier|ensemble/i;

test("public paths", async ({}, testInfo) => {
  test.skip(
    testInfo.project.name === "phone",
    "Plain requests: checked once, in the desktop project.",
  );
  test.skip(
    !throughEdge,
    "Run through the demo's edge: set CONTRAST_BASE_URL. A local install has no edge in front of it.",
  );

  const wrong: string[] = [];
  for (const path of [
    "/csp/sys/",
    "/csp/sc/",
    "/api/SC/scmodel/v1/objects",
    "/api/atelier/",
    "/contrast/bi/",
  ]) {
    const a = await send("GET", path);
    if (a.status !== 404)
      wrong.push(`GET ${path}: answered ${a.status}, not 404`);
    if (a.body.trim() !== NOTHING_HERE)
      wrong.push(
        `GET ${path}: answered something other than the edge's sentence: ${a.body.slice(0, 120)}`,
      );
    if (
      INSTANCE_PAGE.test(a.body) ||
      /CSPSESSIONID/i.test(header(a, "set-cookie"))
    )
      wrong.push(`GET ${path}: an answer of the instance's own`);
  }

  const page = await send("GET", "/contrast/");
  if (page.status !== 200)
    wrong.push(`GET /contrast/: answered ${page.status}, not 200`);
  if (!header(page, "content-type").startsWith("text/html"))
    wrong.push(`GET /contrast/: sent as ${header(page, "content-type")}`);
  // The edge serves no file: the page, its title and its root, comes from the instance.
  if (
    !page.body.includes("<title>Contrast</title>") ||
    !page.body.includes('<div id="root">')
  )
    wrong.push("GET /contrast/: not Contrast's page");

  const live = await send("GET", "/contrast/api/v1/health/live");
  if (live.status !== 200)
    wrong.push(
      `GET /contrast/api/v1/health/live: answered ${live.status}, not 200`,
    );
  if (typeof json(live)?.state !== "string")
    wrong.push("GET /contrast/api/v1/health/live: no state in the answer");

  // No answer names the gateway, the address the edge passes requests on to.
  const gateway = process.env.CONTRAST_GATEWAY_URL
    ? new URL(process.env.CONTRAST_GATEWAY_URL).host
    : "";
  if (gateway !== "") {
    const ready = await send("GET", "/contrast/api/v1/health/ready");
    for (const [what, a] of [
      ["the page", page],
      ["health", live],
      ["readiness", ready],
    ] as const) {
      const seen = JSON.stringify(a.headers) + a.body;
      if (seen.includes(gateway))
        wrong.push(`${what} names the gateway's address ${gateway}`);
    }
  }
  expect(wrong, "answers that show more than the page and the API").toEqual([]);
});

test("routes that work a plan out", async ({}, testInfo) => {
  test.skip(
    testInfo.project.name === "phone",
    "Plain requests: checked once, in the desktop project.",
  );
  test.skip(
    !direct,
    "Run in the client containers of an edge reached with no tunnel, each named by CONTRAST_CLIENT_INDEX: a tunnel may answer a run of requests first.",
  );
  test.setTimeout(60_000);

  // The allowance of the routes that work a plan out is back in full after 20 s with no such request.
  await new Promise((done) => setTimeout(done, 21_000));
  // Sent with no visitor's cookie and without the header a change needs: the instance refuses each one before any
  // work, so the run costs the instance nothing; only the edge's limit tells them apart.
  const refreshes: Answer[] = [];
  for (let i = 0; i < 16; i++)
    refreshes.push(
      await send(
        "POST",
        "/contrast/api/v1/plan/refresh",
        { "Content-Type": "application/json" },
        "{}",
      ),
    );
  const packs = await send(
    "GET",
    "/contrast/api/v1/shortages/se-1-PART001-1/packs",
  );
  const preview = await send(
    "POST",
    "/contrast/api/v1/releases/preview",
    { "Content-Type": "application/json" },
    "{}",
  );
  const receipt = await send(
    "POST",
    "/contrast/api/v1/receipts/preview",
    { "Content-Type": "application/json" },
    "{}",
  );
  const live = await send("GET", "/contrast/api/v1/health/live");

  const busy = refreshes.filter(
    (a) => a.status === 429 && a.body.trim() === TOO_MANY,
  );
  const passed = refreshes.filter((a) => a.status !== 429);
  testInfo.annotations.push({
    type: "plan refreshes",
    description: `16 in a row: ${passed.length} answered by the instance (${[...new Set(passed.map((a) => a.status))].join(", ")}), ${busy.length} answered 429 by the edge`,
  });
  expect(
    passed.length,
    "16 plan refreshes in a row: the ones the edge passes on (10 more than the first, at 30 a minute)",
  ).toBeGreaterThanOrEqual(11);
  expect(
    passed.length,
    "16 plan refreshes in a row: the ones the edge passes on",
  ).toBeLessThanOrEqual(12);
  expect(busy.length + passed.length, "the others answer the edge's 429").toBe(
    16,
  );
  expect(
    header(busy[0], "retry-after"),
    "the edge's 429 says when to try again",
  ).toBe("10");
  for (const [what, a] of [
    ["a packs read", packs],
    ["a release preview", preview],
    ["a receipt preview", receipt],
  ] as const) {
    expect(
      `${a.status} ${a.body.trim()}`,
      `then ${what}, under the same limit`,
    ).toBe(`429 ${TOO_MANY}`);
  }
  expect(live.status, "then a read of health, under no limit of its own").toBe(
    200,
  );
});

// The visitor "task messages" made: the demo lets one address make a limited number of new visitors an hour, so the
// test after it reads that visitor's workspace when it may not make one of its own.
let visitorOfTheTasks = "";

interface Task {
  taskId: string;
  kind: string;
  message: string;
  belongsTo: { episodeId?: string; releaseId?: string };
}

test("task messages", async ({}, testInfo) => {
  test.skip(
    testInfo.project.name === "phone",
    "Plain requests: checked once, in the desktop project.",
  );
  test.setTimeout(360_000);
  test.skip(
    !(await demoMode()),
    "The task messages of the public demo: this start is a local install, whose messages give the page's address.",
  );

  // A visitor of its own: the cookie is kept by hand, since a browser keeps the demo's Secure cookie over HTTPS only.
  const created = await send(
    "POST",
    "/contrast/api/v1/workspace",
    { "X-Contrast-Request": "1", "Content-Type": "application/json" },
    "{}",
  );
  expect(created.status, `a new visitor: ${created.body.slice(0, 200)}`).toBe(
    201,
  );
  const cookie =
    header(created, "set-cookie").match(/contrast_visitor=[^;]+/)?.[0] ?? "";
  expect(cookie, "the visitor's cookie").not.toBe("");
  visitorOfTheTasks = cookie;
  const generation = String(json(created)?.context?.generation ?? "");
  const asVisitor = { Cookie: cookie };

  // The last answer of each read of the tasks, kept for the evidence.
  const answers: Record<string, string> = {};
  const tasksOf = async (scenario: string) => {
    const a = await send("GET", `/contrast/api/v1/tasks${scenario}`, asVisitor);
    expect(a.status, `the tasks of ${scenario || "the visitor"}`).toBe(200);
    answers[`GET /contrast/api/v1/tasks${scenario}`] = a.body;
    return (json(a)?.items ?? []) as Task[];
  };
  const all = async () => [
    ...(await tasksOf("")),
    ...(await tasksOf("?scenario=base")),
  ];

  // The tasks the start has made already, with a decision task on a shortage, else one asked for: the visitor's first
  // shortage is analysed.
  let seen = await all();
  if (!seen.some((t) => t.kind === "shortage_decision")) {
    const list = json(
      await send("GET", "/contrast/api/v1/shortages", asVisitor),
    );
    const episodeId: string = list?.items?.[0]?.episodeId ?? "";
    expect(episodeId, "a shortage on the visitor's board").not.toBe("");
    const analysed = await send(
      "POST",
      `/contrast/api/v1/shortages/${encodeURIComponent(episodeId)}/analyse`,
      {
        ...asVisitor,
        "X-Contrast-Request": "1",
        "Idempotency-Key": randomUUID(),
        "X-Contrast-Generation": generation,
        "Content-Type": "application/json",
      },
      "{}",
    );
    testInfo.annotations.push({
      type: "analysis",
      description: `${episodeId}: ${analysed.status}`,
    });
    expect(
      [200, 202, 409],
      `the analysis of ${episodeId}: ${analysed.body.slice(0, 200)}`,
    ).toContain(analysed.status);
    await expect
      .poll(
        async () =>
          (seen = await all()).some((t) => t.kind === "shortage_decision"),
        {
          message: "a decision task on a shortage",
          timeout: 300_000,
          intervals: [5_000],
        },
      )
      .toBe(true);
  }

  const lines: string[] = [];
  for (const t of seen)
    lines.push(`${t.kind} ${t.taskId}: ${t.message.split("\n").join(" | ")}`);
  mkdirSync(testInfo.outputDir, { recursive: true });
  writeFileSync(
    testInfo.outputPath("tasks.txt"),
    [
      ...lines,
      "",
      ...Object.entries(answers).map(([read, body]) => `${read}\n${body}\n`),
    ].join("\n"),
  );
  for (const t of seen) {
    expect(t.message, `task ${t.taskId}: no address with a host`).not.toContain(
      "://",
    );
    if (t.kind === "shortage_decision") {
      expect(
        t.message.split("\n")[0],
        `task ${t.taskId}: where the decision is made`,
      ).toBe(
        `Decide on Contrast's page: /contrast/#/shortages/${t.belongsTo.episodeId}`,
      );
    } else if (t.kind === "packing") {
      expect(
        t.message.split("\n")[0],
        `task ${t.taskId}: where the packing list is`,
      ).toMatch(
        new RegExp(
          `\\. Packing list: /contrast/#/releases/${t.belongsTo.releaseId}/packing$`,
        ),
      );
    } else if (t.kind === "humidity_decision") {
      expect(
        t.message.split("\n")[1],
        `task ${t.taskId}: where the decision is made`,
      ).toBe(
        "Decide on Contrast's page whether the stock that may have been exposed is inspected: /contrast/ (the humidity alert on the board).",
      );
    }
  }
  testInfo.annotations.push({
    type: "task messages",
    description: lines.join(" || "),
  });
});

// The worklist's own sign-in is a local install's: on the public demo no answer of the workspace carries it, for a
// visitor or for the shared view, and neither the answers nor the page name its user. A visitor is made where the demo
// can tell where the request came from (through its edge), or, where the demo refuses this address a second new
// visitor, the visitor the task messages were read for is read again; the shared view is read either way.
test("no worklist sign-in on the demo", async ({}, testInfo) => {
  test.skip(
    testInfo.project.name === "phone",
    "Plain requests: checked once, in the desktop project.",
  );
  test.skip(
    !(await demoMode()),
    "The public demo's answers: this start is a local install, which gives the worklist's sign-in beside its link.",
  );
  // Straight to the instance, with no edge in front, the request names its client as the edge would.
  const client: Record<string, string> = throughEdge ? {} : { "X-Forwarded-For": "198.51.100.23" };
  const created = await send(
    "POST",
    "/contrast/api/v1/workspace",
    { ...client, "X-Contrast-Request": "1", "Content-Type": "application/json" },
    "{}",
  );
  const cookie =
    header(created, "set-cookie").match(/contrast_visitor=[^;]+/)?.[0] ?? "";
  const answers: [string, Answer][] = [
    ["POST /workspace", created],
    ["GET /workspace, the shared view", await send("GET", "/contrast/api/v1/workspace", client)],
  ];
  if (cookie !== "")
    answers.push([
      "GET /workspace, the visitor's",
      await send("GET", "/contrast/api/v1/workspace", { ...client, Cookie: cookie }),
    ]);
  else if (visitorOfTheTasks !== "")
    answers.push([
      "GET /workspace, the visitor of the task messages",
      await send("GET", "/contrast/api/v1/workspace", { ...client, Cookie: visitorOfTheTasks }),
    ]);
  testInfo.annotations.push({
    type: "answers",
    description: answers.map(([who, a]) => `${who}: ${a.status}`).join("; "),
  });
  const wrong: string[] = [];
  let read = 0;
  for (const [who, answer] of answers) {
    const body = json(answer);
    if (body?.mode === "demo") read += 1;
    if (body !== null && typeof body === "object" && "worklistSignIn" in body)
      wrong.push(`${who}: carries worklistSignIn`);
    if (answer.body.includes("contrast_worklist"))
      wrong.push(`${who}: names contrast_worklist`);
    if (body?.links?.worklist != null)
      wrong.push(`${who}: links the worklist`);
  }
  const page = await send("GET", "/contrast/");
  if (page.body.includes("contrast_worklist"))
    wrong.push("GET /contrast/: names contrast_worklist");
  expect(read, "at least one answer of the demo's workspace was read").toBeGreaterThan(0);
  expect(wrong, "the worklist's sign-in on the demo").toEqual([]);
});
