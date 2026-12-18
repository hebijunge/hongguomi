package com.hongguomi.ajun.tv.ui;

import android.app.Activity;
import android.os.Build;
import android.util.Log;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;

/**
 * S3.1 智慧屏遥控事件探针（调试用）。
 *
 * 默认完全静默；仅当 SharedPreferences 开关 {@code pointer_probe} 打开时输出日志，
 * tag 固定为 {@code LvguoPointerProbe}。开启方式：
 *   设置 → 关于 → 输入事件探针（或在已 root / debuggable 设备上写入 lvguo.xml），
 *   然后 {@code adb logcat -s LvguoPointerProbe}。
 *
 * 记录字段：source / actionMasked / toolType / classification / x,y(raw) /
 * AXIS_X,Y,HSCROLL,VSCROLL,Z / buttonState / metaState；按键记录 keyCode/action/repeat。
 * 真机抓取步骤与结论模板见 docs/pointer-probe-notes.md。
 */
public final class PointerProbe {
    public static final String TAG = "LvguoPointerProbe";
    public static final String PREF_KEY = "pointer_probe";

    private PointerProbe() {}

    public static boolean enabled() {
        try {
            return com.hongguomi.ajun.tv.App.prefs().getBoolean(PREF_KEY, false);
        } catch (Throwable ignored) {
            return false;
        }
    }

    public static void setEnabled(boolean on) {
        try {
            com.hongguomi.ajun.tv.App.prefs().edit().putBoolean(PREF_KEY, on).apply();
        } catch (Throwable ignored) {}
    }

    /** 覆写 Activity.dispatchGenericMotionEvent / dispatchTouchEvent 时在 super 之前调用。 */
    public static void log(String stage, MotionEvent ev) {
        if (ev == null || !enabled()) return;
        try {
            int action = ev.getActionMasked();
            StringBuilder sb = new StringBuilder(220);
            sb.append(stage).append(' ')
                    .append("action=").append(actionName(action)).append('(').append(action).append(')')
                    .append(" source=0x").append(Integer.toHexString(ev.getSource())).append('(').append(sourceName(ev.getSource())).append(')')
                    .append(" tool=").append(toolName(ev.getToolType(0)))
                    .append(" cls=").append(ev.getClassification())
                    .append(" ptrs=").append(ev.getPointerCount())
                    .append(" x=").append(fmt(ev.getX())).append(" y=").append(fmt(ev.getY()))
                    .append(" raw=").append(fmt(ev.getRawX())).append(',').append(fmt(ev.getRawY()))
                    .append(" axisX=").append(fmt(ev.getAxisValue(MotionEvent.AXIS_X)))
                    .append(" axisY=").append(fmt(ev.getAxisValue(MotionEvent.AXIS_Y)))
                    .append(" vscroll=").append(fmt(ev.getAxisValue(MotionEvent.AXIS_VSCROLL)))
                    .append(" hscroll=").append(fmt(ev.getAxisValue(MotionEvent.AXIS_HSCROLL)))
                    .append(" z=").append(fmt(ev.getAxisValue(MotionEvent.AXIS_Z)))
                    .append(" buttons=0x").append(Integer.toHexString(ev.getButtonState()))
                    .append(" meta=0x").append(Integer.toHexString(ev.getMetaState()))
                    .append(" down=").append(ev.getDownTime()).append(" at=").append(ev.getEventTime());
            Log.i(TAG, sb.toString());
        } catch (Throwable ignored) {}
    }

    /** 按键探针：用于对比方向键 / 返回 / 主页 / 菜单键与指针事件的差异。 */
    public static void logKey(String stage, KeyEvent ev) {
        if (ev == null || !enabled()) return;
        try {
            Log.i(TAG, stage + " key=" + keyName(ev.getKeyCode()) + "(" + ev.getKeyCode() + ")"
                    + " action=" + (ev.getAction() == KeyEvent.ACTION_DOWN ? "DOWN" : ev.getAction() == KeyEvent.ACTION_UP ? "UP" : String.valueOf(ev.getAction()))
                    + " repeat=" + ev.getRepeatCount()
                    + " source=0x" + Integer.toHexString(ev.getSource())
                    + " meta=0x" + Integer.toHexString(ev.getMetaState())
                    + " down=" + ev.getDownTime() + " at=" + ev.getEventTime());
        } catch (Throwable ignored) {}
    }

    /** 装一个兜底的 hover 监听（Activity 层 dispatchGenericMotionEvent 已能收到 hover，这里额外记录 View 层事件）。 */
    public static void attachDecorHover(Activity a) {
        if (a == null || a.getWindow() == null) return;
        View decor = a.getWindow().getDecorView();
        if (decor == null) return;
        decor.setOnHoverListener((v, ev) -> {
            log("decorHover", ev);
            return false;
        });
    }

    private static String fmt(float v) {
        if (Float.isNaN(v) || Float.isInfinite(v)) return String.valueOf(v);
        return String.format(java.util.Locale.US, "%.2f", v);
    }

    private static String actionName(int action) {
        switch (action) {
            case MotionEvent.ACTION_DOWN: return "DOWN";
            case MotionEvent.ACTION_UP: return "UP";
            case MotionEvent.ACTION_MOVE: return "MOVE";
            case MotionEvent.ACTION_CANCEL: return "CANCEL";
            case MotionEvent.ACTION_OUTSIDE: return "OUTSIDE";
            case MotionEvent.ACTION_POINTER_DOWN: return "PTR_DOWN";
            case MotionEvent.ACTION_POINTER_UP: return "PTR_UP";
            case MotionEvent.ACTION_HOVER_MOVE: return "HOVER_MOVE";
            case MotionEvent.ACTION_HOVER_ENTER: return "HOVER_ENTER";
            case MotionEvent.ACTION_HOVER_EXIT: return "HOVER_EXIT";
            case MotionEvent.ACTION_SCROLL: return "SCROLL";
            case MotionEvent.ACTION_BUTTON_PRESS: return "BTN_PRESS";
            case MotionEvent.ACTION_BUTTON_RELEASE: return "BTN_RELEASE";
            default: return "ACTION_" + action;
        }
    }

    private static String sourceName(int source) {
        StringBuilder sb = new StringBuilder();
        if ((source & InputDevice.SOURCE_CLASS_POINTER) == InputDevice.SOURCE_CLASS_POINTER) sb.append("POINTER|");
        if ((source & InputDevice.SOURCE_CLASS_BUTTON) == InputDevice.SOURCE_CLASS_BUTTON) sb.append("BUTTON|");
        if ((source & InputDevice.SOURCE_CLASS_JOYSTICK) == InputDevice.SOURCE_CLASS_JOYSTICK) sb.append("JOYSTICK|");
        if ((source & InputDevice.SOURCE_TOUCHSCREEN) == InputDevice.SOURCE_TOUCHSCREEN) sb.append("TOUCHSCREEN|");
        if ((source & InputDevice.SOURCE_MOUSE) == InputDevice.SOURCE_MOUSE) sb.append("MOUSE|");
        if ((source & InputDevice.SOURCE_STYLUS) == InputDevice.SOURCE_STYLUS) sb.append("STYLUS|");
        if ((source & InputDevice.SOURCE_TRACKBALL) == InputDevice.SOURCE_TRACKBALL) sb.append("TRACKBALL|");
        if ((source & InputDevice.SOURCE_DPAD) == InputDevice.SOURCE_DPAD) sb.append("DPAD|");
        if ((source & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD) sb.append("GAMEPAD|");
        if ((source & InputDevice.SOURCE_TOUCHPAD) == InputDevice.SOURCE_TOUCHPAD) sb.append("TOUCHPAD|");
        if (sb.length() > 0) sb.setLength(sb.length() - 1);
        return sb.length() == 0 ? "NONE" : sb.toString();
    }

    private static String toolName(int toolType) {
        switch (toolType) {
            case MotionEvent.TOOL_TYPE_FINGER: return "FINGER";
            case MotionEvent.TOOL_TYPE_STYLUS: return "STYLUS";
            case MotionEvent.TOOL_TYPE_MOUSE: return "MOUSE";
            case MotionEvent.TOOL_TYPE_ERASER: return "ERASER";
            default: return "UNKNOWN";
        }
    }

    private static String keyName(int code) {
        switch (code) {
            case KeyEvent.KEYCODE_DPAD_UP: return "DPAD_UP";
            case KeyEvent.KEYCODE_DPAD_DOWN: return "DPAD_DOWN";
            case KeyEvent.KEYCODE_DPAD_LEFT: return "DPAD_LEFT";
            case KeyEvent.KEYCODE_DPAD_RIGHT: return "DPAD_RIGHT";
            case KeyEvent.KEYCODE_DPAD_CENTER: return "DPAD_CENTER";
            case KeyEvent.KEYCODE_BACK: return "BACK";
            case KeyEvent.KEYCODE_HOME: return "HOME";
            case KeyEvent.KEYCODE_MENU: return "MENU";
            case KeyEvent.KEYCODE_ENTER: return "ENTER";
            default: return "KEY_" + code;
        }
    }
}
