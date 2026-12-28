// Node 22+. check = local validation, plan = read only, apply = fill blanks.
// Never edit an existing nonblank value, replace an asset or submit for review.
// https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library
import { createHash, createPrivateKey, sign } from "node:crypto";
import { readFileSync, realpathSync } from "node:fs";
import { isAbsolute, join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

const env = process.env;
const mode = process.argv[2];
const base = "/v1/apps/6843757817";
const name = "Son Sigorta";
const listing = JSON.parse(readFileSync(new URL("./idle_listing.json", import.meta.url)));
const locales = ["tr", "en-US"];
const groups = [
    {type: "appInfoLocalizations", parent: "appInfo", fields: ["subtitle", "privacyPolicyUrl"]},
    {type: "appStoreVersionLocalizations", parent: "appStoreVersion", fields: ["description", "keywords", "supportUrl"]}
];
const images = "appAssetLibraryImages";
const placementType = "APP_SCREENSHOT";
const category = "APP_SCREENSHOTS_AND_PREVIEWS";
const digest = bytes => createHash("sha256").update(bytes).digest("hex");
const relation = ({type, id}) => ({data: {type, id}});
class Guard extends Error {}
function requireThat(ok, reason) {
    if (!ok) throw new Guard(reason);
}
function one(rows, what) {
    requireThat(rows.length === 1, "Expected one " + what);
    return rows[0];
}
function pathOf(row) {
    requireThat(/^[a-zA-Z]+$/.test(row.type) && /^[a-zA-Z0-9_-]+$/.test(row.id || ""), "Invalid Apple resource");
    return "/v1/" + row.type + "/" + row.id;
}

function validateCopy() {
    const docs = "https://github.com/ilker-Akbal/Son_sigorta/blob/feat/idle-rework/";
    for (const locale of locales) {
        const a = listing[locale];
        for (const key of groups.flatMap(group => group.fields)) {
            requireThat(typeof a[key] === "string" && a[key].trim(), "Empty field " + locale + " " + key);
        }
        requireThat(a.supportUrl === docs + "SUPPORT.md" && a.privacyPolicyUrl === docs + "PRIVACY.md", "Unexpected URLs");
        requireThat(a.subtitle.length <= 30 && a.description.length <= 4000 && Buffer.byteLength(a.keywords) <= 100 &&
                    a.keywords.split(",").every(word => word.trim().length > 2), "Listing length outside Apple limits");
        console.log(locale, "description length", a.description.length, "subtitle length", a.subtitle.length,
                    "keyword bytes", Buffer.byteLength(a.keywords));
    }
}

function validatePNG(bytes) {
    requireThat(bytes.length > 45 && bytes.subarray(0, 8).toString("hex") === "89504e470d0a1a0a" &&
        bytes.toString("ascii", 12, 16) === "IHDR" && bytes.readUInt32BE(8) === 13 &&
        bytes.readUInt32BE(16) === 1320 && bytes.readUInt32BE(20) === 2868 &&
        bytes[24] === 8 && bytes[25] === 2, "Expected a 1320x2868 RGB iPhone 17 Pro Max capture");
    let data = false;
    for (let pos = 8; pos + 12 <= bytes.length;) {
        const length = bytes.readUInt32BE(pos);
        const type = bytes.toString("ascii", pos + 4, pos + 8);
        pos += length + 12;
        requireThat(type !== "tRNS" && type !== "acTL" && pos <= bytes.length, "Unexpected transparency, animation or damaged PNG");
        if (type === "IDAT" && length) data = true;
        if (type === "IEND" && !length && pos === bytes.length && data) return;
    }
    throw new Guard("Incomplete PNG");
}

function approvedImages() {
    const folder = env.SON_SIGORTA_LISTING_SCREENSHOTS;
    const approved = env.SON_SIGORTA_LISTING_SHA256?.toLowerCase();
    if (!folder && !approved) return [];
    requireThat(folder && isAbsolute(folder), "Expected absolute simulator artifact directory");
    const root = realpathSync(folder);
    function read(file) {
        const path = join(root, file);
        requireThat(realpathSync(path) === path, "Links are not permitted in capture artifacts");
        return readFileSync(path);
    }
    const manifest = read("SHA256SUMS.txt");
    const hash = digest(manifest);
    console.log("Manifest SHA-256", hash);
    requireThat((!approved && mode === "check") || approved === hash, "Unapproved screenshot manifest");
    const entries = manifest.toString().split(/\r?\n/);
    const captures = [];
    for (const locale of locales) {
        const lang = locale.slice(0, 2);
        for (const scene of ["cinar", "plans"]) {
            const file = lang + "-" + scene;
            const path = "iphone-17-pro-max/" + lang + "/" + file + ".png";
            const bytes = read(path);
            const sha = digest(bytes);
            const entry = one(entries.filter(line => line.endsWith("  ./" + path)), "approved capture");
            requireThat(entry === sha + "  ./" + path, "Capture digest mismatch");
            validatePNG(bytes);
            const referenceName = "SonSigorta-v32-" + file + "-" + sha.slice(0, 24);
            captures.push({locale, sha, bytes, attributes: {fileName: referenceName + ".png",
                fileSize: bytes.length, category, referenceName}});
        }
    }
    requireThat(new Set(captures.map(c => c.sha)).size === 4, "Duplicate screenshots");
    console.log("Four verified RGB captures from the iPhone 17 Pro Max artifact");
    return captures;
}

function ownerClient() {
    requireThat(env.SON_SIGORTA_APPLE_TEAM_ID === "4WNJT722WH" &&
        env.GITHUB_REPOSITORY === "ilker-Akbal/Son_sigorta" && env.GITHUB_REF === "refs/heads/feat/idle-rework" &&
        env.GITHUB_EVENT_NAME === "workflow_dispatch" && env.GITHUB_ACTOR === "ilker-Akbal" &&
        env.GITHUB_TRIGGERING_ACTOR === env.GITHUB_ACTOR, "Expected owner dispatch on the idle branch");
    requireThat(env.SON_SIGORTA_ASC_ISSUER_ID && env.SON_SIGORTA_ASC_KEY_ID, "Missing API configuration");
    const key = createPrivateKey(env.SON_SIGORTA_ASC_PRIVATE_KEY || readFileSync(env.SON_SIGORTA_ASC_KEY_PATH));
    const encode = value => Buffer.from(JSON.stringify(value)).toString("base64url");
    const header = encode({alg: "ES256", kid: env.SON_SIGORTA_ASC_KEY_ID, typ: "JWT"});
    return async (path, params = {}, method = "GET", data) => {
        const origin = "https://api.appstoreconnect.apple.com";
        const url = new URL(path, origin);
        requireThat(url.origin === origin && url.pathname === path, "Unexpected API path");
        if (method !== "GET") {
            const allowed = method === "POST" ? [images, "appAssetLibraryPlacements", ...groups.map(g => g.type)]
                : [images, ...groups.map(g => g.type)];
            requireThat(mode === "apply" && allowed.includes(data.type) &&
                ((method === "POST" && path === "/v1/" + data.type) ||
                 (method === "PATCH" && path === pathOf(data))), "Unapproved write");
        }
        for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);
        const now = Math.floor(Date.now() / 1000);
        const payload = encode({iss: env.SON_SIGORTA_ASC_ISSUER_ID, aud: "appstoreconnect-v1", iat: now, exp: now + 600});
        const input = header + "." + payload;
        const signature = sign("sha256", Buffer.from(input), {key, dsaEncoding: "ieee-p1363"}).toString("base64url");
        const response = await fetch(url, {method, redirect: "error", signal: AbortSignal.timeout(30000),
            headers: {Authorization: "Bearer " + input + "." + signature, "Content-Type": "application/json"},
            body: data && JSON.stringify({data})});
        const page = await response.json().catch(() => null);
        const code = String(page?.errors?.[0]?.code || "").replace(/[^A-Z0-9_.-]/g, "");
        requireThat(response.ok && page?.data && !page.links?.next,
            [method, path.split("/")[2], response.status, code, "incomplete or rejected"].join(" "));
        return page.data;
    };
}

async function target(api) {
    const app = await api(base, {"fields[apps]": "name,bundleId"});
    requireThat(app.type === "apps" && pathOf(app) === base && app.attributes.name === name &&
                app.attributes.bundleId === "com.sonsigorta.game", "Unexpected app identity");
    const versions = await api(base + "/appStoreVersions", {"filter[platform]": "IOS", "filter[versionString]": "1.0"});
    const appStoreVersion = one(versions.filter(r => r.type === "appStoreVersions" &&
        r.attributes.platform === "IOS" && r.attributes.versionString === "1.0"), "iOS 1.0");
    const draft = a => (a.appVersionState ?? a.state ?? a.appStoreState) === "PREPARE_FOR_SUBMISSION" &&
        (!a.appStoreState || a.appStoreState === "PREPARE_FOR_SUBMISSION");
    requireThat(draft(appStoreVersion.attributes), "iOS 1.0 is no longer a draft");
    const infos = await api(base + "/appInfos");
    const appInfo = one(infos.filter(r => r.type === "appInfos" && draft(r.attributes)), "editable app info");
    return {appStoreVersion, appInfo};
}

async function changes(api, parents) {
    const tasks = [];
    for (const {type, parent, fields} of groups) {
        const rows = await api(pathOf(parents[parent]) + "/" + type, {limit: 200});
        for (const locale of locales) {
            const matches = rows.filter(row => row.attributes.locale === locale);
            requireThat(matches.length <= 1 && (matches.length === 1 || locale === "en-US"), "Ambiguous or missing original locale");
            const row = matches[0];
            const info = parent === "appInfo";
            if (row) requireThat(row.type === type && (!info || row.attributes.name === name), "Unexpected localization");
            const attributes = {};
            for (const field of fields) {
                const wanted = listing[locale][field];
                if (row && row.attributes[field] === wanted) continue;
                requireThat(!row || row.attributes[field] === null || row.attributes[field] === "",
                    "Preserving existing or unknown " + locale + " " + field + ". No overwrite permitted");
                attributes[field] = wanted;
            }
            const edit = row ? {type, id: row.id, attributes} : {
                type, attributes: {locale, ...attributes, ...(info ? {name} : {})},
                relationships: {[parent]: relation(parents[parent])}
            };
            tasks.push({locale, type, row, edit: Object.keys(attributes).length ? edit : null});
        }
    }
    return tasks;
}

async function screenshotTarget(api, photos) {
    const library = await api(base + "/assetLibrary");
    requireThat(library.type === "appAssetLibraries", "Missing App Asset Library");
    const refs = await api("/v1/appAssetLibraryRefData", {"filter[features]": "APP_STORE_VERSIONS"});
    const ref = one(refs, "asset reference catalog").attributes;
    const spec = one(ref.imageSpecs.filter(s => s.dimensions.minWidth === 1320 && s.dimensions.maxWidth === 1320 &&
        s.dimensions.minHeight === 2868 && s.dimensions.maxHeight === 2868 && s.mimeTypes.includes("image/png") &&
        s.compatiblePlacementTypes.includes(placementType) && photos.every(photo => photo.bytes.length <= s.maxFileSize)), "portrait iPhone spec");
    const rule = one(ref.placementTypes.filter(t => t.placementTypeId === placementType &&
        t.acceptsAssetCategories.includes(category)), "screenshot rule");
    const group = one(ref.placementProfileGroups.filter(g => g.platform === "IPHONE_APP_STORE" &&
        rule.specMappings.some(m => m.placementGroupId === g.placementProfileGroupId && m.specs.includes(spec.specId))), "iPhone screenshot group");
    return {library, specId: spec.specId, placementGroup: group.placementProfileGroupId};
}

async function upload(bytes, operations) {
    // Apple returns temporary upload instructions. Never send the JWT to a part URL.
    let sent = 0;
    for (const part of [...operations].sort((a, b) => a.offset - b.offset)) {
        const url = new URL(part.url);
        requireThat(url.protocol === "https:" && !url.username && !url.password && part.method === "PUT" &&
            sent === part.offset && Number.isSafeInteger(part.length) && part.length > 0 &&
            sent + part.length <= bytes.length, "Invalid upload instruction");
        const headers = Object.fromEntries(part.requestHeaders.map(h => [h.name, h.value]));
        const response = await fetch(url, {method: "PUT", headers, body: bytes.subarray(sent, sent + part.length),
            redirect: "error", signal: AbortSignal.timeout(45000)});
        requireThat(response.ok, "Image part failed. Inspect reservation before retry");
        sent += part.length;
    }
    requireThat(sent === bytes.length, "Incomplete screenshot upload");
}

async function findImage(api, context, photo) {
    const matches = await api(pathOf(context.library) + "/images", {"filter[referenceName]": photo.attributes.referenceName});
    if (!matches.length) return null;
    const image = one(matches, "matching library asset");
    requireThat(image.type === images && Object.entries(photo.attributes).every(([k, v]) => image.attributes[k] === v),
        "An existing library image conflicts with this capture");
    return image;
}

async function place(api, context, row, photos, write) {
    const expected = [];
    for (const photo of photos) {
        let asset = await findImage(api, context, photo);
        if (!asset && write) {
            asset = await api("/v1/" + images, {}, "POST", {type: images, attributes: photo.attributes,
                relationships: {assetLibrary: relation(context.library)}});
        }
        if (asset) {
            requireThat(asset.type === images, "Invalid library asset");
            const url = pathOf(asset);
            asset = await api(url);
            if (asset.attributes.state === "AWAITING_UPLOAD" && write) {
                await upload(photo.bytes, asset.attributes.uploadOperations);
                asset = await api(url, {}, "PATCH", {type: images, id: asset.id, attributes: {uploaded: true}});
            }
            for (let i = 0; write && i < 20 && asset.attributes.state === "UPLOAD_COMPLETE"; ++i) {
                await delay(3000);
                asset = await api(url);
            }
            const ready = ["COMPLETE", "PREPARE_FOR_SUBMISSION"].includes(asset.attributes.state);
            requireThat((ready && asset.attributes.specId === context.specId) ||
                (!write && ["AWAITING_UPLOAD", "UPLOAD_COMPLETE"].includes(asset.attributes.state)), "Asset processing incomplete or unexpected specification");
        }
        expected.push(asset);
    }
    if (!row) return;
    const read = () => api(pathOf(row) + "/placements", {"filter[placementType]": placementType, include: "image", sort: "placementGroupPosition"});
    function validate(placements) {
        // Apple controls placement order. Only accept distinct image IDs from
        // this locale's approved set. Never replace or reorder an editor's work.
        const found = new Set();
        for (const p of placements) {
            const id = p.relationships?.image?.data?.id;
            const index = expected.findIndex(asset => asset && asset.id === id);
            const groupMatches = p.attributes.placementGroup === context.placementGroup;
            const typeMatches = p.attributes.placementType === placementType;
            console.log(row.attributes.locale, "placement", index < 0 ? "unknown" : photos[index].attributes.referenceName,
                "group matches", groupMatches, "type matches", typeMatches, "state", p.attributes.state);
            // App Store Connect also reports ACTIVE for the placement itself.
            // target() checks the parent version's editable draft state separately.
            requireThat(index >= 0 && !found.has(id) && typeMatches && groupMatches &&
                ["ACTIVE", "PARENT_PREPARE_FOR_SUBMISSION"].includes(p.attributes.state),
                "Preserving existing or unverified screenshots");
            found.add(id);
        }
        return found;
    }
    async function readReady(minimum = 0) {
        let rows = await read();
        for (let i = 0; i < 12 && (rows.length < minimum ||
                rows.some(p => p.attributes.state === "ASSET_PROCESSING")); ++i) {
            await delay(2000);
            rows = await read();
        }
        return validate(rows);
    }
    const existing = await readReady();
    console.log(row.attributes.locale, "verified screenshots", existing.size, "of", photos.length);
    if (!write) return;
    for (const image of expected.filter(asset => !existing.has(asset.id))) {
        await api("/v1/appAssetLibraryPlacements", {}, "POST", {type: "appAssetLibraryPlacements",
            attributes: {placementType, placementGroup: context.placementGroup},
            relationships: {image: relation(image), appStoreVersionLocalization: relation(row)}});
    }
    const confirmed = await readReady(photos.length);
    requireThat(confirmed.size === photos.length, "Screenshot placement incomplete");
    console.log(row.attributes.locale, "confirmed draft iPhone screenshots", confirmed.size);
}

async function reconcile(api, photos, write) {
    const parents = await target(api);
    // Editors may have updated the store copy since the initial import.
    // Approved capture operations are image-only, never text updates.
    if (photos.length) {
        const type = "appStoreVersionLocalizations";
        const rows = await api(pathOf(parents.appStoreVersion) + "/" + type, {limit: 200});
        const context = await screenshotTarget(api, photos);
        const targets = locales.map(locale => ({
            row: one(rows.filter(r => r.type === type && r.attributes.locale === locale), locale + " draft"),
            photos: photos.filter(p => p.locale === locale)
        }));
        for (const item of targets) await place(api, context, item.row, item.photos, false);
        if (write) {
            const latest = await target(api);
            requireThat(parents.appStoreVersion.id === latest.appStoreVersion.id, "Changed version");
            for (const item of targets) await place(api, context, item.row, item.photos, true);
        }
        return;
    }
    const edits = () => changes(api, parents);
    const tasks = await edits();
    for (const {locale, type, edit} of tasks) {
        console.log(locale, type, edit ? "missing " + Object.keys(edit.attributes).join(",") : "matches");
    }
    if (!write) return;
    for (const {locale, type, edit} of tasks) {
        if (!edit) continue;
        // Apple can create a corresponding localization as a side effect.
        // Re-read immediately before writing; never patch a nonempty field.
        const current = (await edits()).find(t => t.type === type && t.locale === locale);
        if (current.edit) await api(current.row ? pathOf(current.row) : "/v1/" + type, {},
            current.row ? "PATCH" : "POST", current.edit);
    }
    const latest = await target(api);
    requireThat(Object.keys(latest).every(k => parents[k].id === latest[k].id), "Draft changed during update");
    const verified = await edits();
    requireThat(verified.every(t => !t.edit), "Draft text not fully confirmed");
    console.log("Verified Son Sigorta iOS 1.0 draft text in tr and en-US");
}

async function main() {
    requireThat(["check", "plan", "apply"].includes(mode), "Expected check, plan or apply");
    validateCopy();
    const photos = approvedImages();
    if (mode !== "check") await reconcile(ownerClient(), photos, mode === "apply");
}

// Never print API bodies, signing material, pre-signed URLs or fetch stacks.
main().catch(error => {
    console.error(error instanceof Guard ? error.message : "Listing request failed. Check configuration and inspect current draft before retry.");
    process.exitCode = 1;
});
