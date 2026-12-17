#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
NS_ASSUME_NONNULL_BEGIN
BOOL FBAvailable(void);
void FBApply(NSArray<NSString *> *identifiers, void (^result)(BOOL));
void FBRelease(void);
BOOL FBTrusted(void);
void FBRequestAccess(void);
BOOL FBPressSingleExtra(int pid);
NSInteger FBExtraItemCount(int pid);
BOOL FBExtraItemFrame(int pid, CGRect *outRect);
NS_ASSUME_NONNULL_END
