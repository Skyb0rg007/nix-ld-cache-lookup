/* SPDX-License-Identifier: LGPL-2.1 OR MIT */
/*
 * C Run Time support for NOLIBC
 * Copyright (C) 2023 Zhangjin Wu <falcon@tinylab.org>
 */

#ifndef _NOLIBC_CRT_H
#define _NOLIBC_CRT_H

#define __nolibc_arg_to_reg(_a)									\
	__builtin_choose_expr(__builtin_classify_type(_a) == __builtin_classify_type(NULL),	\
			      (unsigned long)(_a), (_a))

#endif /* _NOLIBC_CRT_H */
