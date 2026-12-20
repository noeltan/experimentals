#!/usr/bin/env node
// Serves the shelf and a small API for adding records.
//
//   GET  /api/config     sign-in client ID, so the page knows adding is available
//   GET  /api/records    the sheet's rows, sorted, with covers from records.json and art-overrides.json
//   POST /api/records    add a row to the sheet (signed-in, allowed email only)
//   PATCH /api/records   edit one row in place, matched by # plus artist and title (same sign-in)
//   DELETE /api/records  remove one row from the sheet, matched the same way (same sign-in)
//   POST /api/identify   read a record from a photo with Claude (signed-in, allowed email only)
//   GET  /api/health     whether the sheet and Claude are reachable (no model call)
//
// The Google Sheet stays the source of truth. The service account the site runs as must be an
// Editor on the sheet. Claude is reached through Workload Identity Federation: the Cloud Run
// metadata server issues a Google identity token, and the SDK trades it for a short-lived
// Claude token. There is no API key.

import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { GoogleAuth, OAuth2Client } from "google-auth-library";
import Anthropic from "@anthropic-ai/sdk";
import { oidcFederationProvider } from "@anthropic-ai/sdk/lib/credentials/oidc-federation";

const env = process.env;
const PORT = Number(env.PORT) || 8080;
const SHEET_ID = env.SHEET_ID || ""; // set on the Cloud Run service, kept out of the repo
const CLIENT_ID = env.GOOGLE_CLIENT_ID || "";
const ALLOWED = new Set((env.ALLOWED_EMAILS || "").split(",").map(s => s.trim().toLowerCase()).filter(Boolean));
const MODEL = "claude-opus-5-5"; // reads record photos
const CATEGORIES = ["Japanese jazz", "Jazz", "Japanese pop, city pop & fusion", "Pop, R&B & indie", "Hip-hop, electronic & other", "Christmas"];
const STATIC = { "/": "index.html", "/index.html": "index.html", "/records.json": "records.json", "/art-overrides.json": "art-overrides.json" };
const TYPES = { html: "text/html; charset=utf-8", json: "application/json; charset=utf-8" };
const here = new URL(".", import.meta.url);

// ---------- sheet ----------
const google = new GoogleAuth({ scopes: ["https://www.googleapis.com/auth/spreadsheets"] });
async function sheets(path, opts = {}) {
  if (!SHEET_ID) throw new Error("SHEET_ID isn't set on the server");
  const client = await google.getClient();
  const res = await client.request({ url: `https://sheets.googleapis.com/v4/spreadsheets/${SHEET_ID}${path}`, ...opts });
  return res.data;
}
let tabInfo = null; // the first tab: { title, sheetId }
async function tab() {
  tabInfo ??= (await sheets("?fields=sheets.properties(title,sheetId)")).sheets[0].properties;
  return `'${tabInfo.title.replace(/'/g, "''")}'`;
}

// Same order as build.mjs output: artist without a leading "The", then title.
const collator = new Intl.Collator("en", { sensitivity: "base", numeric: true });
const sortKey = r => r.artist.replace(/^the\s+/i, "");
const byShelf = (a, b) => collator.compare(sortKey(a), sortKey(b)) || collator.compare(a.title, b.title);
const keyOf = r => `${r.artist}|${r.title}`;
const same = (a, b) => collator.compare(a, b) === 0;

async function artIndex() {
  const built = JSON.parse(await readFile(new URL("records.json", here), "utf8")).records;
  const overrides = JSON.parse(await readFile(new URL("art-overrides.json", here), "utf8"));
  const art = new Map(built.filter(r => r.art).map(r => [keyOf(r), { art: r.art, artSource: r.artSource }]));
  for (const [k, url] of Object.entries(overrides)) art.set(k, { art: url, artSource: "override" });
  return art;
}

let cache = null; // { at, header, records }

// The whole tab as the API returns it, plus the 1-based sheet row of values[0] and helpers.
async function readRaw() {
  const data = await sheets(`/values/${encodeURIComponent(await tab())}`);
  const values = data.values ?? [];
  const firstRow = Number(/[A-Z]+(\d+)/.exec(data.range?.split("!").pop() ?? "")?.[1] ?? 1);
  const header = (values[0] ?? []).map(h => h.trim());
  for (const name of ["#", "Artist", "Title", "Category", "Edition / notes", "Status"]) {
    if (!header.includes(name)) throw new Error(`Sheet has no "${name}" column`);
  }
  const col = name => header.indexOf(name);
  const cell = (row, name) => col(name) < 0 ? "" : (row[col(name)] ?? "").trim();
  const price = (row, name) => { const v = Number(cell(row, name).replace(/[^\d.]/g, "")); return v > 0 ? v : null; };
  const toRecord = row => ({
    n: Number(cell(row, "#")) || null,
    artist: cell(row, "Artist"), title: cell(row, "Title"), category: cell(row, "Category"),
    notes: cell(row, "Edition / notes"), status: cell(row, "Status"), about: cell(row, "About"),
    // Filled by the price research runs; the site only reads them.
    retail: price(row, "Retail price (SGD)"), inPrint: cell(row, "In print"), used: price(row, "Used value (SGD)"), pricesChecked: cell(row, "Prices checked"),
  });
  return { values, firstRow, header, col, cell, toRecord, sheetRow: i => firstRow + i };
}

// The index in `values` of the one row whose #, artist and title all match (a row without a #
// matches on artist and title alone), or -1 when none or several do. Rows are found by their
// contents, never by position, so sorting or editing the sheet meanwhile can't hit the wrong row.
function locate(raw, { n, artist, title }) {
  const hits = [];
  raw.values.forEach((row, i) => {
    if (i === 0 || !same(raw.cell(row, "Artist"), artist) || !same(raw.cell(row, "Title"), title)) return;
    if (n ? Number(raw.cell(row, "#")) === n : !Number(raw.cell(row, "#"))) hits.push(i);
  });
  return hits.length === 1 ? hits[0] : -1;
}

const colLetter = i => (i >= 26 ? colLetter(Math.floor(i / 26) - 1) : "") + String.fromCharCode(65 + i % 26);

// Adds an "About" header after the last column the first time a note is written.
async function ensureAboutColumn(raw) {
  if (raw.header.includes("About")) return raw;
  await sheets(`/values/${encodeURIComponent(`${await tab()}!${colLetter(raw.header.length)}${raw.firstRow}`)}`, {
    method: "PUT", params: { valueInputOption: "RAW" }, data: { values: [["About"]] },
  });
  return readRaw();
}

// Reads answer from memory. After a minute the copy is refreshed in the background, so a reader never
// waits on Google except on the very first read and right after a change made through the site.
let refreshing = null;
async function readSheet(fresh = false) {
  if (!fresh && cache) {
    if (Date.now() - cache.at > 60_000) refreshing ??= loadSheet().catch(e => console.error("sheet refresh:", e)).finally(() => { refreshing = null; });
    return cache;
  }
  return loadSheet();
}
async function loadSheet() {
  const raw = await readRaw();
  const art = await artIndex();
  const records = raw.values.slice(1)
    .map(raw.toRecord)
    .filter(r => r.artist && r.title)
    .map(r => ({ ...r, ...(art.get(keyOf(r)) ?? { art: null, artSource: null }) }))
    .sort(byShelf);
  cache = { at: Date.now(), header: raw.header, records };
  return cache;
}

// `keepN` restores a just-deleted row under its old number, if nothing has taken it since.
async function addRecord(input, keepN) {
  const { header, records } = await readSheet(true);
  const taken = new Set(records.map(r => r.n));
  const n = Number.isInteger(keepN) && keepN > 0 && !taken.has(keepN) ? keepN : Math.max(0, ...records.map(r => r.n ?? 0)) + 1;
  const rec = { n, ...input };
  const cells = { "#": String(n), Artist: rec.artist, Title: rec.title, Category: rec.category, "Edition / notes": rec.notes, Status: rec.status, About: rec.about ?? "" };
  await sheets(`/values/${encodeURIComponent(await tab())}:append`, {
    method: "POST",
    params: { valueInputOption: "RAW", insertDataOption: "INSERT_ROWS" },
    data: { values: [header.map(h => cells[h] ?? "")] },
  });
  cache = null;
  return rec;
}

async function deleteRecord(target) {
  const raw = await readRaw();
  const i = locate(raw, target);
  if (i < 0) return null;
  const startIndex = raw.sheetRow(i) - 1; // 0-based
  await sheets(":batchUpdate", {
    method: "POST",
    data: { requests: [{ deleteDimension: { range: { sheetId: tabInfo.sheetId, dimension: "ROWS", startIndex, endIndex: startIndex + 1 } } }] },
  });
  cache = null;
  return raw.toRecord(raw.values[i]);
}

// Rewrites the matched row's own columns; any other columns in the sheet keep their values.
async function editRecord(target, fields) {
  let raw = await readRaw();
  if (fields.about && !raw.header.includes("About")) raw = await ensureAboutColumn(raw);
  const i = locate(raw, target);
  if (i < 0) return null;
  const row = [...raw.values[i]];
  while (row.length < raw.header.length) row.push("");
  const set = { Artist: fields.artist, Title: fields.title, Category: fields.category, "Edition / notes": fields.notes, Status: fields.status, About: fields.about };
  for (const [name, v] of Object.entries(set)) if (v !== undefined && raw.col(name) >= 0) row[raw.col(name)] = v;
  const r = raw.sheetRow(i);
  await sheets(`/values/${encodeURIComponent(`${await tab()}!A${r}:${colLetter(raw.header.length - 1)}${r}`)}`, {
    method: "PUT", params: { valueInputOption: "RAW" }, data: { values: [row.slice(0, raw.header.length)] },
  });
  cache = null;
  return raw.toRecord(row);
}

// ---------- sign-in ----------
const oauth = new OAuth2Client();
async function signedInEmail(req) {
  const token = /^Bearer (.+)$/.exec(req.headers.authorization ?? "")?.[1];
  if (!token || !CLIENT_ID) return null;
  try {
    const p = (await oauth.verifyIdToken({ idToken: token, audience: CLIENT_ID })).getPayload();
    const email = p?.email_verified ? p.email.toLowerCase() : null;
    return email && ALLOWED.has(email) ? email : null;
  } catch { return null; }
}

// ---------- Claude ----------
const METADATA_TOKEN = "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity?audience=https://api.anthropic.com&format=full";
const claudeReady = ["ANTHROPIC_FEDERATION_RULE_ID", "ANTHROPIC_ORGANIZATION_ID", "ANTHROPIC_SERVICE_ACCOUNT_ID"].every(k => env[k]);
const claude = claudeReady ? new Anthropic({
  credentials: oidcFederationProvider({
    identityTokenProvider: async () => {
      const res = await fetch(METADATA_TOKEN, { headers: { "Metadata-Flavor": "Google" } });
      if (!res.ok) throw new Error(`metadata server ${res.status}`);
      return res.text();
    },
    federationRuleId: env.ANTHROPIC_FEDERATION_RULE_ID,
    organizationId: env.ANTHROPIC_ORGANIZATION_ID,
    serviceAccountId: env.ANTHROPIC_SERVICE_ACCOUNT_ID,
    workspaceId: env.ANTHROPIC_WORKSPACE_ID || undefined,
    baseURL: "https://api.anthropic.com",
    fetch,
  }),
}) : null;

const FIELD = { type: "object", additionalProperties: false, required: ["value", "confidence"],
  properties: { value: { type: "string" }, confidence: { type: "string", enum: ["high", "medium", "low"] } } };
const IDENTIFY_SCHEMA = {
  type: "object", additionalProperties: false,
  required: ["found", "artist", "title", "notes", "category", "seen"],
  properties: {
    found: { type: "boolean" },
    artist: FIELD, title: FIELD, notes: FIELD,
    category: { type: "string", enum: CATEGORIES },
    seen: { type: "string" },
  },
};

async function identify(image, mediaType, known) {
  const artists = [...new Set(known.map(r => r.artist))].join("; ");
  const prompt = `This is a photo of a vinyl record (front cover, spine, obi strip or label) from Noel's collection. Read it and fill in the record's details.

- artist and title: as printed on the record. For Japanese releases, use the romanised or English name if the record shows one, otherwise the Japanese text. If the artist is already in the collection, spell it the same way.
- notes: edition details you can see, such as label and catalogue number, year, coloured vinyl, "with obi", reissue, box set, 2LP. Keep it short. Leave the value empty if there is nothing.
- category: the best fit from the list.
- confidence for each field: high if clearly printed and legible, medium if partly visible or inferred, low if a guess.
- seen: one short sentence on what the photo shows.
- found: false if no record can be identified; then leave artist and title empty.

Artists already in the collection: ${artists}`;
  const res = await claude.beta.messages.create({
    model: MODEL,
    max_tokens: 4000,
    output_config: { effort: "medium", format: { type: "json_schema", schema: IDENTIFY_SCHEMA } },
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    messages: [{ role: "user", content: [
      { type: "image", source: { type: "base64", media_type: mediaType, data: image } },
      { type: "text", text: prompt },
    ] }],
  });
  if (res.stop_reason === "refusal") throw Object.assign(new Error("Claude declined to read this photo"), { status: 422 });
  if (res.stop_reason === "max_tokens") throw new Error("Claude's answer was cut off");
  const text = res.content.find(b => b.type === "text")?.text;
  if (!text) throw new Error("Claude returned no answer");
  return JSON.parse(text);
}

// ---------- validation ----------
const clean = (v, max) => typeof v === "string" ? v.replace(/\s+/g, " ").trim().slice(0, max) : "";
function validRecord(body) {
  const r = {
    artist: clean(body.artist, 200), title: clean(body.title, 300), notes: clean(body.notes, 500),
    category: clean(body.category, 100), status: body.status === "Check" ? "Check" : "Confirmed",
  };
  if (!r.artist || !r.title) return [null, "Artist and title are required"];
  if (!CATEGORIES.includes(r.category)) return [null, "Pick one of the categories"];
  if (typeof body.about === "string") r.about = clean(body.about, 900);
  return [r, null]; // rows are written with valueInputOption=RAW, so "=..." stays text, never a formula
}

// ---------- http ----------
function send(res, status, body, headers = {}) {
  const json = typeof body !== "string";
  res.writeHead(status, { "content-type": json ? TYPES.json : "text/plain; charset=utf-8", "cache-control": "no-store", ...headers });
  res.end(json ? JSON.stringify(body) : body);
}
async function readJSON(req, limit) {
  let size = 0; const chunks = [];
  for await (const c of req) { size += c.length; if (size > limit) throw Object.assign(new Error("Too large"), { status: 413 }); chunks.push(c); }
  try { return JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}"); }
  catch { throw Object.assign(new Error("Bad JSON"), { status: 400 }); }
}

let health = null;
async function checkHealth() {
  if (health && Date.now() - health.at < 300_000) return health;
  const out = { at: Date.now(), sheet: "ok", claude: claude ? "ok" : "not configured", signIn: CLIENT_ID && ALLOWED.size ? "ok" : "not configured" };
  try { out.records = (await readSheet()).records.length; } catch (e) { out.sheet = String(e.message || e); }
  if (claude) try { await claude.models.retrieve(MODEL); } catch (e) { out.claude = String(e.message || e); }
  return (health = out);
}

const routes = {
  "GET /api/config": async () => [200, { clientId: CLIENT_ID || null, identify: !!claude, categories: CATEGORIES }],
  "GET /api/health": async () => [200, await checkHealth()],
  "GET /api/records": async () => {
    const { records } = await readSheet();
    return [200, { built: new Date(cache.at).toISOString(), source: "sheet", records }];
  },
  "POST /api/records": async req => {
    if (!await signedInEmail(req)) return [401, { error: "Sign in with an allowed Google account" }];
    const body = await readJSON(req, 10_000);
    const [rec, err] = validRecord(body);
    if (err) return [400, { error: err }];
    const { records } = await readSheet(true);
    const dupe = records.find(r => same(r.artist, rec.artist) && same(r.title, rec.title));
    if (dupe && !body.force && !body.restore) return [409, { error: "Already on the shelf", existing: dupe }];
    return [201, { record: await addRecord(rec, body.restore) }];
  },
  "PATCH /api/records": async req => {
    if (!await signedInEmail(req)) return [401, { error: "Sign in with an allowed Google account" }];
    const body = await readJSON(req, 10_000);
    const m = body.match ?? {};
    const target = { n: Number.isInteger(m.n) ? m.n : null, artist: clean(m.artist, 200), title: clean(m.title, 300) };
    const [rec, err] = validRecord(body);
    if (err) return [400, { error: err }];
    if (!target.artist || !target.title) return [400, { error: "Say which record to edit" }];
    const { records } = await readSheet(true);
    const renamed = !same(rec.artist, target.artist) || !same(rec.title, target.title);
    const dupe = renamed && records.find(r => same(r.artist, rec.artist) && same(r.title, rec.title));
    if (dupe && !body.force) return [409, { error: "Already on the shelf", existing: dupe }];
    const record = await editRecord(target, rec);
    if (!record) return [404, { error: "That record isn't in the sheet any more, or more than one row matches it" }];
    return [200, { record }];
  },
  "DELETE /api/records": async req => {
    if (!await signedInEmail(req)) return [401, { error: "Sign in with an allowed Google account" }];
    const body = await readJSON(req, 10_000);
    const target = { n: Number.isInteger(body.n) ? body.n : null, artist: clean(body.artist, 200), title: clean(body.title, 300) };
    if (!target.artist || !target.title) return [400, { error: "Say which record to delete" }];
    const removed = await deleteRecord(target);
    if (!removed) return [404, { error: "That record isn't in the sheet any more, or more than one row matches it" }];
    return [200, { removed }];
  },
  "POST /api/identify": async req => {
    if (!await signedInEmail(req)) return [401, { error: "Sign in with an allowed Google account" }];
    if (!claude) return [503, { error: "Photo reading isn't set up on this server" }];
    const body = await readJSON(req, 8_000_000);
    const mediaType = ["image/jpeg", "image/png", "image/webp"].includes(body.mediaType) ? body.mediaType : null;
    if (!mediaType || typeof body.image !== "string" || !body.image) return [400, { error: "Send a JPEG, PNG or WebP image" }];
    const { records } = await readSheet();
    return [200, await identify(body.image, mediaType, records)];
  },
};

createServer(async (req, res) => {
  const path = new URL(req.url, "http://x").pathname;
  try {
    const route = routes[`${req.method} ${path}`];
    if (route) { const [status, body] = await route(req); return send(res, status, body); }
    if (path.startsWith("/api/")) return send(res, 404, { error: "Not found" });
    const file = STATIC[path];
    if (!file || !["GET", "HEAD"].includes(req.method)) return send(res, 404, "Not found");
    const data = await readFile(new URL(file, here));
    res.writeHead(200, { "content-type": TYPES[file.split(".").pop()], "cache-control": "no-cache" });
    res.end(req.method === "HEAD" ? undefined : data);
  } catch (e) {
    const status = e.status ?? (e instanceof Anthropic.APIError ? 502 : 500);
    console.error(`${req.method} ${path}:`, e);
    if (!res.headersSent) send(res, status, { error: status >= 500 ? "Something went wrong on the server" : e.message });
  }
}).listen(PORT, () => {
  console.log(`vinyl shelf on :${PORT}`);
  readSheet().catch(e => console.error("first sheet read:", e)); // warm the copy before the first visitor
});
