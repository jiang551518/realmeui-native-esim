.class Lcom/lucasjiang/simredetect/RedetectTile$Worker;
.super Ljava/lang/Object;
.source "RedetectTile.java"

# interfaces
.implements Ljava/lang/Runnable;


# instance fields
.field final svc:Lcom/lucasjiang/simredetect/RedetectTile;


# direct methods
.method constructor <init>(Lcom/lucasjiang/simredetect/RedetectTile;)V
    .locals 0

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    iput-object p1, p0, Lcom/lucasjiang/simredetect/RedetectTile$Worker;->svc:Lcom/lucasjiang/simredetect/RedetectTile;

    return-void
.end method


# virtual methods
.method public run()V
    .locals 6

    const/4 v5, -0x1

    :try_start_0
    const/4 v0, 0x3

    new-array v0, v0, [Ljava/lang/String;

    const/4 v1, 0x0

    const-string v2, "su"

    aput-object v2, v0, v1

    const/4 v1, 0x1

    const-string v2, "-c"

    aput-object v2, v0, v1

    const/4 v1, 0x2

    const-string v2, "sh /data/adb/modules/native_removable_esim/action.sh"

    aput-object v2, v0, v1

    invoke-static {}, Ljava/lang/Runtime;->getRuntime()Ljava/lang/Runtime;

    move-result-object v1

    invoke-virtual {v1, v0}, Ljava/lang/Runtime;->exec([Ljava/lang/String;)Ljava/lang/Process;

    move-result-object v0

    invoke-virtual {v0}, Ljava/lang/Process;->waitFor()I

    move-result v5
    :try_end_0
    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0

    goto :done

    :catch_0
    move-exception v0

    const/4 v5, -0x1

    :done
    :try_start_1
    iget-object v0, p0, Lcom/lucasjiang/simredetect/RedetectTile$Worker;->svc:Lcom/lucasjiang/simredetect/RedetectTile;

    invoke-virtual {v0}, Landroid/service/quicksettings/TileService;->getQsTile()Landroid/service/quicksettings/Tile;

    move-result-object v0

    if-eqz v0, :ret

    const/4 v1, 0x1

    invoke-virtual {v0, v1}, Landroid/service/quicksettings/Tile;->setState(I)V

    if-nez v5, :failed

    const/4 v1, 0x0

    invoke-virtual {v0, v1}, Landroid/service/quicksettings/Tile;->setSubtitle(Ljava/lang/CharSequence;)V

    goto :update

    :failed
    const-string v1, "需要 root 授权"

    invoke-virtual {v0, v1}, Landroid/service/quicksettings/Tile;->setSubtitle(Ljava/lang/CharSequence;)V

    :update
    invoke-virtual {v0}, Landroid/service/quicksettings/Tile;->updateTile()V
    :try_end_1
    .catch Ljava/lang/Throwable; {:try_start_1 .. :try_end_1} :ret

    :ret
    return-void
.end method
