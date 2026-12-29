#import <Cocoa/Cocoa.h>
uint32_t windowID(AXUIElementRef window);
NSArray *displays(void);
NSArray<NSNumber *> *spacesForWindow(uint32_t wid);
int assignProcessSpace(pid_t pid, uint64_t sid);
#import <Carbon/Carbon.h>
// Two slots per action, plus an unused index for the shortcut recorder.
enum { wahooKeyCapacity = 128 };
int bindKey(int key, int mods, int index);
int listenKeys(void (*callback)(int));
void unbindKey(int index);
NSNumber *windowCornerRadius(uint32_t wid);
