// All UIKit, Google Mobile Ads and UMP calls run on the main queue. No scene
// owns an outstanding reward: its identifiers are captured before presentation.
#import <GoogleMobileAds/GoogleMobileAds.h>
#import <UserMessagingPlatform/UserMessagingPlatform.h>
#import <AppTrackingTransparency/AppTrackingTransparency.h>

#if TARGET_OS_SIMULATOR && defined(SON_PRODUCTION_ADS)
#error Simulator accepts test units only
#endif

static NSString *unit(NSString *slot) {
#ifdef SON_PRODUCTION_ADS
    NSDictionary *ids = @{@"banner":@"8240711696", @"interstitial":@"1288290538",
                          @"income":@"1675303348", @"production":@"6349045524",
                          @"cash":@"4251842719", @"offline":@"7285200169"};
    return [@"ca-app-pub-6107626869594815/" stringByAppendingString:ids[slot]];
#else
    if ([slot isEqualToString:@"banner"]) return @"ca-app-pub-3940256099942544/2435281174";
    if ([slot isEqualToString:@"interstitial"]) return @"ca-app-pub-3940256099942544/4411468910";
    return @"ca-app-pub-3940256099942544/1712485313";
#endif
}

static void onMain(dispatch_block_t run) {
    if (NSThread.isMainThread) run();
    else dispatch_sync(dispatch_get_main_queue(), run);
}

static UIViewController *root(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive ||
            ![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (window.isKeyWindow) return window.rootViewController;
    }
    return nil;
}

#if TARGET_OS_SIMULATOR
// Only event names and error codes. No identifiers, callbacks, ad content,
// pricing or purchase data are included in the simulator evidence.
static void trace(NSString *line) {
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *file = [dir URLByAppendingPathComponent:@"son-ads-events.txt"];
    if (![NSFileManager.defaultManager fileExistsAtPath:file.path])
        [NSFileManager.defaultManager createFileAtPath:file.path contents:nil attributes:nil];
    NSFileHandle *log = [NSFileHandle fileHandleForWritingAtPath:file.path];
    [log seekToEndOfFile];
    [log writeData:[[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    [log closeFile];
}
// Isolated transport fault for the simulator's offline test only. This
// protocol cannot return consent information or any HTTP response.
@interface SonUMPOfflineProtocol : NSURLProtocol
@end
@implementation SonUMPOfflineProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    return [request.URL.host.lowercaseString isEqualToString:@"fundingchoicesmessages.google.com"];
}
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    dispatch_async(dispatch_get_main_queue(), ^{ trace(@"UMP transport offline"); });
    [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain
        code:NSURLErrorNotConnectedToInternet userInfo:nil]];
}
- (void)stopLoading {}
@end

// Never dump NSError, userInfo, URLs, vendor strings or device identifiers.
// Match the numeric codes to the pinned UMPError.h, not localized text.
static void traceError(NSString *stage, NSError *error) {
    NSString *reason = @"unclassified";
    BOOL ump = [error.domain isEqualToString:UMPErrorDomain];
    if (ump) {
        switch (error.code) {
            case UMPRequestErrorCodeInternal: reason = @"update internal"; break;
            case UMPRequestErrorCodeInvalidAppID: reason = @"invalid app ID"; break;
            case UMPRequestErrorCodeNetwork: reason = @"update network"; break;
            case UMPRequestErrorCodeMisconfiguration: reason = @"message configuration"; break;
            case UMPFormErrorCodeInternal: reason = @"form internal"; break;
            case UMPFormErrorCodeAlreadyUsed: reason = @"form reused"; break;
            case UMPFormErrorCodeUnavailable: reason = @"form unavailable"; break;
            case UMPFormErrorCodeTimeout: reason = @"form load timed out"; break;
            case UMPFormErrorCodeInvalidViewController: reason = @"invalid presenting controller"; break;
        }
    }
    BOOL network = [error.domain isEqualToString:NSURLErrorDomain];
    if (network) reason = error.code == NSURLErrorTimedOut ? @"network timeout" : @"network error";
    trace([NSString stringWithFormat:@"UMP %@ failed domain=%@ code=%ld reason=%@", stage,
        ump || network ? error.domain : @"other", (long)error.code, reason]);
}

static void tracePresenter(UIViewController *vc) {
    UIWindow *window = vc.viewIfLoaded.window;
    trace([NSString stringWithFormat:@"UMP presenter main=%d active=%d foreground=%d key=%d attached=%d root=%d blocked=%d",
        NSThread.isMainThread, UIApplication.sharedApplication.applicationState == UIApplicationStateActive,
        window.windowScene && window.windowScene.activationState == UISceneActivationStateForegroundActive,
        window.isKeyWindow, window != nil, vc && vc == window.rootViewController,
        vc.presentedViewController != nil || vc.isBeingDismissed || vc.isBeingPresented]);
}
#else
#define trace(...) ((void)0)
#endif

@interface SonAdController : NSObject <GADBannerViewDelegate, GADFullScreenContentDelegate>
@end

@implementation SonAdController {
    NSMutableArray *_events;
    NSMutableDictionary *_rewardMailbox;
    NSURL *_file;
    BOOL _dirty;
    BOOL _started;
    BOOL _consenting;
    BOOL _updatingConsent;
    BOOL _consentReady;
    BOOL _requestingTracking;
    BOOL _trackingDismissed;
    BOOL _trackingRetry;
    BOOL _initializing;
    BOOL _initialized;
    BOOL _wantsBanner;
    BOOL _hasBanner;
    BOOL _bannerOverlay;
    BOOL _purchasing;
    BOOL _retryBanner;
    GADBannerView *_banner;
    CGFloat _width;
    NSInteger _generation;
    ATTrackingManagerAuthorizationStatus _trackingStatus;
    NSMutableDictionary *_loaded;
    NSMutableSet *_loading;
    NSDictionary *_current;
    id<GADFullScreenPresentingAd> _presenting;
}

+ (instancetype)shared {
    static SonAdController *controller;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ controller = [SonAdController new]; });
    return controller;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _events = [NSMutableArray new];
    _loaded = [NSMutableDictionary new];
    _loading = [NSMutableSet new];
    NSURL *folder = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    _file = [folder URLByAppendingPathComponent:@"SonPendingAdRewards.plist"];
    _rewardMailbox = [NSMutableDictionary dictionaryWithContentsOfURL:_file] ?: [NSMutableDictionary new];
    return self;
}

- (void)saveMailbox {
    [NSFileManager.defaultManager createDirectoryAtURL:_file.URLByDeletingLastPathComponent
                          withIntermediateDirectories:YES attributes:nil error:nil];
    _dirty = ![_rewardMailbox writeToURL:_file atomically:YES];
    if (!_dirty) [_file setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
}

- (void)ack:(NSString *)offerID {
    if (!_rewardMailbox[offerID]) return;
    [_rewardMailbox removeObjectForKey:offerID];
    [self saveMailbox];
    trace(@"acknowledged");
}

- (char *)drain {
    if (_dirty) [self saveMailbox];
    if (!_events.count && !_rewardMailbox.count) return strdup("[]");
    NSArray *events = [_events arrayByAddingObjectsFromArray:_rewardMailbox.allValues];
    NSData *data = [NSJSONSerialization dataWithJSONObject:events options:0 error:nil];
    if (!data) return strdup("[]");
    [_events removeAllObjects];
    return strdup([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding].UTF8String);
}

- (void)send:(NSString *)type details:(NSDictionary *)details {
    NSMutableDictionary *event = [details mutableCopy];
    event[@"type"] = type;
    [_events addObject:event];
    trace([NSString stringWithFormat:@"%@ %@", type, details[@"placement"] ?: @""]);
}

- (BOOL)busy { return _consenting || _requestingTracking || _presenting || _bannerOverlay || _purchasing; }

- (BOOL)setPurchasing:(BOOL)enabled {
    if (enabled && [self busy]) return NO;
    _purchasing = enabled;
    [self refreshBanner];
    return YES;
}

- (void)start {
    if (_started) return;
    _started = YES;
#if TARGET_OS_SIMULATOR
    trace(@"session start");
    // A second, isolated listing capture uses the actual no-fill layout.
    // No test units, simulated ownership or synthetic callbacks in that run.
    if ([NSProcessInfo.processInfo.environment[@"SON_CAPTURE_WITHOUT_ADS"] isEqualToString:@"1"]) {
        trace(@"listing capture without ad requests");
        return;
    }
    if ([NSProcessInfo.processInfo.environment[@"SON_TEST_UMP_OFFLINE"] isEqualToString:@"1"]) {
        [NSURLProtocol registerClass:SonUMPOfflineProtocol.class];
    }
    // start's existing guard makes this first-install reset run only once.
    if ([NSProcessInfo.processInfo.environment[@"SON_TEST_UMP_FRESH_EEA"] isEqualToString:@"1"]) {
        [UMPConsentInformation.sharedInstance reset];
        trace(@"UMP QA fresh reset");
    }
#endif
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(activated:)
        name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resigned:)
        name:UIApplicationWillResignActiveNotification object:nil];
    [self updateConsent];
}

- (void)activated:(NSNotification *)notification {
    trace(@"app active");
    if (!_requestingTracking) _trackingDismissed = NO;
    [self syncTrackingStatus];
    if (_consentReady && !_updatingConsent && !_consenting && !_requestingTracking) [self applyConsent];
}

- (void)invalidateAds {
    _generation++;
    [_loaded removeAllObjects];
    [_loading removeAllObjects];
    if (_bannerOverlay) {
        _bannerOverlay = NO;
        [self send:@"closed" details:@{@"placement":@"banner"}];
    }
    [self removeBanner];
}

- (void)resigned:(NSNotification *)notification {
    trace(@"app inactive");
    // Stop banner refresh and discard cached creatives before Settings can
    // change ATT. An already earned reward keeps its original local receipt.
    [self invalidateAds];
}

- (void)syncTrackingStatus {
    ATTrackingManagerAuthorizationStatus status = ATTrackingManager.trackingAuthorizationStatus;
    if (_trackingStatus == status) return;
    BOOL revoked = _trackingStatus == ATTrackingManagerAuthorizationStatusAuthorized &&
        status != ATTrackingManagerAuthorizationStatusAuthorized;
    _trackingStatus = status;
    [self invalidateAds];
    if (revoked && _presenting) {
        // An ad opened before a trip to Settings must not resume with the old
        // permission. Do not discard any reward already written to the mailbox.
        id<GADFullScreenPresentingAd> ad = _presenting;
        ad.fullScreenContentDelegate = nil;
        [root() dismissViewControllerAnimated:NO completion:nil];
        [self end:ad result:@"closed"];
    }
    NSString *name = @"pending";
    if (status == ATTrackingManagerAuthorizationStatusAuthorized) name = @"authorized";
    else if (status == ATTrackingManagerAuthorizationStatusDenied) name = @"denied";
    else if (status == ATTrackingManagerAuthorizationStatusRestricted) name = @"restricted";
    trace([@"ATT settled " stringByAppendingString:name]);
}

- (void)updateConsent {
    if (_updatingConsent) return;
    _updatingConsent = YES;
    _consentReady = NO;
#if TARGET_OS_SIMULATOR
    trace(@"UMP update request");
    UMPRequestParameters *parameters = [UMPRequestParameters new];
    if ([NSProcessInfo.processInfo.environment[@"SON_TEST_UMP_FRESH_EEA"] isEqualToString:@"1"]) {
        // Simulators are UMP test devices; no device identifier is needed.
        UMPDebugSettings *debug = [UMPDebugSettings new];
        debug.geography = UMPDebugGeographyEEA;
        parameters.debugSettings = debug;
        trace(@"UMP QA geography EEA");
    }
    [UMPConsentInformation.sharedInstance requestConsentInfoUpdateWithParameters:parameters
#else
    [UMPConsentInformation.sharedInstance requestConsentInfoUpdateWithParameters:[UMPRequestParameters new]
#endif
        completionHandler:^(NSError *error) {
            self->_updatingConsent = NO;
#if TARGET_OS_SIMULATOR
            if (error) traceError(@"update", error);
            UMPConsentInformation *info = UMPConsentInformation.sharedInstance;
            trace([NSString stringWithFormat:@"UMP update status=%ld form=%ld",
                (long)info.consentStatus, (long)info.formStatus]);
#endif
            if (error) {
                trace([NSString stringWithFormat:@"UMP error %ld", (long)error.code]);
                // UMP may retain a valid previous decision after a network
                // failure. canRequestAds remains the authority for that case.
                self->_consentReady = YES;
                [self applyConsent];
                if (!UMPConsentInformation.sharedInstance.canRequestAds)
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 90 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                        if (![self busy] && !UMPConsentInformation.sharedInstance.canRequestAds) [self updateConsent];
                    });
                return;
            }
            self->_consentReady = NO;
            [self consentForm:NO];
        }];
}

- (void)consentForm:(BOOL)options {
    UIViewController *vc = root();
#if TARGET_OS_SIMULATOR
    tracePresenter(vc);
#endif
    if (!vc || vc.presentedViewController || [self busy]) {
        if (!options) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [self consentForm:NO];
        });
        else [self send:@"failed" details:@{@"placement":@"privacy"}];
        return;
    }
    _consenting = YES;
    _consentReady = NO;
    if (options) [self invalidateAds];
    [self refreshBanner];
    [self send:@"opened" details:@{@"placement":@"privacy"}];
#if TARGET_OS_SIMULATOR
    NSString *stage = options ? @"options" : @"form";
    trace([NSString stringWithFormat:@"UMP %@ request", stage]);
    NSTimeInterval began = NSProcessInfo.processInfo.systemUptime;
#endif
    void (^finished)(NSError *) = ^(NSError *error) {
#if TARGET_OS_SIMULATOR
        if (error) traceError(stage, error);
        else trace([NSString stringWithFormat:@"UMP %@ closed status=%ld", stage,
            (long)UMPConsentInformation.sharedInstance.consentStatus]);
        trace([NSString stringWithFormat:@"UMP completion main=%d elapsed_ms=%.0f", NSThread.isMainThread,
            1000 * (NSProcessInfo.processInfo.systemUptime - began)]);
#endif
        self->_consenting = NO;
        self->_consentReady = YES;
        [self send:error ? @"failed" : @"closed" details:@{@"placement":@"privacy"}];
        [self applyConsent];
    };
    if (options) [UMPConsentForm presentPrivacyOptionsFormFromViewController:vc completionHandler:finished];
    else [UMPConsentForm loadAndPresentIfRequiredFromViewController:vc completionHandler:finished];
}

- (BOOL)trackingDecisionReady {
    [self syncTrackingStatus];
    if (_requestingTracking) return NO;
    if (_trackingStatus != ATTrackingManagerAuthorizationStatusNotDetermined) return YES;
    if (_trackingDismissed) return NO;
    // UMP can present ATT itself if an IDFA message is configured. This fallback
    // runs only after its completion, so two permission prompts cannot overlap.
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    UIViewController *vc = root();
    if (!vc || vc.presentedViewController || [self busy]) {
        if (!_trackingRetry) {
            _trackingRetry = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                self->_trackingRetry = NO;
                if (self->_consentReady) [self applyConsent];
            });
        }
        return NO;
    }
    _requestingTracking = YES;
    [self refreshBanner];
    [self send:@"opened" details:@{@"placement":@"privacy"}];
    trace(@"ATT request");
    [ATTrackingManager requestTrackingAuthorizationWithCompletionHandler:^(ATTrackingManagerAuthorizationStatus status) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_requestingTracking = NO;
            // A system interruption can leave ATT unresolved. Keep the game
            // open without immediately presenting the same prompt again.
            self->_trackingDismissed = ATTrackingManager.trackingAuthorizationStatus == ATTrackingManagerAuthorizationStatusNotDetermined;
            [self syncTrackingStatus];
            [self send:@"closed" details:@{@"placement":@"privacy"}];
            [self applyConsent];
        });
    }];
    return NO;
}

- (void)applyConsent {
    UMPConsentInformation *info = UMPConsentInformation.sharedInstance;
    BOOL required = info.privacyOptionsRequirementStatus == UMPPrivacyOptionsRequirementStatusRequired;
    [self send:@"consent" details:@{@"required":@(required)}];
    trace([NSString stringWithFormat:@"UMP canRequestAds=%d", info.canRequestAds]);
    if (!_consentReady || _updatingConsent || _consenting) return;
    if (!info.canRequestAds) { [self invalidateAds]; return; }
    if (![self trackingDecisionReady] ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (_initialized) { [self preload]; return; }
    if (_initializing) return;
    _initializing = YES;
    GADMobileAds *ads = GADMobileAds.sharedInstance;
    ads.requestConfiguration.publisherPrivacyPersonalizationState = GADPublisherPrivacyPersonalizationStateDisabled;
    [ads.requestConfiguration setPublisherFirstPartyIDEnabled:NO];
    ads.requestConfiguration.coarseLocationCollectionEnabled = NO;
    ads.requestConfiguration.maxAdContentRating = GADMaxAdContentRatingGeneral;
    // Google supports ads after an ATT denial without sending IDFA. Keep the
    // same non-personalized, first-party-ID-disabled configuration in both
    // paths; rewarded gameplay is never conditional on accepting tracking.
    // https://developers.google.com/admob/ios/privacy/idfa
    trace(@"GMA start");
    [ads startWithCompletionHandler:^(GADInitializationStatus *status) {
        self->_initializing = NO;
        self->_initialized = YES;
        trace(@"GMA initialized");
        [self preload];
    }];
}

- (BOOL)allowed {
    ATTrackingManagerAuthorizationStatus status = ATTrackingManager.trackingAuthorizationStatus;
    return _initialized && _consentReady && !_updatingConsent && !_consenting && !_requestingTracking &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        status != ATTrackingManagerAuthorizationStatusNotDetermined && status == _trackingStatus &&
        UMPConsentInformation.sharedInstance.canRequestAds;
}

- (void)preload {
    [self refreshBanner];
    for (NSString *slot in @[@"income", @"production", @"cash", @"offline", @"interstitial"]) [self load:slot];
}

- (void)load:(NSString *)slot {
    if (![self allowed] || _loaded[slot] || [_loading containsObject:slot]) return;
    [_loading addObject:slot];
    NSInteger generation = _generation;
    void (^receive)(id, NSError *) = ^(id ad, NSError *error) {
        if (self->_generation != generation) return;
        [self->_loading removeObject:slot];
        if (!ad || error || ![self allowed]) {
            trace([NSString stringWithFormat:@"no fill %@ %ld", slot, (long)error.code]);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                [self load:slot];
            });
            return;
        }
        trace([@"ready " stringByAppendingString:slot]);
        self->_loaded[slot] = ad;
        // Do not retain an expired creative across a long idle period.
        __weak id old = ad;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3300LL * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (!old || self->_loaded[slot] != old) return;
            [self->_loaded removeObjectForKey:slot];
            [self load:slot];
        });
    };
    trace([@"request " stringByAppendingString:slot]);
    if ([slot isEqualToString:@"interstitial"])
        [GADInterstitialAd loadWithAdUnitID:unit(slot) request:[GADRequest request] completionHandler:receive];
    else [GADRewardedAd loadWithAdUnitID:unit(slot) request:[GADRequest request] completionHandler:receive];
}

- (BOOL)ready:(NSString *)slot {
    return [self allowed] && ![self busy] && _loaded[slot] != nil;
}

- (BOOL)show:(NSString *)slot offer:(NSString *)offer profile:(NSString *)profile {
    UIViewController *vc = root();
    if (![self ready:slot] || !vc || vc.presentedViewController) return NO;
    BOOL interstitial = [slot isEqualToString:@"interstitial"];
    if (!interstitial && (!offer.length || !profile.length || _rewardMailbox[offer])) return NO;
    id ad = _loaded[slot];
    [_loaded removeObjectForKey:slot];
    if (![ad canPresentFromRootViewController:vc error:nil]) {
        [self load:slot];
        return NO;
    }
    NSDictionary *context = @{@"placement":slot, @"offer_id":offer, @"profile_id":profile};
    _current = context;
    _presenting = ad;
    _presenting.fullScreenContentDelegate = self;
    [self refreshBanner];
    if (interstitial) [(GADInterstitialAd *)ad presentFromRootViewController:vc];
    else [(GADRewardedAd *)ad presentFromRootViewController:vc userDidEarnRewardHandler:^{
        // This block is the sole origin of a reward. Keep its original context
        // even if dismissal or a controller change already occurred.
        NSMutableDictionary *record = [context mutableCopy];
        record[@"type"] = @"reward";
        self->_rewardMailbox[offer] = record;
        [self saveMailbox];
        trace([@"reward " stringByAppendingString:slot]);
    }];
    return YES;
}

- (void)adWillPresentFullScreenContent:(id<GADFullScreenPresentingAd>)ad {
    if (_presenting == ad) [self send:@"opened" details:_current];
}

- (void)end:(id<GADFullScreenPresentingAd>)ad result:(NSString *)type {
    if (_presenting != ad) return;
    [self send:type details:_current];
    NSString *slot = _current[@"placement"];
    _current = nil;
    _presenting = nil;
    [self refreshBanner];
    [self load:slot];
}

- (void)adDidDismissFullScreenContent:(id<GADFullScreenPresentingAd>)ad {
    [self end:ad result:@"closed"];
}

- (void)ad:(id<GADFullScreenPresentingAd>)ad didFailToPresentFullScreenContentWithError:(NSError *)error {
    [self end:ad result:@"failed"];
}

- (void)removeBanner {
    _banner.delegate = nil;
    [_banner removeFromSuperview];
    _banner = nil;
    _hasBanner = NO;
}

- (void)enableBanner:(BOOL)enabled {
    _wantsBanner = enabled;
    [self refreshBanner];
}

- (void)refreshBanner {
    UIViewController *vc = root();
    if (!_wantsBanner || [self busy] || !vc || vc.presentedViewController || ![self allowed]) {
        _banner.hidden = YES;
        return;
    }
    UIEdgeInsets safe = vc.view.safeAreaInsets;
    CGFloat width = floor(vc.view.bounds.size.width - safe.left - safe.right);
    if (width < 200 || _retryBanner) return;
    if (_banner && _width == width) { _banner.hidden = !_hasBanner; return; }
    [self removeBanner];
    _width = width;
    GADAdSize size = GADLargePortraitAnchoredAdaptiveBannerAdSizeWithWidth(width);
    _banner = [[GADBannerView alloc] initWithAdSize:size];
    _banner.translatesAutoresizingMaskIntoConstraints = NO;
    _banner.hidden = YES;
    _banner.adUnitID = unit(@"banner");
    _banner.rootViewController = vc;
    _banner.delegate = self;
    [vc.view addSubview:_banner];
    UILayoutGuide *guide = vc.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_banner.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor],
        [_banner.centerXAnchor constraintEqualToAnchor:guide.centerXAnchor],
        [_banner.widthAnchor constraintEqualToConstant:size.size.width],
        [_banner.heightAnchor constraintEqualToConstant:size.size.height]
    ]];
    NSInteger pixels = (NSInteger)ceil(size.size.height * vc.view.window.screen.scale);
    [self send:@"banner" details:@{@"height":@(pixels)}];
    trace(@"request banner");
    [_banner loadRequest:[GADRequest request]];
}

#if TARGET_OS_SIMULATOR
- (void)bannerViewDidRecordImpression:(GADBannerView *)bannerView {
    if (bannerView == _banner) trace(@"banner impression");
}
#endif

- (void)bannerViewDidReceiveAd:(GADBannerView *)bannerView {
    if (bannerView != _banner) return;
    _hasBanner = YES;
    [self refreshBanner];
    trace(@"banner ready");
}

- (void)bannerView:(GADBannerView *)bannerView didFailToReceiveAdWithError:(NSError *)error {
    if (bannerView != _banner || _hasBanner) return;
    trace([NSString stringWithFormat:@"banner error %ld", (long)error.code]);
    [self removeBanner];
    _retryBanner = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        self->_retryBanner = NO;
        [self refreshBanner];
    });
}

- (void)bannerViewWillPresentScreen:(GADBannerView *)bannerView {
    _bannerOverlay = YES;
    [self send:@"opened" details:@{@"placement":@"banner"}];
}

- (void)bannerViewDidDismissScreen:(GADBannerView *)bannerView {
    _bannerOverlay = NO;
    [self send:@"closed" details:@{@"placement":@"banner"}];
    [self refreshBanner];
}
@end

void son_ads_start(void) { onMain(^{ [[SonAdController shared] start]; }); }
int son_ads_ready(const char *slot) {
    __block BOOL ready;
    onMain(^{ ready = [[SonAdController shared] ready:@(slot)]; });
    return ready;
}
int son_ads_show(const char *slot, const char *offer, const char *profile) {
    __block BOOL accepted;
    onMain(^{ accepted = [[SonAdController shared] show:@(slot) offer:@(offer) profile:@(profile)]; });
    return accepted;
}
void son_ads_banner(int enabled) { onMain(^{ [[SonAdController shared] enableBanner:enabled]; }); }
void son_ads_privacy(void) { onMain(^{ [[SonAdController shared] consentForm:YES]; }); }
char *son_ads_events(void) {
    __block char *result;
    onMain(^{ result = [[SonAdController shared] drain]; });
    return result;
}
void son_ads_ack(const char *offer) { onMain(^{ [[SonAdController shared] ack:@(offer)]; }); }
int son_ads_purchasing(int enabled) { return [[SonAdController shared] setPurchasing:enabled]; }
