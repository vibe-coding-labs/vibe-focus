// B375：seqlock 序列号的唯一定义点（头文件 extern 声明，全局单实例——
// 保证 Swift 各编译单元与 C 侧看到同一序列号）。
#include "csync_primitives.h"

_Atomic uint64_t vf_crash_seq = 0;
