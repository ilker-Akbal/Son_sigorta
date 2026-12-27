#include "core/object/class_db.h"
#include "core/object/ref_counted.h"
#include "core/config/engine.h"
#include <cstdlib>

extern "C" void son_store_command(const char *, const char *);
extern "C" char *son_store_drain();

class SonStoreKit : public RefCounted {
	GDCLASS(SonStoreKit, RefCounted);

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("command", "operation", "payload"), &SonStoreKit::command);
		ClassDB::bind_method(D_METHOD("drain"), &SonStoreKit::drain);
	}

public:
	void command(const String &operation, const String &payload) {
		son_store_command(operation.utf8().get_data(), payload.utf8().get_data());
	}
	String drain() {
		char *events = son_store_drain();
		String result = String::utf8(events);
		std::free(events);
		return result;
	}
};

extern "C" void son_ads_start();
extern "C" int son_ads_ready(const char *);
extern "C" int son_ads_show(const char *, const char *, const char *);
extern "C" void son_ads_banner(int);
extern "C" void son_ads_privacy();
extern "C" char *son_ads_events();
extern "C" void son_ads_ack(const char *);

class SonAds : public Object {
	GDCLASS(SonAds, Object);

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("start"), &SonAds::start);
		ClassDB::bind_method(D_METHOD("ready_for", "placement"), &SonAds::ready_for);
		ClassDB::bind_method(D_METHOD("show_ad", "placement", "offer_id", "profile_id"), &SonAds::show_ad);
		ClassDB::bind_method(D_METHOD("set_banner", "enabled"), &SonAds::set_banner);
		ClassDB::bind_method(D_METHOD("privacy_options"), &SonAds::privacy_options);
		ClassDB::bind_method(D_METHOD("poll_events"), &SonAds::poll_events);
		ClassDB::bind_method(D_METHOD("ack_reward", "offer_id"), &SonAds::ack_reward);
	}

public:
	void start() { son_ads_start(); }
	bool ready_for(const String &placement) { return son_ads_ready(placement.utf8().get_data()) != 0; }
	bool show_ad(const String &placement, const String &offer_id, const String &profile_id) {
		return son_ads_show(placement.utf8().get_data(), offer_id.utf8().get_data(), profile_id.utf8().get_data()) != 0;
	}
	void set_banner(bool enabled) { son_ads_banner(enabled); }
	void privacy_options() { son_ads_privacy(); }
	String poll_events() {
		char *events = son_ads_events();
		String result = String::utf8(events);
		std::free(events);
		return result;
	}
	void ack_reward(const String &offer_id) { son_ads_ack(offer_id.utf8().get_data()); }
};

static SonAds *ads = nullptr;

void register_son_store() {
	GDREGISTER_CLASS(SonStoreKit);
	GDREGISTER_CLASS(SonAds);
	if (Engine::get_singleton()) {
		ads = memnew(SonAds);
		Engine::get_singleton()->add_singleton(Engine::Singleton("SonAds", ads));
	}
}

void unregister_son_store() {
	if (ads) {
		if (Engine::get_singleton()) {
			Engine::get_singleton()->remove_singleton("SonAds");
		}
		memdelete(ads);
		ads = nullptr;
	}
}
