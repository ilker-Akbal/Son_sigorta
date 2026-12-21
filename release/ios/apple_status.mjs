// Read-only, scoped to Son Sigorta. Never log Apple response bodies, tester data or credentials.
import { createPrivateKey, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";

const app = "6843757817";
const bundle = "com.sonsigorta.game";
const version = "1.0.0";
const base = "/v1/apps/" + app;
const origin = "https://api.appstoreconnect.apple.com";
const env = process.env;
const number = env.SON_SIGORTA_IOS_BUILD;
const mode = process.argv[2];
const catalog = JSON.parse(readFileSync(new URL("../../data/iap_products.json", import.meta.url)));

function fail(reason) {
    console.error(reason);
    process.exit(1);
}

if (env.SON_SIGORTA_APPLE_TEAM_ID !== "4WNJT722WH" || !/^[1-9]\d{0,3}$/.test(number || "")) {
    fail("Expected the Son Sigorta team and a valid iOS build number.");
}

function authorize() {
    const encode = data => Buffer.from(JSON.stringify(data)).toString("base64url");
    try {
        const key = createPrivateKey(env.SON_SIGORTA_ASC_PRIVATE_KEY || readFileSync(env.SON_SIGORTA_ASC_KEY_PATH));
        const now = Math.floor(Date.now() / 1000);
        const header = encode({ alg: "ES256", kid: env.SON_SIGORTA_ASC_KEY_ID, typ: "JWT" });
        const body = encode({ iss: env.SON_SIGORTA_ASC_ISSUER_ID, iat: now, exp: now + 900, aud: "appstoreconnect-v1" });
        const input = header + "." + body;
        const signature = sign("sha256", Buffer.from(input), { key, dsaEncoding: "ieee-p1363" });
        return "Bearer " + input + "." + signature.toString("base64url");
    } catch {
        fail("Cannot read the Son Sigorta API signing key. Check SON_SIGORTA_ASC_PRIVATE_KEY PEM format.");
    }
}
const authorization = authorize();

async function get(path, params = {}) {
    const url = new URL(path, origin);
    if (url.origin !== origin) fail("Unexpected pagination host.");
    for (const [name, value] of Object.entries(params)) url.searchParams.set(name, value);
    const resource = url.pathname.split("/").pop();
    for (let attempt = 0; attempt < 3; attempt++) {
        const response = await fetch(url, {
            headers: { Authorization: authorization }, redirect: "error", signal: AbortSignal.timeout(20000)
        }).catch(() => null);
        if (response?.ok) return response.json();
        if (attempt < 2 && (!response || response.status === 429 || response.status >= 500)) {
            await delay(2500 * (attempt + 1));
            continue;
        }
        const info = await response?.json().catch(() => null);
        const problem = info?.errors?.[0];
        const code = String(problem?.code || "").replace(/[^A-Z0-9_.-]/g, "");
        const param = String(problem?.source?.parameter || "").replace(/[^A-Za-z.[\]]/g, "");
        throw new Error([resource, response?.status || "network failure", code, param].join(" "));
    }
}

async function list(path, params = {}) {
    let page = await get(path, { limit: 200, ...params });
    const rows = [...page.data];
    while (page.links?.next) {
        page = await get(page.links.next);
        rows.push(...page.data);
    }
    return rows;
}

function related(page, row, relation) {
    const ids = row.relationships?.[relation]?.data;
    return [ids].flat().filter(Boolean).map(ref =>
        page.included?.find(item => item.type === ref.type && item.id === ref.id)
    ).filter(Boolean);
}

function copyCheck(copy) {
    if (!copy) return "empty";
    const checks = {
        development: /prototype|prototip|coming soon|yakında|bu sürümde|test build|real payments are disabled|price pending|fiyatı bekleniyor|demo\b/i,
        noPurchases: /no (?:in.app )?purchases|without (?:any )?in.app purchases|satın alma (?:yok|içermez|bulunma)|no iap/i,
        shop: /mağaza|satın al|in.app purchase|storekit|shop|iap\b/i
    };
    return "present " + Object.keys(checks).filter(k => checks[k].test(copy)).join(" ");
}

async function metadata() {
    const page = await get(base + "/appStoreVersions", {
        "filter[platform]": "IOS",
        include: "appStoreVersionLocalizations,appStoreReviewDetail,build",
        "fields[appStoreReviewDetails]": "notes,contactFirstName,contactLastName,contactPhone,contactEmail",
        "fields[appStoreVersionLocalizations]": "locale,description,promotionalText,supportUrl,keywords"
    });
    if (!page.data.length) console.log("No iOS App Store version record.");
    for (const row of page.data) {
        console.log("App Store", row.attributes.versionString, row.attributes.appVersionState || row.attributes.appStoreState,
                    "copyright", !!row.attributes.copyright, "build selected", !!row.relationships.build?.data);
        for (const item of related(page, row, "appStoreVersionLocalizations")) {
            const a = item.attributes;
            const sets = await get("/v1/appStoreVersionLocalizations/" + item.id + "/appScreenshotSets", {
                include: "appScreenshots", "fields[appScreenshots]": "assetDeliveryState"
            });
            const screenshots = (sets.included || []).filter(s => s.attributes?.assetDeliveryState?.state === "COMPLETE");
            console.log(a.locale, "description", copyCheck(a.description), "promotion", copyCheck(a.promotionalText),
                        "support URL", !!a.supportUrl, "keywords", !!a.keywords, "screenshots", screenshots.length);
        }
        const detail = related(page, row, "appStoreReviewDetail")[0]?.attributes;
        console.log("Review notes", copyCheck(detail?.notes), "contact complete",
                    ["contactFirstName", "contactLastName", "contactPhone", "contactEmail"].every(field => !!detail?.[field]));
    }
    const info = await get(base + "/appInfos", { include: "primaryCategory,appInfoLocalizations" });
    for (const row of info.data) {
        console.log("App info", "primary category", !!row.relationships.primaryCategory?.data,
                    "age rating", row.attributes.appStoreAgeRating || "none");
        for (const item of related(info, row, "appInfoLocalizations")) {
            const a = item.attributes;
            console.log(a.locale, "subtitle", !!a.subtitle, "privacy URL", !!a.privacyPolicyUrl);
        }
    }
    const availability = await get(base + "/appAvailabilityV2");
    const territories = await list("/v2/appAvailabilities/" + availability.data.id + "/territoryAvailabilities");
    console.log("Available app territories", territories.filter(t => t.attributes.available).length);
}

async function products() {
    const page = await get(base + "/inAppPurchasesV2", {
        include: "inAppPurchaseLocalizations,appStoreReviewScreenshot,iapPriceSchedule,inAppPurchaseAvailability",
        "fields[inAppPurchaseAppStoreReviewScreenshots]": "assetDeliveryState,fileSize"
    });
    for (const [sku, entry] of Object.entries(catalog)) {
        const row = page.data.find(item => item.attributes.productId === sku);
        if (!row || row.attributes.inAppPurchaseType !== entry.type.toUpperCase()) fail("Missing product or incorrect type for " + sku);
        const loc = related(page, row, "inAppPurchaseLocalizations");
        const locales = ["tr", "en"].map(lang => {
            const fields = loc.find(item => item.attributes.locale.split("-")[0] === lang)?.attributes;
            return lang + "=" + (!fields ? "absent" : fields.name === entry[lang][0] && fields.description === entry[lang][1] ? "match" : "different");
        });
        const screenshot = related(page, row, "appStoreReviewScreenshot")[0]?.attributes;
        const schedule = row.relationships.iapPriceSchedule?.data?.id;
        const availability = row.relationships.inAppPurchaseAvailability?.data?.id;
        console.log(sku, row.attributes.state, ...locales, "image", screenshot?.assetDeliveryState?.state || "missing",
                    "review note", copyCheck(row.attributes.reviewNote));
        if (!schedule || !availability) fail("Missing price schedule or availability for " + sku);
        const path = "/v1/inAppPurchasePriceSchedules/" + schedule;
        const [prices, regions, territory] = await Promise.all([
            get(path + "/manualPrices", { "filter[territory]": "TUR", include: "inAppPurchasePricePoint" }),
            list("/v1/inAppPurchaseAvailabilities/" + availability + "/availableTerritories"),
            get(path + "/baseTerritory")
        ]);
        const date = new Date().toISOString().slice(0, 10);
        const current = prices.data.find(({ attributes: a }) => (!a.startDate || a.startDate <= date) && (!a.endDate || a.endDate > date));
        const price = current && related(prices, current, "inAppPurchasePricePoint")[0]?.attributes.customerPrice;
        console.log(sku, "regions", regions.length, "base", territory.data.id, "TUR", price || "unavailable");
    }
}

async function accountHolder() {
    const users = await list("/v1/users", {
        "filter[roles]": "ACCOUNT_HOLDER", "fields[users]": "firstName,lastName,username,roles"
    });
    const owner = users.length === 1 ? users[0].attributes : null;
    const normalize = value => value?.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/ı/g, "i");
    if (!owner?.roles?.includes("ACCOUNT_HOLDER") || normalize(owner.firstName) !== "ilker" ||
            normalize(owner.lastName) !== "akbal" || !owner.username?.includes("@")) return null;
    return owner;
}

async function access(build) {
    const groups = await list(base + "/betaGroups");
    const internal = groups.filter(g => g.attributes.isInternalGroup);
    console.log("Internal groups", internal.length);
    const holder = await accountHolder();
    console.log("Confirmed account holder", !!holder);
    const fields = { "fields[betaTesters]": "email,state" };
    const isOwner = t => holder && t.attributes.email?.toLowerCase() === holder.username.toLowerCase();
    if (build) {
        const testers = await list("/v1/builds/" + build.id + "/individualTesters", fields);
        console.log("Individual owner access", testers.find(isOwner)?.attributes.state || "none");
    }
    for (const group of internal) {
        const path = "/v1/betaGroups/" + group.id;
        const testers = await list(path + "/betaTesters", fields);
        const owner = testers.find(isOwner);
        const assigned = build && (await list(path + "/builds")).some(row => row.id === build.id);
        console.log("Internal group automatic", group.attributes.hasAccessToAllBuilds,
                    "owner", owner?.attributes.state || "unconfirmed", "target build", !!assigned);
    }
}

async function builds() {
    const uploads = await list(base + "/buildUploads", {
        "filter[platform]": "IOS"
    });
    const page = await get("/v1/builds", {
        "filter[app]": app,
        "filter[preReleaseVersion.platform]": "IOS", sort: "-uploadedDate", limit: 200,
        include: "preReleaseVersion,buildBetaDetail"
    });
    if (page.links?.next) fail("Review paginated build history before upload.");
    const used = [...new Set([...uploads.map(r => r.attributes.cfBundleVersion), ...page.data.map(r => r.attributes.version)])];
    const target = page.data.find(row => row.attributes.version === number);
    const upload = uploads.find(row => row.attributes.cfBundleVersion === number);
    console.log("iOS", version, "recorded build numbers", used.join(",") || "none", "requested", number,
                "upload", upload?.attributes.state?.state || "none", "processing", target?.attributes.processingState || "not visible");
    if (mode === "preflight" && used.some(n => Number.parseInt(n, 10) >= Number(number))) {
        fail("Choose a higher unused build. No upload started.");
    }
    if (target) {
        const release = related(page, target, "preReleaseVersion")[0]?.attributes;
        if (release?.version !== version || release?.platform !== "IOS") fail("Unexpected TestFlight release.");
        const detail = related(page, target, "buildBetaDetail")[0]?.attributes;
        console.log("TestFlight", bundle, version, number, "internal", detail?.internalBuildState,
                    "audience", target.attributes.buildAudienceType, "expired", target.attributes.expired);
    }
    if (mode === "processing" && (upload?.attributes.state?.state === "FAILED" ||
            ["INVALID", "FAILED"].includes(target?.attributes.processingState))) fail("Apple processing failed.");
    return target;
}

async function main() {
    const appPage = await get(base, { "fields[apps]": "bundleId,name" });
    if (appPage.data.attributes.bundleId !== bundle || appPage.data.attributes.name !== "Son Sigorta") fail("App identity mismatch.");
    console.log("Confirmed Son Sigorta", app, bundle);
    let build = await builds();
    if (mode === "processing") {
        for (let i = 0; i < 20 && build?.attributes.processingState !== "VALID"; i++) {
            await delay(30000);
            build = await builds();
        }
        if (build?.attributes.processingState !== "VALID") fail("Apple processing pending. Check apple-status before any retry.");
        await access(build);
    } else if (mode === "status") {
        const results = await Promise.allSettled([metadata(), products(), access(build)]);
        for (const result of results) {
            if (result.status === "rejected") {
                console.error(result.reason.message);
                process.exitCode = 1;
            }
        }
    }
}

main().catch(error => fail(error.message));
