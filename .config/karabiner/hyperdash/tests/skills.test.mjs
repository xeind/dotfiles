// Run with: node --test hyperdash/tests/skills.test.mjs
// Tests the Skills page model and real Chrome DOM: fixed height for missing/0/1/60 items and no match,
// two-line rows, filter in the status line, Enter and click copy, Esc order, and footer width <= 326 px.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import vm from "node:vm";

const chrome = process.env.HYPERDASH_TEST_CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const html = readFileSync(new URL("../index.html", import.meta.url), "utf8");

function loadModel() {
  const match = /<script id="hyperdash-model">([\s\S]*?)<\/script>/.exec(html);
  assert.ok(match, "hyperdash-model script block not found");
  const ctx = {};
  vm.runInNewContext(match[1], ctx);
  return ctx.HyperdashModel;
}

const M = loadModel();

test("skills model: normalizeSkills, filterSkills, and routeKey", () => {
  assert.equal(M.normalizeSkills(null), null);
  assert.equal(M.normalizeSkills({ groups: "bad" }), null);
  const raw = {
    groups: [
      {
        name: "Think",
        items: [
          { call: "/think handoff", skill: "think", line: "A handoff document for the next agent session" },
          { call: "/think better", skill: "think", line: "A deeper version of a prompt" },
        ],
      },
      { name: "Empty", items: [] },
      { name: "Other", items: [{ call: "/rex", skill: "rex", line: "Use the rex CLI" }] },
    ],
  };
  const norm = M.normalizeSkills(raw);
  assert.equal(norm.groups.length, 2);

  const plain = (v) => JSON.parse(JSON.stringify(v));
  assert.equal(M.filterSkills(norm, "").items.length, 3);
  assert.deepEqual(plain(M.filterSkills(norm, "handoff").items.map((i) => i.call)), ["/think handoff"]);
  assert.deepEqual(plain(M.filterSkills(norm, "CLI").items.map((i) => i.call)), ["/rex"]);
  assert.deepEqual(plain(M.filterSkills(norm, "zzz-none").items), []);

  const base = {
    page: null, layer: null, highlight: null, selected: null, group: null,
    aboutOpen: false, pickerOpen: false, evidence: null, skillsFilter: "",
    activityMode: "day", interval: null, layers: ["b", "o"], heatHas: () => false, controlFocused: false,
  };
  assert.deepEqual(plain(M.routeKey(base, { key: "k" })), { type: "openPage", page: "skills" });

  const onSkills = { ...base, page: "skills" };
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "ArrowDown" })), { type: "moveSkill", step: 1 });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "ArrowUp" })), { type: "moveSkill", step: -1 });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "Enter" })), { type: "copySkill" });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "h" })), { type: "typeSkillFilter", char: "h" });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "Backspace" })), { type: "backspaceSkillFilter" });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "Escape" })), { type: "back" });
  assert.deepEqual(plain(M.routeKey({ ...onSkills, skillsFilter: "han" }, { key: "Escape" })), { type: "clearSkillsFilter" });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "ArrowRight" })), { type: "stepSkillGroup", step: 1 });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "ArrowLeft" })), { type: "stepSkillGroup", step: -1 });
  assert.deepEqual(plain(M.routeKey(onSkills, { key: "s", ctrlKey: true })), { type: "cycleSkillSort" });
  assert.equal(M.routeKey({ ...onSkills, skillInputFocused: true }, { key: "ArrowLeft" }), null);

  assert.equal(M.normalizeSkillUsage(null), null);
  assert.equal(M.normalizeSkillUsage({ version: 2, skills: {} }), null);
  const usage = M.normalizeSkillUsage({
    version: 1,
    skills: {
      handoff: { typed: { "2026-10-15": 3, "2026-10-01": 1 }, auto: { "2026-10-15": 2 } },
    },
  });
  const sum = M.summarizeSkillUsage(usage, "handoff", "2026-10-15T15:00:00");
  assert.equal(sum.total, 6);
  assert.equal(sum.typed, 4);
  assert.equal(sum.auto, 2);
  assert.equal(sum.weeks.length, 12);
  assert.equal(sum.weeks[11].total, 5);
  assert.equal(sum.weeks[9].total, 1);
});

const PROBE = `(() => {
  const posted = [];
  window.webkit = { messageHandlers: { dashboard: { postMessage: (m) => posted.push(m) } } };
  const press = (key) => document.dispatchEvent(new KeyboardEvent("keydown", { key, bubbles: true }));
  const settle = () => { for (const a of document.getAnimations()) a.finish(); };
  const makeSkills = (count) => ({
    groups: count === 0 ? [] : [
      {
        name: "Think",
        items: Array.from({ length: Math.min(count, 2) }, (_, i) => ({
          call: i === 0 ? "/think handoff" : "/think better",
          skill: "think",
          line: i === 0 ? "A handoff document for the next agent session" : "A deeper version of a prompt",
        })),
      },
      ...(count > 2 ? [{
        name: "UI",
        items: Array.from({ length: count - 2 }, (_, i) => ({
          call: "/ui-craft route-" + (i + 1),
          skill: "ui-craft",
          line: "Craft rule number " + (i + 1) + " for UI work",
        })),
      }] : []),
    ],
  });

  hyperdash.reset({ generation: 1, bindings: [{ layer: "b", key: "x", label: "x.com" }], text: "2026-10-15T10:00:00 b x\\n", offset: 24, skills: null });
  hyperdash.open({ now: "2026-10-15T15:00:00" });

  // Open Skills with missing INDEX.json.
  press("k");
  settle();
  const title = document.getElementById("title").textContent;
  const hMissing = document.body.scrollHeight;
  const statusMissing = document.getElementById("status").textContent;
  const emptyMissing = document.querySelector("#skills .skill-empty")?.textContent;

  // 0 items
  hyperdash.setSkills(makeSkills(0));
  const hZero = document.body.scrollHeight;
  const emptyZero = document.querySelector("#skills .skill-empty")?.textContent;

  // 1 item
  hyperdash.setSkills(makeSkills(1));
  const hOne = document.body.scrollHeight;
  const countOne = document.getElementById("updated-label").textContent;

  // 60 items
  hyperdash.setSkills(makeSkills(60));
  const hSixty = document.body.scrollHeight;
  const countSixty = document.getElementById("updated-label").textContent;

  // Check two-line row layout, width inside 328 px, and ZERO horizontal overflow across all containers.
  const firstRow = document.querySelector(".skill-row");
  const callRect = firstRow.querySelector(".skill-call").getBoundingClientRect();
  const lineRect = firstRow.querySelector(".skill-line").getBoundingClientRect();
  const twoLine = lineRect.top >= callRect.bottom - 0.5;
  const rowWidth = firstRow.getBoundingClientRect().width;
  const hOverflows = ["#card", "#skills-page", "#skill-search", "#skill-tabs", "#skills", "#status", "#footer"]
    .map((sel) => {
      const el = document.querySelector(sel);
      return [sel, el.scrollWidth - el.clientWidth];
    })
    .filter(([, diff]) => diff > 0);

  // Footer width without filter (ESC BACK).
  const footer = document.getElementById("footer");
  const footerWidthBack = Math.max(footer.scrollWidth, footer.getBoundingClientRect().width);
  const footerBoxWidth = footer.getBoundingClientRect().width;

  // ArrowDown moves selection, Enter copies it and shows inline COPIED badge.
  press("ArrowDown");
  const selectedAfterDown = document.querySelector(".skill-row.selected")?.dataset.call;
  press("Enter");
  const copiedByEnter = posted.filter((m) => m.action === "copy").map((m) => m.text);
  const statusAfterEnter = document.getElementById("status").textContent;
  const badgeAfterEnter = document.querySelector(".skill-row.selected .skill-badge.copied")?.textContent;

  // Opens per tab on the first group (Think: 2 items); ArrowRight switches to UI (58 items); ArrowLeft returns to Think.
  const activeTabInitial = document.querySelector('.skill-tab[aria-pressed="true"]')?.dataset.group;
  const countGroupThink = document.querySelectorAll(".skill-row").length;
  press("ArrowRight");
  const activeTabUI = document.querySelector('.skill-tab[aria-pressed="true"]')?.dataset.group;
  const countGroupUI = document.querySelectorAll(".skill-row").length;
  press("ArrowLeft");

  // Click copies clicked row.
  const firstBtn = document.querySelector('.skill-row[data-call="/think handoff"]');
  firstBtn.click();
  const copiedByClick = posted.filter((m) => m.action === "copy").map((m) => m.text);
  const statusAfterClick = document.getElementById("status").textContent;

  // Typing filters across all tabs; Backspace edits; search input and status line stay synced; footer width with ESC CLEAR.
  for (const ch of "hand") press(ch);
  const inputValFiltered = document.getElementById("skill-input").value;
  const filteredCalls = [...document.querySelectorAll(".skill-row")].map((n) => n.dataset.call);
  const statusFiltered = document.getElementById("status").textContent;
  const countFiltered = document.getElementById("updated-label").textContent;
  const hFiltered = document.body.scrollHeight;
  const footerWidthClear = Math.max(footer.scrollWidth, footer.getBoundingClientRect().width);

  // Backspace then non-matching filter -> "No matching skills" at same height.
  press("Backspace");
  const statusAfterBackspace = document.getElementById("status").textContent;
  for (const ch of "zzzz") press(ch);
  const noMatchText = document.querySelector("#skills .skill-empty")?.textContent;
  const hNoMatch = document.body.scrollHeight;

  // First Esc clears filter back to active tab (Think: 2 items); second Esc returns to Overview.
  press("Escape");
  const titleAfterEsc1 = document.getElementById("title").textContent;
  const countAfterEsc1 = document.querySelectorAll(".skill-row").length;

  // Usage missing: no .skill-count rendered; setting usage shows 12-week strip + count at the same height.
  const countsWithoutUsage = document.querySelectorAll(".skill-count").length;
  hyperdash.setSkillUsage({
    version: 1,
    skills: {
      think: { typed: { "2026-10-15": 4 }, auto: { "2026-10-14": 2 } },
    },
  });
  const hWithUsage = document.body.scrollHeight;
  const countsWithUsage = document.querySelectorAll(".skill-count").length;
  const weeksInFirstRow = document.querySelectorAll(".skill-row .skill-wk").length;
  const statusWithUsage = document.getElementById("status").textContent;

  // Sort toggle via Ctrl+S: name -> most -> never -> name (footer stays <= 326 px).
  const sortBtn = () => document.querySelector('#footer button[data-page="skillSort"]');
  const sortInitial = sortBtn()?.textContent;
  document.dispatchEvent(new KeyboardEvent("keydown", { key: "s", ctrlKey: true, bubbles: true }));
  const sortMost = sortBtn()?.textContent;
  document.dispatchEvent(new KeyboardEvent("keydown", { key: "s", ctrlKey: true, bubbles: true }));
  const sortNever = sortBtn()?.textContent;
  const footerWidthNever = Math.max(footer.scrollWidth, footer.getBoundingClientRect().width);
  const countNeverThink = document.querySelectorAll(".skill-row").length;
  sortBtn().click();
  const sortBackName = sortBtn()?.textContent;

  press("Escape");
  const titleAfterEsc2 = document.getElementById("title").textContent;

  document.getElementById("probe-out").textContent = JSON.stringify({
    title, heights: { hMissing, hZero, hOne, hSixty, hFiltered, hNoMatch, hWithUsage },
    statusMissing, emptyMissing, emptyZero, countOne, countSixty,
    twoLine, rowWidth, hOverflows, footerWidthBack, footerWidthClear, footerWidthNever, footerBoxWidth,
    selectedAfterDown, copiedByEnter, statusAfterEnter, badgeAfterEnter,
    activeTabInitial, countGroupThink, activeTabUI, countGroupUI,
    copiedByClick, statusAfterClick, inputValFiltered,
    filteredCalls, statusFiltered, countFiltered, statusAfterBackspace, noMatchText,
    titleAfterEsc1, countAfterEsc1, titleAfterEsc2,
    countsWithoutUsage, countsWithUsage, weeksInFirstRow, statusWithUsage,
    sortInitial, sortMost, sortNever, countNeverThink, sortBackName,
  });
})();`;

test("skills page DOM: fixed height, two-line rows, filter, copy, Esc order, footer width", {
  skip: !existsSync(chrome) && "Chrome not found (set HYPERDASH_TEST_CHROME)",
  timeout: 120000,
}, () => {
  const dir = mkdtempSync(join(tmpdir(), "hyperdash-skills-"));
  const file = join(dir, "page.html");
  writeFileSync(file, `${html.replace(/<\/body>\s*<\/html>\s*$/, "")}<pre id="probe-out"></pre><script>${PROBE}</script></body></html>\n`);
  const run = spawnSync(chrome, ["--headless=new", "--disable-gpu", "--virtual-time-budget=15000", "--window-size=408,1000", "--dump-dom", `file://${file}`], { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  const match = /<pre id="probe-out">([\s\S]*?)<\/pre>/.exec(run.stdout || "");
  assert.ok(match, "the probe wrote no result: " + (run.stderr || "").slice(0, 400));
  const out = JSON.parse(match[1].replace(/&quot;/g, '"').replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">"));

  assert.equal(out.title, "Skills");
  const uniqueHeights = new Set(Object.values(out.heights));
  assert.equal(uniqueHeights.size, 1, `Skills page height changed: ${JSON.stringify(out.heights)}`);
  const h = out.heights.hSixty;
  assert.equal(h % 4, 0, `Skills page height ${h} px is not on the 4 px rhythm`);

  assert.match(out.statusMissing, /missing or invalid/i);
  assert.equal(out.emptyZero, "No matching skills");
  assert.equal(out.countOne, "1 SKILL");
  assert.equal(out.countSixty, "60 SKILLS");

  assert.equal(out.twoLine, true, "skill call and line must stack on two lines");
  assert.ok(out.rowWidth <= 328, `skill row width ${out.rowWidth} exceeded 328 px`);
  assert.deepEqual(out.hOverflows, [], `horizontal overflow detected: ${JSON.stringify(out.hOverflows)}`);
  assert.ok(out.footerWidthBack <= 326, `Skills footer (ESC BACK) ${out.footerWidthBack} px exceeded 326 px`);
  assert.ok(out.footerWidthClear <= 326, `Skills footer (ESC CLEAR) ${out.footerWidthClear} px exceeded 326 px`);

  assert.equal(out.selectedAfterDown, "/think better");
  assert.deepEqual(out.copiedByEnter, ["/think better"]);
  assert.equal(out.statusAfterEnter, "Copied /think better");
  assert.equal(out.badgeAfterEnter, "COPIED");
  assert.equal(out.activeTabInitial, "Think");
  assert.equal(out.countGroupThink, 2);
  assert.equal(out.activeTabUI, "UI");
  assert.equal(out.countGroupUI, 58);
  assert.deepEqual(out.copiedByClick, ["/think better", "/think handoff"]);
  assert.equal(out.statusAfterClick, "Copied /think handoff");
  assert.equal(out.inputValFiltered, "hand");

  assert.deepEqual(out.filteredCalls, ["/think handoff"]);
  assert.equal(out.statusFiltered, "Filter: hand");
  assert.equal(out.countFiltered, "1 OF 60");
  assert.equal(out.statusAfterBackspace, "Filter: han");
  assert.equal(out.noMatchText, "No matching skills");

  assert.equal(out.titleAfterEsc1, "Skills");
  assert.equal(out.countAfterEsc1, 2);
  assert.equal(out.titleAfterEsc2, "hyperdash");

  assert.equal(out.countsWithoutUsage, 0);
  assert.equal(out.countsWithUsage, 2);
  assert.equal(out.weeksInFirstRow, 24); // 12 weeks * 2 visible rows
  assert.equal(out.statusWithUsage, "6 uses · 4 typed · 2 auto");
  assert.match(out.sortInitial, /name/i);
  assert.match(out.sortMost, /most/i);
  assert.match(out.sortNever, /never/i);
  assert.equal(out.countNeverThink, 0);
  assert.match(out.sortBackName, /name/i);
  assert.ok(out.footerWidthNever <= 326, `Skills footer (NEVER) ${out.footerWidthNever} px exceeded 326 px`);
});
