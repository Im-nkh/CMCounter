#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <dlfcn.h>
#import <objc/message.h>
#include <cmath>
#include <cstring>
#include <vector>
#include <algorithm>
#include <mutex>

// ======================== LINK DONG BO & TU UPDATE GOOGLE SHEETS ========================
static NSString *const kDefaultWebhookURL = @"https://script.google.com/macros/s/AKfycbwBDKp3FMJfYTZG1EJh_Yc7gg_D1BoECHZ3aEZT4NIfspBm0myKszwHBqb81EdEoR0mDg/exec";

static constexpr int kFeatDim = 18;

// ======================== DIA CHI CO THE CAP NHAT TU XA QUA TAB BRAIN ========================
struct CMRuntimeConfig {
    uintptr_t slotMgrTypeInfoRVA     = 112228824ULL; // 0x6B079D8
    uintptr_t hiddenItemsTypeInfoRVA = 112181520ULL; // 0x6AFC110
    uintptr_t offSpinning            = 0x121;
    uintptr_t offSpinBtnState        = 0x174;
    uintptr_t offSlotResult          = 0x188;
    uintptr_t offResumeAutoPending   = 0x1F8;
    bool      useRamBrake            = true;
    int       ramHoldTicks3Sym       = 30;
    int       ramHoldTicksAI         = 15;
    double    tapXRatio              = 0.50;
    double    tapYRatio              = 0.855;
    int       stop12Cooldown         = 4;
    int       sniperCooldown         = 10;
};

static constexpr uintptr_t kStaticOffset_Instance         = 0x10;
static constexpr uintptr_t kOffset_SlotResult_Symbols     = 0x10;
static constexpr uintptr_t kOffset_Symbol1                = 0x10;
static constexpr uintptr_t kOffset_Symbol2                = 0x14;
static constexpr uintptr_t kOffset_Symbol3                = 0x18;

static constexpr uintptr_t kOffset_HIModel_BoardDto       = 0x10;
static constexpr uintptr_t kOffset_HIModel_IsEventEnded   = 0xA0;
static constexpr uintptr_t kOffset_HIBoard_Mission        = 0x10;
static constexpr uintptr_t kOffset_HIMission_Index        = 0x10;
static constexpr uintptr_t kOffset_HIMission_GridW        = 0x18;
static constexpr uintptr_t kOffset_HIMission_GridH        = 0x1C;
static constexpr uintptr_t kOffset_HIMission_Cells        = 0x20;
static constexpr uintptr_t kOffset_HIMission_Items        = 0x28;
static constexpr uintptr_t kOffset_HIMission_Positions    = 0x30;

static constexpr uintptr_t kOffset_HItem_SizeX            = 0x18;
static constexpr uintptr_t kOffset_HItem_SizeY            = 0x1C;
static constexpr uintptr_t kOffset_HItem_PosX             = 0x20;
static constexpr uintptr_t kOffset_HItem_PosY             = 0x24;
static constexpr uintptr_t kOffset_HItem_Orientation      = 0x28;
static constexpr uintptr_t kOffset_HItem_State            = 0x2C;

// ======================== GIAO THUC JAVASCRIPTCORE DONG (KHONG CAN SUA WORKFLOW) ========================
@protocol CMJSValueProto <NSObject>
- (BOOL)isUndefined;
- (BOOL)isNull;
- (NSDictionary *)toDictionary;
- (id<CMJSValueProto>)callWithArguments:(NSArray *)arguments;
@end

@protocol CMJSContextProto <NSObject>
- (id<CMJSValueProto>)evaluateScript:(NSString *)script;
- (id<CMJSValueProto>)objectForKeyedSubscript:(id)key;
@end

// ======================== NAO BRAIN.JS MAC DINH TICH HOP SAN (TU UPDATE TU TAB BRAIN) ========================
static const char *kEmbeddedBrainJS = R"CMJS(
var CM_CONFIG = {
  version: "9.0",
  slotMgrTypeInfoRVA: 112228824,
  hiddenItemsTypeInfoRVA: 112181520,
  offSpinning: 289,
  offSpinBtnState: 372,
  offSlotResult: 392,
  offResumeAutoPending: 504,
  useRamBrake: true,
  ramHoldTicks3Sym: 30,
  ramHoldTicksAI: 15,
  tapXRatio: 0.50,
  tapYRatio: 0.855,
  stop12Cooldown: 4,
  sniperCooldown: 10
};

function cmSigmoid(z) {
  if (z > 8) z = 8;
  if (z < -8) z = -8;
  return 1.0 / (1.0 + Math.exp(-z));
}

function cmTripleName(t) {
  if (t === 1) return "3 HEO";
  if (t === 2) return "3 BÚA";
  if (t === 3) return "3 SPIN";
  if (t === 4) return "3 KHIÊN";
  return "3 HÌNH";
}

function cmTargetName(mode) {
  if (mode === 1) return "3 HEO";
  if (mode === 2) return "3 BÚA";
  if (mode === 3) return "HEO/BÚA";
  return "3 SYM";
}

function cmDotPredict(wArr, baseRate, x) {
  if (!wArr || wArr.length < 19) return baseRate;
  var z = wArr[18];
  for (var i = 0; i < 18; i++) z += wArr[i] * x[i];
  return cmSigmoid(z);
}

function cmEvaluate(st) {
  var denom = Math.max(15.0, st.emaCycle || 85.0);
  var r = Math.min(2.5, st.spinNo / denom);
  var phase = 2.0 * Math.PI * (st.spinNo / denom);
  var isAfterTriple = (st.spinsSinceTriple === 1) ? 1.0 : 0.0;
  var isAfterSym    = (st.spinsSince12Sym === 1) ? 1.0 : 0.0;
  var isTrashNow    = (st.trashStreak >= 3) ? 1.0 : 0.0;
  var effAvgTrash   = Math.max(1.0, st.avgTrashBeforeShape || 2.5);
  var trashDueRatio = Math.min(2.5, st.trashHitsSinceShape / effAvgTrash);

  var x = [
    r,
    r * r * 0.4,
    Math.sin(phase),
    Math.cos(phase),
    (st.prevCycle >= 130) ? 1.0 : ((st.prevCycle > 0 && st.prevCycle <= 45) ? -0.5 : 0.0),
    (st.prevCycle >= 130 && st.spinNo <= 45) ? 1.0 : 0.0,
    isAfterTriple,
    isAfterSym,
    (st.trashStreak >= 4) ? Math.min(2.0, st.trashStreak / 5.0) : 0.0,
    Math.min(2.0, st.twoSym15 / 2.0),
    Math.min(2.5, st.dryStreak / Math.max(2.5, st.avgGap || 4.4)),
    Math.min(2.0, st.triples10 / 2.0),
    (isAfterTriple > 0.5 && st.lastHitTrigger === 1) ? 1.0 : 0.0,
    (isTrashNow > 0.5 && st.lastHitTrigger === 1) ? 1.0 : 0.0,
    (isAfterTriple > 0.5 && st.lastHitTrigger === 3) ? 1.0 : 0.0,
    Math.min(2.0, st.consecTripleHits) * (isTrashNow > 0.5 ? 1.0 : -0.5),
    trashDueRatio,
    (isAfterTriple > 0.5 && trashDueRatio >= 0.85) ? 1.0 : 0.0
  ];

  var base3 = Math.max(0.012, st.ai3Base || 0.025);
  var base12 = Math.max(0.12, st.ai12Base || 0.22);
  var p3 = cmDotPredict(st.ai3W, base3, x);
  var p12 = cmDotPredict(st.ai12W, base12, x);
  var lift3 = p3 / base3;
  var lift12 = p12 / base12;

  if ((st.ai3Steps || 0) < 60) {
    var fb = 1.0;
    if (st.targetMode === 0) {
      if (st.prevCycle >= 130 && st.spinNo >= 8 && st.spinNo <= 42) fb = 1.85;
      else if (st.spinNo >= 72 && st.spinNo <= 112) fb = 1.65;
    } else {
      if (st.spinNo >= Math.floor(denom * 0.75)) fb = 1.65;
    }
    if (st.spinsSinceTriple === 1) fb += 0.35;
    if (st.twoSym15 >= 2) fb += 0.35;
    var blend = (st.ai3Steps || 0) / 60.0;
    lift3 = blend * lift3 + (1.0 - blend) * fb;
    p3 = Math.min(0.85, base3 * lift3);
  }

  var hasFlipStats = (st.trashRunCount >= 2);
  var isJustAfterTriple = (st.spinsSinceTriple === 1);
  var justRolledSym = (st.spinsSince12Sym === 1);
  var trashCountEnough = (hasFlipStats && (st.trashHitsSinceShape >= effAvgTrash * 0.85));
  var shapeDueNow = (trashCountEnough && isJustAfterTriple);
  var tName = cmTargetName(st.targetMode || 0);

  var p12_1 = Math.min(0.82, Math.max(0.04, p12));
  var p12_2 = Math.min(0.90, 1.0 - (1.0 - p12_1) * (1.0 - Math.max(base12, p12_1 * 0.92)));
  var preDry = (st.dryStreak >= Math.max(3, Math.floor(Math.max(2.5, st.avgGap || 4.4))));

  var stop12 = (st.targetMode === 0) && (!justRolledSym) && (
    (isJustAfterTriple && st.dryStreak >= 2 && p12_1 >= 0.26 && lift12 >= 1.25) ||
    (preDry && p12_1 >= 0.30 && lift12 >= 1.32) ||
    (lift12 >= 1.55 && p12_1 >= 0.34) ||
    (p12_1 >= 0.44)
  );
  var warn12 = (st.targetMode === 0) && (!stop12) && (!justRolledSym) && (
    p12_2 >= 0.48 || lift12 >= 1.25 || (isJustAfterTriple && p12_1 >= 0.24)
  );

  var src12 = isJustAfterTriple ? ("SAU " + cmTripleName(st.lastTripleKind)) : ("TỊT " + st.dryStreak + "V");
  var cmd12Text = "";
  if (st.targetMode !== 0) {
    cmd12Text = "Đang săn " + tName + " • Nhá đôi (15v): " + st.twoSym15 + " lần";
  } else if (st.sniperState === 3 || stop12) {
    cmd12Text = "🛑 " + src12 + " → CHỐT LẺ/ĐÔI PHÁT TỚI (" + Math.round(p12_1 * 100) + "%)";
  } else if (warn12) {
    cmd12Text = "⚡ " + src12 + " → 1–2V DỄ RA LẺ/ĐÔI (" + Math.round(p12_2 * 100) + "%)";
  } else {
    cmd12Text = "Lẻ/Đôi 1v: " + Math.round(p12_1 * 100) + "% | 1–2v: " + Math.round(p12_2 * 100) + "% (Giữ Auto)";
  }

  var inGoodZone = (st.prevCycle >= 130 && st.spinNo >= 6 && st.spinNo <= 45) || (st.spinNo >= Math.floor(denom * 0.60));
  var triggerSniper = (lift3 >= 2.15 && p3 >= 0.055) ||
                      (shapeDueNow && inGoodZone && lift3 >= 1.50) ||
                      (st.twoSym15 >= 3 && inGoodZone && lift3 >= 1.60);

  var status = 0;
  var cmd3Text = "🟢 AUTO x1 — AI ĐANG DÒ " + tName;

  if (st.sniperState === 1) {
    status = 2;
    if (st.sniperShotNo === 1) {
      cmd3Text = shapeDueNow
        ? ("🛑 ĐÃ DỪNG! VỪA RA " + cmTripleName(st.lastTripleKind) + " — BẮN " + tName + " 1/2!")
        : ("🛑 ĐÃ DỪNG! AI CHỐT " + tName + " — BẮN 1/2!");
    } else {
      cmd3Text = "🔥 PHÁT CUỐI 2/2 (" + tName + ") — XỊT HẠ x1 AUTO!";
    }
  } else if (st.sniperState === 3) {
    status = 4;
    cmd3Text = "🛑 ĐÃ DỪNG! CHỐT LẺ/ĐÔI PHÁT TỚI (" + Math.round(p12_1 * 100) + "%)!";
  } else if (st.sniperState === 2) {
    status = 3;
    cmd3Text = "⬇️ XONG 1–2 PHÁT — HẠ x1 BẬT AUTO (" + Math.max(1, st.cooldownLeft) + "v)";
  } else if (triggerSniper) {
    status = 2;
    cmd3Text = "🛑 KÈO " + tName + " — PHANH NGAY LẬP TỨC!";
  } else if (stop12) {
    status = 4;
    cmd3Text = "🛑 KÈO LẺ/ĐÔI — PHANH NÂNG CƯỢC!";
  } else if (trashCountEnough && inGoodZone) {
    status = 1;
    cmd3Text = "⚠️ ĐÃ ĐỦ CHU KỲ RÁC — CHỜ RA 3 HÌNH!";
  } else if (lift3 >= 1.45) {
    status = 1;
    cmd3Text = "⚠️ SÓNG " + tName + " ẤM — GIỮ AUTO x1 CHỜ CHỐT!";
  }

  var avgStr = hasFlipStats ? effAvgTrash.toFixed(1) : "đang học";
  var prevLbl = (st.lastHitTrigger === 1) ? "Sau 3 Hình" : ((st.lastHitTrigger === 3) ? "Sau Rác" : "--");
  var cycleRuleText = "";
  if (shapeDueNow) {
    cycleRuleText = "🔥 Vừa ra " + cmTripleName(st.lastTripleKind) + " — Dễ nổ " + tName + " phát sau!";
  } else if (isJustAfterTriple) {
    cycleRuleText = "Vừa ra " + cmTripleName(st.lastTripleKind) + " | Sau Rác: " + st.trashHitsSinceShape + " (TB: " + avgStr + ")";
  } else if (trashCountEnough) {
    cycleRuleText = "Đã " + st.trashHitsSinceShape + " lần sau Rác (TB " + avgStr + ") → Chờ 3 Hình!";
  } else {
    cycleRuleText = "Sau Rác: " + st.trashHitsSinceShape + " (TB đảo: " + avgStr + ") | Trước: " + prevLbl;
  }

  var statText = tName + "(1–2v): " + (p3 * 100).toFixed(1) + "% (x" + lift3.toFixed(1) + ") | Lẻ/Đôi: " + Math.round(p12_1 * 100) + "%";

  return {
    status: status,
    triggerSniper: triggerSniper,
    stop12_1shot: stop12,
    warn12_12shot: warn12,
    p3_2shot: p3,
    lift3: lift3,
    p12_1shot: p12_1,
    cmd3Text: cmd3Text,
    cycleRuleText: cycleRuleText,
    cmd12Text: cmd12Text,
    statText: statText
  };
}
)CMJS";

// ======================== HE THONG CHAM AO DU PHONG ========================
@interface CMFakeTouch : NSObject
@property (nonatomic, assign) CGPoint pointInWin;
@property (nonatomic, weak)   UIWindow *targetWin;
@property (nonatomic, weak)   UIView *targetView;
@property (nonatomic, assign) UITouchPhase fakePhase;
@property (nonatomic, assign) NSTimeInterval fakeTime;
@property (nonatomic, assign) NSUInteger fakeTapCount;
@end

@implementation CMFakeTouch
- (CGPoint)locationInView:(UIView *)view {
    if (!view || !self.targetWin) return self.pointInWin;
    return [self.targetWin convertPoint:self.pointInWin toView:view];
}
- (CGPoint)previousLocationInView:(UIView *)view { return [self locationInView:view]; }
- (CGPoint)preciseLocationInView:(UIView *)view { return [self locationInView:view]; }
- (CGPoint)precisePreviousLocationInView:(UIView *)view { return [self locationInView:view]; }
- (UITouchPhase)phase { return self.fakePhase; }
- (NSUInteger)tapCount { return self.fakeTapCount; }
- (NSTimeInterval)timestamp { return self.fakeTime; }
- (UIWindow *)window { return self.targetWin; }
- (UIView *)view { return self.targetView; }
- (UITouchType)type { return UITouchTypeDirect; }
- (CGFloat)force { return 0.0; }
- (CGFloat)maximumPossibleForce { return 0.0; }
- (CGFloat)majorRadius { return 20.0; }
- (CGFloat)majorRadiusTolerance { return 5.0; }
- (CGFloat)altitudeAngle { return M_PI_2; }
- (CGFloat)azimuthAngleInView:(UIView *)view { return 0.0; }
- (CGVector)azimuthUnitVectorInView:(UIView *)view { return CGVectorMake(1.0, 0.0); }
- (NSNumber *)estimationUpdateIndex { return nil; }
- (UITouchProperties)estimatedProperties { return 0; }
- (UITouchProperties)estimatedPropertiesExpectingUpdates { return 0; }
- (NSArray<UIGestureRecognizer *> *)gestureRecognizers { return @[]; }
@end

@interface CMFakeEvent : NSObject
@property (nonatomic, strong) NSSet *fakeTouches;
@property (nonatomic, assign) NSTimeInterval fakeTime;
@end

@implementation CMFakeEvent
- (UIEventType)type { return UIEventTypeTouches; }
- (UIEventSubtype)subtype { return UIEventSubtypeNone; }
- (NSTimeInterval)timestamp { return self.fakeTime; }
- (NSSet *)allTouches { return self.fakeTouches; }
- (NSSet *)touchesForWindow:(UIWindow *)window { return self.fakeTouches; }
- (NSSet *)touchesForView:(UIView *)view { return self.fakeTouches; }
- (NSArray *)coalescedTouchesForTouch:(UITouch *)touch { return touch ? @[touch] : @[]; }
- (NSArray *)predictedTouchesForTouch:(UITouch *)touch { return @[]; }
@end

// ======================== DOC / GHI BO NHO AN TOAN ========================
static ptrdiff_t gStaticFieldsOff = -1;

static bool cm_safe_read(uintptr_t addr, void *out, size_t size) {
    if (addr < 0x100000000ULL || addr > 0x00007FFFFFFFFFFFULL) return false;
    vm_size_t outSize = 0;
    kern_return_t kr = vm_read_overwrite(
        mach_task_self(),
        (vm_address_t)addr,
        (vm_size_t)size,
        (vm_address_t)out,
        &outSize
    );
    return (kr == KERN_SUCCESS && outSize == size);
}

static bool cm_safe_write(uintptr_t addr, const void *inData, size_t size) {
    if (addr < 0x100000000ULL || addr > 0x00007FFFFFFFFFFFULL) return false;
    if (size == 0 || size > 8) return false;
    uint8_t probe[8] = {0};
    if (!cm_safe_read(addr, probe, size)) return false;
    kern_return_t kr = vm_write(
        mach_task_self(),
        (vm_address_t)addr,
        (vm_offset_t)inData,
        (mach_msg_type_number_t)size
    );
    return (kr == KERN_SUCCESS);
}

static uintptr_t cm_get_unity_base() {
    static uintptr_t cachedBase = 0;
    if (cachedBase != 0) return cachedBase;
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework.framework/UnityFramework")) {
            cachedBase = (uintptr_t)_dyld_get_image_header(i);
            return cachedBase;
        }
    }
    return 0;
}

static uintptr_t cm_get_slot_manager_instance(uintptr_t typeInfoRVA) {
    uintptr_t unityBase = cm_get_unity_base();
    if (unityBase == 0) return 0;

    uintptr_t klass = 0;
    if (!cm_safe_read(unityBase + typeInfoRVA, &klass, sizeof(klass)) || klass == 0) {
        return 0;
    }

    if (gStaticFieldsOff < 0) {
        for (ptrdiff_t off = 0x58; off <= 0xB8; off += 8) {
            uintptr_t val = 0;
            if (cm_safe_read(klass + off, &val, sizeof(val)) && val == klass) {
                gStaticFieldsOff = off + 0x40;
                break;
            }
        }
        if (gStaticFieldsOff < 0) gStaticFieldsOff = 0xB8;
    }

    uintptr_t staticFields = 0;
    if (!cm_safe_read(klass + gStaticFieldsOff, &staticFields, sizeof(staticFields)) || staticFields == 0) {
        return 0;
    }

    uintptr_t inst = 0;
    if (!cm_safe_read(staticFields + kStaticOffset_Instance, &inst, sizeof(inst))) {
        return 0;
    }
    return inst;
}

// ======================== TU DONG NHAN DIEN ACC FB / USERID ========================
static NSString* cm_detect_fb_or_userid() {
    // 1. Doc truc tiep FBSDKAccessToken.currentAccessToken.userID
    Class tokCls = NSClassFromString(@"FBSDKAccessToken");
    SEL curTokSel = @selector(currentAccessToken);
    SEL uidSel = @selector(userID);
    if (tokCls && [tokCls respondsToSelector:curTokSel]) {
        id tok = ((id (*)(id, SEL))objc_msgSend)(tokCls, curTokSel);
        if (tok && [tok respondsToSelector:uidSel]) {
            NSString *uid = ((NSString *(*)(id, SEL))objc_msgSend)(tok, uidSel);
            if ([uid isKindOfClass:[NSString class]] && uid.length >= 4) {
                return [NSString stringWithFormat:@"fb_%@", uid];
            }
        }
    }

    // 2. Doc FBSDKProfile.currentProfile.userID (ho tro Limited Login)
    Class profCls = NSClassFromString(@"FBSDKProfile");
    SEL curProfSel = @selector(currentProfile);
    if (profCls && [profCls respondsToSelector:curProfSel]) {
        id prof = ((id (*)(id, SEL))objc_msgSend)(profCls, curProfSel);
        if (prof && [prof respondsToSelector:uidSel]) {
            NSString *uid = ((NSString *(*)(id, SEL))objc_msgSend)(prof, uidSel);
            if ([uid isKindOfClass:[NSString class]] && uid.length >= 4) {
                return [NSString stringWithFormat:@"fb_%@", uid];
            }
        }
    }

    // 3. Doc UserID cua Coin Master trong NSUserDefaults (PlayerPrefs / PrefsWrapper)
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *direct = [ud stringForKey:@"UserID"];
    if (direct.length >= 5 && ![direct isEqualToString:@"0"]) {
        return [NSString stringWithFormat:@"uid_%@", direct];
    }
    NSDictionary *allPrefs = [ud dictionaryRepresentation];
    for (NSString *k in allPrefs) {
        if ([k hasPrefix:@"cm9_"] || [k hasPrefix:@"cm_"]) continue;
        NSString *lk = k.lowercaseString;
        if (([lk hasSuffix:@"userid"] || [lk isEqualToString:@"user_id"]) &&
            [lk rangeOfString:@"prev"].location == NSNotFound &&
            [lk rangeOfString:@"friend"].location == NSNotFound &&
            [lk rangeOfString:@"invit"].location == NSNotFound) {
            id val = allPrefs[k];
            if ([val isKindOfClass:[NSString class]]) {
                NSString *sv = [(NSString *)val stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (sv.length >= 5 && ![sv isEqualToString:@"0"]) {
                    return [NSString stringWithFormat:@"uid_%@", sv];
                }
            }
        }
    }

    // 4. Du phong theo Bundle ID
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier];
    return (bid.length > 0) ? bid : @"guest";
}

// ======================== X-RAY DAO O ========================
struct XRayItemRect {
    int x = 0, y = 0, w = 1, h = 1;
    int orientation = 0;
    int state = 0;
};

struct XRayCellInfo {
    int x = 0, y = 0;
    int state = 0;
};

struct XRayBoardInfo {
    bool valid = false;
    int missionIdx = -1;
    int gridW = 0;
    int gridH = 0;
    uintptr_t modelAddr = 0;
    std::vector<XRayItemRect> items;
    std::vector<XRayCellInfo> cells;
};

static bool cm_read_hidden_items_list(uintptr_t listPtr, std::vector<XRayItemRect> &outItems) {
    if (listPtr < 0x100000000ULL) return false;
    uintptr_t arrPtr = 0;
    int32_t count = 0;
    if (!cm_safe_read(listPtr + 0x10, &arrPtr, 8) || arrPtr < 0x100000000ULL) return false;
    if (!cm_safe_read(listPtr + 0x18, &count, 4) || count <= 0 || count > 64) return false;

    for (int i = 0; i < count; i++) {
        uintptr_t itemObj = 0;
        if (!cm_safe_read(arrPtr + 0x20 + (size_t)i * 8, &itemObj, 8) || itemObj < 0x100000000ULL) continue;
        XRayItemRect rect;
        if (!cm_safe_read(itemObj + kOffset_HItem_SizeX, &rect.w, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_SizeY, &rect.h, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_PosX,  &rect.x, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_PosY,  &rect.y, 4)) continue;
        cm_safe_read(itemObj + kOffset_HItem_Orientation, &rect.orientation, 4);
        cm_safe_read(itemObj + kOffset_HItem_State, &rect.state, 4);
        if (rect.w >= 1 && rect.w <= 12 && rect.h >= 1 && rect.h <= 12 &&
            rect.x >= 0 && rect.x < 16 && rect.y >= 0 && rect.y < 16) {
            outItems.push_back(rect);
        }
    }
    return !outItems.empty();
}

static void cm_read_hidden_cells_list(uintptr_t listPtr, std::vector<XRayCellInfo> &outCells) {
    if (listPtr < 0x100000000ULL) return;
    uintptr_t arrPtr = 0;
    int32_t count = 0;
    if (!cm_safe_read(listPtr + 0x10, &arrPtr, 8) || arrPtr < 0x100000000ULL) return;
    if (!cm_safe_read(listPtr + 0x18, &count, 4) || count <= 0 || count > 160) return;

    for (int i = 0; i < count; i++) {
        uintptr_t elem = arrPtr + 0x20 + (size_t)i * 12;
        int32_t st = 0, cx = 0, cy = 0;
        if (cm_safe_read(elem, &st, 4) && cm_safe_read(elem + 4, &cx, 4) && cm_safe_read(elem + 8, &cy, 4)) {
            if (cx >= 0 && cx < 16 && cy >= 0 && cy < 16) {
                outCells.push_back({cx, cy, st});
            }
        }
    }
}

static bool cm_read_xray_from_model(uintptr_t modelAddr, uintptr_t expectedKlass, XRayBoardInfo &outBoard, bool &outEnded) {
    if (modelAddr < 0x100000000ULL) return false;
    if (expectedKlass != 0) {
        uintptr_t kVal = 0;
        if (!cm_safe_read(modelAddr, &kVal, 8) || kVal != expectedKlass) return false;
    }

    uintptr_t boardDto = 0;
    if (!cm_safe_read(modelAddr + kOffset_HIModel_BoardDto, &boardDto, 8) || boardDto < 0x100000000ULL) return false;

    uintptr_t mission = 0;
    if (!cm_safe_read(boardDto + kOffset_HIBoard_Mission, &mission, 8) || mission < 0x100000000ULL) return false;

    int32_t gw = 0, gh = 0, missionId = -1;
    if (!cm_safe_read(mission + kOffset_HIMission_GridW, &gw, 4)) return false;
    if (!cm_safe_read(mission + kOffset_HIMission_GridH, &gh, 4)) return false;
    if (gw < 2 || gw > 14 || gh < 2 || gh > 14) return false;
    cm_safe_read(mission + kOffset_HIMission_Index, &missionId, 4);

    uintptr_t posList = 0, itemsList = 0, cellsList = 0;
    cm_safe_read(mission + kOffset_HIMission_Positions, &posList, 8);
    cm_safe_read(mission + kOffset_HIMission_Items, &itemsList, 8);
    cm_safe_read(mission + kOffset_HIMission_Cells, &cellsList, 8);

    std::vector<XRayItemRect> items;
    if (!cm_read_hidden_items_list(posList, items)) {
        cm_read_hidden_items_list(itemsList, items);
    }
    if (items.empty()) return false;

    uint8_t ended = 0;
    cm_safe_read(modelAddr + kOffset_HIModel_IsEventEnded, &ended, 1);
    outEnded = (ended != 0);

    outBoard.valid = true;
    outBoard.missionIdx = missionId;
    outBoard.gridW = gw;
    outBoard.gridH = gh;
    outBoard.modelAddr = modelAddr;
    outBoard.items = std::move(items);
    outBoard.cells.clear();
    cm_read_hidden_cells_list(cellsList, outBoard.cells);
    return true;
}

static XRayBoardInfo cm_find_xray_board_safe(uintptr_t cachedModelAddr, uintptr_t hiTypeInfoRVA) {
    XRayBoardInfo best;
    uintptr_t unityBase = cm_get_unity_base();
    if (unityBase == 0) return best;

    uintptr_t targetKlass = 0;
    if (!cm_safe_read(unityBase + hiTypeInfoRVA, &targetKlass, 8) || targetKlass < 0x100000000ULL) {
        return best;
    }

    if (cachedModelAddr != 0) {
        bool ended = false;
        XRayBoardInfo quick;
        if (cm_read_xray_from_model(cachedModelAddr, targetKlass, quick, ended) && !ended) {
            return quick;
        }
    }

    constexpr size_t kChunkSize = 256 * 1024;
    std::vector<uint8_t> buf(kChunkSize);
    uintptr_t bufStart = (uintptr_t)buf.data();
    uintptr_t bufEnd   = bufStart + buf.size();

    vm_address_t scanAddr = 0x100000000ULL;
    size_t totalScanned = 0;
    constexpr size_t kMaxScanBytes = 320ULL * 1024ULL * 1024ULL;
    bool bestEnded = true;

    while (totalScanned < kMaxScanBytes && scanAddr < 0x0000700000000000ULL) {
        vm_size_t areaBytes = 0;
        vm_region_basic_info_data_64_t areaInfo;
        mach_msg_type_number_t infoCount = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t portObj = MACH_PORT_NULL;

        kern_return_t kr = vm_region_64(
            mach_task_self(), &scanAddr, &areaBytes,
            VM_REGION_BASIC_INFO_64, (vm_region_info_t)&areaInfo, &infoCount, &portObj
        );
        if (kr != KERN_SUCCESS || areaBytes == 0) break;

        bool isRW = ((areaInfo.protection & (VM_PROT_READ | VM_PROT_WRITE)) == (VM_PROT_READ | VM_PROT_WRITE));
        bool isExec = ((areaInfo.protection & VM_PROT_EXECUTE) != 0);

        if (isRW && !isExec && areaBytes <= 64ULL * 1024ULL * 1024ULL) {
            for (vm_size_t off = 0; off < areaBytes && totalScanned < kMaxScanBytes; off += kChunkSize) {
                size_t toRead = (size_t)std::min<vm_size_t>(kChunkSize, areaBytes - off);
                vm_size_t gotBytes = 0;
                kern_return_t rkr = vm_read_overwrite(
                    mach_task_self(), scanAddr + off, (vm_size_t)toRead, (vm_address_t)buf.data(), &gotBytes
                );
                if (rkr != KERN_SUCCESS || gotBytes < 16) continue;
                totalScanned += (size_t)gotBytes;

                size_t n64 = (size_t)gotBytes / 8;
                const uint64_t *p64 = (const uint64_t *)buf.data();
                for (size_t i = 0; i + 1 < n64; i++) {
                    if (p64[i] == targetKlass && p64[i + 1] == 0) {
                        uintptr_t cand = (uintptr_t)(scanAddr + off + i * 8);
                        if (cand >= bufStart && cand < bufEnd) continue;

                        XRayBoardInfo curBoard;
                        bool ended = false;
                        if (cm_read_xray_from_model(cand, targetKlass, curBoard, ended)) {
                            if (!best.valid ||
                                (bestEnded && !ended) ||
                                (bestEnded == ended && (curBoard.missionIdx > best.missionIdx ||
                                                       (curBoard.missionIdx == best.missionIdx && curBoard.cells.size() > best.cells.size())))) {
                                best = std::move(curBoard);
                                bestEnded = ended;
                            }
                        }
                    }
                }
            }
        }

        if (scanAddr > UINTPTR_MAX - areaBytes) break;
        scanAddr += areaBytes;
    }

    return best;
}

static NSString* cm_symbol_short_name(int32_t sym, int32_t targetSym) {
    if (sym == targetSym && sym >= 20) return @"SYM";
    switch (sym) {
        case 1:  return @"Xu";
        case 2:  return @"Tui";
        case 3:  return @"Bua";
        case 4:  return @"Heo";
        case 5:  return @"Khien";
        case 6:  return @"Spin";
        case 20: return @"Mys";
        case 30: return @"Acc";
        case 40: return @"Free";
        case 50: return @"Bet";
        default: return [NSString stringWithFormat:@"#%d", sym];
    }
}

// ======================== ONLINE AI ENGINE (HOC TRUC TIEP) ========================
struct OnlineAIModel {
    double w[kFeatDim + 1];
    double baseRate;
    int trainSteps;
    double errEma;
    double baseErrEma;

    OnlineAIModel(double initBase = 0.025) { reset(initBase); }

    void reset(double initBase) {
        for (int i = 0; i <= kFeatDim; i++) w[i] = 0.0;
        baseRate = std::min(0.65, std::max(0.008, initBase));
        w[kFeatDim] = std::log(baseRate / (1.0 - baseRate));
        trainSteps = 0;
        errEma = 0.05;
        baseErrEma = 0.05;
    }

    bool isDrifting() const {
        return (trainSteps >= 50 && errEma > baseErrEma * 1.18);
    }
};

struct PendingSample {
    double x[kFeatDim];
    int age;
};

static double cm_sigmoid(double z) {
    if (z > 8.0) z = 8.0;
    if (z < -8.0) z = -8.0;
    return 1.0 / (1.0 + std::exp(-z));
}

static double cm_ai_predict(const OnlineAIModel &m, const double x[kFeatDim]) {
    double z = m.w[kFeatDim];
    for (int i = 0; i < kFeatDim; i++) z += m.w[i] * x[i];
    return cm_sigmoid(z);
}

static void cm_ai_online_update(OnlineAIModel &m, const double x[kFeatDim], double y, double lr, double l2) {
    double p = cm_ai_predict(m, x);
    double err = y - p;
    double sqErr = err * err;

    if (m.trainSteps == 0) { m.errEma = sqErr; m.baseErrEma = sqErr; }
    else {
        m.errEma = 0.94 * m.errEma + 0.06 * sqErr;
        m.baseErrEma = 0.992 * m.baseErrEma + 0.008 * sqErr;
    }

    bool drift = m.isDrifting();
    double effLr = drift ? (lr * 2.2) : lr;
    double effL2 = drift ? (l2 * 2.0) : l2;

    for (int i = 0; i < kFeatDim; i++) {
        m.w[i] = m.w[i] * (1.0 - effLr * effL2) + effLr * err * x[i];
        if (m.w[i] > 3.5) m.w[i] = 3.5;
        if (m.w[i] < -3.5) m.w[i] = -3.5;
    }
    m.w[kFeatDim] += effLr * err * 0.45;
    if (m.w[kFeatDim] > 3.5) m.w[kFeatDim] = 3.5;
    if (m.w[kFeatDim] < -5.2) m.w[kFeatDim] = -5.2;

    m.baseRate = std::min(0.65, std::max(0.008, 0.996 * m.baseRate + 0.004 * y));
    m.trainSteps += 1;
}

// ======================== GIAO DIEN V9.0 SIEU TOI GIAN + OTA BRAIN ========================
@interface CMCounterHUD : NSObject
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UIButton *miniBubble;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UILabel *tierLabel;
@property (nonatomic, strong) UILabel *spinLabel;
@property (nonatomic, strong) UILabel *ruleLabel;
@property (nonatomic, strong) UILabel *statLabel;
@property (nonatomic, strong) UILabel *cmd12Label;
@property (nonatomic, strong) UILabel *scoreLabel;
@property (nonatomic, strong) UILabel *raLabel;
@property (nonatomic, strong) UILabel *lastReelLabel;

@property (nonatomic, strong) UIButton *autoStopBtn;
@property (nonatomic, strong) UIButton *stopOn3SymBtn;
@property (nonatomic, strong) UIButton *targetModeBtn;
@property (nonatomic, strong) UIButton *xrayBtn;
@property (nonatomic, strong) UIButton *updateBtn;

@property (nonatomic, strong) UIView *xrayPanel;
@property (nonatomic, strong) UILabel *xrayStatusLabel;
@property (nonatomic, strong) UIView *xrayGridView;
@property (nonatomic, assign) BOOL xrayVisible;
@property (nonatomic, assign) BOOL xrayFlipY;
@property (nonatomic, assign) BOOL xraySwapOrient;
@property (nonatomic, assign) BOOL isScanningXRay;
@property (nonatomic, assign) uintptr_t cachedHIModelAddr;

// OTA JavaScriptCore Brain
@property (nonatomic, strong) id<CMJSContextProto> jsCtx;
@property (nonatomic, strong) id<CMJSValueProto> jsEvalFn;
@property (nonatomic, strong) NSString *brainVersion;
@property (nonatomic, strong) NSString *cachedBrainJS;

// Che do dieu khien
@property (nonatomic, assign) int autoStopMode;      // 0=OFF, 1=3S/Target, 2=ALL
@property (nonatomic, assign) BOOL stopAfterTarget;  // Nut rieng: No muc tieu -> Tu dung
@property (nonatomic, assign) int targetMode;        // 0=Sym(auto>=20), 1=Heo(4), 2=Bua(3), 3=H+B(4|3)
@property (nonatomic, assign) int manualAccOverride; // 0=Auto(FB/UID), 1=Acc chinh, 2=Acc phu
@property (nonatomic, assign) BOOL autoStoppedThisBurst;
@property (nonatomic, assign) int ramBrakeHoldTicks;

@property (nonatomic, assign) int32_t idleSpinBtnState;
@property (nonatomic, assign) BOOL hasIdleBtnState;
@property (nonatomic, assign) int32_t liveBtnState;

@property (nonatomic, strong) NSTimer *attachTimer;
@property (nonatomic, strong) dispatch_source_t pollTimer;
@property (nonatomic, assign) BOOL minimized;
@property (nonatomic, assign) BOOL hookedOnce;

@property (nonatomic, assign) int currentSpin;
@property (nonatomic, assign) int raidCount;
@property (nonatomic, assign) int attackCount;
@property (nonatomic, assign) int tripleSpinCount;
@property (nonatomic, assign) int tripleShieldCount;
@property (nonatomic, assign) int partialCountCycle;
@property (nonatomic, assign) int symAfterTripleCycle;
@property (nonatomic, assign) int lastSpinTripleType;
@property (nonatomic, assign) int dryStreak;
@property (nonatomic, assign) int trashStreak;
@property (nonatomic, assign) int spinsSinceTriple;
@property (nonatomic, assign) int lastTripleKind;
@property (nonatomic, assign) int spinsSince12Sym;
@property (nonatomic, assign) int lastHitTrigger;
@property (nonatomic, assign) int consecTripleHits;
@property (nonatomic, assign) int trashHitsSinceShape;
@property (nonatomic, assign) double avgTrashBeforeShape;
@property (nonatomic, assign) int trashRunCount;
@property (nonatomic, assign) double emaCycle;

@property (nonatomic, assign) int sniperState;
@property (nonatomic, assign) int sniperShotNo;
@property (nonatomic, assign) int cooldownLeft;
@property (nonatomic, assign) int stop12Cooldown;

@property (nonatomic, assign) NSTimeInterval lastSpinTimestamp;
@property (nonatomic, assign) int32_t detectedSymId;

@property (nonatomic, assign) uintptr_t lastInstance;
@property (nonatomic, assign) uintptr_t lastResultPtr;
@property (nonatomic, assign) uint64_t pollTickCount;
@property (nonatomic, strong) NSString *accountId;
@property (nonatomic, strong) NSString *accountDisplayName;
@property (nonatomic, strong) NSString *webhookURL;
@property (nonatomic, strong) NSString *lastReelText;
@property (nonatomic, strong) NSMutableArray<NSString *> *currentCycleLogs;
@end

@implementation CMCounterHUD {
    std::recursive_mutex _stateMutex;
    CMRuntimeConfig _cfg;
    std::vector<int> _historyHits;
    std::vector<int> _symGaps;
    std::vector<int> _twoSymWindow;
    std::vector<int> _tripleWindow;
    std::vector<PendingSample> _pending3;
    std::vector<PendingSample> _pending12;
    OnlineAIModel _ai3;
    OnlineAIModel _ai12;
    int _spinsInState[4];
    int _hitsInState[4];
    XRayBoardInfo _xrayBoard;
    NSString *_lastXRaySig;
}

+ (instancetype)shared {
    static CMCounterHUD *s = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        s = [[CMCounterHUD alloc] init];
    });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _ai3.reset(0.025);
        _ai12.reset(0.22);
        _detectedSymId = 30;
        _autoStopMode = 2;
        _stopAfterTarget = YES;
        _targetMode = 0;
        _manualAccOverride = 0;
        _brainVersion = @"9.0";
        _autoStoppedThisBurst = NO;
        _ramBrakeHoldTicks = 0;
        _idleSpinBtnState = 0;
        _hasIdleBtnState = NO;
        _liveBtnState = -1;
        _xrayVisible = NO;
        _xrayFlipY = YES;
        _xraySwapOrient = NO;
        _isScanningXRay = NO;
        _cachedHIModelAddr = 0;
        _lastSpinTripleType = 0;
        _spinsSinceTriple = 999;
        _lastTripleKind = 0;
        _spinsSince12Sym = 999;
        _trashStreak = 0;
        _lastHitTrigger = 0;
        _consecTripleHits = 0;
        _trashHitsSinceShape = 0;
        _avgTrashBeforeShape = 2.5;
        _trashRunCount = 0;
        _emaCycle = 85.0;
        _sniperState = 0;
        _sniperShotNo = 0;
        _cooldownLeft = 0;
        _stop12Cooldown = 0;
        _lastSpinTimestamp = 0;
        for (int i = 0; i < 4; i++) { _spinsInState[i] = 0; _hitsInState[i] = 0; }
        _lastReelText = @"Đang chờ vào máy quay...";
        _currentCycleLogs = [NSMutableArray array];

        [self loadGlobalSettings];
        _accountId = [self resolveCurrentAccountId];
        _accountDisplayName = [self shortAccountLabel:_accountId];
        [self loadBrainScript:(self.cachedBrainJS.length > 50 ? self.cachedBrainJS : @(kEmbeddedBrainJS))];
        [self loadAccountState];
    }
    return self;
}

- (NSString *)targetTag {
    if (self.targetMode == 1) return @"heo";
    if (self.targetMode == 2) return @"bua";
    if (self.targetMode == 3) return @"hb";
    return @"sym";
}

- (NSString *)resolveCurrentAccountId {
    if (self.manualAccOverride == 1) return @"manual_main";
    if (self.manualAccOverride == 2) return @"manual_sub";
    return cm_detect_fb_or_userid();
}

- (NSString *)shortAccountLabel:(NSString *)aid {
    if ([aid isEqualToString:@"manual_main"]) return @"Acc chính";
    if ([aid isEqualToString:@"manual_sub"])  return @"Acc phụ";
    if (aid.length > 10) return [NSString stringWithFormat:@"..%@", [aid substringFromIndex:aid.length - 6]];
    return aid ?: @"Acc";
}

- (NSString *)statePrefix {
    return [NSString stringWithFormat:@"cm9_%@_%@_", self.accountId ?: @"guest", [self targetTag]];
}

- (BOOL)hasValidWebhook {
    return (self.webhookURL && [self.webhookURL hasPrefix:@"https://script.google.com/macros/s/"]);
}

// ======================== NAP & CHAY BRAIN.JS QUA JAVASCRIPTCORE ========================
- (void)loadBrainScript:(NSString *)jsCode {
    if (!jsCode || jsCode.length < 50) return;
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);

    static dispatch_once_t jscOnce;
    dispatch_once(&jscOnce, ^{
        dlopen("/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore", RTLD_NOW);
    });
    Class ctxCls = NSClassFromString(@"JSContext");
    if (!ctxCls) return;

    id<CMJSContextProto> newCtx = (id<CMJSContextProto>)[[ctxCls alloc] init];
    if (!newCtx) return;

    [newCtx evaluateScript:jsCode];
    id<CMJSValueProto> evalFn = [newCtx objectForKeyedSubscript:@"cmEvaluate"];
    if (!evalFn || [evalFn isUndefined] || [evalFn isNull]) return;

    self.jsCtx = newCtx;
    self.jsEvalFn = evalFn;

    id<CMJSValueProto> cfgVal = [newCtx objectForKeyedSubscript:@"CM_CONFIG"];
    if (cfgVal && ![cfgVal isUndefined] && ![cfgVal isNull]) {
        NSDictionary *cfg = [cfgVal toDictionary];
        if ([cfg isKindOfClass:[NSDictionary class]]) {
            if (cfg[@"version"]) self.brainVersion = [NSString stringWithFormat:@"%@", cfg[@"version"]];
            if ([cfg[@"slotMgrTypeInfoRVA"] unsignedLongLongValue] > 0) {
                uintptr_t newRVA = (uintptr_t)[cfg[@"slotMgrTypeInfoRVA"] unsignedLongLongValue];
                if (newRVA != _cfg.slotMgrTypeInfoRVA) {
                    _cfg.slotMgrTypeInfoRVA = newRVA;
                    gStaticFieldsOff = -1;
                }
            }
            if ([cfg[@"hiddenItemsTypeInfoRVA"] unsignedLongLongValue] > 0)
                _cfg.hiddenItemsTypeInfoRVA = (uintptr_t)[cfg[@"hiddenItemsTypeInfoRVA"] unsignedLongLongValue];
            if (cfg[@"offSpinning"])          _cfg.offSpinning = (uintptr_t)[cfg[@"offSpinning"] unsignedLongLongValue];
            if (cfg[@"offSpinBtnState"])      _cfg.offSpinBtnState = (uintptr_t)[cfg[@"offSpinBtnState"] unsignedLongLongValue];
            if (cfg[@"offSlotResult"])        _cfg.offSlotResult = (uintptr_t)[cfg[@"offSlotResult"] unsignedLongLongValue];
            if (cfg[@"offResumeAutoPending"]) _cfg.offResumeAutoPending = (uintptr_t)[cfg[@"offResumeAutoPending"] unsignedLongLongValue];
            if (cfg[@"useRamBrake"] != nil)   _cfg.useRamBrake = [cfg[@"useRamBrake"] boolValue];
            if ([cfg[@"ramHoldTicks3Sym"] intValue] > 0) _cfg.ramHoldTicks3Sym = [cfg[@"ramHoldTicks3Sym"] intValue];
            if ([cfg[@"ramHoldTicksAI"] intValue] > 0)   _cfg.ramHoldTicksAI = [cfg[@"ramHoldTicksAI"] intValue];
            if ([cfg[@"tapXRatio"] doubleValue] > 0.05)  _cfg.tapXRatio = [cfg[@"tapXRatio"] doubleValue];
            if ([cfg[@"tapYRatio"] doubleValue] > 0.05)  _cfg.tapYRatio = [cfg[@"tapYRatio"] doubleValue];
            if (cfg[@"stop12Cooldown"] != nil) _cfg.stop12Cooldown = MAX(0, [cfg[@"stop12Cooldown"] intValue]);
            if ([cfg[@"sniperCooldown"] intValue] >= 1)  _cfg.sniperCooldown = [cfg[@"sniperCooldown"] intValue];
        }
    }
}

- (int)sumVec:(const std::vector<int> &)v last:(int)k {
    int sz = (int)v.size();
    int start = std::max(0, sz - k);
    int s = 0;
    for (int i = start; i < sz; i++) s += v[i];
    return s;
}

- (double)currentAvgGap {
    if (_symGaps.empty()) return 4.4;
    double s = 0.0;
    for (int g : _symGaps) s += g;
    return s / _symGaps.size();
}

- (void)buildFeaturesLockedForSpin:(int)spinVal outVec:(double[kFeatDim])out {
    double denom = std::max(15.0, (self.emaCycle > 10.0 ? self.emaCycle : 85.0));
    double r = std::min(2.5, (double)spinVal / denom);
    double phase = 2.0 * M_PI * ((double)spinVal / denom);
    int prevCycle = _historyHits.empty() ? 0 : _historyHits.back();
    double isAfterTriple = (self.spinsSinceTriple == 1) ? 1.0 : 0.0;
    double isAfterSym    = (self.spinsSince12Sym == 1) ? 1.0 : 0.0;
    double isTrashNow    = (self.trashStreak >= 3) ? 1.0 : 0.0;
    double effAvgTrash   = std::max(1.0, self.avgTrashBeforeShape);
    double trashDueRatio = std::min(2.5, (double)self.trashHitsSinceShape / effAvgTrash);

    out[0]  = r;
    out[1]  = r * r * 0.4;
    out[2]  = std::sin(phase);
    out[3]  = std::cos(phase);
    out[4]  = (prevCycle >= 130) ? 1.0 : ((prevCycle > 0 && prevCycle <= 45) ? -0.5 : 0.0);
    out[5]  = (prevCycle >= 130 && spinVal <= 45) ? 1.0 : 0.0;
    out[6]  = isAfterTriple;
    out[7]  = isAfterSym;
    out[8]  = (self.trashStreak >= 4) ? std::min(2.0, (double)self.trashStreak / 5.0) : 0.0;
    out[9]  = std::min(2.0, (double)[self sumVec:_twoSymWindow last:15] / 2.0);
    out[10] = std::min(2.5, (double)self.dryStreak / std::max(2.5, [self currentAvgGap]));
    out[11] = std::min(2.0, (double)[self sumVec:_tripleWindow last:10] / 2.0);
    out[12] = (isAfterTriple > 0.5 && self.lastHitTrigger == 1) ? 1.0 : 0.0;
    out[13] = (isTrashNow > 0.5 && self.lastHitTrigger == 1) ? 1.0 : 0.0;
    out[14] = (isAfterTriple > 0.5 && self.lastHitTrigger == 3) ? 1.0 : 0.0;
    out[15] = std::min(2.0, (double)self.consecTripleHits) * (isTrashNow > 0.5 ? 1.0 : -0.5);
    out[16] = trashDueRatio;
    out[17] = (isAfterTriple > 0.5 && trashDueRatio >= 0.85) ? 1.0 : 0.0;
}

- (NSArray<NSNumber *> *)arrayFromWeights:(const double[kFeatDim + 1])w {
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:kFeatDim + 1];
    for (int i = 0; i <= kFeatDim; i++) [arr addObject:@(w[i])];
    return arr;
}

- (void)loadWeights:(double[kFeatDim + 1])dst fromArray:(NSArray *)arr {
    if (![arr isKindOfClass:[NSArray class]] || arr.count != (kFeatDim + 1)) return;
    for (int i = 0; i <= kFeatDim; i++) {
        double v = [arr[i] doubleValue];
        if (std::isfinite(v)) dst[i] = v;
    }
}

- (NSDictionary *)evaluateBrainLockedForSpin:(int)spinVal {
    if (!self.jsEvalFn) {
        [self loadBrainScript:@(kEmbeddedBrainJS)];
    }
    if (!self.jsEvalFn) return @{};

    int prevCycle = _historyHits.empty() ? 0 : _historyHits.back();
    NSDictionary *st = @{
        @"spinNo": @(std::max(1, spinVal)),
        @"targetMode": @(self.targetMode),
        @"emaCycle": @(self.emaCycle > 10.0 ? self.emaCycle : 85.0),
        @"prevCycle": @(prevCycle),
        @"spinsSinceTriple": @(self.spinsSinceTriple),
        @"lastTripleKind": @(self.lastTripleKind),
        @"spinsSince12Sym": @(self.spinsSince12Sym),
        @"trashStreak": @(self.trashStreak),
        @"twoSym15": @([self sumVec:_twoSymWindow last:15]),
        @"dryStreak": @(self.dryStreak),
        @"avgGap": @([self currentAvgGap]),
        @"triples10": @([self sumVec:_tripleWindow last:10]),
        @"lastHitTrigger": @(self.lastHitTrigger),
        @"consecTripleHits": @(self.consecTripleHits),
        @"trashHitsSinceShape": @(self.trashHitsSinceShape),
        @"avgTrashBeforeShape": @(std::max(1.0, self.avgTrashBeforeShape)),
        @"trashRunCount": @(self.trashRunCount),
        @"sniperState": @(self.sniperState),
        @"sniperShotNo": @(self.sniperShotNo),
        @"cooldownLeft": @(self.cooldownLeft),
        @"ai3W": [self arrayFromWeights:_ai3.w],
        @"ai3Base": @(_ai3.baseRate),
        @"ai3Steps": @(_ai3.trainSteps),
        @"ai12W": [self arrayFromWeights:_ai12.w],
        @"ai12Base": @(_ai12.baseRate),
        @"ai12Steps": @(_ai12.trainSteps)
    };

    id<CMJSValueProto> outVal = [self.jsEvalFn callWithArguments:@[st]];
    if (!outVal || [outVal isUndefined] || [outVal isNull]) return @{};
    NSDictionary *res = [outVal toDictionary];
    return [res isKindOfClass:[NSDictionary class]] ? res : @{};
}

// ======================== LUU / TAI TRANG THAI TACH RIENG TUNG ACC ========================
- (void)loadGlobalSettings {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:@"cm9_autostop_mode"]) _autoStopMode = (int)[ud integerForKey:@"cm9_autostop_mode"];
    if ([ud objectForKey:@"cm9_stop_after_target"]) _stopAfterTarget = [ud boolForKey:@"cm9_stop_after_target"];
    _targetMode = (int)[ud integerForKey:@"cm9_target_mode"];
    _manualAccOverride = (int)[ud integerForKey:@"cm9_manual_acc"];
    _cachedBrainJS = [ud stringForKey:@"cm9_cached_brain_js"];

    NSString *savedUrl = [ud stringForKey:@"cm_webhook_url"];
    if (savedUrl && [savedUrl hasPrefix:@"https://script.google.com/macros/s/"]) _webhookURL = savedUrl;
    else if ([kDefaultWebhookURL hasPrefix:@"https://script.google.com/macros/s/"]) _webhookURL = kDefaultWebhookURL;
    else _webhookURL = @"";
}

- (void)saveGlobalSettings {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:_autoStopMode forKey:@"cm9_autostop_mode"];
    [ud setBool:_stopAfterTarget forKey:@"cm9_stop_after_target"];
    [ud setInteger:_targetMode forKey:@"cm9_target_mode"];
    [ud setInteger:_manualAccOverride forKey:@"cm9_manual_acc"];
    if (_cachedBrainJS.length > 50) [ud setObject:_cachedBrainJS forKey:@"cm9_cached_brain_js"];
    if (_webhookURL) [ud setObject:_webhookURL forKey:@"cm_webhook_url"];
    [ud synchronize];
}

- (void)loadAccountState {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *p = [self statePrefix];

    _currentSpin         = (int)[ud integerForKey:[p stringByAppendingString:@"cur_spin"]];
    _raidCount           = (int)[ud integerForKey:[p stringByAppendingString:@"raid_cnt"]];
    _attackCount         = (int)[ud integerForKey:[p stringByAppendingString:@"atk_cnt"]];
    _tripleSpinCount     = (int)[ud integerForKey:[p stringByAppendingString:@"tspin_cnt"]];
    _tripleShieldCount   = (int)[ud integerForKey:[p stringByAppendingString:@"tshield_cnt"]];
    _partialCountCycle   = (int)[ud integerForKey:[p stringByAppendingString:@"part_cyc"]];
    _symAfterTripleCycle = (int)[ud integerForKey:[p stringByAppendingString:@"after3_cyc"]];
    _dryStreak           = (int)[ud integerForKey:[p stringByAppendingString:@"dry_cnt"]];
    _trashStreak         = (int)[ud integerForKey:[p stringByAppendingString:@"trash_cnt"]];
    _lastHitTrigger      = (int)[ud integerForKey:[p stringByAppendingString:@"last_trig"]];
    _consecTripleHits    = (int)[ud integerForKey:[p stringByAppendingString:@"consec_tri"]];
    _trashHitsSinceShape = (int)[ud integerForKey:[p stringByAppendingString:@"tr_since"]];
    _trashRunCount       = (int)[ud integerForKey:[p stringByAppendingString:@"tr_runcnt"]];

    double savedAvgTr = [ud doubleForKey:[p stringByAppendingString:@"avg_tr"]];
    _avgTrashBeforeShape = (savedAvgTr >= 1.0) ? savedAvgTr : 2.5;

    double savedEma = [ud doubleForKey:[p stringByAppendingString:@"ema_cyc"]];
    _emaCycle = (savedEma > 10.0) ? savedEma : (self.targetMode == 0 ? 85.0 : 28.0);

    NSInteger sTr = [ud integerForKey:[p stringByAppendingString:@"since_tri"]];
    _spinsSinceTriple = (sTr > 0) ? (int)sTr : 999;
    _lastTripleKind   = (int)[ud integerForKey:[p stringByAppendingString:@"last_tri_k"]];
    NSInteger s12 = [ud integerForKey:[p stringByAppendingString:@"since_12"]];
    _spinsSince12Sym  = (s12 > 0) ? (int)s12 : 999;

    NSInteger detSym = [ud integerForKey:[p stringByAppendingString:@"det_sym"]];
    _detectedSymId = (detSym >= 20) ? (int32_t)detSym : 30;

    NSString *disp = [ud stringForKey:[p stringByAppendingString:@"disp_name"]];
    _accountDisplayName = (disp.length > 0) ? disp : [self shortAccountLabel:self.accountId];

    _historyHits.clear();
    for (NSNumber *num in [ud arrayForKey:[p stringByAppendingString:@"hist"]]) _historyHits.push_back(num.intValue);

    _symGaps.clear();
    for (NSNumber *num in [ud arrayForKey:[p stringByAppendingString:@"gaps"]]) _symGaps.push_back(num.intValue);

    for (int i = 0; i < 4; i++) { _spinsInState[i] = 0; _hitsInState[i] = 0; }
    NSArray<NSNumber *> *spArr = [ud arrayForKey:[p stringByAppendingString:@"bt_sp"]];
    if (spArr.count == 4) for (int i = 0; i < 4; i++) _spinsInState[i] = spArr[i].intValue;
    NSArray<NSNumber *> *htArr = [ud arrayForKey:[p stringByAppendingString:@"bt_ht"]];
    if (htArr.count == 4) for (int i = 0; i < 4; i++) _hitsInState[i] = htArr[i].intValue;

    _ai3.reset(0.025);
    _ai12.reset(0.22);
    [self loadWeights:_ai3.w  fromArray:[ud arrayForKey:[p stringByAppendingString:@"w3"]]];
    [self loadWeights:_ai12.w fromArray:[ud arrayForKey:[p stringByAppendingString:@"w12"]]];
    double b3 = [ud doubleForKey:[p stringByAppendingString:@"b3"]];
    if (b3 > 0.005 && b3 < 0.8) _ai3.baseRate = b3;
    double b12 = [ud doubleForKey:[p stringByAppendingString:@"b12"]];
    if (b12 > 0.01 && b12 < 0.8) _ai12.baseRate = b12;
    _ai3.trainSteps  = (int)[ud integerForKey:[p stringByAppendingString:@"st3"]];
    _ai12.trainSteps = (int)[ud integerForKey:[p stringByAppendingString:@"st12"]];

    _sniperState = 0; _sniperShotNo = 0; _cooldownLeft = 0; _stop12Cooldown = 0;
    _autoStoppedThisBurst = NO;
    _twoSymWindow.clear(); _tripleWindow.clear(); _pending3.clear(); _pending12.clear();
    [_currentCycleLogs removeAllObjects];
}

- (void)saveAccountState {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *p = [self statePrefix];

    [ud setInteger:_currentSpin forKey:[p stringByAppendingString:@"cur_spin"]];
    [ud setInteger:_raidCount forKey:[p stringByAppendingString:@"raid_cnt"]];
    [ud setInteger:_attackCount forKey:[p stringByAppendingString:@"atk_cnt"]];
    [ud setInteger:_tripleSpinCount forKey:[p stringByAppendingString:@"tspin_cnt"]];
    [ud setInteger:_tripleShieldCount forKey:[p stringByAppendingString:@"tshield_cnt"]];
    [ud setInteger:_partialCountCycle forKey:[p stringByAppendingString:@"part_cyc"]];
    [ud setInteger:_symAfterTripleCycle forKey:[p stringByAppendingString:@"after3_cyc"]];
    [ud setInteger:_dryStreak forKey:[p stringByAppendingString:@"dry_cnt"]];
    [ud setInteger:_trashStreak forKey:[p stringByAppendingString:@"trash_cnt"]];
    [ud setInteger:_lastHitTrigger forKey:[p stringByAppendingString:@"last_trig"]];
    [ud setInteger:_consecTripleHits forKey:[p stringByAppendingString:@"consec_tri"]];
    [ud setInteger:_trashHitsSinceShape forKey:[p stringByAppendingString:@"tr_since"]];
    [ud setInteger:_trashRunCount forKey:[p stringByAppendingString:@"tr_runcnt"]];
    [ud setDouble:_avgTrashBeforeShape forKey:[p stringByAppendingString:@"avg_tr"]];
    [ud setDouble:_emaCycle forKey:[p stringByAppendingString:@"ema_cyc"]];
    [ud setInteger:_spinsSinceTriple forKey:[p stringByAppendingString:@"since_tri"]];
    [ud setInteger:_lastTripleKind forKey:[p stringByAppendingString:@"last_tri_k"]];
    [ud setInteger:_spinsSince12Sym forKey:[p stringByAppendingString:@"since_12"]];
    [ud setInteger:_detectedSymId forKey:[p stringByAppendingString:@"det_sym"]];
    if (_accountDisplayName) [ud setObject:_accountDisplayName forKey:[p stringByAppendingString:@"disp_name"]];

    NSMutableArray *hist = [NSMutableArray arrayWithCapacity:_historyHits.size()];
    for (int v : _historyHits) [hist addObject:@(v)];
    [ud setObject:hist forKey:[p stringByAppendingString:@"hist"]];

    NSMutableArray *gaps = [NSMutableArray arrayWithCapacity:_symGaps.size()];
    for (int v : _symGaps) [gaps addObject:@(v)];
    [ud setObject:gaps forKey:[p stringByAppendingString:@"gaps"]];

    [ud setObject:@[@(_spinsInState[0]), @(_spinsInState[1]), @(_spinsInState[2]), @(_spinsInState[3])] forKey:[p stringByAppendingString:@"bt_sp"]];
    [ud setObject:@[@(_hitsInState[0]),  @(_hitsInState[1]),  @(_hitsInState[2]),  @(_hitsInState[3])]  forKey:[p stringByAppendingString:@"bt_ht"]];

    [ud setObject:[self arrayFromWeights:_ai3.w]  forKey:[p stringByAppendingString:@"w3"]];
    [ud setObject:[self arrayFromWeights:_ai12.w] forKey:[p stringByAppendingString:@"w12"]];
    [ud setDouble:_ai3.baseRate  forKey:[p stringByAppendingString:@"b3"]];
    [ud setDouble:_ai12.baseRate forKey:[p stringByAppendingString:@"b12"]];
    [ud setInteger:_ai3.trainSteps  forKey:[p stringByAppendingString:@"st3"]];
    [ud setInteger:_ai12.trainSteps forKey:[p stringByAppendingString:@"st12"]];
    [ud synchronize];
}

// ======================== PHANH RAM < 2ms + DU PHONG CHAM AO ========================
- (BOOL)ramBrakeAutoSpin:(uintptr_t)inst {
    if (inst == 0) return NO;
    int32_t curSt = -1;
    if (!cm_safe_read(inst + _cfg.offSpinBtnState, &curSt, sizeof(curSt))) return NO;
    int32_t targetIdle = self.hasIdleBtnState ? self.idleSpinBtnState : 0;
    BOOL wrote = NO;
    if (curSt >= 0 && curSt <= 5 && curSt != targetIdle) {
        if (cm_safe_write(inst + _cfg.offSpinBtnState, &targetIdle, sizeof(targetIdle))) wrote = YES;
    }
    uint8_t pend = 0;
    if (cm_safe_read(inst + _cfg.offResumeAutoPending, &pend, 1) && pend != 0) {
        uint8_t zero = 0;
        if (cm_safe_write(inst + _cfg.offResumeAutoPending, &zero, 1)) wrote = YES;
    }
    return wrote;
}

- (UIView *)findUnityViewIn:(UIView *)root {
    if (!root) return nil;
    if (root == self.panelView || root == self.miniBubble || root == self.xrayPanel) return nil;
    NSString *cls = NSStringFromClass([root class]);
    if ([cls rangeOfString:@"UnityView"].location != NSNotFound ||
        [cls rangeOfString:@"UnityDefaultView"].location != NSNotFound ||
        [cls rangeOfString:@"MTKView"].location != NSNotFound) {
        return root;
    }
    for (UIView *sub in root.subviews) {
        UIView *found = [self findUnityViewIn:sub];
        if (found) return found;
    }
    return nil;
}

- (void)fireVirtualTapFallback {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [self activeWindow];
        if (!win) return;
        CGPoint pt = CGPointMake(win.bounds.size.width * self->_cfg.tapXRatio, win.bounds.size.height * self->_cfg.tapYRatio);
        UIView *unityView = [self findUnityViewIn:win];
        if (!unityView) return;

        NSTimeInterval now = [[NSProcessInfo processInfo] systemUptime];
        CMFakeTouch *touch = [[CMFakeTouch alloc] init];
        touch.pointInWin = pt; touch.targetWin = win; touch.targetView = unityView;
        touch.fakePhase = UITouchPhaseBegan; touch.fakeTime = now; touch.fakeTapCount = 1;
        NSSet *tSet = [NSSet setWithObject:touch];
        CMFakeEvent *ev = [[CMFakeEvent alloc] init];
        ev.fakeTouches = tSet; ev.fakeTime = now;
        [unityView touchesBegan:tSet withEvent:(UIEvent *)ev];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.035 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSTimeInterval tEnd = [[NSProcessInfo processInfo] systemUptime];
            touch.fakePhase = UITouchPhaseEnded; touch.fakeTime = tEnd; ev.fakeTime = tEnd;
            [unityView touchesEnded:tSet withEvent:(UIEvent *)ev];
        });
    });
}

// ======================== KEO NAO AI + TU UPDATE BRAIN.JS TU SHEETS ========================
- (void)pullFromSheetsForce:(BOOL)force {
    if (![self hasValidWebhook]) return;
    NSString *reqAcc = [self.accountId copy];
    NSString *reqTarget = [self targetTag];
    NSString *encAcc = [reqAcc stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *fullUrl = [NSString stringWithFormat:@"%@?account=%@&target=%@", self.webhookURL, encAcc ?: @"", reqTarget];
    NSURL *url = [NSURL URLWithString:fullUrl];
    if (!url) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 25.0;

    __weak CMCounterHUD *weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *netErr) {
        if (netErr || !data) return;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![obj isKindOfClass:[NSDictionary class]]) return;
        NSDictionary *dict = (NSDictionary *)obj;
        if (![dict[@"ok"] boolValue]) return;

        NSArray *histArr = [dict[@"history"] isKindOfClass:[NSArray class]] ? dict[@"history"] : nil;
        NSArray *hitsArr = [dict[@"hits"] isKindOfClass:[NSArray class]] ? dict[@"hits"] : nil;
        NSArray *spinsArr = [dict[@"spins"] isKindOfClass:[NSArray class]] ? dict[@"spins"] : nil;
        NSDictionary *aiDict = [dict[@"ai"] isKindOfClass:[NSDictionary class]] ? dict[@"ai"] : nil;
        NSString *tabName = [dict[@"tab_name"] isKindOfClass:[NSString class]] ? dict[@"tab_name"] : nil;
        NSString *remoteBrain = [dict[@"brain_js"] isKindOfClass:[NSString class]] ? dict[@"brain_js"] : nil;
        double avgGap = [dict[@"avg_gap"] doubleValue];

        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;

            BOOL brainUpdated = NO;
            if (remoteBrain.length > 50 && ![remoteBrain isEqualToString:strongSelf.cachedBrainJS]) {
                strongSelf.cachedBrainJS = remoteBrain;
                [strongSelf loadBrainScript:remoteBrain];
                [strongSelf saveGlobalSettings];
                brainUpdated = YES;
            } else if (force && remoteBrain.length > 50) {
                [strongSelf loadBrainScript:remoteBrain];
            }

            if (![strongSelf.accountId isEqualToString:reqAcc] || ![[strongSelf targetTag] isEqualToString:reqTarget]) {
                [strongSelf refreshUI];
                return;
            }

            BOOL updated = NO;
            {
                std::lock_guard<std::recursive_mutex> lk(strongSelf->_stateMutex);
                if (tabName.length > 0) strongSelf.accountDisplayName = tabName;

                size_t cloudCount = histArr ? histArr.count : 0;
                if (cloudCount > 0 && (force || cloudCount > strongSelf->_historyHits.size())) {
                    strongSelf->_historyHits.clear();
                    for (NSNumber *num in histArr) if (num.intValue > 0) strongSelf->_historyHits.push_back(num.intValue);
                    if (hitsArr.count == 4)  for (int i = 0; i < 4; i++) strongSelf->_hitsInState[i] = [hitsArr[i] intValue];
                    if (spinsArr.count == 4) for (int i = 0; i < 4; i++) strongSelf->_spinsInState[i] = [spinsArr[i] intValue];
                    if (strongSelf->_symGaps.empty() && avgGap > 0.0) strongSelf->_symGaps.push_back((int)std::round(avgGap));
                    updated = YES;
                }

                if (aiDict) {
                    int cloudSamples = [aiDict[@"samples"] intValue];
                    if (cloudSamples >= 30 && (force || cloudSamples > strongSelf->_ai3.trainSteps)) {
                        [strongSelf loadWeights:strongSelf->_ai3.w  fromArray:aiDict[@"w3"]];
                        [strongSelf loadWeights:strongSelf->_ai12.w fromArray:aiDict[@"w12"]];
                        double b3 = [aiDict[@"base3"] doubleValue];
                        double b12 = [aiDict[@"base12"] doubleValue];
                        if (b3 > 0.005 && b3 < 0.8) strongSelf->_ai3.baseRate = b3;
                        if (b12 > 0.01 && b12 < 0.8) strongSelf->_ai12.baseRate = b12;
                        strongSelf->_ai3.trainSteps = cloudSamples;
                        strongSelf->_ai12.trainSteps = cloudSamples;
                        strongSelf->_ai3.errEma = strongSelf->_ai3.baseErrEma = 0.04;

                        double cEma = [aiDict[@"ema_cycle"] doubleValue];
                        if (cEma > 10.0) strongSelf.emaCycle = cEma;
                        strongSelf.lastHitTrigger = [aiDict[@"last_trigger"] intValue];
                        strongSelf.consecTripleHits = [aiDict[@"consec_triple"] intValue];
                        strongSelf.trashHitsSinceShape = [aiDict[@"trash_since_shape"] intValue];
                        double avgTr = [aiDict[@"avg_trash_before_shape"] doubleValue];
                        if (avgTr >= 1.0) strongSelf.avgTrashBeforeShape = avgTr;
                        strongSelf.trashRunCount = [aiDict[@"trash_run_cnt"] intValue];
                        updated = YES;
                    }
                }
            }

            if (brainUpdated) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"✨ Đã tự Update Brain v%@ + %d mẫu!",
                                           strongSelf.brainVersion, strongSelf->_ai3.trainSteps];
                [strongSelf saveAccountState];
            } else if (updated || force) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"Sync [%@]: %zu CK • %d mẫu (B:%@)",
                                           strongSelf.accountDisplayName, strongSelf->_historyHits.size(),
                                           strongSelf->_ai3.trainSteps, strongSelf.brainVersion];
                [strongSelf saveAccountState];
            }
            [strongSelf refreshUI];
        });
    }];
    [task resume];
}

- (NSString *)buildSummaryText {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    int totSpins = _spinsInState[0] + _spinsInState[1] + _spinsInState[2] + _spinsInState[3];
    int totHits  = _hitsInState[0] + _hitsInState[1] + _hitsInState[2] + _hitsInState[3];
    int redSpins = _spinsInState[2];
    int redHits  = _hitsInState[2];
    double allRate = (totSpins > 0) ? (100.0 * totHits / totSpins) : 0.0;
    double redRate = (redSpins > 0) ? (100.0 * redHits / redSpins) : 0.0;
    double lift    = (allRate > 1e-6) ? (redRate / allRate) : 0.0;

    return [NSString stringWithFormat:
            @"[v9.0 B:%@] X:%d/%d V:%d/%d Do:%d/%d T:%d/%d | Lift %.2fx | Rac->Hinh TB:%.1f | Mau:%d",
            self.brainVersion,
            _hitsInState[0], _spinsInState[0], _hitsInState[1], _spinsInState[1],
            _hitsInState[2], _spinsInState[2], _hitsInState[3], _spinsInState[3],
            lift, self.avgTrashBeforeShape, _ai3.trainSteps];
}

- (void)pushPayloadToGoogleDocs:(NSDictionary *)payload statusPrefix:(NSString *)prefix {
    if (![self hasValidWebhook]) return;
    NSURL *url = [NSURL URLWithString:self.webhookURL];
    if (!url) return;

    NSError *jsonErr = nil;
    NSData *bodyData = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&jsonErr];
    if (jsonErr || !bodyData) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 15.0;
    [req setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = bodyData;

    __weak CMCounterHUD *weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *netErr) {
        NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;
        BOOL ok = (!netErr && (!http || (http.statusCode >= 200 && http.statusCode < 400)));
        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.lastReelText = ok
                ? [NSString stringWithFormat:@"%@ -> Đã lưu Sheets!", prefix]
                : [NSString stringWithFormat:@"%@ (Lỗi mạng Sheets)", prefix];
            [strongSelf refreshUI];
        });
    }];
    [task resume];
}

// ======================== GIAO DIEN SIEU TOI GIAN (6 NUT GON) ========================
- (UIWindow *)activeWindow {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) if (w.isKeyWindow && !w.hidden) return w;
                if (ws.windows.firstObject) return ws.windows.firstObject;
            }
        }
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (UIButton *)makeBtn:(NSString *)title frame:(CGRect)f bg:(UIColor *)bg fg:(UIColor *)fg sel:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = f;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:fg forState:UIControlStateNormal];
    b.backgroundColor = bg;
    b.titleLabel.font = [UIFont boldSystemFontOfSize:10.2];
    b.layer.cornerRadius = 6;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)setupUI {
    if (self.panelView) return;

    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(14, 54, 278, 256)];
    panel.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.5;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    panel.clipsToBounds = YES;
    [panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    [panel addSubview:[self makeBtn:@"—" frame:CGRectMake(240, 5, 32, 24)
                                 bg:[UIColor colorWithWhite:1.0 alpha:0.20]
                                 fg:UIColor.whiteColor sel:@selector(onMinimize)]];

    self.badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 228, 19)];
    self.badgeLabel.font = [UIFont boldSystemFontOfSize:11];
    self.badgeLabel.textAlignment = NSTextAlignmentCenter;
    self.badgeLabel.adjustsFontSizeToFitWidth = YES;
    self.badgeLabel.minimumScaleFactor = 0.72;
    [panel addSubview:self.badgeLabel];

    // Cham vao dong nay neu can ep doi tay Auto(FB) / Acc chinh / Acc phu
    self.tierLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 25, 228, 15)];
    self.tierLabel.font = [UIFont boldSystemFontOfSize:9.5];
    self.tierLabel.textAlignment = NSTextAlignmentCenter;
    self.tierLabel.userInteractionEnabled = YES;
    [self.tierLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTapAccountHeader)]];
    [panel addSubview:self.tierLabel];

    self.spinLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 40, 262, 34)];
    self.spinLabel.font = [UIFont monospacedDigitSystemFontOfSize:32 weight:UIFontWeightHeavy];
    self.spinLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.spinLabel];

    self.ruleLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 75, 262, 15)];
    self.ruleLabel.font = [UIFont boldSystemFontOfSize:9.8];
    self.ruleLabel.textAlignment = NSTextAlignmentCenter;
    self.ruleLabel.textColor = [UIColor colorWithRed:0.55 green:0.96 blue:0.86 alpha:1.0];
    self.ruleLabel.adjustsFontSizeToFitWidth = YES;
    self.ruleLabel.minimumScaleFactor = 0.75;
    [panel addSubview:self.ruleLabel];

    self.statLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 92, 262, 14)];
    self.statLabel.font = [UIFont systemFontOfSize:9.8];
    self.statLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.statLabel];

    self.cmd12Label = [[UILabel alloc] initWithFrame:CGRectMake(8, 109, 262, 22)];
    self.cmd12Label.font = [UIFont boldSystemFontOfSize:10];
    self.cmd12Label.textAlignment = NSTextAlignmentCenter;
    self.cmd12Label.layer.cornerRadius = 6;
    self.cmd12Label.clipsToBounds = YES;
    self.cmd12Label.adjustsFontSizeToFitWidth = YES;
    self.cmd12Label.minimumScaleFactor = 0.74;
    [panel addSubview:self.cmd12Label];

    self.scoreLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 134, 262, 14)];
    self.scoreLabel.font = [UIFont systemFontOfSize:10];
    self.scoreLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.scoreLabel];

    self.raLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 150, 258, 14)];
    self.raLabel.font = [UIFont boldSystemFontOfSize:10];
    [panel addSubview:self.raLabel];

    self.lastReelLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 166, 258, 14)];
    self.lastReelLabel.font = [UIFont monospacedSystemFontOfSize:9.8 weight:UIFontWeightMedium];
    self.lastReelLabel.textColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
    [panel addSubview:self.lastReelLabel];

    // Hang 1: Stop AI | No->Dung (nut rieng) | Muc tieu (Sym/Heo/Bua/H+B)
    self.autoStopBtn = [self makeBtn:@"Stop:ALL" frame:CGRectMake(8, 186, 80, 27)
                                  bg:[UIColor colorWithRed:0.95 green:0.30 blue:0.35 alpha:0.80]
                                  fg:UIColor.whiteColor sel:@selector(onCycleAutoStopMode)];
    [panel addSubview:self.autoStopBtn];

    self.stopOn3SymBtn = [self makeBtn:@"Nổ→Dừng:ON" frame:CGRectMake(92, 186, 100, 27)
                                    bg:[UIColor colorWithRed:0.92 green:0.26 blue:0.46 alpha:0.85]
                                    fg:UIColor.whiteColor sel:@selector(onToggleStopAfterTarget)];
    [panel addSubview:self.stopOn3SymBtn];

    self.targetModeBtn = [self makeBtn:@"Ăn:Sym" frame:CGRectMake(196, 186, 74, 27)
                                    bg:[UIColor colorWithRed:0.32 green:0.58 blue:0.95 alpha:0.75]
                                    fg:UIColor.whiteColor sel:@selector(onCycleTargetMode)];
    [panel addSubview:self.targetModeBtn];

    // Hang 2: X-Ray | Ve 0 | Update (Keo Brain.js + Sync Sheets)
    UIColor *darkBtn = [UIColor colorWithWhite:1.0 alpha:0.15];
    self.xrayBtn = [self makeBtn:@"X-Ray" frame:CGRectMake(8, 219, 80, 27)
                              bg:[UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.45]
                              fg:UIColor.whiteColor sel:@selector(onToggleXRay)];
    [panel addSubview:self.xrayBtn];

    [panel addSubview:[self makeBtn:@"Về 0" frame:CGRectMake(92, 219, 76, 27)
                                 bg:darkBtn fg:UIColor.whiteColor sel:@selector(onReset0)]];

    self.updateBtn = [self makeBtn:@"↻ Update" frame:CGRectMake(172, 219, 98, 27)
                                bg:[UIColor colorWithRed:0.22 green:0.72 blue:0.48 alpha:0.75]
                                fg:UIColor.whiteColor sel:@selector(onTapUpdateBtn)];
    [panel addSubview:self.updateBtn];

    self.panelView = panel;

    UIButton *bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    bubble.frame = CGRectMake(14, 54, 54, 54);
    bubble.layer.cornerRadius = 27;
    bubble.layer.borderWidth = 2.0;
    bubble.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
    bubble.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightHeavy];
    [bubble setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [bubble addTarget:self action:@selector(onExpand) forControlEvents:UIControlEventTouchUpInside];
    [bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];
    bubble.hidden = YES;
    self.miniBubble = bubble;

    UIView *xp = [[UIView alloc] initWithFrame:CGRectMake(298, 54, 214, 248)];
    xp.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.15 alpha:0.93];
    xp.layer.cornerRadius = 14;
    xp.layer.borderWidth = 1.5;
    xp.layer.borderColor = [UIColor colorWithRed:0.98 green:0.70 blue:0.25 alpha:0.70].CGColor;
    xp.clipsToBounds = YES;
    xp.hidden = YES;
    [xp addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    UILabel *xTitle = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 84, 20)];
    xTitle.text = @"X-RAY ĐÀO Ô";
    xTitle.font = [UIFont boldSystemFontOfSize:11];
    xTitle.textColor = [UIColor colorWithRed:1.0 green:0.80 blue:0.35 alpha:1.0];
    [xp addSubview:xTitle];

    [xp addSubview:[self makeBtn:@"Quét" frame:CGRectMake(94, 6, 36, 20)
                              bg:[UIColor colorWithRed:0.25 green:0.65 blue:0.95 alpha:0.65]
                              fg:UIColor.whiteColor sel:@selector(onXRayForceScan)]];
    [xp addSubview:[self makeBtn:@"↕" frame:CGRectMake(133, 6, 23, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onXRayFlip)]];
    [xp addSubview:[self makeBtn:@"↻" frame:CGRectMake(159, 6, 23, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onXRayRotate)]];
    [xp addSubview:[self makeBtn:@"✕" frame:CGRectMake(185, 6, 23, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onToggleXRay)]];

    self.xrayStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 29, 198, 16)];
    self.xrayStatusLabel.font = [UIFont systemFontOfSize:10];
    self.xrayStatusLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    self.xrayStatusLabel.textAlignment = NSTextAlignmentCenter;
    self.xrayStatusLabel.text = @"Bấm Quét khi vào màn Đào Ô";
    [xp addSubview:self.xrayStatusLabel];

    self.xrayGridView = [[UIView alloc] initWithFrame:CGRectMake(15, 50, 184, 184)];
    self.xrayGridView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    self.xrayGridView.layer.cornerRadius = 8;
    [xp addSubview:self.xrayGridView];

    self.xrayPanel = xp;
    [self refreshUI];
}

- (void)checkAccountSwitch {
    NSString *detected = [self resolveCurrentAccountId];
    if (detected.length == 0 || [detected isEqualToString:self.accountId]) return;

    [self saveAccountState];
    self.accountId = detected;
    self.accountDisplayName = [self shortAccountLabel:detected];
    [self loadAccountState];
    self.lastReelText = [NSString stringWithFormat:@"Đổi acc → %@ (đang tải Sheets...)", self.accountDisplayName];
    [self refreshUI];
    if ([self hasValidWebhook]) {
        [self pullFromSheetsForce:YES];
    }
}

- (void)ensureAttached {
    UIWindow *win = [self activeWindow];
    if (!win) return;
    if (!self.panelView) [self setupUI];
    if (self.panelView.superview != win) {
        [win addSubview:self.panelView];
        [win addSubview:self.miniBubble];
        [win addSubview:self.xrayPanel];
    }
    [win bringSubviewToFront:self.panelView];
    [win bringSubviewToFront:self.miniBubble];
    [win bringSubviewToFront:self.xrayPanel];
    [self checkAccountSwitch];
}

- (void)handlePan:(UIPanGestureRecognizer *)gr {
    UIView *v = gr.view;
    if (!v || !v.superview) return;
    CGPoint t = [gr translationInView:v.superview];
    CGPoint c = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    CGRect bounds = v.superview.bounds;
    c.x = MAX(v.bounds.size.width * 0.5, MIN(bounds.size.width - v.bounds.size.width * 0.5, c.x));
    c.y = MAX(v.bounds.size.height * 0.5, MIN(bounds.size.height - v.bounds.size.height * 0.5, c.y));
    v.center = c;
    [gr setTranslation:CGPointZero inView:v.superview];
}

- (void)onTapAccountHeader {
    [self saveAccountState];
    self.manualAccOverride = (self.manualAccOverride + 1) % 3;
    [self saveGlobalSettings];
    self.accountId = [self resolveCurrentAccountId];
    self.accountDisplayName = [self shortAccountLabel:self.accountId];
    [self loadAccountState];
    NSString *modeTxt = (self.manualAccOverride == 0) ? @"Tự nhận FB" : (self.manualAccOverride == 1 ? @"Ép Acc chính" : @"Ép Acc phụ");
    self.lastReelText = [NSString stringWithFormat:@"Chế độ Acc: %@ (%@)", modeTxt, self.accountDisplayName];
    [self refreshUI];
    if ([self hasValidWebhook]) [self pullFromSheetsForce:YES];
}

- (void)onCycleAutoStopMode {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    if (self.autoStopMode == 2) self.autoStopMode = 1;
    else if (self.autoStopMode == 1) self.autoStopMode = 0;
    else self.autoStopMode = 2;
    self.lastReelText = (self.autoStopMode == 2) ? @"Phanh AI: Dừng cả Mục tiêu + Lẻ/Đôi!" :
                        (self.autoStopMode == 1) ? @"Phanh AI: Chỉ dừng khi săn 3 hình mục tiêu!" :
                                                   @"Phanh AI: TẮT (nút Nổ→Dừng vẫn chạy riêng).";
    [self saveGlobalSettings];
    [self refreshUI];
}

- (void)onToggleStopAfterTarget {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    self.stopAfterTarget = !self.stopAfterTarget;
    self.lastReelText = self.stopAfterTarget
        ? @"BẬT: Vừa ăn mục tiêu xong là tự phanh dừng ngay!"
        : @"TẮT: Ăn xong vẫn chạy Auto tiếp.";
    [self saveGlobalSettings];
    [self refreshUI];
}

- (void)onCycleTargetMode {
    [self saveAccountState];
    {
        std::lock_guard<std::recursive_mutex> lk(_stateMutex);
        self.targetMode = (self.targetMode + 1) % 4;
    }
    [self saveGlobalSettings];
    [self loadAccountState];
    NSString *lbl = (self.targetMode == 0) ? @"Sym tự động" : (self.targetMode == 1 ? @"3 Heo" : (self.targetMode == 2 ? @"3 Búa" : @"Heo + Búa"));
    self.lastReelText = [NSString stringWithFormat:@"Đã đổi sự kiện ăn: %@", lbl];
    [self refreshUI];
    if ([self hasValidWebhook]) [self pullFromSheetsForce:NO];
}

- (void)onTapUpdateBtn {
    NSString *clip = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clip && [clip hasPrefix:@"https://script.google.com/macros/s/"]) {
        self.webhookURL = clip;
        [self saveGlobalSettings];
    }
    if ([self hasValidWebhook]) {
        self.lastReelText = @"Đang kiểm tra Update Brain + Sync Sheets...";
        [self refreshUI];
        [self pullFromSheetsForce:YES];
    } else {
        self.lastReelText = @"Copy link Apps Script rồi bấm Update!";
        [self refreshUI];
    }
}

- (void)onMinimize {
    self.minimized = YES;
    self.miniBubble.center = CGPointMake(CGRectGetMinX(self.panelView.frame) + 27, CGRectGetMinY(self.panelView.frame) + 27);
    self.panelView.hidden = YES;
    self.miniBubble.hidden = NO;
}

- (void)onExpand {
    self.minimized = NO;
    CGRect f = self.panelView.frame;
    f.origin = self.miniBubble.frame.origin;
    if (self.panelView.superview) {
        CGRect b = self.panelView.superview.bounds;
        f.origin.x = MAX(6, MIN(b.size.width - f.size.width - 6, f.origin.x));
        f.origin.y = MAX(24, MIN(b.size.height - f.size.height - 6, f.origin.y));
    }
    self.panelView.frame = f;
    self.miniBubble.hidden = YES;
    self.panelView.hidden = NO;
}

- (void)triggerXRayScanForce:(BOOL)forceFullScan {
    if (self.isScanningXRay) return;
    self.isScanningXRay = YES;
    uintptr_t cached = forceFullScan ? 0 : self.cachedHIModelAddr;
    uintptr_t hiRVA = _cfg.hiddenItemsTypeInfoRVA;
    if (cached == 0) self.xrayStatusLabel.text = @"Đang dò bản đồ Đào Ô...";

    __weak CMCounterHUD *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        XRayBoardInfo found = cm_find_xray_board_safe(cached, hiRVA);
        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.isScanningXRay = NO;
            strongSelf->_xrayBoard = found;
            if (found.valid) strongSelf.cachedHIModelAddr = found.modelAddr;
            else if (forceFullScan) strongSelf.cachedHIModelAddr = 0;
            [strongSelf renderXRayGrid];
        });
    });
}

- (void)onToggleXRay {
    self.xrayVisible = !self.xrayVisible;
    self.xrayPanel.hidden = !self.xrayVisible;
    self.xrayBtn.backgroundColor = self.xrayVisible
        ? [UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.85]
        : [UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.45];
    if (self.xrayVisible) [self triggerXRayScanForce:NO];
}

- (void)onXRayForceScan { _lastXRaySig = nil; [self triggerXRayScanForce:YES]; }
- (void)onXRayFlip { self.xrayFlipY = !self.xrayFlipY; _lastXRaySig = nil; [self renderXRayGrid]; }
- (void)onXRayRotate { self.xraySwapOrient = !self.xraySwapOrient; _lastXRaySig = nil; [self renderXRayGrid]; }

- (void)resetCycleCounters {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.tripleSpinCount = 0;
    self.tripleShieldCount = 0;
    self.partialCountCycle = 0;
    self.symAfterTripleCycle = 0;
    self.lastSpinTripleType = 0;
    self.dryStreak = 0;
    self.trashStreak = 0;
    self.spinsSinceTriple = 999;
    self.lastTripleKind = 0;
    self.spinsSince12Sym = 999;
    self.sniperState = 0;
    self.sniperShotNo = 0;
    self.cooldownLeft = 0;
    self.stop12Cooldown = 0;
    self.autoStoppedThisBurst = NO;
    _twoSymWindow.clear();
    _tripleWindow.clear();
    _pending3.clear();
    _pending12.clear();
}

- (void)onReset0 {
    {
        std::lock_guard<std::recursive_mutex> lk(_stateMutex);
        [self resetCycleCounters];
        [self.currentCycleLogs removeAllObjects];
    }
    [self saveAccountState];
    [self refreshUI];
}

- (void)learnOnlineOnTargetHit {
    for (const auto &ps : _pending3) {
        cm_ai_online_update(_ai3, ps.x, 1.0, 0.024, 0.004);
    }
    BOOL isShapeHit = (self.spinsSinceTriple == 1);
    if (isShapeHit) {
        if (!_historyHits.empty() && self.trashHitsSinceShape > 0) {
            double total = self.avgTrashBeforeShape * self.trashRunCount + (double)self.trashHitsSinceShape;
            self.trashRunCount += 1;
            self.avgTrashBeforeShape = std::max(1.0, total / self.trashRunCount);
        }
        self.trashHitsSinceShape = 0;
        self.consecTripleHits += 1;
        self.lastHitTrigger = 1;
    } else {
        self.trashHitsSinceShape += 1;
        self.consecTripleHits = 0;
        self.lastHitTrigger = 3;
    }
    int sp = MAX(1, self.currentSpin);
    self.emaCycle = (_historyHits.empty()) ? (double)sp : (0.85 * self.emaCycle + 0.15 * (double)sp);
}

- (NSDictionary *)finalizeTargetHitLockedWithStatus:(int)stAtHit stopped:(BOOL)didStop outMsg:(NSString **)outMsg {
    int spins = MAX(1, self.currentSpin);
    int prevCyc = _historyHits.empty() ? 0 : _historyHits.back();
    double avgGap = 0.0;
    if (!_symGaps.empty()) {
        for (int g : _symGaps) avgGap += g;
        avgGap /= _symGaps.size();
    }

    if (stAtHit >= 0 && stAtHit < 4) _hitsInState[stAtHit] += 1;

    _historyHits.push_back(spins);
    NSUInteger cycNo = _historyHits.size();
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSString *ts = [df stringFromDate:[NSDate date]];
    NSString *src = (self.targetMode == 0) ? @"Auto" : [NSString stringWithFormat:@"Auto-%@", [self targetTag].uppercaseString];
    NSString *row = [NSString stringWithFormat:@"%@,%@,%lu,%d,%d,%d,%d,%d,%d,%d,%.2f,%d,%d,%@",
                     ts, self.accountId, (unsigned long)cycNo, spins,
                     self.raidCount, self.attackCount, self.tripleSpinCount, self.tripleShieldCount,
                     self.partialCountCycle, self.symAfterTripleCycle, avgGap, prevCyc, stAtHit, src];

    NSArray<NSString *> *logsSnapshot = [self.currentCycleLogs copy];
    NSString *tLbl = (self.targetMode == 0) ? @"3 SYM" : (self.targetMode == 1 ? @"3 HEO" : (self.targetMode == 2 ? @"3 BÚA" : @"HEO/BÚA"));
    NSString *hitMsg = [NSString stringWithFormat:@"NỔ %@ (%dv • %@)%@",
                        tLbl, spins,
                        self.lastHitTrigger == 1 ? @"SAU 3 HÌNH" : @"SAU RÁC",
                        didStop ? @" • ĐÃ DỪNG!" : @""];
    if (outMsg) *outMsg = hitMsg;

    NSMutableDictionary *payload = nil;
    if ([self hasValidWebhook]) {
        payload = [NSMutableDictionary dictionary];
        payload[@"account"] = self.accountId;
        payload[@"target"] = [self targetTag];
        payload[@"cycle_no"] = @(cycNo);
        payload[@"cycle_row"] = row;
        payload[@"spin_logs"] = logsSnapshot;
        if (cycNo % 5 == 0) payload[@"summary"] = [self buildSummaryText];
    }

    self.lastReelText = hitMsg;
    [self resetCycleCounters];
    [self.currentCycleLogs removeAllObjects];
    return payload;
}

- (void)renderXRayGrid {
    if (!self.xrayVisible || !self.xrayGridView) return;
    if (!_xrayBoard.valid || _xrayBoard.gridW <= 0 || _xrayBoard.gridH <= 0) {
        self.xrayStatusLabel.text = @"Chưa thấy màn Đào Ô — vào rồi bấm Quét";
        for (UIView *sub in self.xrayGridView.subviews) [sub removeFromSuperview];
        _lastXRaySig = nil;
        return;
    }

    int W = _xrayBoard.gridW, H = _xrayBoard.gridH;
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%dx%d|%d|%d|", W, H, self.xrayFlipY, self.xraySwapOrient];
    for (const auto &it : _xrayBoard.items) [sig appendFormat:@"%d,%d,%d,%d,%d,%d;", it.x, it.y, it.w, it.h, it.orientation, it.state];
    for (const auto &c : _xrayBoard.cells) [sig appendFormat:@"%d,%d,%d;", c.x, c.y, c.state];
    if ([sig isEqualToString:_lastXRaySig]) return;
    _lastXRaySig = sig;

    for (UIView *sub in self.xrayGridView.subviews) [sub removeFromSuperview];

    std::vector<int> itemMap(W * H, 0);
    std::vector<int> cellState(W * H, 0);
    for (const auto &c : _xrayBoard.cells) if (c.x >= 0 && c.x < W && c.y >= 0 && c.y < H) cellState[c.y * W + c.x] = c.state;

    int itemId = 1;
    for (const auto &it : _xrayBoard.items) {
        int sw = it.w, sh = it.h;
        BOOL shouldSwap = (it.orientation == 1 || it.orientation == 3);
        if (self.xraySwapOrient) shouldSwap = !shouldSwap;
        if (shouldSwap) std::swap(sw, sh);
        for (int dx = 0; dx < sw; dx++)
            for (int dy = 0; dy < sh; dy++) {
                int gx = it.x + dx, gy = it.y + dy;
                if (gx >= 0 && gx < W && gy >= 0 && gy < H) itemMap[gy * W + gx] = itemId;
            }
        itemId++;
    }

    CGFloat pad = 4.0, gap = 2.5;
    CGFloat availW = self.xrayGridView.bounds.size.width - pad * 2.0 - gap * (W - 1);
    CGFloat availH = self.xrayGridView.bounds.size.height - pad * 2.0 - gap * (H - 1);
    CGFloat cellSz = floor(MIN(availW / W, availH / H));
    CGFloat startX = (self.xrayGridView.bounds.size.width - (cellSz * W + gap * (W - 1))) * 0.5;
    CGFloat startY = (self.xrayGridView.bounds.size.height - (cellSz * H + gap * (H - 1))) * 0.5;

    for (int gy = 0; gy < H; gy++) {
        int drawRow = self.xrayFlipY ? (H - 1 - gy) : gy;
        for (int gx = 0; gx < W; gx++) {
            int idx = gy * W + gx, idVal = itemMap[idx], st = cellState[idx];
            UILabel *tile = [[UILabel alloc] initWithFrame:CGRectMake(
                startX + gx * (cellSz + gap), startY + drawRow * (cellSz + gap), cellSz, cellSz
            )];
            tile.textAlignment = NSTextAlignmentCenter;
            tile.font = [UIFont boldSystemFontOfSize:MAX(8, cellSz * 0.42)];
            tile.layer.cornerRadius = 4;
            tile.clipsToBounds = YES;
            if (idVal > 0 && st == 0) {
                tile.backgroundColor = [UIColor colorWithRed:1.0 green:0.55 blue:0.12 alpha:0.95];
                tile.textColor = UIColor.blackColor;
                tile.text = [NSString stringWithFormat:@"%d", idVal];
            } else if (idVal > 0 && st > 0) {
                tile.backgroundColor = [UIColor colorWithRed:0.20 green:0.65 blue:0.35 alpha:0.85];
                tile.textColor = UIColor.whiteColor;
                tile.text = @"✓";
            } else if (st > 0) {
                tile.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.55];
            } else {
                tile.backgroundColor = [UIColor colorWithWhite:0.14 alpha:0.85];
            }
            [self.xrayGridView addSubview:tile];
        }
    }
    self.xrayStatusLabel.text = [NSString stringWithFormat:@"Lưới %dx%d | %zu đồ ẩn (Cam = Bấm)", W, H, _xrayBoard.items.size()];
}

- (void)refreshUI {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    NSDictionary *pred = [self evaluateBrainLockedForSpin:self.currentSpin + 1];

    int st = [pred[@"status"] intValue];
    BOOL stop12 = [pred[@"stop12_1shot"] boolValue];
    BOOL warn12 = [pred[@"warn12_12shot"] boolValue];
    NSString *badge = pred[@"cmd3Text"] ?: @"🟢 AUTO x1 — AI ĐANG DÒ";

    UIColor *bgColor, *accentColor, *fgColor;
    if (!self.hookedOnce) {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
        badge       = @"ĐANG KẾT NỐI GAME...";
    } else if (st == 2) {
        bgColor     = [UIColor colorWithRed:0.46 green:0.06 blue:0.10 alpha:0.95];
        accentColor = [UIColor colorWithRed:1.00 green:0.45 blue:0.52 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.92 blue:0.94 alpha:1.0];
    } else if (st == 4) {
        bgColor     = [UIColor colorWithRed:0.48 green:0.20 blue:0.04 alpha:0.95];
        accentColor = [UIColor colorWithRed:1.00 green:0.78 blue:0.25 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.86 alpha:1.0];
    } else if (st == 1) {
        bgColor     = [UIColor colorWithRed:0.34 green:0.24 blue:0.06 alpha:0.95];
        accentColor = [UIColor colorWithRed:0.99 green:0.88 blue:0.50 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.84 alpha:1.0];
    } else if (st == 3) {
        bgColor     = [UIColor colorWithRed:0.24 green:0.09 blue:0.35 alpha:0.95];
        accentColor = [UIColor colorWithRed:0.86 green:0.66 blue:1.00 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.94 green:0.88 blue:1.00 alpha:1.0];
    } else {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
    }

    self.panelView.backgroundColor = bgColor;
    self.miniBubble.backgroundColor = bgColor;
    [self.miniBubble setTitle:[NSString stringWithFormat:@"%d", self.currentSpin] forState:UIControlStateNormal];

    self.badgeLabel.text = badge;
    self.badgeLabel.textColor = accentColor;

    NSString *accTag = self.accountDisplayName ?: [self shortAccountLabel:self.accountId];
    if (_ai3.isDrifting()) {
        self.tierLabel.text = [NSString stringWithFormat:@"🔄 [%@] AI ĐỔI LUẬT (%d • B:%@)", accTag, _ai3.trainSteps, self.brainVersion];
        self.tierLabel.textColor = [UIColor colorWithRed:1.0 green:0.78 blue:0.30 alpha:1.0];
    } else {
        self.tierLabel.text = [NSString stringWithFormat:@"v9 [%@] • %d mẫu • B:%@", accTag, _ai3.trainSteps, self.brainVersion];
        self.tierLabel.textColor = [UIColor colorWithRed:0.62 green:0.86 blue:1.0 alpha:1.0];
    }

    self.spinLabel.text = [NSString stringWithFormat:@"%d", self.currentSpin];
    self.spinLabel.textColor = accentColor;

    self.ruleLabel.text = pred[@"cycleRuleText"] ?: @"";
    self.statLabel.text = pred[@"statText"] ?: @"";
    self.statLabel.textColor = fgColor;

    self.cmd12Label.text = pred[@"cmd12Text"] ?: @"";
    if (self.sniperState == 3 || stop12) {
        self.cmd12Label.backgroundColor = [UIColor colorWithRed:1.00 green:0.48 blue:0.10 alpha:0.95];
        self.cmd12Label.textColor = UIColor.blackColor;
    } else if (warn12) {
        self.cmd12Label.backgroundColor = [UIColor colorWithRed:0.98 green:0.78 blue:0.18 alpha:0.90];
        self.cmd12Label.textColor = UIColor.blackColor;
    } else {
        self.cmd12Label.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        self.cmd12Label.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    }

    int totSpins = _spinsInState[0] + _spinsInState[1] + _spinsInState[2] + _spinsInState[3];
    int totHits  = _hitsInState[0] + _hitsInState[1] + _hitsInState[2] + _hitsInState[3];
    int redSpins = _spinsInState[2];
    int redHits  = _hitsInState[2];
    if (totHits > 0 && totSpins > 0) {
        double lift = (redSpins > 0) ? (((double)redHits / redSpins) / ((double)totHits / totSpins)) : 0.0;
        self.scoreLabel.text = [NSString stringWithFormat:@"Đỏ: %d/%d nổ (Lift %.1fx) | %zu CK • TB:%.0f",
                                redHits, totHits, lift, _historyHits.size(), self.emaCycle];
    } else {
        self.scoreLabel.text = [NSString stringWithFormat:@"Đã ghi %zu chu kỳ | TB: %.0f vòng",
                                _historyHits.size(), self.emaCycle];
    }
    self.scoreLabel.textColor = fgColor;

    self.raLabel.text = [NSString stringWithFormat:@"Heo:%d  Búa:%d  Spin:%d  Khiên:%d | Tịt:%d",
                         self.raidCount, self.attackCount, self.tripleSpinCount, self.tripleShieldCount, self.dryStreak];
    self.raLabel.textColor = fgColor;
    self.lastReelLabel.text = self.lastReelText;

    if (self.autoStopMode == 2) {
        [self.autoStopBtn setTitle:@"Stop:ALL" forState:UIControlStateNormal];
        self.autoStopBtn.backgroundColor = [UIColor colorWithRed:0.95 green:0.30 blue:0.35 alpha:0.80];
    } else if (self.autoStopMode == 1) {
        [self.autoStopBtn setTitle:@"Stop:3S" forState:UIControlStateNormal];
        self.autoStopBtn.backgroundColor = [UIColor colorWithRed:0.85 green:0.45 blue:0.15 alpha:0.80];
    } else {
        [self.autoStopBtn setTitle:@"Stop:OFF" forState:UIControlStateNormal];
        self.autoStopBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    }

    if (self.stopAfterTarget) {
        [self.stopOn3SymBtn setTitle:@"Nổ→Dừng:ON" forState:UIControlStateNormal];
        self.stopOn3SymBtn.backgroundColor = [UIColor colorWithRed:0.92 green:0.26 blue:0.46 alpha:0.85];
    } else {
        [self.stopOn3SymBtn setTitle:@"Nổ→Dừng:OFF" forState:UIControlStateNormal];
        self.stopOn3SymBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    }

    NSString *tBtnTitle = (self.targetMode == 0) ? [NSString stringWithFormat:@"Ăn:Sym(%d)", self.detectedSymId] :
                          (self.targetMode == 1) ? @"Ăn:Heo" :
                          (self.targetMode == 2) ? @"Ăn:Búa" : @"Ăn:H+B";
    [self.targetModeBtn setTitle:tBtnTitle forState:UIControlStateNormal];
}

// ======================== VONG QUET BO NHO 500Hz (2ms) ========================
- (void)pollMemoryOnce {
    @autoreleasepool {
        self.pollTickCount++;

        if (self.xrayVisible && self.cachedHIModelAddr != 0 && (self.pollTickCount % 250 == 0)) {
            uintptr_t unityBase = cm_get_unity_base();
            uintptr_t targetKlass = 0;
            if (unityBase != 0 && cm_safe_read(unityBase + _cfg.hiddenItemsTypeInfoRVA, &targetKlass, 8)) {
                XRayBoardInfo updated;
                bool ended = false;
                if (cm_read_xray_from_model(self.cachedHIModelAddr, targetKlass, updated, ended)) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        self->_xrayBoard = updated;
                        [self renderXRayGrid];
                    });
                }
            }
        }

        uintptr_t inst = cm_get_slot_manager_instance(_cfg.slotMgrTypeInfoRVA);
        if (inst == 0) return;

        if (self.ramBrakeHoldTicks > 0) {
            self.ramBrakeHoldTicks -= 1;
            [self ramBrakeAutoSpin:inst];
        }

        if (self.pollTickCount % 10 == 0) {
            uint8_t isSpin = 1;
            int32_t btnSt = -1;
            if (cm_safe_read(inst + _cfg.offSpinning, &isSpin, 1) &&
                cm_safe_read(inst + _cfg.offSpinBtnState, &btnSt, 4)) {
                self.liveBtnState = btnSt;
                if (isSpin == 0 && btnSt >= 0 && btnSt <= 5) {
                    self.idleSpinBtnState = btnSt;
                    self.hasIdleBtnState = YES;
                }
            }
        }

        uintptr_t resPtr = 0;
        if (!cm_safe_read(inst + _cfg.offSlotResult, &resPtr, sizeof(resPtr))) return;

        if (inst != self.lastInstance) {
            self.lastInstance = inst;
            self.lastResultPtr = resPtr;
            if (!self.hookedOnce) {
                self.hookedOnce = YES;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self checkAccountSwitch];
                    self.lastReelText = [self hasValidWebhook]
                        ? [NSString stringWithFormat:@"v9.0 [%@] — Đang kéo Brain & AI...", self.accountDisplayName]
                        : [NSString stringWithFormat:@"v9.0 [%@] — Chưa gắn link Sheets", self.accountDisplayName];
                    [self refreshUI];
                    if ([self hasValidWebhook]) [self pullFromSheetsForce:NO];
                });
            }
            return;
        }

        if (resPtr == 0) { self.lastResultPtr = 0; return; }
        if (resPtr == self.lastResultPtr) return;

        uintptr_t symPtr = 0;
        if (!cm_safe_read(resPtr + kOffset_SlotResult_Symbols, &symPtr, sizeof(symPtr)) || symPtr == 0) return;

        int32_t s1 = 0, s2 = 0, s3 = 0;
        if (!cm_safe_read(symPtr + kOffset_Symbol1, &s1, sizeof(s1))) return;
        if (!cm_safe_read(symPtr + kOffset_Symbol2, &s2, sizeof(s2))) return;
        if (!cm_safe_read(symPtr + kOffset_Symbol3, &s3, sizeof(s3))) return;
        if (s1 == 0 && s2 == 0 && s3 == 0) return;

        self.lastResultPtr = resPtr;

        NSDictionary *uploadPayload = nil;
        NSString *uploadPrefix = nil;
        BOOL needVirtualTap = NO;

        {
            std::lock_guard<std::recursive_mutex> lk(_stateMutex);

            NSTimeInterval nowTs = [[NSDate date] timeIntervalSince1970];
            int dtSec = (self.lastSpinTimestamp > 0) ? (int)std::min(9999.0, std::max(0.0, nowTs - self.lastSpinTimestamp)) : 0;
            self.lastSpinTimestamp = nowTs;

            // Tu dong nhan ma hinh su kien Sym >= 20
            if (self.targetMode == 0) {
                if (s1 >= 20) self.detectedSymId = s1;
                else if (s2 >= 20) self.detectedSymId = s2;
                else if (s3 >= 20) self.detectedSymId = s3;
            }

            double preFeat[kFeatDim];
            [self buildFeaturesLockedForSpin:self.currentSpin + 1 outVec:preFeat];
            NSDictionary *prePred = [self evaluateBrainLockedForSpin:self.currentSpin + 1];
            int rawSt = [prePred[@"status"] intValue];
            int predSt = (rawSt >= 0 && rawSt < 4) ? rawSt : (rawSt == 4 ? 1 : 0);
            double preP3 = [prePred[@"p3_2shot"] doubleValue];
            _spinsInState[predSt] += 1;

            self.currentSpin += 1;
            if (self.stop12Cooldown > 0) self.stop12Cooldown -= 1;

            int32_t tSym = self.detectedSymId;
            int nEvSym = (s1 == tSym ? 1 : 0) + (s2 == tSym ? 1 : 0) + (s3 == tSym ? 1 : 0);
            int nHeo   = (s1 == 4 ? 1 : 0) + (s2 == 4 ? 1 : 0) + (s3 == 4 ? 1 : 0);
            int nBua   = (s1 == 3 ? 1 : 0) + (s2 == 3 ? 1 : 0) + (s3 == 3 ? 1 : 0);

            BOOL is3Pig    = (nHeo == 3);
            BOOL is3Hammer = (nBua == 3);
            BOOL is3Spin   = (s1 == 6 && s2 == 6 && s3 == 6);
            BOOL is3Shield = (s1 == 5 && s2 == 5 && s3 == 5);
            int curTripleType = is3Pig ? 1 : (is3Hammer ? 2 : (is3Spin ? 3 : (is3Shield ? 4 : 0)));

            // Xac dinh trung muc tieu tuy theo che do su kien (Sym / Heo / Bua / H+B)
            int nTarget = 0;
            if (self.targetMode == 0) {
                nTarget = nEvSym;
            } else if (self.targetMode == 1) {
                nTarget = nHeo;
            } else if (self.targetMode == 2) {
                nTarget = nBua;
            } else {
                if (is3Pig || is3Hammer) nTarget = 3;
                else if (nHeo == 2 || nBua == 2) nTarget = 2;
                else nTarget = 0;
            }

            if (self.lastSpinTripleType > 0 && (nTarget == 1 || nTarget == 2)) {
                self.symAfterTripleCycle += 1;
            }
            self.lastSpinTripleType = curTripleType;

            int twoSym15 = [self sumVec:_twoSymWindow last:15];
            if (self.currentCycleLogs.count < 300) {
                NSString *slog = [NSString stringWithFormat:@"%d,%d,%d,%d,%d,%d,%d,%.0f,%d,%d",
                                  self.currentSpin, s1, s2, s3, nTarget, curTripleType, predSt,
                                  preP3 * 100.0, twoSym15, dtSec];
                [self.currentCycleLogs addObject:slog];
            }

            if (is3Pig)    self.raidCount += 1;
            if (is3Hammer) self.attackCount += 1;
            if (is3Spin)   self.tripleSpinCount += 1;
            if (is3Shield) self.tripleShieldCount += 1;

            PendingSample curSample;
            std::memcpy(curSample.x, preFeat, sizeof(preFeat));
            curSample.age = 0;

            if (nTarget == 3) {
                BOOL didStop = NO;
                if (self.stopAfterTarget) {
                    didStop = YES;
                    if (_cfg.useRamBrake) {
                        [self ramBrakeAutoSpin:inst];
                        self.ramBrakeHoldTicks = _cfg.ramHoldTicks3Sym;
                    } else {
                        needVirtualTap = YES;
                    }
                }
                _pending3.push_back(curSample);
                [self learnOnlineOnTargetHit];
                uploadPayload = [self finalizeTargetHitLockedWithStatus:predSt stopped:didStop outMsg:&uploadPrefix];
            } else {
                for (const auto &ps : _pending12) {
                    cm_ai_online_update(_ai12, ps.x, (nTarget == 1 || nTarget == 2) ? 1.0 : 0.0, 0.022, 0.0025);
                }
                _pending12.clear();
                _pending12.push_back(curSample);

                _pending3.push_back(curSample);
                for (auto &ps : _pending3) ps.age += 1;
                while (!_pending3.empty() && _pending3.front().age >= 2) {
                    cm_ai_online_update(_ai3, _pending3.front().x, 0.0, 0.024, 0.004);
                    _pending3.erase(_pending3.begin());
                }

                _twoSymWindow.push_back(nTarget == 2 ? 1 : 0);
                if (_twoSymWindow.size() > 20) _twoSymWindow.erase(_twoSymWindow.begin());

                _tripleWindow.push_back(curTripleType > 0 ? 1 : 0);
                if (_tripleWindow.size() > 15) _tripleWindow.erase(_tripleWindow.begin());

                if (nTarget == 1 || nTarget == 2) {
                    self.partialCountCycle += 1;
                    _symGaps.push_back(self.dryStreak + 1);
                    if (_symGaps.size() > 500) _symGaps.erase(_symGaps.begin());
                    self.dryStreak = 0;
                    self.trashStreak = 0;
                    self.spinsSince12Sym = 1;
                    if (self.spinsSinceTriple < 900) self.spinsSinceTriple += 1;
                } else if (curTripleType > 0) {
                    self.dryStreak += 1;
                    self.trashStreak = 0;
                    self.spinsSinceTriple = 1;
                    self.lastTripleKind = curTripleType;
                    if (self.spinsSince12Sym < 900) self.spinsSince12Sym += 1;
                } else {
                    self.dryStreak += 1;
                    self.trashStreak += 1;
                    if (self.spinsSinceTriple < 900) self.spinsSinceTriple += 1;
                    if (self.spinsSince12Sym < 900) self.spinsSince12Sym += 1;
                }

                NSDictionary *nextPred = [self evaluateBrainLockedForSpin:self.currentSpin + 1];
                BOOL trigSniper = [nextPred[@"triggerSniper"] boolValue];
                BOOL stop12Shot = [nextPred[@"stop12_1shot"] boolValue];
                double nextLift3 = [nextPred[@"lift3"] doubleValue];
                BOOL shouldFireStop = NO;

                if (self.sniperState == 1) {
                    if (self.sniperShotNo == 1 && (nTarget == 2 || curTripleType > 0 || nextLift3 >= 1.65)) {
                        self.sniperShotNo = 2;
                    } else {
                        self.sniperState = 2;
                        self.cooldownLeft = _cfg.sniperCooldown;
                        self.sniperShotNo = 0;
                        self.autoStoppedThisBurst = NO;
                    }
                } else if (self.sniperState == 3) {
                    self.sniperState = 0;
                    self.stop12Cooldown = _cfg.stop12Cooldown;
                    self.autoStoppedThisBurst = NO;
                    if (trigSniper) {
                        self.sniperState = 1;
                        self.sniperShotNo = 1;
                        if (self.autoStopMode >= 1) { self.autoStoppedThisBurst = YES; shouldFireStop = YES; }
                    }
                } else if (self.sniperState == 2) {
                    self.cooldownLeft -= 1;
                    if (self.cooldownLeft <= 0) { self.sniperState = 0; self.autoStoppedThisBurst = NO; }
                } else {
                    if (trigSniper) {
                        self.sniperState = 1;
                        self.sniperShotNo = 1;
                        if (self.autoStopMode >= 1 && !self.autoStoppedThisBurst) {
                            self.autoStoppedThisBurst = YES; shouldFireStop = YES;
                        }
                    } else if (self.stop12Cooldown == 0 && nTarget == 0 && stop12Shot) {
                        self.sniperState = 3;
                        if (self.autoStopMode == 2 && !self.autoStoppedThisBurst) {
                            self.autoStoppedThisBurst = YES; shouldFireStop = YES;
                        }
                    }
                }

                if (shouldFireStop) {
                    if (_cfg.useRamBrake) {
                        [self ramBrakeAutoSpin:inst];
                        self.ramBrakeHoldTicks = _cfg.ramHoldTicksAI;
                    } else {
                        needVirtualTap = YES;
                    }
                }

                NSString *n1 = cm_symbol_short_name(s1, tSym);
                NSString *n2 = cm_symbol_short_name(s2, tSym);
                NSString *n3 = cm_symbol_short_name(s3, tSym);
                self.lastReelText = [NSString stringWithFormat:@"Ra: %@ | %@ | %@ (%d,%d,%d)", n1, n2, n3, s1, s2, s3];
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (needVirtualTap) [self fireVirtualTapFallback];
            if (uploadPayload && uploadPrefix) [self pushPayloadToGoogleDocs:uploadPayload statusPrefix:uploadPrefix];
            [self saveAccountState];
            [self refreshUI];
        });
    }
}

- (void)start {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self ensureAttached];
        self.attachTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                                                           repeats:YES
                                                             block:^(NSTimer * _Nonnull timer) {
            [self ensureAttached];
        }];

        dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0);
        self.pollTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
        dispatch_source_set_timer(self.pollTimer, dispatch_time(DISPATCH_TIME_NOW, 0), 2 * NSEC_PER_MSEC, 1 * NSEC_PER_MSEC);
        __weak CMCounterHUD *weakSelf = self;
        dispatch_source_set_event_handler(self.pollTimer, ^{
            [weakSelf pollMemoryOnce];
        });
        dispatch_resume(self.pollTimer);
    });
}

@end

__attribute__((constructor))
static void cm_counter_entry(void) {
    [[CMCounterHUD shared] start];
}
