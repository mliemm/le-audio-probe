#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <objc/runtime.h>

@interface CBCentralManager (PrivateLEAudio)
- (void)registerLEAudioClient;
- (void)startLEAudioXPC;
- (void)createXPCForLEAudio;
- (NSArray *)audioSessions;
- (void)setLeAudioEventHandler:(void (^)(id))handler;
@end

static id ivarValue(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable([obj class], name);
    return iv ? object_getIvar(obj, iv) : nil;
}

static void listPrivateAPI(void) {
    const char *names[] = {"CBCentralManager", "CBPeripheral", "CBLEAudioSessionInfo", NULL};
    for (int n = 0; names[n]; n++) {
        Class cls = NSClassFromString([NSString stringWithUTF8String:names[n]]);
        if (!cls) continue;
        unsigned int count = 0;
        Method *ms = class_copyMethodList(cls, &count);
        printf("\n%s LE Audio surface:\n", names[n]);
        for (unsigned int i = 0; i < count; i++) {
            const char *s = sel_getName(method_getName(ms[i]));
            if (strcasestr(s, "leaudio") || strcasestr(s, "audioSession") ||
                strcasestr(s, "volume") || strcasestr(s, "microphone") ||
                strcasestr(s, "preset") || strcasestr(s, "iso"))
                printf("  %s\n", s);
        }
        free(ms);
    }
}

@interface Probe : NSObject <CBCentralManagerDelegate>
@property (nonatomic, strong) CBCentralManager *central;
@property (nonatomic, assign) BOOL done;
@end

@implementation Probe
- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    printf("\nbluetooth state: %ld\n", (long)central.state);
    if (central.state != CBManagerStatePoweredOn) return;

    [central createXPCForLEAudio];
    id conn = ivarValue(central, "_leAudioXpcConnection");
    printf("le audio xpc connection: %s\n", conn ? "created" : "nil");
    if (!conn) {
        printf("bluetoothaudiod is dormant. It starts only when an LE Audio device connects.\n");
        self.done = YES;
        return;
    }

    [central startLEAudioXPC];
    [central registerLEAudioClient];
    [central setLeAudioEventHandler:^(id event) {
        printf("event: %s\n", [[event description] UTF8String]);
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSArray *sessions = [central audioSessions];
        printf("audio sessions: %lu\n", (unsigned long)sessions.count);
        for (id s in sessions) printf("  %s\n", [[s description] UTF8String]);
        self.done = YES;
    });
}
@end

int main(void) {
    setbuf(stdout, NULL);
    @autoreleasepool {
        printf("== LE Audio probe ==\n");
        listPrivateAPI();
        printf("\n");
        Probe *p = [Probe new];
        p.central = [[CBCentralManager alloc] initWithDelegate:p queue:dispatch_get_main_queue()];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:8];
        while (!p.done && [deadline timeIntervalSinceNow] > 0)
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        printf("\ndone\n");
    }
    return 0;
}
