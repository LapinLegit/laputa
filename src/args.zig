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

pub const params = [_]clap.Param(enum {
    OutputPath,
    UserToken,
    SaveAccountJSON,
    NoSaveAccountJSON,
    Positional,
    Help,
    Version,
}){
    .{
        .id = .OutputPath,
        .names = .{ .short = 'o', .long = "output-path" },
        .takes_value = .one,
    },
    .{
        .id = .UserToken,
        .names = .{ .short = 'u', .long = "user-token" },
        .takes_value = .one,
    },
    .{
        .id = .SaveAccountJSON,
        .names = .{ .long = "save-account-json" },
    },
    .{
        .id = .NoSaveAccountJSON,
        .names = .{ .long = "no-save-account-json" },
    },
    .{ .id = .Positional },
    .{
        .id = .Help,
        .names = .{ .short = 'h', .long = "help" },
    },
    .{
        .id = .Version,
        .names = .{ .long = "version" },
    },
};

pub fn printHelp(p_arg0: []const u8) void {
    std.io.getStdOut().writer().print(
        \\usage: {s} [options] username@website.name
        \\
        \\Options:
        \\  -o, --output-path=PATH      Specify the directory in which files should be
        \\                              stored (default: cwd)
        \\      --save-account-json
        \\      --no-save-account-json
        \\  -u, --user-token=STRING     Specify your account's user token for an
        \\                              authorized access
        \\  -h, --help                  Print this help usage
        \\      --version               Print this application's version
        \\
    , .{
        if (p_arg0.len > 0) p_arg0 else "laputa",
    }) catch {};
}

pub fn printVersion() void {
    std.io.getStdOut().writer().print(
        \\laputa version 0.1.0
        \\
    , .{}) catch {};
}

const std = @import("std");

const clap = @import("clap");
