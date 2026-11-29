#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#include <cmath>
#include <cstring>
#include <vector>
#include <algorithm>

// ======================== LINK DONG BO 2 CHIEU GOOGLE SHEETS ========================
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

static int cm_classify_state(int32_t s1, int32_t s2, int32_t s3, int nSym, int tripleType) {
    if (nSym == 2) return 2;
    if (nSym == 1) return 1;
    if (tripleType == 1) return 3;
    if (tripleType == 2) return 4;
    if (tripleType == 3) return 5;
    if (tripleType == 4) return 6;
    if (tripleType == 5 || (s1 > 0 && s1 == s2 && s2 == s3 && (s1 == 1 || s1 == 2))) return 7;
    return 0;
}

static NSString* cm_state_upper_name(int st) {
    switch (st) {
        case 1: return @"1-SYM";
        case 2: return @"2-SYM";
        case 3: return @"3 HEO";
        case 4: return @"3 BÚA";
        case 5: return @"3 SPIN";
        case 6: return @"3 KHIÊN";
        case 7: return @"3 TÚI/XU";
        default: return @"RÁC";
    }
}

// ======================== HE THONG V6.2 PULSE SNIPER (NHAP 1-2 -> HA X1 -> NANG LAI) ========================
struct MarkovBrain {
    int tot[8]  = {0};
    int n1[8]   = {0};
    int n2[8]   = {0};
    int h3[8]   = {0};
    int h10[8]  = {0};

    int totalSamples() const {
        int s = 0;
        for (int i = 0; i < 8; i++) s += tot[i];
        return s;
    }
};

struct V62Context {
    int dryStreak;
    double avgSymGap;
    int trashStreak;
    int twoSymInLast15;
    int twoSymInLast20;
    int spinsSince2Sym;
    // Trang thai may Nhap - Xa - Nang
    int pulseState;       // 0 = IDLE (x1), 1 = BURST (Nang 1-2 phat), 2 = RETREAT (Ha x1 N phat), 3 = COOLDOWN (Het 10 dan)
    int burstLeft;        // So phat nang cuoc con lai trong dot nhap hien tai
    int burstShotsCur;    // So phat da ban trong dot nhap hien tai
    int retreatLeft;      // So phat x1 con lai truoc khi nang lai / het cat lo
    int totalBurstShots;  // Tong so vien dan cuoc to da dung trong dot song (max 10)
    int pulseReason;      // 0 = Dinh song, 1 = Nha 2-Sym nang som, 2 = Boi them 1 phat 2-Sym, 3 = Het nhip xa nang lai
};

struct V62Prediction {
    int status;          // 0=Xanh (x1), 1=Vang (Ha x1 / Chuan bi), 2=Do (Nang cuoc 1-2 phat), 3=Tim (Cat lo / Khe chet)
    bool reboundMode;
    bool inMacro;
    bool inMicro;
    bool hot2Sym;
    bool triggerEntry;   // Co du dieu kien bat dau dot nhap 1-2 phat khong
    bool sym12Hot;
    int macroLow, macroHigh;
    int microLow, microHigh;
    double pNext10;
    double pAnySym2;
    double pDoubleSym2;
    NSString *cmd3SymText;
    NSString *zoneSubText;
    NSString *cmd12SymText;
};

struct WeightedPoint {
    double val;
    double w;
};

static V62Prediction cm_predict_v62(const std::vector<int> &history,
                                    int currentSpin,
                                    const std::vector<int> &recentStates,
                                    const MarkovBrain &brain,
                                    const V62Context &ctx) {
    V62Prediction res;
    int n = (int)history.size();
    int prevCycle = (n > 0) ? history.back() : 0;

    // 1. Phan vi tu lich su cua chinh acc nay
    std::vector<int> sortedHist;
    double histSum = 0.0;
    int maxHist = 0;
    for (int v : history) {
        if (v <= 0) continue;
        sortedHist.push_back(v);
        histSum += v;
        if (v > maxHist) maxHist = v;
    }
    std::sort(sortedHist.begin(), sortedHist.end());
    int sn = (int)sortedHist.size();
    int p80 = (sn >= 5) ? sortedHist[std::min(sn - 1, (int)(sn * 0.80))] : 140;
    int reboundThresh = std::max(125, std::min(165, p80));
    res.reboundMode = (prevCycle >= reboundThresh);

    // 2. Multi-Modal KDE
    std::vector<WeightedPoint> pts;
    for (int i = 0; i < n; i++) {
        int v = history[i];
        if (v <= 0) continue;
        int age = (n - 1) - i;
        double w = std::exp(-0.075 * age);
        if (res.reboundMode && i > 0 && history[i - 1] >= reboundThresh) {
            w *= 2.75;
        }
        pts.push_back({(double)v, w});
    }

    double priorScale = (sn >= 15) ? 0.30 : (sn >= 6 ? 0.60 : 1.0);
    if (res.reboundMode) {
        pts.push_back({16.0, 0.85 * priorScale});
        pts.push_back({34.0, 1.35 * priorScale});
        pts.push_back({75.0, 0.70 * priorScale});
    } else {
        pts.push_back({38.0, 0.75 * priorScale});
        pts.push_back({72.0, 0.90 * priorScale});
        pts.push_back({102.0, 1.15 * priorScale});
        pts.push_back({138.0, 0.90 * priorScale});
        pts.push_back({172.0, 0.55 * priorScale});
    }

    double wTotal = 0.0, wMean = 0.0, maxPt = 0.0;
    for (const auto &pt : pts) {
        wTotal += pt.w;
        wMean += pt.val * pt.w;
        if (pt.val > maxPt) maxPt = pt.val;
    }
    wMean /= std::max(1e-9, wTotal);

    double wVar = 0.0;
    for (const auto &pt : pts) {
        double d = pt.val - wMean;
        wVar += pt.w * d * d;
    }
    double stdDev = std::sqrt(std::max(80.0, wVar / std::max(1e-9, wTotal)));
    double bw = std::min(10.5, std::max(5.5, 0.65 * stdDev * std::pow(std::max(4.0, wTotal), -0.2)));

    int sNow = std::max(1, currentSpin);
    int gridMax = std::max((int)maxPt + (int)(bw * 2.5) + 20, sNow + 30);
    std::vector<double> pdf(gridMax + 1, 0.0);
    double totalArea = 0.0;

    for (int g = 1; g <= gridMax; g++) {
        double val = 0.0;
        for (const auto &pt : pts) {
            double z = ((double)g - pt.val) / bw;
            val += pt.w * std::exp(-0.5 * z * z);
        }
        pdf[g] = val;
        totalArea += val;
    }
    for (int g = 1; g <= gridMax; g++) pdf[g] /= std::max(1e-12, totalArea);

    double remMass = 0.0, next10Mass = 0.0, maxRemPdf = 0.0;
    for (int g = sNow; g <= gridMax; g++) {
        remMass += pdf[g];
        if (g < sNow + 10) next10Mass += pdf[g];
        if (pdf[g] > maxRemPdf) maxRemPdf = pdf[g];
    }
    double baseP10 = (remMass > 1e-9) ? (next10Mass / remMass) : 0.0;

    // 3. Khoanh Vung lon (24v) va dinh sac (10v) ben trong
    const int macroW = 24;
    int macroLow = sNow;
    int macroHigh = std::min(gridMax, sNow + macroW - 1);
    if (remMass > 1e-9) {
        double bestScore = -1.0;
        int bestSt = sNow;
        int endLim = std::max(sNow, gridMax - macroW + 1);
        for (int st = sNow; st <= endLim; st++) {
            double sumW = 0.0;
            for (int k = 0; k < macroW; k++) sumW += pdf[st + k];
            double cond = sumW / remMass;
            if (cond > bestScore) { bestScore = cond; bestSt = st; }
        }
        macroLow = bestSt;
        macroHigh = bestSt + macroW - 1;
    }

    const int microW = 10;
    int mStartMin = std::max(sNow, macroLow);
    int mStartMax = std::max(mStartMin, std::min(macroHigh - microW + 1, gridMax - microW + 1));
    int microLow = mStartMin;
    int microHigh = std::min(gridMax, mStartMin + microW - 1);
    if (remMass > 1e-9) {
        double bestM = -1.0;
        int bestMSt = mStartMin;
        for (int st = mStartMin; st <= mStartMax; st++) {
            double sumW = 0.0;
            for (int k = 0; k < microW; k++) sumW += pdf[st + k];
            double cond = sumW / remMass;
            if (cond > bestM) { bestM = cond; bestMSt = st; }
        }
        microLow = bestMSt;
        microHigh = bestMSt + microW - 1;
    }
    res.macroLow = macroLow;
    res.macroHigh = macroHigh;
    res.microLow = microLow;
    res.microHigh = microHigh;

    // 4. Nao Markov: Du doan 1-2 bam toi cho Sym Le/Doi & he so dan duong 3-Sym
    int sumTot = 0, sumN1 = 0, sumN2 = 0, sumH3 = 0, sumH10 = 0;
    for (int i = 0; i < 8; i++) {
        sumTot += brain.tot[i];
        sumN1  += brain.n1[i];
        sumN2  += brain.n2[i];
        sumH3  += brain.h3[i];
        sumH10 += brain.h10[i];
    }
    double baseN1  = (sumTot >= 40) ? ((double)sumN1 / sumTot) : 0.16;
    double baseN2  = (sumTot >= 40) ? ((double)sumN2 / sumTot) : 0.06;
    double baseH3  = (sumTot >= 60 && sumH3 >= 3)  ? ((double)sumH3 / sumTot)  : 0.032;
    double baseH10 = (sumTot >= 60 && sumH10 >= 5) ? ((double)sumH10 / sumTot) : 0.105;

    int lastSt = recentStates.empty() ? 0 : recentStates.back();

    double p1Cond = (brain.n1[lastSt] + 14.0 * baseN1) / (brain.tot[lastSt] + 14.0);
    double p2Cond = (brain.n2[lastSt] + 14.0 * baseN2) / (brain.tot[lastSt] + 14.0);
    double effAvgGap = (ctx.avgSymGap > 1.5) ? ctx.avgSymGap : 4.4;

    double gapRatio1 = (ctx.dryStreak + 1.0) / effAvgGap;
    double pressure1 = std::min(1.50, std::max(0.84, 0.82 + 0.25 * gapRatio1));
    double p1_s1 = std::min(0.58, p1Cond * pressure1);
    double p2_s1 = std::min(0.32, p2Cond * pressure1);
    double pAny_s1 = std::min(0.70, p1_s1 + p2_s1);

    double gapRatio2 = (ctx.dryStreak + 2.0) / effAvgGap;
    double pressure2 = std::min(1.55, std::max(0.85, 0.82 + 0.25 * gapRatio2));
    double p2_s2 = std::min(0.32, baseN2 * pressure2);
    double pAny_s2 = std::min(0.72, (baseN1 + baseN2) * pressure2);

    res.pAnySym2    = std::min(0.84, 1.0 - (1.0 - pAny_s1) * (1.0 - pAny_s2));
    res.pDoubleSym2 = std::min(0.48, 1.0 - (1.0 - p2_s1)   * (1.0 - p2_s2));

    res.sym12Hot = (res.pAnySym2 >= 0.48 || res.pDoubleSym2 >= 0.16);
    if (res.sym12Hot) {
        NSString *why = @"NHỊP ĐẸP";
        if (lastSt != 0 && (p1Cond + p2Cond) >= (baseN1 + baseN2) * 1.10) {
            why = [NSString stringWithFormat:@"SAU %@", cm_state_upper_name(lastSt)];
        } else if (ctx.dryStreak >= std::max(4, (int)std::round(effAvgGap))) {
            why = [NSString stringWithFormat:@"TỊT %dV", ctx.dryStreak];
        } else if (ctx.twoSymInLast15 >= 2) {
            why = @"MỒI DÀY";
        }
        if (res.pDoubleSym2 >= 0.16) {
            res.cmd12SymText = [NSString stringWithFormat:@"⚡ %@ → 1–2V DỄ RA ĐÔI/LẺ (%.0f%% | Đôi %.0f%%)",
                                why, res.pAnySym2 * 100.0, res.pDoubleSym2 * 100.0];
        } else {
            res.cmd12SymText = [NSString stringWithFormat:@"⚡ %@ → 1–2 BẤM NỮA DỄ RA SYM (%.0f%%)",
                                why, res.pAnySym2 * 100.0];
        }
    } else {
        res.cmd12SymText = [NSString stringWithFormat:@"Lẻ/Đôi 2v tới: %.0f%% (Đôi %.0f%%) — Chưa rõ",
                            res.pAnySym2 * 100.0, res.pDoubleSym2 * 100.0];
    }

    double bestMarkovLift = 1.0;
    int checkCnt = std::min((int)recentStates.size(), 3);
    for (int k = 0; k < checkCnt; k++) {
        int st = recentStates[recentStates.size() - 1 - k];
        double pH3  = (brain.h3[st]  + 10.0 * baseH3)  / (brain.tot[st] + 10.0);
        double pH10 = (brain.h10[st] + 12.0 * baseH10) / (brain.tot[st] + 12.0);
        double lift = 0.62 * (pH3 / std::max(1e-6, baseH3)) + 0.38 * (pH10 / std::max(1e-6, baseH10));
        if (k == 1) lift = 1.0 + (lift - 1.0) * 0.75;
        if (k == 2) lift = 1.0 + (lift - 1.0) * 0.50;
        if (k == 0 || lift > bestMarkovLift) bestMarkovLift = lift;
    }
    bestMarkovLift = std::min(1.60, std::max(0.78, bestMarkovLift));

    bool hot2Sym = (ctx.twoSymInLast20 >= 3 || (ctx.twoSymInLast15 >= 2 && ctx.spinsSince2Sym <= 3));
    double symMult = bestMarkovLift;
    if (hot2Sym) symMult *= 1.25;
    else if (ctx.trashStreak >= 8) symMult *= 1.12;
    symMult = std::min(1.85, std::max(0.75, symMult));

    double pNext10 = std::min(0.92, std::max(0.01, baseP10 * symMult));
    res.pNext10 = pNext10;
    res.hot2Sym = hot2Sym;

    double curRelDensity = (maxRemPdf > 1e-12) ? (pdf[sNow] / maxRemPdf) : 0.0;
    int hardTailCap = std::max((sn >= 6 ? maxHist + 8 : 190), 185);
    res.inMacro = (currentSpin >= macroLow && currentSpin <= macroHigh);
    res.inMicro = (currentSpin >= microLow && currentSpin <= microHigh);

    res.triggerEntry = (res.inMicro && pNext10 >= 0.18)
                    || (res.inMacro && hot2Sym && pNext10 >= 0.14)
                    || (res.inMacro && symMult >= 1.15 && pNext10 >= 0.17)
                    || (res.reboundMode && res.inMicro && pNext10 >= 0.15);

    // 5. HIEN THI LENH THEO MAY TRANG THAI NHAP - XA - NANG
    if (currentSpin > hardTailCap) {
        res.status = 3;
        res.cmd3SymText = @"🟣 VƯỢT TRẦN — GIỮ CỨNG x1!";
    } else if (ctx.pulseState == 3) {
        res.status = 3;
        res.cmd3SymText = [NSString stringWithFormat:@"🛑 HẾT 10 ĐẠN — CẮT LỖ x1 (%dv)", std::max(1, ctx.retreatLeft)];
    } else if (ctx.pulseState == 1) {
        res.status = 2;
        int curShot = ctx.burstShotsCur + 1;
        int totInBurst = ctx.burstShotsCur + std::max(1, ctx.burstLeft);
        if (ctx.pulseReason == 2) {
            res.cmd3SymText = @"🔥 NHÁ 2-SYM — BỒI THÊM 1 PHÁT!";
        } else if (ctx.pulseReason == 1) {
            res.cmd3SymText = [NSString stringWithFormat:@"⚡ 2-SYM — NÂNG LẠI (%d/%d)!", curShot, totInBurst];
        } else if (ctx.pulseReason == 3) {
            res.cmd3SymText = [NSString stringWithFormat:@"🔥 NÂNG LẠI NGAY — PHÁT %d/%d!", curShot, totInBurst];
        } else {
            res.cmd3SymText = [NSString stringWithFormat:@"🚨 NÂNG CƯỢC — BẮN PHÁT %d/%d!", curShot, totInBurst];
        }
    } else if (ctx.pulseState == 2) {
        res.status = 1;
        res.cmd3SymText = [NSString stringWithFormat:@"⬇️ HẠ x1 — XẢ %d PHÁT RỒI NÂNG LẠI", std::max(1, ctx.retreatLeft)];
    } else if (res.triggerEntry && ctx.totalBurstShots < 10) {
        // Vua cham cua vung nong (truoc khi chuyen state) -> bao nang luon
        res.status = 2;
        res.cmd3SymText = hot2Sym
            ? @"🚨 MỒI 2-SYM — NÂNG BẮN 1/2!"
            : @"🚨 VÀO SÓNG — NÂNG BẮN 1/2!";
    } else if (res.inMacro || (currentSpin >= (microLow - 4) && currentSpin < microLow) || (hot2Sym && pNext10 >= 0.11)) {
        res.status = 1;
        res.cmd3SymText = hot2Sym
            ? @"⚠️ NHÁ 2-SYM — CHUẨN BỊ NÂNG!"
            : @"⚠️ SẮP VÀO NHỊP — SẴN SÀNG NÂNG!";
    } else if (currentSpin >= 40 && (macroLow - currentSpin) >= 12 && curRelDensity < 0.35 && !hot2Sym) {
        res.status = 3;
        res.cmd3SymText = @"🟣 KHE CHẾT — GIỮ CỨNG x1!";
    } else {
        res.status = 0;
        res.cmd3SymText = @"🟢 NGỒI IM XẢ x1";
    }

    res.zoneSubText = [NSString stringWithFormat:@"Vùng: %d–%d | Đỉnh: %d–%d | Đạn: %d/10",
                       macroLow, macroHigh, microLow, microHigh, ctx.totalBurstShots];
    return res;
}

// ======================== GIAO DIEN NOI V6.2 PULSE SNIPER ========================
@interface CMCounterHUD : NSObject
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UIButton *miniBubble;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UILabel *tierLabel;
@property (nonatomic, strong) UILabel *spinLabel;
@property (nonatomic, strong) UILabel *zoneLabel;
@property (nonatomic, strong) UILabel *cmd12Label;
@property (nonatomic, strong) UILabel *scoreLabel;
@property (nonatomic, strong) UILabel *raLabel;
@property (nonatomic, strong) UILabel *dryLabel;
@property (nonatomic, strong) UILabel *lastReelLabel;
@property (nonatomic, strong) UIButton *xrayBtn;
@property (nonatomic, strong) UIButton *symModeBtn;
@property (nonatomic, strong) UIButton *syncBtn;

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
@property (nonatomic, assign) int spinsSince2Sym;

// Bien trang thai Nhap - Xa - Nang
@property (nonatomic, assign) int pulseState;
@property (nonatomic, assign) int burstLeft;
@property (nonatomic, assign) int burstShotsCur;
@property (nonatomic, assign) int retreatLeft;
@property (nonatomic, assign) int totalBurstShots;
@property (nonatomic, assign) int pulseReason;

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
    std::vector<int> _history3Sym;
    std::vector<int> _symGaps;
    std::vector<int> _twoSymWindow;
    std::vector<int> _recentStates;
    MarkovBrain _brain;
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
        _targetSymId = 30;
        _xrayVisible = NO;
        _xrayFlipY = YES;
        _xraySwapOrient = NO;
        _isScanningXRay = NO;
        _cachedHIModelAddr = 0;
        _lastSpinTripleType = 0;
        _didInitialPull = NO;
        _spinsSince2Sym = 999;
        _trashStreak = 0;
        _pulseState = 0;
        _burstLeft = 0;
        _burstShotsCur = 0;
        _retreatLeft = 0;
        _totalBurstShots = 0;
        _pulseReason = 0;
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

- (int)twoSymCountInLast:(int)k {
    int sz = (int)_twoSymWindow.size();
    int start = std::max(0, sz - k);
    int sum = 0;
    for (int i = start; i < sz; i++) sum += _twoSymWindow[i];
    return sum;
}

- (double)currentAvgGap {
    if (_symGaps.empty()) return 4.4;
    double s = 0.0;
    for (int g : _symGaps) s += g;
    return s / _symGaps.size();
}

- (V62Context)currentV62Context {
    V62Context ctx;
    ctx.dryStreak = self.dryStreak;
    ctx.avgSymGap = [self currentAvgGap];
    ctx.trashStreak = self.trashStreak;
    ctx.twoSymInLast15 = [self twoSymCountInLast:15];
    ctx.twoSymInLast20 = [self twoSymCountInLast:20];
    ctx.spinsSince2Sym = self.spinsSince2Sym;
    ctx.pulseState = self.pulseState;
    ctx.burstLeft = self.burstLeft;
    ctx.burstShotsCur = self.burstShotsCur;
    ctx.retreatLeft = self.retreatLeft;
    ctx.totalBurstShots = self.totalBurstShots;
    ctx.pulseReason = self.pulseReason;
    return ctx;
}

- (BOOL)hasValidWebhook {
    return (self.webhookURL && [self.webhookURL hasPrefix:@"https://script.google.com/macros/s/"]);
}

- (NSArray<NSNumber *> *)arrayFromInt8:(const int[8])arr {
    NSMutableArray *res = [NSMutableArray arrayWithCapacity:8];
    for (int i = 0; i < 8; i++) [res addObject:@(arr[i])];
    return res;
}

- (void)loadInt8:(int[8])dst fromArray:(NSArray *)arr {
    if (![arr isKindOfClass:[NSArray class]] || arr.count != 8) return;
    for (int i = 0; i < 8; i++) dst[i] = [arr[i] intValue];
}

- (void)loadSavedState {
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
    _pulseState             = (int)[ud integerForKey:@"cm_p_state"];
    _burstLeft              = (int)[ud integerForKey:@"cm_p_bleft"];
    _burstShotsCur          = (int)[ud integerForKey:@"cm_p_bcur"];
    _retreatLeft            = (int)[ud integerForKey:@"cm_p_rleft"];
    _totalBurstShots        = (int)[ud integerForKey:@"cm_p_btot"];
    _pulseReason            = (int)[ud integerForKey:@"cm_p_reason"];
    NSInteger s2            = [ud integerForKey:@"cm_since_2sym"];
    if (s2 > 0) _spinsSince2Sym = (int)s2;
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

    [self loadInt8:_brain.tot fromArray:[ud arrayForKey:@"cm_mk_tot"]];
    [self loadInt8:_brain.n1  fromArray:[ud arrayForKey:@"cm_mk_n1"]];
    [self loadInt8:_brain.n2  fromArray:[ud arrayForKey:@"cm_mk_n2"]];
    [self loadInt8:_brain.h3  fromArray:[ud arrayForKey:@"cm_mk_h3"]];
    [self loadInt8:_brain.h10 fromArray:[ud arrayForKey:@"cm_mk_h10"]];

    NSArray<NSString *> *rows = [ud arrayForKey:@"cm_csv_rows_v3"];
    if (!rows) rows = [ud arrayForKey:@"cm_csv_rows"];
    if (rows) [_csvRows addObjectsFromArray:rows];
}

- (void)saveState {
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
    [ud setInteger:_pulseState forKey:@"cm_p_state"];
    [ud setInteger:_burstLeft forKey:@"cm_p_bleft"];
    [ud setInteger:_burstShotsCur forKey:@"cm_p_bcur"];
    [ud setInteger:_retreatLeft forKey:@"cm_p_rleft"];
    [ud setInteger:_totalBurstShots forKey:@"cm_p_btot"];
    [ud setInteger:_pulseReason forKey:@"cm_p_reason"];
    [ud setInteger:_spinsSince2Sym forKey:@"cm_since_2sym"];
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

    [ud setObject:[self arrayFromInt8:_brain.tot] forKey:@"cm_mk_tot"];
    [ud setObject:[self arrayFromInt8:_brain.n1]  forKey:@"cm_mk_n1"];
    [ud setObject:[self arrayFromInt8:_brain.n2]  forKey:@"cm_mk_n2"];
    [ud setObject:[self arrayFromInt8:_brain.h3]  forKey:@"cm_mk_h3"];
    [ud setObject:[self arrayFromInt8:_brain.h10] forKey:@"cm_mk_h10"];
    [ud setObject:_csvRows forKey:@"cm_csv_rows_v3"];
    [ud synchronize];
}

// ======================== KEO LICH SU + NAO MARKOV TU SHEETS ========================
- (void)pullHistoryFromGoogleSheetsForce:(BOOL)force {
    if (![self hasValidWebhook]) return;
    NSString *encAcc = [self.accountTag stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *fullUrl = [NSString stringWithFormat:@"%@?account=%@", self.webhookURL, encAcc ?: @""];
    NSURL *url = [NSURL URLWithString:fullUrl];
    if (!url) return;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 20.0;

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
        NSDictionary *brainDict = [dict[@"brain"] isKindOfClass:[NSDictionary class]] ? dict[@"brain"] : nil;
        double avgGap = [dict[@"avg_gap"] doubleValue];

        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;

            BOOL updated = NO;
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

            if (brainDict) {
                NSArray *cTot = [brainDict[@"tot"] isKindOfClass:[NSArray class]] ? brainDict[@"tot"] : nil;
                int cloudBrainSum = 0;
                if (cTot.count == 8) {
                    for (NSNumber *x in cTot) cloudBrainSum += x.intValue;
                }
                if (cloudBrainSum > 0 && (force || cloudBrainSum > strongSelf->_brain.totalSamples())) {
                    [strongSelf loadInt8:strongSelf->_brain.tot fromArray:brainDict[@"tot"]];
                    [strongSelf loadInt8:strongSelf->_brain.n1  fromArray:brainDict[@"n1"]];
                    [strongSelf loadInt8:strongSelf->_brain.n2  fromArray:brainDict[@"n2"]];
                    [strongSelf loadInt8:strongSelf->_brain.h3  fromArray:brainDict[@"h3"]];
                    [strongSelf loadInt8:strongSelf->_brain.h10 fromArray:brainDict[@"h10"]];
                    updated = YES;
                }
            }

            if (updated) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"v6.2: Đã nạp %zu CK + %d mẫu hình!",
                                           strongSelf->_history3Sym.size(), strongSelf->_brain.totalSamples()];
                [strongSelf saveState];
                [strongSelf refreshUI];
            } else if (force) {
                strongSelf.lastReelText = [NSString stringWithFormat:@"v6.2: Đã đồng bộ (%zu CK | %d mẫu)",
                                           localCount, strongSelf->_brain.totalSamples()];
                [strongSelf refreshUI];
            }
        });
    }];
    [task resume];
}

// ======================== DAY DU LIEU LEN SHEETS ========================
- (NSString *)buildSummaryText {
    int totSpins = _spinsInState[0] + _spinsInState[1] + _spinsInState[2] + _spinsInState[3];
    int totHits  = _hitsInState[0] + _hitsInState[1] + _hitsInState[2] + _hitsInState[3];
    int redSpins = _spinsInState[2];
    int redHits  = _hitsInState[2];
    double allRate = (totSpins > 0) ? (100.0 * totHits / totSpins) : 0.0;
    double redRate = (redSpins > 0) ? (100.0 * redHits / redSpins) : 0.0;
    double lift    = (allRate > 1e-6) ? (redRate / allRate) : 0.0;

    return [NSString stringWithFormat:
            @"[v6.2 Nhap-Xa-Nang] X:%d/%d Ha/Cho:%d/%d BanDo:%d/%d CatLo:%d/%d | Lift %.2fx | Brain:%d",
            _hitsInState[0], _spinsInState[0],
            _hitsInState[1], _spinsInState[1],
            _hitsInState[2], _spinsInState[2],
            _hitsInState[3], _spinsInState[3],
            lift, _brain.totalSamples()];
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
    b.titleLabel.font = [UIFont boldSystemFontOfSize:11];
    b.layer.cornerRadius = 6;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)setupUI {
    if (self.panelView) return;

    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(14, 58, 274, 266)];
    panel.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.5;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    panel.clipsToBounds = YES;
    [panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    [panel addSubview:[self makeBtn:@"—" frame:CGRectMake(236, 5, 32, 24)
                                 bg:[UIColor colorWithWhite:1.0 alpha:0.20]
                                 fg:UIColor.whiteColor sel:@selector(onMinimize)]];

    self.badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 224, 19)];
    self.badgeLabel.font = [UIFont boldSystemFontOfSize:11.5];
    self.badgeLabel.textAlignment = NSTextAlignmentCenter;
    self.badgeLabel.adjustsFontSizeToFitWidth = YES;
    self.badgeLabel.minimumScaleFactor = 0.78;
    [panel addSubview:self.badgeLabel];

    self.tierLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 25, 224, 14)];
    self.tierLabel.font = [UIFont boldSystemFontOfSize:9.5];
    self.tierLabel.textAlignment = NSTextAlignmentCenter;
    self.tierLabel.textColor = [UIColor colorWithRed:0.62 green:0.86 blue:1.0 alpha:1.0];
    [panel addSubview:self.tierLabel];

    self.spinLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 39, 258, 38)];
    self.spinLabel.font = [UIFont monospacedDigitSystemFontOfSize:34 weight:UIFontWeightHeavy];
    self.spinLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.spinLabel];

    self.zoneLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 78, 258, 15)];
    self.zoneLabel.font = [UIFont boldSystemFontOfSize:10.5];
    self.zoneLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.zoneLabel];

    self.cmd12Label = [[UILabel alloc] initWithFrame:CGRectMake(8, 97, 258, 22)];
    self.cmd12Label.font = [UIFont boldSystemFontOfSize:10.5];
    self.cmd12Label.textAlignment = NSTextAlignmentCenter;
    self.cmd12Label.layer.cornerRadius = 6;
    self.cmd12Label.clipsToBounds = YES;
    self.cmd12Label.adjustsFontSizeToFitWidth = YES;
    self.cmd12Label.minimumScaleFactor = 0.78;
    [panel addSubview:self.cmd12Label];

    self.scoreLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 123, 258, 14)];
    self.scoreLabel.font = [UIFont systemFontOfSize:10];
    self.scoreLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.scoreLabel];

    self.raLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 140, 254, 15)];
    self.raLabel.font = [UIFont boldSystemFontOfSize:10.5];
    [panel addSubview:self.raLabel];

    self.dryLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 157, 254, 15)];
    self.dryLabel.font = [UIFont systemFontOfSize:10];
    [panel addSubview:self.dryLabel];

    self.lastReelLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 174, 254, 15)];
    self.lastReelLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    self.lastReelLabel.textColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
    [panel addSubview:self.lastReelLabel];

    UIColor *darkBtn = [UIColor colorWithWhite:1.0 alpha:0.15];
    [panel addSubview:[self makeBtn:@"-1" frame:CGRectMake(8, 196, 36, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onMinus)]];
    [panel addSubview:[self makeBtn:@"+1" frame:CGRectMake(48, 196, 36, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onPlus)]];
    [panel addSubview:[self makeBtn:@"Nổ 3 Sym" frame:CGRectMake(88, 196, 96, 26)
                                 bg:[UIColor colorWithRed:0.95 green:0.55 blue:0.66 alpha:1.0]
                                 fg:UIColor.blackColor sel:@selector(onManual3Sym)]];
    [panel addSubview:[self makeBtn:@"Về 0" frame:CGRectMake(188, 196, 78, 26) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onReset0)]];

    self.xrayBtn = [self makeBtn:@"X-Ray" frame:CGRectMake(8, 228, 58, 26)
                              bg:[UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.35]
                              fg:UIColor.whiteColor sel:@selector(onToggleXRay)];
    [panel addSubview:self.xrayBtn];

    self.symModeBtn = [self makeBtn:@"Sym:30" frame:CGRectMake(70, 228, 62, 26)
                                 bg:[UIColor colorWithRed:0.54 green:0.71 blue:0.98 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onCycleSymId)];
    [panel addSubview:self.symModeBtn];

    self.syncBtn = [self makeBtn:@"Doc:OFF" frame:CGRectMake(136, 228, 72, 26)
                              bg:[UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.35]
                              fg:UIColor.whiteColor sel:@selector(onTapSyncBtn)];
    [panel addSubview:self.syncBtn];

    [panel addSubview:[self makeBtn:@"Xóa" frame:CGRectMake(212, 228, 54, 26)
                                 bg:[UIColor colorWithRed:0.95 green:0.35 blue:0.35 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onClearHistory)]];

    self.panelView = panel;

    UIButton *bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    bubble.frame = CGRectMake(14, 58, 54, 54);
    bubble.layer.cornerRadius = 27;
    bubble.layer.borderWidth = 2.0;
    bubble.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
    bubble.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightHeavy];
    [bubble setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [bubble addTarget:self action:@selector(onExpand) forControlEvents:UIControlEventTouchUpInside];
    [bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];
    bubble.hidden = YES;
    self.miniBubble = bubble;

    UIView *xp = [[UIView alloc] initWithFrame:CGRectMake(294, 58, 214, 248)];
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
        [win addSubview:self.panelView];
        [win addSubview:self.miniBubble];
        [win addSubview:self.xrayPanel];
    }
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
    if (cached == 0) {
        self.xrayStatusLabel.text = @"Đang dò bản đồ Đào Ô...";
    }

    __weak CMCounterHUD *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        XRayBoardInfo found = cm_find_xray_board_safe(cached);
        dispatch_async(dispatch_get_main_queue(), ^{
            CMCounterHUD *strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.isScanningXRay = NO;
            strongSelf->_xrayBoard = found;
            if (found.valid) {
                strongSelf.cachedHIModelAddr = found.modelAddr;
            } else if (forceFullScan) {
                strongSelf.cachedHIModelAddr = 0;
            }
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
    if (self.xrayVisible) {
        [self triggerXRayScanForce:NO];
    }
}

- (void)onXRayForceScan {
    _lastXRaySig = nil;
    [self triggerXRayScanForce:YES];
}

- (void)onXRayFlip {
    self.xrayFlipY = !self.xrayFlipY;
    _lastXRaySig = nil;
    [self renderXRayGrid];
}

- (void)onXRayRotate {
    self.xraySwapOrient = !self.xraySwapOrient;
    _lastXRaySig = nil;
    [self renderXRayGrid];
}

- (void)onPlus {
    self.currentSpin += 1;
    [self saveState];
    [self refreshUI];
}

- (void)onMinus {
    self.currentSpin = MAX(0, self.currentSpin - 1);
    [self saveState];
    [self refreshUI];
}

- (void)resetCycleCounters {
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
    self.spinsSince2Sym = 999;
    self.pulseState = 0;
    self.burstLeft = 0;
    self.burstShotsCur = 0;
    self.retreatLeft = 0;
    self.totalBurstShots = 0;
    self.pulseReason = 0;
    _twoSymWindow.clear();
    _recentStates.clear();
}

- (void)onReset0 {
    [self resetCycleCounters];
    [self.currentCycleLogs removeAllObjects];
    [self saveState];
    [self refreshUI];
}

- (void)onManual3Sym {
    V62Prediction curPred = cm_predict_v62(_history3Sym, self.currentSpin, _recentStates, _brain, [self currentV62Context]);
    [self creditBrainFor3SymHit];
    [self log3SymHitWithSource:@"Manual" statusAtHit:curPred.status];
}

- (void)onCycleSymId {
    if (self.targetSymId == 30) self.targetSymId = 20;
    else if (self.targetSymId == 20) self.targetSymId = 50;
    else self.targetSymId = 30;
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
        [self pullHistoryFromGoogleSheetsForce:YES];
    } else {
        self.lastReelText = @"Copy link Apps Script rồi bấm nút Doc!";
        [self refreshUI];
    }
}

- (void)onClearHistory {
    _history3Sym.clear();
    _symGaps.clear();
    for (int i = 0; i < 4; i++) { _spinsInState[i] = 0; _hitsInState[i] = 0; }
    _brain = MarkovBrain();
    [self.csvRows removeAllObjects];
    [self.currentCycleLogs removeAllObjects];
    self.totalPostTripleOpps = 0;
    self.totalPostTripleSymHits = 0;
    [self resetCycleCounters];
    self.lastReelText = @"Đã xóa lịch sử trên máy (bấm Doc để kéo lại).";
    [self saveState];
    [self refreshUI];
}

- (void)creditBrainFor3SymHit {
    bool seen3[8] = {false};
    bool seen10[8] = {false};
    int sz = (int)_recentStates.size();
    for (int i = sz - 1; i >= 0; i--) {
        int lag = sz - i;
        int st = _recentStates[i];
        if (st < 0 || st >= 8) continue;
        if (lag <= 3 && !seen3[st]) {
            _brain.h3[st] += 1;
            seen3[st] = true;
        }
        if (lag <= 10 && !seen10[st]) {
            _brain.h10[st] += 1;
            seen10[st] = true;
        }
    }
}

- (void)log3SymHitWithSource:(NSString *)source statusAtHit:(int)stAtHit {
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
    NSString *hitMsg = [NSString stringWithFormat:@"NỔ 3 SYM (%dv)", spins];

    if ([self hasValidWebhook]) {
        NSMutableDictionary *payload = [NSMutableDictionary dictionary];
        payload[@"account"] = self.accountTag;
        payload[@"cycle_no"] = @(cycNo);
        payload[@"cycle_row"] = row;
        payload[@"spin_logs"] = logsSnapshot;
        if (cycNo % 5 == 0) {
            payload[@"summary"] = [self buildSummaryText];
        }
        [self pushPayloadToGoogleDocs:payload statusPrefix:hitMsg];
    }

    self.lastReelText = [NSString stringWithFormat:@"%@ (H:%d B:%d)", hitMsg, self.raidCount, self.attackCount];
    [self resetCycleCounters];
    [self.currentCycleLogs removeAllObjects];
    [self saveState];
    [self refreshUI];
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
        if (c.x >= 0 && c.x < W && c.y >= 0 && c.y < H) {
            cellState[c.y * W + c.x] = c.state;
        }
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
                if (gx >= 0 && gx < W && gy >= 0 && gy < H) {
                    itemMap[gy * W + gx] = itemId;
                }
            }
        }
        itemId++;
    }

    CGFloat pad = 4.0;
    CGFloat gap = 2.5;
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
                startX + gx * (cellSz + gap),
                startY + drawRow * (cellSz + gap),
                cellSz, cellSz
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
                tile.text = @"";
            } else {
                tile.backgroundColor = [UIColor colorWithWhite:0.14 alpha:0.85];
                tile.text = @"";
            }
            [self.xrayGridView addSubview:tile];
        }
    }

    self.xrayStatusLabel.text = [NSString stringWithFormat:@"Lưới %dx%d | %zu đồ ẩn (Cam = Bấm)", W, H, _xrayBoard.items.size()];
}

- (void)refreshUI {
    V62Prediction pred = cm_predict_v62(_history3Sym, self.currentSpin, _recentStates, _brain, [self currentV62Context]);

    UIColor *bgColor, *accentColor, *fgColor;
    NSString *badge = pred.cmd3SymText;

    if (!self.hookedOnce) {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
        badge       = @"ĐANG KẾT NỐI GAME...";
    } else if (pred.status == 2) {
        bgColor     = [UIColor colorWithRed:0.44 green:0.06 blue:0.10 alpha:0.95];
        accentColor = [UIColor colorWithRed:1.00 green:0.45 blue:0.52 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.92 blue:0.94 alpha:1.0];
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

    self.tierLabel.text = [NSString stringWithFormat:@"v6.2 NHẤP-XẢ-NÂNG (%d mẫu)%@",
                           _brain.totalSamples(), pred.reboundMode ? @" • TRẢ LỄ" : @""];

    self.spinLabel.text = [NSString stringWithFormat:@"%d", self.currentSpin];
    self.spinLabel.textColor = accentColor;

    self.zoneLabel.text = pred.zoneSubText;
    self.zoneLabel.textColor = fgColor;

    self.cmd12Label.text = pred.cmd12SymText;
    if (pred.sym12Hot) {
        self.cmd12Label.backgroundColor = [UIColor colorWithRed:0.98 green:0.74 blue:0.14 alpha:0.92];
        self.cmd12Label.textColor = UIColor.blackColor;
    } else {
        self.cmd12Label.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        self.cmd12Label.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    }

    int totSpins = _spinsInState[0] + _spinsInState[1] + _spinsInState[2] + _spinsInState[3];
    int totHits  = _hitsInState[0] + _hitsInState[1] + _hitsInState[2] + _hitsInState[3];
    int redSpins = _spinsInState[2];
    int redHits  = _hitsInState[2];
    double meanHist = 0.0;
    if (!_history3Sym.empty()) {
        for (int v : _history3Sym) meanHist += v;
        meanHist /= _history3Sym.size();
    }
    if (totHits > 0 && totSpins > 0) {
        double lift = (redSpins > 0) ? (((double)redHits / redSpins) / ((double)totHits / totSpins)) : 0.0;
        self.scoreLabel.text = [NSString stringWithFormat:@"Nhịp Đỏ: %d/%d nổ (Lift %.1fx) | TB: %.0f (%zu)",
                                redHits, totHits, lift, meanHist, _history3Sym.size()];
    } else {
        self.scoreLabel.text = [NSString stringWithFormat:@"TB chu kỳ: %.0f (%zu) | Đang tích lũy...",
                                meanHist, _history3Sym.size()];
    }
    self.scoreLabel.textColor = fgColor;

    self.raLabel.text = [NSString stringWithFormat:@"Heo:%d  Búa:%d  Spin:%d  Khiên:%d",
                         self.raidCount, self.attackCount, self.tripleSpinCount, self.tripleShieldCount];
    self.raLabel.textColor = fgColor;

    NSString *avgTxt = _symGaps.empty() ? @"--" : [NSString stringWithFormat:@"%.1f", [self currentAvgGap]];
    self.dryLabel.text = [NSString stringWithFormat:@"Tịt:%d (TB:%@) | 2-Sym(15v):%d | Rác:%d",
                          self.dryStreak, avgTxt, [self twoSymCountInLast:15], self.trashStreak];
    self.dryLabel.textColor = fgColor;
    self.lastReelLabel.text = self.lastReelText;

    [self.symModeBtn setTitle:[NSString stringWithFormat:@"Sym:%d", self.targetSymId] forState:UIControlStateNormal];

    BOOL synced = [self hasValidWebhook];
    [self.syncBtn setTitle:(synced ? @"Doc:ON" : @"Doc:OFF") forState:UIControlStateNormal];
    self.syncBtn.backgroundColor = synced
        ? [UIColor colorWithRed:0.25 green:0.75 blue:0.45 alpha:0.65]
        : [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.25];
}

// ======================== VONG QUET BO NHO 60Hz ========================
- (void)pollMemoryOnce {
    self.pollTickCount++;

    if (self.xrayVisible && self.cachedHIModelAddr != 0 && (self.pollTickCount % 32 == 0)) {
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

    uintptr_t resPtr = 0;
    if (!cm_safe_read(inst + kOffset_CurrentSlotResult, &resPtr, sizeof(resPtr))) return;

    if (inst != self.lastInstance) {
        self.lastInstance = inst;
        self.lastResultPtr = resPtr;
        if (!self.hookedOnce) {
            self.hookedOnce = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.lastReelText = [self hasValidWebhook]
                    ? [NSString stringWithFormat:@"v6.2 (%@) — Nhấp-Xả-Nâng ON!", self.accountTag]
                    : [NSString stringWithFormat:@"v6.2 (%@) — Chưa gắn link Sheets", self.accountTag];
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

    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimeInterval nowTs = [[NSDate date] timeIntervalSince1970];
        int dtSec = 0;
        if (self.lastSpinTimestamp > 0) {
            dtSec = (int)std::min(9999.0, std::max(0.0, nowTs - self.lastSpinTimestamp));
        }
        self.lastSpinTimestamp = nowTs;

        // Lay dung trang thai bang vua hien cho nguoi choi ngay truoc nhat bam nay
        V62Prediction prePred = cm_predict_v62(self->_history3Sym, self.currentSpin, self->_recentStates, self->_brain, [self currentV62Context]);
        int predSt = (prePred.status >= 0 && prePred.status < 4) ? prePred.status : 0;
        self->_spinsInState[predSt] += 1;

        self.currentSpin += 1;

        int32_t tSym = self.targetSymId;
        int nSym = (s1 == tSym ? 1 : 0) + (s2 == tSym ? 1 : 0) + (s3 == tSym ? 1 : 0);
        BOOL is3Pig    = (s1 == 4 && s2 == 4 && s3 == 4);
        BOOL is3Hammer = (s1 == 3 && s2 == 3 && s3 == 3);
        BOOL is3Spin   = (s1 == 6 && s2 == 6 && s3 == 6);
        BOOL is3Shield = (s1 == 5 && s2 == 5 && s3 == 5);
        BOOL is3Bag    = (s1 == 2 && s2 == 2 && s3 == 2);
        BOOL is3Coin   = (s1 == 1 && s2 == 1 && s3 == 1);

        int curTripleType = is3Pig ? 1 : (is3Hammer ? 2 : (is3Spin ? 3 : (is3Shield ? 4 : ((is3Bag || is3Coin) ? 5 : 0))));

        if (self.lastSpinTripleType > 0) {
            self.totalPostTripleOpps += 1;
            if (nSym == 1 || nSym == 2) {
                self.symAfterTripleCycle += 1;
                self.totalPostTripleSymHits += 1;
            }
        }
        self.lastSpinTripleType = curTripleType;

        int twoSym15 = [self twoSymCountInLast:15];
        if (self.currentCycleLogs.count < 300) {
            NSString *slog = [NSString stringWithFormat:@"%d,%d,%d,%d,%d,%d,%d,%.0f,%d,%d",
                              self.currentSpin, s1, s2, s3, nSym, curTripleType, predSt,
                              prePred.pNext10 * 100.0, twoSym15, dtSec];
            [self.currentCycleLogs addObject:slog];
        }

        NSString *n1 = cm_symbol_short_name(s1, tSym);
        NSString *n2 = cm_symbol_short_name(s2, tSym);
        NSString *n3 = cm_symbol_short_name(s3, tSym);

        if (is3Pig)    self.raidCount += 1;
        if (is3Hammer) self.attackCount += 1;
        if (is3Spin)   self.tripleSpinCount += 1;
        if (is3Shield) self.tripleShieldCount += 1;

        if (nSym == 3) {
            [self creditBrainFor3SymHit];
            [self log3SymHitWithSource:@"Auto" statusAtHit:predSt];
            return;
        }

        // Cap nhat Nao Markov & lich su hinh
        if (!self->_recentStates.empty()) {
            int prevSt = self->_recentStates.back();
            if (prevSt >= 0 && prevSt < 8) {
                if (nSym == 1) self->_brain.n1[prevSt] += 1;
                else if (nSym == 2) self->_brain.n2[prevSt] += 1;
            }
        }
        int curSt = cm_classify_state(s1, s2, s3, nSym, curTripleType);
        self->_brain.tot[curSt] += 1;
        self->_recentStates.push_back(curSt);
        if (self->_recentStates.size() > 10) {
            self->_recentStates.erase(self->_recentStates.begin());
        }

        self->_twoSymWindow.push_back(nSym == 2 ? 1 : 0);
        if (self->_twoSymWindow.size() > 20) {
            self->_twoSymWindow.erase(self->_twoSymWindow.begin());
        }

        if (nSym == 2) {
            self.sym12CountCycle += 1;
            int gap = self.dryStreak + 1;
            self->_symGaps.push_back(gap);
            if (self->_symGaps.size() > 500) self->_symGaps.erase(self->_symGaps.begin());
            self.dryStreak = 0;
            self.trashStreak = 0;
            self.spinsSince2Sym = 1;
        } else if (nSym == 1) {
            self.sym12CountCycle += 1;
            int gap = self.dryStreak + 1;
            self->_symGaps.push_back(gap);
            if (self->_symGaps.size() > 500) self->_symGaps.erase(self->_symGaps.begin());
            self.dryStreak = 0;
            self.trashStreak = 0;
            if (self.spinsSince2Sym < 900) self.spinsSince2Sym += 1;
        } else if (curTripleType > 0) {
            self.dryStreak += 1;
            self.trashStreak = 0;
            if (self.spinsSince2Sym < 900) self.spinsSince2Sym += 1;
        } else {
            self.dryStreak += 1;
            self.trashStreak += 1;
            if (self.spinsSince2Sym < 900) self.spinsSince2Sym += 1;
        }

        // ======================== CHUYEN TRANG THAI MAY NHAP - XA - NANG ========================
        V62Prediction afterZone = cm_predict_v62(self->_history3Sym, self.currentSpin, self->_recentStates, self->_brain, [self currentV62Context]);
        double avgGapNow = [self currentAvgGap];

        if (self.pulseState == 1 || (self.pulseState == 0 && predSt == 2)) {
            // Nguoi choi vua ban 1 vien dan o nhip Do
            if (self.pulseState == 0) {
                self.pulseState = 1;
                self.burstLeft = 2;
                self.burstShotsCur = 0;
            }
            self.totalBurstShots += 1;
            self.burstShotsCur += 1;
            self.burstLeft -= 1;

            if (nSym == 2 && self.burstShotsCur < 3 && self.totalBurstShots < 10) {
                // Vua nha 2-Sym -> boi them dung 1 phat roi moi ha
                self.burstLeft = 1;
                self.pulseReason = 2;
            } else if (self.burstLeft <= 0) {
                if (self.totalBurstShots >= 10) {
                    // Het 10 vien dan -> ep cat lo x1 trong 14 vong
                    self.pulseState = 3;
                    self.retreatLeft = 14;
                    self.burstShotsCur = 0;
                    self.pulseReason = 0;
                } else {
                    // Tu tinh so phat can ha x1 (2-4 phat) tuy vi tri dinh & do tit Sym
                    int rSpins = 3;
                    if (afterZone.inMicro) {
                        rSpins = (self.dryStreak >= 4) ? 2 : 3;
                    } else if (afterZone.inMacro) {
                        rSpins = (avgGapNow >= 4.8 && self.dryStreak < 4) ? 4 : 3;
                    } else {
                        rSpins = 4;
                    }
                    self.pulseState = 2;
                    self.retreatLeft = rSpins;
                    self.burstShotsCur = 0;
                    self.pulseReason = 0;
                }
            }
        } else if (self.pulseState == 2) {
            // Dang o nhip Ha x1 xa rac
            self.retreatLeft -= 1;
            if (nSym == 2 && (afterZone.inMacro || afterZone.inMicro) && self.totalBurstShots < 10) {
                // Nha 2-Sym ngay trong luc ha x1 -> huy xa, nang lai ngay!
                self.pulseState = 1;
                self.burstLeft = 2;
                self.burstShotsCur = 0;
                self.retreatLeft = 0;
                self.pulseReason = 1;
            } else if (self.retreatLeft <= 0) {
                if ((afterZone.inMacro || afterZone.inMicro || afterZone.hot2Sym) && self.totalBurstShots < 10) {
                    // Het so phat xa x1 va van trong vung nong -> nang lai 2 phat moi!
                    self.pulseState = 1;
                    self.burstLeft = 2;
                    self.burstShotsCur = 0;
                    self.pulseReason = 3;
                } else {
                    // Da qua khoi vung nong -> ve cho x1 binh thuong
                    self.pulseState = 0;
                    self.burstLeft = 0;
                    self.burstShotsCur = 0;
                    self.pulseReason = 0;
                }
            }
        } else if (self.pulseState == 3) {
            // Dang trong giai doan nghi cat lo sau 10 dan
            self.retreatLeft -= 1;
            if (self.retreatLeft <= 0) {
                self.pulseState = 0;
                self.totalBurstShots = 0;
                self.burstLeft = 0;
                self.burstShotsCur = 0;
                self.pulseReason = 0;
            }
        } else {
            // Dang o trang thai cho (IDLE) -> kiem tra xem da cham cua vung nong chua
            if (afterZone.triggerEntry && self.totalBurstShots < 10) {
                self.pulseState = 1;
                self.burstLeft = 2;
                self.burstShotsCur = 0;
                self.pulseReason = afterZone.hot2Sym ? 1 : 0;
            }
        }

        self.lastReelText = [NSString stringWithFormat:@"Ra: %@ | %@ | %@ (%d,%d,%d)", n1, n2, n3, s1, s2, s3];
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
        dispatch_source_set_timer(self.pollTimer, dispatch_time(DISPATCH_TIME_NOW, 0), 16 * NSEC_PER_MSEC, 4 * NSEC_PER_MSEC);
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
