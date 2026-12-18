package com.hongguomi.ajun.tv.media;

import com.hongguomi.ajun.tv.net.*;
import com.hongguomi.ajun.tv.App;
import java.util.concurrent.*;

/** Debounced metadata warmup; never downloads an entire episode on each focus change. */
public final class PlaybackWarmup {
    private static final ScheduledExecutorService EXEC=Executors.newSingleThreadScheduledExecutor();
    private static ScheduledFuture<?> pending;
    private static volatile String last;
    private static volatile int generation;
    public static synchronized void cancel(){generation++;if(pending!=null)pending.cancel(false);pending=null;}
    public static synchronized void schedule(String id) {
        if(id==null || id.equals(last))return;
        if(pending!=null)pending.cancel(false);
        final int token=++generation;
        pending=EXEC.schedule(()->{
            try {
                Repo.Detail detail=Repo.detail(id);
                if(token!=generation)return;
                if(!detail.episodes.isEmpty()){
                    int epIdx=0;
                    com.hongguomi.ajun.tv.store.Store.Item watched=com.hongguomi.ajun.tv.store.Store.watched(id);
                    if(watched!=null && watched.episodeIndex>=0 && watched.episodeIndex<detail.episodes.size())epIdx=watched.episodeIndex;
                    Repo.play(detail.episodes.get(epIdx).vid,Repo.DEVICE_LEVEL_H265);
                }
                last=id;
            }catch(Exception ignored){}
        },300,TimeUnit.MILLISECONDS);
    }
}
