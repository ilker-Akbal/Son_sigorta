#include "core/object/class_db.h"
#include "core/object/ref_counted.h"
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

void register_son_store() { GDREGISTER_CLASS(SonStoreKit); }
void unregister_son_store() {}
