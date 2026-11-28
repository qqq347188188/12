/*
 * GMInject.dylib —— 卡车之星 1.0.2407 内置 GM 注入器（悬浮窗版）
 *
 * 功能：
 *   1. 悬浮按钮「GM」：可拖动，点击弹出全屏道具面板
 *   2. 道具面板：内置 1441 条道具（gm_items.h），支持按名称/代码搜索，点击按代码类型分派到对应 GM 方法
 *   3. 仍兼容 GMConfig.json 配置驱动（enabled=true 时启动自动执行 actions）
 *
 * 注入：越狱 ElleKit/Substrate 用 plist filter；或 TrollStore 改包 LC_LOAD_DYLIB。
 * 日志：Documents/GMInject.log
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <limits.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <pthread.h>
#import <stdarg.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>
#import "gm_offsets.h"
#import "gm_items.h"
#import "gm_cars.h"

/* ---------------- IL2CPP 运行时类型与函数指针 ---------------- */
typedef void* Il2CppDomain;
typedef void* Il2CppAssembly;
typedef void* Il2CppImage;
typedef void* Il2CppClass;
typedef void* Il2CppObject;
typedef void* Il2CppString;
typedef void* Il2CppField;
typedef void* MethodInfo;

typedef Il2CppDomain*   (*fn_domain_get)(void);
typedef const Il2CppAssembly** (*fn_domain_get_assemblies)(Il2CppDomain*, size_t*);
typedef Il2CppImage*    (*fn_assembly_get_image)(const Il2CppAssembly*);
typedef Il2CppClass*    (*fn_class_from_name)(Il2CppImage*, const char*, const char*);
typedef MethodInfo*     (*fn_class_get_method_from_name)(Il2CppClass*, const char*, int);
typedef Il2CppObject*   (*fn_runtime_invoke)(MethodInfo*, Il2CppObject*, void**, Il2CppObject**);
typedef Il2CppString*   (*fn_string_new)(const char*);
typedef Il2CppField*    (*fn_class_get_field_from_name)(Il2CppClass*, const char*);
typedef void            (*fn_field_static_get_value)(Il2CppField*, void*);
typedef uint32_t        (*fn_method_get_param_count)(MethodInfo*);
typedef MethodInfo*     (*fn_class_get_methods)(Il2CppClass*, void**);
typedef const char*     (*fn_method_get_name)(MethodInfo*);
typedef const void*     (*fn_method_get_param)(MethodInfo*, uint32_t);
typedef const char*     (*fn_method_get_param_name)(MethodInfo*, uint32_t);
typedef char*           (*fn_type_get_name)(const void*);
typedef Il2CppClass*    (*fn_class_from_type)(const void*);
typedef uint8_t         (*fn_class_is_valuetype)(Il2CppClass*);
typedef int32_t         (*fn_class_instance_size)(Il2CppClass*);
typedef void            (*fn_field_get_value)(Il2CppObject*, Il2CppField*, void*);
typedef Il2CppField*    (*fn_class_get_fields)(Il2CppClass*, void**);
typedef const void*     (*fn_field_get_type)(Il2CppField*);
typedef void*           (*fn_object_unbox)(Il2CppObject*);
typedef uint32_t        (*fn_method_get_flags)(MethodInfo*, uint32_t*);
typedef Il2CppObject*   (*fn_thread_attach)(Il2CppDomain*);
typedef const char*     (*fn_image_get_name)(Il2CppImage*);
typedef const char*     (*fn_class_get_name)(Il2CppClass*);
typedef Il2CppClass*    (*fn_object_get_class)(Il2CppObject*);
typedef uint32_t        (*fn_field_get_flags)(Il2CppField*);
typedef const char*     (*fn_field_get_name)(Il2CppField*);
typedef size_t          (*fn_image_get_class_count)(const Il2CppImage*);
typedef Il2CppClass*    (*fn_image_get_class)(const Il2CppImage*, size_t);
typedef const void*     (*fn_method_get_return_type)(MethodInfo*);
typedef const void*     (*fn_class_get_type)(Il2CppClass*);
typedef Il2CppObject*   (*fn_type_get_object)(const void*);

static fn_domain_get               g_domain_get = NULL;
static fn_domain_get_assemblies    g_get_assemblies = NULL;
static fn_assembly_get_image       g_get_image = NULL;
static fn_class_from_name          g_class_from_name = NULL;
static fn_class_get_method_from_name g_get_method = NULL;
static fn_runtime_invoke           g_invoke = NULL;
static fn_string_new               g_string_new = NULL;
static fn_class_get_field_from_name g_get_field = NULL;
static fn_field_static_get_value   g_static_get = NULL;
static fn_method_get_param_count   g_param_count = NULL;
static fn_class_get_methods        g_class_get_methods = NULL;
static fn_method_get_name          g_method_get_name = NULL;
static fn_method_get_param         g_get_param = NULL;
static fn_method_get_param_name    g_param_name = NULL;
static fn_type_get_name            g_type_name = NULL;
static fn_class_from_type          g_class_from_type = NULL;
static fn_class_is_valuetype       g_is_valuetype = NULL;
static fn_class_instance_size      g_instance_size = NULL;
static fn_field_get_value          g_field_get = NULL;
static fn_class_get_fields         g_class_get_fields = NULL;
static fn_field_get_type           g_field_type = NULL;
static fn_object_unbox             g_unbox = NULL;
static fn_method_get_flags         g_method_flags = NULL;
static fn_thread_attach            g_thread_attach = NULL;
static fn_image_get_name           g_image_name = NULL;
static fn_class_get_name           g_class_name = NULL;
static fn_object_get_class         g_object_class = NULL;
static fn_field_get_flags          g_field_flags = NULL;
static fn_field_get_name           g_field_name = NULL;
static fn_image_get_class_count    g_image_class_count = NULL;
static fn_image_get_class          g_image_get_class = NULL;
static fn_method_get_return_type   g_method_ret = NULL;
static fn_class_get_type           g_class_get_type = NULL;
static fn_type_get_object          g_type_get_object = NULL;

static void* g_unity_base = NULL;
static NSString* g_doc = nil;
static NSString* g_log = nil;
static long long g_ui_count = 999;
static NSString* g_lastErr = nil;      /* 最近一次刷取失败的原因，给弹窗用 */
static NSString* g_lastNote = nil;     /* 成功但需要额外说明的话，给弹窗用 */

/* 是否让游戏把「这次加货币」上报给服务端。
   YES = isServ 传 true，服务端加一次账（重进不回滚、不会变负数）；
   NO  = 只改本地内存，界面立刻可见，但服务端账本没动，
         一旦在游戏里消耗，消耗请求会照常上报服务端扣钱，
         服务端从原本的余额往下减，就会出现「负数」。
   所以默认必须是 YES。 */
static BOOL g_servMode = YES;

/* 前置声明：诊断函数定义在中间，会先用到这两个 */
static void ParamTypeName(MethodInfo* m, uint32_t idx, char* out, size_t outLen);
static BOOL MethodIsStatic(MethodInfo* m);
static MethodInfo* FindNamedMethod(Il2CppClass* k, const char* name, uint32_t wantArgc);
static Il2CppObject* GMFindUnityObject(Il2CppClass* target);
static Il2CppObject* GMDeepFieldSearch(Il2CppClass* target, int maxDepth);

static void GMLog(NSString* fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString* s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[GMInject] %@", s);
    if (!g_log) return;
    NSFileHandle* fh = [NSFileHandle fileHandleForWritingAtPath:g_log];
    if (!fh) {
        [[NSString stringWithFormat:@"[GMInject] %@\n", s]
            writeToFile:g_log atomically:NO encoding:NSUTF8StringEncoding error:nil];
    } else {
        [fh seekToEndOfFile];
        [fh writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
}

/* ---------------- 等 UnityFramework 加载完成 ---------------- */
static void* FindUnityFramework(void) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char* p = _dyld_get_image_name(i);
        if (p && strstr(p, "UnityFramework")) {
            void* h = (void*)_dyld_get_image_header(i);
            GMLog(@"UnityFramework @ %p  slide=0x%lx", h, (long)_dyld_get_image_vmaddr_slide(i));
            return h;
        }
    }
    return NULL;
}

static BOOL BindIl2Cpp(void) {
    g_domain_get      = (fn_domain_get)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    g_get_assemblies  = (fn_domain_get_assemblies)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
    g_get_image       = (fn_assembly_get_image)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
    g_class_from_name = (fn_class_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
    g_get_method      = (fn_class_get_method_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_method_from_name");
    g_invoke          = (fn_runtime_invoke)dlsym(RTLD_DEFAULT, "il2cpp_runtime_invoke");
    g_string_new      = (fn_string_new)dlsym(RTLD_DEFAULT, "il2cpp_string_new");
    g_get_field       = (fn_class_get_field_from_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_field_from_name");
    g_static_get      = (fn_field_static_get_value)dlsym(RTLD_DEFAULT, "il2cpp_field_static_get_value");
    g_param_count     = (fn_method_get_param_count)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param_count");
    g_class_get_methods = (fn_class_get_methods)dlsym(RTLD_DEFAULT, "il2cpp_class_get_methods");
    g_method_get_name   = (fn_method_get_name)dlsym(RTLD_DEFAULT, "il2cpp_method_get_name");
    g_get_param         = (fn_method_get_param)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param");
    g_param_name        = (fn_method_get_param_name)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param_name");
    g_type_name         = (fn_type_get_name)dlsym(RTLD_DEFAULT, "il2cpp_type_get_name");
    g_class_from_type   = (fn_class_from_type)dlsym(RTLD_DEFAULT, "il2cpp_class_from_type");
    g_is_valuetype      = (fn_class_is_valuetype)dlsym(RTLD_DEFAULT, "il2cpp_class_is_valuetype");
    g_instance_size     = (fn_class_instance_size)dlsym(RTLD_DEFAULT, "il2cpp_class_instance_size");
    g_field_get         = (fn_field_get_value)dlsym(RTLD_DEFAULT, "il2cpp_field_get_value");
    g_class_get_fields  = (fn_class_get_fields)dlsym(RTLD_DEFAULT, "il2cpp_class_get_fields");
    g_field_type        = (fn_field_get_type)dlsym(RTLD_DEFAULT, "il2cpp_field_get_type");
    g_unbox             = (fn_object_unbox)dlsym(RTLD_DEFAULT, "il2cpp_object_unbox");
    g_method_flags      = (fn_method_get_flags)dlsym(RTLD_DEFAULT, "il2cpp_method_get_flags");
    g_thread_attach     = (fn_thread_attach)dlsym(RTLD_DEFAULT, "il2cpp_thread_attach");
    g_image_name        = (fn_image_get_name)dlsym(RTLD_DEFAULT, "il2cpp_image_get_name");
    g_class_name        = (fn_class_get_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_name");
    g_object_class      = (fn_object_get_class)dlsym(RTLD_DEFAULT, "il2cpp_object_get_class");
    g_field_flags       = (fn_field_get_flags)dlsym(RTLD_DEFAULT, "il2cpp_field_get_flags");
    g_field_name        = (fn_field_get_name)dlsym(RTLD_DEFAULT, "il2cpp_field_get_name");
    g_image_class_count = (fn_image_get_class_count)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class_count");
    g_image_get_class   = (fn_image_get_class)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class");
    g_method_ret        = (fn_method_get_return_type)dlsym(RTLD_DEFAULT, "il2cpp_method_get_return_type");
    g_class_get_type    = (fn_class_get_type)dlsym(RTLD_DEFAULT, "il2cpp_class_get_type");
    g_type_get_object   = (fn_type_get_object)dlsym(RTLD_DEFAULT, "il2cpp_type_get_object");
    BOOL ok = g_domain_get && g_get_assemblies && g_get_image &&
              g_class_from_name && g_get_method && g_invoke;
    GMLog(@"il2cpp_* 绑定: %@  (domain_get=%p invoke=%p string_new=%p)",
          ok ? @"OK" : @"不可用，转 RVA 模式", g_domain_get, g_invoke, g_string_new);
    return ok;
}

/* 遍历所有 image 找同名类。支持两种写法：
     "BackendManager"                               → 全局命名空间
     "Mida.TruckStar.Freight.Data.CNPlayerDataManager" → 自动拆出命名空间
   Assembly-CSharp 优先：同名类在别的程序集里也存在时，拿错那个必崩。 */
static Il2CppClass* FindClass(const char* clsName) {
    if (!g_get_assemblies || !g_domain_get || !clsName) return NULL;
    Il2CppDomain* dom = g_domain_get();
    if (!dom) return NULL;

    char nsBuf[192];
    const char* ns = "";
    const char* name = clsName;
    const char* dot = strrchr(clsName, '.');
    if (dot) {
        size_t n = (size_t)(dot - clsName);
        if (n > 0 && n < sizeof(nsBuf)) {
            memcpy(nsBuf, clsName, n);
            nsBuf[n] = '\0';
            ns = nsBuf;
            name = dot + 1;
        }
    }

    size_t cnt = 0;
    const Il2CppAssembly** asms = g_get_assemblies(dom, &cnt);
    Il2CppClass* fallback = NULL;
    for (size_t i = 0; i < cnt; i++) {
        Il2CppImage* img = g_get_image(asms[i]);
        if (!img) continue;
        Il2CppClass* k = g_class_from_name(img, ns, name);
        if (!k && dot) k = g_class_from_name(img, "", clsName);
        if (!k) continue;
        const char* in = g_image_name ? g_image_name(img) : NULL;
        if (in && strstr(in, "Assembly-CSharp")) return k;
        if (!fallback) fallback = k;
    }
    if (!fallback) GMLog(@"未找到类 %s（%zu 个 assembly）", clsName, cnt);
    return fallback;
}

/* 基础路径：get_Instance 之类无参 getter，或静态字段 */
static Il2CppObject* FindInstanceBasic(Il2CppClass* k) {
    if (!k) return NULL;
    if (g_get_method && g_invoke) {
        const char* getters[] = {"get_Instance", "get_instance", "GetInstance", "getInstance", NULL};
        for (int i = 0; getters[i]; i++) {
            MethodInfo* m = g_get_method(k, getters[i], 0);
            if (!m) continue;
            Il2CppObject* exc = NULL;
            Il2CppObject* inst = g_invoke(m, NULL, NULL, &exc);
            if (!exc && inst) {
                GMLog(@"单例 %s.%s() -> %p", g_class_name ? g_class_name(k) : "?", getters[i], inst);
                return inst;
            }
        }
    }
    if (g_get_field && g_static_get) {
        const char* fields[] = {"Instance", "instance", "_instance", "s_Instance", "m_Instance", NULL};
        for (int i = 0; fields[i]; i++) {
            Il2CppField* f = g_get_field(k, fields[i]);
            if (!f) continue;
            void* v = NULL;
            g_static_get(f, &v);
            if (v) { GMLog(@"静态字段 %s -> %p", fields[i], v); return (Il2CppObject*)v; }
        }
    }
    return NULL;
}

/* 兜底：在 BackendManager / GameManager 这类宿主对象上，按字段类型找出目标管理器实例。
   很多游戏的 XxxManager 不是单例，而是挂在 BackendManager.Instance 的字段上。 */
static Il2CppObject* FindInstanceViaHost(Il2CppClass* target) {
    if (!target || !g_class_from_type || !g_field_type || !g_field_get || !g_class_get_fields) return NULL;
    static const char* hosts[] = {"BackendManager", "GameManager", "ActivityDatabaseSystem",
                                  "BackendDatabase", "BackendGameCharacterDataManager", NULL};
    static Il2CppClass* hostCache[8] = {NULL};
    static Il2CppObject* hostInst[8] = {NULL};
    for (int h = 0; hosts[h] && h < 8; h++) {
        if (!hostCache[h]) hostCache[h] = FindClass(hosts[h]);
        Il2CppClass* hk = hostCache[h];
        if (!hk || hk == target) continue;
        /* 宿主自己也可能没有 get_Instance（BackendManager 就是 MonoBehaviour），
           这时从场景里按类型抓一个 */
        Il2CppObject* ho = hostInst[h];
        if (!ho) {
            ho = FindInstanceBasic(hk);
            if (!ho) ho = GMFindUnityObject(hk);
            hostInst[h] = ho;
        }
        if (!ho) continue;
        void* iter = NULL;
        Il2CppField* f = NULL;
        int n = 0;
        while ((f = g_class_get_fields(hk, &iter)) && n < 400) {
            n++;
            const void* ft = g_field_type(f);
            Il2CppClass* fk = ft ? g_class_from_type(ft) : NULL;
            if (!fk || fk != target) continue;
            void* val = NULL;
            g_field_get(ho, f, &val);
            if (val) {
                GMLog(@"从 %s 的字段拿到实例 %p", hosts[h], val);
                return (Il2CppObject*)val;
            }
        }
    }
    return NULL;
}

static Il2CppObject* FindInstance(Il2CppClass* k) {
    Il2CppObject* o = FindInstanceBasic(k);
    if (o) return o;
    o = FindInstanceViaHost(k);
    if (o) return o;
    return GMDeepFieldSearch(k, 2);       /* GameManager → BackendManager → db 这种两跳 */
}

/* 最后一条路：遍历全部 image 的全部类，找「静态字段的类型正好是目标类」。
   有些管理器（BackendDatabase 就是）没有 get_Instance，实例挂在别的类的静态字段里，
   上面两条常规路都摸不到。这里只做静态字段，成本一次性、可接受。 */
static Il2CppObject* GMScanStaticFieldInstance(Il2CppClass* target) {
    if (!target || !g_domain_get || !g_get_assemblies || !g_get_image ||
        !g_image_class_count || !g_image_get_class || !g_class_get_fields) {
        return NULL;
    }
    /* 扫一次要遍历两万多个类，失败过的目标不要重复扫 */
    static Il2CppClass* tried[4] = {NULL};
    static int triedN = 0;
    for (int i = 0; i < triedN; i++) {
        if (tried[i] == target) return NULL;
    }
    if (triedN < 4) tried[triedN++] = target;
    Il2CppDomain* dom = g_domain_get();
    if (!dom) return NULL;

    size_t acnt = 0;
    const Il2CppAssembly** asms = g_get_assemblies(dom, &acnt);
    int scanned = 0;
    for (size_t i = 0; i < acnt; i++) {
        Il2CppImage* img = g_get_image(asms[i]);
        if (!img) continue;
        size_t cc = g_image_class_count(img);
        for (size_t c = 0; c < cc; c++) {
            Il2CppClass* k = g_image_get_class(img, c);
            if (!k || k == target) continue;
            scanned++;
            void* iter = NULL;
            Il2CppField* f = NULL;
            int n = 0;
            while ((f = g_class_get_fields(k, &iter)) && n++ < 400) {
                uint32_t flags = g_field_flags ? g_field_flags(f) : 0;
                if ((flags & 0x0010u) == 0) continue;          /* 只要 static 字段 */
                const void* ft = g_field_type ? g_field_type(f) : NULL;
                Il2CppClass* fk = ft ? g_class_from_type(ft) : NULL;
                if (!fk || fk != target) continue;
                void* val = NULL;
                g_static_get(f, &val);
                if (!val) continue;
                GMLog(@"静态字段 %s.%s 里找到了目标实例 %p",
                      g_class_name ? g_class_name(k) : "?",
                      g_field_name ? g_field_name(f) : "?", val);
                return (Il2CppObject*)val;
            }
        }
    }
    GMLog(@"全类扫描结束：遍历 %d 个类，静态字段里没有 %p 的实例",
          scanned, (void*)target);
    return NULL;
}

/* 诊断用：把类里所有方法连同返回类型、参数类型打出来 */
static void GMDumpMethods(const char* clsName) {
    Il2CppClass* k = FindClass(clsName);
    if (!k) { GMLog(@"方法表：类 %s 不存在", clsName); return; }
    if (!g_class_get_methods || !g_method_get_name) return;
    NSMutableString* s = [NSMutableString stringWithFormat:@"%s 方法表（返回类型 名字/参数）：\n", clsName];
    void* iter = NULL;
    MethodInfo* m = NULL;
    int n = 0;
    while ((m = g_class_get_methods(k, &iter)) && n++ < 300) {
        const char* nm = g_method_get_name(m);
        const void* rt = g_method_ret ? g_method_ret(m) : NULL;
        char* rn = (rt && g_type_name) ? g_type_name(rt) : NULL;
        uint32_t argc = g_param_count ? g_param_count(m) : 0;
        [s appendFormat:@"  %s%s %s(", MethodIsStatic(m) ? "static " : "", rn ? rn : "?", nm ? nm : "?"];
        for (uint32_t i = 0; i < argc; i++) {
            char tn[160];
            ParamTypeName(m, i, tn, sizeof(tn));
            [s appendFormat:@"%s%s", i ? ", " : "", tn[0] ? tn : "?"];
        }
        [s appendString:@")\n"];
    }
    GMLog(@"%@", s);
}

/* 诊断用：把类里所有字段连同类型、是否 static 打出来 */
static void GMDumpFields(const char* clsName) {
    Il2CppClass* k = FindClass(clsName);
    if (!k) { GMLog(@"字段表：类 %s 不存在", clsName); return; }
    if (!g_class_get_fields) return;
    NSMutableString* s = [NSMutableString stringWithFormat:@"%s 字段表：\n", clsName];
    void* iter = NULL;
    Il2CppField* f = NULL;
    int n = 0;
    while ((f = g_class_get_fields(k, &iter)) && n++ < 200) {
        uint32_t flags = g_field_flags ? g_field_flags(f) : 0;
        const void* ft = g_field_type ? g_field_type(f) : NULL;
        char* tn = (ft && g_type_name) ? g_type_name(ft) : NULL;
        [s appendFormat:@"  %s%s %s\n", (flags & 0x0010u) ? "static " : "",
            tn ? tn : "?", g_field_name ? g_field_name(f) : "?"];
    }
    GMLog(@"%@", s);
}

/* 探测模式：把类里的方法名写日志，方便确认真实签名 */
static void ProbeClass(const char* clsName) {
    Il2CppClass* k = FindClass(clsName);
    if (!k || !g_class_get_methods || !g_method_get_name) return;
    void* iter = NULL;
    MethodInfo* m = NULL;
    NSMutableString* s = [NSMutableString stringWithFormat:@"类 %s 方法表:\n", clsName];
    int n = 0;
    while ((m = g_class_get_methods(k, &iter)) && n < 400) {
        const char* nm = g_method_get_name(m);
        uint32_t pc = g_param_count ? g_param_count(m) : 0;
        [s appendFormat:@"  %-46s argc=%u\n", nm ? nm : "?", pc];
        n++;
    }
    GMLog(@"%@", s);
}

/* 同一个类的方法表只 dump 一次，避免每次点道具都把 400 行日志重写一遍 */
static void ProbeClassOnce(const char* clsName) {
    static char done[8][64];
    static int n = 0;
    if (!clsName) return;
    for (int i = 0; i < n; i++) {
        if (strcmp(done[i], clsName) == 0) return;
    }
    if (n < 8) {
        strncpy(done[n], clsName, sizeof(done[n]) - 1);
        done[n][sizeof(done[n]) - 1] = '\0';
        n++;
    }
    ProbeClass(clsName);
}

/* ---------------- 参数构造：按托管方法真实签名装箱 ----------------
   il2cpp_runtime_invoke 的 params[] 规则：
     · 引用类型（string / class）—— 直接放托管对象指针
     · 值类型（int / long / bool / float / enum / 结构体）—— 放“指向该值的内存”的指针
   猜错类型或个数就是硬崩（不是托管异常，@try 也接不住），所以这里一律按签名来。 */
static void ParamTypeName(MethodInfo* m, uint32_t idx, char* out, size_t outLen) {
    if (!out || outLen == 0) return;
    out[0] = '\0';
    if (!m || !g_get_param) return;
    const void* t = g_get_param(m, idx);
    if (!t || !g_type_name) return;
    char* n = g_type_name(t);
    if (!n) return;
    strncpy(out, n, outLen - 1);
    out[outLen - 1] = '\0';
}

static BOOL MethodIsStatic(MethodInfo* m) {
    if (!m || !g_method_flags) return NO;
    uint32_t iflags = 0;
    uint32_t f = g_method_flags(m, &iflags);
    return (f & 0x0010u) != 0;      /* MethodAttributes.Static */
}

static BOOL BuildArgsTyped(MethodInfo* m, NSArray* values, void** out,
                           id __strong *keep, uint32_t argc, int max) {
    memset(out, 0, sizeof(void*) * (size_t)max);
    if ((int)argc > max) {
        GMLog(@"参数个数 %u 超过上限 %d，放弃", argc, max);
        return NO;
    }
    for (uint32_t i = 0; i < argc && (int)i < max; i++) {
        char tn[160];
        ParamTypeName(m, i, tn, sizeof(tn));
        id v = (i < values.count) ? values[i] : nil;

        if (strstr(tn, "String")) {
            if (!g_string_new) { GMLog(@"缺少 il2cpp_string_new"); return NO; }
            keep[i] = [v isKindOfClass:[NSString class]] ? v
                                                         : [NSString stringWithFormat:@"%@", v ?: @""];
            out[i] = g_string_new([keep[i] UTF8String]);
            continue;
        }
        if (strstr(tn, "Boolean")) {
            int32_t* p = (int32_t*)calloc(1, sizeof(int32_t));
            *p = [v boolValue] ? 1 : 0;
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "Double")) {
            double* p = (double*)calloc(1, sizeof(double));
            *p = [v doubleValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "Single")) {
            float* p = (float*)calloc(1, sizeof(float));
            *p = [v floatValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "64") || strstr(tn, "Ptr")) {          /* Int64/UInt64/IntPtr */
            int64_t* p = (int64_t*)calloc(1, sizeof(int64_t));
            *p = [v longLongValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "16") || strstr(tn, "Char")) {         /* Int16/UInt16/Char */
            int16_t* p = (int16_t*)calloc(1, sizeof(int16_t));
            *p = (int16_t)[v longLongValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "Byte")) {                             /* Byte/SByte */
            int8_t* p = (int8_t*)calloc(1, sizeof(int8_t));
            *p = (int8_t)[v longLongValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        if (strstr(tn, "Int") || strstr(tn, "Enum")) {        /* Int32/UInt32 */
            int32_t* p = (int32_t*)calloc(1, sizeof(int32_t));
            *p = (int32_t)[v longLongValue];
            out[i] = p; keep[i] = @"#heap"; continue;
        }
        /* 自定义枚举 / 结构体：问 IL2CPP 要真实大小，按值写入（枚举通常 4 字节） */
        if (g_get_param && g_class_from_type && g_is_valuetype && g_instance_size) {
            const void* t = g_get_param(m, i);
            Il2CppClass* vk = t ? g_class_from_type(t) : NULL;
            if (vk && g_is_valuetype(vk)) {
                int32_t sz = g_instance_size(vk);
                if (sz <= 0 || sz > 64) sz = 4;
                void* p = calloc(1, (size_t)sz);
                if (!p) return NO;
                long long vv = [v longLongValue];
                size_t cp = (size_t)sz < sizeof(vv) ? (size_t)sz : sizeof(vv);
                memcpy(p, &vv, cp);
                out[i] = p; keep[i] = @"#heap";
                GMLog(@"参数 %u「%s」是值类型，%d 字节，写入 %lld", i, tn[0] ? tn : "?", sz, vv);
                continue;
            }
        }
        /* 未知 / 自定义引用类型（对象、委托、结构体）：不猜。
           传 NULL 也可能在托管侧被解引用后崩在 UnityFramework 深处，所以直接放弃这次调用。 */
        GMLog(@"参数 %u 类型「%s」无法安全装箱，放弃调用（绝不塞野指针）", i, tn[0] ? tn : "读取失败");
        return NO;
    }
    return YES;
}

static void LogMethodSig(MethodInfo* m, const char* name) {
    if (!m) return;
    uint32_t c = g_param_count ? g_param_count(m) : 0;
    NSMutableString* s = [NSMutableString stringWithFormat:@"签名 %s%s(", MethodIsStatic(m) ? "static " : "", name];
    for (uint32_t i = 0; i < c; i++) {
        char tn[160];
        ParamTypeName(m, i, tn, sizeof(tn));
        const char* pn = g_param_name ? g_param_name(m, i) : NULL;
        [s appendFormat:@"%s%s%s%s", i ? ", " : "", tn[0] ? tn : "?", pn ? " " : "", pn ? pn : ""];
    }
    [s appendString:@")"];
    GMLog(@"%@", s);
}

/* 只把名字里带 Add 的方法连同完整签名打到日志，不发起任何托管调用 —— */
/* 这样即使调用会崩，签名也已经在崩溃前落盘，能直接照着改参数。 */
static void LogAddCandidates(const char* clsName) {
    Il2CppClass* k = FindClass(clsName);
    if (!k) {
        GMLog(@"探测 %s：类不存在", clsName);
        return;
    }
    Il2CppObject* inst = FindInstance(k);
    GMLog(@"探测 %s：实例=%p", clsName, inst);
    if (!g_class_get_methods || !g_method_get_name) return;
    void* iter = NULL;
    MethodInfo* m = NULL;
    int hit = 0;
    int total = 0;
    while ((m = g_class_get_methods(k, &iter)) && total < 500) {
        total++;
        const char* nm = g_method_get_name(m);
        if (nm && strstr(nm, "Add")) {
            LogMethodSig(m, nm);
            hit++;
        }
    }
    GMLog(@"探测 %s：方法总数 %d，Add* 命中 %d", clsName, total, hit);
}

/* 把类里名字含某个关键词的方法连同完整签名打出来（纯读元数据，不调用） */
static void LogMethodsLike(Il2CppClass* k, const char* needle) {
    if (!k || !needle || !g_class_get_methods || !g_method_get_name) return;
    void* iter = NULL;
    MethodInfo* m = NULL;
    int total = 0, hit = 0;
    while ((m = g_class_get_methods(k, &iter)) && total < 500) {
        total++;
        const char* nm = g_method_get_name(m);
        if (nm && strstr(nm, needle)) {
            LogMethodSig(m, nm);
            hit++;
        }
    }
    GMLog(@"方法总数 %d，含「%s」命中 %d", total, needle, hit);
}

static void FreeArgs(void** params, id __strong *keep, uint32_t argc, int max) {
    for (uint32_t i = 0; i < argc && (int)i < max; i++) {
        if (keep[i] && [keep[i] isEqual:@"#heap"]) free(params[i]);
    }
}

static void AttachIl2CppThread(void) {
    if (g_thread_attach && g_domain_get) g_thread_attach(g_domain_get());
}

/* 从场景里抓组件实例：UnityEngine.Object.FindObjectOfType(Type)。
   BackendManager / BackendGameCharacterDataManager 这类管理器是 MonoBehaviour，
   没有 get_Instance，只能按类型从场景里捞；
   而 BackendDatabase 的实例就存在 BackendManager 的 db 字段里。 */
static Il2CppObject* GMFindUnityObject(Il2CppClass* target) {
    static BOOL reported = NO;
    if (!target || !g_invoke || !g_class_get_type || !g_type_get_object) return NULL;
    Il2CppClass* uo = FindClass("UnityEngine.Object");
    if (!uo) {
        if (!reported) { reported = YES; GMLog(@"找不到 UnityEngine.Object 类"); }
        return NULL;
    }
    const void* t = g_class_get_type(target);
    if (!t) return NULL;
    Il2CppObject* typeObj = g_type_get_object(t);
    if (!typeObj) return NULL;

    static const char* names[] = {"FindObjectOfType", "FindObjectsOfType", NULL};
    for (int n = 0; names[n]; n++) {
        MethodInfo* m = FindNamedMethod(uo, names[n], 1);
        if (!m) continue;
        void* params[1] = {(void*)typeObj};
        AttachIl2CppThread();
        Il2CppObject* exc = NULL;
        Il2CppObject* r = g_invoke(m, NULL, params, &exc);
        if (exc || !r) continue;
        if (n == 1) {
            /* 返回的是数组：Il2CppArray 头 0x18 是长度，元素从 0x20 开始 */
            size_t len = *(size_t*)((uint8_t*)r + 0x18);
            if (len == 0) continue;
            r = *(Il2CppObject**)((uint8_t*)r + 0x20);
            if (!r) continue;
        }
        GMLog(@"场景对象 %s 通过 %s 拿到 %p",
              g_class_name ? g_class_name(target) : "?", names[n], r);
        return r;
    }
    if (!reported) {
        reported = YES;
        GMLog(@"场景里抓不到 %s（FindObjectOfType / FindObjectsOfType 都返回空）",
              g_class_name ? g_class_name(target) : "?");
    }
    return NULL;
}

/* 对象图里按字段类型做广度搜索：管理器常常是「A 持有 B、B 持有 C」这种两跳关系。
   只展开类名含 Manager / Database / Backend / System 的引用字段，
   避免把一堆不相干对象塞进队列（也降低遇到无效指针的概率）。 */
static Il2CppObject* GMDeepFieldSearch(Il2CppClass* target, int maxDepth) {
    if (!target || !g_class_get_fields || !g_field_type || !g_field_get || !g_object_class) return NULL;

    /* 找到过的实例缓存下来：对账会短时间内反复问同一个类，不能每次都扫一遍对象图 */
    static Il2CppClass* cachedKey[8] = {NULL};
    static Il2CppObject* cachedVal[8] = {NULL};
    static int cachedN = 0;
    for (int i = 0; i < cachedN; i++) {
        if (cachedKey[i] == target && cachedVal[i]) return cachedVal[i];
    }

    static const char* seeds[] = {"GameManager", "ActivityDatabaseSystem",
                                  "BackendGameCharacterDataManager",
                                  "CoreBackendManager", "BackendManager", NULL};

    NSMutableArray* objs = [NSMutableArray array];
    NSMutableArray* deps = [NSMutableArray array];
    NSMutableSet* seen = [NSMutableSet set];

    for (int i = 0; seeds[i]; i++) {
        Il2CppClass* sk = FindClass(seeds[i]);
        if (!sk) continue;
        Il2CppObject* o = FindInstanceBasic(sk);
        if (!o) o = GMFindUnityObject(sk);
        if (!o && (strcmp(seeds[i], "BackendManager") == 0 ||
                   strcmp(seeds[i], "CoreBackendManager") == 0)) {
            /* 这两个管理器可能被别的类的静态字段持有，全类扫一次 */
            o = GMScanStaticFieldInstance(sk);
        }
        if (!o) continue;
        NSString* key = [NSString stringWithFormat:@"%p", o];
        if ([seen containsObject:key]) continue;
        [seen addObject:key];
        [objs addObject:[NSValue valueWithPointer:o]];
        [deps addObject:@(0)];
    }
    GMLog(@"深度字段搜索：种子 %lu 个，目标 %s，最大深度 %d",
          (unsigned long)objs.count, g_class_name ? g_class_name(target) : "?", maxDepth);

    NSUInteger head = 0;
    int visited = 0;
    while (head < objs.count && visited < 300) {
        Il2CppObject* o = (Il2CppObject*)[objs[head] pointerValue];
        int d = [deps[head] intValue];
        head++;
        visited++;

        Il2CppClass* k = g_object_class(o);
        if (!k) continue;
        void* iter = NULL;
        Il2CppField* f = NULL;
        int n = 0;
        while ((f = g_class_get_fields(k, &iter)) && n++ < 200) {
            uint32_t flags = g_field_flags ? g_field_flags(f) : 0;
            if (flags & 0x0010u) continue;                    /* 静态字段不按实例读 */
            const void* ft = g_field_type(f);
            Il2CppClass* fk = ft ? g_class_from_type(ft) : NULL;
            if (!fk) continue;

            if (fk == target) {
                void* val = NULL;
                g_field_get(o, f, &val);
                if (val) {
                    GMLog(@"深度 %d：%s.%s 命中目标实例 %p", d,
                          g_class_name ? g_class_name(k) : "?",
                          g_field_name ? g_field_name(f) : "?", val);
                    if (cachedN < 8) {
                        cachedKey[cachedN] = target;
                        cachedVal[cachedN] = (Il2CppObject*)val;
                        cachedN++;
                    }
                    return (Il2CppObject*)val;
                }
                continue;
            }
            if (d >= maxDepth) continue;
            if (g_is_valuetype && g_is_valuetype(fk)) continue;
            const char* fkn = g_class_name ? g_class_name(fk) : NULL;
            if (!fkn) continue;
            if (!strstr(fkn, "Manager") && !strstr(fkn, "Database") &&
                !strstr(fkn, "Backend") && !strstr(fkn, "System")) continue;

            void* val = NULL;
            g_field_get(o, f, &val);
            if (!val) continue;
            NSString* key = [NSString stringWithFormat:@"%p", val];
            if ([seen containsObject:key]) continue;
            [seen addObject:key];
            [objs addObject:[NSValue valueWithPointer:val]];
            [deps addObject:@(d + 1)];
        }
    }
    GMLog(@"深度字段搜索结束：处理 %d 个对象，没有找到 %s 的实例",
          visited, g_class_name ? g_class_name(target) : "?");
    return NULL;
}

/* 同名方法里挑一个：精确参数个数优先，否则取参数最少的（重载常见，绝不瞎塞） */
static MethodInfo* FindNamedMethod(Il2CppClass* k, const char* name, uint32_t wantArgc) {
    if (!k || !name) return NULL;
    if (!g_class_get_methods || !g_method_get_name) {
        return g_get_method ? g_get_method(k, name, (int)wantArgc) : NULL;
    }
    void* iter = NULL;
    MethodInfo* m = NULL;
    MethodInfo* best = NULL;
    uint32_t bestArgc = 0xFFFFFFFFu;
    while ((m = g_class_get_methods(k, &iter))) {
        const char* nm = g_method_get_name(m);
        if (!nm || strcmp(nm, name) != 0) continue;
        uint32_t c = g_param_count ? g_param_count(m) : 0;
        if (wantArgc != 0xFFFFFFFFu && c == wantArgc) return m;
        if (c < bestArgc) { best = m; bestArgc = c; }
    }
    return best;
}

/* 把 act 里的 args/count 展开成与签名等长的值数组 */
static NSMutableArray* ArgumentValues(NSDictionary* act, uint32_t argc, long long defCount) {
    NSArray* args = act[@"args"] ?: @[];
    NSMutableArray* vals = [NSMutableArray arrayWithCapacity:(NSUInteger)argc];
    for (uint32_t i = 0; i < argc; i++) {
        id v = nil;
        if (i < args.count) {
            id a = [args objectAtIndex:i];
            if ([a isKindOfClass:[NSDictionary class]]) v = [(NSDictionary*)a objectForKey:@"v"];
            else v = a;
        }
        [vals addObject:(v ? v : @(defCount))];
    }
    return vals;
}

/* ---------------- 模式 A：反射调用 ---------------- */
static BOOL CallByReflection(NSDictionary* act) {
    NSString* cls  = act[@"class"] ?: @"BackendGameVirtualPurchaseManager";
    NSString* meth = act[@"method"];
    if (!meth) return NO;
    Il2CppClass* k = FindClass([cls UTF8String]);
    if (!k) return NO;

    uint32_t want = (uint32_t)[(NSArray*)(act[@"args"] ?: @[]) count];
    MethodInfo* m = FindNamedMethod(k, [meth UTF8String], want > 0 ? want : 0xFFFFFFFFu);
    if (!m) { GMLog(@"未找到方法 %@.%@", cls, meth); return NO; }
    LogMethodSig(m, [meth UTF8String]);

    uint32_t argc = g_param_count ? g_param_count(m) : want;
    BOOL isStatic = MethodIsStatic(m);
    Il2CppObject* inst = isStatic ? NULL : FindInstance(k);
    if (!isStatic && !inst) {
        GMLog(@"%@.%@ 是实例方法但拿不到实例，放弃调用（空 this 必崩）", cls, meth);
        return NO;
    }

    long long defCount = [act[@"count"] longLongValue] ?: 999999999LL;
    NSMutableArray* vals = ArgumentValues(act, argc, defCount);

    void* params[8] = {0};
    id keep[8] = {nil};
    if (!BuildArgsTyped(m, vals, params, keep, argc, 8)) return NO;

    AttachIl2CppThread();
    Il2CppObject* exc = NULL;
    Il2CppObject* ret = g_invoke(m, inst, params, &exc);
    GMLog(@"调用 %@.%@ argc=%u inst=%p ret=%p exc=%p", cls, meth, argc, inst, ret, exc);
    FreeArgs(params, keep, argc, 8);
    return exc == NULL;
}

/* ---------------- 模式 B：RVA 直调 ---------------- */
static BOOL CallByRVA(NSDictionary* act) {
    NSString* meth = act[@"method"];
    if (!meth || !g_unity_base) return NO;
    uint64_t rva = GMOffsetFor([meth UTF8String]);
    if (!rva) { GMLog(@"无 RVA: %@（跑 gen_gm_offsets.py 生成 gm_offsets.h）", meth); return NO; }
    void* fn = (void*)((uint8_t*)g_unity_base + rva);

    NSArray* args = act[@"args"] ?: @[];
    int64_t a0 = args.count > 0 ? [args[0][@"v"] longLongValue] : [act[@"count"] longLongValue];
    int64_t a1 = args.count > 1 ? [args[1][@"v"] longLongValue] : 0;
    if (!a0) a0 = 999999999;

    typedef void (*fn_v_p_ll)(void*, int64_t, int64_t);
    typedef void (*fn_v_ll)(int64_t, int64_t);
    @try {
        if ([act[@"static"] boolValue]) {
            ((fn_v_ll)fn)(a0, a1);
        } else {
            ((fn_v_p_ll)fn)(NULL, a0, a1);
        }
        GMLog(@"RVA 调用 %@ @ %p (0x%llx) 数量=%lld", meth, fn, rva, a0);
        return YES;
    } @catch (NSException* e) {
        GMLog(@"RVA 调用异常: %@", e.reason);
        return NO;
    }
}

/* ---------------- 配置驱动 ---------------- */
static NSDictionary* LoadConfig(void) {
    NSString* p = [g_doc stringByAppendingPathComponent:@"GMConfig.json"];
    NSData* d = [NSData dataWithContentsOfFile:p];
    NSString* from = @"Documents";
    if (!d) {
        NSString* bp = [[NSBundle mainBundle] pathForResource:@"GMConfig" ofType:@"json"];
        if (bp) { d = [NSData dataWithContentsOfFile:bp]; from = @"app bundle"; }
    }
    if (d) GMLog(@"读取配置：%@", from);
    if (!d) {
        GMLog(@"未找到 GMConfig.json，写入默认关闭模板（悬浮窗照常可用）");
        NSDictionary* tpl = @{@"enabled": @NO, @"delay": @12, @"probe": @NO,
            @"serv": @YES, @"actions": @[]};
        NSData* j = [NSJSONSerialization dataWithJSONObject:tpl options:NSJSONWritingPrettyPrinted error:nil];
        [j writeToFile:p atomically:YES];
        return tpl;
    }
    NSError* e = nil;
    NSDictionary* c = [NSJSONSerialization JSONObjectWithData:d options:0 error:&e];
    if (!c) { GMLog(@"配置解析失败: %@", e.localizedDescription); return nil; }
    return c;
}

static void* Worker(void* unused) {
    @autoreleasepool {
        NSDictionary* cfg = LoadConfig();
        if (!cfg || ![cfg[@"enabled"] boolValue]) {
            GMLog(@"配置未启用，跳过自动执行（可用悬浮窗手动刷）");
            return NULL;
        }
        if (cfg[@"serv"] != nil) {
            g_servMode = [cfg[@"serv"] boolValue];
            GMLog(@"配置里的落账模式：%@", g_servMode ? @"服务端" : @"仅本地");
        }
        double delay = [cfg[@"delay"] doubleValue] ?: 12.0;
        GMLog(@"等待 %.1f 秒让 Unity 初始化…", delay);
        sleep((unsigned)delay);

        for (int i = 0; i < 60 && !g_unity_base; i++) {
            g_unity_base = FindUnityFramework();
            if (!g_unity_base) usleep(500000);
        }
        if (!g_unity_base) { GMLog(@"UnityFramework 始终未加载，退出"); return NULL; }

        BOOL reflect = BindIl2Cpp();
        if ([cfg[@"probe"] boolValue] && reflect) {
            ProbeClassOnce("BackendGameVirtualPurchaseManager");
            ProbeClass("BackendManager");
        }

        long long interval = [cfg[@"interval"] longLongValue];
        long long loops = [cfg[@"loop"] longLongValue] ?: 1;
        for (long long n = 0; n < loops; n++) {
            for (NSDictionary* act in (NSArray*)cfg[@"actions"]) {
                @autoreleasepool {
                    BOOL ok = reflect ? CallByReflection(act) : CallByRVA(act);
                    GMLog(@"[%lld] %@ -> %@", n, act[@"method"], ok ? @"OK" : @"失败");
                }
            }
            if (interval > 0 && n + 1 < loops) sleep((unsigned)interval);
        }
        GMLog(@"完成");
    }
    return NULL;
}

/* ---------------- 代码 → GM 方法分派 ----------------
   面板里的 code 分三类：
     1) 纯数字（00001…90036）= 物品表 id，走 AddItem(int id, int num, string vpEvent)
     2) 资源名（BlueDiamond / Coin / GoldKey / CarWash0 …）= 各有专用静态方法
     3) 成就/活动代码（Achieve_* / ThemeCoin_*）= 没有任何本地方法能吃，只能走服务端，直接拒绝
   outArg0 = 给「第一个整型参数」的值（AddItem 的 id，或 CarWash 的 index）。 */
static NSString* GMMethodForCode(NSString* code, long long* outArg0) {
    if (outArg0) *outArg0 = 0;
    NSString* c = code ?: @"";
    if (c.length == 0) return nil;

    NSCharacterSet* nonDigit = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if ([c rangeOfCharacterFromSet:nonDigit].location == NSNotFound) {
        if (outArg0) *outArg0 = [c longLongValue];
        return @"AddItem";
    }

    NSString* up = [c uppercaseString];
    if ([up isEqualToString:@"BLUEDIAMOND"]) return @"AddBlueDiamonds";
    if ([up isEqualToString:@"COIN"] || [up isEqualToString:@"GOLD"]) return @"AddCoin";
    if ([up isEqualToString:@"GOLDKEY"]) return @"AddGoldKey";
    if ([up isEqualToString:@"SILVERKEY"]) return @"AddSilverKey";
    if ([up isEqualToString:@"BLINDBOX"]) return @"AddBlindBox";
    if ([up isEqualToString:@"EXP"] || [up isEqualToString:@"XP"]) return @"AddXp";
    if ([up isEqualToString:@"SUIPIAN"]) return @"AddSuipian";

    const char* idxPrefix[]  = {"CARWASH", "CHARGER", "EXPCARD", NULL};
    const char* idxMethod[]  = {"AddCarWash", "AddCharger", "AddExpCard", NULL};
    for (int i = 0; idxPrefix[i]; i++) {
        NSString* p = [NSString stringWithUTF8String:idxPrefix[i]];
        if (p && [up hasPrefix:p] && up.length == p.length + 1) {
            unichar last = [up characterAtIndex:up.length - 1];
            if (last >= '0' && last <= '9') {
                if (outArg0) *outArg0 = (long long)(last - '0');
                return [NSString stringWithUTF8String:idxMethod[i]];
            }
        }
    }
    return nil;
}

/* 第 i 个整型参数该填什么：AddItem/Suipian 首位是 id，CarWash/Charger/ExpCard 首位是 index，其余首位就是数量 */
static long long GMIntArgFor(NSString* meth, uint32_t i, long long arg0, long long count) {
    BOOL idFirst = [meth isEqualToString:@"AddItem"] || [meth isEqualToString:@"AddSuipian"];
    BOOL indexFirst = [meth isEqualToString:@"AddCarWash"] ||
                      [meth isEqualToString:@"AddCharger"] ||
                      [meth isEqualToString:@"AddExpCard"];
    if ((idFirst || indexFirst) && i == 0) return arg0;
    return count;
}

/* ---------------- 货币余额对账 ----------------
   IL2CPP 里属性是 get_ 开头的实例/静态方法，返回 boxed Int32。
   读不到就返回 LLONG_MIN（不抛异常、不猜指针）。 */
static long long GMReadIntProp(NSString* prop) {
    if (!prop || !g_invoke || !g_method_flags) return LLONG_MIN;
    static const char* hosts[] = {"BackendDatabase", "BackendManager", NULL};
    for (int h = 0; hosts[h]; h++) {
        Il2CppClass* k = FindClass(hosts[h]);
        if (!k) continue;
        MethodInfo* m = FindNamedMethod(k, [prop UTF8String], 0);
        if (!m) continue;
        BOOL isStatic = MethodIsStatic(m);
        Il2CppObject* inst = isStatic ? NULL : FindInstance(k);
        if (!isStatic && !inst) continue;
        AttachIl2CppThread();
        Il2CppObject* exc = NULL;
        Il2CppObject* r = g_invoke(m, inst, NULL, &exc);
        if (exc || !r) continue;
        if (g_unbox) return (long long)*(int32_t*)g_unbox(r);
        return (long long)*(int32_t*)((uint8_t*)r + 0x10);   /* 兜底：Il2CppObject 头 16 字节 */
    }
    return LLONG_MIN;
}

/* 把几个可能的货币字段打成一个可比较的字符串：调用前后对比就知道本地到底动没动。
   本作的货币不在 BackendDatabase / BackendManager 的 get_ 属性上（实测两个类都没有），
   所以经常取不到；取不到就返回 nil，调用处不再打印对账行，避免误导。 */
static NSString* GMSnapshotCurrencies(void) {
    /* 一次取不到就永久放弃对账：本作货币确实不在这两个类的 get_ 属性上，
       每次刷取都重试会白跑十几次类查找 + 对象图搜索。 */
    static BOOL unusable = NO;
    if (unusable) return nil;

    NSString* props[] = {@"get_HardCurrency", @"get_SoftCurrency",
                         @"get_Gold", @"get_Coin", @"get_Money", nil};
    NSMutableString* s = [NSMutableString string];
    for (int i = 0; props[i]; i++) {
        long long v = GMReadIntProp(props[i]);
        if (v == LLONG_MIN) continue;
        [s appendFormat:@"%@=%lld ", [props[i] substringFromIndex:4], v];
    }
    if (s.length == 0) {
        unusable = YES;
        GMLog(@"货币不在 BackendDatabase/BackendManager 的 get_ 属性上，后续不再做余额对账");
        return nil;
    }
    return s;
}

/* ---------------- 车辆：AddItem 刷不了，必须走购车/解锁 ----------------
   AddItem(70017, 999, "") 只是往物品栏塞一条「卡车物品」：车库不认、服务端更不认，
   重登时本地列表里有台服务器不知道的车，数据对不上就卡在登录 80%（实测 70017 马赫至高点）。
   车辆只能走购买/解锁接口，让服务端真的记一台车。 */
static BOOL GMIsTruckCode(long long code) {
    int c = (int)code;
    for (int i = 0; i < GM_CAR_ID_COUNT; i++) {
        if (GM_CAR_IDS[i] == c) return YES;
    }
    return NO;
}

static NSString* GMCarNameFor(long long code) {
    int c = (int)code;
    for (int i = 0; i < GM_CAR_ID_COUNT; i++) {
        if (GM_CAR_IDS[i] == c) return [NSString stringWithUTF8String:GM_CAR_NAMES[i]];
    }
    return nil;
}

/* 依次试 BuyCar / UnlockCar / SetCarUnlock，参数按运行时签名填：
     · 第一个 String → 车辆代码原文（"70017" / "00001"，前导零不能丢）
     · 整型          → 0（BuyCar 的 price 传 0，等于不让客户端多扣钱）
     · bool          → true
   注意：实测签名是 BuyCar(System.String carID, System.Int32 price)，
   以前把 carID 填空串、把 id 塞进 price，服务端会写进一台「空 id 的车」，
   重登直接卡在登录 80%。 */
__attribute__((unused))
static BOOL GMCallBuyCar(NSString* carCode, long long carId) {
    static const char* classes[] = {"BackendGameVirtualPurchaseManager",
                                    "BackendDatabase", "BackendManager", NULL};
    static const char* names[] = {"BuyCar", "UnlockCar", "SetCarUnlock", NULL};

    Il2CppClass* k = NULL;
    MethodInfo* m = NULL;
    const char* hitClass = NULL;
    const char* hitName = NULL;
    for (int c = 0; classes[c] && !m; c++) {
        k = FindClass(classes[c]);
        if (!k) continue;
        for (int n = 0; names[n] && !m; n++) {
            m = FindNamedMethod(k, names[n], 0xFFFFFFFFu);
            if (m) { hitClass = classes[c]; hitName = names[n]; }
        }
    }
    if (!m) {
        GMLog(@"三个类里都没有 BuyCar / UnlockCar / SetCarUnlock，车辆没法刷");
        for (int c = 0; classes[c]; c++) {
            Il2CppClass* kk = FindClass(classes[c]);
            if (!kk) continue;
            GMLog(@"候选（%s）：", classes[c]);
            LogMethodsLike(kk, "Car");
        }
        g_lastErr = @"游戏里没有购车接口，车辆刷不了；日志已列出所有含 Car 的方法";
        return NO;
    }

    GMLog(@"车辆接口：%s.%s", hitClass ? hitClass : "?", hitName ? hitName : "?");
    LogMethodSig(m, hitName ? hitName : "?");

    uint32_t argc = g_param_count ? g_param_count(m) : 0;
    if (argc == 0 || argc > 8) {
        g_lastErr = @"购车接口参数个数异常";
        return NO;
    }
    BOOL isStatic = MethodIsStatic(m);
    Il2CppObject* inst = isStatic ? NULL : FindInstance(k);
    if (!isStatic && !inst) {
        g_lastErr = @"购车接口是实例方法，但拿不到实例对象";
        return NO;
    }

    NSString* codeStr = carCode.length ? carCode : [NSString stringWithFormat:@"%lld", carId];
    NSMutableArray* vals = [NSMutableArray arrayWithCapacity:argc];
    BOOL usedCode = NO;
    for (uint32_t i = 0; i < argc; i++) {
        char tn[160];
        ParamTypeName(m, i, tn, sizeof(tn));
        if (strstr(tn, "String")) {
            /* 第一个字符串就是车辆代码，原样给（"00001" 不能变成 "1"） */
            [vals addObject:(usedCode ? @"" : codeStr)];
            usedCode = YES;
        } else if (strstr(tn, "Boolean")) {
            [vals addObject:@YES];
        } else if (strstr(tn, "Int") || strstr(tn, "Enum")) {
            [vals addObject:@(0)];      /* price 等一律 0 */
        } else {
            GMLog(@"购车接口参数 %u 类型「%s」无法安全填值，放弃调用", i, tn[0] ? tn : "?");
            g_lastErr = @"购车接口的参数类型不认识，已放弃（不会崩）";
            return NO;
        }
    }
    GMLog(@"购车参数：%@", [vals componentsJoinedByString:@", "]);

    void* params[8] = {0};
    id keep[8] = {nil};
    if (!BuildArgsTyped(m, vals, params, keep, argc, 8)) {
        g_lastErr = @"购车接口参数无法安全装箱";
        return NO;
    }

    AttachIl2CppThread();
    Il2CppObject* exc = NULL;
    Il2CppObject* ret = g_invoke(m, inst, params, &exc);
    FreeArgs(params, keep, argc, 8);
    GMLog(@"购车调用 carId=%lld argc=%u ret=%p exc=%p", carId, argc, ret, exc);
    if (exc) {
        g_lastErr = @"购车接口报错（服务端可能拒绝这台车，或余额不够）";
        return NO;
    }
    g_lastNote = [NSString stringWithFormat:@"车辆 id %lld 已通过 %s 处理。\n重进游戏看车库，若车没出现说明只做了解锁标记、没上报服务端。",
                  carId, hitName ? hitName : "?"];
    return YES;
}

/* 只在本地打「已解锁」标记，不发任何请求：
   不会把服务端角色数据写坏，代价是重登后大概率失效。
   签名实测：BackendDatabase.SetCarUnlock(System.String id, System.Boolean value)。 */
static BOOL GMCallLocalCarUnlock(NSString* carCode) {
    g_lastErr = nil;
    g_lastNote = nil;
    Il2CppClass* k = FindClass("BackendDatabase");
    if (!k) { g_lastErr = @"找不到 BackendDatabase"; return NO; }
    MethodInfo* m = FindNamedMethod(k, "SetCarUnlock", 0xFFFFFFFFu);
    if (!m) { g_lastErr = @"BackendDatabase 里没有 SetCarUnlock"; return NO; }
    LogMethodSig(m, "SetCarUnlock");

    uint32_t argc = g_param_count ? g_param_count(m) : 0;
    if (argc == 0 || argc > 8) { g_lastErr = @"SetCarUnlock 参数个数异常"; return NO; }
    BOOL isStatic = MethodIsStatic(m);
    Il2CppObject* inst = isStatic ? NULL : FindInstance(k);
    if (!isStatic && !inst) {
        GMLog(@"常规途径拿不到 BackendDatabase 实例，开始全类扫描静态字段…");
        inst = GMScanStaticFieldInstance(k);
    }
    if (!isStatic && !inst) {
        GMDumpFields("BackendDatabase");
        GMDumpFields("BackendManager");
        GMDumpFields("BackendGameCharacterDataManager");
        GMDumpMethods("BackendManager");
        GMDumpMethods("BackendGameCharacterDataManager");
        g_lastErr = @"拿不到 BackendDatabase 实例（日志里已 dump 字段表和方法表）";
        return NO;
    }

    NSMutableArray* vals = [NSMutableArray arrayWithCapacity:argc];
    BOOL usedCode = NO;
    for (uint32_t i = 0; i < argc; i++) {
        char tn[160];
        ParamTypeName(m, i, tn, sizeof(tn));
        if (strstr(tn, "String")) {
            [vals addObject:(usedCode ? @"" : (carCode ?: @""))];
            usedCode = YES;
        } else if (strstr(tn, "Boolean")) {
            [vals addObject:@YES];
        } else {
            [vals addObject:@(0)];
        }
    }
    GMLog(@"本地解锁参数：%@", [vals componentsJoinedByString:@", "]);

    void* params[8] = {0};
    id keep[8] = {nil};
    if (!BuildArgsTyped(m, vals, params, keep, argc, 8)) {
        g_lastErr = @"SetCarUnlock 参数无法装箱";
        return NO;
    }
    AttachIl2CppThread();
    Il2CppObject* exc = NULL;
    Il2CppObject* ret = g_invoke(m, inst, params, &exc);
    FreeArgs(params, keep, argc, 8);
    GMLog(@"本地解锁调用 ret=%p exc=%p", ret, exc);
    if (exc) { g_lastErr = @"SetCarUnlock 报错"; return NO; }
    g_lastNote = @"只在本地打了已解锁标记，没有上报服务端。\n当前这次游戏里能看到车，重进可能就没了。";
    return YES;
}

/* ---------------- 悬浮窗：单次 AddItem ---------------- */
static BOOL GMCallAddItem(NSString* code, long long count) {
    g_lastErr = nil;
    g_lastNote = nil;
    if (!g_domain_get) BindIl2Cpp();
    if (!g_unity_base) g_unity_base = FindUnityFramework();
    if (!g_domain_get || !g_class_from_name || !g_get_method || !g_invoke || !g_string_new) {
        GMLog(@"UI 刷取失败：il2cpp 未就绪");
        g_lastErr = @"il2cpp 未就绪";
        return NO;
    }
    Il2CppClass* k = FindClass("BackendGameVirtualPurchaseManager");
    if (!k) { g_lastErr = @"找不到 BackendGameVirtualPurchaseManager"; return NO; }

    /* 1) code → 该调哪个静态方法：纯数字走 AddItem(int id,…)，资源名走专用方法 */
    long long arg0 = 0;
    NSString* meth = GMMethodForCode(code, &arg0);
    if (!meth) {
        GMLog(@"代码「%@」没有本地 GM 方法可刷（成就/活动类代码只能走服务端）", code);
        g_lastErr = @"该代码是成就/活动类，只能在服务端发；本地方法吃不了";
        return NO;
    }

    /* 卡车类 id 绝不能走 AddItem：会往物品栏塞一台假车，重登卡登录 80% */
    if (GMIsTruckCode(arg0)) {
        /* 实测 AddItem 与 BuyCar 两条路都会把车辆数据写坏、重登卡登录 80%，
           这里直接拒绝，任何入口都不再放行购车。 */
        GMLog(@"代码 %@ 是车辆（%@），客户端发不了车，已拒绝",
              code, GMCarNameFor(arg0) ?: @"?");
        g_lastErr = @"车辆不能通过客户端接口发放（会写坏存档、卡登录 80%）。\n请用刷出来的金条在游戏内商城购买或开箱抽取。";
        return NO;
    }

    MethodInfo* m = FindNamedMethod(k, [meth UTF8String], 0xFFFFFFFFu);
    if (!m) {
        GMLog(@"类里没有方法 %@（代码 %@）", meth, code);
        g_lastErr = [NSString stringWithFormat:@"游戏里没有方法 %@", meth];
        ProbeClassOnce("BackendGameVirtualPurchaseManager");
        return NO;
    }
    LogMethodSig(m, [meth UTF8String]);

    uint32_t argc = g_param_count ? g_param_count(m) : 2;
    if (argc == 0 || argc > 8) {
        GMLog(@"%@ 参数个数 %u 不可用，放弃（不猜签名）", meth, argc);
        g_lastErr = @"方法参数个数异常";
        return NO;
    }

    /* 2) 静态方法直接调；实例方法必须有非空 this，否则 il2cpp 直接 EXC_BAD_ACCESS */
    BOOL isStatic = MethodIsStatic(m);
    Il2CppObject* inst = isStatic ? NULL : FindInstance(k);
    if (!isStatic && !inst) {
        GMLog(@"%@ 是实例方法但拿不到实例，放弃调用", meth);
        g_lastErr = @"实例方法，但没找到游戏里的实例对象";
        ProbeClassOnce("BackendGameVirtualPurchaseManager");
        return NO;
    }

    /* 3) 按运行时签名逐位填值：
          System.String  → 是 vpEvent（事件名），给空串，绝不能塞道具代码
          System.Boolean → 是 isServ，决定这次加货币要不要回传服务端（见 g_servMode）
          整型           → 按方法语义给 id / index / count */
    NSMutableArray* vals = [NSMutableArray arrayWithCapacity:argc];
    int servIdx = -1;
    for (uint32_t i = 0; i < argc; i++) {
        char tn[160];
        ParamTypeName(m, i, tn, sizeof(tn));
        if (strstr(tn, "String")) {
            [vals addObject:@""];
        } else if (strstr(tn, "Boolean")) {
            if (servIdx < 0) servIdx = (int)i;
            [vals addObject:@(g_servMode)];
        } else {
            [vals addObject:@(GMIntArgFor(meth, i, arg0, count))];
        }
    }
    if (servIdx < 0) {
        GMLog(@"注意：%@ 没有 isServ 布尔参数，只能本地生效（服务端不会记账）", meth);
    }

    void* params[8] = {0};
    id keep[8] = {nil};
    if (!BuildArgsTyped(m, vals, params, keep, argc, 8)) {
        g_lastErr = @"参数类型无法安全装箱，已放弃调用（不会崩）";
        return NO;
    }

    NSString* before = GMSnapshotCurrencies();
    AttachIl2CppThread();
    Il2CppObject* exc = NULL;
    Il2CppObject* ret = g_invoke(m, inst, params, &exc);
    FreeArgs(params, keep, argc, 8);
    NSString* after = GMSnapshotCurrencies();
    GMLog(@"刷取 %@(首位=%lld, 数量=%lld) 代码=%@ argc=%u isServ=%@ inst=%p ret=%p exc=%p",
          meth, arg0, count, code, argc, g_servMode ? @"true" : @"false", inst, ret, exc);
    if (before || after) {
        GMLog(@"余额对账：调用前 [%@] → 调用后 [%@]", before ?: @"—", after ?: @"—");
    }

    if (exc && g_servMode && servIdx >= 0) {
        /* 服务端通道被拒（该账号大概率没有后台 GM 权限）。
           这时不能再假装成功：至少要本地刷得到，同时在弹窗里说清楚服务端没记账。 */
        GMLog(@"服务端模式被拒（exc=%p），自动回退本地模式重试一次", exc);
        vals[(NSUInteger)servIdx] = @NO;
        void* p2[8] = {0};
        id k2[8] = {nil};
        if (BuildArgsTyped(m, vals, p2, k2, argc, 8)) {
            exc = NULL;
            AttachIl2CppThread();
            ret = g_invoke(m, inst, p2, &exc);
            FreeArgs(p2, k2, argc, 8);
            GMLog(@"本地回退调用 ret=%p exc=%p，余额 [%@] → [%@]",
                  ret, exc, before ?: @"—", GMSnapshotCurrencies() ?: @"—");
            if (!exc) {
                g_lastNote = @"服务端拒绝后台加货币（账号无 GM 权限），只加了本地，消耗后会变负";
                return YES;
            }
        }
        g_lastErr = @"服务端与本地两条路都失败，方法被游戏拒绝";
        return NO;
    }

    if (exc) {
        g_lastErr = @"游戏抛了异常（id 不存在或被服务端拒绝）";
        return NO;
    }
    if (servIdx < 0) {
        /* 方法签名里没有 isServ，游戏根本没留服务端通道，只能本地生效 */
        if ([meth isEqualToString:@"AddItem"]) {
            g_lastNote = @"这是物品接口，只往物品栏加货，服务端不记账。\n物品类刷了重登会被服务端数据覆盖；车辆类千万别用这个刷（会卡登录 80%）。";
        } else {
            g_lastNote = @"该方法没有 isServ 参数，服务端不会记账，消耗后会变负";
        }
    } else if (!g_servMode) {
        /* 本地模式一定会在日志里留证：这类存档迟早因为消耗上报而变负 */
        g_lastNote = @"本地模式：服务端没有记账，消耗后会变负数";
    }
    return YES;
}

/* ---------------- 日志查看 / 分享 ---------------- */
@interface GMLogVC : UIViewController
@property (nonatomic, copy) NSString* body;
@end

@implementation GMLogVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"GMInject.log";
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];

    UITextView* tv = [[UITextView alloc] initWithFrame:self.view.bounds];
    tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tv.editable = NO;
    tv.backgroundColor = [UIColor clearColor];
    tv.textColor = [UIColor whiteColor];
    tv.font = [UIFont fontWithName:@"Menlo" size:11] ?: [UIFont systemFontOfSize:11];
    tv.text = self.body;
    [self.view addSubview:tv];

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(closeTap)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"分享" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(shareTap)];
}

- (void)closeTap {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)shareTap {
    if (!g_log || ![[NSFileManager defaultManager] fileExistsAtPath:g_log]) {
        GMLog(@"日志文件不存在：%@", g_log ?: @"?");
        return;
    }
    UIActivityViewController* av = [[UIActivityViewController alloc]
        initWithActivityItems:@[[NSURL fileURLWithPath:g_log]] applicationActivities:nil];
    av.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:av animated:YES completion:nil];
}

@end

/* ---------------- 道具面板 VC ---------------- */
@interface GMItemsVC : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy) NSArray<NSString*>* names;
@property (nonatomic, copy) NSArray<NSString*>* codes;
@property (nonatomic, strong) NSMutableArray<NSNumber*>* filtered;
@property (nonatomic, strong) UITableView* tv;
@property (nonatomic, strong) UISearchBar* sb;
@property (nonatomic, strong) UITextField* countField;
@property (nonatomic, strong) UILabel* servHint;
@end

@implementation GMItemsVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.97];

    NSMutableArray<NSString*>* names = [NSMutableArray arrayWithCapacity:GM_ITEM_COUNT];
    NSMutableArray<NSString*>* codes = [NSMutableArray arrayWithCapacity:GM_ITEM_COUNT];
    for (int i = 0; i < GM_ITEM_COUNT; i++) {
        NSString* c = [NSString stringWithUTF8String:GM_ITEM_CODES[i]];
        NSString* n = [NSString stringWithUTF8String:GM_ITEM_NAMES[i]];
        long long probe = 0;
        BOOL canLocal = (GMMethodForCode(c, &probe) != nil);   /* ● = 本地能刷，无标记 = 只能走服务端 */
        [codes addObject:c ?: @""];
        [names addObject:canLocal ? [NSString stringWithFormat:@"● %@", n ?: @""] : (n ?: @"")];
    }
    self.names = names;
    self.codes = codes;
    self.filtered = [NSMutableArray arrayWithCapacity:names.count];
    for (NSUInteger i = 0; i < names.count; i++) [self.filtered addObject:@(i)];

    CGFloat safeTop = 20;
    if (@available(iOS 11.0, *)) safeTop = self.view.safeAreaInsets.top;
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;

    UILabel* title = [[UILabel alloc] initWithFrame:CGRectMake(16, safeTop + 8, W - 170, 30)];
    title.text = [NSString stringWithFormat:@"GM 道具库（%d）", GM_ITEM_COUNT];
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:18];
    [self.view addSubview:title];

    UIButton* logBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    logBtn.frame = CGRectMake(W - 146, safeTop + 4, 68, 38);
    [logBtn setTitle:@"日志" forState:UIControlStateNormal];
    [logBtn setTitleColor:[UIColor systemYellowColor] forState:UIControlStateNormal];
    [logBtn addTarget:self action:@selector(logTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:logBtn];

    UIButton* close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(W - 74, safeTop + 4, 60, 38);
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    [close setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
    [close addTarget:self action:@selector(closeTap) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    UILabel* cntLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, safeTop + 44, 78, 32)];
    cntLabel.text = @"刷出数量";
    cntLabel.textColor = [UIColor whiteColor];
    cntLabel.font = [UIFont systemFontOfSize:15];
    [self.view addSubview:cntLabel];

    self.countField = [[UITextField alloc] initWithFrame:CGRectMake(98, safeTop + 44, W - 114, 32)];
    self.countField.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1];
    self.countField.textColor = [UIColor whiteColor];
    self.countField.keyboardType = UIKeyboardTypeNumberPad;
    self.countField.placeholder = @"默认 999";
    self.countField.text = [NSString stringWithFormat:@"%lld", g_ui_count];
    self.countField.layer.cornerRadius = 6;
    self.countField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 1)];
    self.countField.leftViewMode = UITextFieldViewModeAlways;
    UIToolbar* tb = [[UIToolbar alloc] initWithFrame:CGRectMake(0, 0, W, 44)];
    UIBarButtonItem* flex = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIBarButtonItem* done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(dismissKeyboard)];
    tb.items = @[flex, done];
    self.countField.inputAccessoryView = tb;
    [self.view addSubview:self.countField];

    UILabel* servLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, safeTop + 82, 58, 30)];
    servLabel.text = @"落账";
    servLabel.textColor = [UIColor whiteColor];
    servLabel.font = [UIFont systemFontOfSize:15];
    [self.view addSubview:servLabel];

    UISwitch* servSw = [[UISwitch alloc] initWithFrame:CGRectMake(66, safeTop + 80, 51, 31)];
    servSw.on = g_servMode;
    servSw.onTintColor = [UIColor systemGreenColor];
    [servSw addTarget:self action:@selector(servSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:servSw];

    self.servHint = [[UILabel alloc] initWithFrame:CGRectMake(126, safeTop + 82, W - 142, 30)];
    self.servHint.font = [UIFont systemFontOfSize:12];
    [self.view addSubview:self.servHint];
    [self refreshServHint];

    self.sb = [[UISearchBar alloc] initWithFrame:CGRectMake(8, safeTop + 112, W - 16, 44)];
    self.sb.placeholder = @"搜索道具名称或代码";
    self.sb.delegate = self;
    self.sb.searchBarStyle = UISearchBarStyleMinimal;
    [self.view addSubview:self.sb];

    self.tv = [[UITableView alloc] initWithFrame:CGRectMake(0, safeTop + 158, W, H - safeTop - 158)
                                           style:UITableViewStylePlain];
    self.tv.dataSource = self;
    self.tv.delegate = self;
    self.tv.backgroundColor = [UIColor clearColor];
    self.tv.separatorColor = [UIColor colorWithWhite:0.25 alpha:1];
    [self.view addSubview:self.tv];

    /* 打开面板就先探一次真实签名：纯读元数据，不发起任何托管调用，绝不会因此闪退 */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!g_domain_get) BindIl2Cpp();
        if (!g_unity_base) g_unity_base = FindUnityFramework();
        if (!g_domain_get) { GMLog(@"签名探测跳过：il2cpp 未就绪"); return; }
        /* 签名探测只做一次，避免每开一次面板就往日志里灌几百行 */
        static BOOL dumpedAll = NO;
        if (dumpedAll) return;
        dumpedAll = YES;

        LogAddCandidates("BackendGameVirtualPurchaseManager");
        LogAddCandidates("BackendManager");

        Il2CppClass* kv = FindClass("BackendGameVirtualPurchaseManager");
        if (kv) {
            GMLog(@"—— BackendGameVirtualPurchaseManager 全表 ——");
            LogMethodsLike(kv, "");
        }
        Il2CppClass* db = FindClass("BackendDatabase");
        if (db) {
            GMLog(@"—— BackendDatabase 车辆相关 ——");
            LogMethodsLike(db, "Car");
        }
        Il2CppClass* cd = FindClass("BackendGameCharacterDataManager");
        if (cd) {
            GMLog(@"—— BackendGameCharacterDataManager 车辆相关 ——");
            LogMethodsLike(cd, "Car");
        }
    });
}

- (void)refreshServHint {
    if (g_servMode) {
        self.servHint.text = @"服务端记账（重进不回滚，推荐）";
        self.servHint.textColor = [UIColor systemGreenColor];
    } else {
        self.servHint.text = @"仅本地（消耗后会变负数）";
        self.servHint.textColor = [UIColor systemOrangeColor];
    }
}

- (void)servSwitchChanged:(UISwitch*)sw {
    g_servMode = sw.on;
    [[NSUserDefaults standardUserDefaults] setBool:g_servMode forKey:@"GMInject.servMode"];
    [self refreshServHint];
    GMLog(@"落账模式切换为：%@", g_servMode ? @"服务端" : @"仅本地");
}

- (void)closeTap {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)logTap {
    if (self.presentedViewController) { GMLog(@"已有弹窗，忽略日志请求"); return; }
    NSString* text = nil;
    if (g_log) text = [NSString stringWithContentsOfFile:g_log encoding:NSUTF8StringEncoding error:nil];
    if (text.length == 0) {
        text = [NSString stringWithFormat:@"日志还没生成。\n路径：%@\n\n连这行提示都看不到，说明 dylib 没被加载。",
                g_log ?: @"(未知)"];
    } else if (text.length > 12000) {
        text = [NSString stringWithFormat:@"……（只显示最后 12000 字符）\n%@",
                [text substringFromIndex:text.length - 12000]];
    }
    GMLogVC* vc = [[GMLogVC alloc] init];
    vc.body = text;
    UINavigationController* nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
}

- (void)searchBar:(UISearchBar*)searchBar textDidChange:(NSString*)searchText {
    [self.filtered removeAllObjects];
    NSString* q = searchText ?: @"";
    if (q.length == 0) {
        for (NSUInteger i = 0; i < self.names.count; i++) [self.filtered addObject:@(i)];
    } else {
        for (NSUInteger i = 0; i < self.names.count; i++) {
            if ([self.names[i] containsString:q] || [self.codes[i] containsString:q]) {
                [self.filtered addObject:@(i)];
            }
        }
    }
    [self.tv reloadData];
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section {
    return self.filtered.count;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath {
    static NSString* cid = @"gm_item_cell";
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [UIColor clearColor];
        cell.textLabel.textColor = [UIColor whiteColor];
        cell.detailTextLabel.textColor = [UIColor lightGrayColor];
    }
    NSUInteger idx = [self.filtered[indexPath.row] unsignedIntegerValue];
    cell.textLabel.text = self.names[idx];
    cell.detailTextLabel.text = self.codes[idx];
    return cell;
}

- (void)runCode:(NSString*)code count:(long long)cnt name:(NSString*)name {
    BOOL ok = GMCallAddItem(code, cnt);

    NSString* title = ok ? @"已刷出" : @"刷出失败";
    NSString* err = g_lastErr;
    NSString* note = nil;
    if (ok && g_lastNote.length > 0) {
        note = g_lastNote;
    } else if (ok) {
        note = @"已按服务端模式提交。\n若游戏内数值没有立刻变化，等几秒或重进游戏看服务端余额。";
    }
    NSString* body = ok
        ? [NSString stringWithFormat:@"%@\n代码：%@\n数量：%lld\n\n%@", name, code, cnt, note ?: @""]
        : [NSString stringWithFormat:@"%@\n代码：%@\n数量：%lld\n\n原因：%@",
                                      name, code, cnt, err ?: @"未知"];

    /* 连点会触发 “attempt to present … which is already presenting”，
       那是未捕获 NSException，一样闪退。这里延后并用 presentedViewController 兜住。 */
    __weak GMItemsVC* weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        GMItemsVC* me = weakSelf;
        if (!me) return;
        if (me.presentedViewController) {
            GMLog(@"已有弹窗，跳过结果提示（%@ / %@）", title, code);
            return;
        }
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:title
                                                                      message:body
                                                               preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
        [me presentViewController:alert animated:YES completion:nil];
    });
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath {
    [self.view endEditing:YES];
    long long cnt = [self.countField.text longLongValue];
    if (cnt <= 0) cnt = 999;
    NSUInteger idx = [self.filtered[indexPath.row] unsignedIntegerValue];
    NSString* code = self.codes[idx];
    NSString* name = self.names[idx];
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    /* 车辆：客户端没有任何「安全发一台车」的入口，这三种都试过了
        · AddItem(id)          → 往物品栏塞一台假车，重登卡登录 80%
        · BuyCar(id, 0)        → 实测一样卡 80%，70017 是可发放物品 id，不是车辆 id
        · SetCarUnlock(id,true)→ 纯本地标记，且拿不到 BackendDatabase 实例
       所以这里只解释，不再默认提供会写坏数据的按钮。 */
    long long asId = [code longLongValue];
    if (GMIsTruckCode(asId)) {
        NSString* carName = GMCarNameFor(asId) ?: name;
        NSString* msg = [NSString stringWithFormat:
            @"%@（%@）是车辆，客户端发不了车，别用这几条路：\n\n"
            @"· 刷物品接口只会往物品栏塞一台假车，重登卡登录 80%%\n"
            @"· BuyCar(%@, 0) 已经实测过，同样卡 80%%\n\n"
            @"车的数据由服务端下发，只能在游戏里用正规流程拿：\n"
            @"用刷出来的金条/钥匙去商城购买、开箱抽取。",
            carName, code, code];
        UIAlertController* ask = [UIAlertController alertControllerWithTitle:@"车辆不能这样刷"
                                                                    message:msg
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ask addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
        __weak GMItemsVC* ws = self;
        [ask addAction:[UIAlertAction actionWithTitle:@"仅本地解锁（会失效）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction* a) {
            GMItemsVC* me = ws;
            if (!me) return;
            BOOL ok = GMCallLocalCarUnlock(code);
            NSString* body = ok ? (g_lastNote ?: @"已在本地解锁")
                                : [NSString stringWithFormat:@"原因：%@", g_lastErr ?: @"未知"];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (me.presentedViewController) return;
                UIAlertController* r = [UIAlertController alertControllerWithTitle:(ok ? @"已本地解锁" : @"本地解锁失败")
                                                                           message:body
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [r addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                [me presentViewController:r animated:YES completion:nil];
            });
        }]];
        [self presentViewController:ask animated:YES completion:nil];
        return;
    }

    [self runCode:code count:cnt name:name];
}

@end

/* ---------------- 悬浮按钮 ---------------- */
static UIWindow* g_overlayWindow = nil;

static void GMShowPanel(void) {
    if (!g_overlayWindow) return;
    GMItemsVC* vc = [[GMItemsVC alloc] init];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    [g_overlayWindow.rootViewController presentViewController:vc animated:YES completion:nil];
}

@interface GMUIHelper : NSObject
+ (instancetype)shared;
- (void)openPanel;
- (void)drag:(UIPanGestureRecognizer*)pan;
@end

@implementation GMUIHelper
+ (instancetype)shared {
    static GMUIHelper* h = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ h = [[GMUIHelper alloc] init]; });
    return h;
}
- (void)openPanel { GMShowPanel(); }
- (void)drag:(UIPanGestureRecognizer*)pan {
    UIView* v = pan.view;
    CGPoint t = [pan translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [pan setTranslation:CGPointMake(0, 0) inView:v.superview];
}
@end

/* 只让悬浮按钮 / 面板接收触摸，空白区域返回 nil 穿透到下层窗口。
   不加这个的话，覆盖全屏的 overlay window 会把游戏的所有触摸都吞掉。 */
@interface GMOverlayWindow : UIWindow
@end

@implementation GMOverlayWindow

- (UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event {
    UIView* hit = [super hitTest:point withEvent:event];
    if (!hit) return nil;
    if (hit == self) return nil;
    if (hit == self.rootViewController.view) return nil;
    return hit;
}

@end

/* 旧版 / 重复副本创建的悬浮窗没有穿透逻辑，会把整屏触摸都吃掉。
   这里在创建自己的窗口之前，把「rootView 里挂着 title == GM 的按钮」的其它窗口全部隐藏。
   这样即使进程里塞了三份 dylib，最终也只会有一个可用的悬浮窗，游戏触摸也不会被拦。 */
static BOOL GMWindowHasOverlayButton(UIWindow* win) {
    /* 按钮可能挂在 root view 里（旧版），也可能直接挂在 window 上（新版），两处都查 */
    NSMutableArray* containers = [NSMutableArray array];
    if (win.rootViewController.view) [containers addObject:win.rootViewController.view];
    [containers addObject:win];
    for (UIView* c in containers) {
        for (UIView* v in c.subviews) {
            if (![v isKindOfClass:[UIButton class]]) continue;
            NSString* t = [(UIButton*)v titleForState:UIControlStateNormal];
            if ([t isEqualToString:@"GM"]) return YES;
        }
    }
    return NO;
}

static void GMHideStaleOverlays(void) {
    NSArray* wins = [[UIApplication sharedApplication] windows];
    for (UIWindow* win in wins) {
        if (!GMWindowHasOverlayButton(win)) continue;
        win.hidden = YES;
        GMLog(@"隐藏了一个重复的悬浮窗（多半是旧版 dylib 留下的）");
    }
}

static void GMCreateOverlay(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_overlayWindow) return;

        GMHideStaleOverlays();

        UIWindow* w = [[GMOverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 1;
        UIViewController* root = [[UIViewController alloc] init];
        root.view.backgroundColor = [UIColor clearColor];
        /* 关键：root view 完全不参与触摸，空白区域才不会拦游戏。
           悬浮按钮因此直接挂在 window 上，而不是 root view 里。 */
        root.view.userInteractionEnabled = NO;
        w.rootViewController = root;
        if (@available(iOS 13.0, *)) {
            for (UIScene* sc in [UIApplication sharedApplication].connectedScenes) {
                if ([sc isKindOfClass:[UIWindowScene class]]) { w.windowScene = (UIWindowScene*)sc; break; }
            }
        }
        w.hidden = NO;
        g_overlayWindow = w;

        CGFloat W = [UIScreen mainScreen].bounds.size.width;
        UIButton* btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.frame = CGRectMake(W - 76, 120, 56, 56);
        btn.layer.cornerRadius = 28;
        btn.backgroundColor = [UIColor colorWithRed:0.0 green:0.55 blue:1.0 alpha:0.85];
        [btn setTitle:@"GM" forState:UIControlStateNormal];
        [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont boldSystemFontOfSize:18];
        [btn addTarget:[GMUIHelper shared] action:@selector(openPanel) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:[GMUIHelper shared] action:@selector(drag:)];
        [btn addGestureRecognizer:pan];
        [w addSubview:btn];      /* 挂在 window 上：root view 不响应，按钮照常可点/可拖 */

        GMLog(@"悬浮窗已创建");
    });
}

/* ================= boxlist 兑换价归零（网络层，免代理） =================
   思路和 mitmproxy 完全一样，只是把改包搬到进程内的 NSURLSession：
     · Unity 的 UnityWebRequest 在 iOS 上底层就是 NSURLSession；
     · 拦截响应数据，把 exchangeMallInfo 里每条 "Price":"xxx" 改成 "Price":"0"。
   只处理正文里出现 exchangeMallInfo 的响应，其它流量一个字节都不动；
   不是 UTF-8 明文（比如 gzip 未解开）时直接原样放行，绝不破坏数据。 */
/* ---------- 可外部调参的匹配规则（改文件即可，不用重编 dylib） ----------
   Documents/GMNet/patch_keys.txt    响应正文（或 URL）必须包含的关键字，一行一个；写 * 表示全部响应
   Documents/GMNet/patch_fields.txt  要归零的字段名，一行一个
   文件不存在时用下面这对默认值。 */
static NSArray* GMReadRuleFile(NSString* name, NSArray* def) {
    NSString* p = [[g_doc stringByAppendingPathComponent:@"GMNet"] stringByAppendingPathComponent:name];
    NSString* txt = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil];
    if (!txt.length) return def;
    NSMutableArray* a = [NSMutableArray array];
    for (NSString* ln in [txt componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString* t = [ln stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (!t.length || [t hasPrefix:@"#"]) continue;
        [a addObject:t];
    }
    return a.count ? a : def;
}

static BOOL GMBoxBodyMatches(NSString* s, NSURL* url) {
    static NSArray* keys = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = GMReadRuleFile(@"patch_keys.txt", @[@"exchangeMallInfo", @"boxlist", @"BoxList"]);
    });
    NSString* u = url.absoluteString ?: @"";
    for (NSString* k in keys) {
        if ([k isEqualToString:@"*"]) return YES;
        if ([s rangeOfString:k].location != NSNotFound) return YES;
        if (u.length && [u rangeOfString:k options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

static NSData* GMPatchBoxListData(NSData* data, NSURL* url) {
    if (data.length < 8) return data;
    NSString* s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!s || !GMBoxBodyMatches(s, url)) return data;

    static NSRegularExpression* reStr = nil;
    static NSRegularExpression* reNum = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray* fields = GMReadRuleFile(@"patch_fields.txt",
            @[@"Price", @"price", @"Cost", @"cost", @"NeedNum", @"needNum",
              @"ExchangePrice", @"exchangePrice"]);
        NSMutableArray* alts = [NSMutableArray array];
        for (NSString* f in fields) {
            NSString* e = [NSRegularExpression escapedPatternForString:f];
            if (e.length) [alts addObject:e];
        }
        NSString* alt = [alts componentsJoinedByString:@"|"];
        if (alt.length) {
            /* 两种写法都覆盖：字符串 "Price":"1500"、数字 "Price":1500 */
            reStr = [NSRegularExpression regularExpressionWithPattern:
                    [NSString stringWithFormat:@"\"((?:%@))\"\\s*:\\s*\"[^\"]*\"", alt]
                                                             options:0 error:nil];
            reNum = [NSRegularExpression regularExpressionWithPattern:
                    [NSString stringWithFormat:@"\"((?:%@))\"\\s*:\\s*-?[0-9]+(?:\\.[0-9]+)?", alt]
                                                             options:0 error:nil];
        }
    });
    if (!reStr && !reNum) return data;

    NSString* out = s;
    NSUInteger n = 0;
    if (reStr) {
        n += [reStr numberOfMatchesInString:out options:0 range:NSMakeRange(0, out.length)];
        out = [reStr stringByReplacingMatchesInString:out options:0
                                               range:NSMakeRange(0, out.length)
                                        withTemplate:@"\"$1\":\"0\""];
    }
    if (reNum) {
        n += [reNum numberOfMatchesInString:out options:0 range:NSMakeRange(0, out.length)];
        out = [reNum stringByReplacingMatchesInString:out options:0
                                               range:NSMakeRange(0, out.length)
                                        withTemplate:@"\"$1\":0"];
    }
    if (!out.length || [out isEqualToString:s]) return data;
    if (n == 0) {
        static int missLog = 0;
        if (missLog < 5) { missLog++; GMLog(@"命中关键字但没找到可归零字段：%@", url.absoluteString ?: @"?"); }
        return data;
    }
    NSData* d = [out dataUsingEncoding:NSUTF8StringEncoding];
    if (!d) return data;
    GMLog(@"boxlist 响应已改写：%lu 处兑换价归零（%lu → %lu 字节）%@",
          (unsigned long)n, (unsigned long)data.length, (unsigned long)d.length,
          url.absoluteString ?: @"");
    return d;
}

/* ================= 响应落盘：抓不到包也能看真实结构 =================
   这游戏普通抓包工具抓不到（Unity 自带 HTTP 层 + 证书固定/私有 TLS），
   hondor 这类系统级工具能抓是因为它把 CA 装到设备信任链里。
   我们已经在进程内了，所以直接把每份响应写出来：
     Documents/GMNet/index.log  序号/状态码/长度/URL 一览
     Documents/GMNet/NNN_xxx.bin 正文（≤1MB，单次启动最多 200 份）
   拷出 index.log 就知道 boxlist 接口长什么样，再用正文定字段名。 */
static NSString* g_netDir = nil;
static dispatch_queue_t g_netQ = NULL;
static NSUInteger g_netIdx = 0;

static void GMNetInit(void) {
    static BOOL done = NO;
    if (done) return;
    done = YES;
    g_netDir = [g_doc stringByAppendingPathComponent:@"GMNet"];
    [[NSFileManager defaultManager] createDirectoryAtPath:g_netDir
                              withIntermediateDirectories:YES attributes:nil error:nil];
    g_netQ = dispatch_queue_create("gm.net.dump", DISPATCH_QUEUE_SERIAL);

    /* 首次运行生成规则模板：改这两个文本文件即可调匹配关键字/字段名，不用重编 dylib */
    NSFileManager* fm = [NSFileManager defaultManager];
    NSString* kp = [g_netDir stringByAppendingPathComponent:@"patch_keys.txt"];
    NSString* fp = [g_netDir stringByAppendingPathComponent:@"patch_fields.txt"];
    if (![fm fileExistsAtPath:kp]) {
        [@"# 响应正文或 URL 含以下任一字样才改写，一行一个；写 * 表示全部响应\nexchangeMallInfo\nboxlist\nBoxList\n"
            writeToFile:kp atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    if (![fm fileExistsAtPath:fp]) {
        [@"# 要归零的字段名，一行一个\nPrice\nprice\nCost\ncost\nNeedNum\nneedNum\nExchangePrice\nexchangePrice\n"
            writeToFile:fp atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    GMLog(@"网络落盘目录：%@（patch_keys.txt / patch_fields.txt 可直接改）", g_netDir);
}

static NSString* GMSafeName(NSString* s) {
    if (!s.length) return @"unknown";
    NSMutableString* m = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
            (c >= '0' && c <= '9') || c == '.' || c == '-' || c == '_') {
            [m appendFormat:@"%C", c];
        } else {
            [m appendString:@"_"];
        }
    }
    return (m.length > 64) ? [m substringToIndex:64] : m;
}

/* 在字节层面找关键字，避免为了判断再解码一次字符串 */
static BOOL GMDataContains(NSData* d, const char* needle) {
    size_t nl = strlen(needle);
    if (!nl || d.length < nl) return NO;
    const unsigned char* p = (const unsigned char*)d.bytes;
    NSUInteger lim = d.length - nl;
    for (NSUInteger i = 0; i <= lim; i++) {
        if (p[i] == (unsigned char)needle[0] && memcmp(p + i, needle, nl) == 0) return YES;
    }
    return NO;
}

static void GMNetNoteResponse(NSURLResponse* resp, NSURL* url, NSData* body, BOOL patched) {
    GMNetInit();
    NSString* u = url.absoluteString.length ? url.absoluteString
                                            : (resp.URL.absoluteString ?: @"?");
    NSInteger code = 0;
    if ([resp isKindOfClass:[NSHTTPURLResponse class]])
        code = ((NSHTTPURLResponse*)resp).statusCode;
    NSUInteger n = body.length;

    /* 目标接口（含 boxlist / 兑换商城字样）的响应不吃配额，
       免得 200 份名额先被图片、manifest 这些小文件占满。
       判定放到 dump 队列里做，不占用 Unity 的网络回调线程。 */
    dispatch_async(g_netQ, ^{
        BOOL important = (n > 0 && n <= 4 * 1024 * 1024) &&
            (GMDataContains(body, "exchangeMallInfo") || GMDataContains(body, "boxlist") ||
             GMDataContains(body, "BoxList") || GMDataContains(body, "exchangeMall"));
        NSUInteger idx = ++g_netIdx;
        NSString* line = [NSString stringWithFormat:@"#%03lu  %ld  %lu B%s%s  %@\n",
                          (unsigned long)idx, (long)code, (unsigned long)n,
                          important ? "  [可能目标]" : "", patched ? "  [已改写]" : "", u];
        NSString* idxFile = [g_netDir stringByAppendingPathComponent:@"index.log"];
        NSFileManager* fm = [NSFileManager defaultManager];
        if (![fm fileExistsAtPath:idxFile]) [fm createFileAtPath:idxFile contents:nil attributes:nil];
        NSFileHandle* fh = [NSFileHandle fileHandleForWritingAtPath:idxFile];
        if (fh) {
            @try {
                [fh seekToEndOfFile];
                [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
                [fh closeFile];
            } @catch (id e) {}
        }
        /* 正文落盘：普通响应 ≤1MB 且前 200 份，目标响应放宽到 4MB 且不受配额限制 */
        NSUInteger cap = important ? (4 * 1024 * 1024) : (1024 * 1024);
        BOOL keepFile = (n > 0 && n <= cap && (important || idx <= 200));
        if (keepFile) {
            NSString* name = [NSString stringWithFormat:@"%03lu_%ld_%@.bin",
                              (unsigned long)idx, (long)code, GMSafeName(u)];
            [body writeToFile:[g_netDir stringByAppendingPathComponent:name] atomically:YES];
        }
    });
}

/* NSURLSession 的 delegate 包装：把每个 task 的数据先攒起来，
   等它结束时统一改写、一次性交给原 delegate，再原样回调完成事件。 */
/* 单个 task 最多攒这么多字节；超过就认为不是要改的 JSON（大资源下载之类），
   把已攒的原样吐出去、后续分片直通，既不改坏也别把内存吃爆。 */
static const NSUInteger kGMBufCap = 6 * 1024 * 1024;

@interface GMRespProxy : NSProxy
@property (nonatomic, strong) id target;
@property (nonatomic, strong) NSMutableDictionary* bufs;   /* taskIdentifier -> NSMutableData */
@property (nonatomic, strong) NSMutableSet* passthru;      /* 已转直通的 taskIdentifier */
@end

@implementation GMRespProxy

- (BOOL)respondsToSelector:(SEL)aSelector {
    /* didReceiveData 必须跟着 target 走：target 不实现就说明它本来就不收数据，
       我们硬声明 YES 会把数据吞掉（游戏直接白屏）。完成回调则必须声明，好拿时机。 */
    if (aSelector == @selector(URLSession:task:didCompleteWithError:)) return YES;
    return [self.target respondsToSelector:aSelector];
}

- (BOOL)conformsToProtocol:(Protocol*)p {
    return [self.target conformsToProtocol:p];
}

- (NSMethodSignature*)methodSignatureForSelector:(SEL)sel {
    return [self.target methodSignatureForSelector:sel];
}

- (void)forwardInvocation:(NSInvocation*)inv {
    if ([self.target respondsToSelector:[inv selector]]) [inv invokeWithTarget:self.target];
}

- (void)URLSession:(NSURLSession*)session dataTask:(NSURLSessionDataTask*)task didReceiveData:(NSData*)data {
    if (!data.length || !task) return;
    NSNumber* k = @(task.taskIdentifier);
    BOOL flow = NO;         /* 这一片要直接透传（不参与改写） */
    NSData* flush = nil;    /* 溢出时先补吐之前攒下的原文 */
    @synchronized (self) {
        if (!self.bufs) self.bufs = [NSMutableDictionary dictionary];
        if (!self.passthru) self.passthru = [NSMutableSet set];
        if ([self.passthru containsObject:k]) {
            flow = YES;
        } else {
            NSMutableData* b = self.bufs[k];
            if (!b) { b = [NSMutableData data]; self.bufs[k] = b; }
            [b appendData:data];
            if (b.length > kGMBufCap) {
                flow = YES;
                flush = [NSData dataWithData:b];
                [self.bufs removeObjectForKey:k];
                [self.passthru addObject:k];
            }
        }
    }
    if (!flow) return;

    BOOL ok = [self.target respondsToSelector:@selector(URLSession:dataTask:didReceiveData:)];
    if (!ok) return;
    if (flush.length) [self.target URLSession:session dataTask:task didReceiveData:flush];
    if (!flush.length || data != flush)
        [self.target URLSession:session dataTask:task didReceiveData:data];
}

- (void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task didCompleteWithError:(NSError*)error {
    NSData* acc = nil;
    if (task) {
        NSNumber* k = @(task.taskIdentifier);
        @synchronized (self) {
            acc = self.bufs[k];                 /* 溢出过的 task 这里已经是 nil */
            [self.bufs removeObjectForKey:k];
            [self.passthru removeObject:k];
        }
    }
    if (acc.length) {
        NSData* patched = GMPatchBoxListData(acc, task.originalRequest.URL ?: task.currentRequest.URL);
        /* 原文和改写后的都留档，方便对照到底改了哪几个字段 */
        GMNetNoteResponse(task.response, task.originalRequest.URL, acc, (patched != acc));
        if (patched != acc)
            GMNetNoteResponse(task.response, task.originalRequest.URL, patched, YES);
        if ([self.target respondsToSelector:@selector(URLSession:dataTask:didReceiveData:)]) {
            [self.target URLSession:session dataTask:(NSURLSessionDataTask*)task didReceiveData:patched];
        }
    } else {
        GMNetNoteResponse(task.response, task.originalRequest.URL, nil, NO);
    }
    if ([self.target respondsToSelector:@selector(URLSession:task:didCompleteWithError:)]) {
        [self.target URLSession:session task:task didCompleteWithError:error];
    }
}

@end

static id (*g_origSessionWithConfig)(id, SEL, NSURLSessionConfiguration*, id, NSOperationQueue*) = NULL;
static NSURLSessionDataTask* (*g_origDataTaskCH)(id, SEL, NSURLRequest*,
                                                void (^)(NSData*, NSURLResponse*, NSError*)) = NULL;

static id GMSessionWithConfig(id self, SEL _cmd, NSURLSessionConfiguration* cfg,
                              id delegate, NSOperationQueue* queue) {
    if (delegate && ![delegate isKindOfClass:[GMRespProxy class]]) {
        GMLog(@"NSURLSession delegate = %s（已套响应改写）", object_getClassName(delegate));
        GMRespProxy* p = [GMRespProxy alloc];
        p.target = delegate;
        delegate = p;
    }
    return g_origSessionWithConfig(self, _cmd, cfg, delegate, queue);
}

static NSURLSessionDataTask* GMDataTaskWithCH(id self, SEL _cmd, NSURLRequest* req,
                                              void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler) return g_origDataTaskCH(self, _cmd, req, handler);
    void (^wrapped)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData* d, NSURLResponse* r, NSError* e) {
            NSData* p = d ? GMPatchBoxListData(d, req.URL) : d;
            GMNetNoteResponse(r, req.URL, d, (p != d));
            if (p != d) GMNetNoteResponse(r, req.URL, p, YES);
            handler(p, r, e);
        };
    return g_origDataTaskCH(self, _cmd, req, wrapped);
}

static NSURLSessionDataTask* (*g_origDataTaskURLCH)(id, SEL, NSURL*,
                                                    void (^)(NSData*, NSURLResponse*, NSError*)) = NULL;

static NSURLSessionDataTask* GMDataTaskURLWithCH(id self, SEL _cmd, NSURL* url,
                                                 void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler) return g_origDataTaskURLCH(self, _cmd, url, handler);
    void (^wrapped)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData* d, NSURLResponse* r, NSError* e) {
            NSData* p = d ? GMPatchBoxListData(d, url) : d;
            GMNetNoteResponse(r, url, d, (p != d));
            if (p != d) GMNetNoteResponse(r, url, p, YES);
            handler(p, r, e);
        };
    return g_origDataTaskURLCH(self, _cmd, url, wrapped);
}

static void GMInstallNetHook(void) {
    Class s = NSClassFromString(@"NSURLSession");
    if (!s) { GMLog(@"网络钩子：拿不到 NSURLSession 类"); return; }

    Method m1 = class_getClassMethod(s, @selector(sessionWithConfiguration:delegate:delegateQueue:));
    if (m1) {
        g_origSessionWithConfig = (void*)method_setImplementation(m1, (IMP)GMSessionWithConfig);
        GMLog(@"网络钩子：已挂 sessionWithConfiguration:delegate:delegateQueue:");
    } else {
        GMLog(@"网络钩子：没有 sessionWithConfiguration:delegate:delegateQueue:");
    }

    Method m2 = class_getInstanceMethod(s, @selector(dataTaskWithRequest:completionHandler:));
    if (m2) {
        g_origDataTaskCH = (void*)method_setImplementation(m2, (IMP)GMDataTaskWithCH);
        GMLog(@"网络钩子：已挂 dataTaskWithRequest:completionHandler:");
    } else {
        GMLog(@"网络钩子：没有 dataTaskWithRequest:completionHandler:");
    }

    Method m3 = class_getInstanceMethod(s, @selector(dataTaskWithURL:completionHandler:));
    if (m3) {
        g_origDataTaskURLCH = (void*)method_setImplementation(m3, (IMP)GMDataTaskURLWithCH);
        GMLog(@"网络钩子：已挂 dataTaskWithURL:completionHandler:");
    } else {
        GMLog(@"网络钩子：没有 dataTaskWithURL:completionHandler:");
    }
}

__attribute__((constructor))
static void GMInjectEntry(void) {
    NSArray* dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    g_doc = [dirs firstObject] ?: [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    g_log = [g_doc stringByAppendingPathComponent:@"GMInject.log"];
    GMLog(@"dylib 已加载，pid=%d，Documents=%@", getpid(), g_doc);

    /* 上次在面板里选的落账模式要接着用；没选过就是默认的服务端模式 */
    id savedServ = [[NSUserDefaults standardUserDefaults] objectForKey:@"GMInject.servMode"];
    if (savedServ) g_servMode = [savedServ boolValue];
    GMLog(@"落账模式：%@", g_servMode ? @"服务端（推荐）" : @"仅本地（会变负）");

    /* 兑换商城价格归零：直接改 NSURLSession 收到的响应，不需要 mitmproxy */
    GMNetInit();        /* 建好 Documents/GMNet，并把目录路径写进日志 */
    GMInstallNetHook();

    pthread_t th;
    pthread_create(&th, NULL, Worker, NULL);
    pthread_detach(th);

    /* 等 app/Unity 起来后再挂悬浮窗 */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        GMCreateOverlay();
    });
}
