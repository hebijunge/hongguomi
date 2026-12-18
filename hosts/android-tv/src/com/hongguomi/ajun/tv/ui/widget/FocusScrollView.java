package com.hongguomi.ajun.tv.ui.widget;

import android.content.Context;
import android.graphics.Rect;
import android.view.View;
import android.widget.ScrollView;

import com.hongguomi.ajun.tv.ui.Ui;

/** Scrolls vertically focused content into view with an animation. */
public class FocusScrollView extends ScrollView {
    public FocusScrollView(Context context) {
        super(context);
        setSmoothScrollingEnabled(true);
    }

    /** Subclasses can keep their own focus alignment behavior for selected children. */
    protected boolean shouldScrollOnFocus(View focused) {
        return true;
    }

    @Override
    protected int computeScrollDeltaToGetChildRectOnScreen(Rect rect) {
        // ScrollView normally jumps immediately when a descendant gains focus.
        // requestChildFocus below performs the same visibility check smoothly.
        return 0;
    }

    @Override
    public void requestChildFocus(View child, View focused) {
        super.requestChildFocus(child, focused);
        if (focused != null && shouldScrollOnFocus(focused)) {
            post(() -> scrollFocusedChildIntoView(focused));
        }
    }

    @Override
    public boolean requestChildRectangleOnScreen(View child, Rect rectangle, boolean immediate) {
        if (child == null || rectangle == null) return false;
        Rect rect = new Rect(rectangle);
        offsetDescendantRectToMyCoords(child, rect);
        int delta = super.computeScrollDeltaToGetChildRectOnScreen(rect);
        if (delta == 0) return false;
        if (immediate) scrollBy(0, delta);
        else smoothScrollBy(0, delta);
        return true;
    }

    /**
     * 滚轮支持（S3.2）：弹窗等独立窗口收不到 Activity 层 InputRouter 时，
     * ACTION_SCROLL 会冒泡到这里，直接纵向滚动。带连续滚动加速。
     */
    private long lastScrollAt;
    private float scrollBoost = 1f;

    @Override
    public boolean onGenericMotionEvent(android.view.MotionEvent event) {
        if (event != null && event.getActionMasked() == android.view.MotionEvent.ACTION_SCROLL) {
            float v = event.getAxisValue(android.view.MotionEvent.AXIS_VSCROLL);
            if (v != 0f) {
                long now = android.os.SystemClock.uptimeMillis();
                scrollBoost = now - lastScrollAt <= 180L ? Math.min(3.2f, scrollBoost + 0.45f) : 1f;
                lastScrollAt = now;
                int step = Math.max(48, Ui.dp(getContext(), 96));
                smoothScrollBy(0, Math.round(-v * step * scrollBoost));
                return true;
            }
        }
        return super.onGenericMotionEvent(event);
    }

    public void scrollFocusedChildIntoView(View focused) {
        if (focused == null || !shouldScrollOnFocus(focused) || !isDescendant(focused)) return;
        Rect rect = new Rect(0, 0, focused.getWidth(), focused.getHeight());
        offsetDescendantRectToMyCoords(focused, rect);
        int delta = super.computeScrollDeltaToGetChildRectOnScreen(rect);
        if (delta != 0) smoothScrollBy(0, delta);
    }

    private boolean isDescendant(View view) {
        View current = view;
        while (current != null && current != this) {
            if (!(current.getParent() instanceof View)) return false;
            current = (View) current.getParent();
        }
        return current == this;
    }
}
