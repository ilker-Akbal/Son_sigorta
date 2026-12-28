// Owner-dispatched metadata update only. Never submits an item to App Review.
// https://developer.apple.com/documentation/appstoreconnectapi/managing-in-app-purchases
import { createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";

const sku = "com.sonsigorta.game.remove_ads";
const id = "6852867759";
const type = "inAppPurchaseAppStoreReviewScreenshots";
const images = "/v1/" + type;
const reviewNote = "Open Son Sigorta, tap the gear in the top right, then Shop · Remove Ads. The first item is a one-time purchase. Tap its localized price to confirm with StoreKit. It removes the bottom banner and automatic full-screen ads. Optional rewarded videos remain. After reinstalling, use Restore purchases at the bottom of the same shop with the purchasing Apple Account. No district reset or sign-in to the game is required.";

function check(value, reason) {
    if (!value) throw new Error(reason);
}

function reviewedImage(directory, sha) {
    check(/^[a-f0-9]{64}$/i.test(sha), "Expected the reviewed PNG SHA-256.");
    for (const file of readdirSync(directory, {recursive: true})) {
        if (!/(^|\/)(tr|en)-shop\.png$/.test(file.replaceAll('\\', '/'))) continue;
        const png = readFileSync(join(directory, file));
        if (createHash("sha256").update(png).digest("hex") !== sha.toLowerCase()) continue;
        const size = png.readUInt32BE(16) + "x" + png.readUInt32BE(20);
        check(png.subarray(0, 8).toString("hex") === "89504e470d0a1a0a" &&
              ["1206x2622", "1320x2868"].includes(size) && png[24] === 8 && png[25] === 2,
              "Expected an original opaque RGB iPhone capture.");
        return png;
    }
    throw new Error("Reviewed PNG does not match the selected product evidence.");
}

async function uploadParts(png, parts) {
    let sent = 0;
    for (const part of [...parts].sort((a, b) => a.offset - b.offset)) {
        const url = new URL(part.url);
        check(url.protocol === "https:" && part.method === "PUT" && sent === part.offset &&
              part.length > 0 && sent + part.length <= png.length, "Invalid Apple upload operation.");
        const response = await fetch(url, {
            method: "PUT", headers: Object.fromEntries(part.requestHeaders.map(h => [h.name, h.value])),
            body: png.subarray(sent, sent + part.length), redirect: "error", signal: AbortSignal.timeout(45000)
        }).catch(() => null);
        check(response?.ok, "Review screenshot upload interrupted. Recheck reservation before retry.");
        sent += part.length;
    }
    check(sent === png.length, "Incomplete screenshot upload.");
}

export async function attachReview({env, build, source, get, write}) {
    check(env.GITHUB_REPOSITORY === "ilker-Akbal/Son_sigorta" && env.GITHUB_REF === "refs/heads/feat/idle-rework" &&
          env.GITHUB_EVENT_NAME === "workflow_dispatch" && env.GITHUB_ACTOR === "ilker-Akbal" &&
          env.GITHUB_TRIGGERING_ACTOR === env.GITHUB_ACTOR, "Expected owner dispatch on the idle branch.");
    check(build?.attributes.processingState === "VALID" && Number(build.attributes.version) > 4 &&
          !build.attributes.expired, "Expected a processed new TestFlight build.");
    const png = reviewedImage(join(env.RUNNER_TEMP, "iap-approval"), env.CAPTURE_SHA256);
    const digest = createHash("md5").update(png).digest("hex"); // App Store file checksum
    const page = await get(source + "/inAppPurchasesV2", {include: "appStoreReviewScreenshot"});
    const item = page.data.find(row => row.id === id);
    check(item?.attributes.productId === sku && item.attributes.inAppPurchaseType === "NON_CONSUMABLE" &&
          ["MISSING_METADATA", "READY_TO_SUBMIT"].includes(item.attributes.state),
          "Unexpected item, product type or Apple review state.");
    const relation = item.relationships?.appStoreReviewScreenshot;
    check(relation && Object.hasOwn(relation, "data"), "Cannot determine prior screenshot state.");
    const name = "SonSigorta-RemoveAds-" + env.CAPTURE_SHA256.slice(0, 12) + ".png";
    let image;
    if (relation.data) {
        image = (await get(images + "/" + relation.data.id)).data;
        check(image.attributes.fileName === name && image.attributes.fileSize === png.length,
              "A different review screenshot exists. It has not been replaced.");
    } else {
        image = (await write(images, "POST", {
            type, attributes: {fileName:name, fileSize:png.length},
            relationships:{inAppPurchaseV2:{data:{type:"inAppPurchases", id}}}
        })).data;
    }
    const path = images + "/" + image.id;
    if (image.attributes.assetDeliveryState?.state === "AWAITING_UPLOAD" ||
        (!image.attributes.assetDeliveryState?.state && image.attributes.uploadOperations?.length)) {
        await uploadParts(png, image.attributes.uploadOperations);
        await write(path, "PATCH", {type, id:image.id, attributes:{uploaded:true, sourceFileChecksum:digest}});
    }
    for (let i = 0; i < 18; ++i) {
        image = (await get(path)).data;
        const status = image.attributes.assetDeliveryState?.state;
        if (status === "COMPLETE" || status === "FAILED") break;
        await delay(3000);
    }
    check(image.attributes.assetDeliveryState?.state === "COMPLETE" &&
          (!image.attributes.sourceFileChecksum || image.attributes.sourceFileChecksum.toLowerCase() === digest),
          "Apple screenshot state is not verified. Check apple-status.");
    // A pending-image phrase in a longer owner note must not erase their instructions.
    const fresh = (await get("/v2/inAppPurchases/" + id)).data;
    check(fresh.attributes.productId === sku, "Unexpected IAP after upload.");
    const current = (fresh.attributes.reviewNote || "").trim();
    const placeholder = /^(?:(?:review )?screenshot (?:will be (?:added|uploaded)|pending)|(?:inceleme )?görseli (?:eklenecek|bekleniyor))[.!]?$/iu;
    if (current && !placeholder.test(current)) {
        console.log(sku, "review screenshot COMPLETE, preserved existing note", fresh.attributes.state,
            "restore instructions", /restore|geri yükle/iu.test(current),
            "possible pending reference", /screenshot (will be|pending)|görseli (eklenecek|bekleniyor)/iu.test(current));
        return;
    }
    const updated = (await write("/v2/inAppPurchases/" + id, "PATCH", {
        id, type:"inAppPurchases", attributes:{reviewNote}
    })).data;
    check(updated.attributes.productId === sku && updated.attributes.reviewNote === reviewNote, "Review note not confirmed.");
    console.log(sku, "review screenshot COMPLETE, purchase and restore instructions saved", updated.attributes.state);
}
