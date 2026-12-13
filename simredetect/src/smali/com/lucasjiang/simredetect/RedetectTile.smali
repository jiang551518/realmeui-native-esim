.class public Lcom/lucasjiang/simredetect/RedetectTile;
.super Landroid/service/quicksettings/TileService;
.source "RedetectTile.java"


# direct methods
.method public constructor <init>()V
    .locals 0

    invoke-direct {p0}, Landroid/service/quicksettings/TileService;-><init>()V

    return-void
.end method


# virtual methods
.method public onStartListening()V
    .locals 2

    invoke-virtual {p0}, Landroid/service/quicksettings/TileService;->getQsTile()Landroid/service/quicksettings/Tile;

    move-result-object v0

    if-eqz v0, :ret

    invoke-virtual {v0}, Landroid/service/quicksettings/Tile;->getState()I

    move-result v1

    const/4 p0, 0x2

    if-eq v1, p0, :ret

    const/4 v1, 0x1

    invoke-virtual {v0, v1}, Landroid/service/quicksettings/Tile;->setState(I)V

    invoke-virtual {v0}, Landroid/service/quicksettings/Tile;->updateTile()V

    :ret
    return-void
.end method

.method public onClick()V
    .locals 3

    invoke-virtual {p0}, Landroid/service/quicksettings/TileService;->getQsTile()Landroid/service/quicksettings/Tile;

    move-result-object v0

    if-eqz v0, :start

    invoke-virtual {v0}, Landroid/service/quicksettings/Tile;->getState()I

    move-result v1

    const/4 v2, 0x2

    if-ne v1, v2, :set_busy

    # already running
    return-void

    :set_busy
    invoke-virtual {v0, v2}, Landroid/service/quicksettings/Tile;->setState(I)V

    const-string v1, "检测中…"

    invoke-virtual {v0, v1}, Landroid/service/quicksettings/Tile;->setSubtitle(Ljava/lang/CharSequence;)V

    invoke-virtual {v0}, Landroid/service/quicksettings/Tile;->updateTile()V

    :start
    new-instance v0, Ljava/lang/Thread;

    new-instance v1, Lcom/lucasjiang/simredetect/RedetectTile$Worker;

    invoke-direct {v1, p0}, Lcom/lucasjiang/simredetect/RedetectTile$Worker;-><init>(Lcom/lucasjiang/simredetect/RedetectTile;)V

    invoke-direct {v0, v1}, Ljava/lang/Thread;-><init>(Ljava/lang/Runnable;)V

    invoke-virtual {v0}, Ljava/lang/Thread;->start()V

    return-void
.end method
