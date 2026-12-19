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

- (void)seekToFirst;
- (void)seekToLast;
- (void)seek:(nonnull NSData *)key;
- (void)next;
- (void)prev;
- (BOOL)valid;
- (nullable NSData *)key;
- (nullable NSData *)value;

@end

#endif /* LevelDBBridgeIterator_h */
