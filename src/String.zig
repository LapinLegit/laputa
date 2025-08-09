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

array_list: std.ArrayListUnmanaged(u8) = .{},

pub fn initCapacity(p_allocator: std.mem.Allocator, p_capacity: usize) Error!Self {
    return .{ .array_list = try .initCapacity(p_allocator, p_capacity) };
}

pub fn deinit(self: *Self, p_allocator: std.mem.Allocator) void {
    self.array_list.clearAndFree(p_allocator);
}

pub fn append(self: *Self, p_allocator: std.mem.Allocator, p_text: []const u8) Error!void {
    try self.array_list.appendSlice(p_allocator, p_text);
}

pub fn appendByte(self: *Self, p_allocator: std.mem.Allocator, p_byte: u8) Error!void {
    try self.array_list.append(p_allocator, p_byte);
}

pub fn clear(self: *Self) void {
    self.array_list.clearRetainingCapacity();
}

pub fn constSlice(self: Self) []const u8 {
    return self.array_list.items;
}

pub fn isEmpty(self: Self) bool {
    return self.array_list.items.len == 0;
}

pub fn print(
    self: *Self,
    p_allocator: std.mem.Allocator,
    comptime p_format: []const u8,
    p_args: anytype,
) Error!void {
    try self.array_list.writer(p_allocator).print(p_format, p_args);
}

pub fn writer(self: *Self, p_allocator: std.mem.Allocator) @TypeOf(self.array_list).Writer {
    return self.array_list.writer(p_allocator);
}

const std = @import("std");

const Self = @This();
const Error = std.mem.Allocator.Error;
