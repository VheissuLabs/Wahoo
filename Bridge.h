#import <Cocoa/Cocoa.h>
uint32_t windowID(AXUIElementRef window);
NSArray *displays(void);
NSArray<NSNumber *> *spacesForWindow(uint32_t wid);
int assignProcessSpace(pid_t pid, uint64_t sid);
#import <Carbon/Carbon.h>
int bindKey(int key, int mods, int index);
int listenKeys(void (*callback)(int));
void unbindKey(int index);
