Fixes applied by `.github/workflows/linux-build.yml` to the upstream source before the Linux build.
Upstream only builds & tests Windows, these fix Linux only build errors.
A patch that is already in upstream (applies in reverse) is skipped.

* `0001-cambi-int64-max.patch`: `std::int64_t` is `long` on Linux but `long long` on Windows,
  so `std::max(int64, 0LL)` has conflicting argument types.
* `0002-optional-value-or-error.patch`: `std::optional<Error>::value_or({...})` with a braced list
  only compiles with the MSVC STL (its `value_or` defaults the argument type), libstdc++ needs `Error{...}`.
