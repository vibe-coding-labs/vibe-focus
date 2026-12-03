#ifndef CSYNC_PRIMITIVES_H
#define CSYNC_PRIMITIVES_H

#include <stdatomic.h>
#include <stdint.h>

// B375：崩溃信号层的 signal-safe 同步原语（C11 atomics，Swift 无内建原子）。
//
// 场景：CrashSnapshotBuffer 的读者是 crashSignalHandler（信号上下文——NSLock
// 在信号上下文不可用：若致命信号打断正在持锁 update 的线程，handler 再取锁
// 即永久挂死 = 无崩溃取证无 re-raise）。写者是普通线程的 update（多写者，
// 内部互斥保留 NSLock；本序列号只服务「handler 免锁读」）。
//
// seqlock 语义（经典形态）：
// - 写者：update 进入时 add(+1)（seq 奇 = 写入中），离开时 add(+1)（seq 偶 =
//   完整轮次，release 序保证标量/缓冲写入先于版本可见）；
// - 读者（handler）：load_acquire 取 seq（奇 = 写入中，重试）→ 快照标量与
//   memcpy 镜像 → 重读 seq 比对（变了 = 读期间发生过写，重试）；重试上限后
//   放弃 PRE-CRASH STATE（只写信号头 + BACKTRACE，退化安全）。
// - update 写 active buffer、handler 读 inactive buffer，物理上不同缓冲；
//   序列号兜住「翻转后改写」与「读一半」两类交错。

extern _Atomic uint64_t vf_crash_seq;

static inline uint64_t vf_crash_seq_load_acquire(void) {
    return atomic_load_explicit(&vf_crash_seq, memory_order_acquire);
}

static inline void vf_crash_seq_add_release(uint64_t delta) {
    atomic_fetch_add_explicit(&vf_crash_seq, delta, memory_order_release);
}

#endif /* CSYNC_PRIMITIVES_H */
