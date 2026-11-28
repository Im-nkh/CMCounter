#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <dlfcn.h>
#include <cmath>
#include <cstring>
#include <cctype>
#include <string>
#include <vector>
#include <queue>
#include <unordered_set>
#include <unordered_map>
#include <algorithm>

// ======================== DIA CHI BO NHO COIN MASTER 3.5.2800 ========================
static constexpr uintptr_t kSlotMachineManagerTypeInfoRVA  = 112228824ULL; // 0x6B079D8
static constexpr uintptr_t kSpecialEventManagerTypeInfoRVA = 112230552ULL; // 0x6B08098

static constexpr uintptr_t kStaticOffset_Instance          = 0x10;
static constexpr uintptr_t kOffset_CurrentSlotResult       = 0x188;
static constexpr uintptr_t kOffset_SlotResult_Symbols      = 0x10;
static constexpr uintptr_t kOffset_Symbol1                 = 0x10;
static constexpr uintptr_t kOffset_Symbol2                 = 0x14;
static constexpr uintptr_t kOffset_Symbol3                 = 0x18;

// BalanceData
static constexpr uintptr_t kOffset_Balance_Spins           = 0xA0;
static constexpr uintptr_t kOffset_Balance_Accumulation    = 0x260;
static constexpr uintptr_t kOffset_Balance_ProgressBars    = 0x2F0;

// AccumulationBalanceData
static constexpr uintptr_t kOffset_Accum_MissionIdx        = 0x10;
static constexpr uintptr_t kOffset_Accum_Points            = 0x14;
static constexpr uintptr_t kOffset_Accum_TotalPoints       = 0x18;

// HiddenItemsMissionData & HiddenItemData
static constexpr uintptr_t kOffset_HIMission_GridW         = 0x18;
static constexpr uintptr_t kOffset_HIMission_GridH         = 0x1C;
static constexpr uintptr_t kOffset_HIMission_Cells         = 0x20;
static constexpr uintptr_t kOffset_HIMission_Items         = 0x28;
static constexpr uintptr_t kOffset_HIMission_Positions     = 0x30;

static constexpr uintptr_t kOffset_HItem_SizeX             = 0x18;
static constexpr uintptr_t kOffset_HItem_SizeY             = 0x1C;
static constexpr uintptr_t kOffset_HItem_PosX              = 0x20;
static constexpr uintptr_t kOffset_HItem_PosY              = 0x24;
static constexpr uintptr_t kOffset_HItem_Orientation       = 0x28;
static constexpr uintptr_t kOffset_HItem_State             = 0x2C;

// HiddenItemsPickPredictor
static constexpr uintptr_t kOffset_HIPred_GridW            = 0x10;
static constexpr uintptr_t kOffset_HIPred_GridH            = 0x14;
static constexpr uintptr_t kOffset_HIPred_Items            = 0x18;
static constexpr uintptr_t kOffset_HIPred_Cells            = 0x20;

// ======================== DOC BO NHO AN TOAN (CHONG VANG GAME) ========================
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
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework.framework/UnityFramework")) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

static std::string cm_lower(const char *s) {
    std::string out;
    if (!s) return out;
    for (const char *p = s; *p; p++) out.push_back((char)std::tolower((unsigned char)*p));
    return out;
}

static bool cm_safe_read_cstr(uintptr_t ptr, char *buf, size_t maxLen) {
    if (!ptr || maxLen < 2) return false;
    memset(buf, 0, maxLen);
    if (!cm_safe_read(ptr, buf, maxLen - 1)) {
        // Fallback doc 32 byte neu gan ranh gioi page
        size_t smallLen = std::min(maxLen - 1, (size_t)32);
        if (!cm_safe_read(ptr, buf, smallLen)) return false;
    }
    buf[maxLen - 1] = '\0';
    return buf[0] != '\0';
}

// ======================== IL2CPP REFLECTION API ========================
typedef void* (*fn_domain_get)(void);
typedef void** (*fn_domain_get_assemblies)(void *domain, size_t *size);
typedef void* (*fn_assembly_get_image)(void *assembly);
typedef void* (*fn_class_from_name)(void *image, const char *ns, const char *name);
typedef void* (*fn_class_get_parent)(void *klass);
typedef void* (*fn_class_get_fields)(void *klass, void **iter);
typedef const char* (*fn_field_get_name)(void *field);
typedef int   (*fn_field_get_flags)(void *field);
typedef size_t (*fn_field_get_offset)(void *field);
typedef void* (*fn_field_get_type)(void *field);
typedef void  (*fn_field_static_get_value)(void *field, void *value);
typedef int   (*fn_type_get_type)(void *type);
typedef void* (*fn_class_from_type)(void *type);
typedef const char* (*fn_class_get_name)(void *klass);
typedef void* (*fn_class_get_element_class)(void *klass);
typedef bool  (*fn_class_is_valuetype)(void *klass);
typedef int32_t (*fn_array_element_size)(void *klass);

struct Il2CppApi {
    bool inited = false;
    ptrdiff_t staticFieldsOff = -1;
    std::unordered_set<uintptr_t> validImages;

    fn_domain_get domain_get = nullptr;
    fn_domain_get_assemblies domain_get_assemblies = nullptr;
    fn_assembly_get_image assembly_get_image = nullptr;
    fn_class_from_name class_from_name = nullptr;
    fn_class_get_parent class_get_parent = nullptr;
    fn_class_get_fields class_get_fields = nullptr;
    fn_field_get_name field_get_name = nullptr;
    fn_field_get_flags field_get_flags = nullptr;
    fn_field_get_offset field_get_offset = nullptr;
    fn_field_get_type field_get_type = nullptr;
    fn_field_static_get_value field_static_get_value = nullptr;
    fn_type_get_type type_get_type = nullptr;
    fn_class_from_type class_from_type = nullptr;
    fn_class_get_name class_get_name = nullptr;
    fn_class_get_element_class class_get_element_class = nullptr;
    fn_class_is_valuetype class_is_valuetype = nullptr;
    fn_array_element_size array_element_size = nullptr;
};

static Il2CppApi& cm_il2cpp() {
    static Il2CppApi api;
    if (!api.inited) {
        api.inited = true;
        dlopen(nullptr, RTLD_NOW);
        api.domain_get             = (fn_domain_get)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
        api.domain_get_assemblies  = (fn_domain_get_assemblies)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
        api.assembly_get_image     = (fn_assembly_get_image)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
        api.class_from_name        = (fn_class_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
        api.class_get_parent       = (fn_class_get_parent)dlsym(RTLD_DEFAULT, "il2cpp_class_get_parent");
        api.class_get_fields       = (fn_class_get_fields)dlsym(RTLD_DEFAULT, "il2cpp_class_get_fields");
        api.field_get_name         = (fn_field_get_name)dlsym(RTLD_DEFAULT, "il2cpp_field_get_name");
        api.field_get_flags        = (fn_field_get_flags)dlsym(RTLD_DEFAULT, "il2cpp_field_get_flags");
        api.field_get_offset       = (fn_field_get_offset)dlsym(RTLD_DEFAULT, "il2cpp_field_get_offset");
        api.field_get_type         = (fn_field_get_type)dlsym(RTLD_DEFAULT, "il2cpp_field_get_type");
        api.field_static_get_value = (fn_field_static_get_value)dlsym(RTLD_DEFAULT, "il2cpp_field_static_get_value");
        api.type_get_type          = (fn_type_get_type)dlsym(RTLD_DEFAULT, "il2cpp_type_get_type");
        api.class_from_type        = (fn_class_from_type)dlsym(RTLD_DEFAULT, "il2cpp_class_from_il2cpp_type");
        if (!api.class_from_type) api.class_from_type = (fn_class_from_type)dlsym(RTLD_DEFAULT, "il2cpp_class_from_type");
        api.class_get_name         = (fn_class_get_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_name");
        api.class_get_element_class = (fn_class_get_element_class)dlsym(RTLD_DEFAULT, "il2cpp_class_get_element_class");
        api.class_is_valuetype     = (fn_class_is_valuetype)dlsym(RTLD_DEFAULT, "il2cpp_class_is_valuetype");
        api.array_element_size     = (fn_array_element_size)dlsym(RTLD_DEFAULT, "il2cpp_array_element_size");

        if (api.domain_get && api.domain_get_assemblies && api.assembly_get_image) {
            void *dom = api.domain_get();
            if (dom) {
                size_t cnt = 0;
                void **asms = api.domain_get_assemblies(dom, &cnt);
                for (size_t i = 0; i < cnt; i++) {
                    void *img = api.assembly_get_image(asms[i]);
                    if (img) api.validImages.insert((uintptr_t)img);
                }
            }
        }
    }
    return api;
}

static void* cm_find_class(const char *ns, const char *clsName) {
    auto &api = cm_il2cpp();
    if (!api.domain_get || !api.domain_get_assemblies || !api.assembly_get_image || !api.class_from_name) return nullptr;
    void *dom = api.domain_get();
    if (!dom) return nullptr;
    size_t cnt = 0;
    void **asms = api.domain_get_assemblies(dom, &cnt);
    for (size_t i = 0; i < cnt; i++) {
        void *img = api.assembly_get_image(asms[i]);
        if (!img) continue;
        void *k = api.class_from_name(img, ns, clsName);
        if (k) return k;
    }
    return nullptr;
}

static ptrdiff_t cm_get_static_fields_offset(uintptr_t sampleKlass) {
    auto &api = cm_il2cpp();
    if (api.staticFieldsOff >= 0) return api.staticFieldsOff;
    if (sampleKlass != 0) {
        for (ptrdiff_t off = 0x58; off <= 0xB8; off += 8) {
            uintptr_t val = 0;
            if (cm_safe_read(sampleKlass + off, &val, sizeof(val)) && val == sampleKlass) {
                api.staticFieldsOff = off + 0x40;
                return api.staticFieldsOff;
            }
        }
    }
    return 0xB8;
}

static bool cm_is_valid_klass(uintptr_t klassPtr, char *nameBuf = nullptr, size_t nameBufLen = 0) {
    auto &api = cm_il2cpp();
    if (klassPtr < 0x100000000ULL) return false;
    uintptr_t imgPtr = 0;
    if (!cm_safe_read(klassPtr, &imgPtr, sizeof(imgPtr))) return false;
    if (api.validImages.find(imgPtr) == api.validImages.end()) return false;
    if (nameBuf && nameBufLen > 1) {
        uintptr_t nPtr = 0;
        if (!cm_safe_read(klassPtr + 0x10, &nPtr, sizeof(nPtr))) return false;
        if (!cm_safe_read_cstr(nPtr, nameBuf, nameBufLen)) return false;
    }
    return true;
}

static uintptr_t cm_read_static_ptr_safe(void *klass, size_t fieldOffset) {
    if (!klass) return 0;
    ptrdiff_t sfOff = cm_get_static_fields_offset((uintptr_t)klass);
    uintptr_t sf = 0;
    if (!cm_safe_read((uintptr_t)klass + sfOff, &sf, sizeof(sf)) || sf == 0) return 0;
    uintptr_t val = 0;
    if (!cm_safe_read(sf + fieldOffset, &val, sizeof(val))) return 0;
    return val;
}

// Lay con tro SlotMachineManager (uu tien doc truc tiep an toan)
static uintptr_t cm_get_slot_manager_instance() {
    static uintptr_t unityBase = 0;
    if (unityBase == 0) unityBase = cm_get_unity_base();
    if (unityBase == 0) return 0;

    uintptr_t klass = 0;
    if (!cm_safe_read(unityBase + kSlotMachineManagerTypeInfoRVA, &klass, sizeof(klass)) || klass == 0) {
        return 0;
    }
    return cm_read_static_ptr_safe((void *)klass, kStaticOffset_Instance);
}

// ======================== DU LIEU TU DONG MOC THUONG + X-RAY ========================
struct AutoMilestoneInfo {
    bool valid = false;
    int missionIndex = -1;
    int64_t currentPoints = 0;
    int64_t targetPoints = 0;
    int autoTier = 0; // 1=THAP, 2=TRUNG, 3=CAO, 4=DINH
};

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
    int gridW = 0;
    int gridH = 0;
    std::vector<XRayItemRect> items;
    std::vector<XRayCellInfo> cells;
};

static int cm_tier_from_target(int64_t targetPts, int missionIdx) {
    if (targetPts >= 700000) return 4;        // Moc Dinh (1M+ / 2.2M spin)
    if (targetPts >= 250000) return 3;        // Moc Cao (nhu 512.500 -> 810K spin)
    if (targetPts >= 50000)  return 2;        // Moc Trung
    if (targetPts > 0)       return 1;        // Moc Thap
    if (missionIdx >= 35)    return 4;
    if (missionIdx >= 25)    return 3;
    if (missionIdx >= 15)    return 2;
    return 1;
}

static NSString* cm_fmt_short(int64_t v) {
    if (v >= 1000000) return [NSString stringWithFormat:@"%.2fM", (double)v / 1000000.0];
    if (v >= 1000)    return [NSString stringWithFormat:@"%.1fK", (double)v / 1000.0];
    return [NSString stringWithFormat:@"%lld", v];
}

// ======================== DONG BO QUET OBJECT GRAPH AN TOAN ========================
struct CachedClassScan {
    std::vector<size_t> refFieldOffsets;
    bool isDict = false;
    bool isList = false;
    size_t dictEntriesOff = 0;
    size_t dictCountOff = 0;
    size_t listItemsOff = 0;
    size_t listSizeOff = 0;
};

static std::unordered_map<uintptr_t, CachedClassScan> gClassScanCache;

static const CachedClassScan& cm_get_class_scan(uintptr_t klassPtr, const char *klassName) {
    auto it = gClassScanCache.find(klassPtr);
    if (it != gClassScanCache.end()) return it->second;

    CachedClassScan info;
    auto &api = cm_il2cpp();

    if (strncmp(klassName, "Dictionary`2", 12) == 0) info.isDict = true;
    else if (strncmp(klassName, "List`1", 6) == 0) info.isList = true;

    if (api.class_get_fields && api.field_get_flags && api.field_get_offset &&
        api.field_get_type && api.type_get_type && api.field_get_name) {
        int depth = 0;
        for (void *c = (void *)klassPtr; c && depth < 6; c = api.class_get_parent ? api.class_get_parent(c) : nullptr, depth++) {
            void *iter = nullptr;
            while (void *f = api.class_get_fields(c, &iter)) {
                int flags = api.field_get_flags(f);
                if (flags & 0x10) continue; // Bo qua static field

                size_t off = api.field_get_offset(f);
                const char *fn = api.field_get_name(f);
                std::string fnLow = cm_lower(fn);

                if (info.isDict) {
                    if (fnLow == "_entries" || fnLow == "entries") info.dictEntriesOff = off;
                    else if (fnLow == "_count" || fnLow == "count") info.dictCountOff = off;
                    continue;
                }
                if (info.isList) {
                    if (fnLow == "_items" || fnLow == "items") info.listItemsOff = off;
                    else if (fnLow == "_size" || fnLow == "size") info.listSizeOff = off;
                    continue;
                }

                void *ft = api.field_get_type(f);
                if (!ft) continue;
                int tEnum = api.type_get_type(ft);
                // Chi theo cac kieu reference (Class=0x12, GenericInst=0x15, Object=0x1C, SZArray=0x1D)
                if (tEnum == 0x12 || tEnum == 0x15 || tEnum == 0x1C || tEnum == 0x1D) {
                    if (tEnum == 0x15 && api.class_from_type && api.class_is_valuetype) {
                        void *fk = api.class_from_type(ft);
                        if (fk && api.class_is_valuetype(fk)) continue;
                    }
                    // Bo qua delegate/action/cache/analytics de quet sieu nhanh
                    if (fnLow.find("analytic") != std::string::npos ||
                        fnLow.find("sound") != std::string::npos ||
                        fnLow.find("audio") != std::string::npos ||
                        fnLow.find("sprite") != std::string::npos ||
                        fnLow.find("texture") != std::string::npos ||
                        fnLow.find("shader") != std::string::npos ||
                        fnLow.find("material") != std::string::npos ||
                        fnLow.find("prefab") != std::string::npos ||
                        fnLow.find("logger") != std::string::npos ||
                        fnLow.find("error") != std::string::npos) {
                        continue;
                    }
                    info.refFieldOffsets.push_back(off);
                }
            }
        }
    }

    auto res = gClassScanCache.emplace(klassPtr, std::move(info));
    return res.first->second;
}

static bool cm_read_int_field(uintptr_t obj, size_t off, int tEnum, int64_t &outVal) {
    if (tEnum == 0x08 || tEnum == 0x09) {
        int32_t v = 0;
        if (!cm_safe_read(obj + off, &v, sizeof(v))) return false;
        outVal = v;
        return true;
    } else if (tEnum == 0x0A || tEnum == 0x0B) {
        int64_t v = 0;
        if (!cm_safe_read(obj + off, &v, sizeof(v))) return false;
        outVal = v;
        return true;
    }
    return false;
}

static void cm_try_extract_progress_bar(uintptr_t obj, uintptr_t klassPtr, AutoMilestoneInfo &best) {
    auto &api = cm_il2cpp();
    if (!api.class_get_fields || !api.field_get_name || !api.field_get_offset || !api.field_get_type || !api.type_get_type) return;

    int missionIdx = -1;
    int64_t curPts = -1;
    int64_t tgtPts = -1;
    uintptr_t missionsListPtr = 0;

    int depth = 0;
    for (void *c = (void *)klassPtr; c && depth < 5; c = api.class_get_parent ? api.class_get_parent(c) : nullptr, depth++) {
        void *iter = nullptr;
        while (void *f = api.class_get_fields(c, &iter)) {
            if (api.field_get_flags(f) & 0x10) continue;
            std::string fn = cm_lower(api.field_get_name(f));
            size_t off = api.field_get_offset(f);
            void *ft = api.field_get_type(f);
            if (!ft) continue;
            int tEnum = api.type_get_type(ft);

            int64_t iv = 0;
            if (cm_read_int_field(obj, off, tEnum, iv)) {
                if ((fn.find("missionindex") != std::string::npos || fn.find("currentmission") != std::string::npos) &&
                    iv >= 0 && iv < 500) {
                    missionIdx = (int)iv;
                } else if ((fn.find("target") != std::string::npos || fn.find("totalamount") != std::string::npos ||
                            fn.find("totalpoints") != std::string::npos || fn.find("goal") != std::string::npos ||
                            fn.find("required") != std::string::npos) &&
                           fn.find("missionscount") == std::string::npos && iv > 0 && iv < 10000000000LL) {
                    if (iv > tgtPts) tgtPts = iv;
                } else if ((fn.find("points") != std::string::npos || fn.find("currentamount") != std::string::npos ||
                            fn.find("progress") != std::string::npos) &&
                           fn.find("total") == std::string::npos && fn.find("target") == std::string::npos &&
                           iv >= 0 && iv < 10000000000LL) {
                    if (curPts < 0 || iv > curPts) curPts = iv;
                }
            } else if ((tEnum == 0x15 || tEnum == 0x1D) && fn.find("mission") != std::string::npos && missionsListPtr == 0) {
                uintptr_t p = 0;
                if (cm_safe_read(obj + off, &p, sizeof(p)) && p != 0) {
                    missionsListPtr = p;
                }
            }
        }
    }

    // Neu target nam trong danh sach Missions[missionIndex], doc thang phan tu do
    if (tgtPts <= 0 && missionsListPtr != 0 && missionIdx >= 0) {
        uintptr_t mlKlass = 0;
        char mlName[64] = {0};
        if (cm_safe_read(missionsListPtr, &mlKlass, 8) && cm_is_valid_klass(mlKlass, mlName, sizeof(mlName))) {
            uintptr_t arrPtr = 0;
            int32_t arrLen = 0;
            if (strncmp(mlName, "List`1", 6) == 0) {
                const auto &sc = cm_get_class_scan(mlKlass, mlName);
                size_t ioff = sc.listItemsOff ? sc.listItemsOff : 0x10;
                size_t soff = sc.listSizeOff  ? sc.listSizeOff  : 0x18;
                cm_safe_read(missionsListPtr + ioff, &arrPtr, 8);
                cm_safe_read(missionsListPtr + soff, &arrLen, 4);
            } else if (strstr(mlName, "[]") != nullptr) {
                arrPtr = missionsListPtr;
                uint64_t ml = 0;
                cm_safe_read(arrPtr + 0x18, &ml, 8);
                arrLen = (int32_t)std::min<uint64_t>(ml, 200);
            }

            if (arrPtr != 0 && missionIdx < arrLen && arrLen <= 200) {
                uintptr_t mObj = 0;
                if (cm_safe_read(arrPtr + 0x20 + (size_t)missionIdx * 8, &mObj, 8) && mObj != 0) {
                    uintptr_t mKlass = 0;
                    if (cm_safe_read(mObj, &mKlass, 8) && cm_is_valid_klass(mKlass)) {
                        void *iter = nullptr;
                        while (void *f = api.class_get_fields((void *)mKlass, &iter)) {
                            if (api.field_get_flags(f) & 0x10) continue;
                            std::string fn = cm_lower(api.field_get_name(f));
                            size_t off = api.field_get_offset(f);
                            int tEnum = api.type_get_type(api.field_get_type(f));
                            int64_t iv = 0;
                            if (cm_read_int_field(mObj, off, tEnum, iv) && iv > 0 && iv < 10000000000LL) {
                                if (fn.find("target") != std::string::npos || fn.find("total") != std::string::npos ||
                                    fn.find("goal") != std::string::npos || fn.find("points") != std::string::npos ||
                                    fn.find("amount") != std::string::npos) {
                                    if (iv > tgtPts) tgtPts = iv;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Chon thanh su kien chinh co muc diem lon nhat (vi du 512.500 thay vi thanh phu 60.000)
    if (tgtPts >= 100 && (tgtPts > best.targetPoints || !best.valid)) {
        best.valid = true;
        best.missionIndex = missionIdx;
        best.currentPoints = std::max<int64_t>(0, curPts);
        best.targetPoints = tgtPts;
        best.autoTier = cm_tier_from_target(tgtPts, missionIdx);
    }
}

static void cm_try_extract_accum(uintptr_t obj, AutoMilestoneInfo &best) {
    int32_t mIdx = -1, curP = 0, totP = 0;
    if (!cm_safe_read(obj + kOffset_Accum_MissionIdx, &mIdx, 4)) return;
    if (!cm_safe_read(obj + kOffset_Accum_Points, &curP, 4)) return;
    if (!cm_safe_read(obj + kOffset_Accum_TotalPoints, &totP, 4)) return;
    if (totP >= 50 && totP < 1000000000 && mIdx >= 0 && mIdx < 500) {
        if (totP > best.targetPoints || !best.valid) {
            best.valid = true;
            best.missionIndex = mIdx;
            best.currentPoints = std::max(0, curP);
            best.targetPoints = totP;
            best.autoTier = cm_tier_from_target(totP, mIdx);
        }
    }
}

static bool cm_read_hidden_items_list(uintptr_t listPtr, std::vector<XRayItemRect> &outItems) {
    if (!listPtr) return false;
    uintptr_t arrPtr = 0;
    int32_t count = 0;
    if (!cm_safe_read(listPtr + 0x10, &arrPtr, 8) || arrPtr == 0) return false;
    if (!cm_safe_read(listPtr + 0x18, &count, 4) || count <= 0 || count > 64) return false;

    for (int i = 0; i < count; i++) {
        uintptr_t itemObj = 0;
        if (!cm_safe_read(arrPtr + 0x20 + (size_t)i * 8, &itemObj, 8) || itemObj == 0) continue;
        XRayItemRect r;
        if (!cm_safe_read(itemObj + kOffset_HItem_SizeX, &r.w, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_SizeY, &r.h, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_PosX,  &r.x, 4)) continue;
        if (!cm_safe_read(itemObj + kOffset_HItem_PosY,  &r.y, 4)) continue;
        cm_safe_read(itemObj + kOffset_HItem_Orientation, &r.orientation, 4);
        cm_safe_read(itemObj + kOffset_HItem_State, &r.state, 4);
        if (r.w >= 1 && r.w <= 12 && r.h >= 1 && r.h <= 12 && r.x >= 0 && r.x < 20 && r.y >= 0 && r.y < 20) {
            outItems.push_back(r);
        }
    }
    return !outItems.empty();
}

static void cm_read_hidden_cells_list(uintptr_t listPtr, std::vector<XRayCellInfo> &outCells) {
    if (!listPtr) return;
    uintptr_t arrPtr = 0;
    int32_t count = 0;
    if (!cm_safe_read(listPtr + 0x10, &arrPtr, 8) || arrPtr == 0) return;
    if (!cm_safe_read(listPtr + 0x18, &count, 4) || count <= 0 || count > 160) return;

    // HiddenItemsCellData struct = 12 bytes (0x0 State, 0x4 posX, 0x8 posY)
    for (int i = 0; i < count; i++) {
        uintptr_t elem = arrPtr + 0x20 + (size_t)i * 12;
        int32_t st = 0, cx = 0, cy = 0;
        if (cm_safe_read(elem, &st, 4) && cm_safe_read(elem + 4, &cx, 4) && cm_safe_read(elem + 8, &cy, 4)) {
            if (cx >= 0 && cx < 20 && cy >= 0 && cy < 20) {
                outCells.push_back({cx, cy, st});
            }
        }
    }
}

static void cm_try_extract_xray_mission(uintptr_t obj, XRayBoardInfo &board) {
    int32_t gw = 0, gh = 0;
    if (!cm_safe_read(obj + kOffset_HIMission_GridW, &gw, 4)) return;
    if (!cm_safe_read(obj + kOffset_HIMission_GridH, &gh, 4)) return;
    if (gw < 2 || gw > 14 || gh < 2 || gh > 14) return;

    uintptr_t posList = 0, itemsList = 0, cellsList = 0;
    cm_safe_read(obj + kOffset_HIMission_Positions, &posList, 8);
    cm_safe_read(obj + kOffset_HIMission_Items, &itemsList, 8);
    cm_safe_read(obj + kOffset_HIMission_Cells, &cellsList, 8);

    std::vector<XRayItemRect> items;
    if (!cm_read_hidden_items_list(posList, items)) {
        cm_read_hidden_items_list(itemsList, items);
    }
    if (items.empty()) return;

    board.valid = true;
    board.gridW = gw;
    board.gridH = gh;
    board.items = std::move(items);
    board.cells.clear();
    cm_read_hidden_cells_list(cellsList, board.cells);
}

static void cm_try_extract_xray_predictor(uintptr_t obj, XRayBoardInfo &board) {
    int32_t gw = 0, gh = 0;
    if (!cm_safe_read(obj + kOffset_HIPred_GridW, &gw, 4)) return;
    if (!cm_safe_read(obj + kOffset_HIPred_GridH, &gh, 4)) return;
    if (gw < 2 || gw > 14 || gh < 2 || gh > 14) return;

    uintptr_t itemsList = 0, cellsList = 0;
    cm_safe_read(obj + kOffset_HIPred_Items, &itemsList, 8);
    cm_safe_read(obj + kOffset_HIPred_Cells, &cellsList, 8);

    std::vector<XRayItemRect> items;
    if (!cm_read_hidden_items_list(itemsList, items)) return;

    board.valid = true;
    board.gridW = gw;
    board.gridH = gh;
    board.items = std::move(items);
    board.cells.clear();
    cm_read_hidden_cells_list(cellsList, board.cells);
}

static void cm_collect_static_roots(std::vector<uintptr_t> &roots) {
    auto &api = cm_il2cpp();
    static bool rootsInited = false;
    static std::vector<std::pair<void*, size_t>> staticPtrFields;

    if (!rootsInited) {
        rootsInited = true;
        const std::pair<const char*, const char*> targetClasses[] = {
            {"", "SpecialEventManager"},
            {"", "SlotMachineManager"},
            {"", "MainManager"},
            {"", "GameData"},
            {"", "ServerGameData"},
            {"", "Game"},
            {"SpecialEvents.GAEGenericReward", "GAESpecialEvent"},
            {"MoonActive.General.BalanceManagerService", "BalanceManager"},
            {"MoonActive.ProgressBar", "ProgressBarService"},
            {"Minigame.Pick.TreasureCave.Multi", "TreasureCaveManager"},
            {"Minigame.Implementation.TreasureCave.ServiceAndProviders", "TreasureCaveService"}
        };
        for (const auto &tc : targetClasses) {
            void *k = cm_find_class(tc.first, tc.second);
            if (!k || !api.class_get_fields) continue;
            int depth = 0;
            for (void *c = k; c && depth < 4; c = api.class_get_parent ? api.class_get_parent(c) : nullptr, depth++) {
                void *iter = nullptr;
                while (void *f = api.class_get_fields(c, &iter)) {
                    int flags = api.field_get_flags(f);
                    if ((flags & 0x10) && !(flags & 0x40)) {
                        int tEnum = api.type_get_type(api.field_get_type(f));
                        if (tEnum == 0x12 || tEnum == 0x15 || tEnum == 0x1C) {
                            staticPtrFields.push_back({c, api.field_get_offset(f)});
                        }
                    }
                }
            }
        }
    }

    // Luon them SlotMachineManager & SpecialEventManager tu RVA
    uintptr_t uBase = cm_get_unity_base();
    if (uBase != 0) {
        uintptr_t smm = cm_get_slot_manager_instance();
        if (smm) roots.push_back(smm);

        uintptr_t semKlass = 0;
        if (cm_safe_read(uBase + kSpecialEventManagerTypeInfoRVA, &semKlass, 8) && semKlass) {
            void *p = api.class_get_parent ? api.class_get_parent((void *)semKlass) : nullptr;
            if (p) {
                uintptr_t inst = cm_read_static_ptr_safe(p, 0x0);
                if (inst) roots.push_back(inst);
                inst = cm_read_static_ptr_safe(p, 0x8);
                if (inst) roots.push_back(inst);
            }
        }
    }

    for (const auto &sf : staticPtrFields) {
        uintptr_t obj = cm_read_static_ptr_safe(sf.first, sf.second);
        if (obj >= 0x100000000ULL) roots.push_back(obj);
    }
}

static void cm_scan_game_state(bool wantXRay, AutoMilestoneInfo &outMilestone, XRayBoardInfo &outXRay) {
    auto &api = cm_il2cpp();
    if (api.validImages.empty()) return;

    std::vector<uintptr_t> roots;
    cm_collect_static_roots(roots);

    std::unordered_set<uintptr_t> visited;
    visited.reserve(512);
    std::queue<std::pair<uintptr_t, int>> q;

    for (uintptr_t r : roots) {
        if (visited.insert(r).second) q.push({r, 0});
    }

    int maxDepth = wantXRay ? 5 : 4;
    int maxNodes = wantXRay ? 480 : 320;
    int processed = 0;

    while (!q.empty() && processed < maxNodes) {
        auto [obj, depth] = q.front();
        q.pop();
        processed++;

        uintptr_t klassPtr = 0;
        char kName[64] = {0};
        if (!cm_safe_read(obj, &klassPtr, 8)) continue;
        if (!cm_is_valid_klass(klassPtr, kName, sizeof(kName))) continue;

        // 1. Bat cac class muc tieu
        if (strcmp(kName, "AccumulationBalanceData") == 0) {
            cm_try_extract_accum(obj, outMilestone);
            continue;
        }
        if (strcmp(kName, "ExtendedProgressBarData") == 0 || strcmp(kName, "ProgressBarData") == 0) {
            cm_try_extract_progress_bar(obj, klassPtr, outMilestone);
            continue;
        }
        if (strcmp(kName, "BalanceData") == 0) {
            uintptr_t acc = 0, pbars = 0;
            if (cm_safe_read(obj + kOffset_Balance_Accumulation, &acc, 8) && acc && visited.insert(acc).second) {
                q.push({acc, depth + 1});
            }
            if (cm_safe_read(obj + kOffset_Balance_ProgressBars, &pbars, 8) && pbars && visited.insert(pbars).second) {
                q.push({pbars, depth + 1});
            }
            continue;
        }
        if (wantXRay) {
            if (strcmp(kName, "HiddenItemsMissionData") == 0) {
                cm_try_extract_xray_mission(obj, outXRay);
                continue;
            }
            if (strcmp(kName, "HiddenItemsPickPredictor") == 0) {
                cm_try_extract_xray_predictor(obj, outXRay);
                continue;
            }
        }

        if (depth >= maxDepth) continue;

        const auto &sc = cm_get_class_scan(klassPtr, kName);

        // 2. Mo Dictionary<K, V>
        if (sc.isDict && sc.dictEntriesOff > 0) {
            uintptr_t arrPtr = 0;
            int32_t cnt = 0;
            if (cm_safe_read(obj + sc.dictEntriesOff, &arrPtr, 8) && arrPtr != 0) {
                if (sc.dictCountOff > 0) cm_safe_read(obj + sc.dictCountOff, &cnt, 4);
                uint64_t arrMax = 0;
                cm_safe_read(arrPtr + 0x18, &arrMax, 8);
                int limit = (int)std::min<uint64_t>((cnt > 0 ? (uint64_t)cnt : arrMax), std::min<uint64_t>(arrMax, 48));

                uintptr_t arrKlass = 0;
                int32_t stride = 24;
                if (cm_safe_read(arrPtr, &arrKlass, 8) && cm_is_valid_klass(arrKlass) && api.array_element_size) {
                    int32_t s = api.array_element_size((void *)arrKlass);
                    if (s >= 16 && s <= 64) stride = s;
                }
                for (int i = 0; i < limit; i++) {
                    uintptr_t elem = arrPtr + 0x20 + (size_t)i * (size_t)stride;
                    int32_t hc = -1;
                    if (!cm_safe_read(elem, &hc, 4) || hc < 0) continue;
                    uintptr_t valObj = 0;
                    if (cm_safe_read(elem + 0x10, &valObj, 8) && valObj >= 0x100000000ULL) {
                        if (visited.insert(valObj).second) q.push({valObj, depth + 1});
                    }
                }
            }
            continue;
        }

        // 3. Mo List<T>
        if (sc.isList && sc.listItemsOff > 0) {
            uintptr_t arrPtr = 0;
            int32_t cnt = 0;
            if (cm_safe_read(obj + sc.listItemsOff, &arrPtr, 8) && arrPtr != 0) {
                if (sc.listSizeOff > 0) cm_safe_read(obj + sc.listSizeOff, &cnt, 4);
                int limit = std::min(cnt, 32);
                for (int i = 0; i < limit; i++) {
                    uintptr_t child = 0;
                    if (cm_safe_read(arrPtr + 0x20 + (size_t)i * 8, &child, 8) && child >= 0x100000000ULL) {
                        if (visited.insert(child).second) q.push({child, depth + 1});
                    }
                }
            }
            continue;
        }

        // 4. Theo cac reference fields
        for (size_t off : sc.refFieldOffsets) {
            uintptr_t child = 0;
            if (cm_safe_read(obj + off, &child, 8) && child >= 0x100000000ULL) {
                if (visited.insert(child).second) q.push({child, depth + 1});
            }
        }
    }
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

// ======================== HE THONG DU DOAN THICH NGHI THEO MOC THUONG ========================
struct HotZoneResult {
    int status; // 0 = AN TOAN (x1), 1 = SONG NGAN / SAP VAO SONG (Vang), 2 = VUNG NONG (Do), 3 = VUNG CHET / CAT LO (Tim)
    NSString *badgeText;
    NSString *rangeText;
    NSString *probText;
};

struct WeightedPoint {
    double val;
    double w;
};

static HotZoneResult cm_predict_adaptive(const std::vector<int> &history,
                                         const std::vector<int> &histTiers,
                                         int currentSpin,
                                         int activeTier) {
    HotZoneResult res;
    int n = (int)history.size();

    // Neu chua doc duoc thanh su kien tu RAM (activeTier == 0), tu uoc luong bac tu 5 chu ky gan nhat
    int effTier = activeTier;
    if (effTier <= 0) {
        if (n >= 4) {
            int k = std::min(n, 5);
            double rSum = 0.0;
            for (int i = n - k; i < n; i++) rSum += history[i];
            double rAvg = rSum / k;
            if (rAvg >= 150.0) effTier = 4;
            else if (rAvg >= 105.0) effTier = 3;
            else if (rAvg >= 72.0)  effTier = 2;
            else                    effTier = 1;
        } else {
            effTier = 2;
        }
    }

    std::vector<WeightedPoint> pts;
    double histSum = 0.0;
    int maxHist = 0;
    int leCount = 0;

    for (int i = 0; i < n; i++) {
        int v = history[i];
        if (v <= 0) continue;
        histSum += v;
        if (v > maxHist) maxHist = v;
        if (v <= currentSpin) leCount++;

        int age = (n - 1) - i;
        double decay = (effTier >= 3) ? 0.16 : 0.11;
        double w = std::exp(-decay * age);

        // Phan tach trong so theo cap moc thuong (chu ky o moc nho khong keo tut moc cao)
        int hTier = (i < (int)histTiers.size()) ? histTiers[i] : 0;
        if (hTier > 0) {
            int diff = std::abs(hTier - effTier);
            if (diff == 1) w *= 0.45;
            else if (diff >= 2) w *= 0.15;
        } else if (effTier >= 3 && v < 55 && age >= 3) {
            w *= 0.35;
        }
        pts.push_back({(double)v, w});
    }

    // Tien nghiem mem theo dung cap moc thuong (tu dong doi khi qua moc 810K -> 1M+ -> 2.2M)
    if (effTier == 1) {
        pts.push_back({45.0, 0.70});
        pts.push_back({62.0, 0.90});
        pts.push_back({85.0, 0.90});
    } else if (effTier == 2) {
        pts.push_back({58.0, 0.60});
        pts.push_back({88.0, 1.00});
        pts.push_back({118.0, 0.85});
        pts.push_back({148.0, 0.65});
    } else if (effTier == 3) {
        pts.push_back({32.0, 0.32});
        pts.push_back({115.0, 0.85});
        pts.push_back({148.0, 1.25});
        pts.push_back({175.0, 1.05});
        pts.push_back({205.0, 0.75});
    } else { // effTier == 4 (Moc Dinh >= 700K diem)
        pts.push_back({35.0, 0.25});
        pts.push_back({135.0, 0.85});
        pts.push_back({170.0, 1.25});
        pts.push_back({205.0, 1.15});
        pts.push_back({240.0, 0.85});
    }

    double wTotal = 0.0, wMean = 0.0, maxPt = 0.0;
    for (const auto &p : pts) {
        wTotal += p.w;
        wMean += p.val * p.w;
        if (p.val > maxPt) maxPt = p.val;
    }
    wMean /= std::max(1e-9, wTotal);

    double wVar = 0.0;
    for (const auto &p : pts) {
        double d = p.val - wMean;
        wVar += p.w * d * d;
    }
    double stdDev = std::sqrt(std::max(100.0, wVar / std::max(1e-9, wTotal)));
    double bw = std::min(16.0, std::max(6.0, 0.90 * stdDev * std::pow(std::max(4.0, wTotal), -0.2)));

    int sNow = std::max(1, currentSpin);
    int gridMax = std::max((int)maxPt + (int)(bw * 2.5) + 15, sNow + 35);
    std::vector<double> pdf(gridMax + 1, 0.0);
    double totalArea = 0.0;

    for (int g = 1; g <= gridMax; g++) {
        double val = 0.0;
        for (const auto &p : pts) {
            double z = ((double)g - p.val) / bw;
            val += p.w * std::exp(-0.5 * z * z);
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

    double pNext10 = (remMass > 1e-9) ? (next10Mass / remMass) : 0.0;
    double pctPassed = (n > 0) ? (100.0 * leCount / n) : 0.0;
    double meanHist = (n > 0) ? (histSum / n) : wMean;

    int winW = 14;
    int low = sNow;
    int high = std::min(gridMax, sNow + winW - 1);
    double bestWinMass = 0.0;

    if (remMass > 1e-9) {
        double bestScore = -1.0;
        int bestStart = sNow;
        int endLimit = std::max(sNow, gridMax - winW + 1);
        for (int st = sNow; st <= endLimit; st++) {
            double sumW = 0.0;
            for (int k = 0; k < winW; k++) sumW += pdf[st + k];
            double condProb = sumW / remMass;
            if (condProb > bestScore) {
                bestScore = condProb;
                bestStart = st;
            }
        }
        low = bestStart;
        high = bestStart + winW - 1;
        bestWinMass = bestScore;
    }

    double curRelDensity = (maxRemPdf > 1e-12) ? (pdf[sNow] / maxRemPdf) : 0.0;
    int tierCap = (effTier == 4) ? 255 : (effTier == 3 ? 220 : 175);
    int hardTailCap = std::max((int)maxPt + 10, tierCap);

    if (currentSpin > hardTailCap || (n >= 6 && currentSpin > std::max(maxHist, tierCap) + 8 && pNext10 < 0.14)) {
        res.status = 3;
        res.badgeText = @"DÂY SIÊU DÀI — GIỮ x1!";
        res.rangeText = [NSString stringWithFormat:@"Vượt trần %d → CẮT LỖ x1", std::max(maxHist, tierCap)];
    } else if (currentSpin >= low && currentSpin <= high && pNext10 >= 0.13) {
        if (effTier >= 3 && currentSpin < 50) {
            res.status = 1;
            res.badgeText = @"SÓNG NGẮN (<50) — CƯỢC NHẸ";
            res.rangeText = [NSString stringWithFormat:@"Nhịp ngắn: %d–%d (%.0f%%)", low, high, bestWinMass * 100.0];
        } else {
            res.status = 2;
            res.badgeText = @"ĐANG TRONG VÙNG NÓNG!";
            res.rangeText = [NSString stringWithFormat:@"Đỉnh nóng: %d–%d (%.0f%%)", low, high, bestWinMass * 100.0];
        }
    } else if (currentSpin >= (low - 6) && currentSpin < low) {
        res.status = 1;
        res.badgeText = @"SẮP VÀO SÓNG — CHUẨN BỊ!";
        res.rangeText = [NSString stringWithFormat:@"Đón sóng: %d–%d (%.0f%%)", low, high, bestWinMass * 100.0];
    } else if (currentSpin >= 48 && low - currentSpin >= 12 && (curRelDensity < 0.45 || pNext10 < 0.11)) {
        res.status = 3;
        res.badgeText = @"VÙNG CHẾT — HẠ x1 XẢ RÁC!";
        res.rangeText = [NSString stringWithFormat:@"Xả x1 → đón sóng %d–%d", low, high];
    } else {
        res.status = 0;
        res.badgeText = @"AN TOÀN / XẢ RÁC x1";
        res.rangeText = [NSString stringWithFormat:@"Sóng tới: %d–%d (%.0f%%)", low, high, bestWinMass * 100.0];
    }

    res.probText = [NSString stringWithFormat:@"10v tới: %.0f%% | Qua %.0f%% | TB: %.0f (%d)",
                    pNext10 * 100.0, pctPassed, meanHist, n];
    return res;
}

// ======================== GIAO DIEN NOI + X-RAY TREN IPAD ========================
@interface CMCounterHUD : NSObject
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UIButton *miniBubble;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UILabel *milestoneLabel;
@property (nonatomic, strong) UILabel *spinLabel;
@property (nonatomic, strong) UILabel *hotzoneLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UILabel *raLabel;
@property (nonatomic, strong) UILabel *dryLabel;
@property (nonatomic, strong) UILabel *lastReelLabel;
@property (nonatomic, strong) UIButton *xrayBtn;
@property (nonatomic, strong) UIButton *symModeBtn;

// Bang X-Ray Hidden Items
@property (nonatomic, strong) UIView *xrayPanel;
@property (nonatomic, strong) UILabel *xrayStatusLabel;
@property (nonatomic, strong) UIView *xrayGridView;
@property (nonatomic, assign) BOOL xrayVisible;
@property (nonatomic, assign) BOOL xrayFlipY;
@property (nonatomic, assign) BOOL xraySwapOrient;

@property (nonatomic, strong) NSTimer *attachTimer;
@property (nonatomic, strong) dispatch_source_t pollTimer;
@property (nonatomic, assign) BOOL minimized;
@property (nonatomic, assign) BOOL hookedOnce;

@property (nonatomic, assign) int currentSpin;
@property (nonatomic, assign) int raidCount;
@property (nonatomic, assign) int attackCount;
@property (nonatomic, assign) int dryStreak;
@property (nonatomic, assign) int32_t targetSymId;

@property (nonatomic, assign) uintptr_t lastInstance;
@property (nonatomic, assign) uintptr_t lastResultPtr;
@property (nonatomic, assign) uint64_t pollTickCount;
@property (nonatomic, strong) NSString *lastReelText;
@property (nonatomic, strong) NSMutableArray<NSString *> *csvRows;
@end

@implementation CMCounterHUD {
    std::vector<int> _history3Sym;
    std::vector<int> _histTiers;
    std::vector<int> _symGaps;
    AutoMilestoneInfo _milestone;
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
        _lastReelText = @"Đang chờ vào máy quay...";
        _csvRows = [NSMutableArray array];
        [self loadSavedState];
    }
    return self;
}

- (void)loadSavedState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    _currentSpin = (int)[ud integerForKey:@"cm_cur_spin"];
    _raidCount   = (int)[ud integerForKey:@"cm_raid_cnt"];
    _attackCount = (int)[ud integerForKey:@"cm_atk_cnt"];
    _dryStreak   = (int)[ud integerForKey:@"cm_dry_cnt"];
    NSInteger savedSym = [ud integerForKey:@"cm_target_sym"];
    if (savedSym > 0) _targetSymId = (int32_t)savedSym;

    NSArray<NSNumber *> *hist = [ud arrayForKey:@"cm_hist_3sym"];
    _history3Sym.clear();
    for (NSNumber *num in hist) _history3Sym.push_back(num.intValue);

    NSArray<NSNumber *> *tiers = [ud arrayForKey:@"cm_hist_tiers"];
    _histTiers.clear();
    for (NSNumber *num in tiers) _histTiers.push_back(num.intValue);
    while (_histTiers.size() < _history3Sym.size()) _histTiers.push_back(0);

    NSArray<NSNumber *> *gaps = [ud arrayForKey:@"cm_sym_gaps"];
    _symGaps.clear();
    for (NSNumber *num in gaps) _symGaps.push_back(num.intValue);

    NSArray<NSString *> *rows = [ud arrayForKey:@"cm_csv_rows"];
    if (rows) [_csvRows addObjectsFromArray:rows];
}

- (void)saveState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:_currentSpin forKey:@"cm_cur_spin"];
    [ud setInteger:_raidCount forKey:@"cm_raid_cnt"];
    [ud setInteger:_attackCount forKey:@"cm_atk_cnt"];
    [ud setInteger:_dryStreak forKey:@"cm_dry_cnt"];
    [ud setInteger:_targetSymId forKey:@"cm_target_sym"];

    NSMutableArray *hist = [NSMutableArray arrayWithCapacity:_history3Sym.size()];
    for (int v : _history3Sym) [hist addObject:@(v)];
    [ud setObject:hist forKey:@"cm_hist_3sym"];

    NSMutableArray *tiers = [NSMutableArray arrayWithCapacity:_histTiers.size()];
    for (int v : _histTiers) [tiers addObject:@(v)];
    [ud setObject:tiers forKey:@"cm_hist_tiers"];

    NSMutableArray *gaps = [NSMutableArray arrayWithCapacity:_symGaps.size()];
    for (int v : _symGaps) [gaps addObject:@(v)];
    [ud setObject:gaps forKey:@"cm_sym_gaps"];

    [ud setObject:_csvRows forKey:@"cm_csv_rows"];
    [ud synchronize];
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

    // 1. Bang dem chinh
    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(16, 66, 244, 246)];
    panel.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.92];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.5;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    panel.clipsToBounds = YES;
    [panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    [panel addSubview:[self makeBtn:@"—" frame:CGRectMake(212, 6, 26, 22)
                                 bg:[UIColor colorWithWhite:1.0 alpha:0.14]
                                 fg:UIColor.whiteColor sel:@selector(onMinimize)]];

    self.badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 200, 17)];
    self.badgeLabel.font = [UIFont boldSystemFontOfSize:11];
    self.badgeLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.badgeLabel];

    self.milestoneLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 23, 200, 14)];
    self.milestoneLabel.font = [UIFont boldSystemFontOfSize:10];
    self.milestoneLabel.textAlignment = NSTextAlignmentCenter;
    self.milestoneLabel.textColor = [UIColor colorWithRed:0.62 green:0.86 blue:1.0 alpha:1.0];
    [panel addSubview:self.milestoneLabel];

    self.spinLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 37, 228, 44)];
    self.spinLabel.font = [UIFont monospacedDigitSystemFontOfSize:39 weight:UIFontWeightHeavy];
    self.spinLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.spinLabel];

    self.hotzoneLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 82, 228, 17)];
    self.hotzoneLabel.font = [UIFont boldSystemFontOfSize:12];
    self.hotzoneLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.hotzoneLabel];

    self.detailLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 100, 228, 15)];
    self.detailLabel.font = [UIFont systemFontOfSize:10.5];
    self.detailLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.detailLabel];

    self.raLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 119, 224, 15)];
    self.raLabel.font = [UIFont boldSystemFontOfSize:11];
    [panel addSubview:self.raLabel];

    self.dryLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 136, 224, 15)];
    self.dryLabel.font = [UIFont systemFontOfSize:11];
    [panel addSubview:self.dryLabel];

    self.lastReelLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 153, 224, 15)];
    self.lastReelLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    self.lastReelLabel.textColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
    [panel addSubview:self.lastReelLabel];

    UIColor *darkBtn = [UIColor colorWithWhite:1.0 alpha:0.15];
    // Hang 1: -1, +1, No 3 Sym, Ve 0
    [panel addSubview:[self makeBtn:@"-1" frame:CGRectMake(8, 174, 34, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onMinus)]];
    [panel addSubview:[self makeBtn:@"+1" frame:CGRectMake(46, 174, 34, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onPlus)]];
    [panel addSubview:[self makeBtn:@"Nổ 3 Sym" frame:CGRectMake(84, 174, 82, 24)
                                 bg:[UIColor colorWithRed:0.95 green:0.55 blue:0.66 alpha:1.0]
                                 fg:UIColor.blackColor sel:@selector(onManual3Sym)]];
    [panel addSubview:[self makeBtn:@"Về 0" frame:CGRectMake(170, 174, 66, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onReset0)]];

    // Hang 2: X-Ray, Sym:30, Copy CSV, Xoa LS
    self.xrayBtn = [self makeBtn:@"X-Ray" frame:CGRectMake(8, 204, 52, 24)
                              bg:[UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.35]
                              fg:UIColor.whiteColor sel:@selector(onToggleXRay)];
    [panel addSubview:self.xrayBtn];

    self.symModeBtn = [self makeBtn:@"Sym:30" frame:CGRectMake(64, 204, 54, 24)
                                 bg:[UIColor colorWithRed:0.54 green:0.71 blue:0.98 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onCycleSymId)];
    [panel addSubview:self.symModeBtn];

    [panel addSubview:[self makeBtn:@"Copy" frame:CGRectMake(122, 204, 54, 24)
                                 bg:[UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.30]
                                 fg:UIColor.whiteColor sel:@selector(onCopyCSV)]];
    [panel addSubview:[self makeBtn:@"Xóa LS" frame:CGRectMake(180, 204, 56, 24)
                                 bg:[UIColor colorWithRed:0.95 green:0.35 blue:0.35 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onClearHistory)]];

    self.panelView = panel;

    // 2. Bong bong thu gon
    UIButton *bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    bubble.frame = CGRectMake(16, 66, 54, 54);
    bubble.layer.cornerRadius = 27;
    bubble.layer.borderWidth = 2.0;
    bubble.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
    bubble.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightHeavy];
    [bubble setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [bubble addTarget:self action:@selector(onExpand) forControlEvents:UIControlEventTouchUpInside];
    [bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];
    bubble.hidden = YES;
    self.miniBubble = bubble;

    // 3. Bang X-Ray su kien Dao O (Hidden Items)
    UIView *xp = [[UIView alloc] initWithFrame:CGRectMake(268, 66, 206, 244)];
    xp.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.15 alpha:0.93];
    xp.layer.cornerRadius = 14;
    xp.layer.borderWidth = 1.5;
    xp.layer.borderColor = [UIColor colorWithRed:0.98 green:0.70 blue:0.25 alpha:0.70].CGColor;
    xp.clipsToBounds = YES;
    xp.hidden = YES;
    [xp addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];

    UILabel *xTitle = [[UILabel alloc] initWithFrame:CGRectMake(8, 6, 112, 20)];
    xTitle.text = @"X-RAY ĐÀO Ô";
    xTitle.font = [UIFont boldSystemFontOfSize:11];
    xTitle.textColor = [UIColor colorWithRed:1.0 green:0.80 blue:0.35 alpha:1.0];
    [xp addSubview:xTitle];

    [xp addSubview:[self makeBtn:@"↕" frame:CGRectMake(122, 6, 24, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onXRayFlip)]];
    [xp addSubview:[self makeBtn:@"↻" frame:CGRectMake(149, 6, 24, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onXRayRotate)]];
    [xp addSubview:[self makeBtn:@"✕" frame:CGRectMake(176, 6, 24, 20) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onToggleXRay)]];

    self.xrayStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 28, 190, 16)];
    self.xrayStatusLabel.font = [UIFont systemFontOfSize:10];
    self.xrayStatusLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    self.xrayStatusLabel.textAlignment = NSTextAlignmentCenter;
    self.xrayStatusLabel.text = @"Chưa vào sự kiện Đào Ô...";
    [xp addSubview:self.xrayStatusLabel];

    self.xrayGridView = [[UIView alloc] initWithFrame:CGRectMake(13, 48, 180, 180)];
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

- (void)onToggleXRay {
    self.xrayVisible = !self.xrayVisible;
    self.xrayPanel.hidden = !self.xrayVisible;
    self.xrayBtn.backgroundColor = self.xrayVisible
        ? [UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.85]
        : [UIColor colorWithRed:0.98 green:0.65 blue:0.20 alpha:0.35];
    if (self.xrayVisible) [self renderXRayGrid];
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

- (void)onReset0 {
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.dryStreak = 0;
    [self saveState];
    [self refreshUI];
}

- (void)onManual3Sym {
    [self log3SymHitWithSource:@"Manual"];
}

- (void)onCycleSymId {
    if (self.targetSymId == 30) self.targetSymId = 20;
    else if (self.targetSymId == 20) self.targetSymId = 50;
    else self.targetSymId = 30;
    [self saveState];
    [self refreshUI];
}

- (void)onCopyCSV {
    NSMutableString *csv = [NSMutableString stringWithString:@"timestamp,cycle_no,spins_to_3sym,raids_3pig,attacks_3hammer,avg_sym_gap,source,milestone_idx,milestone_target\n"];
    for (NSString *r in self.csvRows) {
        [csv appendFormat:@"%@\n", r];
    }
    [UIPasteboard generalPasteboard].string = csv;
    self.lastReelText = [NSString stringWithFormat:@"Đã copy %lu chu kỳ vào Clipboard!", (unsigned long)self.csvRows.count];
    [self refreshUI];
}

- (void)onClearHistory {
    _history3Sym.clear();
    _histTiers.clear();
    _symGaps.clear();
    [self.csvRows removeAllObjects];
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.dryStreak = 0;
    self.lastReelText = @"Đã xóa sạch lịch sử (sự kiện mới).";
    [self saveState];
    [self refreshUI];
}

- (void)log3SymHitWithSource:(NSString *)source {
    int spins = MAX(1, self.currentSpin);
    int raids = self.raidCount;
    int atks  = self.attackCount;
    double avgGap = 0.0;
    if (!_symGaps.empty()) {
        for (int g : _symGaps) avgGap += g;
        avgGap /= _symGaps.size();
    }

    int curTier = _milestone.valid ? _milestone.autoTier : 0;
    _history3Sym.push_back(spins);
    _histTiers.push_back(curTier);

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSString *ts = [df stringFromDate:[NSDate date]];
    NSString *row = [NSString stringWithFormat:@"%@,%zu,%d,%d,%d,%.2f,%@,%d,%lld",
                     ts, _history3Sym.size(), spins, raids, atks, avgGap, source,
                     _milestone.valid ? _milestone.missionIndex : -1,
                     _milestone.valid ? _milestone.targetPoints : 0LL];
    [self.csvRows addObject:row];

    self.lastReelText = [NSString stringWithFormat:@"NỔ 3 SYM ở vòng %d! (%dH, %dB)", spins, raids, atks];
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.dryStreak = 0;
    [self saveState];
    [self refreshUI];
}

- (void)renderXRayGrid {
    if (!self.xrayVisible || !self.xrayGridView) return;
    if (!_xrayBoard.valid || _xrayBoard.gridW <= 0 || _xrayBoard.gridH <= 0) {
        self.xrayStatusLabel.text = @"Chưa vào sự kiện Đào Ô (Hidden Items)";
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
    int activeTier = _milestone.valid ? _milestone.autoTier : 0;
    HotZoneResult pred = cm_predict_adaptive(_history3Sym, _histTiers, self.currentSpin, activeTier);

    UIColor *bgColor, *accentColor, *fgColor;
    NSString *badge = pred.badgeText;

    if (!self.hookedOnce) {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.92];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
        badge       = @"ĐANG KẾT NỐI GAME...";
    } else if (pred.status == 2) {
        bgColor     = [UIColor colorWithRed:0.38 green:0.08 blue:0.12 alpha:0.93];
        accentColor = [UIColor colorWithRed:1.00 green:0.42 blue:0.51 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.90 blue:0.92 alpha:1.0];
    } else if (pred.status == 1) {
        bgColor     = [UIColor colorWithRed:0.33 green:0.24 blue:0.07 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.99 green:0.88 blue:0.55 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.82 alpha:1.0];
    } else if (pred.status == 3) {
        bgColor     = [UIColor colorWithRed:0.24 green:0.10 blue:0.34 alpha:0.93];
        accentColor = [UIColor colorWithRed:0.84 green:0.65 blue:1.00 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.94 green:0.88 blue:1.00 alpha:1.0];
    } else {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.92];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
    }

    self.panelView.backgroundColor = bgColor;
    self.miniBubble.backgroundColor = bgColor;
    [self.miniBubble setTitle:[NSString stringWithFormat:@"%d", self.currentSpin] forState:UIControlStateNormal];

    self.badgeLabel.text = badge;
    self.badgeLabel.textColor = accentColor;

    if (_milestone.valid) {
        NSString *tName = (_milestone.autoTier == 4) ? @"ĐỈNH" : (_milestone.autoTier == 3 ? @"CAO" : (_milestone.autoTier == 2 ? @"TRUNG" : @"THẤP"));
        NSString *idxTxt = (_milestone.missionIndex >= 0) ? [NSString stringWithFormat:@"#%d ", _milestone.missionIndex] : @"";
        self.milestoneLabel.text = [NSString stringWithFormat:@"Mốc %@%@/%@ [%@]",
                                    idxTxt, cm_fmt_short(_milestone.currentPoints), cm_fmt_short(_milestone.targetPoints), tName];
    } else {
        self.milestoneLabel.text = @"Auto-Mốc: Đang theo dõi nhịp quay";
    }

    self.spinLabel.text = [NSString stringWithFormat:@"%d", self.currentSpin];
    self.spinLabel.textColor = accentColor;
    self.hotzoneLabel.text = pred.rangeText;
    self.hotzoneLabel.textColor = accentColor;
    self.detailLabel.text = pred.probText;
    self.detailLabel.textColor = fgColor;

    self.raLabel.text = [NSString stringWithFormat:@"3 Heo: %d   |   3 Búa: %d", self.raidCount, self.attackCount];
    self.raLabel.textColor = fgColor;

    NSString *avgTxt = @"--";
    if (!_symGaps.empty()) {
        double s = 0.0;
        for (int g : _symGaps) s += g;
        avgTxt = [NSString stringWithFormat:@"%.1f", s / _symGaps.size()];
    }
    self.dryLabel.text = [NSString stringWithFormat:@"Tịt sym: %d  (TB: %@ v/lần)", self.dryStreak, avgTxt];
    self.dryLabel.textColor = fgColor;
    self.lastReelLabel.text = self.lastReelText;

    [self.symModeBtn setTitle:[NSString stringWithFormat:@"Sym:%d", self.targetSymId] forState:UIControlStateNormal];
}

// ======================== VONG QUET BO NHO 60Hz ========================
- (void)pollMemoryOnce {
    self.pollTickCount++;

    // Dinh ky quet tu dong moc su kien (moi 2.5 giay) va X-Ray (moi 0.6 giay khi bat)
    BOOL doScan = self.xrayVisible ? (self.pollTickCount % 38 == 1) : (self.pollTickCount % 150 == 1);
    if (doScan && self.hookedOnce) {
        AutoMilestoneInfo ms;
        XRayBoardInfo xr;
        cm_scan_game_state(self.xrayVisible, ms, xr);

        BOOL wantXR = self.xrayVisible;
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL changed = NO;
            if (ms.valid) {
                if (!self->_milestone.valid ||
                    self->_milestone.targetPoints != ms.targetPoints ||
                    self->_milestone.currentPoints != ms.currentPoints ||
                    self->_milestone.missionIndex != ms.missionIndex) {
                    if (self->_milestone.valid && self->_milestone.targetPoints != ms.targetPoints) {
                        self.lastReelText = [NSString stringWithFormat:@"Lên mốc mới: %@ điểm!", cm_fmt_short(ms.targetPoints)];
                    }
                    self->_milestone = ms;
                    changed = YES;
                }
            }
            if (wantXR) {
                self->_xrayBoard = xr;
                [self renderXRayGrid];
            }
            if (changed) [self refreshUI];
        });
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
                self.lastReelText = @"Đã nối bộ nhớ Final! Auto-Mốc bật.";
                [self refreshUI];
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
        self.currentSpin += 1;

        int32_t tSym = self.targetSymId;
        int nSym = (s1 == tSym ? 1 : 0) + (s2 == tSym ? 1 : 0) + (s3 == tSym ? 1 : 0);
        BOOL is3Pig = (s1 == 4 && s2 == 4 && s3 == 4);
        BOOL is3Hammer = (s1 == 3 && s2 == 3 && s3 == 3);

        NSString *n1 = cm_symbol_short_name(s1, tSym);
        NSString *n2 = cm_symbol_short_name(s2, tSym);
        NSString *n3 = cm_symbol_short_name(s3, tSym);

        if (is3Pig) self.raidCount += 1;
        if (is3Hammer) self.attackCount += 1;

        if (nSym == 3) {
            [self log3SymHitWithSource:@"Auto"];
            return;
        }

        if (nSym == 1 || nSym == 2) {
            int gap = self.dryStreak + 1;
            self->_symGaps.push_back(gap);
            if (self->_symGaps.size() > 500) {
                self->_symGaps.erase(self->_symGaps.begin());
            }
            self.dryStreak = 0;
        } else {
            self.dryStreak += 1;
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
