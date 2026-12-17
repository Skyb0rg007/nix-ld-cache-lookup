/* SPDX-License-Identifier: LGPL-2.1 OR MIT */
/*
 * Syscall definitions for NOLIBC (those in man(2))
 * Copyright (C) 2017-2021 Willy Tarreau <w@1wt.eu>
 */

/* make sure to include all global symbols */
#include "nolibc.h"

#ifndef _NOLIBC_SYS_H
#define _NOLIBC_SYS_H

#include "std.h"

#include <linux/unistd.h>
#include <linux/fcntl.h> /* for O_* and AT_* */

#include "errno.h"
#include "stdarg.h"
#include "types.h"

/* Syscall return helper: takes the syscall value in argument and checks for an
 * error in it. This may only be used with signed returns (int or long), but
 * not with pointers. An error is any value < 0. When an error is encountered,
 * -ret is set into errno and -1 is returned. Otherwise the returned value is
 * passed as-is with its type preserved.
 */

#define __sysret(arg)							\
({									\
	__typeof__(arg) __sysret_arg = (arg);				\
	(__sysret_arg < 0)                              /* error ? */	\
		? (({ SET_ERRNO(-__sysret_arg); }), -1) /* ret -1 with errno = -arg */ \
		: __sysret_arg;                         /* return original value */ \
})

static __attribute__((unused))
int _sys_close(int fd)
{
	return __nolibc_syscall1(__NR_close, fd);
}

static __attribute__((unused))
int close(int fd)
{
	return __sysret(_sys_close(fd));
}

#ifndef _sys_pread
static __attribute__((unused))
ssize_t _sys_pread(int fd, void *buf, size_t count, off_t offset)
{
#if __NOLIBC_BITS_PER_SYSCALL_ARG == 64
	return __nolibc_syscall4(__NR_pread64, fd, buf, count, offset);
#elif defined(__NOLIBC_PAD_64BIT_SYSCALL_ARGUMENT_PAIR)
	return __nolibc_syscall6(__NR_pread64, fd, buf, count, 0,
				 __NOLIBC_LLARGPART(offset, 0), __NOLIBC_LLARGPART(offset, 1));
#else
	return __nolibc_syscall5(__NR_pread64, fd, buf, count,
				 __NOLIBC_LLARGPART(offset, 0), __NOLIBC_LLARGPART(offset, 1));
#endif
}
#endif /* _sys_pread */

static __attribute__((unused))
ssize_t pread(int fd, void *buf, size_t count, off_t offset)
{
	return __sysret(_sys_pread(fd, buf, count, offset));
}

static __attribute__((unused))
ssize_t _sys_write(int fd, const void *buf, size_t count)
{
	return __nolibc_syscall3(__NR_write, fd, buf, count);
}

static __attribute__((unused))
ssize_t write(int fd, const void *buf, size_t count)
{
	return __sysret(_sys_write(fd, buf, count));
}

#endif /* _NOLIBC_SYS_H */
