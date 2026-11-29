#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#include <cmath>
#include <cstring>
#include <vector>
#include <algorithm>
#include <mutex>

// ======================== LINK DONG BO & HUAN LUYEN AI GOOGLE SHEETS ========================
static NSString *const kDefaultWebhookURL = @"https://script.google.com/macros/s/AKfycbwBDKp3FMJfYTZG1EJh_Yc7gg_D1BoECHZ3aEZT4NIfspBm0myKszwHBqb81EdEoR0mDg/exec";

// ======================== DIA CHI BO NHO COIN MASTER 3.5.2800 ========================
static constexpr uintptr_t kSlotMachineManagerTypeInfoRVA   = 112228824ULL; // 0x6B079D8
static constexpr uintptr_t kHiddenItemsDataModelTypeInfoRVA = 112181520ULL; // 0x6AFC110

static constexpr uintptr_t kStaticOffset_Instance         = 0x10;
static constexpr uintptr_t kOffset_Spinning               = 0x121; // bool spinning
static constexpr uintptr_t kOffset_SpinButtonState        = 0x174; // ButtonState spinButtonState
static constexpr uintptr_t kOffset_CurrentSlotResult      = 0x188; // SlotResult currentSlotResult
static constexpr uintptr_t kOffset_IsResumeAutoPending    = 0x1F8; // bool m_IsResumeAutoSpinPending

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

// ======================== DOC / GHI BO NHO AN TOAN (KHONG CRASH) ========================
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

// ======================== ONLINE ADAPTIVE AI V8.4 (500Hz RAM-BRAKE + NUT DUNG SAU 3 SYM RIENG) ========================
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
    int trashRunCount;
};

static double cm_sigmoid(double z) {
    if (z > 8.0) z = 8.0;
    if (z < -8.0) z = -8.0;
    return 1.0 / (1.0 + std::exp(-z));
}

static void cm_build_features_v83(const AIFeatureInput &in, double out[kFeatDim]) {
    double denom = std::max(20.0, in.emaCycle);
    double r = std::min(2.5, (double)in.spinNo / denom);
    double phase = 2.0 * M_PI * ((double)in.spinNo / denom);
    double isAfterTriple = (in.spinsSinceTriple == 1) ? 1.0 : 0.0;
    double isAfterSym    = (in.spinsSince12Sym == 1) ? 1.0 : 0.0;
    double isTrashNow    = (in.trashStreak >= 3) ? 1.0 : 0.0;
    double effAvgTrash   = std::max(1.0, in.avgTrashBeforeShape);
    double trashDueRatio = std::min(2.5, (double)in.trashHitsSinceShape / effAvgTrash);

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

struct V83Decision {
    int status;            // 0=Xanh, 1=Vang, 2=Do (DUNG AUTO 3-SYM), 3=Tim (Nghi), 4=Cam (DUNG AUTO LE/DOI)
    bool triggerSniper;
    bool stop12_1shot;
    bool shapeDueNow;
    bool warn12_12shot;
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

static V83Decision cm_evaluate_v83(const OnlineAIModel &ai3,
                                   const OnlineAIModel &ai12,
                                   const AIFeatureInput &fin,
                                   int sniperState,
                                   int sniperShotNo,
                                   int cooldownLeft) {
    V83Decision res;
    double x[kFeatDim];
    cm_build_features_v83(fin, x);

    double p3  = cm_ai_predict(ai3, x);
    double p12 = cm_ai_predict(ai12, x);
    double lift3  = p3 / std::max(0.012, ai3.baseRate);
    double lift12 = p12 / std::max(0.12, ai12.baseRate);

    if (ai3.trainSteps < 60) {
        double fb = 1.0;
        if (fin.prevCycle >= 130 && fin.spinNo >= 8 && fin.spinNo <= 42) fb = 1.85;
        else if (fin.spinNo >= 72 && fin.spinNo <= 112) fb = 1.65;
        if (fin.spinsSinceTriple == 1) fb += 0.35;
        if (fin.twoSym15 >= 2) fb += 0.35;
        double blend = ai3.trainSteps / 60.0;
        lift3 = blend * lift3 + (1.0 - blend) * fb;
        p3 = std::min(0.85, ai3.baseRate * lift3);
    }

    double effAvgTrash = std::max(1.0, fin.avgTrashBeforeShape);
    bool hasFlipStats  = (fin.trashRunCount >= 2);
    bool isJustAfterTriple = (fin.spinsSinceTriple == 1);
    bool justRolledSym     = (fin.spinsSince12Sym == 1);
    bool trashCountEnough  = (hasFlipStats && ((double)fin.trashHitsSinceShape >= effAvgTrash * 0.85));

    res.shapeDueNow = (trashCountEnough && isJustAfterTriple);

    double p12_1 = std::min(0.82, std::max(0.04, p12));
    double p12_2 = std::min(0.90, 1.0 - (1.0 - p12_1) * (1.0 - std::max(ai12.baseRate, p12_1 * 0.92)));
    res.p12_1shot = p12_1;
    res.p12_2shot = p12_2;
    res.lift12 = lift12;

    double effAvgGap = std::max(2.5, fin.avgGap);
    int preDryTarget = std::max(3, (int)std::floor(effAvgGap));
    bool preDry = (fin.dryStreak >= preDryTarget);

    bool stop12 = (!justRolledSym) && (
                   (isJustAfterTriple && fin.dryStreak >= 2 && p12_1 >= 0.26 && lift12 >= 1.25)
                || (preDry && p12_1 >= 0.30 && lift12 >= 1.32)
                || (lift12 >= 1.55 && p12_1 >= 0.34)
                || (p12_1 >= 0.44)
    );
    res.stop12_1shot = stop12;
    res.warn12_12shot = (!stop12) && (!justRolledSym) && (p12_2 >= 0.48 || lift12 >= 1.25 || (isJustAfterTriple && p12_1 >= 0.24));

    NSString *src12 = isJustAfterTriple
        ? [NSString stringWithFormat:@"SAU %@", cm_triple_upper(fin.lastTripleKind)]
        : [NSString stringWithFormat:@"TỊT %dV", fin.dryStreak];

    if (sniperState == 3 || stop12) {
        res.cmd12Text = [NSString stringWithFormat:@"🛑 %@ → CHỐT LẺ/ĐÔI PHÁT TỚI (%.0f%%)",
                         src12, p12_1 * 100.0];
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

    bool inGoodZone = (fin.prevCycle >= 130 && fin.spinNo >= 6 && fin.spinNo <= 45)
                   || (fin.spinNo >= (int)(fin.emaCycle * 0.60));
    bool triggerSniper = (lift3 >= 2.15 && p3 >= 0.055)
                      || (res.shapeDueNow && inGoodZone && lift3 >= 1.50)
                      || (fin.twoSym15 >= 3 && inGoodZone && lift3 >= 1.60);
    res.triggerSniper = triggerSniper;

    if (sniperState == 1) {
        res.status = 2;
        if (sniperShotNo == 1) {
            res.cmd3Text = res.shapeDueNow
                ? [NSString stringWithFormat:@"🛑 ĐÃ DỪNG! VỪA RA %@ — BẮN 3 SYM 1/2!", cm_triple_upper(fin.lastTripleKind)]
                : @"🛑 ĐÃ DỪNG! AI CHỐT 3 SYM — BẮN 1/2!";
        } else {
            res.cmd3Text = @"🔥 PHÁT CUỐI 2/2 (3 SYM) — XỊT HẠ x1 AUTO!";
        }
    } else if (sniperState == 3) {
        res.status = 4;
        res.cmd3Text = [NSString stringWithFormat:@"🛑 ĐÃ DỪNG! CHỐT LẺ/ĐÔI PHÁT TỚI (%.0f%%)!", p12_1 * 100.0];
    } else if (sniperState == 2) {
        res.status = 3;
        res.cmd3Text = [NSString stringWithFormat:@"⬇️ XONG 1–2 PHÁT — HẠ x1 BẬT AUTO (%dv)", std::max(1, cooldownLeft)];
    } else if (triggerSniper) {
        res.status = 2;
        res.cmd3Text = @"🛑 KÈO 3 SYM — PHANH RAM NGAY LẬP TỨC!";
    } else if (stop12) {
        res.status = 4;
        res.cmd3Text = @"🛑 KÈO LẺ/ĐÔI — PHANH RAM NÂNG CƯỢC!";
    } else if (trashCountEnough && inGoodZone) {
        res.status = 1;
        res.cmd3Text = @"⚠️ ĐÃ ĐỦ CHU KỲ RÁC — CHỜ RA 3 HÌNH!";
    } else if (lift3 >= 1.45) {
        res.status = 1;
        res.cmd3Text = @"⚠️ SÓNG 3 SYM ẤM — GIỮ AUTO x1 CHỜ CHỐT!";
    } else {
        res.status = 0;
        res.cmd3Text = @"🟢 AUTO x1 — AI ĐANG DÒ 3 SYM & LẺ/ĐÔI";
    }

    NSString *avgStr = hasFlipStats ? [NSString stringWithFormat:@"%.1f", effAvgTrash] : @"đang học";
    if (res.shapeDueNow) {
        res.cycleRuleText = [NSString stringWithFormat:@"🔥 Vừa ra %@ — Dễ nổ 3 Sym ngay phát sau!",
                             cm_triple_upper(fin.lastTripleKind)];
    } else if (isJustAfterTriple) {
        res.cycleRuleText = [NSString stringWithFormat:@"Vừa ra %@ | Nổ sau Rác: %d lần (TB đảo: %@)",
                             cm_triple_upper(fin.lastTripleKind), fin.trashHitsSinceShape, avgStr];
    } else if (trashCountEnough) {
        res.cycleRuleText = [NSString stringWithFormat:@"Đã %d lần sau Rác (TB %@) → Chờ ra 3 Hình!",
                             fin.trashHitsSinceShape, avgStr];
    } else {
        res.cycleRuleText = [NSString stringWithFormat:@"Nổ sau Rác: %d lần (TB đảo: %@) | Trước: %@",
                             fin.trashHitsSinceShape, avgStr,
                             fin.lastHitTrigger == 1 ? @"Sau 3 Hình" : (fin.lastHitTrigger == 3 ? @"Sau Rác" : @"--")];
    }

    res.statText = [NSString stringWithFormat:@"3S(1–2v): %.1f%% (x%.1f) | Lẻ/Đôi(1v): %.0f%% (x%.1f)",
                    p3 * 100.0, lift3, p12_1 * 100.0, lift12];
    return res;
}

// ======================== GIAO DIEN NOI V8.4 + NUT DUNG SAU 3 SYM RIENG ========================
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
@property (nonatomic, strong) UIButton *brakeModeBtn;
@property (nonatomic, strong) UIButton *aimBtn;
@property (nonatomic, strong) UIButton *testTapBtn;
@property (nonatomic, strong) UIButton *stopOn3SymBtn;
@property (nonatomic, strong) UIButton *xrayBtn;
@property (nonatomic, strong) UIButton *symModeBtn;
@property (nonatomic, strong) UIButton *syncBtn;

@property (nonatomic, strong) UIView *targetDot;
@property (nonatomic, assign) int autoStopMode;      // 0 = OFF, 1 = 3S ONLY, 2 = ALL
@property (nonatomic, assign) BOOL stopAfter3SymHit; // Nut ON/OFF rieng: No 3 Sym xong tu dung
@property (nonatomic, assign) BOOL useRamBrake;      // YES = Phanh RAM 2ms (x100), NO = Cham ao
@property (nonatomic, assign) BOOL aimEditMode;
@property (nonatomic, assign) CGFloat targetX;
@property (nonatomic, assign) CGFloat targetY;
@property (nonatomic, assign) BOOL targetSavedOnce;
@property (nonatomic, assign) BOOL autoStoppedThisBurst;
@property (nonatomic, assign) int ramBrakeHoldTicks;

// Doc/ghi trang thai nut Spin trong RAM
@property (nonatomic, assign) int32_t idleSpinBtnState;
@property (nonatomic, assign) BOOL hasIdleBtnState;
@property (nonatomic, assign) int32_t liveBtnState;

@property (nonatomic, strong) UIView *xrayPanel;
@property (nonatomic, strong) UILabel *xrayStatusLabel;
@property (nonatomic, strong) UIView *xrayGridView;
@property (nonatomic, assign) BOOL xrayVisible;
@property (nonatomic, assign) BOOL xrayFlipY;
@property (nonatomic, assign) BOOL xraySwapOrient;
@property (nonatomic, assign) BOOL isScanningXRay;
@property (nonatomic, assign) uintptr_t cachedHIModelAddr;

@property (nonatomic, strong) NSTimer *attachTimer;
@property (nonatomic, strong) dispatch_source_t pollTimer;
@property (nonatomic, assign) BOOL minimized;
@property (nonatomic, assign) BOOL hookedOnce;
@property (nonatomic, assign) BOOL didInitialPull;

@property (nonatomic, assign) int currentSpin;
@property (nonatomic, assign) int raidCount;
@property (nonatomic, assign) int attackCount;
@property (nonatomic, assign) int tripleSpinCount;
@property (nonatomic, assign) int tripleShieldCount;
@property (nonatomic, assign) int sym12CountCycle;
@property (nonatomic, assign) int symAfterTripleCycle;
@property (nonatomic, assign) int totalPostTripleOpps;
@property (nonatomic, assign) int totalPostTripleSymHits;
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
@property (nonatomic, assign) int32_t targetSymId;

@property (nonatomic, assign) uintptr_t lastInstance;
@property (nonatomic, assign) uintptr_t lastResultPtr;
@property (nonatomic, assign) uint64_t pollTickCount;
@property (nonatomic, strong) NSString *accountTag;
@property (nonatomic, strong) NSString *webhookURL;
@property (nonatomic, strong) NSString *lastReelText;
@property (nonatomic, strong) NSMutableArray<NSString *> *csvRows;
@property (nonatomic, strong) NSMutableArray<NSString *> *currentCycleLogs;
@end

@implementation CMCounterHUD {
    std::recursive_mutex _stateMutex;
    std::vector<int> _history3Sym;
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
        _targetSymId = 30;
        _autoStopMode = 2;
        _stopAfter3SymHit = YES; // Mac dinh BAT dung sau khi no 3 Sym
        _useRamBrake = YES;
        _aimEditMode = NO;
        _targetSavedOnce = NO;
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
        _didInitialPull = NO;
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
        _accountTag = cm_get_account_tag();
        _lastReelText = @"Đang chờ vào máy quay...";
        _csvRows = [NSMutableArray array];
        _currentCycleLogs = [NSMutableArray array];
        [self loadSavedState];
    }
    return self;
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

- (AIFeatureInput)currentFeatureInputForSpin:(int)spinVal {
    AIFeatureInput fin;
    fin.spinNo = std::max(1, spinVal);
    fin.emaCycle = (self.emaCycle > 10.0) ? self.emaCycle : 85.0;
    fin.prevCycle = _history3Sym.empty() ? 0 : _history3Sym.back();
    fin.spinsSinceTriple = self.spinsSinceTriple;
    fin.lastTripleKind = self.lastTripleKind;
    fin.spinsSince12Sym = self.spinsSince12Sym;
    fin.trashStreak = self.trashStreak;
    fin.twoSym15 = [self sumVec:_twoSymWindow last:15];
    fin.dryStreak = self.dryStreak;
    fin.avgGap = [self currentAvgGap];
    fin.triples10 = [self sumVec:_tripleWindow last:10];
    fin.lastHitTrigger = self.lastHitTrigger;
    fin.consecTripleHits = self.consecTripleHits;
    fin.trashHitsSinceShape = self.trashHitsSinceShape;
    fin.avgTrashBeforeShape = std::max(1.0, self.avgTrashBeforeShape);
    fin.trashRunCount = self.trashRunCount;
    return fin;
}

- (BOOL)hasValidWebhook {
    return (self.webhookURL && [self.webhookURL hasPrefix:@"https://script.google.com/macros/s/"]);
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

- (void)loadSavedState {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _currentSpin            = (int)[ud integerForKey:@"cm_cur_spin"];
    _raidCount              = (int)[ud integerForKey:@"cm_raid_cnt"];
    _attackCount            = (int)[ud integerForKey:@"cm_atk_cnt"];
    _tripleSpinCount        = (int)[ud integerForKey:@"cm_tspin_cnt"];
    _tripleShieldCount      = (int)[ud integerForKey:@"cm_tshield_cnt"];
    _sym12CountCycle        = (int)[ud integerForKey:@"cm_sym12_cyc"];
    _symAfterTripleCycle    = (int)[ud integerForKey:@"cm_sym_after3_cyc"];
    _totalPostTripleOpps    = (int)[ud integerForKey:@"cm_post3_opps"];
    _totalPostTripleSymHits = (int)[ud integerForKey:@"cm_post3_hits"];
    _dryStreak              = (int)[ud integerForKey:@"cm_dry_cnt"];
    _trashStreak            = (int)[ud integerForKey:@"cm_trash_cnt"];
    _lastHitTrigger         = (int)[ud integerForKey:@"cm_last_hit_trig"];
    _consecTripleHits       = (int)[ud integerForKey:@"cm_consec_tri_hits"];
    _trashHitsSinceShape    = (int)[ud integerForKey:@"cm_v83_trash_since_shape"];
    _trashRunCount          = (int)[ud integerForKey:@"cm_v83_trash_run_cnt"];
    double savedAvgTr       = [ud doubleForKey:@"cm_v83_avg_trash_before_shape"];
    if (savedAvgTr >= 1.0) _avgTrashBeforeShape = savedAvgTr;
    double savedEma         = [ud doubleForKey:@"cm_ema_cyc"];
    if (savedEma > 10.0) _emaCycle = savedEma;

    if ([ud objectForKey:@"cm_v81_autostop_mode"]) {
        _autoStopMode = (int)[ud integerForKey:@"cm_v81_autostop_mode"];
    }
    if ([ud objectForKey:@"cm_v84_stop_after_3sym"]) {
        _stopAfter3SymHit = [ud boolForKey:@"cm_v84_stop_after_3sym"];
    }
    if ([ud objectForKey:@"cm_v83_use_ram"]) {
        _useRamBrake = [ud boolForKey:@"cm_v83_use_ram"];
    }
    if ([ud objectForKey:@"cm_v8_tx"] && [ud objectForKey:@"cm_v8_ty"]) {
        _targetX = [ud doubleForKey:@"cm_v8_tx"];
        _targetY = [ud doubleForKey:@"cm_v8_ty"];
        _targetSavedOnce = YES;
    }

    NSInteger sTr           = [ud integerForKey:@"cm_since_tri"];
    if (sTr > 0) _spinsSinceTriple = (int)sTr;
    _lastTripleKind         = (int)[ud integerForKey:@"cm_last_tri_kind"];
    NSInteger s12           = [ud integerForKey:@"cm_since_12"];
    if (s12 > 0) _spinsSince12Sym = (int)s12;
    NSInteger savedSym      = [ud integerForKey:@"cm_target_sym"];
    if (savedSym > 0) _targetSymId = (int32_t)savedSym;

    NSString *savedUrl = [ud stringForKey:@"cm_webhook_url"];
    if (savedUrl && [savedUrl hasPrefix:@"https://script.google.com/macros/s/"]) {
        _webhookURL = savedUrl;
    } else if ([kDefaultWebhookURL hasPrefix:@"https://script.google.com/macros/s/"]) {
        _webhookURL = kDefaultWebhookURL;
    } else {
        _webhookURL = @"";
    }

    NSArray<NSNumber *> *hist = [ud arrayForKey:@"cm_hist_3sym"];
    _history3Sym.clear();
    for (NSNumber *num in hist) _history3Sym.push_back(num.intValue);

    NSArray<NSNumber *> *gaps = [ud arrayForKey:@"cm_sym_gaps"];
    _symGaps.clear();
    for (NSNumber *num in gaps) _symGaps.push_back(num.intValue);

    NSArray<NSNumber *> *spArr = [ud arrayForKey:@"cm_bt_spins"];
    if (spArr.count == 4) {
        for (int i = 0; i < 4; i++) _spinsInState[i] = spArr[i].intValue;
    }
    NSArray<NSNumber *> *htArr = [ud arrayForKey:@"cm_bt_hits"];
    if (htArr.count == 4) {
        for (int i = 0; i < 4; i++) _hitsInState[i] = htArr[i].intValue;
    }

    [self loadWeights:_ai3.w  fromArray:[ud arrayForKey:@"cm_v83_w3"]];
    [self loadWeights:_ai12.w fromArray:[ud arrayForKey:@"cm_v83_w12"]];
    double b3 = [ud doubleForKey:@"cm_v83_b3"];
    if (b3 > 0.005 && b3 < 0.8) _ai3.baseRate = b3;
    double b12 = [ud doubleForKey:@"cm_v83_b12"];
    if (b12 > 0.01 && b12 < 0.8) _ai12.baseRate = b12;
    _ai3.trainSteps  = (int)[ud integerForKey:@"cm_v83_steps3"];
    _ai12.trainSteps = (int)[ud integerForKey:@"cm_v83_steps12"];

    NSArray<NSString *> *rows = [ud arrayForKey:@"cm_csv_rows_v3"];
    if (rows) [_csvRows addObjectsFromArray:rows];
}

- (void)saveState {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:_currentSpin forKey:@"cm_cur_spin"];
    [ud setInteger:_raidCount forKey:@"cm_raid_cnt"];
    [ud setInteger:_attackCount forKey:@"cm_atk_cnt"];
    [ud setInteger:_tripleSpinCount forKey:@"cm_tspin_cnt"];
    [ud setInteger:_tripleShieldCount forKey:@"cm_tshield_cnt"];
    [ud setInteger:_sym12CountCycle forKey:@"cm_sym12_cyc"];
    [ud setInteger:_symAfterTripleCycle forKey:@"cm_sym_after3_cyc"];
    [ud setInteger:_totalPostTripleOpps forKey:@"cm_post3_opps"];
    [ud setInteger:_totalPostTripleSymHits forKey:@"cm_post3_hits"];
    [ud setInteger:_dryStreak forKey:@"cm_dry_cnt"];
    [ud setInteger:_trashStreak forKey:@"cm_trash_cnt"];
    [ud setInteger:_lastHitTrigger forKey:@"cm_last_hit_trig"];
    [ud setInteger:_consecTripleHits forKey:@"cm_consec_tri_hits"];
    [ud setInteger:_trashHitsSinceShape forKey:@"cm_v83_trash_since_shape"];
    [ud setInteger:_trashRunCount forKey:@"cm_v83_trash_run_cnt"];
    [ud setDouble:_avgTrashBeforeShape forKey:@"cm_v83_avg_trash_before_shape"];
    [ud setDouble:_emaCycle forKey:@"cm_ema_cyc"];
    [ud setInteger:_autoStopMode forKey:@"cm_v81_autostop_mode"];
    [ud setBool:_stopAfter3SymHit forKey:@"cm_v84_stop_after_3sym"];
    [ud setBool:_useRamBrake forKey:@"cm_v83_use_ram"];
    if (_targetSavedOnce) {
        [ud setDouble:_targetX forKey:@"cm_v8_tx"];
        [ud setDouble:_targetY forKey:@"cm_v8_ty"];
    }
    [ud setInteger:_spinsSinceTriple forKey:@"cm_since_tri"];
    [ud setInteger:_lastTripleKind forKey:@"cm_last_tri_kind"];
    [ud setInteger:_spinsSince12Sym forKey:@"cm_since_12"];
    [ud setInteger:_targetSymId forKey:@"cm_target_sym"];
    if (_webhookURL) [ud setObject:_webhookURL forKey:@"cm_webhook_url"];

    NSMutableArray *hist = [NSMutableArray arrayWithCapacity:_history3Sym.size()];
    for (int v : _history3Sym) [hist addObject:@(v)];
    [ud setObject:hist forKey:@"cm_hist_3sym"];

    NSMutableArray *gaps = [NSMutableArray arrayWithCapacity:_symGaps.size()];
    for (int v : _symGaps) [gaps addObject:@(v)];
    [ud setObject:gaps forKey:@"cm_sym_gaps"];

    [ud setObject:@[@(_spinsInState[0]), @(_spinsInState[1]), @(_spinsInState[2]), @(_spinsInState[3])] forKey:@"cm_bt_spins"];
    [ud setObject:@[@(_hitsInState[0]),  @(_hitsInState[1]),  @(_hitsInState[2]),  @(_hitsInState[3])]  forKey:@"cm_bt_hits"];

    [ud setObject:[self arrayFromWeights:_ai3.w]  forKey:@"cm_v83_w3"];
    [ud setObject:[self arrayFromWeights:_ai12.w] forKey:@"cm_v83_w12"];
    [ud setDouble:_ai3.baseRate  forKey:@"cm_v83_b3"];
    [ud setDouble:_ai12.baseRate forKey:@"cm_v83_b12"];
    [ud setInteger:_ai3.trainSteps  forKey:@"cm_v83_steps3"];
    [ud setInteger:_ai12.trainSteps forKey:@"cm_v83_steps12"];
    [ud setObject:_csvRows forKey:@"cm_csv_rows_v3"];
    [ud synchronize];
}

// ======================== PHANH RAM < 2ms (CHO X100) + DU PHONG CHAM AO ========================
- (BOOL)ramBrakeAutoSpin:(uintptr_t)inst oldStateOut:(int32_t *)oldOut newStateOut:(int32_t *)newOut {
    if (inst == 0) return NO;
    int32_t curSt = -1;
    if (!cm_safe_read(inst + kOffset_SpinButtonState, &curSt, sizeof(curSt))) return NO;
    int32_t targetIdle = self.hasIdleBtnState ? self.idleSpinBtnState : 0;
    if (oldOut) *oldOut = curSt;
    if (newOut) *newOut = targetIdle;

    BOOL wrote = NO;
    if (curSt >= 0 && curSt <= 5 && curSt != targetIdle) {
        if (cm_safe_write(inst + kOffset_SpinButtonState, &targetIdle, sizeof(targetIdle))) {
            wrote = YES;
        }
    }
    uint8_t pend = 0;
    if (cm_safe_read(inst + kOffset_IsResumeAutoPending, &pend, 1) && pend != 0) {
        uint8_t zero = 0;
        if (cm_safe_write(inst + kOffset_IsResumeAutoPending, &zero, 1)) {
            wrote = YES;
        }
    }
    return wrote;
}

- (UIView *)findUnityViewIn:(UIView *)root {
    if (!root) return nil;
    if (root == self.panelView || root == self.miniBubble || root == self.xrayPanel || root == self.targetDot) {
        return nil;
    }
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

- (void)fireVirtualTapAtSavedTargetNow {
    void (^execTap)(void) = ^{
        UIWindow *win = [self activeWindow];
        if (!win) return;

        CGPoint pt = self.targetSavedOnce
            ? CGPointMake(self.targetX, self.targetY)
            : CGPointMake(win.bounds.size.width * 0.5, win.bounds.size.height * 0.855);

        UIView *unityView = [self findUnityViewIn:win];
        if (!unityView) {
            BOOL pH = self.panelView.hidden, bH = self.miniBubble.hidden;
            BOOL xH = self.xrayPanel.hidden, dH = self.targetDot.hidden;
            self.panelView.hidden = YES; self.miniBubble.hidden = YES;
            self.xrayPanel.hidden = YES; self.targetDot.hidden = YES;
            unityView = [win hitTest:pt withEvent:nil];
            self.panelView.hidden = pH; self.miniBubble.hidden = bH;
            self.xrayPanel.hidden = xH; self.targetDot.hidden = dH;
        }
        if (!unityView) return;

        NSTimeInterval now = [[NSProcessInfo processInfo] systemUptime];
        CMFakeTouch *touch = [[CMFakeTouch alloc] init];
        touch.pointInWin = pt;
        touch.targetWin = win;
        touch.targetView = unityView;
        touch.fakePhase = UITouchPhaseBegan;
        touch.fakeTime = now;
        touch.fakeTapCount = 1;

        NSSet *tSet = [NSSet setWithObject:touch];
        CMFakeEvent *ev = [[CMFakeEvent alloc] init];
        ev.fakeTouches = tSet;
        ev.fakeTime = now;

        [unityView touchesBegan:tSet withEvent:(UIEvent *)ev];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.035 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSTimeInterval tEnd = [[NSProcessInfo processInfo] systemUptime];
            touch.fakePhase = UITouchPhaseEnded;
            touch.fakeTime = tEnd;
            ev.fakeTime = tEnd;
            [unityView touchesEnded:tSet withEvent:(UIEvent *)ev];
        });
    };

    if ([NSThread isMainThread]) execTap();
    else dispatch_async(dispatch_get_main_queue(), execTap);
}

// ======================== KEO BO NAO AI 4000 VONG TU SHEETS ========================
- (void)pullHistoryFromGoogleSheetsForce:(BOOL)force {
    if (![self hasValidWebhook]) return;
    NSString *encAcc = [self.accountTag stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *fullUrl = [NSString stringWithFormat:@"%@?account=%@", self.webhookURL, encAcc ?: @""];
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
        NSArray *csvArr = [dict[@"csv_rows"] isKindOfClass:[NSArray class]] ? dict[@"csv_rows"] : nil;
        NSDictionary *aiDict = [dict[@"ai"] isKindOfClass:[NSDictionary class]] ? dict[@"ai"] : nil;
        double avgGap = [dict[@"avg_gap"] doubleValue];

        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;

            BOOL updated = NO;
            {
                std::lock_guard<std::recursive_mutex> lk(strongSelf->_stateMutex);
                size_t cloudCount = histArr ? histArr.count : 0;
                size_t localCount = strongSelf->_history3Sym.size();

                if (cloudCount > 0 && (force || cloudCount > localCount)) {
                    strongSelf->_history3Sym.clear();
                    for (NSNumber *num in histArr) {
                        int v = num.intValue;
                        if (v > 0) strongSelf->_history3Sym.push_back(v);
                    }
                    if (hitsArr.count == 4) {
                        for (int i = 0; i < 4; i++) strongSelf->_hitsInState[i] = [hitsArr[i] intValue];
                    }
                    if (spinsArr.count == 4) {
                        for (int i = 0; i < 4; i++) strongSelf->_spinsInState[i] = [spinsArr[i] intValue];
                    }
                    if (strongSelf->_symGaps.empty() && avgGap > 0.0) {
                        strongSelf->_symGaps.push_back((int)std::round(avgGap));
                    }
                    if (csvArr && csvArr.count > 0) {
                        [strongSelf.csvRows removeAllObjects];
                        for (id item in csvArr) {
                            if ([item isKindOfClass:[NSString class]]) [strongSelf.csvRows addObject:item];
                        }
                    }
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

            if (updated) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"v8.4 AI: Học %dv | TB đảo %.1f lần Rác",
                                           strongSelf->_ai3.trainSteps, strongSelf.avgTrashBeforeShape];
                [strongSelf saveState];
                [strongSelf refreshUI];
            } else if (force) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"v8.4 AI: Đã đồng bộ (%d mẫu)",
                                           strongSelf->_ai3.trainSteps];
                [strongSelf refreshUI];
            }
        });
    }];
    [task resume];
}

// ======================== DAY DU LIEU LEN SHEETS ========================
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
            @"[v8.4 RAMBrake] X:%d/%d V:%d/%d Do:%d/%d T:%d/%d | Lift %.2fx | Rac->Hinh TB:%.1f | Mau:%d",
            _hitsInState[0], _spinsInState[0],
            _hitsInState[1], _spinsInState[1],
            _hitsInState[2], _spinsInState[2],
            _hitsInState[3], _spinsInState[3],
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

- (UIWindow *)activeWindow {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.isKeyWindow && !w.hidden) return w;
                }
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

    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(14, 54, 282, 322)];
    panel.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.5;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    panel.clipsToBounds = YES;
    [panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    [panel addSubview:[self makeBtn:@"—" frame:CGRectMake(244, 5, 32, 24)
                                 bg:[UIColor colorWithWhite:1.0 alpha:0.20]
                                 fg:UIColor.whiteColor sel:@selector(onMinimize)]];

    self.badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 232, 19)];
    self.badgeLabel.font = [UIFont boldSystemFontOfSize:11];
    self.badgeLabel.textAlignment = NSTextAlignmentCenter;
    self.badgeLabel.adjustsFontSizeToFitWidth = YES;
    self.badgeLabel.minimumScaleFactor = 0.72;
    [panel addSubview:self.badgeLabel];

    self.tierLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 25, 232, 14)];
    self.tierLabel.font = [UIFont boldSystemFontOfSize:9.5];
    self.tierLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.tierLabel];

    self.spinLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 39, 266, 34)];
    self.spinLabel.font = [UIFont monospacedDigitSystemFontOfSize:32 weight:UIFontWeightHeavy];
    self.spinLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.spinLabel];

    self.ruleLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 74, 266, 15)];
    self.ruleLabel.font = [UIFont boldSystemFontOfSize:9.8];
    self.ruleLabel.textAlignment = NSTextAlignmentCenter;
    self.ruleLabel.textColor = [UIColor colorWithRed:0.55 green:0.96 blue:0.86 alpha:1.0];
    self.ruleLabel.adjustsFontSizeToFitWidth = YES;
    self.ruleLabel.minimumScaleFactor = 0.75;
    [panel addSubview:self.ruleLabel];

    self.statLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 91, 266, 14)];
    self.statLabel.font = [UIFont systemFontOfSize:9.8];
    self.statLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.statLabel];

    self.cmd12Label = [[UILabel alloc] initWithFrame:CGRectMake(8, 108, 266, 22)];
    self.cmd12Label.font = [UIFont boldSystemFontOfSize:10];
    self.cmd12Label.textAlignment = NSTextAlignmentCenter;
    self.cmd12Label.layer.cornerRadius = 6;
    self.cmd12Label.clipsToBounds = YES;
    self.cmd12Label.adjustsFontSizeToFitWidth = YES;
    self.cmd12Label.minimumScaleFactor = 0.74;
    [panel addSubview:self.cmd12Label];

    self.scoreLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 134, 266, 14)];
    self.scoreLabel.font = [UIFont systemFontOfSize:10];
    self.scoreLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.scoreLabel];

    self.raLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 150, 262, 14)];
    self.raLabel.font = [UIFont boldSystemFontOfSize:10];
    [panel addSubview:self.raLabel];

    self.lastReelLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 166, 262, 14)];
    self.lastReelLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    self.lastReelLabel.textColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
    [panel addSubview:self.lastReelLabel];

    // Hang 1: Stop AI | Phanh:RAM/Cham | Tam | Test
    self.autoStopBtn = [self makeBtn:@"Stop:ALL" frame:CGRectMake(8, 186, 76, 26)
                                  bg:[UIColor colorWithRed:0.95 green:0.30 blue:0.35 alpha:0.80]
                                  fg:UIColor.whiteColor sel:@selector(onCycleAutoStopMode)];
    [panel addSubview:self.autoStopBtn];

    self.brakeModeBtn = [self makeBtn:@"Phanh:RAM" frame:CGRectMake(88, 186, 74, 26)
                                   bg:[UIColor colorWithRed:0.20 green:0.72 blue:0.55 alpha:0.80]
                                   fg:UIColor.whiteColor sel:@selector(onToggleBrakeMode)];
    [panel addSubview:self.brakeModeBtn];

    self.aimBtn = [self makeBtn:@"🎯 Tâm" frame:CGRectMake(166, 186, 52, 26)
                             bg:[UIColor colorWithRed:0.98 green:0.62 blue:0.15 alpha:0.55]
                             fg:UIColor.whiteColor sel:@selector(onToggleAimMode)];
    [panel addSubview:self.aimBtn];

    self.testTapBtn = [self makeBtn:@"Test" frame:CGRectMake(222, 186, 52, 26)
                                 bg:[UIColor colorWithRed:0.35 green:0.65 blue:0.98 alpha:0.60]
                                 fg:UIColor.whiteColor sel:@selector(onTestBrake)];
    [panel addSubview:self.testTapBtn];

    // Hang 2 (MOI): Nut ON/OFF rieng cho tinh nang "No 3 Sym xong -> Tu dong dung"
    self.stopOn3SymBtn = [self makeBtn:@"🛑 Nổ 3 Sym → Tự dừng: ON" frame:CGRectMake(8, 218, 266, 26)
                                    bg:[UIColor colorWithRed:0.92 green:0.26 blue:0.46 alpha:0.85]
                                    fg:UIColor.whiteColor sel:@selector(onToggleStopAfter3Sym)];
    [panel addSubview:self.stopOn3SymBtn];

    // Hang 3: Chinh tay & No 3 Sym
    UIColor *darkBtn = [UIColor colorWithWhite:1.0 alpha:0.15];
    [panel addSubview:[self makeBtn:@"-1" frame:CGRectMake(8, 250, 36, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onMinus)]];
    [panel addSubview:[self makeBtn:@"+1" frame:CGRectMake(48, 250, 36, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onPlus)]];
    [panel addSubview:[self makeBtn:@"Nổ 3 Sym" frame:CGRectMake(88, 250, 104, 26)
                                 bg:[UIColor colorWithRed:0.95 green:0.55 blue:0.66 alpha:1.0]
                                 fg:UIColor.blackColor sel:@selector(onManual3Sym)]];
    [panel addSubview:[self makeBtn:@"Về 0" frame:CGRectMake(196, 250, 78, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onReset0)]];

    // Hang 4: X-Ray, Sym, Doc, Xoa
    self.xrayBtn = [self makeBtn:@"X-Ray" frame:CGRectMake(8, 282, 58, 26)
                              bg:[UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.35]
                              fg:UIColor.whiteColor sel:@selector(onToggleXRay)];
    [panel addSubview:self.xrayBtn];

    self.symModeBtn = [self makeBtn:@"Sym:30" frame:CGRectMake(70, 282, 62, 26)
                                 bg:[UIColor colorWithRed:0.54 green:0.71 blue:0.98 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onCycleSymId)];
    [panel addSubview:self.symModeBtn];

    self.syncBtn = [self makeBtn:@"Doc:OFF" frame:CGRectMake(136, 282, 78, 26)
                              bg:[UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.35]
                              fg:UIColor.whiteColor sel:@selector(onTapSyncBtn)];
    [panel addSubview:self.syncBtn];

    [panel addSubview:[self makeBtn:@"Xóa" frame:CGRectMake(218, 282, 56, 26)
                                 bg:[UIColor colorWithRed:0.95 green:0.35 blue:0.35 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onClearHistory)]];

    self.panelView = panel;

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(160, 500, 44, 44)];
    dot.backgroundColor = [UIColor colorWithRed:1.0 green:0.35 blue:0.20 alpha:0.80];
    dot.layer.cornerRadius = 22;
    dot.layer.borderWidth = 2.0;
    dot.layer.borderColor = [UIColor colorWithRed:1.0 green:0.85 blue:0.20 alpha:0.90].CGColor;
    UILabel *cross = [[UILabel alloc] initWithFrame:dot.bounds];
    cross.text = @"🎯";
    cross.font = [UIFont systemFontOfSize:20];
    cross.textAlignment = NSTextAlignmentCenter;
    [dot addSubview:cross];
    [dot addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleTargetPan:)]];
    dot.userInteractionEnabled = NO;
    dot.hidden = YES;
    dot.alpha = 0.0;
    self.targetDot = dot;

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

    UIView *xp = [[UIView alloc] initWithFrame:CGRectMake(302, 54, 214, 248)];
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

- (void)ensureAttached {
    UIWindow *win = [self activeWindow];
    if (!win) return;
    if (!self.panelView) [self setupUI];
    if (self.panelView.superview != win) {
        [win addSubview:self.targetDot];
        [win addSubview:self.panelView];
        [win addSubview:self.miniBubble];
        [win addSubview:self.xrayPanel];
        if (!self.targetSavedOnce) {
            self.targetX = win.bounds.size.width * 0.5;
            self.targetY = win.bounds.size.height * 0.855;
        }
        self.targetDot.center = CGPointMake(self.targetX, self.targetY);
        self.targetDot.hidden = !self.aimEditMode;
        self.targetDot.alpha = self.aimEditMode ? 1.0 : 0.0;
    }
    [win bringSubviewToFront:self.targetDot];
    [win bringSubviewToFront:self.panelView];
    [win bringSubviewToFront:self.miniBubble];
    [win bringSubviewToFront:self.xrayPanel];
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

- (void)handleTargetPan:(UIPanGestureRecognizer *)gr {
    UIView *v = gr.view;
    if (!v || !v.superview) return;
    CGPoint t = [gr translationInView:v.superview];
    CGPoint c = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    CGRect bounds = v.superview.bounds;
    c.x = MAX(22, MIN(bounds.size.width - 22, c.x));
    c.y = MAX(22, MIN(bounds.size.height - 22, c.y));
    v.center = c;
    self.targetX = c.x;
    self.targetY = c.y;
    self.targetSavedOnce = YES;
    [gr setTranslation:CGPointZero inView:v.superview];
    if (gr.state == UIGestureRecognizerStateEnded) {
        [self saveState];
        self.lastReelText = [NSString stringWithFormat:@"Đã lưu tâm (%.0f, %.0f) — Bấm Khóa để ẩn!", self.targetX, self.targetY];
        [self refreshUI];
    }
}

- (void)onCycleAutoStopMode {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    if (self.autoStopMode == 2) self.autoStopMode = 1;
    else if (self.autoStopMode == 1) self.autoStopMode = 0;
    else self.autoStopMode = 2;

    if (self.autoStopMode == 2) self.lastReelText = @"Auto-Stop AI: Dừng cả 3 Sym + Chốt 1v Lẻ/Đôi!";
    else if (self.autoStopMode == 1) self.lastReelText = @"Auto-Stop AI: Chỉ dừng khi săn 3 Sym!";
    else self.lastReelText = @"Auto-Stop AI: Đã TẮT (nút Nổ 3 Sym vẫn chạy riêng).";
    [self saveState];
    [self refreshUI];
}

- (void)onToggleStopAfter3Sym {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    self.stopAfter3SymHit = !self.stopAfter3SymHit;
    self.lastReelText = self.stopAfter3SymHit
        ? @"BẬT: Vừa nổ 3 Sym xong là tự phanh dừng ngay!"
        : @"TẮT: Nổ 3 Sym xong vẫn chạy Auto tiếp.";
    [self saveState];
    [self refreshUI];
}

- (void)onToggleBrakeMode {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    self.useRamBrake = !self.useRamBrake;
    self.lastReelText = self.useRamBrake
        ? @"Chế độ: Phanh RAM <2ms (chuẩn tốc độ x100)!"
        : @"Chế độ: Chạm ảo dự phòng (dùng cho speed thấp)!";
    [self saveState];
    [self refreshUI];
}

- (void)onToggleAimMode {
    self.aimEditMode = !self.aimEditMode;
    self.targetDot.userInteractionEnabled = self.aimEditMode;
    self.targetDot.hidden = !self.aimEditMode;
    self.targetDot.alpha = self.aimEditMode ? 1.0 : 0.0;
    if (!self.aimEditMode) {
        [self saveState];
        self.lastReelText = @"Đã khóa & ẩn hẳn tâm ngắm!";
    } else {
        self.targetDot.center = CGPointMake(self.targetX, self.targetY);
        self.lastReelText = @"Kéo 🎯 vào giữa nút QUAY rồi bấm Khóa!";
    }
    [self refreshUI];
}

- (void)onTestBrake {
    if (self.useRamBrake) {
        uintptr_t inst = cm_get_slot_manager_instance();
        int32_t oldSt = -1, newSt = -1;
        BOOL ok = [self ramBrakeAutoSpin:inst oldStateOut:&oldSt newStateOut:&newSt];
        self.lastReelText = ok
            ? [NSString stringWithFormat:@"RAM Phanh OK! (Btn: %d → %d)", oldSt, newSt]
            : [NSString stringWithFormat:@"RAM Test: Btn=%d (Idle=%d)", oldSt, newSt];
    } else {
        self.lastReelText = @"Đã bắn thử chạm ảo!";
        [self fireVirtualTapAtSavedTargetNow];
    }
    [self refreshUI];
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
    if (cached == 0) self.xrayStatusLabel.text = @"Đang dò bản đồ Đào Ô...";

    __weak CMCounterHUD *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        XRayBoardInfo found = cm_find_xray_board_safe(cached);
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
        : [UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.35];
    if (self.xrayVisible) [self triggerXRayScanForce:NO];
}

- (void)onXRayForceScan { _lastXRaySig = nil; [self triggerXRayScanForce:YES]; }
- (void)onXRayFlip { self.xrayFlipY = !self.xrayFlipY; _lastXRaySig = nil; [self renderXRayGrid]; }
- (void)onXRayRotate { self.xraySwapOrient = !self.xraySwapOrient; _lastXRaySig = nil; [self renderXRayGrid]; }

- (void)onPlus {
    { std::lock_guard<std::recursive_mutex> lk(_stateMutex); self.currentSpin += 1; }
    [self saveState]; [self refreshUI];
}
- (void)onMinus {
    { std::lock_guard<std::recursive_mutex> lk(_stateMutex); self.currentSpin = MAX(0, self.currentSpin - 1); }
    [self saveState]; [self refreshUI];
}

- (void)resetCycleCounters {
    std::lock_guard<std::recursive_mutex> lk(_stateMutex);
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.tripleSpinCount = 0;
    self.tripleShieldCount = 0;
    self.sym12CountCycle = 0;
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
    [self saveState];
    [self refreshUI];
}

- (void)onManual3Sym {
    NSDictionary *payload = nil;
    NSString *hitMsg = nil;
    {
        std::lock_guard<std::recursive_mutex> lk(_stateMutex);
        AIFeatureInput fin = [self currentFeatureInputForSpin:self.currentSpin];
        V83Decision curPred = cm_evaluate_v83(_ai3, _ai12, fin, self.sniperState, self.sniperShotNo, self.cooldownLeft);
        int logSt = (curPred.status >= 0 && curPred.status < 4) ? curPred.status : 1;
        [self learnOnlineOn3SymHit];
        payload = [self finalize3SymHitLockedWithSource:@"Manual" statusAtHit:logSt stopped:NO outMsg:&hitMsg];
    }
    if (payload && hitMsg) [self pushPayloadToGoogleDocs:payload statusPrefix:hitMsg];
    [self saveState];
    [self refreshUI];
}

- (void)onCycleSymId {
    {
        std::lock_guard<std::recursive_mutex> lk(_stateMutex);
        if (self.targetSymId == 30) self.targetSymId = 20;
        else if (self.targetSymId == 20) self.targetSymId = 50;
        else self.targetSymId = 30;
    }
    [self saveState];
    [self refreshUI];
}

- (void)onTapSyncBtn {
    NSString *clip = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clip && [clip hasPrefix:@"https://script.google.com/macros/s/"]) {
        self.webhookURL = clip;
        [self saveState];
        [self pullHistoryFromGoogleSheetsForce:YES];
        [self refreshUI];
        return;
    }
    if ([self hasValidWebhook]) {
        self.lastReelText = @"Đang huấn luyện lại AI từ Sheets...";
        [self refreshUI];
        [self pullHistoryFromGoogleSheetsForce:YES];
    } else {
        self.lastReelText = @"Copy link Apps Script rồi bấm nút Doc!";
        [self refreshUI];
    }
}

- (void)onClearHistory {
    {
        std::lock_guard<std::recursive_mutex> lk(_stateMutex);
        _history3Sym.clear();
        _symGaps.clear();
        for (int i = 0; i < 4; i++) { _spinsInState[i] = 0; _hitsInState[i] = 0; }
        _ai3.reset(0.025);
        _ai12.reset(0.22);
        self.emaCycle = 85.0;
        self.lastHitTrigger = 0;
        self.consecTripleHits = 0;
        self.trashHitsSinceShape = 0;
        self.avgTrashBeforeShape = 2.5;
        self.trashRunCount = 0;
        [self.csvRows removeAllObjects];
        [self.currentCycleLogs removeAllObjects];
        self.totalPostTripleOpps = 0;
        self.totalPostTripleSymHits = 0;
        [self resetCycleCounters];
        self.lastReelText = @"Đã xóa AI trên máy (bấm Doc để học lại từ Sheets).";
    }
    [self saveState];
    [self refreshUI];
}

- (void)learnOnlineOn3SymHit {
    for (const auto &ps : _pending3) {
        cm_ai_online_update(_ai3, ps.x, 1.0, 0.024, 0.004);
    }
    BOOL isShapeHit = (self.spinsSinceTriple == 1);
    if (isShapeHit) {
        if (!_history3Sym.empty() && self.trashHitsSinceShape > 0) {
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
    self.emaCycle = (_history3Sym.empty()) ? (double)sp : (0.85 * self.emaCycle + 0.15 * (double)sp);
}

- (NSDictionary *)finalize3SymHitLockedWithSource:(NSString *)source statusAtHit:(int)stAtHit stopped:(BOOL)didStop outMsg:(NSString **)outMsg {
    int spins = MAX(1, self.currentSpin);
    int prevCyc = _history3Sym.empty() ? 0 : _history3Sym.back();
    double avgGap = 0.0;
    if (!_symGaps.empty()) {
        for (int g : _symGaps) avgGap += g;
        avgGap /= _symGaps.size();
    }

    if (stAtHit >= 0 && stAtHit < 4) _hitsInState[stAtHit] += 1;

    _history3Sym.push_back(spins);
    NSUInteger cycNo = _history3Sym.size();
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSString *ts = [df stringFromDate:[NSDate date]];
    NSString *row = [NSString stringWithFormat:@"%@,%@,%lu,%d,%d,%d,%d,%d,%d,%d,%.2f,%d,%d,%@",
                     ts, self.accountTag, (unsigned long)cycNo, spins,
                     self.raidCount, self.attackCount, self.tripleSpinCount, self.tripleShieldCount,
                     self.sym12CountCycle, self.symAfterTripleCycle, avgGap, prevCyc, stAtHit, source];
    [self.csvRows addObject:row];

    NSArray<NSString *> *logsSnapshot = [self.currentCycleLogs copy];
    NSString *hitMsg = [NSString stringWithFormat:@"NỔ 3 SYM (%dv • %@)%@",
                        spins,
                        self.lastHitTrigger == 1 ? @"SAU 3 HÌNH" : @"SAU RÁC",
                        didStop ? @" • ĐÃ DỪNG!" : @""];
    if (outMsg) *outMsg = hitMsg;

    NSMutableDictionary *payload = nil;
    if ([self hasValidWebhook]) {
        payload = [NSMutableDictionary dictionary];
        payload[@"account"] = self.accountTag;
        payload[@"cycle_no"] = @(cycNo);
        payload[@"cycle_row"] = row;
        payload[@"spin_logs"] = logsSnapshot;
        if (cycNo % 5 == 0) {
            payload[@"summary"] = [self buildSummaryText];
        }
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

    int W = _xrayBoard.gridW;
    int H = _xrayBoard.gridH;
    NSMutableString *sig = [NSMutableString stringWithFormat:@"%dx%d|%d|%d|", W, H, self.xrayFlipY, self.xraySwapOrient];
    for (const auto &it : _xrayBoard.items) {
        [sig appendFormat:@"%d,%d,%d,%d,%d,%d;", it.x, it.y, it.w, it.h, it.orientation, it.state];
    }
    for (const auto &c : _xrayBoard.cells) {
        [sig appendFormat:@"%d,%d,%d;", c.x, c.y, c.state];
    }
    if ([sig isEqualToString:_lastXRaySig]) return;
    _lastXRaySig = sig;

    for (UIView *sub in self.xrayGridView.subviews) [sub removeFromSuperview];

    std::vector<int> itemMap(W * H, 0);
    std::vector<int> cellState(W * H, 0);
    for (const auto &c : _xrayBoard.cells) {
        if (c.x >= 0 && c.x < W && c.y >= 0 && c.y < H) cellState[c.y * W + c.x] = c.state;
    }

    int itemId = 1;
    for (const auto &it : _xrayBoard.items) {
        int sw = it.w, sh = it.h;
        BOOL shouldSwap = (it.orientation == 1 || it.orientation == 3);
        if (self.xraySwapOrient) shouldSwap = !shouldSwap;
        if (shouldSwap) std::swap(sw, sh);

        for (int dx = 0; dx < sw; dx++) {
            for (int dy = 0; dy < sh; dy++) {
                int gx = it.x + dx;
                int gy = it.y + dy;
                if (gx >= 0 && gx < W && gy >= 0 && gy < H) itemMap[gy * W + gx] = itemId;
            }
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
            int idx = gy * W + gx;
            int idVal = itemMap[idx];
            int st = cellState[idx];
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
    AIFeatureInput fin = [self currentFeatureInputForSpin:self.currentSpin + 1];
    V83Decision pred = cm_evaluate_v83(_ai3, _ai12, fin, self.sniperState, self.sniperShotNo, self.cooldownLeft);

    UIColor *bgColor, *accentColor, *fgColor;
    NSString *badge = pred.cmd3Text;

    if (!self.hookedOnce) {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
        badge       = @"ĐANG KẾT NỐI GAME...";
    } else if (pred.status == 2) {
        bgColor     = [UIColor colorWithRed:0.46 green:0.06 blue:0.10 alpha:0.95];
        accentColor = [UIColor colorWithRed:1.00 green:0.45 blue:0.52 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.92 blue:0.94 alpha:1.0];
    } else if (pred.status == 4) {
        bgColor     = [UIColor colorWithRed:0.48 green:0.20 blue:0.04 alpha:0.95];
        accentColor = [UIColor colorWithRed:1.00 green:0.78 blue:0.25 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.86 alpha:1.0];
    } else if (pred.status == 1) {
        bgColor     = [UIColor colorWithRed:0.34 green:0.24 blue:0.06 alpha:0.95];
        accentColor = [UIColor colorWithRed:0.99 green:0.88 blue:0.50 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.84 alpha:1.0];
    } else if (pred.status == 3) {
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

    if (pred.drifting) {
        self.tierLabel.text = [NSString stringWithFormat:@"🔄 AI ĐỔI LUẬT (%d mẫu • Btn:%d)", _ai3.trainSteps, self.liveBtnState];
        self.tierLabel.textColor = [UIColor colorWithRed:1.0 green:0.78 blue:0.30 alpha:1.0];
    } else {
        self.tierLabel.text = [NSString stringWithFormat:@"v8.4 PHANH RAM 500Hz (%d mẫu • Btn:%d)", _ai3.trainSteps, self.liveBtnState];
        self.tierLabel.textColor = [UIColor colorWithRed:0.62 green:0.86 blue:1.0 alpha:1.0];
    }

    self.spinLabel.text = [NSString stringWithFormat:@"%d", self.currentSpin];
    self.spinLabel.textColor = accentColor;

    self.ruleLabel.text = pred.cycleRuleText;
    self.statLabel.text = pred.statText;
    self.statLabel.textColor = fgColor;

    self.cmd12Label.text = pred.cmd12Text;
    if (self.sniperState == 3 || pred.stop12_1shot) {
        self.cmd12Label.backgroundColor = [UIColor colorWithRed:1.00 green:0.48 blue:0.10 alpha:0.95];
        self.cmd12Label.textColor = UIColor.blackColor;
    } else if (pred.warn12_12shot) {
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
        self.scoreLabel.text = [NSString stringWithFormat:@"Kèo 3S Đỏ: %d/%d nổ (Lift %.1fx) | %zu CK",
                                redHits, totHits, lift, _history3Sym.size()];
    } else {
        self.scoreLabel.text = [NSString stringWithFormat:@"Đã ghi %zu chu kỳ | TB: %.0f vòng",
                                _history3Sym.size(), self.emaCycle];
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

    if (self.stopAfter3SymHit) {
        [self.stopOn3SymBtn setTitle:@"🛑 Nổ 3 Sym → Tự dừng: ON" forState:UIControlStateNormal];
        self.stopOn3SymBtn.backgroundColor = [UIColor colorWithRed:0.92 green:0.26 blue:0.46 alpha:0.85];
    } else {
        [self.stopOn3SymBtn setTitle:@"🛑 Nổ 3 Sym → Tự dừng: OFF" forState:UIControlStateNormal];
        self.stopOn3SymBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    }

    [self.brakeModeBtn setTitle:(self.useRamBrake ? @"Phanh:RAM" : @"Phanh:Chạm") forState:UIControlStateNormal];
    self.brakeModeBtn.backgroundColor = self.useRamBrake
        ? [UIColor colorWithRed:0.20 green:0.72 blue:0.55 alpha:0.80]
        : [UIColor colorWithRed:0.55 green:0.55 blue:0.85 alpha:0.70];

    [self.aimBtn setTitle:(self.aimEditMode ? @"🎯 Khóa" : @"🎯 Tâm") forState:UIControlStateNormal];
    self.aimBtn.backgroundColor = self.aimEditMode
        ? [UIColor colorWithRed:0.20 green:0.80 blue:0.40 alpha:0.85]
        : [UIColor colorWithRed:0.98 green:0.62 blue:0.15 alpha:0.55];

    [self.symModeBtn setTitle:[NSString stringWithFormat:@"Sym:%d", self.targetSymId] forState:UIControlStateNormal];

    BOOL synced = [self hasValidWebhook];
    [self.syncBtn setTitle:(synced ? @"Doc:ON" : @"Doc:OFF") forState:UIControlStateNormal];
    self.syncBtn.backgroundColor = synced
        ? [UIColor colorWithRed:0.25 green:0.75 blue:0.45 alpha:0.65]
        : [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.25];
}

// ======================== VONG QUET BO NHO 500Hz (2ms) — PHANH TRUC TIEP ========================
- (void)pollMemoryOnce {
    self.pollTickCount++;

    if (self.xrayVisible && self.cachedHIModelAddr != 0 && (self.pollTickCount % 250 == 0)) {
        uintptr_t unityBase = cm_get_unity_base();
        uintptr_t targetKlass = 0;
        if (unityBase != 0 && cm_safe_read(unityBase + kHiddenItemsDataModelTypeInfoRVA, &targetKlass, 8)) {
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

    uintptr_t inst = cm_get_slot_manager_instance();
    if (inst == 0) return;

    // Giu phanh RAM trong khoang 30-60ms sau khi kich hoat de game o x100 khong kip tu bat lai Auto
    if (self.ramBrakeHoldTicks > 0) {
        self.ramBrakeHoldTicks -= 1;
        [self ramBrakeAutoSpin:inst oldStateOut:NULL newStateOut:NULL];
    }

    if (self.pollTickCount % 10 == 0) {
        uint8_t isSpin = 1;
        int32_t btnSt = -1;
        if (cm_safe_read(inst + kOffset_Spinning, &isSpin, 1) &&
            cm_safe_read(inst + kOffset_SpinButtonState, &btnSt, 4)) {
            self.liveBtnState = btnSt;
            if (isSpin == 0 && btnSt >= 0 && btnSt <= 5) {
                self.idleSpinBtnState = btnSt;
                self.hasIdleBtnState = YES;
            }
        }
    }

    uintptr_t resPtr = 0;
    if (!cm_safe_read(inst + kOffset_CurrentSlotResult, &resPtr, sizeof(resPtr))) return;

    if (inst != self.lastInstance) {
        self.lastInstance = inst;
        self.lastResultPtr = resPtr;
        if (!self.hookedOnce) {
            self.hookedOnce = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.lastReelText = [self hasValidWebhook]
                    ? [NSString stringWithFormat:@"v8.4 (%@) — Đang tải não AI...", self.accountTag]
                    : [NSString stringWithFormat:@"v8.4 (%@) — Chưa gắn link Sheets", self.accountTag];
                [self refreshUI];
                if (!self.didInitialPull && [self hasValidWebhook]) {
                    self.didInitialPull = YES;
                    [self pullHistoryFromGoogleSheetsForce:NO];
                }
            });
        }
        return;
    }

    if (resPtr == 0) {
        self.lastResultPtr = 0;
        return;
    }
    if (resPtr == self.lastResultPtr) return;

    uintptr_t symPtr = 0;
    if (!cm_safe_read(resPtr + kOffset_SlotResult_Symbols, &symPtr, sizeof(symPtr)) || symPtr == 0) {
        return;
    }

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
        int dtSec = 0;
        if (self.lastSpinTimestamp > 0) {
            dtSec = (int)std::min(9999.0, std::max(0.0, nowTs - self.lastSpinTimestamp));
        }
        self.lastSpinTimestamp = nowTs;

        AIFeatureInput preFin = [self currentFeatureInputForSpin:self.currentSpin + 1];
        double preFeat[kFeatDim];
        cm_build_features_v83(preFin, preFeat);

        V83Decision prePred = cm_evaluate_v83(_ai3, _ai12, preFin, self.sniperState, self.sniperShotNo, self.cooldownLeft);
        int predSt = (prePred.status >= 0 && prePred.status < 4) ? prePred.status : (prePred.status == 4 ? 1 : 0);
        _spinsInState[predSt] += 1;

        self.currentSpin += 1;
        if (self.stop12Cooldown > 0) self.stop12Cooldown -= 1;

        int32_t tSym = self.targetSymId;
        int nSym = (s1 == tSym ? 1 : 0) + (s2 == tSym ? 1 : 0) + (s3 == tSym ? 1 : 0);
        BOOL is3Pig    = (s1 == 4 && s2 == 4 && s3 == 4);
        BOOL is3Hammer = (s1 == 3 && s2 == 3 && s3 == 3);
        BOOL is3Spin   = (s1 == 6 && s2 == 6 && s3 == 6);
        BOOL is3Shield = (s1 == 5 && s2 == 5 && s3 == 5);

        int curTripleType = is3Pig ? 1 : (is3Hammer ? 2 : (is3Spin ? 3 : (is3Shield ? 4 : 0)));

        if (self.lastSpinTripleType > 0) {
            self.totalPostTripleOpps += 1;
            if (nSym == 1 || nSym == 2) {
                self.symAfterTripleCycle += 1;
                self.totalPostTripleSymHits += 1;
            }
        }
        self.lastSpinTripleType = curTripleType;

        int twoSym15 = [self sumVec:_twoSymWindow last:15];
        if (self.currentCycleLogs.count < 300) {
            NSString *slog = [NSString stringWithFormat:@"%d,%d,%d,%d,%d,%d,%d,%.0f,%d,%d",
                              self.currentSpin, s1, s2, s3, nSym, curTripleType, predSt,
                              prePred.p3_2shot * 100.0, twoSym15, dtSec];
            [self.currentCycleLogs addObject:slog];
        }

        if (is3Pig)    self.raidCount += 1;
        if (is3Hammer) self.attackCount += 1;
        if (is3Spin)   self.tripleSpinCount += 1;
        if (is3Shield) self.tripleShieldCount += 1;

        PendingSample curSample;
        std::memcpy(curSample.x, preFeat, sizeof(preFeat));
        curSample.age = 0;

        if (nSym == 3) {
            // NUT RIENG: No 3 Sym xong -> Tu dong phanh dung ngay lap tuc!
            BOOL didStopOn3Sym = NO;
            if (self.stopAfter3SymHit) {
                didStopOn3Sym = YES;
                if (self.useRamBrake) {
                    [self ramBrakeAutoSpin:inst oldStateOut:NULL newStateOut:NULL];
                    self.ramBrakeHoldTicks = 30; // Giu phanh 60ms chong game tu bat lai Auto o x100
                } else {
                    needVirtualTap = YES;
                }
            }
            _pending3.push_back(curSample);
            [self learnOnlineOn3SymHit];
            uploadPayload = [self finalize3SymHitLockedWithSource:@"Auto" statusAtHit:predSt stopped:didStopOn3Sym outMsg:&uploadPrefix];
        } else {
            for (const auto &ps : _pending12) {
                cm_ai_online_update(_ai12, ps.x, (nSym == 1 || nSym == 2) ? 1.0 : 0.0, 0.022, 0.0025);
            }
            _pending12.clear();
            _pending12.push_back(curSample);

            _pending3.push_back(curSample);
            for (auto &ps : _pending3) ps.age += 1;
            while (!_pending3.empty() && _pending3.front().age >= 2) {
                cm_ai_online_update(_ai3, _pending3.front().x, 0.0, 0.024, 0.004);
                _pending3.erase(_pending3.begin());
            }

            _twoSymWindow.push_back(nSym == 2 ? 1 : 0);
            if (_twoSymWindow.size() > 20) _twoSymWindow.erase(_twoSymWindow.begin());

            _tripleWindow.push_back(curTripleType > 0 ? 1 : 0);
            if (_tripleWindow.size() > 15) _tripleWindow.erase(_tripleWindow.begin());

            if (nSym == 1 || nSym == 2) {
                self.sym12CountCycle += 1;
                int gap = self.dryStreak + 1;
                _symGaps.push_back(gap);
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

            AIFeatureInput nextFin = [self currentFeatureInputForSpin:self.currentSpin + 1];
            V83Decision nextPred = cm_evaluate_v83(_ai3, _ai12, nextFin,
                                                   self.sniperState, self.sniperShotNo, self.cooldownLeft);

            BOOL shouldFireStop = NO;

            if (self.sniperState == 1) {
                if (self.sniperShotNo == 1 && (nSym == 2 || curTripleType > 0 || nextPred.lift3 >= 1.65)) {
                    self.sniperShotNo = 2;
                } else {
                    self.sniperState = 2;
                    self.cooldownLeft = 10;
                    self.sniperShotNo = 0;
                    self.autoStoppedThisBurst = NO;
                }
            } else if (self.sniperState == 3) {
                self.sniperState = 0;
                self.stop12Cooldown = 4;
                self.autoStoppedThisBurst = NO;
                if (nextPred.triggerSniper) {
                    self.sniperState = 1;
                    self.sniperShotNo = 1;
                    if (self.autoStopMode >= 1) {
                        self.autoStoppedThisBurst = YES;
                        shouldFireStop = YES;
                    }
                }
            } else if (self.sniperState == 2) {
                self.cooldownLeft -= 1;
                if (self.cooldownLeft <= 0) {
                    self.sniperState = 0;
                    self.autoStoppedThisBurst = NO;
                }
            } else {
                if (nextPred.triggerSniper) {
                    self.sniperState = 1;
                    self.sniperShotNo = 1;
                    if (self.autoStopMode >= 1 && !self.autoStoppedThisBurst) {
                        self.autoStoppedThisBurst = YES;
                        shouldFireStop = YES;
                    }
                } else if (self.stop12Cooldown == 0 && nSym == 0 && nextPred.stop12_1shot) {
                    self.sniperState = 3;
                    if (self.autoStopMode == 2 && !self.autoStoppedThisBurst) {
                        self.autoStoppedThisBurst = YES;
                        shouldFireStop = YES;
                    }
                }
            }

            if (shouldFireStop) {
                if (self.useRamBrake) {
                    [self ramBrakeAutoSpin:inst oldStateOut:NULL newStateOut:NULL];
                    self.ramBrakeHoldTicks = 15; // Giu phanh 30ms cho x100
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
        if (needVirtualTap) [self fireVirtualTapAtSavedTargetNow];
        if (uploadPayload && uploadPrefix) {
            [self pushPayloadToGoogleDocs:uploadPayload statusPrefix:uploadPrefix];
        }
        [self saveState];
        [self refreshUI];
    });
}

- (void)start {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self ensureAttached];
        self.attachTimer = [NSTimer scheduledTimerWithTimeInterval:1.5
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
