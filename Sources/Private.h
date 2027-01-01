#import <Foundation/Foundation.h>
// Приватный API CoreBrightness (класс KeyboardBrightnessClient).
// Описан протоколом, чтобы не линковаться с фреймворком: класс ищем в рантайме.
@protocol KBClient <NSObject>
- (nullable NSArray<NSNumber *> *)copyKeyboardBacklightIDs;   // nil на маках без подсветки
- (BOOL)isKeyboardBuiltIn:(uint64_t)k NS_SWIFT_NAME(isBuiltIn(_:));
- (float)brightnessForKeyboard:(uint64_t)k NS_SWIFT_NAME(brightness(_:));
- (float)backlightLevelForKeyboard:(uint64_t)k NS_SWIFT_NAME(level(_:));
- (BOOL)isAutoBrightnessEnabledForKeyboard:(uint64_t)k NS_SWIFT_NAME(isAuto(_:));
- (BOOL)enableAutoBrightness:(BOOL)e forKeyboard:(uint64_t)k NS_SWIFT_NAME(setAuto(_:_:));
- (BOOL)setBrightness:(float)b fadeSpeed:(int)f commit:(BOOL)c forKeyboard:(uint64_t)k NS_SWIFT_NAME(fade(_:ms:commit:_:));
- (BOOL)setBrightness:(float)b forKeyboard:(uint64_t)k NS_SWIFT_NAME(setBrightness(_:_:));
@end

/// AVAudioEngine при смене наушников бросает исключения Objective-C, которые Swift не ловит.
static inline BOOL catching(void (NS_NOESCAPE ^_Nonnull block)(void)) {
    @try { block(); return YES; } @catch (NSException *e) { return NO; }
}
