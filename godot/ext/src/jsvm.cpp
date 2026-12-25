#include "jsvm.h"
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <cstring>
#include <vector>
using namespace godot;

static JSValue js_print(JSContext *c, JSValueConst, int argc, JSValueConst *argv) {
	String s;
	for (int i = 0; i < argc; i++) {
		const char *p = JS_ToCString(c, argv[i]);
		if (i) s += " ";
		if (p) { s += String::utf8(p); JS_FreeCString(c, p); }
	}
	UtilityFunctions::print(String("[js] ") + s);
	return JS_UNDEFINED;
}

JSVM::JSVM() {}
JSVM::~JSVM() {
	if (ctx) JS_FreeContext(ctx);
	if (rt) JS_FreeRuntime(rt);
}
void JSVM::_bind_methods() {
	ClassDB::bind_method(D_METHOD("init"), &JSVM::init);
	ClassDB::bind_method(D_METHOD("eval", "code", "name"), &JSVM::eval, DEFVAL("eval"));
	ClassDB::bind_method(D_METHOD("call", "fn", "json_arg"), &JSVM::call, DEFVAL("null"));
	ClassDB::bind_method(D_METHOD("call_json", "fn", "json_args"), &JSVM::call_json);
	ClassDB::bind_method(D_METHOD("call_float", "fn", "arg"), &JSVM::call_float);
	ClassDB::bind_method(D_METHOD("call_variant", "fn"), &JSVM::call_variant);
}
bool JSVM::init() {
	if (rt) return true;
	rt = JS_NewRuntime();
	if (!rt) return false;
	JS_SetMemoryLimit(rt, (size_t)512 * 1024 * 1024);
	JS_SetMaxStackSize(rt, (size_t)4 * 1024 * 1024);
	ctx = JS_NewContext(rt);
	if (!ctx) return false;
	JSValue g = JS_GetGlobalObject(ctx);
	JSValue console = JS_NewObject(ctx);
	JS_SetPropertyStr(ctx, console, "log", JS_NewCFunction(ctx, js_print, "log", 1));
	JS_SetPropertyStr(ctx, console, "error", JS_NewCFunction(ctx, js_print, "error", 1));
	JS_SetPropertyStr(ctx, g, "console", console);
	JS_SetPropertyStr(ctx, g, "print", JS_NewCFunction(ctx, js_print, "print", 1));
	JS_FreeValue(ctx, g);
	return true;
}
static String exc_text(JSContext *ctx) {
	JSValue e = JS_GetException(ctx);
	String out = "ERR: ";
	const char *s = JS_ToCString(ctx, e);
	if (s) { out += String::utf8(s); JS_FreeCString(ctx, s); }
	JSValue st = JS_GetPropertyStr(ctx, e, "stack");
	if (!JS_IsUndefined(st)) { const char *t = JS_ToCString(ctx, st); if (t) { out += "\n"; out += String::utf8(t); JS_FreeCString(ctx, t); } }
	JS_FreeValue(ctx, st);
	JS_FreeValue(ctx, e);
	return out;
}
String JSVM::eval(const String &code, const String &name) {
	if (!ctx) return "ERR: not initialised";
	CharString cs = code.utf8();
	CharString nm = name.utf8();
	JSValue v = JS_Eval(ctx, cs.get_data(), cs.length(), nm.get_data(), JS_EVAL_TYPE_GLOBAL);
	if (JS_IsException(v)) return exc_text(ctx);
	String out;
	if (!JS_IsUndefined(v)) { const char *s = JS_ToCString(ctx, v); if (s) { out = String::utf8(s); JS_FreeCString(ctx, s); } }
	JS_FreeValue(ctx, v);
	return out;
}
String JSVM::call(const String &fn, const String &json_arg) {
	return eval(String("JSON.stringify(") + fn + "(" + json_arg + "))", fn);
}
String JSVM::call_json(const String &fn, const String &json_args) {
	if (!ctx) return "ERR: not initialised";
	CharString args_text = json_args.utf8();
	CharString fn_text = fn.utf8();
	JSValue args = JS_ParseJSON(ctx, args_text.get_data(), args_text.length(), "<call_json>");
	if (JS_IsException(args)) return exc_text(ctx);
	if (!JS_IsArray(ctx, args)) {
		JS_FreeValue(ctx, args);
		return "ERR: call_json expects a JSON array";
	}
	JSValue length_value = JS_GetPropertyStr(ctx, args, "length");
	uint32_t argc = 0;
	if (JS_ToUint32(ctx, &argc, length_value) < 0) {
		JS_FreeValue(ctx, length_value);
		JS_FreeValue(ctx, args);
		return exc_text(ctx);
	}
	JS_FreeValue(ctx, length_value);
	std::vector<JSValue> argv(argc);
	for (uint32_t i = 0; i < argc; ++i) argv[i] = JS_GetPropertyUint32(ctx, args, i);
	JS_FreeValue(ctx, args);

	JSValue global = JS_GetGlobalObject(ctx);
	JSValue function = JS_GetPropertyStr(ctx, global, fn_text.get_data());
	if (!JS_IsFunction(ctx, function)) {
		JS_FreeValue(ctx, function);
		JS_FreeValue(ctx, global);
		for (JSValue &arg : argv) JS_FreeValue(ctx, arg);
		return String("ERR: function not found: ") + fn;
	}
	JSValue result = JS_Call(ctx, function, JS_UNDEFINED, static_cast<int>(argc), argv.data());
	for (JSValue &arg : argv) JS_FreeValue(ctx, arg);
	JS_FreeValue(ctx, function);
	JS_FreeValue(ctx, global);
	if (JS_IsException(result)) return exc_text(ctx);

	global = JS_GetGlobalObject(ctx);
	JSValue json = JS_GetPropertyStr(ctx, global, "JSON");
	JSValue stringify = JS_GetPropertyStr(ctx, json, "stringify");
	JSValue encoded = JS_Call(ctx, stringify, json, 1, &result);
	JS_FreeValue(ctx, result);
	JS_FreeValue(ctx, stringify);
	JS_FreeValue(ctx, json);
	JS_FreeValue(ctx, global);
	if (JS_IsException(encoded)) return exc_text(ctx);
	String out;
	if (!JS_IsUndefined(encoded)) {
		const char *value = JS_ToCString(ctx, encoded);
		if (value) { out = String::utf8(value); JS_FreeCString(ctx, value); }
	}
	JS_FreeValue(ctx, encoded);
	return out;
}

double JSVM::call_float(const String &fn, double arg) {
	if (!ctx) return 0.0;
	CharString fn_text = fn.utf8();
	JSValue global = JS_GetGlobalObject(ctx);
	JSValue function = JS_GetPropertyStr(ctx, global, fn_text.get_data());
	if (!JS_IsFunction(ctx, function)) {
		JS_FreeValue(ctx, function);
		JS_FreeValue(ctx, global);
		UtilityFunctions::push_error(String("JSVM: function not found: ") + fn);
		return 0.0;
	}
	JSValue argument = JS_NewFloat64(ctx, arg);
	JSValue result = JS_Call(ctx, function, JS_UNDEFINED, 1, &argument);
	JS_FreeValue(ctx, argument);
	JS_FreeValue(ctx, function);
	JS_FreeValue(ctx, global);
	if (JS_IsException(result)) {
		String error = exc_text(ctx);
		UtilityFunctions::push_error(error);
		return 0.0;
	}
	double value = 0.0;
	if (JS_ToFloat64(ctx, &value, result) < 0) {
		JS_FreeValue(ctx, result);
		String error = exc_text(ctx);
		UtilityFunctions::push_error(error);
		return 0.0;
	}
	JS_FreeValue(ctx, result);
	return value;
}

static void clear_js_exception(JSContext *ctx) {
	JSValue error = JS_GetException(ctx);
	JS_FreeValue(ctx, error);
}

static Variant js_to_variant(JSContext *ctx, JSValueConst value, int depth = 0) {
	if (JS_IsException(value)) { clear_js_exception(ctx); return Variant(); }
	if (depth > 24 || JS_IsUndefined(value) || JS_IsNull(value)) return Variant();
	if (JS_IsBool(value)) {
		int boolean = JS_ToBool(ctx, value);
		if (boolean < 0) { clear_js_exception(ctx); return Variant(); }
		return Variant(boolean != 0);
	}
	if (JS_IsNumber(value)) {
		double number = 0.0;
		if (JS_ToFloat64(ctx, &number, value) < 0) { clear_js_exception(ctx); return Variant(); }
		return Variant(number);
	}
	if (JS_IsString(value)) {
		const char *raw = JS_ToCString(ctx, value);
		if (!raw) { clear_js_exception(ctx); return Variant(); }
		String out = String::utf8(raw);
		JS_FreeCString(ctx, raw);
		return Variant(out);
	}
	if (!JS_IsObject(value) || JS_IsFunction(ctx, value)) return Variant();
	if (JS_IsArray(ctx, value)) {
		JSValue length_value = JS_GetPropertyStr(ctx, value, "length");
		uint32_t length = 0;
		if (JS_ToUint32(ctx, &length, length_value) < 0) { clear_js_exception(ctx); length = 0; }
		JS_FreeValue(ctx, length_value);
		length = length > 10000 ? 10000 : length;
		Array out;
		out.resize(length);
		for (uint32_t i = 0; i < length; ++i) {
			JSValue item = JS_GetPropertyUint32(ctx, value, i);
			out[i] = js_to_variant(ctx, item, depth + 1);
			JS_FreeValue(ctx, item);
		}
		return Variant(out);
	}
	JSPropertyEnum *properties = nullptr;
	uint32_t count = 0;
	if (JS_GetOwnPropertyNames(ctx, &properties, &count, value, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) < 0) {
		clear_js_exception(ctx);
		return Variant(Dictionary());
	}
	Dictionary out;
	for (uint32_t i = 0; i < count; ++i) {
		const char *key_raw = JS_AtomToCString(ctx, properties[i].atom);
		if (!key_raw) { clear_js_exception(ctx); continue; }
		String key = String::utf8(key_raw);
		JS_FreeCString(ctx, key_raw);
		JSValue item = JS_GetProperty(ctx, value, properties[i].atom);
		out[key] = js_to_variant(ctx, item, depth + 1);
		JS_FreeValue(ctx, item);
	}
	JS_FreePropertyEnum(ctx, properties, count);
	return Variant(out);
}

Variant JSVM::call_variant(const String &fn) {
	if (!ctx) return Variant();
	CharString fn_text = fn.utf8();
	JSValue global = JS_GetGlobalObject(ctx);
	JSValue function = JS_GetPropertyStr(ctx, global, fn_text.get_data());
	if (!JS_IsFunction(ctx, function)) {
		JS_FreeValue(ctx, function);
		JS_FreeValue(ctx, global);
		UtilityFunctions::push_error(String("JSVM: function not found: ") + fn);
		return Variant();
	}
	JSValue result = JS_Call(ctx, function, JS_UNDEFINED, 0, nullptr);
	JS_FreeValue(ctx, function);
	JS_FreeValue(ctx, global);
	if (JS_IsException(result)) {
		UtilityFunctions::push_error(exc_text(ctx));
		return Variant();
	}
	Variant converted = js_to_variant(ctx, result);
	JS_FreeValue(ctx, result);
	return converted;
}
