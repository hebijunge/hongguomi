package com.hongguomi.ajun.tv.ui;

import android.app.Activity;
import android.content.Context;
import android.os.SystemClock;
import android.util.Log;
import android.view.View;

import org.json.JSONArray;
import org.json.JSONObject;

import com.hongguomi.ajun.tv.App;
import ink.pengfei.lvguo.core.CoreBridge;
import com.hongguomi.ajun.tv.media.PlaybackCompatibility;
import com.hongguomi.ajun.tv.media.PlaybackDiagnostics;
import com.hongguomi.ajun.tv.ui.widget.DetailPanel;

/**
 * S3.5 TV 设置页「接口自检 / 播放诊断」入口。
 *
 * 调用 Core 固定 Action：
 *  - {@code core.selfcheck}   （params {"probe":true}）：首页 / 搜索 / 播放 / 联想等接口链路自检
 *  - {@code core.diagnostics} （params {"probe":true}）：播放链路探测（DNS / 上游 / 设备注册 / 更新等）
 *
 * Core 侧返回结构由 core 代理实现；这里做宽松解析，兼容
 * {"steps":[{name,ok,ms,error}]} / {"checks":[...]} / {"items":[...]} / {"results":[...]} 等形态，
 * 每步展示 ok / ms / error；失败时展示错误详情与原始结果摘要，并写入 logcat（LvguoDiagnostics）与
 * SharedPreferences 便于用户反馈。
 */
public final class CoreDiagnostics {
    private static final String TAG = "LvguoDiagnostics";
    public static final String ACTION_SELFCHECK = "core.selfcheck";
    public static final String ACTION_DIAGNOSTICS = "core.diagnostics";
    private static final int MAX_FACTS = 9;
    private static final int MAX_VALUE_CHARS = 110;

    private CoreDiagnostics() {}

    /** 接口自检：首页 / 搜索 / 播放 / 联想链路。 */
    public static void showSelfCheck(final Activity host, final View anchor) {
        run(host, anchor, ACTION_SELFCHECK, "接口自检", "检查首页 / 搜索 / 播放 / 联想接口链路", false);
    }

    /** 播放诊断：Core 探测（probe=true）+ 壳侧解码器 / WebView 环境。 */
    public static void showPlaybackDiagnostics(final Activity host, final View anchor) {
        run(host, anchor, ACTION_DIAGNOSTICS, "播放诊断", "Core 播放链路探测 + 解码器 / WebView 环境", true);
    }

    private static void run(final Activity host, final View anchor, final String action,
                            final String title, final String subtitle, final boolean withLocal) {
        if (host == null || host.isFinishing()) return;
        host.runOnUiThread(() -> {
            try {
                android.widget.Toast.makeText(host, "正在执行" + title + "…", android.widget.Toast.LENGTH_SHORT).show();
            } catch (Throwable ignored) {}
        });
        App.io().execute(() -> {
            try {
                JSONObject params = new JSONObject().put("probe", true);
                long t0 = SystemClock.elapsedRealtime();
                JSONObject data = CoreBridge.call(action, params);
                long elapsed = SystemClock.elapsedRealtime() - t0;
                String raw = data.toString();
                Log.i(TAG, action + " (" + elapsed + "ms) " + raw);
                try {
                    App.prefs().edit()
                            .putString("diag_last_" + action, raw)
                            .putLong("diag_last_at", System.currentTimeMillis())
                            .apply();
                } catch (Throwable ignored) {}
                String[] local = withLocal ? localFacts(host) : null;
                host.runOnUiThread(() -> showResult(host, anchor, title, subtitle, action, data, elapsed, local));
            } catch (Throwable e) {
                Log.w(TAG, action + " failed: " + e.getMessage(), e);
                try {
                    App.prefs().edit()
                            .putString("diag_last_" + action, "ERROR: " + e.getMessage())
                            .putLong("diag_last_at", System.currentTimeMillis())
                            .apply();
                } catch (Throwable ignored) {}
                host.runOnUiThread(() -> showFailure(host, anchor, title, subtitle, action, e));
            }
        });
    }

    private static void showResult(Activity host, View anchor, String title, String subtitle,
                                   String action, JSONObject data, long elapsedMs, String[] local) {
        if (host.isFinishing() || host.isDestroyed()) return;
        DetailPanel.Spec spec = new DetailPanel.Spec()
                .icon(IconView.INFO)
                .title(title)
                .subtitle(subtitle + " · 耗时 " + elapsedMs + "ms");
        boolean hasOverall = false;
        JSONArray steps = findSteps(data);
        if (data.has("ok") || data.has("passed") || data.has("success")) {
            hasOverall = true;
            spec.fact("总体结果", boolOk(data) ? "通过" : "未通过");
        }
        if (steps != null && steps.length() > 0) {
            int shown = 0;
            int failed = 0;
            for (int i = 0; i < steps.length(); i++) {
                JSONObject step = steps.optJSONObject(i);
                if (step == null) continue;
                if (!boolOk(step)) failed++;
                if (shown < MAX_FACTS) {
                    spec.fact(stepLabel(step, i), stepValue(step));
                    shown++;
                }
            }
            if (steps.length() > shown) {
                spec.fact("其余步骤", (steps.length() - shown) + " 项未展开（详见日志 " + TAG + "）");
            }
            if (!hasOverall) {
                spec.fact("步骤汇总", (steps.length() - failed) + " 通过 / " + failed + " 失败 / 共 " + steps.length() + " 步");
            }
        } else if (!hasOverall) {
            // 没有 steps 数组：把顶层标量字段作为诊断事实展示
            JSONArray names = data.names();
            int shown = 0;
            if (names != null) {
                for (int i = 0; i < names.length() && shown < MAX_FACTS; i++) {
                    String k = names.optString(i);
                    Object v = data.opt(k);
                    if (v == null || v instanceof JSONObject || v instanceof JSONArray) continue;
                    spec.fact(k, clip(String.valueOf(v)));
                    shown++;
                }
            }
            if (shown == 0) spec.fact("结果", clip(data.toString()));
        }
        if (local != null) {
            for (int i = 0; i + 1 < local.length; i += 2) spec.fact(local[i], clip(local[i + 1]));
        }
        String raw = clip(data.toString());
        spec.fact("原始结果", raw);
        spec.action("重新检测", false, () -> {
            if (ACTION_DIAGNOSTICS.equals(action)) showPlaybackDiagnostics(host, anchor);
            else showSelfCheck(host, anchor);
        });
        DetailPanel.show(host, spec, anchor);
    }

    private static void showFailure(Activity host, View anchor, String title, String subtitle,
                                    String action, Throwable e) {
        if (host.isFinishing() || host.isDestroyed()) return;
        String msg = e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage();
        DetailPanel.Spec spec = new DetailPanel.Spec()
                .icon(IconView.INFO)
                .title(title + "失败")
                .subtitle(subtitle)
                .fact("错误", clip(msg))
                .fact("Core 版本", CoreBridge.version() + " · " + CoreBridge.target())
                .fact("提示", "请确认 Core 已初始化且系统时间正常；可将日志标签 " + TAG + " 反馈给开发者")
                .action("重试", false, () -> {
                    if (ACTION_DIAGNOSTICS.equals(action)) showPlaybackDiagnostics(host, anchor);
                    else showSelfCheck(host, anchor);
                });
        DetailPanel.show(host, spec, anchor);
    }

    // ------------------------------------------------------------ 解析工具

    private static JSONArray findSteps(JSONObject data) {
        if (data == null) return null;
        String[] keys = {"steps", "checks", "items", "results", "tests", "probes", "stages", "entries"};
        for (String k : keys) {
            JSONArray arr = data.optJSONArray(k);
            if (arr != null) return arr;
        }
        // 某些实现按分类分组：{"network": {"ok":true,"ms":12}, ...} 或 {"groups":[{name,steps:[...]}]}
        JSONArray groups = data.optJSONArray("groups");
        if (groups != null) {
            JSONArray flat = new JSONArray();
            for (int i = 0; i < groups.length(); i++) {
                JSONObject g = groups.optJSONObject(i);
                if (g == null) continue;
                JSONArray sub = findSteps(g);
                if (sub != null) {
                    for (int j = 0; j < sub.length(); j++) flat.put(sub.opt(j));
                } else {
                    flat.put(g);
                }
            }
            return flat;
        }
        // 顶层对象本身是一个步骤名 -> {ok, ms, error} 的映射
        JSONArray names = data.names();
        if (names != null) {
            boolean any = false;
            JSONArray mapped = new JSONArray();
            for (int i = 0; i < names.length(); i++) {
                String k = names.optString(i);
                JSONObject v = data.optJSONObject(k);
                if (v == null) continue;
                if (v.has("ok") || v.has("passed") || v.has("success")) {
                    any = true;
                    try {
                        JSONObject copy = new JSONObject(v.toString());
                        if (!copy.has("name")) copy.put("name", k);
                        mapped.put(copy);
                    } catch (Throwable ignored) {}
                }
            }
            if (any) return mapped;
        }
        if (data.has("ok") || data.has("passed") || data.has("success")) {
            JSONArray single = new JSONArray();
            single.put(data);
            return single;
        }
        return null;
    }

    private static boolean boolOk(JSONObject o) {
        if (o == null) return true;
        if (o.has("ok")) return o.optBoolean("ok", false);
        if (o.has("passed")) return o.optBoolean("passed", false);
        if (o.has("success")) return o.optBoolean("success", false);
        if (o.has("error")) {
            String err = o.optString("error", "");
            if (err != null && !err.isEmpty() && !"null".equals(err)) return false;
        }
        return true;
    }

    private static String stepLabel(JSONObject step, int index) {
        String[] keys = {"name", "id", "label", "key", "title", "step", "stage", "check"};
        for (String k : keys) {
            String v = step.optString(k, "");
            if (v != null && !v.isEmpty() && !"null".equals(v)) return (boolOk(step) ? "[通过] " : "[失败] ") + clip(v);
        }
        return (boolOk(step) ? "[通过] " : "[失败] ") + "步骤 " + (index + 1);
    }

    private static String stepValue(JSONObject step) {
        StringBuilder sb = new StringBuilder();
        boolean ok = boolOk(step);
        sb.append(ok ? "ok" : "失败");
        long ms = -1;
        String[] msKeys = {"ms", "elapsedMs", "elapsed", "durationMs", "duration", "costMs", "latency"};
        for (String k : msKeys) {
            if (step.has(k)) {
                ms = step.optLong(k, -1);
                if (ms >= 0) break;
            }
        }
        if (ms >= 0) sb.append(" · ").append(ms).append("ms");
        String err = "";
        String[] errKeys = {"error", "message", "detail", "reason", "msg"};
        for (String k : errKeys) {
            String v = step.optString(k, "");
            if (v != null && !v.isEmpty() && !"null".equals(v)) {
                if (!ok || !k.equals("message")) { err = v; break; }
            }
        }
        if (!err.isEmpty()) sb.append(" · ").append(clip(err));
        return sb.toString();
    }

    private static String clip(String s) {
        if (s == null) return "";
        s = s.replace('\n', ' ').replace('\r', ' ').trim();
        return s.length() <= MAX_VALUE_CHARS ? s : s.substring(0, MAX_VALUE_CHARS - 1) + "…";
    }

    /** 壳侧可获取环境：WebView UA、解码器上限、HEVC 硬解数量、Media3/播放事件摘要。 */
    private static String[] localFacts(Context ctx) {
        java.util.List<String> out = new java.util.ArrayList<>();
        try {
            out.add("壳侧解码上限");
            out.add(PlaybackCompatibility.maxShortSide() + "p");
        } catch (Throwable ignored) {}
        try {
            JSONObject snap = PlaybackDiagnostics.snapshot();
            JSONArray decs = snap.optJSONArray("hevcDecoders");
            out.add("HEVC 硬解");
            out.add((decs == null ? 0 : decs.length()) + " 个 · Android " + snap.optString("android", "?")
                    + " · " + snap.optString("abi", ""));
            JSONArray events = snap.optJSONArray("events");
            if (events != null && events.length() > 0) {
                JSONObject last = events.optJSONObject(events.length() - 1);
                if (last != null) {
                    out.add("最近播放事件");
                    out.add(last.optString("stage", "") + ": " + last.optString("detail", ""));
                }
            }
        } catch (Throwable ignored) {}
        try {
            String ua = android.webkit.WebSettings.getDefaultUserAgent(ctx);
            if (ua != null && !ua.isEmpty()) {
                out.add("WebView UA");
                out.add(ua);
            }
        } catch (Throwable ignored) {}
        return out.toArray(new String[0]);
    }
}
