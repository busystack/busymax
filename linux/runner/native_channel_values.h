#ifndef RUNNER_NATIVE_CHANNEL_VALUES_H_
#define RUNNER_NATIVE_CHANNEL_VALUES_H_

#include <flutter_linux/flutter_linux.h>

#include <cmath>

inline const gchar* fl_lookup_string_arg(FlValue* args, const gchar* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return nullptr;
  }
  return fl_value_get_string(value);
}

inline gboolean fl_lookup_bool_value(FlValue* args,
                                     const gchar* key,
                                     gboolean* value_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
    return FALSE;
  }
  *value_out = fl_value_get_bool(value);
  return TRUE;
}

inline gboolean fl_lookup_number_arg(FlValue* args,
                                     const gchar* key,
                                     gdouble* value_out) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return FALSE;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr) {
    return FALSE;
  }
  switch (fl_value_get_type(value)) {
    case FL_VALUE_TYPE_FLOAT:
      *value_out = fl_value_get_float(value);
      return std::isfinite(*value_out);
    case FL_VALUE_TYPE_INT:
      *value_out = static_cast<gdouble>(fl_value_get_int(value));
      return TRUE;
    default:
      return FALSE;
  }
}

inline void respond_bool(FlMethodCall* method_call, gboolean value) {
  g_autoptr(FlValue) result = fl_value_new_bool(value);
  fl_method_call_respond_success(method_call, result, nullptr);
}

#endif  // RUNNER_NATIVE_CHANNEL_VALUES_H_
