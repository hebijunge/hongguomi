package com.hongguomi.ajun.tv.ui.widget;

import android.app.Activity;
import android.app.Dialog;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.hongguomi.ajun.tv.App;
import com.hongguomi.ajun.tv.img.ImageLoader;
import com.hongguomi.ajun.tv.store.Store;
import com.hongguomi.ajun.tv.ui.IconView;
import com.hongguomi.ajun.tv.ui.Ui;

import java.util.List;
import java.util.Locale;

/**
 * 启动时「继续观看」：上次没看完的剧弹窗询问，按确定续播，返回或「关闭」不播。
 * 设置 → 播放 →「启动续播」可改成「直接继续播放」或「不提示」。
 */
public final class ResumePrompt {
    private ResumePrompt() {}
    private static boolean shownThisLaunch;

    /** 退出或清理任务后，下次启动允许重新检查续播。 */
    public static void reset() {
        shownThisLaunch = false;
    }

    public interface CanShow { boolean allowed(); }
    /** Wait for cloud history to be merged; never automatically resume an unverified old row. */
    public static void afterHistoryReady(Activity host,CanShow canShow){
        if(shownThisLaunch || App.prefs().getInt("resume_on_launch",0)==2)return;
        final long generation=com.hongguomi.ajun.tv.net.Session.generation();
        com.hongguomi.ajun.tv.net.LibrarySync.whenHistoryReady(success -> {
            if(!success)return;
            host.getWindow().getDecorView().post(()->{
                if(host.isFinishing() || host.isDestroyed() || generation!=com.hongguomi.ajun.tv.net.Session.generation() || !canShow.allowed())return;
                maybeShow(host);
            });
        });
    }

    /** 只在每次启动时调用一次。 */
    /** @return 是否弹了窗或直接去续播了（这时不再叠加别的启动提示） */
    public static boolean maybeShow(Activity host) {
        if (shownThisLaunch || !com.hongguomi.ajun.tv.net.LibrarySync.historyReady()) return false;
        shownThisLaunch = true;
        int mode = App.prefs().getInt("resume_on_launch", 0);
        if (mode == 2) return false;
        List<Store.Item> history = Store.history();
        Store.Item last = null;
        for (Store.Item it : history) {
            if (it.seriesId == null || it.seriesId.isEmpty()) continue;
            if (Store.isCompleted(it) || caughtUpToLatest(it)) continue;
            last = it;
            break;
        }
        if (last == null) return false;
        if (mode == 1) { play(host, last); return true; }
        show(host, last);
        return true;
    }

    /** 已播到当前最后一集结尾：连载中虽不算「已看完」，但也没有可续播的内容。 */
    private static boolean caughtUpToLatest(Store.Item it) {
        if (it == null || it.lastEpisode <= 0) return false;
        if (it.durationMs <= 0 || it.positionMs < it.durationMs - 15000) return false;
        int total = it.episodeCount;
        if (total <= 0) {
            com.hongguomi.ajun.tv.net.Repo.Detail d = com.hongguomi.ajun.tv.net.Repo.cachedDetail(it.seriesId);
            if (d != null) total = d.episodes.isEmpty() ? d.episodeCount : d.episodes.size();
        }
        return total > 0 && it.lastEpisode >= total;
    }

    static void play(Activity host, Store.Item it) {
        Intent intent = new Intent(host, com.hongguomi.ajun.tv.PlayerActivity.class);
        intent.putExtra("series_id", it.seriesId);
        intent.putExtra("title", it.title);
        intent.putExtra("cover", Store.bestCover(it.seriesId, it.cover));
        intent.putExtra("index", it.episodeIndex);
        if (it.vid != null) intent.putExtra(com.hongguomi.ajun.tv.PlayerActivity.EXTRA_VID, it.vid);
        intent.putExtra(com.hongguomi.ajun.tv.PlayerActivity.EXTRA_EPISODE_NO, it.lastEpisode);
        int pos = it.positionMs;
        if (it.durationMs > 0 && pos >= it.durationMs - 1500) pos = 0;
        intent.putExtra("position_ms", pos);
        if (host instanceof com.hongguomi.ajun.tv.PlaybackHostActivity) ((com.hongguomi.ajun.tv.PlaybackHostActivity) host).releaseForExternalPlayback();
        host.startActivity(intent);
    }

    private static void show(Activity host, Store.Item it) {
        Dialog d = new Dialog(host);
        d.requestWindowFeature(Window.FEATURE_NO_TITLE);
        LinearLayout panel = Ui.row(host);
        panel.setGravity(Gravity.CENTER_VERTICAL);
        Ui.padding(panel, 24, 24, 28, 24);
        panel.setBackground(Ui.roundStroke(host, Ui.SURFACE, 20, Ui.SEPARATOR, 1));

        RoundFrame coverFrame = new RoundFrame(host, 12);
        coverFrame.setBackground(Ui.round(host, Ui.SKELETON, 12));   // 占位底色也要圆角，否则四角露出灰色直角
        ImageView cover = new ImageView(host);
        cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
        coverFrame.addView(cover, new FrameLayout.LayoutParams(-1, -1));
        panel.addView(coverFrame, Ui.lp(Ui.dp(host, 112), Ui.dp(host, 158)));

        LinearLayout info = Ui.column(host);
        // 顶部一行只有右上角「× 关闭」；它和底部按钮行一样高（46dp），中间的剧集信息就正好和封面垂直居中
        LinearLayout top = Ui.row(host);
        top.setGravity(Gravity.END | Gravity.TOP);
        TextView close = Ui.action(host, "关闭", IconView.CLOSE, false);
        Ui.padding(close, 14, 0, 16, 0);
        close.setMinHeight(Ui.dp(host, 34));
        top.addView(close, Ui.lp(-2, Ui.dp(host, 34)));
        info.addView(top, Ui.lp(-1, Ui.dp(host, 46)));
        LinearLayout details = Ui.column(host);
        TextView title = Ui.text(host, it.title == null ? "" : it.title, 22, Ui.TEXT, true);
        title.setMaxLines(2);
        title.setEllipsize(android.text.TextUtils.TruncateAt.END);
        details.addView(title, Ui.lp(-1, -2));
        String where = "第 " + Math.max(1, it.lastEpisode) + " 集";
        if (it.positionMs > 0) where += " · 看到 " + fmt(it.positionMs);
        TextView meta = Ui.text(host, where, 15, Ui.TEXT_2, false);
        LinearLayout.LayoutParams ml = Ui.lp(-1, -2); ml.topMargin = Ui.dp(host, 8);
        details.addView(meta, ml);
        // 补充信息（专辑旁不留大块空白）：标签一行、主演一行；单行、最大宽度 320dp，放不下用省略号，没有数据就不显示
        TextView tags = Ui.text(host, "", 13, Ui.TEXT_3, false);
        TextView cast = Ui.text(host, "", 13, Ui.TEXT_3, false);
        for (TextView t : new TextView[]{tags, cast}) {
            t.setSingleLine(true); t.setEllipsize(android.text.TextUtils.TruncateAt.END);
            t.setMaxWidth(Ui.dp(host, 320)); t.setText(" "); t.setVisibility(android.view.View.INVISIBLE);   // 先占位，数据回来时弹窗高度不跳
            LinearLayout.LayoutParams xl = Ui.lp(-2, -2); xl.topMargin = Ui.dp(host, 6);
            details.addView(t, xl);
        }
        final String sid = it.seriesId;
        App.io().execute(() -> {
            try {
                com.hongguomi.ajun.tv.net.Repo.Detail det = com.hongguomi.ajun.tv.net.Repo.detail(sid);
                int total = det.episodes.isEmpty() ? det.episodeCount : det.episodes.size();
                if (total > 0) Store.noteSeriesDetail(sid, total, det.serialStatus);
                java.util.List<String> parts = new java.util.ArrayList<>();
                if (total > 0) parts.add(det.isOngoing() ? "更新至 " + total + " 集" : "全 " + total + " 集");
                if (det.hotTag != null && !det.hotTag.isEmpty()) parts.add(det.hotTag);
                String category = "";
                java.util.List<com.hongguomi.ajun.tv.model.Series> all = com.hongguomi.ajun.tv.net.Catalog.cached();
                if (all != null) for (com.hongguomi.ajun.tv.model.Series x : all) if (sid.equals(x.seriesId) && x.category != null) { category = x.category; break; }
                for (String c : com.hongguomi.ajun.tv.net.Browse.categoryNames(category).split(",")) if (!c.trim().isEmpty() && parts.size() < 4) parts.add(c.trim());
                String tagText = android.text.TextUtils.join("  ·  ", parts);
                java.util.List<String> actors = det.actors.subList(0, Math.min(3, det.actors.size()));
                String castText = actors.isEmpty() ? "" : "主演  " + android.text.TextUtils.join(" / ", actors);
                host.runOnUiThread(() -> {
                    if (!d.isShowing()) return;
                    if (!tagText.isEmpty()) { tags.setText(tagText); tags.setVisibility(android.view.View.VISIBLE); }
                    if (!castText.isEmpty()) { cast.setText(castText); cast.setVisibility(android.view.View.VISIBLE); }
                });
            } catch (Exception ignored) { }   // 拿不到就不显示，不影响弹窗
        });
        info.addView(details, Ui.lp(-1, -2));
        // 底部只有「继续观看」一个按钮，右对齐，默认选中；不倒计时、不自动开播
        LinearLayout actions = Ui.row(host);
        actions.setGravity(Gravity.END | Gravity.BOTTOM);
        TextView go = Ui.action(host, "继续观看", IconView.PLAY, true);
        actions.addView(go, Ui.lp(-2, Ui.dp(host, 46)));
        info.addView(actions, Ui.lp(-1, Ui.dp(host, 46)));
        LinearLayout.LayoutParams il = Ui.lp(0, -2, 1); il.leftMargin = Ui.dp(host, 22);
        panel.addView(info, il);

        go.setOnClickListener(v -> { d.dismiss(); play(host, it); });
        close.setOnClickListener(v -> d.dismiss());
        d.setContentView(panel);com.hongguomi.ajun.tv.ui.Ui.popIn(panel);
        Ui.closeOnBack(d);
        d.show();
        com.hongguomi.ajun.tv.ui.InputRouter.attachDialog(d);
        Window w = d.getWindow();
        if (w != null) {
            w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
            w.setLayout(Math.min(Ui.dp(host, 600), host.getResources().getDisplayMetrics().widthPixels - Ui.dp(host, 40)), -2);
            w.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
            w.setDimAmount(.6f);
        }
        go.requestFocus();
        ImageLoader.load(Store.bestCover(it.seriesId, it.cover), cover, Ui.dp(host, 224), Ui.dp(host, 316));
    }

    private static String fmt(int ms) {
        int s = Math.max(0, ms / 1000);
        return String.format(Locale.US, "%02d:%02d", s / 60, s % 60);
    }
}
