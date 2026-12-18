package com.hongguomi.ajun.tv.ui;

import android.app.Activity;
import android.app.Dialog;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.drawable.Drawable;
import android.os.SystemClock;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewParent;
import android.widget.AbsListView;
import android.widget.HorizontalScrollView;
import android.widget.ScrollView;
import android.widget.TextView;

import java.lang.ref.WeakReference;

import com.hongguomi.ajun.tv.ui.widget.HScrollRow;

/**
 * S3.2 三模输入层：方向键焦点 / 指针 hover-click-scroll / 触控单击。
 *
 * 设计目标：不改动任何控件原有的焦点与按键逻辑，仅在 Activity 事件入口（dispatchTouchEvent /
 * dispatchGenericMotionEvent / dispatchKeyEvent）与 Dialog 窗口上做增量增强：
 *
 *  1. hover：指针移到可交互控件上时，在控件 overlay 上画一圈与焦点一致的描边+淡底，
 *     不抢占方向键逻辑焦点；方向键事件到来时清除 hover 高亮（回到焦点提示样式）。
 *  2. click：触摸/指针点击抬手时，把落点控件同步为逻辑焦点（requestFocusFromTouch），
 *     让“指针点到哪、方向键就从哪继续”；可点击控件仍由系统走原有 OnClickListener，
 *     只有 key 驱动（未设 OnClickListener）的可聚焦控件才补发一次 DPAD_CENTER。
 *  3. scroll：拦截 ACTION_SCROLL，按落点向上找滚动容器：
 *     HScrollRow / HorizontalScrollView 横向滚动（带连续滚动加速），
 *     ScrollView/FocusScrollView 纵向滚动，GridView/ListView(AbsListView) 纵向滚动；
 *     播放页通过 {@link PointerScrollHandler} 自行处理（HUD / 选集 / 倍速条等）。
 *
 * 真机实测事件形态（source / axis 符号）见 docs/pointer-probe-notes.md；若实测发现
 * AXIS_HSCROLL/VSCROLL 方向与预期相反，只需调整本类里的 SIGN 常量。
 */
public final class InputRouter {
    private InputRouter() {}

    /** 由播放宿主实现：滚轮优先交给它（HUD、选集面板、倍速条、进程条等）。返回 true 表示已消费。 */
    public interface PointerScrollHandler {
        boolean onPointerScroll(MotionEvent ev, float rawX, float rawY);
    }

    private static final int SCROLL_STEP_DP = 96;
    private static final long SCROLL_ACCENT_WINDOW_MS = 180L;
    private static final float SCROLL_ACCENT_STEP = 0.45f;
    private static final float SCROLL_ACCENT_MAX = 3.2f;
    private static final long TAP_TIMEOUT_MS = 900L;

    private static WeakReference<Activity> sActivity = new WeakReference<>(null);
    private static WeakReference<View> sHoverTarget = new WeakReference<>(null);
    private static HoverRing sHoverRing;

    private static long sLastScrollAt;
    private static float sScrollBoost = 1f;

    private static float sDownX, sDownY;
    private static long sDownAt;
    private static boolean sTapCancelled;
    private static boolean sDispatchingSyntheticKey;

    // ------------------------------------------------------------ 安装 / 事件入口

    /** 在 Activity.onCreate（setContentView 之前或之后均可）调用一次。 */
    public static void install(Activity a) {
        if (a == null) return;
        if (sActivity.get() != a) {
            clearHover();
            sActivity = new WeakReference<>(a);
        }
    }

    /**
     * 在 Activity.dispatchTouchEvent 的 super 之前调用。
     * 只在抬手形成一次有效点击时同步逻辑焦点；不消费事件、不影响原有派发和点击回调。
     */
    public static void beforeDispatchTouch(Activity a, MotionEvent ev) {
        if (a == null || ev == null) return;
        try {
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    clearHover();
                    sDownX = ev.getRawX();
                    sDownY = ev.getRawY();
                    sDownAt = SystemClock.uptimeMillis();
                    sTapCancelled = false;
                    break;
                case MotionEvent.ACTION_MOVE: {
                    float dx = ev.getRawX() - sDownX, dy = ev.getRawY() - sDownY;
                    int slop = ViewConfiguration.get(a).getScaledTouchSlop();
                    float limit = Math.max(24f, slop * 2f);
                    if (dx * dx + dy * dy > limit * limit) sTapCancelled = true;
                    break;
                }
                case MotionEvent.ACTION_UP: {
                    boolean tap = !sTapCancelled && (SystemClock.uptimeMillis() - sDownAt) <= TAP_TIMEOUT_MS;
                    sTapCancelled = false;
                    if (!tap) break;
                    View decor = a.getWindow() == null ? null : a.getWindow().getDecorView();
                    View target = findInteractiveAt(decor, ev.getRawX(), ev.getRawY());
                    if (target != null) {
                        syncFocus(target);
                        if (!target.isClickable()) dispatchCenterKey(target);
                    }
                    break;
                }
                case MotionEvent.ACTION_CANCEL:
                    sTapCancelled = false;
                    break;
                default:
                    break;
            }
        } catch (Throwable ignored) {}
    }

    /**
     * 在 Activity.dispatchGenericMotionEvent 的 super 之前调用。
     * 处理 hover 高亮与 ACTION_SCROLL；返回 true 表示滚轮已被消费（此时无需再交给 super）。
     */
    public static boolean beforeDispatchGenericMotion(Activity a, MotionEvent ev) {
        if (a == null || ev == null) return false;
        try {
            switch (ev.getActionMasked()) {
                case MotionEvent.ACTION_HOVER_ENTER:
                case MotionEvent.ACTION_HOVER_MOVE: {
                    View decor = a.getWindow() == null ? null : a.getWindow().getDecorView();
                    updateHover(decor, ev.getRawX(), ev.getRawY());
                    return false;
                }
                case MotionEvent.ACTION_HOVER_EXIT:
                    clearHover();
                    return false;
                case MotionEvent.ACTION_SCROLL: {
                    if (handleScroll(a, a.getWindow() == null ? null : a.getWindow().getDecorView(), ev, true)) return true;
                    return false;
                }
                default:
                    return false;
            }
        } catch (Throwable ignored) {
            return false;
        }
    }

    /** 方向键事件到来时调用：清除 hover 高亮，焦点视觉回到现有焦点样式。 */
    public static void onKeyEvent(KeyEvent ev) {
        if (ev == null) return;
        if (ev.getAction() == KeyEvent.ACTION_DOWN) clearHover();
    }

    /** 为 Dialog 窗口补 hover 高亮、滚轮滚动和点击焦点同步（Activity 的 dispatch 收不到弹窗事件）。 */
    public static void attachDialog(final Dialog dialog) {
        if (dialog == null || dialog.getWindow() == null) return;
        final View decor;
        try {
            decor = dialog.getWindow().getDecorView();
        } catch (Throwable ignored) {
            return;
        }
        if (decor == null) return;
        decor.setOnGenericMotionListener((v, ev) -> {
            int action = ev.getActionMasked();
            try {
                if (action == MotionEvent.ACTION_SCROLL) {
                    return handleScroll(dialog.getContext(), decor, ev, false);
                }
                if (action == MotionEvent.ACTION_HOVER_ENTER || action == MotionEvent.ACTION_HOVER_MOVE) {
                    updateHover(decor, ev.getRawX(), ev.getRawY());
                } else if (action == MotionEvent.ACTION_HOVER_EXIT) {
                    clearHover();
                }
            } catch (Throwable ignored) {}
            return false;
        });
        installDialogTree(decor);
    }

    private static void installDialogTree(View v) {
        if (v == null) return;
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            for (int i = 0; i < g.getChildCount(); i++) installDialogTree(g.getChildAt(i));
        }
        if (!isInteractive(v) || isFullscreen(v)) return;
        v.setOnHoverListener((view, ev) -> {
            int action = ev.getActionMasked();
            try {
                if (action == MotionEvent.ACTION_HOVER_ENTER || action == MotionEvent.ACTION_HOVER_MOVE) {
                    showHover(view);
                } else if (action == MotionEvent.ACTION_HOVER_EXIT) {
                    clearHoverIf(view);
                }
            } catch (Throwable ignored) {}
            return false;
        });
        v.setOnTouchListener((view, ev) -> {
            int action = ev.getActionMasked();
            try {
                if (action == MotionEvent.ACTION_UP) {
                    syncFocus(view);
                    if (!view.isClickable()) dispatchCenterKey(view);
                }
            } catch (Throwable ignored) {}
            return false;
        });
    }

    // ------------------------------------------------------------ hover

    private static void updateHover(View root, float rawX, float rawY) {
        View target = findInteractiveAt(root, rawX, rawY);
        if (target == sHoverTarget.get()) return;
        clearHover();
        if (target != null) showHover(target);
    }

    private static void showHover(View target) {
        if (target == null) return;
        if (sHoverTarget.get() == target && sHoverRing != null) return;
        clearHover();
        try {
            HoverRing ring = new HoverRing(target);
            ring.setBounds(0, 0, target.getWidth(), target.getHeight());
            target.getOverlay().add(ring);
            sHoverTarget = new WeakReference<>(target);
            sHoverRing = ring;
            target.setHovered(true);
            target.invalidate();
        } catch (Throwable ignored) {}
    }

    private static void clearHoverIf(View view) {
        if (sHoverTarget.get() == view) clearHover();
    }

    public static void clearHover() {
        View old = sHoverTarget == null ? null : sHoverTarget.get();
        HoverRing ring = sHoverRing;
        sHoverTarget = new WeakReference<>(null);
        sHoverRing = null;
        if (old != null && ring != null) {
            try {
                old.getOverlay().remove(ring);
                old.setHovered(false);
                old.invalidate();
            } catch (Throwable ignored) {}
        }
    }

    /** 与焦点视觉统一：主题色描边 + 极淡主题色底；不放大、不位移。 */
    private static final class HoverRing extends Drawable {
        private final WeakReference<View> target;
        private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private final float radius;

        HoverRing(View v) {
            target = new WeakReference<>(v);
            float density = v.getResources().getDisplayMetrics().density;
            ring.setStyle(Paint.Style.STROKE);
            ring.setStrokeWidth(Math.max(2f, 3f * density));
            ring.setColor(Ui.FOCUS_RING);
            fill.setStyle(Paint.Style.FILL);
            fill.setColor(Ui.alpha(Ui.FOCUS_RING, 0x1F));
            radius = Math.min(14f * density, Math.min(v.getWidth(), v.getHeight()) / 2f);
        }

        @Override public void draw(Canvas canvas) {
            View v = target.get();
            if (v == null) return;
            int w = v.getWidth(), h = v.getHeight();
            if (w <= 0 || h <= 0) return;
            if (getBounds().width() != w || getBounds().height() != h) setBounds(0, 0, w, h);
            float inset = ring.getStrokeWidth() / 2f;
            float r = Math.min(radius, Math.min(w, h) / 2f);
            rect.set(inset, inset, w - inset, h - inset);
            canvas.drawRoundRect(rect, r, r, fill);
            canvas.drawRoundRect(rect, r, r, ring);
        }

        @Override public void setAlpha(int alpha) {
            ring.setAlpha(alpha);
            fill.setAlpha(Math.min(0x1F, alpha / 4));
        }

        @Override public void setColorFilter(ColorFilter colorFilter) {
            ring.setColorFilter(colorFilter);
            fill.setColorFilter(colorFilter);
        }

        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }

    // ------------------------------------------------------------ click / focus sync

    private static void syncFocus(View target) {
        if (target == null || !target.isFocusable() || target.hasFocus()) return;
        if (!target.isShown() || target.getVisibility() != View.VISIBLE) return;
        try {
            target.requestFocusFromTouch();
        } catch (Throwable ignored) {}
    }

    /** key 驱动控件（未设 OnClickListener）的点击兜底：补发一次与遥控器相同的 DPAD_CENTER。 */
    private static void dispatchCenterKey(View target) {
        if (target == null || sDispatchingSyntheticKey) return;
        sDispatchingSyntheticKey = true;
        try {
            long now = SystemClock.uptimeMillis();
            target.dispatchKeyEvent(new KeyEvent(now, now, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_DPAD_CENTER, 0));
            target.dispatchKeyEvent(new KeyEvent(now, now, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_DPAD_CENTER, 0));
        } catch (Throwable ignored) {
        } finally {
            sDispatchingSyntheticKey = false;
        }
    }

    // ------------------------------------------------------------ scroll

    private static boolean handleScroll(Context ctx, View root, MotionEvent ev, boolean allowHandler) {
        float v = ev.getAxisValue(MotionEvent.AXIS_VSCROLL);
        float h = ev.getAxisValue(MotionEvent.AXIS_HSCROLL);
        if (v == 0f && h == 0f) return false;
        long now = SystemClock.uptimeMillis();
        if (now - sLastScrollAt <= SCROLL_ACCENT_WINDOW_MS) {
            sScrollBoost = Math.min(SCROLL_ACCENT_MAX, sScrollBoost + SCROLL_ACCENT_STEP);
        } else {
            sScrollBoost = 1f;
        }
        sLastScrollAt = now;

        float rawX = ev.getRawX(), rawY = ev.getRawY();
        if (allowHandler && ctx instanceof PointerScrollHandler) {
            try {
                if (((PointerScrollHandler) ctx).onPointerScroll(ev, rawX, rawY)) return true;
            } catch (Throwable ignored) {}
        }

        View target = findViewAt(root, rawX, rawY);
        View scrollable = findScrollable(target);
        if (scrollable == null && ctx instanceof Activity) {
            scrollable = findScrollable(((Activity) ctx).getCurrentFocus());
        }
        if (scrollable == null) return false;
        boolean handled = scrollContainer(scrollable, v, h, sScrollBoost);
        if (handled && ctx instanceof Activity) {
            // 滚动后指针下的内容变了，hover 高亮按当前指针重新计算
            if (root != null) updateHover(root, rawX, rawY);
        }
        return handled;
    }

    private static boolean scrollContainer(View scrollable, float v, float h, float boost) {
        Context c = scrollable.getContext();
        int step = Math.max(48, Ui.dp(c, SCROLL_STEP_DP));
        if (scrollable instanceof HScrollRow) {
            float d = h != 0f ? h : v;
            if (d == 0f) return false;
            HorizontalScrollView hs = (HorizontalScrollView) scrollable;
            int dx = Math.round((v != 0f && h == 0f ? -v : d) * step * boost);
            int before = hs.getScrollX();
            hs.smoothScrollBy(dx, 0);
            // 横向已到头且是纵向滚轮：让外层纵向容器接着滚
            if (v != 0f && h == 0f) {
                boolean atStart = before <= 0 && dx < 0;
                boolean atEnd = hs.getChildCount() > 0
                        && before + hs.getWidth() >= hs.getChildAt(0).getWidth() - 1 && dx > 0;
                if (atStart || atEnd) {
                    View parent = scrollable.getParent() instanceof View ? (View) scrollable.getParent() : null;
                    View outer = findScrollable(parent);
                    if (outer != null && outer != scrollable && !(outer instanceof HorizontalScrollView)) {
                        return scrollContainer(outer, v, 0f, boost);
                    }
                }
            }
            return true;
        }
        if (scrollable instanceof HorizontalScrollView) {
            float d = h != 0f ? h : 0f;
            if (d == 0f) return false;
            ((HorizontalScrollView) scrollable).smoothScrollBy(Math.round(d * step * boost), 0);
            return true;
        }
        if (scrollable instanceof ScrollView) {
            float d = v != 0f ? v : 0f;
            if (d == 0f) return false;
            ((ScrollView) scrollable).smoothScrollBy(0, Math.round(-d * step * boost));
            return true;
        }
        if (scrollable instanceof AbsListView) {
            float d = v != 0f ? v : h;
            if (d == 0f) return false;
            try {
                ((AbsListView) scrollable).scrollListBy(Math.round(-d * step * boost));
            } catch (Throwable ignored) {
                return false;
            }
            return true;
        }
        return false;
    }

    private static View findScrollable(View v) {
        while (v != null && v.getParent() instanceof View) {
            if (v instanceof HScrollRow || v instanceof HorizontalScrollView
                    || v instanceof ScrollView || v instanceof AbsListView) {
                if (v.getVisibility() == View.VISIBLE) return v;
            }
            v = (View) v.getParent();
        }
        return null;
    }

    // ------------------------------------------------------------ hit testing

    private static View findInteractiveAt(View root, float rawX, float rawY) {
        if (!(root instanceof ViewGroup)) return null;
        return findInteractiveIn(root, rawX, rawY, true);
    }

    private static View findInteractiveIn(View view, float rawX, float rawY, boolean isRoot) {
        if (view == null || view.getVisibility() != View.VISIBLE || view.getAlpha() < 0.05f) return null;
        if (!containsPoint(view, rawX, rawY)) return null;
        if (view instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) view;
            for (int i = g.getChildCount() - 1; i >= 0; i--) {
                View hit = findInteractiveIn(g.getChildAt(i), rawX, rawY, false);
                if (hit != null) return hit;
            }
        }
        if (isRoot) return null;
        return isInteractive(view) && !isFullscreen(view) ? view : null;
    }

    private static View findViewAt(View root, float rawX, float rawY) {
        if (!(root instanceof ViewGroup)) return null;
        return findViewIn(root, rawX, rawY);
    }

    private static View findViewIn(View view, float rawX, float rawY) {
        if (view == null || view.getVisibility() != View.VISIBLE || view.getAlpha() < 0.05f) return null;
        if (!containsPoint(view, rawX, rawY)) return null;
        if (view instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) view;
            for (int i = g.getChildCount() - 1; i >= 0; i--) {
                View hit = findViewIn(g.getChildAt(i), rawX, rawY);
                if (hit != null) return hit;
            }
        }
        return view;
    }

    private static boolean containsPoint(View view, float rawX, float rawY) {
        int[] loc = new int[2];
        view.getLocationOnScreen(loc);
        int w = view.getWidth(), h = view.getHeight();
        if (w <= 0 || h <= 0) return false;
        return rawX >= loc[0] && rawX < loc[0] + w && rawY >= loc[1] && rawY < loc[1] + h;
    }

    private static boolean isInteractive(View v) {
        if (v == null || !v.isShown() || !v.isEnabled()) return false;
        if (v.getWidth() <= 0 || v.getHeight() <= 0) return false;
        if (v.isClickable() || v.isLongClickable()) return true;
        if (v.hasOnClickListeners()) return true;
        // 仅靠焦点/按键驱动的文本型按钮（Ui.action 等）也参与 hover；纯布局容器不参与
        return v.isFocusable() && v instanceof TextView;
    }

    /** 全屏容器（播放 surface、遮罩层、页面 root）不做 hover 高亮，避免整屏描边。 */
    private static boolean isFullscreen(View v) {
        View root = v == null ? null : v.getRootView();
        if (root == null) return false;
        int rw = root.getWidth(), rh = root.getHeight();
        if (rw <= 0 || rh <= 0) return false;
        return v.getWidth() >= rw * 0.86f && v.getHeight() >= rh * 0.86f;
    }
}
