// Writes are limited to explicitly authorized owner access and distribution setup. Do not log Apple bodies or personal data.
import { createPrivateKey, sign, X509Certificate } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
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

const testerFields = { "fields[betaTesters]": "email,state" };
const isHolder = (tester, holder) => holder && tester.attributes.email?.toLowerCase() === holder.username.toLowerCase();
async function access(build, holder) {
    const groups = await list(base + "/betaGroups");
    const internal = groups.filter(g => g.attributes.isInternalGroup);
    console.log("Internal groups", internal.length);
    console.log("Confirmed account holder", !!holder);
    let assignedState;
    if (build) {
        const testers = await list("/v1/builds/" + build.id + "/individualTesters", testerFields);
        assignedState = testers.find(t => isHolder(t, holder))?.attributes.state;
        console.log("Individual owner access", assignedState || "none");
    }
    for (const group of internal) {
        const path = "/v1/betaGroups/" + group.id;
        const testers = await list(path + "/betaTesters", testerFields);
        const owner = testers.find(t => isHolder(t, holder));
        const assigned = build && (await list(path + "/builds")).some(row => row.id === build.id);
        if (owner && assigned) assignedState = owner.attributes.state;
        console.log("Internal group automatic", group.attributes.hasAccessToAllBuilds,
                    "owner", owner?.attributes.state || "unconfirmed", "target build", !!assigned);
    }
    return assignedState;
}

// This operation accepts no tester, email, app or group identifier as input.
// It is separate from upload so that a read-only rerun cannot send invitations.
async function linkOwner(build, holder) {
    if (mode !== "owner-access" || env.GITHUB_EVENT_NAME !== "workflow_dispatch" ||
            env.GITHUB_REPOSITORY !== "ilker-Akbal/Son_sigorta" || env.GITHUB_ACTOR !== "ilker-Akbal" ||
            env.GITHUB_TRIGGERING_ACTOR !== env.GITHUB_ACTOR || !holder || !build) fail("Owner access preconditions failed.");
    if (build.attributes.processingState !== "VALID" || build.attributes.expired !== false ||
            !["READY_FOR_BETA_TESTING", "IN_BETA_TESTING"].includes(build.internalState)) fail("Build is not ready for internal testing.");
    const prior = await access(build, holder);
    if (["INVITED", "ACCEPTED", "INSTALLED"].includes(prior)) return;
    if (prior) fail("Owner already linked. Inspect tester state before inviting again.");
    async function post(path, data) {
        const response = await fetch(origin + path, {
            method: "POST", headers: { Authorization: authorization, "Content-Type": "application/json" },
            body: JSON.stringify({ data }), redirect: "error", signal: AbortSignal.timeout(20000)
        }).catch(() => null);
        if (response?.ok) return;
        const info = await response?.json().catch(() => null);
        const code = String(info?.errors?.[0]?.code || "").replace(/[^A-Z0-9_.-]/g, "");
        fail("Owner access " + path.split("/").pop() + " " + (response?.status || "network failure") + " " + code);
    }
    const groupName = "Son Sigorta · Owner " + version + " (" + number + ")";
    const findGroup = async () => (await list(base + "/betaGroups")).find(g => g.attributes.name === groupName);
    let group = await findGroup();
    if (!group) {
        await post("/v1/betaGroups", {
            type: "betaGroups", attributes: { name: groupName, isInternalGroup: true, hasAccessToAllBuilds: false },
            relationships: { app: { data: { type: "apps", id: app } } }
        });
        group = await findGroup();
    }
    if (!group?.attributes.isInternalGroup || group.attributes.hasAccessToAllBuilds !== false ||
            group.attributes.publicLinkEnabled) fail("Expected a private, manually distributed internal group.");
    const path = "/v1/betaGroups/" + group.id;
    const members = await list(path + "/betaTesters", testerFields);
    const builds = await list(path + "/builds");
    if (members.some(t => !isHolder(t, holder)) || builds.some(b => b.id !== build.id)) fail("Unexpected tester or build in group.");
    if (!builds.length) await post(path + "/relationships/builds", [{ type: "builds", id: build.id }]);
    if (!members.length) {
        const testers = await list("/v1/betaTesters", { ...testerFields, "filter[apps]": app });
        const existing = testers.find(t => isHolder(t, holder));
        if (existing) {
            await post(path + "/relationships/betaTesters", [{ type: "betaTesters", id: existing.id }]);
        } else {
            await post("/v1/betaTesters", {
                type: "betaTesters", attributes: { email: holder.username, firstName: holder.firstName, lastName: holder.lastName },
                relationships: { betaGroups: { data: [{ type: "betaGroups", id: group.id }] } }
            });
        }
    }
    await delay(5000);
    const state = await access(build, holder);
    if (!["INVITED", "ACCEPTED", "INSTALLED"].includes(state)) fail("Check apple-status for owner invitation state.");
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
        target.internalState = detail?.internalBuildState;
        console.log("TestFlight", bundle, version, number, "internal", detail?.internalBuildState,
                    "audience", target.attributes.buildAudienceType, "expired", target.attributes.expired);
    }
    if (mode === "processing" && (upload?.attributes.state?.state === "FAILED" ||
            ["INVALID", "FAILED"].includes(target?.attributes.processingState))) fail("Apple processing failed.");
    return target;
}


// Operates only on the matching signing key and the Son Sigorta bundle. Never
// replace a team certificate or delete an existing provisioning profile.
async function distribution() {
    if (env.GITHUB_REPOSITORY !== "ilker-Akbal/Son_sigorta" || env.GITHUB_EVENT_NAME !== "workflow_dispatch" ||
        env.GITHUB_ACTOR !== "ilker-Akbal" || env.GITHUB_TRIGGERING_ACTOR !== env.GITHUB_ACTOR ||
        !env.SON_SIGORTA_SIGNING_DIR) fail("Distribution signing requires the repository owner.");
    const dir = env.SON_SIGORTA_SIGNING_DIR;
    const path = name => dir + "/" + name;
    const issue = env.SON_SIGORTA_CREATE_DISTRIBUTION === "true";
    const key = createPrivateKey(readFileSync(path("distribution.pem")));
    const match = c => {
        const body = c.attributes.certificateContent;
        if (!body || c.attributes.certificateType !== "DISTRIBUTION") return false;
        const cert = new X509Certificate(Buffer.from(body, "base64"));
        return cert.checkPrivateKey(key) && cert.subject.split("\n").includes("OU=" + env.SON_SIGORTA_APPLE_TEAM_ID);
    };
    async function create(type, attributes, relationships) {
        if (!issue) fail("No matching " + type + ". Explicit certificate or profile setup required.");
        const response = await fetch(origin + "/v1/" + type, {
            method: "POST", headers: { Authorization: authorization, "Content-Type": "application/json" },
            body: JSON.stringify({ data: { type, attributes, relationships } }), redirect: "error",
            signal: AbortSignal.timeout(30000)
        }).catch(() => null);
        const info = await response?.json().catch(() => null);
        if (response?.ok && info?.data) return info.data;
        const code = String(info?.errors?.[0]?.code || "").replace(/[^A-Z0-9_.-]/g, "");
        const limit = /maximum|limit|already has|already have/i.test(info?.errors?.[0]?.detail || "");
        fail("Cannot create " + type + " " + (response?.status || "network failure") + " " + code +
             (limit ? " (team limit or existing resource)" : ""));
    }
    const bundleIDs = await list("/v1/bundleIds", { "filter[identifier]": bundle });
    const id = bundleIDs.find(b => b.attributes.identifier === bundle && b.attributes.seedId === env.SON_SIGORTA_APPLE_TEAM_ID);
    if (!id) fail("Missing Son Sigorta bundle registration for this team.");
    const certificates = await list("/v1/certificates", {
        "filter[certificateType]": "DISTRIBUTION",
        "fields[certificates]": "certificateType,certificateContent,expirationDate"
    });
    for (let i = 0; i < certificates.length; i++) {
        if (!certificates[i].attributes.certificateContent) {
            certificates[i] = (await get("/v1/certificates/" + certificates[i].id)).data;
            if (!certificates[i]?.attributes.certificateContent) fail("Cannot check for a matching distribution identity.");
        }
    }
    let cert = certificates.find(match);
    if (!cert) {
        cert = await create("certificates", {
            certificateType: "DISTRIBUTION", csrContent: readFileSync(path("distribution.csr"), "utf8")
        });
        if (!cert.attributes.certificateContent) cert = (await get("/v1/certificates/" + cert.id)).data;
        if (!match(cert)) fail("Issued certificate does not match this application's signing key and team.");
    }
    const identity = new X509Certificate(Buffer.from(cert.attributes.certificateContent, "base64"));
    if (Date.parse(identity.validTo) <= Date.now()) fail("Distribution identity has expired.");
    const cn = identity.subject.match(/^CN=(.*)$/m)?.[1]?.normalize("NFC") || "";
    const holderName = cn.replace(/^Apple Distribution: /, "").replace(/ \(4WNJT722WH\)$/, "");
    const ownerMatch = holderName.toLowerCase().normalize("NFKD").replace(/\p{M}/gu, "").replace(/ı/g, "i") === "ilker akbal";
    console.log("Apple Distribution identity verified", "account name match", ownerMatch,
                "name has team suffix", cn.endsWith("(4WNJT722WH)"), "from", identity.validFrom, "to", identity.validTo);
    const name = "Son Sigorta App Store RC2";
    const profiles = await list("/v1/bundleIds/" + id.id + "/profiles", {
        "fields[profiles]": "name,profileType,profileState"
    });
    const prev = profiles.find(p => p.attributes.name === name);
    const profile = prev ? (await get("/v1/profiles/" + prev.id)).data : await create("profiles", {
        name, profileType: "IOS_APP_STORE"
    }, {
        bundleId: { data: { type: "bundleIds", id: id.id } },
        certificates: { data: [{ type: "certificates", id: cert.id }] }
    });
    if (profile.attributes.profileState !== "ACTIVE" || profile.attributes.profileType !== "IOS_APP_STORE" ||
            profile.attributes.name !== name) fail("Provisioning profile is not active for App Store distribution.");
    const links = await list("/v1/profiles/" + profile.id + "/certificates");
    if (links.length !== 1 || links[0].id !== cert.id) fail("Unexpected signing certificate in profile.");
    writeFileSync(path("distribution.cer"), Buffer.from(cert.attributes.certificateContent, "base64"), {mode: 0o600});
    writeFileSync(path("distribution.mobileprovision"), Buffer.from(profile.attributes.profileContent, "base64"), {mode: 0o600});
    console.log("Confirmed profile", name, profile.attributes.profileState, "from", profile.attributes.createdDate,
                "to", profile.attributes.expirationDate);
}

async function main() {
    const appPage = await get(base, { "fields[apps]": "bundleId,name" });
    if (appPage.data.attributes.bundleId !== bundle || appPage.data.attributes.name !== "Son Sigorta") fail("App identity mismatch.");
    console.log("Confirmed Son Sigorta", app, bundle);
    if (mode === "distribution") return distribution();
    let build = await builds();
    if (mode === "processing") {
        for (let i = 0; i < 20 && build?.attributes.processingState !== "VALID"; i++) {
            await delay(30000);
            build = await builds();
        }
        if (build?.attributes.processingState !== "VALID") fail("Apple processing pending. Check apple-status before any retry.");
        await access(build, await accountHolder());
    } else if (mode === "owner-access") {
        await linkOwner(build, await accountHolder());
    } else if (mode === "status") {
        const results = await Promise.allSettled([metadata(), products(), accountHolder().then(owner => access(build, owner))]);
        for (const result of results) {
            if (result.status === "rejected") {
                console.error(result.reason.message);
                process.exitCode = 1;
            }
        }
    }
}

main().catch(error => fail(error.message));
