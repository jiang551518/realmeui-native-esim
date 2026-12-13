package com.lucasjiang.nativeesim.hook;

import android.app.Application;
import android.content.ContentResolver;
import android.os.Message;
import android.provider.Settings;
import android.text.TextUtils;
import android.util.Log;

import java.lang.reflect.Method;
import java.util.stream.Stream;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

public final class NativeEsimHook implements IXposedHookLoadPackage {
    private static final String TAG = "NativeEsimHook";
    private static final String PROP_REMOVABLE_SLOT = "ro.vendor.oplus.radio.esim.removable_slot";

    private static volatile String sNesimNonEuiccAtr = null;

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) {
        if (!"com.android.phone".equals(lpparam.packageName)) {
            return;
        }
        final ClassLoader cl = lpparam.classLoader;
        XposedBridge.log(TAG + ": loading hooks into " + lpparam.processName);
        Log.i(TAG, "loading hooks into " + lpparam.processName);

        hookUiccSlot(cl);
        hookEuiccCardEidCallback(cl);
        hookSubscriptionManagerService(cl);
        hookOplusUiccManagerImpl(cl);
    }

    private static int getRemovableSlot(ClassLoader cl) {
        try {
            Class<?> sp = XposedHelpers.findClass("android.os.SystemProperties", cl);
            return (Integer) XposedHelpers.callStaticMethod(sp, "getInt", PROP_REMOVABLE_SLOT, -1);
        } catch (Throwable t) {
            return -1;
        }
    }

    private static void nesimSetEsimSwitch(int value, ClassLoader cl) {
        try {
            Class<?> at = XposedHelpers.findClass("android.app.ActivityThread", cl);
            Application app = (Application) XposedHelpers.callStaticMethod(at, "currentApplication");
            if (app != null) {
                ContentResolver cr = app.getContentResolver();
                Settings.System.putInt(cr, "esim_switch_status", value);
            }
        } catch (Throwable t) {
            Log.w(TAG, "nesimSetEsimSwitch failed", t);
        }
    }

    private static void nesimForceEuicc(Object slotObj, int slotIndex, ClassLoader cl) {
        if (getRemovableSlot(cl) != slotIndex) {
            return;
        }
        Object atr = XposedHelpers.getObjectField(slotObj, "mAtr");
        if (atr == null) {
            return;
        }
        String atrStr = atr.toString();
        if (atrStr.equals(sNesimNonEuiccAtr)) {
            return;
        }
        boolean isEuicc = XposedHelpers.getBooleanField(slotObj, "mIsEuicc");
        if (!isEuicc) {
            XposedHelpers.setBooleanField(slotObj, "mIsEuicc", true);
            Log.i(TAG, "force removable eUICC on slot " + slotIndex);
        }
    }

    private static void nesimOnEidFailed(Object uiccCard, ClassLoader cl) {
        try {
            Class<?> uiccControllerCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.uicc.UiccController", cl);
            Object controller = XposedHelpers.callStaticMethod(uiccControllerCls, "getInstance");
            if (controller == null) {
                return;
            }
            Object[] slots = (Object[]) XposedHelpers.callMethod(controller, "getUiccSlots");
            if (slots == null) {
                return;
            }
            for (Object slot : slots) {
                if (slot == null) {
                    continue;
                }
                Object card = XposedHelpers.getObjectField(slot, "mUiccCard");
                if (card != uiccCard) {
                    continue;
                }
                Object atr = XposedHelpers.getObjectField(slot, "mAtr");
                if (atr == null) {
                    return;
                }
                sNesimNonEuiccAtr = atr.toString();
                XposedHelpers.setBooleanField(slot, "mIsEuicc", false);
                XposedHelpers.setObjectField(slot, "mEid", "");
                XposedHelpers.callMethod(card, "dispose");
                XposedHelpers.setObjectField(slot, "mUiccCard", null);
                int phoneId = (Integer) XposedHelpers.callMethod(slot, "getPhoneIdFromPortIndex", 0);
                nesimSetEsimSwitch(0, cl);
                Log.i(TAG, "no ISD-R/EID, treating card as plain SIM and rebuilding");
                if (phoneId >= 0) {
                    Class<?> arCls = XposedHelpers.findClass("android.os.AsyncResult", cl);
                    Object ar = XposedHelpers.newInstance(arCls, Integer.valueOf(phoneId), null, null);
                    Message msg = (Message) XposedHelpers.callMethod(controller, "obtainMessage", 1, ar);
                    if (msg != null) {
                        msg.sendToTarget();
                    }
                }
                return;
            }
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": nesimOnEidFailed error: " + t);
        }
    }

    private static boolean nesimRemovableEuiccPresent(String cardString, ClassLoader cl) {
        if (TextUtils.isEmpty(cardString)) {
            return true;
        }
        try {
            Class<?> uiccControllerCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.uicc.UiccController", cl);
            Object controller = XposedHelpers.callStaticMethod(uiccControllerCls, "getInstance");
            if (controller == null) {
                return true;
            }
            Object[] slots = (Object[]) XposedHelpers.callMethod(controller, "getUiccSlots");
            if (slots == null) {
                return true;
            }
            for (Object slot : slots) {
                if (slot == null) {
                    continue;
                }
                if (!XposedHelpers.getBooleanField(slot, "mIsEuicc")) {
                    continue;
                }
                if (XposedHelpers.getObjectField(slot, "mUiccCard") == null) {
                    continue;
                }
                String eid = (String) XposedHelpers.callMethod(slot, "getEid");
                if (cardString.equalsIgnoreCase(eid)) {
                    return true;
                }
            }
            return false;
        } catch (Throwable t) {
            return true;
        }
    }

    private static boolean nesimIsGoodName(String name) {
        return !TextUtils.isEmpty(name) && !name.matches("(?i)\\s*SIM\\s*\\d*\\s*");
    }

    private static String nesimKeepEsimName(int phoneId, int subId, String defaultName, ClassLoader cl) {
        boolean isEuicc = false;
        try {
            Class<?> uiccControllerCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.uicc.UiccController", cl);
            Object controller = XposedHelpers.callStaticMethod(uiccControllerCls, "getInstance");
            if (controller != null) {
                Object slot = XposedHelpers.callMethod(controller, "getUiccSlotForPhone", phoneId);
                if (slot != null) {
                    isEuicc = (Boolean) XposedHelpers.callMethod(slot, "isEuicc");
                }
            }
            if (!isEuicc && getRemovableSlot(cl) != phoneId) {
                return null;
            }
            Class<?> smsCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.subscription.SubscriptionManagerService", cl);
            Object sms = XposedHelpers.callStaticMethod(smsCls, "getInstance");
            if (sms != null) {
                Object sub = XposedHelpers.callMethod(sms, "getSubscriptionInfoInternal", subId);
                if (sub != null) {
                    String displayName = (String) XposedHelpers.callMethod(sub, "getDisplayName");
                    if (nesimIsGoodName(displayName)) {
                        return displayName;
                    }
                }
            }
            if (isEuicc) {
                return nesimIsGoodName(defaultName) ? defaultName : "eSIM";
            }
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": nesimKeepEsimName error: " + t);
        }
        return null;
    }

    private static void hookUiccSlot(final ClassLoader cl) {
        try {
            final Class<?> uiccSlotCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.uicc.UiccSlot", cl);
            final Class<?> euiccCardCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.uicc.euicc.EuiccCard", cl);

            // 1. Force mIsEuicc = true right before isSlotRemovable(slotIndex) in both update() overloads
            XposedHelpers.findAndHookMethod(uiccSlotCls, "isSlotRemovable", int.class, new XC_MethodHook() {
                @Override
                protected void beforeHookedMethod(MethodHookParam param) {
                    int slotIndex = (Integer) param.args[0];
                    nesimForceEuicc(param.thisObject, slotIndex, cl);
                }
            });

            // 2. When card becomes absent on the removable eSIM slot, turn off esim_switch_status
            XposedHelpers.findAndHookMethod(uiccSlotCls, "updateCardStateAbsent",
                    int.class, int.class, int.class, new XC_MethodHook() {
                        @Override
                        protected void beforeHookedMethod(MethodHookParam param) {
                            int slotIndex = (Integer) param.args[1];
                            if (getRemovableSlot(cl) == slotIndex) {
                                nesimSetEsimSwitch(0, cl);
                            }
                        }
                    });

            // 3. Fallback getEid() to EuiccCard.getEid() when modem doesn't report EID in slot status
            XposedHelpers.findAndHookMethod(uiccSlotCls, "getEid", new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    String slotEid = (String) param.getResult();
                    if (!TextUtils.isEmpty(slotEid)) {
                        return;
                    }
                    Object card = XposedHelpers.getObjectField(param.thisObject, "mUiccCard");
                    if (card != null && euiccCardCls.isInstance(card)) {
                        String cardEid = (String) XposedHelpers.callMethod(card, "getEid");
                        if (!TextUtils.isEmpty(cardEid)) {
                            param.setResult(cardEid);
                        }
                    }
                }
            });
            XposedBridge.log(TAG + ": hooked UiccSlot");
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": failed hooking UiccSlot: " + t);
        }
    }

    private static void hookEuiccCardEidCallback(final ClassLoader cl) {
        try {
            Class<?> cbCls = null;
            for (int i = 1; i <= 5; i++) {
                Class<?> candidate = XposedHelpers.findClassIfExists(
                        "com.android.internal.telephony.uicc.euicc.EuiccCard$" + i, cl);
                if (candidate == null) {
                    continue;
                }
                boolean hasOnResultString = false;
                boolean hasOnException = false;
                for (Method m : candidate.getDeclaredMethods()) {
                    if ("onResult".equals(m.getName())
                            && m.getParameterTypes().length == 1
                            && m.getParameterTypes()[0] == String.class) {
                        hasOnResultString = true;
                    } else if ("onException".equals(m.getName())
                            && m.getParameterTypes().length == 1
                            && m.getParameterTypes()[0] == Throwable.class) {
                        hasOnException = true;
                    }
                }
                if (hasOnResultString && hasOnException) {
                    cbCls = candidate;
                    break;
                }
            }
            if (cbCls == null) {
                XposedBridge.log(TAG + ": EuiccCard EID callback inner class not found");
                return;
            }
            XposedHelpers.findAndHookMethod(cbCls, "onException", Throwable.class, new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    Object euiccCard = XposedHelpers.getObjectField(param.thisObject, "this$0");
                    if (euiccCard != null) {
                        nesimOnEidFailed(euiccCard, cl);
                    }
                }
            });
            XposedHelpers.findAndHookMethod(cbCls, "onResult", String.class, new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    String eid = (String) param.args[0];
                    if (!TextUtils.isEmpty(eid)) {
                        nesimSetEsimSwitch(1, cl);
                    } else {
                        Object euiccCard = XposedHelpers.getObjectField(param.thisObject, "this$0");
                        if (euiccCard != null) {
                            nesimOnEidFailed(euiccCard, cl);
                        }
                    }
                }
            });
            XposedBridge.log(TAG + ": hooked " + cbCls.getName());
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": failed hooking EuiccCard callback: " + t);
        }
    }

    private static void hookSubscriptionManagerService(final ClassLoader cl) {
        try {
            Class<?> smsCls = XposedHelpers.findClass(
                    "com.android.internal.telephony.subscription.SubscriptionManagerService", cl);
            XposedHelpers.findAndHookMethod(smsCls, "getAvailableSubscriptionsInternalStream",
                    new XC_MethodHook() {
                        @Override
                        protected void afterHookedMethod(MethodHookParam param) {
                            Object res = param.getResult();
                            if (!(res instanceof Stream)) {
                                return;
                            }
                            Stream<?> stream = (Stream<?>) res;
                            param.setResult(stream.filter(sub -> {
                                if (sub == null) {
                                    return false;
                                }
                                try {
                                    boolean isRemovable = (Boolean) XposedHelpers.callMethod(
                                            sub, "isRemovableEmbedded");
                                    if (!isRemovable) {
                                        return true;
                                    }
                                    String cardString = (String) XposedHelpers.callMethod(
                                            sub, "getCardString");
                                    return nesimRemovableEuiccPresent(cardString, cl);
                                } catch (Throwable t) {
                                    return true;
                                }
                            }));
                        }
                    });
            XposedBridge.log(TAG + ": hooked SubscriptionManagerService");
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": failed hooking SubscriptionManagerService: " + t);
        }
    }

    private static volatile boolean sHookedOplus = false;

    private static void hookOplusUiccManagerImpl(final ClassLoader cl) {
        if (tryHookOplusUiccManager(cl)) {
            return;
        }
        // oplus-telephony-common.jar may be loaded dynamically via PathClassLoader after handleLoadPackage
        try {
            Class<?> bdcl = XposedHelpers.findClass("dalvik.system.BaseDexClassLoader", cl);
            XposedBridge.hookAllConstructors(bdcl, new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    if (sHookedOplus) {
                        return;
                    }
                    if (param.args.length > 0 && param.args[0] instanceof String) {
                        String dexPath = (String) param.args[0];
                        if (dexPath.contains("oplus-telephony-common")) {
                            tryHookOplusUiccManager((ClassLoader) param.thisObject);
                        }
                    }
                }
            });
            XposedBridge.log(TAG + ": waiting for dynamic load of oplus-telephony-common.jar");
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": failed watching BaseDexClassLoader: " + t);
        }
    }

    private static boolean tryHookOplusUiccManager(final ClassLoader cl) {
        if (sHookedOplus || cl == null) {
            return sHookedOplus;
        }
        try {
            Class<?> oplusCls = XposedHelpers.findClassIfExists(
                    "com.oplus.internal.telephony.OplusUiccManagerImpl", cl);
            if (oplusCls == null) {
                return false;
            }
            sHookedOplus = true;
            XposedHelpers.findAndHookMethod(oplusCls, "updateSimNameIfNeed",
                    android.content.Context.class, int.class, int.class, String.class, String.class,
                    new XC_MethodHook() {
                        @Override
                        protected void beforeHookedMethod(MethodHookParam param) {
                            int phoneId = (Integer) param.args[1];
                            int subId = (Integer) param.args[2];
                            String defaultName = (String) param.args[4];
                            String keep = nesimKeepEsimName(phoneId, subId, defaultName, cl);
                            if (keep != null) {
                                param.setResult(keep);
                            }
                        }
                    });
            XposedBridge.log(TAG + ": hooked OplusUiccManagerImpl");
            return true;
        } catch (Throwable t) {
            XposedBridge.log(TAG + ": failed hooking OplusUiccManagerImpl: " + t);
            return false;
        }
    }
}
