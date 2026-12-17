project(
  'nix_cache_lookup',
  'c',
  version: '0.2.0',
  default_options: ['c_std=gnu11', 'warning_level=2', 'optimization=2'],
)

shared_library(
  'nix_cache_lookup',
  'nix_cache_lookup.c',
  include_directories: include_directories('nolibc', is_system: true),
  c_args: [
    '-ffreestanding',
    '-fno-stack-protector',
    '-DNOLIBC_NO_RUNTIME',
    '-DNOLIBC_IGNORE_ERRNO',
  ],
  link_args: [
    '-nostdlib',
    '-Wl,--version-script=' + meson.current_source_dir() / 'nix_cache_lookup.map',
  ],
  link_depends: 'nix_cache_lookup.map',
  install: true,
)
