#import "Bridge.h"
#import <dlfcn.h>

// Resolve private APIs at runtime so a missing symbol disables its feature.
static void *symbol(const char *name) {
    static void *lib;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
    });
    return lib ? dlsym(lib, name) : NULL;
}
static int connection(void) {
    int (*get)(void) = symbol("SLSMainConnectionID");
    return get ? get() : 0;
}
uint32_t windowID(AXUIElementRef window) {
    AXError (*get)(AXUIElementRef,uint32_t *) = dlsym(RTLD_DEFAULT,"_AXUIElementGetWindow");
    uint32_t wid = 0;
    return get && get(window,&wid)==0 ? wid : 0;
}
NSArray *displays(void) {
    CFArrayRef (*copy)(int) = symbol("SLSCopyManagedDisplaySpaces");
    return copy && connection() ? CFBridgingRelease(copy(connection())) : nil;
}
NSArray<NSNumber *> *spacesForWindow(uint32_t wid) {
    CFArrayRef (*copy)(int, int, CFArrayRef) = symbol("SLSCopySpacesForWindows");
    int cid = connection();
    if (!copy || !cid || !wid) return nil;
    return CFBridgingRelease(copy(cid, 7, (__bridge CFArrayRef)@[@(wid)]));
}
int assignProcessSpace(pid_t pid, uint64_t sid) {
    CGError (*assign)(int, pid_t, uint64_t) = symbol("SLSProcessAssignToSpace");
    int cid = connection();
    if (!assign || !cid || pid <= 0) return kCGErrorNotImplemented;
    return assign(cid, pid, sid);
}
static EventHotKeyRef bindings[wahooKeyCapacity];
int bindKey(int key, int mods, int index) {
    if (index < 0 || index >= wahooKeyCapacity || bindings[index]) return paramErr;
    EventHotKeyID ident = {'Waho', (UInt32)index};
    return RegisterEventHotKey(key, mods, ident, GetApplicationEventTarget(), 0, &bindings[index]);
}
void unbindKey(int index) {
    if (index < 0 || index >= wahooKeyCapacity || !bindings[index]) return;
    UnregisterEventHotKey(bindings[index]);
    bindings[index] = NULL;
}
static void (*action)(int);
static OSStatus pressed(EventHandlerCallRef handler, EventRef event, void *context) {
    EventHotKeyID key;
    if (GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(key),NULL,&key)) return eventNotHandledErr;
    if (key.signature != 'Waho' || key.id >= wahooKeyCapacity) return eventNotHandledErr;
    action(key.id);
    return noErr;
}
int listenKeys(void (*callback)(int)) {
    action = callback;
    EventTypeSpec spec = {kEventClassKeyboard,kEventHotKeyPressed};
    return InstallApplicationEventHandler(pressed,1,&spec,NULL,NULL);
}

// Read WindowServer geometry without taking a screenshot. Zero is a valid
// square corner. Missing metadata leaves the outline at its default radius.
NSNumber *windowCornerRadius(uint32_t wid) {
    CFTypeRef (*query)(int, CFArrayRef, int) = symbol("SLSWindowQueryWindows");
    CFTypeRef (*windows)(CFTypeRef) = symbol("SLSWindowQueryResultCopyWindows");
    bool (*advance)(CFTypeRef) = symbol("SLSWindowIteratorAdvance");
    CFArrayRef (*radii)(CFTypeRef) = symbol("SLSWindowIteratorGetCornerRadii");
    int cid = connection();
    if (!cid || !wid || !query || !windows || !advance || !radii) return nil;
    CFTypeRef result = query(cid, (__bridge CFArrayRef)@[@(wid)], 1);
    if (!result) return nil;
    CFTypeRef iterator = windows(result);
    NSNumber *radius = nil;
    if (iterator && advance(iterator)) {
        NSArray *values = CFBridgingRelease(radii(iterator));
        if (values.count == 4 && [values.firstObject isKindOfClass:NSNumber.class]) {
            radius = values.firstObject;
            for (id value in values) {
                if (![radius isEqual:value]) radius = nil;
            }
        }
    }
    if (iterator) CFRelease(iterator);
    CFRelease(result);
    return radius;
}
