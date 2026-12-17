/* SPDX-License-Identifier: LGPL-2.1 OR MIT */
/*
 * NOLIBC compiler support header
 * Copyright (C) 2023 Thomas Weißschuh <linux@weissschuh.net>
 */
#ifndef _NOLIBC_COMPILER_H
#define _NOLIBC_COMPILER_H

/*
 * Helper for 32-bit machines where a 64-bit syscall arg needs to be split into
 * two 32-bit parts while making sure the order of the low/high parts are correct
 * for the endianness:
 * __NOLIBC_LLARGPART(x, 0), __NOLIBC_LLARGPART(x, 1)
 */
#define __NOLIBC_LLARGPART(_arg, _part) \
	(((union { long long ll; long l[2]; }) { .ll = _arg }).l[_part])

#endif /* _NOLIBC_COMPILER_H */
