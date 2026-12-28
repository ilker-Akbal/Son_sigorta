// Owner-dispatched screenshot updates only. Never changes IAP fields or submits for review.
// https://developer.apple.com/documentation/appstoreconnectapi/managing-in-app-purchases
// https://developer.apple.com/documentation/appstoreconnectapi/delete-v1-inapppurchaseappstorereviewscreenshots-_id_
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, realpathSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

const type = "inAppPurchaseAppStoreReviewScreenshots";
const images = "/v1/" + type;
const products = [
    {key:"remove-ads", sku:"com.sonsigorta.game.remove_ads", kind:"NON_CONSUMABLE"},
    {key:"cash250", sku:"com.sonsigorta.game.cash250", kind:"CONSUMABLE"},
    {key:"cash750", sku:"com.sonsigorta.game.cash750", kind:"CONSUMABLE"},
    {key:"cash2000", sku:"com.sonsigorta.game.cash2000", kind:"CONSUMABLE"},
    {key:"theme-copper", sku:"com.sonsigorta.game.theme_copper", kind:"NON_CONSUMABLE"},
    {key:"theme-night", sku:"com.sonsigorta.game.theme_night", kind:"NON_CONSUMABLE"}
];
const hash = (bytes, algorithm = "sha256") => createHash(algorithm).update(bytes).digest("hex");
function check(value, reason) {
    if (!value) throw new Error(reason);
}

function validatePNG(png) {
    check(png.length > 45 && png.subarray(0, 8).toString("hex") === "89504e470d0a1a0a" &&
        png.toString("ascii", 12, 16) === "IHDR" && png.readUInt32BE(8) === 13 &&
        ["1206x2622", "1320x2868"].includes(png.readUInt32BE(16) + "x" + png.readUInt32BE(20)) &&
        png[24] === 8 && png[25] === 2, "Expected an original opaque RGB iPhone capture.");
    let data = false;
    for (let pos = 8; pos + 12 <= png.length;) {
        const length = png.readUInt32BE(pos);
        const kind = png.toString("ascii", pos + 4, pos + 8);
        pos += length + 12;
        check(pos <= png.length && kind !== "tRNS" && kind !== "acTL", "Invalid, transparent or animated PNG.");
        if (kind === "IDAT" && length) data = true;
        if (kind === "IEND" && !length && pos === png.length && data) return;
    }
    throw new Error("Incomplete screenshot PNG.");
}

function readCapture(root, relative) {
    const path = join(root, relative);
    check(realpathSync(path) === path, "Capture artifacts must not contain symbolic links.");
    const png = readFileSync(path);
    validatePNG(png);
    return png;
}

function reviewedImage(directory, sha) {
    check(/^[a-f0-9]{64}$/i.test(sha), "Expected the reviewed PNG SHA-256.");
    const root = realpathSync(directory);
    for (const file of readdirSync(root, {recursive:true})) {
        if (!/(^|\/)(tr|en)-shop\.png$/.test(file.replaceAll("\\", "/"))) continue;
        const png = readCapture(root, file);
        if (hash(png) === sha.toLowerCase()) return {...products[0], png, sha:hash(png)};
    }
    throw new Error("Reviewed PNG does not match the selected product evidence.");
}

function reviewedProducts(directory, approved) {
    check(/^[a-f0-9]{64}$/i.test(approved), "Expected the reviewed product manifest SHA-256.");
    const root = realpathSync(directory);
    const manifestPath = join(root, "SHA256SUMS.txt");
    check(realpathSync(manifestPath) === manifestPath, "Manifest must not be a symbolic link.");
    const manifest = readFileSync(manifestPath);
    check(hash(manifest) === approved.toLowerCase(), "Unapproved product capture manifest.");
    const entries = manifest.toString().split(/\r?\n/);
    // One original English review image per product, from the same accepted run.
    return products.map(product => {
        const path = "iphone-17-pro/en/en-iap-" + product.key + ".png";
        const png = readCapture(root, path);
        check(png.readUInt32BE(16) === 1206 && png.readUInt32BE(20) === 2622,
            "Expected a native iPhone 17 Pro product capture.");
        const sha = hash(png);
        const lines = entries.filter(line => line.endsWith("  ./" + path));
        check(lines.length === 1 && lines[0] === sha + "  ./" + path, "Product capture digest mismatch: " + product.key);
        console.log(product.sku, "reviewed capture", sha);
        return {...product, png, sha};
    });
}

async function uploadParts(png, parts) {
    check(Array.isArray(parts) && parts.length, "Missing Apple upload operations.");
    let sent = 0;
    for (const part of [...parts].sort((a, b) => a.offset - b.offset)) {
        const url = new URL(part.url);
        check(url.protocol === "https:" && !url.username && !url.password && part.method === "PUT" &&
              sent === part.offset && Number.isSafeInteger(part.length) &&
              part.length > 0 && sent + part.length <= png.length, "Invalid Apple upload operation.");
        const response = await fetch(url, {
            method:"PUT", headers:Object.fromEntries(part.requestHeaders.map(h => [h.name, h.value])),
            body:png.subarray(sent, sent + part.length), redirect:"error", signal:AbortSignal.timeout(45000)
        }).catch(() => null);
        check(response?.ok, "Review screenshot upload interrupted. Recheck reservation before retry.");
        sent += part.length;
    }
    check(sent === png.length, "Incomplete screenshot upload.");
}

function owner(env, build) {
    check(env.GITHUB_REPOSITORY === "ilker-Akbal/Son_sigorta" &&
        ["refs/heads/feat/idle-rework", "refs/heads/release/idle-store-146"].includes(env.GITHUB_REF) &&
        env.GITHUB_EVENT_NAME === "workflow_dispatch" && env.GITHUB_ACTOR === "ilker-Akbal" &&
        env.GITHUB_TRIGGERING_ACTOR === env.GITHUB_ACTOR, "Expected owner dispatch on an approved idle branch.");
    check(build?.attributes.processingState === "VALID" && Number(build.attributes.version) > 4 &&
        !build.attributes.expired, "Expected a processed current TestFlight build.");
}

function preservedFields(item) {
    return JSON.stringify(Object.fromEntries(["productId", "name", "inAppPurchaseType", "reviewNote", "familySharable", "contentHosting"]
        .map(key => [key, item.attributes[key]])));
}

function validateItem(item, product) {
    check(item?.type === "inAppPurchases" && /^[0-9]+$/.test(item.id) &&
        item.attributes.productId === product.sku && item.attributes.inAppPurchaseType === product.kind &&
        ["MISSING_METADATA", "READY_TO_SUBMIT"].includes(item.attributes.state), "Unexpected product or Apple review state: " + product.key);
    check(item.relationships?.appStoreReviewScreenshot &&
        Object.hasOwn(item.relationships.appStoreReviewScreenshot, "data"), "Cannot determine prior screenshot state.");
}

async function attach({source, get, write}, captures) {
    const page = await get(source + "/inAppPurchasesV2", {include:"appStoreReviewScreenshot", limit:200});
    check(!page.links?.next, "Incomplete app product inventory.");
    // Validate every local image and target before replacing any obsolete asset.
    const tasks = captures.map(product => {
        const matches = page.data.filter(item => item.attributes.productId === product.sku);
        check(matches.length === 1, "Missing or ambiguous app product: " + product.key);
        validateItem(matches[0], product);
        return {product, item:matches[0], fields:preservedFields(matches[0])};
    });
    for (const task of tasks) {
        const {product, fields} = task;
        const item = (await get("/v2/inAppPurchases/" + task.item.id, {include:"appStoreReviewScreenshot"})).data;
        validateItem(item, product);
        check(preservedFields(item) === fields, "Product fields changed before screenshot update.");
        const digest = hash(product.png, "md5"); // Required Apple file checksum, not an authenticity decision.
        const name = "SonSigorta-idle-" + product.key + "-" + product.sha.slice(0, 12) + ".png";
        const previous = item.relationships.appStoreReviewScreenshot.data;
        let image = previous ? (await get(images + "/" + previous.id)).data : null;
        if (image) {
            check(image.type === type && image.id === previous.id, "Unexpected screenshot resource.");
            const same = image.attributes.fileName === name && image.attributes.fileSize === product.png.length;
            if (!same) {
                check(image.attributes.assetDeliveryState?.state === "COMPLETE", "Prior screenshot is still processing; no replacement made.");
                await write(images + "/" + image.id, "DELETE");
                image = null;
            }
        }
        if (!image) image = (await write(images, "POST", {type,
            attributes:{fileName:name, fileSize:product.png.length},
            relationships:{inAppPurchaseV2:{data:{type:"inAppPurchases", id:item.id}}}
        })).data;
        const path = images + "/" + image.id;
        if (image.attributes.assetDeliveryState?.state === "AWAITING_UPLOAD" ||
            (!image.attributes.assetDeliveryState?.state && image.attributes.uploadOperations?.length)) {
            await uploadParts(product.png, image.attributes.uploadOperations);
            await write(path, "PATCH", {type, id:image.id, attributes:{uploaded:true, sourceFileChecksum:digest}});
        }
        for (let i = 0; i < 18; ++i) {
            image = (await get(path)).data;
            if (["COMPLETE", "FAILED"].includes(image.attributes.assetDeliveryState?.state)) break;
            await delay(3000);
        }
        check(image.attributes.assetDeliveryState?.state === "COMPLETE" &&
            (!image.attributes.sourceFileChecksum || image.attributes.sourceFileChecksum.toLowerCase() === digest),
            "Apple screenshot state is not verified. Inspect this reservation before retry.");
        const fresh = (await get("/v2/inAppPurchases/" + item.id, {include:"appStoreReviewScreenshot"})).data;
        check(preservedFields(fresh) === fields && fresh.relationships?.appStoreReviewScreenshot?.data?.id === image.id,
            "Screenshot relation or preserved product fields did not verify.");
        console.log(product.sku, "review screenshot COMPLETE; product fields and review note preserved", fresh.attributes.state);
    }
}

export async function attachReview(context) {
    owner(context.env, context.build);
    const capture = reviewedImage(join(context.env.RUNNER_TEMP, "iap-approval"), context.env.CAPTURE_SHA256);
    return attach(context, [capture]);
}

export async function attachProductReviews(context) {
    owner(context.env, context.build);
    const captures = reviewedProducts(join(context.env.RUNNER_TEMP, "iap-approval"), context.env.CAPTURE_SHA256);
    return attach(context, captures);
}
