#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "ScopeRecorder.h"

// Process-local fixture recorder over PUBLIC Objective-C methods.
// It supplies Boolean API responses; it does not create a sandbox extension.
static Class urlClass, managerClass;
static IMP oldStart, oldStop, oldExists;
static NSString *fixtureRoot;
static NSMutableDictionary<NSString *, NSMutableDictionary *> *rows;
static NSMutableArray *events;
static NSString *lastJSON;
static BOOL installed;

static NSString *keyForURL(NSURL *url) { return url.absoluteString; }
static BOOL trackedURL(NSURL *url) {
    NSString *path = url.path;
    return path && [path hasPrefix:[fixtureRoot stringByAppendingString:@"/"]];
}
static NSMutableDictionary *rowForKey(NSString *key) {
    NSMutableDictionary *row = rows[key];
    if (!row) {
        row = [@{@"attempts":@0, @"starts":@0, @"stops":@0, @"active":@0,
                 @"underflow":@0, @"validations":@0, @"granted":@NO} mutableCopy];
        rows[key] = row;
    }
    return row;
}
static void add(NSMutableDictionary *row, NSString *field, NSInteger amount) {
    row[field] = @([row[field] integerValue] + amount);
}
static void event(NSString *kind, NSString *key, NSDictionary *extra) {
    NSMutableDictionary *entry = [@{@"ordinal":@(events.count), @"kind":kind,
        @"url":key ?: @"", @"active":rowForKey(key)[@"active"]} mutableCopy];
    [entry addEntriesFromDictionary:extra ?: @{}];
    [events addObject:entry];
}
static BOOL recordStart(id self, SEL selector) {
    NSURL *url = self;
    if (!trackedURL(url)) return ((BOOL (*)(id, SEL))oldStart)(self, selector);
    NSString *key = keyForURL(url);
    NSMutableDictionary *row = rowForKey(key);
    add(row, @"attempts", 1);
    BOOL granted = [row[@"granted"] boolValue];
    if (granted) { add(row, @"starts", 1); add(row, @"active", 1); }
    event(granted ? @"start" : @"deny", key, nil);
    return granted;
}
static void recordStop(id self, SEL selector) {
    NSURL *url = self;
    if (!trackedURL(url)) { ((void (*)(id, SEL))oldStop)(self, selector); return; }
    NSString *key = keyForURL(url);
    NSMutableDictionary *row = rowForKey(key);
    add(row, @"stops", 1);
    if ([row[@"active"] integerValue] > 0) add(row, @"active", -1);
    else add(row, @"underflow", 1);
    event(@"stop", key, nil);
}
static BOOL recordExists(id self, SEL selector, NSString *path, BOOL *isDirectory) {
    NSURL *url = [NSURL fileURLWithPath:path];
    BOOL tracked = trackedURL(url);
    NSString *key = keyForURL(url);
    // Observe the original FileManager query. Never substitute its filesystem result.
    BOOL result = ((BOOL (*)(id, SEL, NSString *, BOOL *))oldExists)(self, selector, path, isDirectory);
    if (tracked) {
        add(rowForKey(key), @"validations", 1);
        event(@"validate", key, @{@"exists":@(result),
            @"isDirectory":@(result && isDirectory && *isDirectory)});
    }
    return result;
}
static IMP replace(Class cls, SEL selector, IMP newIMP) {
    Method inherited = class_getInstanceMethod(cls, selector);
    if (!inherited) return NULL;
    IMP original = method_getImplementation(inherited);
    if (!class_addMethod(cls, selector, newIMP, method_getTypeEncoding(inherited))) {
        method_setImplementation(class_getInstanceMethod(cls, selector), newIMP);
    }
    return original;
}
int32_t FPInstall(const char *rootPath) {
    if (installed) return 0;
    fixtureRoot = [NSString stringWithUTF8String:rootPath];
    rows = [NSMutableDictionary dictionary]; events = [NSMutableArray array];
    NSURL *sample = [NSURL fileURLWithPath:[fixtureRoot stringByAppendingPathComponent:@"probe"]];
    urlClass = object_getClass(sample);
    managerClass = object_getClass(NSFileManager.defaultManager);
    if (!class_getInstanceMethod(urlClass, @selector(startAccessingSecurityScopedResource)) ||
        !class_getInstanceMethod(urlClass, @selector(stopAccessingSecurityScopedResource)) ||
        !class_getInstanceMethod(managerClass, @selector(fileExistsAtPath:isDirectory:))) return 0;
    oldStart = replace(urlClass, @selector(startAccessingSecurityScopedResource), (IMP)recordStart);
    oldStop = replace(urlClass, @selector(stopAccessingSecurityScopedResource), (IMP)recordStop);
    oldExists = replace(managerClass, @selector(fileExistsAtPath:isDirectory:), (IMP)recordExists);
    installed = oldStart && oldStop && oldExists;
    return installed ? 1 : 0;
}
int32_t FPUninstall(void) {
    if (!installed) return 0;
    method_setImplementation(class_getInstanceMethod(urlClass, @selector(startAccessingSecurityScopedResource)), oldStart);
    method_setImplementation(class_getInstanceMethod(urlClass, @selector(stopAccessingSecurityScopedResource)), oldStop);
    method_setImplementation(class_getInstanceMethod(managerClass, @selector(fileExistsAtPath:isDirectory:)), oldExists);
    BOOL restored = method_getImplementation(class_getInstanceMethod(urlClass, @selector(startAccessingSecurityScopedResource))) == oldStart &&
        method_getImplementation(class_getInstanceMethod(urlClass, @selector(stopAccessingSecurityScopedResource))) == oldStop &&
        method_getImplementation(class_getInstanceMethod(managerClass, @selector(fileExistsAtPath:isDirectory:))) == oldExists;
    installed = NO;
    return restored ? 1 : 0;
}
void FPConfigure(const char *urlString, int32_t granted) {
    rowForKey([NSString stringWithUTF8String:urlString])[@"granted"] = @(granted != 0);
}
int32_t FPCount(const char *urlString, const char *field) {
    return [rowForKey([NSString stringWithUTF8String:urlString])[[NSString stringWithUTF8String:field]] intValue];
}
void FPMark(const char *label, const char *urlString) {
    event([NSString stringWithUTF8String:label], [NSString stringWithUTF8String:urlString], nil);
}
const char *FPSnapshotJSON(void) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:@{@"rows":rows, @"events":events,
        @"urlClass":NSStringFromClass(urlClass), @"managerClass":NSStringFromClass(managerClass)}
        options:NSJSONWritingSortedKeys error:nil];
    lastJSON = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return lastJSON.UTF8String;
}
