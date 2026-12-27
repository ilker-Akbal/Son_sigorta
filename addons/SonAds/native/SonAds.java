package com.sonsigorta.ads;

import android.app.Activity;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.FrameLayout;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdListener;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdSize;
import com.google.android.gms.ads.AdView;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayDeque;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;

/** Godot render thread exchanges immutable events with the Android UI thread. */
public final class SonAds extends GodotPlugin {
    private static final String TAG = "SonAds";
    private static final String[] PLACEMENTS = {"income", "production", "cash", "offline", "interstitial"};
    private static final String BREAK = "interstitial";
    private static final long EXPIRY_MS = 55 * 60_000L;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final AtomicBoolean busy = new AtomicBoolean(false);
    private final Map<String, Long> loaded = new ConcurrentHashMap<>();
    private final Map<String, RewardedAd> videos = new HashMap<>();
    private final Map<String, Long> retryAt = new HashMap<>();
    private final ArrayDeque<JSONObject> events = new ArrayDeque<>();
    private final Map<String, JSONObject> rewards = new HashMap<>();
    private SharedPreferences journal;
    private ConsentInformation consent;
    private InterstitialAd transition;
    private AdView banner;
    private int reportedHeight;
    private int gestureInset;
    private boolean debug, started, destroyed, initialized, initializing, hasBanner;
    private boolean waitingForConsent;
    private int generation;
    private volatile boolean foreground, allowed, automatic;

    public SonAds(Godot godot) {
        super(godot);
    }

    @Override public String getPluginName() { return TAG; }

    @Override public View onMainCreate(Activity activity) {
        debug = (activity.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        journal = activity.getSharedPreferences("son_ad_delivery", Activity.MODE_PRIVATE);
        synchronized (events) {
            for (Map.Entry<String, ?> row : journal.getAll().entrySet()) {
                try {
                    rewards.put(row.getKey(), new JSONObject(row.getValue().toString()));
                } catch (JSONException invalid) {
                    Log.w(TAG, "Invalid local reward record");
                }
            }
        }
        activity.findViewById(android.R.id.content).addOnLayoutChangeListener(
            (v,l,t,r,b,ol,ot,or,ob) -> { if (!destroyed && started) layoutBanner(); });
        return null;
    }

    private String unit(String placement) {
        if (debug) {
            switch (placement) {
                case "banner": return "ca-app-pub-3940256099942544/9214589741";
                case BREAK: return "ca-app-pub-3940256099942544/1033173712";
                default: return "ca-app-pub-3940256099942544/5224354917";
            }
        }
        switch (placement) {
            case "banner": return "ca-app-pub-6107626869594815/1156428596";
            case BREAK: return "ca-app-pub-6107626869594815/4659036826";
            case "income": return "ca-app-pub-6107626869594815/3345955153";
            case "production": return "ca-app-pub-6107626869594815/4904101919";
            case "cash": return "ca-app-pub-6107626869594815/2082497451";
            case "offline": return "ca-app-pub-6107626869594815/7616372653";
            default: throw new IllegalArgumentException(placement);
        }
    }

    private void trace(String message) {
        if (debug) Log.i(TAG, message);
    }

    private JSONObject event(String type, String place, String offer, String profile) {
        try {
            return new JSONObject().put("type", type).put("placement", place)
                .put("offer_id", offer).put("profile_id", profile);
        } catch (JSONException impossible) {
            throw new IllegalArgumentException(impossible);
        }
    }

    private void emit(JSONObject event) {
        synchronized (events) {
            events.add(event);
        }
    }

    @UsedByGodot public String poll_events() {
        synchronized (events) {
            if (events.isEmpty() && rewards.isEmpty()) return "[]";
            JSONArray array = new JSONArray();
            while (!events.isEmpty()) array.put(events.removeFirst());
            for (JSONObject pending : rewards.values()) array.put(pending);
            return array.toString();
        }
    }

    // Only OnUserEarnedReward can write a grant. Re-delivery is idempotent on the Godot side.
    private void earned(String place, String offer, String profile) {
        JSONObject value = event("reward", place, offer, profile);
        synchronized (events) {
            rewards.put(offer, value);
            if (!journal.edit().putString(offer, value.toString()).commit()) {
                Log.w(TAG, "Reward journal unavailable; retaining in memory");
            }
        }
        trace("earned " + place);
    }

    @UsedByGodot public void ack_reward(String offer) {
        synchronized (events) {
            if (rewards.containsKey(offer) && journal.edit().remove(offer).commit()) {
                rewards.remove(offer);
                trace("committed");
            }
        }
    }

    @UsedByGodot public void start() {
        ui.post(() -> {
            if (destroyed || started) return;
            started = true;
            trace("QA Google demo ads " + MobileAds.getVersion());
            layoutBanner();
            consent = UserMessagingPlatform.getConsentInformation(getActivity());
            refreshConsent();
            tick();
        });
    }

    private void refreshConsent() {
        consent.requestConsentInfoUpdate(getActivity(), new ConsentRequestParameters.Builder().build(),
            () -> {
                if (destroyed) return;
                if (consent.getConsentStatus() == ConsentInformation.ConsentStatus.REQUIRED) {
                    waitingForConsent = true;
                    offerConsent();
                } else {
                    consentResult();
                }
            },
            error -> {
                if (destroyed) return;
                trace("consent update unavailable: " + error.getErrorCode());
                consentResult(); // UMP may still grant permission based on previous consent.
                if (!allowed) ui.postDelayed(() -> {
                    if (!destroyed && foreground && !allowed) refreshConsent();
                }, 60_000);
            });
    }

    private void offerConsent() {
        if (waitingForConsent && foreground && busy.compareAndSet(false, true)) {
            waitingForConsent = false;
            openForm(false);
        }
    }

    @UsedByGodot public void privacy_options() {
        if (busy.compareAndSet(false, true)) ui.post(() -> openForm(true));
    }

    private void openForm(boolean options) {
        emit(event("opened", "privacy", "", ""));
        allowed = false;
        resetInventory();
        if (options) {
            UserMessagingPlatform.showPrivacyOptionsForm(getActivity(), error -> finishForm());
        } else {
            UserMessagingPlatform.loadAndShowConsentFormIfRequired(getActivity(), error -> finishForm());
        }
    }

    private void finishForm() {
        busy.set(false);
        emit(event("closed", "privacy", "", ""));
        if (!destroyed) consentResult();
    }

    private void consentResult() {
        boolean required = consent.getPrivacyOptionsRequirementStatus()
            == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
        allowed = consent.canRequestAds();
        trace("UMP allowed=" + allowed + " privacy_options=" + required);
        try {
            emit(new JSONObject().put("type", "consent").put("required", required));
        } catch (JSONException impossible) {
            throw new IllegalArgumentException(impossible);
        }
        if (!allowed) {
            resetInventory();
        } else if (!initializing && !initialized) {
            initializing = true;
            MobileAds.initialize(getActivity().getApplicationContext(), status -> ui.post(() -> {
                initializing = false;
                initialized = true;
                fill();
            }));
        } else {
            fill();
        }
    }

    // Ads are consumed by show(), expire within an hour, and retry with a bounded delay on failure.
    private void resetInventory() {
        generation++;
        loaded.clear();
        retryAt.clear();
        videos.clear();
        transition = null;
        removeBanner();
    }

    private void tick() {
        if (destroyed) return;
        fill();
        ui.postDelayed(this::tick, 10_000);
    }

    private void fill() {
        if (!initialized || !allowed || destroyed || !foreground || busy.get()) return;
        if (!consent.canRequestAds()) {
            allowed = false;
            resetInventory();
            return;
        }
        layoutBanner();
        long now = SystemClock.elapsedRealtime();
        for (String place : PLACEMENTS) {
            if (place.equals(BREAK) && !automatic) continue;
            if (loaded.getOrDefault(place, 0L) > now || retryAt.getOrDefault(place, 0L) > now) continue;
            loaded.remove(place);
            videos.remove(place);
            int request = generation;
            retryAt.put(place, Long.MAX_VALUE);
            if (place.equals(BREAK)) {
                transition = null;
                InterstitialAd.load(getActivity(), unit(place), new AdRequest.Builder().build(),
                    new InterstitialAdLoadCallback() {
                        @Override public void onAdLoaded(InterstitialAd ad) {
                            if (request != generation) return;
                            transition = ad;
                            ready(place);
                        }
                        @Override public void onAdFailedToLoad(LoadAdError error) {
                            failed(request, place, error);
                        }
                    });
            } else {
                RewardedAd.load(getActivity(), unit(place), new AdRequest.Builder().build(),
                    new RewardedAdLoadCallback() {
                        @Override public void onAdLoaded(RewardedAd ad) {
                            if (request != generation) return;
                            videos.put(place, ad);
                            ready(place);
                        }
                        @Override public void onAdFailedToLoad(LoadAdError error) {
                            failed(request, place, error);
                        }
                    });
            }
        }
    }

    private void ready(String place) {
        loaded.put(place, SystemClock.elapsedRealtime() + EXPIRY_MS);
        retryAt.remove(place);
        trace("loaded " + place);
    }

    private void failed(int request, String place, LoadAdError error) {
        if (request != generation) return;
        retryAt.put(place, SystemClock.elapsedRealtime() + 45_000);
        trace("no ad " + place + " " + error.getCode());
    }

    private boolean eligible(String place) {
        return foreground && allowed && (!place.equals(BREAK) || automatic)
            && loaded.getOrDefault(place, 0L) > SystemClock.elapsedRealtime();
    }

    @UsedByGodot public boolean ready_for(String place) {
        return !busy.get() && eligible(place);
    }

    @UsedByGodot public boolean show_ad(String place, String offer, String profile) {
        if (!place.equals(BREAK) && (offer.isEmpty() || profile.isEmpty())) return false;
        if (!eligible(place) || !busy.compareAndSet(false, true)) return false;
        ui.post(() -> present(place, offer, profile));
        return true;
    }

    private void present(String place, String offer, String profile) {
        FullScreenContentCallback callback = new FullScreenContentCallback() {
            boolean done;
            private void finish(String type) {
                if (done) return;
                done = true;
                trace(type + " " + place);
                emit(event(type, place, offer, profile));
                busy.set(false);
                fill();
            }
            @Override public void onAdFailedToShowFullScreenContent(AdError error) { finish("failed"); }
            @Override public void onAdDismissedFullScreenContent() { finish("closed"); }
            @Override public void onAdShowedFullScreenContent() {
                trace("opened " + place);
                emit(event("opened", place, offer, profile));
            }
        };
        if (!eligible(place) || destroyed || !consent.canRequestAds()) {
            busy.set(false);
            emit(event("failed", place, offer, profile));
            return;
        }
        loaded.remove(place);
        hideBanner();
        if (place.equals(BREAK)) {
            InterstitialAd ad = transition;
            transition = null;
            ad.setFullScreenContentCallback(callback);
            ad.show(getActivity());
        } else {
            RewardedAd ad = videos.remove(place);
            ad.setFullScreenContentCallback(callback);
            ad.show(getActivity(), reward -> earned(place, offer, profile));
        }
    }

    @UsedByGodot public void set_banner(boolean enabled) {
        if (automatic == enabled) return;
        automatic = enabled;
        ui.post(() -> {
            if (!enabled) {
                reportedHeight = 0;
                hideBanner();
            } else {
                layoutBanner();
                fill();
            }
        });
    }

    private void hideBanner() {
        if (banner != null) {
            banner.setVisibility(View.INVISIBLE);
            banner.pause();
        }
    }

    private void removeBanner() {
        if (banner == null) return;
        if (banner.getParent() instanceof ViewGroup) ((ViewGroup) banner.getParent()).removeView(banner);
        banner.destroy();
        banner = null;
        hasBanner = false;
    }

    @SuppressWarnings("deprecation") // Standard anchored size leaves room for the dock on short screens.
    private void layoutBanner() {
        if (!started || destroyed || !automatic || !foreground || busy.get()) return;
        Activity activity = getActivity();
        FrameLayout content = activity.findViewById(android.R.id.content);
        int width = content.getWidth();
        if (width <= 0) return;
        WindowInsets insets = content.getRootWindowInsets();
        int bottom = 0, left = 0, right = 0;
        if (insets != null) {
            if (Build.VERSION.SDK_INT >= 30) {
                android.graphics.Insets safe = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.mandatorySystemGestures());
                bottom = safe.bottom;
                left = safe.left;
                right = safe.right;
            } else {
                bottom = insets.getSystemWindowInsetBottom();
                left = insets.getSystemWindowInsetLeft();
                right = insets.getSystemWindowInsetRight();
            }
        }
        int dp = (int) ((width - left - right) / activity.getResources().getDisplayMetrics().density);
        if (dp <= 0) return;
        AdSize size = AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(activity, dp);
        int height = size.getHeightInPixels(activity);
        if (height <= 0) return;
        if (height != reportedHeight || bottom != gestureInset) {
            gestureInset = bottom;
            reportedHeight = height;
            try {
                emit(new JSONObject().put("type", "banner").put("height", height).put("bottom", bottom));
            } catch (JSONException impossible) {
                throw new IllegalArgumentException(impossible);
            }
            trace("banner height px=" + height + " bottom=" + bottom);
        }
        if (!allowed || !initialized || !consent.canRequestAds()) return;
        if (banner != null && !size.equals(banner.getAdSize())) removeBanner();
        if (banner == null) {
            if (retryAt.getOrDefault("banner", 0L) > SystemClock.elapsedRealtime()) return;
            AdView view = new AdView(activity);
            banner = view;
            view.setAdSize(size);
            view.setAdUnitId(unit("banner"));
            view.setVisibility(View.INVISIBLE);
            view.setAdListener(new AdListener() {
                @Override public void onAdLoaded() {
                    if (view != banner) return;
                    hasBanner = true;
                    trace("loaded banner");
                    layoutBanner();
                }
                @Override public void onAdFailedToLoad(LoadAdError error) {
                    if (view != banner) return;
                    trace("no banner " + error.getCode());
                    if (!hasBanner) {
                        retryAt.put("banner", SystemClock.elapsedRealtime() + 60_000);
                        removeBanner();
                    }
                }
            });
            FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(size.getWidthInPixels(activity),
                height, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
            params.setMargins(left, 0, right, bottom);
            content.addView(view, params);
            view.loadAd(new AdRequest.Builder().build());
        } else {
            FrameLayout.LayoutParams params = (FrameLayout.LayoutParams) banner.getLayoutParams();
            if (params.bottomMargin != bottom || params.leftMargin != left || params.rightMargin != right) {
                params.setMargins(left, 0, right, bottom);
                banner.setLayoutParams(params);
            }
            if (hasBanner && banner.getVisibility() != View.VISIBLE) {
                banner.resume();
                banner.setVisibility(View.VISIBLE);
            }
        }
    }

    @Override public void onMainPause() {
        foreground = false;
        hideBanner();
    }

    @Override public void onMainResume() {
        foreground = true;
        offerConsent();
        layoutBanner();
        fill();
    }

    @Override public void onMainDestroy() {
        destroyed = true;
        foreground = false;
        ui.removeCallbacksAndMessages(null);
        resetInventory();
    }
}
