#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>
extern "C" {
#include "quickjs.h"
}
namespace godot {
class JSVM : public RefCounted {
	GDCLASS(JSVM, RefCounted)
	JSRuntime *rt = nullptr;
	JSContext *ctx = nullptr;
protected:
	static void _bind_methods();
public:
	JSVM();
	~JSVM();
	bool init();
	// выполняет код, возвращает строку результата или "ERR: ..."
	String eval(const String &code, const String &name);
	// JSON.stringify(fn(JSON-аргумент))
	String call(const String &fn, const String &json_arg);
	// Прямой вызов JS-функции с JSON-массивом аргументов без JS_Eval на каждом кадре.
	String call_json(const String &fn, const String &json_args);
	// Числовой вызов без JSON-сериализации аргумента и результата.
	double call_float(const String &fn, double arg);
	// Возвращает JS-объект сразу как Godot Variant, без JSON.stringify/JSON.parse.
	Variant call_variant(const String &fn);
};
}
