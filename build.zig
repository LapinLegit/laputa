// This is free and unencumbered software released into the public domain.
//
// Anyone is free to copy, modify, publish, use, compile, sell, or
// distribute this software, either in source code form or as a compiled
// binary, for any purpose, commercial or non-commercial, and by any
// means.
//
// In jurisdictions that recognize copyright laws, the author or authors
// of this software dedicate any and all copyright interest in the
// software to the public domain. We make this dedication for the benefit
// of the public at large and to the detriment of our heirs and
// successors. We intend this dedication to be an overt act of
// relinquishment in perpetuity of all present and future rights to this
// software under copyright law.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
// EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
// IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
// OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
// ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
// OTHER DEALINGS IN THE SOFTWARE.
//
// For more information, please refer to <https://unlicense.org/>

pub fn build(b: *std.Build) void {
    const _target = b.standardTargetOptions(.{});
    const _optimize = b.standardOptimizeOption(.{});

    const _exe_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = _target,
        .optimize = _optimize,
        .link_libc = true,
        .link_libcpp = false,

        // It seems using `std.Progress` requires the program NOT to be single
        // threaded.
        .single_threaded = false,

        .strip = _optimize != .Debug,
        .valgrind = _optimize == .Debug,
        .pic = true,
    });

    const _exe = b.addExecutable(.{
        .name = "laputa",
        .root_module = _exe_module,

        // https://github.com/ziglang/zig/issues/12010#issuecomment-2127242767
        .linkage = .dynamic,
    });

    b.installArtifact(_exe);

    _exe.pie = b.option(
        bool,
        "pie",
        "Enable/disable position-independent executable (default: true)",
    ) orelse true;

    // https://github.com/ziglang/zig/issues/22775
    // _exe_module.addAnonymousImport("build.zig.zon", .{
    //     .root_source_file = b.path("build.zig.zon"),
    //     .target = _target,
    //     .optimize = _optimize,
    // });

    const _dependency_args = .{
        .target = _target,
        .optimize = _optimize,
    };

    _exe_module.addImport("clap", b.dependency(
        "clap",
        _dependency_args,
    ).module("clap"));

    _exe_module.addCSourceFile(.{
        .file = b.dependency(
            "sqlite",
            .{},
        ).path("sqlite3.c"),
        .language = .c,
        .flags = &.{
            "-std=c99",
            "-DSQLITE_DQS=0",
            "-DSQLITE_DEFAULT_MEMSTATUS=0",
            "-DSQLITE_LIKE_DOESNT_MATCH_BLOBS",
            "-DSQLITE_MAX_EXPR_DEPTH=0",
            "-DSQLITE_OMIT_DECLTYPE",
            "-DSQLITE_OMIT_DEPRECATED",
            "-DSQLITE_OMIT_PROGRESS_CALLBACK",
            "-DSQLITE_OMIT_SHARED_CACHE",
            "-DSQLITE_USE_ALLOCA",
            "-DSQLITE_OMIT_AUTOINIT",
            "-DSQLITE_STRICT_SUBTYPE=1",
        },
    });

    _exe_module.addImport("zeit", b.dependency(
        "zeit",
        _dependency_args,
    ).module("zeit"));

    _exe_module.addImport("ziglang_set", b.dependency(
        "ziglang_set",
        _dependency_args,
    ).module("ziglangSet"));

    const _run_cmd = b.addRunArtifact(_exe);
    _run_cmd.step.dependOn(b.getInstallStep());

    if (b.args) |_args|
        _run_cmd.addArgs(_args);

    const _run_step = b.step("run", "Run the application");
    _run_step.dependOn(&_run_cmd.step);

    const _exe_unit_tests = b.addTest(.{
        .root_module = _exe_module,
    });

    const _run_exe_unit_tests = b.addRunArtifact(_exe_unit_tests);

    const _test_step = b.step("test", "Run unit tests");
    _test_step.dependOn(&_run_exe_unit_tests.step);
}

const std = @import("std");
