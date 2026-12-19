//
// Created by yechentide on 2024/06/01
//

#ifndef LevelDBBridgeIterator_h
#define LevelDBBridgeIterator_h

#import <Foundation/Foundation.h>

@class LevelDBBridge;

@interface LevelDBBridgeIterator : NSObject

@property (nonatomic,readonly) BOOL isDestroyed;

- (nonnull id)initFromIterator:(void * _Nonnull)dbIterator parentDB:(nonnull LevelDBBridge *)parentDB;
- (void)destroy;

- (BOOL)seekToFirstWithError:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(seekToFirst());
- (BOOL)seekToLastWithError:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(seekToLast());
- (BOOL)seek:(nonnull NSData *)key error:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(seek(_:));
- (BOOL)nextWithError:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(next());
- (BOOL)prevWithError:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(prev());
- (BOOL)valid;
- (nullable NSData *)key;
- (nullable NSData *)value;

@end

#endif /* LevelDBBridgeIterator_h */
