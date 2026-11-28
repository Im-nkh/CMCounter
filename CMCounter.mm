#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <dlfcn.h>
#include <cmath>
#include <cstring>
#include <vector>
#include <algorithm>

// ======================== DIA CHI BO NHO COIN MASTER 3.5.2800 ========================
static constexpr uintptr_t kSlotMachineManagerTypeInfoRVA = 112228824ULL; // 0x6B079D8
static constexpr uintptr_t kStaticOffset_Instance         = 0x10;
static constexpr uintptr_t kOffset_CurrentSlotResult      = 0x188;
static constexpr uintptr_t kOffset_SlotResult_Symbols     = 0x10;
static constexpr uintptr_t kOffset_Symbol1                = 0x10;
static constexpr uintptr_t kOffset_Symbol2                = 0x14;
static constexpr uintptr_t kOffset_Symbol3                = 0x18;

// ======================== DOC BO NHO AN TOAN (CHONG VANG GAME) ========================
static bool cm_safe_read(uintptr_t addr, void *out, size_t size) {
    if (addr < 0x100000000ULL) return false;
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

// Kieu ham IL2CPP API (uu tien dung API goc truoc, du phong bang offset tinh)
typedef void* (*fn_domain_get)(void);
typedef void** (*fn_domain_get_assemblies)(void *domain, size_t *size);
typedef void* (*fn_assembly_get_image)(void *assembly);
typedef void* (*fn_class_from_name)(void *image, const char *ns, const char *name);
typedef void* (*fn_class_get_field_from_name)(void *klass, const char *name);
typedef void  (*fn_field_static_get_value)(void *field, void *value);

static uintptr_t cm_find_slot_manager_via_api() {
    static bool inited = false;
    static void *cachedField = nullptr;
    static fn_field_static_get_value pGetStatic = nullptr;

    if (!inited) {
        inited = true;
        void *handle = dlopen(nullptr, RTLD_NOW);
        auto pDomainGet  = (fn_domain_get)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
        auto pGetAsms    = (fn_domain_get_assemblies)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
        auto pAsmImage   = (fn_assembly_get_image)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
        auto pClassName  = (fn_class_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
        auto pFieldName  = (fn_class_get_field_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_field_from_name");
        pGetStatic       = (fn_field_static_get_value)dlsym(RTLD_DEFAULT, "il2cpp_field_static_get_value");

        if (handle && pDomainGet && pGetAsms && pAsmImage && pClassName && pFieldName && pGetStatic) {
            void *domain = pDomainGet();
            if (domain) {
                size_t asmCount = 0;
                void **asms = pGetAsms(domain, &asmCount);
                for (size_t i = 0; i < asmCount; i++) {
                    void *img = pAsmImage(asms[i]);
                    if (!img) continue;
                    void *klass = pClassName(img, "", "SlotMachineManager");
                    if (klass) {
                        cachedField = pFieldName(klass, "Instance");
                        break;
                    }
                }
            }
        }
    }

    if (cachedField && pGetStatic) {
        uintptr_t inst = 0;
        pGetStatic(cachedField, &inst);
        return inst;
    }
    return 0;
}

static uintptr_t cm_find_slot_manager_via_rva() {
    static uintptr_t unityBase = 0;
    static ptrdiff_t cachedStaticFieldsOff = -1;
    if (unityBase == 0) {
        unityBase = cm_get_unity_base();
        if (unityBase == 0) return 0;
    }

    uintptr_t klass = 0;
    if (!cm_safe_read(unityBase + kSlotMachineManagerTypeInfoRVA, &klass, sizeof(klass)) || klass == 0) {
        return 0;
    }

    if (cachedStaticFieldsOff < 0) {
        // Tu do vi tri truong `klass` (tro nguoc ve chinh no) -> +0x40 chinh la `static_fields`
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

static uintptr_t cm_get_slot_manager_instance() {
    uintptr_t inst = cm_find_slot_manager_via_api();
    if (inst != 0) return inst;
    return cm_find_slot_manager_via_rva();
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

// ======================== DU DOAN VUNG NONG (KDE XSTK) ========================
struct HotZoneResult {
    int status; // 0 = NORMAL, 1 = WARM, 2 = HOT
    NSString *rangeText;
    NSString *detailText;
};

static HotZoneResult cm_predict_hot_zone(const std::vector<int> &history, int currentSpin) {
    HotZoneResult res;
    int n = (int)history.size();
    if (n < 5) {
        double mean = 0.0;
        if (n > 0) {
            for (int v : history) mean += v;
            mean /= n;
        }
        res.status = 0;
        res.rangeText = [NSString stringWithFormat:@"Cần thêm mẫu (%d/5 chu kỳ)", n];
        res.detailText = (n > 0)
            ? [NSString stringWithFormat:@"TB tạm: %.1f vòng", mean]
            : @"Chưa có lịch sử nổ 3 Sym";
        return res;
    }

    double sum = 0.0;
    int maxH = 0;
    int leCount = 0;
    for (int v : history) {
        sum += v;
        if (v > maxH) maxH = v;
        if (v <= currentSpin) leCount++;
    }
    double mean = sum / n;
    double pctPassed = (100.0 * leCount) / n;

    if (currentSpin > maxH + 2) {
        res.status = 2;
        res.rangeText = [NSString stringWithFormat:@"QUÁ HẠN (vượt %d)", maxH];
        res.detailText = [NSString stringWithFormat:@"Qua 100%% lịch sử (%d mẫu) | TB: %.1f", n, mean];
        return res;
    }

    double varSum = 0.0;
    for (int v : history) {
        double d = v - mean;
        varSum += d * d;
    }
    double stdDev = (n > 1) ? std::sqrt(varSum / (n - 1)) : 10.0;
    double bw = std::max(4.0, 1.06 * stdDev * std::pow((double)n, -0.2));

    int gridMax = maxH + (int)(bw * 2.0) + 10;
    int startS = std::max(1, currentSpin);
    std::vector<double> remPdf;
    std::vector<int> remGrid;
    double totalMass = 0.0;

    for (int g = startS; g <= gridMax; g++) {
        double p = 0.0;
        for (int v : history) {
            double z = ((double)g - (double)v) / bw;
            p += std::exp(-0.5 * z * z);
        }
        p /= n;
        remPdf.push_back(p);
        remGrid.push_back(g);
        totalMass += p;
    }

    if (totalMass < 1e-9 || remPdf.empty()) {
        res.status = 2;
        res.rangeText = [NSString stringWithFormat:@"QUÁ HẠN (mốc %d)", maxH];
        res.detailText = [NSString stringWithFormat:@"Qua %.0f%% mẫu | TB: %.1f", pctPassed, mean];
        return res;
    }

    for (double &p : remPdf) p /= totalMass;

    int winW = std::min(24, std::max(10, (int)std::llround(1.4 * bw)));
    int low = remGrid.front();
    int high = remGrid.back();
    double bestProb = 1.0;

    if ((int)remPdf.size() > winW) {
        std::vector<double> csum(remPdf.size() + 1, 0.0);
        for (size_t i = 0; i < remPdf.size(); i++) {
            csum[i + 1] = csum[i] + remPdf[i];
        }
        bestProb = -1.0;
        int bestIdx = 0;
        for (int i = 0; i <= (int)remPdf.size() - winW; i++) {
            double ws = csum[i + winW] - csum[i];
            if (ws > bestProb) {
                bestProb = ws;
                bestIdx = i;
            }
        }
        low = remGrid[bestIdx];
        high = remGrid[bestIdx + winW - 1];
    }

    if (currentSpin >= low && currentSpin <= high) {
        res.status = 2;
    } else if (currentSpin >= (low - 5) && currentSpin < low) {
        res.status = 1;
    } else {
        res.status = 0;
    }

    res.rangeText = [NSString stringWithFormat:@"Vùng nóng: %d – %d (%.0f%%)", low, high, bestProb * 100.0];
    res.detailText = [NSString stringWithFormat:@"Qua %.0f%% | TB: %.1f (%d mẫu)", pctPassed, mean, n];
    return res;
}

// ======================== GIAO DIEN NOI TREN IPAD ========================
@interface CMCounterHUD : NSObject
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UIButton *miniBubble;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UILabel *spinLabel;
@property (nonatomic, strong) UILabel *hotzoneLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UILabel *raLabel;
@property (nonatomic, strong) UILabel *dryLabel;
@property (nonatomic, strong) UILabel *lastReelLabel;
@property (nonatomic, strong) UIButton *symModeBtn;
@property (nonatomic, strong) NSTimer *attachTimer;
@property (nonatomic, assign) dispatch_source_t pollTimer;
@property (nonatomic, assign) BOOL minimized;
@property (nonatomic, assign) BOOL hookedOnce;

@property (nonatomic, assign) int currentSpin;
@property (nonatomic, assign) int raidCount;
@property (nonatomic, assign) int attackCount;
@property (nonatomic, assign) int dryStreak;
@property (nonatomic, assign) int32_t targetSymId;

@property (nonatomic, assign) uintptr_t lastInstance;
@property (nonatomic, assign) uintptr_t lastResultPtr;
@property (nonatomic, strong) NSString *lastReelText;
@property (nonatomic, strong) NSMutableArray<NSString *> *csvRows;
@end

@implementation CMCounterHUD {
    std::vector<int> _history3Sym;
    std::vector<int> _symGaps;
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
        _targetSymId = 30; // SlotSymbol.accumulation = 30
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

    CGRect panelFrame = CGRectMake(16, 70, 232, 232);
    UIView *panel = [[UIView alloc] initWithFrame:panelFrame];
    panel.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.90];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.5;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    panel.clipsToBounds = YES;

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [panel addGestureRecognizer:pan];

    // Thanh tieu de + nut thu gon
    UIButton *minBtn = [self makeBtn:@"—" frame:CGRectMake(200, 6, 26, 22)
                                  bg:[UIColor colorWithWhite:1.0 alpha:0.14]
                                  fg:[UIColor whiteColor] sel:@selector(onMinimize)];
    [panel addSubview:minBtn];

    self.badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 7, 188, 18)];
    self.badgeLabel.font = [UIFont boldSystemFontOfSize:11];
    self.badgeLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.badgeLabel];

    self.spinLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 25, 216, 48)];
    self.spinLabel.font = [UIFont monospacedDigitSystemFontOfSize:42 weight:UIFontWeightHeavy];
    self.spinLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.spinLabel];

    self.hotzoneLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 74, 216, 18)];
    self.hotzoneLabel.font = [UIFont boldSystemFontOfSize:12];
    self.hotzoneLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.hotzoneLabel];

    self.detailLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 93, 216, 15)];
    self.detailLabel.font = [UIFont systemFontOfSize:10.5];
    self.detailLabel.textAlignment = NSTextAlignmentCenter;
    [panel addSubview:self.detailLabel];

    self.raLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 114, 212, 16)];
    self.raLabel.font = [UIFont boldSystemFontOfSize:11];
    [panel addSubview:self.raLabel];

    self.dryLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 132, 212, 16)];
    self.dryLabel.font = [UIFont systemFontOfSize:11];
    [panel addSubview:self.dryLabel];

    self.lastReelLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, 150, 212, 16)];
    self.lastReelLabel.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    self.lastReelLabel.textColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
    [panel addSubview:self.lastReelLabel];

    // Hang nut 1: -1, +1, Ghi 3 Sym, Reset 0
    UIColor *darkBtn = [UIColor colorWithWhite:1.0 alpha:0.15];
    [panel addSubview:[self makeBtn:@"-1" frame:CGRectMake(8, 172, 34, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onMinus)]];
    [panel addSubview:[self makeBtn:@"+1" frame:CGRectMake(46, 172, 34, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onPlus)]];
    [panel addSubview:[self makeBtn:@"Nổ 3 Sym" frame:CGRectMake(84, 172, 78, 24)
                                 bg:[UIColor colorWithRed:0.95 green:0.55 blue:0.66 alpha:1.0]
                                 fg:[UIColor blackColor] sel:@selector(onManual3Sym)]];
    [panel addSubview:[self makeBtn:@"Về 0" frame:CGRectMake(166, 172, 58, 24) bg:darkBtn fg:UIColor.whiteColor sel:@selector(onReset0)]];

    // Hang nut 2: Sym ID, Copy CSV, Xoa LS
    self.symModeBtn = [self makeBtn:@"Sym:30" frame:CGRectMake(8, 201, 64, 24)
                                 bg:[UIColor colorWithRed:0.54 green:0.71 blue:0.98 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onCycleSymId)];
    [panel addSubview:self.symModeBtn];
    [panel addSubview:[self makeBtn:@"Copy CSV" frame:CGRectMake(76, 201, 76, 24)
                                 bg:[UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:0.30]
                                 fg:UIColor.whiteColor sel:@selector(onCopyCSV)]];
    [panel addSubview:[self makeBtn:@"Xóa LS" frame:CGRectMake(156, 201, 68, 24)
                                 bg:[UIColor colorWithRed:0.95 green:0.35 blue:0.35 alpha:0.35]
                                 fg:UIColor.whiteColor sel:@selector(onClearHistory)]];

    self.panelView = panel;

    // Bong bong thu gon
    UIButton *bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    bubble.frame = CGRectMake(16, 70, 54, 54);
    bubble.layer.cornerRadius = 27;
    bubble.layer.borderWidth = 2.0;
    bubble.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.5].CGColor;
    bubble.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightHeavy];
    [bubble setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [bubble addTarget:self action:@selector(onExpand) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *bPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [bubble addGestureRecognizer:bPan];
    bubble.hidden = YES;
    self.miniBubble = bubble;

    [self refreshUI];
}

- (void)ensureAttached {
    UIWindow *win = [self activeWindow];
    if (!win) return;
    if (!self.panelView) [self setupUI];
    if (self.panelView.superview != win) {
        [win addSubview:self.panelView];
        [win addSubview:self.miniBubble];
    }
    [win bringSubviewToFront:self.panelView];
    [win bringSubviewToFront:self.miniBubble];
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
    // Mac dinh 30 (accumulation), co the chuyen nhanh 20 (mystic) hoac 50 (betBonanza)
    if (self.targetSymId == 30) self.targetSymId = 20;
    else if (self.targetSymId == 20) self.targetSymId = 50;
    else self.targetSymId = 30;
    [self saveState];
    [self refreshUI];
}

- (void)onCopyCSV {
    NSMutableString *csv = [NSMutableString stringWithString:@"timestamp,cycle_no,spins_to_3sym,raids_3pig,attacks_3hammer,avg_sym_gap,source\n"];
    for (NSString *r in self.csvRows) {
        [csv appendFormat:@"%@\n", r];
    }
    [UIPasteboard generalPasteboard].string = csv;
    self.lastReelText = [NSString stringWithFormat:@"Đã copy %lu chu kỳ vào Clipboard!", (unsigned long)self.csvRows.count];
    [self refreshUI];
}

- (void)onClearHistory {
    _history3Sym.clear();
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

    _history3Sym.push_back(spins);
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSString *ts = [df stringFromDate:[NSDate date]];
    NSString *row = [NSString stringWithFormat:@"%@,%zu,%d,%d,%d,%.2f,%@",
                     ts, _history3Sym.size(), spins, raids, atks, avgGap, source];
    [self.csvRows addObject:row];

    self.lastReelText = [NSString stringWithFormat:@"NỔ 3 SYM ở vòng %d! (%dH, %dB)", spins, raids, atks];
    self.currentSpin = 0;
    self.raidCount = 0;
    self.attackCount = 0;
    self.dryStreak = 0;
    [self saveState];
    [self refreshUI];
}

- (void)refreshUI {
    HotZoneResult pred = cm_predict_hot_zone(_history3Sym, self.currentSpin);

    UIColor *bgColor, *accentColor, *fgColor;
    NSString *badge;
    if (pred.status == 2) {
        bgColor     = [UIColor colorWithRed:0.35 green:0.08 blue:0.12 alpha:0.92];
        accentColor = [UIColor colorWithRed:1.00 green:0.42 blue:0.51 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.90 blue:0.92 alpha:1.0];
        badge       = @"ĐANG TRONG VÙNG NÓNG!";
    } else if (pred.status == 1) {
        bgColor     = [UIColor colorWithRed:0.30 green:0.22 blue:0.08 alpha:0.92];
        accentColor = [UIColor colorWithRed:0.98 green:0.89 blue:0.69 alpha:1.0];
        fgColor     = [UIColor colorWithRed:1.00 green:0.95 blue:0.82 alpha:1.0];
        badge       = @"SẮP VÀO VÙNG NÓNG!";
    } else {
        bgColor     = [UIColor colorWithRed:0.12 green:0.12 blue:0.18 alpha:0.90];
        accentColor = [UIColor colorWithRed:0.65 green:0.89 blue:0.63 alpha:1.0];
        fgColor     = [UIColor colorWithRed:0.82 green:0.85 blue:0.96 alpha:1.0];
        badge       = self.hookedOnce ? @"AN TOÀN / RÁC (LIVE)" : @"ĐANG KẾT NỐI GAME...";
    }

    self.panelView.backgroundColor = bgColor;
    self.miniBubble.backgroundColor = bgColor;
    [self.miniBubble setTitle:[NSString stringWithFormat:@"%d", self.currentSpin] forState:UIControlStateNormal];

    self.badgeLabel.text = badge;
    self.badgeLabel.textColor = accentColor;
    self.spinLabel.text = [NSString stringWithFormat:@"%d", self.currentSpin];
    self.spinLabel.textColor = accentColor;
    self.hotzoneLabel.text = pred.rangeText;
    self.hotzoneLabel.textColor = accentColor;
    self.detailLabel.text = pred.detailText;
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
    uintptr_t inst = cm_get_slot_manager_instance();
    if (inst == 0) return;

    uintptr_t resPtr = 0;
    if (!cm_safe_read(inst + kOffset_CurrentSlotResult, &resPtr, sizeof(resPtr))) return;

    // Lan dau bat duoc SlotMachineManager (hoac vua tao lai) -> dong bo con tro, khong dem ao
    if (inst != self.lastInstance) {
        self.lastInstance = inst;
        self.lastResultPtr = resPtr;
        if (!self.hookedOnce) {
            self.hookedOnce = YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                self.lastReelText = @"Đã nối bộ nhớ máy quay! Sẵn sàng.";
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

    // Bo qua trang thai rong (0,0,0)
    if (s1 == 0 && s2 == 0 && s3 == 0) return;

    // Chot da bat dung 1 vong quay moi 100%!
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
        __weak typeof(self) weakSelf = self;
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
