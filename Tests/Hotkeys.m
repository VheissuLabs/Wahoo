#import "Bridge.h"
#include <assert.h>

// Exercise the real Carbon handler inside this test's own event target. This
// never presses a system key or sends input to another application.
static int received = -1;
static void recordKey(int index) { received = index; }

static void sendKey(UInt32 signature, UInt32 index, UInt32 kind) {
    EventRef event = NULL;
    EventHotKeyID key = { signature, index };
    assert(CreateEvent(NULL, kEventClassKeyboard, kind, GetCurrentEventTime(), 0, &event) == noErr);
    assert(SetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID,
                             sizeof(key), &key) == noErr);
    SendEventToEventTarget(event, GetApplicationEventTarget());
    ReleaseEvent(event);
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        assert(listenKeys(recordKey) == noErr);
        assert(bindKey(0,0,-1) == paramErr);
        assert(bindKey(0,0,wahooKeyCapacity) == paramErr);
        unbindKey(-1);
        unbindKey(wahooKeyCapacity);
        sendKey('else', 4, kEventHotKeyPressed);
        sendKey('Waho', wahooKeyCapacity, kEventHotKeyPressed);
        assert(received == -1);
        for (int i = 0; i < wahooKeyCapacity; ++i) {
            sendKey('Waho', i, kEventHotKeyPressed);
            assert(received == i);
        }
        sendKey('Waho', 42, kEventHotKeyReleased);
        assert(received == wahooKeyCapacity - 1);
        puts("Carbon hotkey handler checks passed");
    }
}
