#import "Visibility.h"
#import <ApplicationServices/ApplicationServices.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#import <string.h>

// Runtime-only surface. These classes do not form part of the public SDK.
@protocol FBConfig <NSObject>
- (instancetype)initWithAllowedSystemItems:(NSArray<NSNumber *> *)items
                 allowedBundleIdentifiers:(NSArray<NSString *> *)bundles;
@end
@protocol FBToken <NSObject>
- (void)activateWithConfiguration:(id)config completionHandler:(void (^)(NSError *))completion;
- (void)invalidate;
@end

static Class settingsClass, sessionClass;
static id<FBToken> live, pending;
static NSUInteger revision;

static BOOL matches(Class cls, SEL selector, const char *types) {
    Method m = class_getInstanceMethod(cls, selector);
    if (!m || method_getNumberOfArguments(m) != strlen(types) + 1) return NO;
    char buffer[64] = {0};
    method_getReturnType(m, buffer, sizeof buffer);
    if (*buffer != types[0]) return NO;
    for (unsigned i = 1; types[i]; ++i) {
        method_getArgumentType(m, i + 1, buffer, sizeof buffer);
        if (*buffer != types[i]) return NO;
    }
    return YES;
}

BOOL FBAvailable(void) {
    static dispatch_once_t once;
    static BOOL ok;
    dispatch_once(&once, ^{
        if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 27) return;
        if (!dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore",
                    RTLD_LOCAL | RTLD_LAZY)) return;
        settingsClass = NSClassFromString(@"MBAssessmentModeConfiguration");
        sessionClass = NSClassFromString(@"MBAssessmentModeAssertion");
        ok = settingsClass && sessionClass &&
             matches(settingsClass, @selector(initWithAllowedSystemItems:allowedBundleIdentifiers:), "@@@") &&
             matches(sessionClass, @selector(activateWithConfiguration:completionHandler:), "v@@") &&
             matches(sessionClass, @selector(invalidate), "v");
    });
    return ok;
}

static void finish(id<FBToken> token) {
    @try { [token invalidate]; }
    @catch (NSException *exception) { NSLog(@"FoldBar: %@", exception.name); }
}

// Every state change and callback here is serialized on the main queue.
void FBRelease(void) {
    ++revision;
    finish(pending); pending = nil;
    finish(live); live = nil;
}

static void resolve(NSUInteger stamp, BOOL success, void (^result)(BOOL)) {
    if (revision != stamp) return;
    if (success && pending) {
        ++revision;
        id<FBToken> old = live;
        live = pending;
        pending = nil;
        finish(old);
        result(YES);
    } else {
        FBRelease();
        result(NO);
    }
}

static NSString *ownerBundleID(void) {
    NSString *bid = NSBundle.mainBundle.bundleIdentifier;
    return bid.length > 0 ? bid : @"local.pp.FoldBar";
}

void FBApply(NSArray<NSString *> *identifiers, void (^result)(BOOL)) {
    if (!FBAvailable() || ![identifiers containsObject:ownerBundleID()]) {
        FBRelease(); result(NO); return;
    }
    const NSUInteger stamp = ++revision;
    finish(pending); pending = nil;
    @try {
        NSMutableArray *system = [NSMutableArray arrayWithCapacity:256];
        for (NSInteger n = 0; n < 256; n++) [system addObject:@(n)];
        id config = [(id<FBConfig>)[settingsClass alloc] initWithAllowedSystemItems:[system copy]
                                                          allowedBundleIdentifiers:[identifiers copy]];
        pending = [[sessionClass alloc] init];
        if (!config || !pending) { resolve(stamp, NO, result); return; }
        [pending activateWithConfiguration:config completionHandler:^(NSError *error) {
            BOOL success = error == nil;
            dispatch_async(dispatch_get_main_queue(), ^{ resolve(stamp, success, result); });
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            resolve(stamp, NO, result);
        });
    } @catch (NSException *exception) {
        resolve(stamp, NO, result);
    }
}

BOOL FBTrusted(void) { return AXIsProcessTrusted(); }
void FBRequestAccess(void) {
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
}

// Avoid guessing which button to press in a multi-item application.
BOOL FBPressSingleExtra(int pid) {
    if (!FBTrusted() || pid <= 0) return NO;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    if (!app) return NO;
    AXUIElementSetMessagingTimeout(app, 0.45f);
    CFTypeRef bar = NULL, children = NULL;
    BOOL pressed = NO;
    if (AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute, &bar) == kAXErrorSuccess &&
        bar && CFGetTypeID(bar) == AXUIElementGetTypeID()) {
        AXUIElementSetMessagingTimeout((AXUIElementRef)bar, 0.45f);
        if (AXUIElementCopyAttributeValue((AXUIElementRef)bar, kAXChildrenAttribute, &children) == kAXErrorSuccess &&
            children && CFGetTypeID(children) == CFArrayGetTypeID() && CFArrayGetCount((CFArrayRef)children) == 1) {
            AXUIElementRef extra = (AXUIElementRef)CFArrayGetValueAtIndex((CFArrayRef)children, 0);
            if (extra && CFGetTypeID(extra) == AXUIElementGetTypeID()) {
                AXUIElementSetMessagingTimeout(extra, 0.8f);
                pressed = AXUIElementPerformAction(extra, kAXPressAction) == kAXErrorSuccess;
            }
        }
    }
    if (children) CFRelease(children);
    if (bar) CFRelease(bar);
    CFRelease(app);
    return pressed;
}

NSInteger FBExtraItemCount(int pid) {
    if (!FBTrusted() || pid <= 0) return 0;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    if (!app) return 0;
    AXUIElementSetMessagingTimeout(app, 0.15f);
    CFTypeRef bar = NULL, children = NULL;
    NSInteger count = 0;
    if (AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute, &bar) == kAXErrorSuccess &&
        bar && CFGetTypeID(bar) == AXUIElementGetTypeID()) {
        AXUIElementSetMessagingTimeout((AXUIElementRef)bar, 0.15f);
        if (AXUIElementCopyAttributeValue((AXUIElementRef)bar, kAXChildrenAttribute, &children) == kAXErrorSuccess &&
            children && CFGetTypeID(children) == CFArrayGetTypeID()) {
            count = CFArrayGetCount((CFArrayRef)children);
        }
    }
    if (children) CFRelease(children);
    if (bar) CFRelease(bar);
    CFRelease(app);
    return count;
}

BOOL FBExtraItemFrame(int pid, CGRect *outRect) {
    if (!outRect || !FBTrusted() || pid <= 0) return NO;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    if (!app) return NO;
    AXUIElementSetMessagingTimeout(app, 0.2f);
    CFTypeRef bar = NULL, children = NULL;
    BOOL found = NO;
    if (AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute, &bar) == kAXErrorSuccess &&
        bar && CFGetTypeID(bar) == AXUIElementGetTypeID()) {
        AXUIElementSetMessagingTimeout((AXUIElementRef)bar, 0.2f);
        if (AXUIElementCopyAttributeValue((AXUIElementRef)bar, kAXChildrenAttribute, &children) == kAXErrorSuccess &&
            children && CFGetTypeID(children) == CFArrayGetTypeID() && CFArrayGetCount((CFArrayRef)children) >= 1) {
            AXUIElementRef extra = (AXUIElementRef)CFArrayGetValueAtIndex((CFArrayRef)children, 0);
            if (extra && CFGetTypeID(extra) == AXUIElementGetTypeID()) {
                CFTypeRef posVal = NULL, sizeVal = NULL;
                CGPoint pos = CGPointZero;
                CGSize sz = CGSizeZero;
                if (AXUIElementCopyAttributeValue(extra, kAXPositionAttribute, &posVal) == kAXErrorSuccess && posVal &&
                    AXUIElementCopyAttributeValue(extra, kAXSizeAttribute, &sizeVal) == kAXErrorSuccess && sizeVal &&
                    AXValueGetValue((AXValueRef)posVal, kAXValueTypeCGPoint, &pos) &&
                    AXValueGetValue((AXValueRef)sizeVal, kAXValueTypeCGSize, &sz) &&
                    sz.width > 0 && sz.height > 0) {
                    *outRect = CGRectMake(pos.x, pos.y, sz.width, sz.height);
                    found = YES;
                }
                if (posVal) CFRelease(posVal);
                if (sizeVal) CFRelease(sizeVal);
            }
        }
    }
    if (children) CFRelease(children);
    if (bar) CFRelease(bar);
    CFRelease(app);
    return found;
}
