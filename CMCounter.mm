#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#include <cmath>
#include <cstring>
#include <vector>
#include <algorithm>

// ======================== LINK DONG BO & HUAN LUYEN AI GOOGLE SHEETS ========================
static NSString *const kDefaultWebhookURL = @"https://script.google.com/macros/s/AKfycbwBDKp3FMJfYTZG1EJh_Yc7gg_D1BoECHZ3aEZT4NIfspBm0myKszwHBqb81EdEoR0mDg/exec";

// ======================== DIA CHI BO NHO COIN MASTER 3.5.2800 ========================
static constexpr uintptr_t kSlotMachineManagerTypeInfoRVA   = 112228824ULL; // 0x6B079D8
static constexpr uintptr_t kHiddenItemsDataModelTypeInfoRVA = 112181520ULL; // 0x6AFC110

static constexpr uintptr_t kStaticOffset_Instance         = 0x10;
static constexpr uintptr_t kOffset_CurrentSlotResult      = 0x188;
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

static constexpr int kFeatDim = 18;

// ======================== HE THONG CHAM AO DUNG AUTO-SPIN TRONG UNITY ========================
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

// ======================== DOC BO NHO THUAN TUY ========================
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

static NSString* cm_get_account_tag() {
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier];
    if (!bid || bid.length == 0) return @"Acc";
    if ([bid hasPrefix:@"com.moonactive."]) {
        return [bid substringFromIndex:15];
    }
    return bid;
}

static uintptr_t cm_get_slot_manager_instance() {
    static ptrdiff_t cachedStaticFieldsOff = -1;
    uintptr_t unityBase = cm_get_unity_base();
    if (unityBase == 0) return 0;

    uintptr_t klass = 0;
    if (!cm_safe_read(unityBase + kSlotMachineManagerTypeInfoRVA, &klass, sizeof(klass)) || klass == 0) {
        return 0;
    }

    if (cachedStaticFieldsOff < 0) {
        for (ptrdiff_t off = 0x58; off <= 0xB8; off += 8) {
            uintptr_t val = 0;
            if (cm_safe_read(klass + off, &val, sizeof(val)) && val == klass) {
                cachedStaticFieldsOff = off + 0x40;
                break;
            }
        }
        if (cachedStaticFieldsOff < 0) {
            cachedStaticFieldsOff = 0xB8;
        }
    }

    uintptr_t staticFields = 0;
    if (!cm_safe_read(klass + cachedStaticFieldsOff, &staticFields, sizeof(staticFields)) || staticFields == 0) {
        return 0;
    }

    uintptr_t inst = 0;
    if (!cm_safe_read(staticFields + kStaticOffset_Instance, &inst, sizeof(inst))) {
        return 0;
    }
    return inst;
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

static XRayBoardInfo cm_find_xray_board_safe(uintptr_t cachedModelAddr) {
    XRayBoardInfo best;
    uintptr_t unityBase = cm_get_unity_base();
    if (unityBase == 0) return best;

    uintptr_t targetKlass = 0;
    if (!cm_safe_read(unityBase + kHiddenItemsDataModelTypeInfoRVA, &targetKlass, 8) || targetKlass < 0x100000000ULL) {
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
            mach_task_self(),
            &scanAddr,
            &areaBytes,
            VM_REGION_BASIC_INFO_64,
            (vm_region_info_t)&areaInfo,
            &infoCount,
            &portObj
        );
        if (kr != KERN_SUCCESS || areaBytes == 0) break;

        bool isRW = ((areaInfo.protection & (VM_PROT_READ | VM_PROT_WRITE)) == (VM_PROT_READ | VM_PROT_WRITE));
        bool isExec = ((areaInfo.protection & VM_PROT_EXECUTE) != 0);

        if (isRW && !isExec && areaBytes <= 64ULL * 1024ULL * 1024ULL) {
            for (vm_size_t off = 0; off < areaBytes && totalScanned < kMaxScanBytes; off += kChunkSize) {
                size_t toRead = (size_t)std::min<vm_size_t>(kChunkSize, areaBytes - off);
                vm_size_t gotBytes = 0;
                kern_return_t rkr = vm_read_overwrite(
                    mach_task_self(),
                    scanAddr + off,
                    (vm_size_t)toRead,
                    (vm_address_t)buf.data(),
                    &gotBytes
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
    if (sym == targetSym) return @"SYM";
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

static NSString* cm_triple_upper(int t) {
    switch (t) {
        case 1: return @"3 HEO";
        case 2: return @"3 BÚA";
        case 3: return @"3 SPIN";
        case 4: return @"3 KHIÊN";
        default: return @"3 HÌNH";
    }
}

// ======================== ONLINE ADAPTIVE AI V8.1 (DUAL AUTO-STOP: 3-SYM + 1-SHOT LE/DOI) ========================
struct OnlineAIModel {
    double w[kFeatDim + 1];
    double baseRate;
    int trainSteps;
    double errEma;
    double baseErrEma;

    OnlineAIModel(double initBase = 0.025) {
        reset(initBase);
    }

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

struct AIFeatureInput {
    int spinNo;
    double emaCycle;
    int prevCycle;
    int spinsSinceTriple;
    int lastTripleKind;
    int spinsSince12Sym;
    int trashStreak;
    int twoSym15;
    int dryStreak;
    double avgGap;
    int triples10;
    int lastHitTrigger;
    int consecTripleHits;
    int trashHitsSinceShape;
    double avgTrashBeforeShape;
};

static double cm_sigmoid(double z) {
    if (z > 8.0) z = 8.0;
    if (z < -8.0) z = -8.0;
    return 1.0 / (1.0 + std::exp(-z));
}

static void cm_build_features_v8(const AIFeatureInput &in, double out[kFeatDim]) {
    double denom = std::max(20.0, in.emaCycle);
    double r = std::min(2.5, (double)in.spinNo / denom);
    double phase = 2.0 * M_PI * ((double)in.spinNo / denom);
    double isAfterTriple = (in.spinsSinceTriple <= 2) ? 1.0 : 0.0;
    double isAfterSym    = (in.spinsSince12Sym <= 2) ? 1.0 : 0.0;
    double isTrashNow    = (in.trashStreak >= 3) ? 1.0 : 0.0;
    double trashDueRatio = std::min(2.5, (double)in.trashHitsSinceShape / std::max(1.0, in.avgTrashBeforeShape));

    out[0]  = r;
    out[1]  = r * r * 0.4;
    out[2]  = std::sin(phase);
    out[3]  = std::cos(phase);
    out[4]  = (in.prevCycle >= 130) ? 1.0 : ((in.prevCycle > 0 && in.prevCycle <= 45) ? -0.5 : 0.0);
    out[5]  = (in.prevCycle >= 130 && in.spinNo <= 45) ? 1.0 : 0.0;
    out[6]  = isAfterTriple;
    out[7]  = isAfterSym;
    out[8]  = (in.trashStreak >= 4) ? std::min(2.0, (double)in.trashStreak / 5.0) : 0.0;
    out[9]  = std::min(2.0, (double)in.twoSym15 / 2.0);
    out[10] = std::min(2.5, (double)in.dryStreak / std::max(2.5, in.avgGap));
    out[11] = std::min(2.0, (double)in.triples10 / 2.0);
    out[12] = (isAfterTriple > 0.5 && in.lastHitTrigger == 1) ? 1.0 : 0.0;
    out[13] = (isTrashNow > 0.5 && in.lastHitTrigger == 1) ? 1.0 : 0.0;
    out[14] = (isAfterTriple > 0.5 && in.lastHitTrigger == 3) ? 1.0 : 0.0;
    out[15] = std::min(2.0, (double)in.consecTripleHits) * (isTrashNow > 0.5 ? 1.0 : -0.5);
    out[16] = trashDueRatio;
    out[17] = (isAfterTriple > 0.5 && trashDueRatio >= 0.85) ? 1.0 : 0.0;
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

    if (m.trainSteps == 0) {
        m.errEma = sqErr;
        m.baseErrEma = sqErr;
    } else {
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

struct V81Decision {
    int status;            // 0=Xanh, 1=Vang, 2=Do (DUNG AUTO 3-SYM), 3=Tim (Nghi/Cat lo), 4=Cam (DUNG AUTO CHOT 1-PHAT LE/DOI)
    bool triggerSniper;    // Du dieu kien dung Auto ban 1-2 phat 3-Sym
    bool stop12_1shot;     // Du dieu kien dung Auto chot 1 phat Le/Doi
    bool shapeDueNow;
    bool warn12_12shot;    // Bao som 1-2 phat toi de ra Le/Doi (KHONG dung Auto)
    bool drifting;
    double p3_2shot;
    double lift3;
    double p12_1shot;
    double p12_2shot;
    double lift12;
    NSString *cmd3Text;
    NSString *cycleRuleText;
    NSString *cmd12Text;
    NSString *statText;
};

static V81Decision cm_evaluate_v81(const OnlineAIModel &ai3,
                                   const OnlineAIModel &ai12,
                                   const AIFeatureInput &fin,
                                   int sniperState,    // 0=AUTO_SCAN, 1=SNIPER_3SYM, 2=COOLDOWN_3SYM, 3=SNIPER_12SYM (1 phat)
                                   int sniperShotNo,
                                   int cooldownLeft) {
    V81Decision res;
    double x[kFeatDim];
    cm_build_features_v8(fin, x);

    double p3  = cm_ai_predict(ai3, x);
    double p12 = cm_ai_predict(ai12, x);
    double lift3  = p3 / std::max(0.012, ai3.baseRate);
    double lift12 = p12 / std::max(0.12, ai12.baseRate);

    if (ai3.trainSteps < 60) {
        double fb = 1.0;
        if (fin.prevCycle >= 130 && fin.spinNo >= 8 && fin.spinNo <= 42) fb = 1.85;
        else if (fin.spinNo >= 72 && fin.spinNo <= 112) fb = 1.65;
        if (fin.spinsSinceTriple <= 2) fb += 0.35;
        if (fin.twoSym15 >= 2) fb += 0.35;
        double blend = ai3.trainSteps / 60.0;
        lift3 = blend * lift3 + (1.0 - blend) * fb;
        p3 = std::min(0.85, ai3.baseRate * lift3);
    }

    double trashDueRatio = (double)fin.trashHitsSinceShape / std::max(1.0, fin.avgTrashBeforeShape);
    bool isAfterMainTriple = (fin.spinsSinceTriple <= 2);
    bool isJustAfterTriple = (fin.spinsSinceTriple == 1);
    bool shapeDue = (trashDueRatio >= 0.85);
    res.shapeDueNow = (shapeDue && isAfterMainTriple);

    // 1. Phan tach 2 nac cho Sym Le / Sym Doi:
    //    - Nac 1 (Bao som 1-2v -> KHONG dung Auto): warn12_12shot
    //    - Nac 2 (Chot 1 phat ke tiep dinh cao -> TU DUNG AUTO): stop12_1shot
    double p12_1 = std::min(0.82, std::max(0.04, p12));
    double p12_2 = std::min(0.90, 1.0 - (1.0 - p12_1) * (1.0 - std::max(ai12.baseRate, p12_1 * 0.92)));
    res.p12_1shot = p12_1;
    res.p12_2shot = p12_2;
    res.lift12 = lift12;

    double effAvgGap = std::max(2.5, fin.avgGap);
    bool deepDry = (fin.dryStreak >= (int)std::ceil(effAvgGap * 1.45));

    // Nguong rat chat de dung Auto chot 1 phat Le/Doi (Top 2-4% khoanh khac sac nhat)
    bool stop12 = (lift12 >= 1.72 && p12_1 >= 0.36)
               || (p12_1 >= 0.48)
               || (isJustAfterTriple && deepDry && p12_1 >= 0.34 && lift12 >= 1.45);
    res.stop12_1shot = stop12;
    res.warn12_12shot = (!stop12) && (p12_2 >= 0.48 || lift12 >= 1.28 || (isJustAfterTriple && p12_1 >= 0.27));

    NSString *src12 = isAfterMainTriple
        ? [NSString stringWithFormat:@"SAU %@", cm_triple_upper(fin.lastTripleKind)]
        : [NSString stringWithFormat:@"TỊT %dV", fin.dryStreak];

    if (sniperState == 3 || stop12) {
        res.cmd12Text = [NSString stringWithFormat:@"🛑 %@ → CHỐT LẺ/ĐÔI 1 PHÁT (%.0f%% | x%.1f)",
                         src12, p12_1 * 100.0, lift12];
    } else if (res.warn12_12shot) {
        res.cmd12Text = [NSString stringWithFormat:@"⚡ %@ → 1–2V DỄ RA LẺ/ĐÔI (%.0f%%) • Tự dừng",
                         src12, p12_2 * 100.0];
    } else {
        res.cmd12Text = [NSString stringWithFormat:@"Lẻ/Đôi 1v: %.0f%% | 1–2v: %.0f%% (Giữ Auto)",
                         p12_1 * 100.0, p12_2 * 100.0];
    }

    res.p3_2shot = p3;
    res.lift3 = lift3;
    res.drifting = ai3.isDrifting();

    // 2. Dieu kien dung Auto san 3-Sym (Luon uu tien cao hon keo Le/Doi)
    bool inGoodZone = (fin.prevCycle >= 130 && fin.spinNo >= 6 && fin.spinNo <= 45)
                   || (fin.spinNo >= (int)(fin.emaCycle * 0.60));
    bool triggerSniper = (lift3 >= 2.15 && p3 >= 0.055)
                      || (res.shapeDueNow && inGoodZone && lift3 >= 1.55)
                      || (fin.twoSym15 >= 3 && inGoodZone && lift3 >= 1.60);
    res.triggerSniper = triggerSniper;

    if (sniperState == 1) {
        res.status = 2;
        if (sniperShotNo == 1) {
            res.cmd3Text = res.shapeDueNow
                ? @"🛑 DỪNG AUTO! KÈO 3 SYM SAU HÌNH — BẮN 1/2!"
                : @"🛑 DỪNG AUTO! AI CHỐT 3 SYM — BẮN 1/2!";
        } else {
            res.cmd3Text = @"🔥 PHÁT CUỐI 2/2 (3 SYM) — XỊT HẠ x1 AUTO!";
        }
    } else if (sniperState == 3) {
        res.status = 4; // Mau Cam ruc phan biet han voi Do (3-Sym)
        res.cmd3Text = [NSString stringWithFormat:@"🛑 DỪNG AUTO! CHỐT LẺ/ĐÔI 1 PHÁT (%.0f%%)!", p12_1 * 100.0];
    } else if (sniperState == 2) {
        res.status = 3;
        res.cmd3Text = [NSString stringWithFormat:@"⬇️ XONG 1–2 PHÁT — HẠ x1 BẬT AUTO (%dv)", std::max(1, cooldownLeft)];
    } else if (triggerSniper) {
        res.status = 2;
        res.cmd3Text = @"🛑 KÈO 3 SYM — TỰ DỪNG AUTO BẮN 1–2 PHÁT!";
    } else if (stop12) {
        res.status = 4;
        res.cmd3Text = @"🛑 KÈO LẺ/ĐÔI 1 PHÁT — TỰ DỪNG AUTO!";
    } else if (shapeDue && inGoodZone) {
        res.status = 1;
        res.cmd3Text = @"⚠️ ĐỦ RÁC — CHỜ RA 3 HÌNH LÀ DỪNG AUTO!";
    } else if (lift3 >= 1.45) {
        res.status = 1;
        res.cmd3Text = @"⚠️ SÓNG 3 SYM ẤM — GIỮ AUTO x1 CHỜ CHỐT!";
    } else {
        res.status = 0;
        res.cmd3Text = @"🟢 AUTO x1 — AI ĐANG DÒ 3 SYM & LẺ/ĐÔI";
    }

    if (shapeDue) {
        res.cycleRuleText = [NSString stringWithFormat:@"🔥 Rác→Hình: %d/%.1f (CHÍN KÈO SAU HÌNH!)",
                             fin.trashHitsSinceShape, fin.avgTrashBeforeShape];
    } else {
        res.cycleRuleText = [NSString stringWithFormat:@"Rác→Hình: %d/%.1f | Trước: %@",
                             fin.trashHitsSinceShape, fin.avgTrashBeforeShape,
                             fin.lastHitTrigger == 1 ? @"Sau Hình" : (fin.lastHitTrigger == 3 ? @"Sau Rác" : @"--")];
    }

    res.statText = [NSString stringWithFormat:@"3S(1–2v): %.1f%% (x%.1f) | Lẻ/Đôi(1v): %.0f%% (x%.1f)",
                    p3 * 100.0, lift3, p12_1 * 100.0, lift12];
    return res;
}

// ======================== GIAO
