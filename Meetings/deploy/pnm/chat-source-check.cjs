// Private isolated Chromium fixture only. Run in meet-pnm-private-dec20 with a disposable QA session.
const { chromium } = require(
    require("node:path").resolve(
      "../meet-pnm-build6-dec20/Meetings/node_modules/.pnpm/playwright@1.66.0/node_modules/playwright",
    ),
  ),
  fs = require("fs"),
  origin = "https://localhost:18496",
  dir = "../meet-pnm-private-dec20/",
  sleep = (ms) => new Promise((r) => setTimeout(r, ms)),
  run = Date.now();
if (
  require("node:path").basename(process.cwd()) !== "meet-pnm-private-dec20" ||
  (require("node:os").networkInterfaces() &&
    Object.keys(require("node:os").networkInterfaces()).some((k) => !["lo", "qapnm0"].includes(k)))
)
  throw Error("Expected isolated QA namespace");
let browser;
const privateMode = process.argv.includes("--private");
const external = new Set();
async function page(id, allowed = true) {
  const ctx = await browser.newContext({
      ignoreHTTPSErrors: true,
      permissions: allowed ? ["camera", "microphone"] : [],
      locale: "he-IL",
    }),
    p = await ctx.newPage();
  p.on("request", (r) => {
    const u = new URL(r.url());
    if (/^https?:/.test(u.protocol) && u.origin !== origin) external.add(u.origin);
  });
  p.on("websocket", (w) => {
    const u = new URL(w.url());
    if (u.host !== new URL(origin).host) external.add(u.origin);
  });
  return p;
}

(async () => {
  browser = await chromium.launch({
    args: [
      "--use-fake-ui-for-media-stream",
      "--use-fake-device-for-media-stream",
      "--disable-dev-shm-usage",
      "--allow-loopback-in-peer-connection",
    ],
  });
  console.log(browser.version());
  async function boot(id) {
    let p = await page("p" + id),
      file = dir + (privateMode ? "rights7/qa-host1.json" : "qa-host.json"),
      s;
    s = JSON.parse(fs.readFileSync(file));
    let r = await p.request.post(origin + "/api/meetings/v2/rooms/" + s.roomID + "/pnm", {
      data: {},
      headers: { Origin: origin, Authorization: "Bearer " + s.sessionToken },
    });
    console.log("pnm", r.status());
    if (!r.ok()) throw Error("bootstrap rejected");
    await p.addInitScript(
      (session) =>
        sessionStorage.setItem(
          "itorah.meeting",
          JSON.stringify({ ...session, token: null, inviteCode: null }),
        ),
      s,
    );
    await p.goto(origin + "/pnm/");
    await sleep(3200);
    await p.screenshot({ path: run + "-pre" + id + ".png" });
    return p;
  }
  async function join(id) {
    let p = await boot(id);
    await p.locator("button.primary-button").first().click({ timeout: 30000 });
    await sleep(2000);
    await p.locator("button.primary-button").first().click({ timeout: 30000 });
    return p;
  }
  const h = await join(0);
  await sleep(5000);
  h.setDefaultTimeout(30000);
  const s = JSON.parse(
    fs.readFileSync(dir + (privateMode ? "rights7/qa-host1.json" : "qa-host.json")),
  );
  const api = async (path, body) => {
    const r = await h.request.fetch(origin + "/api/meetings/v2/rooms/" + s.roomID + "/" + path, {
      method: body ? "POST" : "GET",
      data: body,
      headers: { Authorization: "Bearer " + s.sessionToken, Origin: origin },
    });
    if (!r.ok()) throw Error("canonical HTTP " + r.status());
    return r.json();
  };
  await h.locator(".external-display-link-wrapper iframe").waitFor();
  await h.getByRole("button", { name: "הצג צ'אט" }).first().click();
  let guest, observer, apiAs;
  if (privateMode) {
    guest = JSON.parse(fs.readFileSync(dir + "rights7/qa-guest1.json"));
    apiAs = async (who, path) =>
      h.request.get(origin + "/api/meetings/v2/rooms/" + s.roomID + "/" + path, {
        headers: { Authorization: "Bearer " + who.sessionToken },
      });
    const invite = await api("invites", {});
    const joinResponse = await h.request.post(origin + "/api/meetings/v2/redeem", {
      data: { code: invite.inviteCode, role: "guest", displayName: "QA observer" },
      headers: { Origin: origin },
    });
    if (!joinResponse.ok()) throw Error("Observer fixture refused");
    observer = await joinResponse.json();
    if (observer.admission !== "admitted") throw Error("Observer not admitted");
    await api("chat", {
      clientID: require("node:crypto").randomUUID(),
      recipientIdentity: guest.identity,
      text: "DM seed " + run,
    });
    await sleep(3600);
    await h.locator(".chat-tabs button").first().click();
    await h.getByRole("option").last().click();
    await h.getByText("DM seed " + run, { exact: true }).waitFor();
  }
  const study = h.frames().find((f) => new URL(f.url()).pathname === "/study");
  if (!study) throw Error("No study frame");
  console.log("PNM generic chat upload input count", await h.locator("input#chat-file").count());
  const shareName = "permitted-" + run + ".txt",
    content = "readable-file-" + run;
  const generic = [];
  h.on("request", (r) => {
    if (
      /^\/pnm\/api\/(fileUpload|uploadedFileMerge|uploadBase64EncodedData)\/?$/i.test(
        new URL(r.url()).pathname,
      )
    )
      generic.push(r.method());
  });
  const form = study.locator(".share-modal");
  if (privateMode || process.argv.includes("--original-chat-file")) {
    await h
      .locator("input#chat-file")
      .setInputFiles({ name: shareName, mimeType: "text/plain", buffer: Buffer.from(content) });
    if (privateMode) await form.locator("strong").filter({ hasText: guest.identity }).waitFor();
    else await form.getByText("כל החדר", { exact: true }).waitFor();
    if (generic.length) throw Error("Generic PNM upload started before consent");
  } else {
    await study.getByText("שיתוף מקור", { exact: true }).first().click();
    await form.locator(".segmented button").last().click();
    await form
      .locator("input[type=file]")
      .setInputFiles({ name: shareName, mimeType: "text/plain", buffer: Buffer.from(content) });
  }
  await form.locator("input:not([type])").last().fill("QA fixture created for this test");
  if (!(await form.locator("[data-share-action]").isDisabled()))
    throw Error("Expected rights confirmation");
  await form.locator("input[type=checkbox]").first().check();
  await form.locator("[data-share-action]").click();
  await form.waitFor({ state: "hidden" });
  const share = (await api("shares")).shares.find((x) => x.title === shareName);
  if (!share?.fileID || share.rights.canShare !== true) throw Error("Missing shared file");
  console.log("VERIFIED consent and file upload");
  await study.getByText(content, { exact: true }).first().waitFor();
  await study.locator("[data-share-chat]").click();
  const item = h.getByText(shareName, { exact: false }).last();
  await item.waitFor();
  const result = (await api("chat?limit=100")).messages.filter(
    (row) => row.source?.shareID === share.id,
  );
  if (result.length !== 1 || !result[0].attachments.includes(share.fileID))
    throw Error("Incorrect canonical receipt");
  console.log("VERIFIED one file source ACK", result[0].revision);
  if (privateMode) {
    if (
      result[0].recipientIdentity !== guest.identity ||
      share.recipientIdentity !== guest.identity
    )
      throw Error("Audience mismatch");
    for (const who of [guest, observer]) {
      const visible = who === guest;
      const chat = await (await apiAs(who, "chat?limit=100")).json();
      const sources = await (await apiAs(who, "shares")).json();
      const fileResponse = await apiAs(who, "files/" + share.fileID);
      if (
        chat.messages.some((m) => m.id === result[0].id) !== visible ||
        sources.shares.some((m) => m.id === share.id) !== visible ||
        fileResponse.ok() !== visible
      )
        throw Error("Private scope failed");
      if (visible && (await fileResponse.text()) !== content) throw Error("Wrong file");
      console.log(
        "Audience",
        visible ? "recipient" : "third party",
        "file status",
        fileResponse.status(),
      );
    }
    if (generic.length || external.size) throw Error("Unexpected network");
    console.log("PASS private file source", run);
    return;
  }
  const other = (await api("shares")).shares.find(
    (x) => x.title === "Source B" && !x.recipientIdentity,
  );
  await study.locator("select").first().selectOption(other.id);
  await study.getByText("מקור לימוד עצמאי B", { exact: true }).first().waitFor();
  await h.locator('a.attachment-message[href*="' + result[0].id + '/0"]').click();
  await study.getByText(content, { exact: true }).first().waitFor();
  console.log("VERIFIED inbound file link, external origins", external.size);
  if (generic.length) throw Error("Generic PNM upload observed");
  if (external.size) throw Error("Unexpected external traffic");
  await h.screenshot({ path: run + "-outbound-file.png" });
  console.log("PASS", run);
})()
  .catch((e) => {
    console.log("FAIL", e.message.split("?")[0].slice(0, 185));
    process.exitCode = 1;
  })
  .finally(() => browser?.close());
