//
// Created by yechentide on 2024/06/01
//

#import "LevelDBBridgeIterator.h"
#import "LevelDBBridge.h"
#import "DebugLog.h"

#import <iostream>
#import <memory>
#import "leveldb/db.h"

@implementation LevelDBBridgeIterator {
    std::unique_ptr<leveldb::Iterator> iterator;
    __weak LevelDBBridge *parentDB;
}

- (id)lockedTarget {
    LevelDBBridge *parent = parentDB;
    return parent ?: self;
}

- (id)initFromIterator:(void *)dbIterator parentDB:(LevelDBBridge *)parent {
    if (self = [super init]) {
        leveldb::Iterator* it = static_cast<leveldb::Iterator*>(dbIterator);
        iterator.reset(it);
        parentDB = parent;
        DebugLog(@"LevelDBBridgeIterator initialized.");
    }
    return self;
}

- (void)dealloc {
    [self destroy];
    DebugLog(@"LevelDBBridgeIterator deallocated.");
}

- (void)destroy {
    @synchronized ([self lockedTarget]) {
        if (iterator == nullptr) {
            return;
        }
        iterator.reset();

        // Deregister from parent DB if it still exists
        if (parentDB != nil) {
            [parentDB deregisterIterator:self];
            parentDB = nil;
        }

        DebugLog(@"leveldb::Iterator destroyed.");
    }
}

- (BOOL)isDestroyed {
    @synchronized ([self lockedTarget]) {
        return iterator == nullptr ? YES : NO;
    }
}

- (BOOL)performMove:(void (^)(leveldb::Iterator *))move error:(NSError **)error {
    @synchronized ([self lockedTarget]) {
        NSString *message = @"DB iterator is no longer available";
        if (iterator != nullptr) {
            try {
                move(iterator.get());
                const auto status = iterator->status();
                if (status.ok()) {
                    return YES;
                }
                message = @(status.ToString().c_str()) ?: @"Failed to move DB iterator";
            } catch (...) {
                iterator.reset();
                message = @"Failed to move DB iterator";
            }
        }
        if (error) {
            *error = [NSError errorWithDomain:@"LevelDBObjC"
                                         code:-1
                                     userInfo:@{NSLocalizedDescriptionKey: message}];
        }
        return NO;
    }
}

- (BOOL)seekToFirstWithError:(NSError **)error {
    return [self performMove:^(leveldb::Iterator *it) { it->SeekToFirst(); } error:error];
}

- (BOOL)seekToLastWithError:(NSError **)error {
    return [self performMove:^(leveldb::Iterator *it) { it->SeekToLast(); } error:error];
}

- (BOOL)seek:(NSData *)key error:(NSError **)error {
    return [self performMove:^(leveldb::Iterator *it) {
        const leveldb::Slice dbKey((const char *)[key bytes], [key length]);
        it->Seek(dbKey);
    } error:error];
}

- (BOOL)nextWithError:(NSError **)error {
    return [self performMove:^(leveldb::Iterator *it) {
        if (it->Valid()) {
            it->Next();
        }
    } error:error];
}

- (BOOL)prevWithError:(NSError **)error {
    return [self performMove:^(leveldb::Iterator *it) {
        if (it->Valid()) {
            it->Prev();
        }
    } error:error];
}

- (BOOL)valid {
    @synchronized ([self lockedTarget]) {
        if (iterator == nullptr) {
            return NO;
        }
        try {
            return iterator->Valid();
        } catch (...) {
            iterator.reset();
            return NO;
        }
    }
}

- (NSData *)key {
    @synchronized ([self lockedTarget]) {
        if (iterator == nullptr || !iterator->Valid()) {
            return nil;
        }
        try {
            leveldb::Slice key = iterator->key();
            return [[NSData alloc] initWithBytes:key.data() length:key.size()];
        } catch (...) {
            iterator.reset();
            return nil;
        }
    }
}

- (NSData *)value {
    @synchronized ([self lockedTarget]) {
        if (iterator == nullptr || !iterator->Valid()) {
            return nil;
        }
        try {
            leveldb::Slice value = iterator->value();
            return [[NSData alloc] initWithBytes:value.data() length:value.size()];
        } catch (...) {
            iterator.reset();
            return nil;
        }
    }
}

@end
