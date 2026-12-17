/* SPDX-License-Identifier: LGPL-2.1 OR MIT */
/*
 * Minimal errno definitions for NOLIBC
 * Copyright (C) 2017-2022 Willy Tarreau <w@1wt.eu>
 */

/* make sure to include all global symbols */
#include "nolibc.h"

#ifndef _NOLIBC_ERRNO_H
#define _NOLIBC_ERRNO_H

#include <linux/errno.h>

#define SET_ERRNO(v) do { } while (0)
#endif /* _NOLIBC_ERRNO_H */
