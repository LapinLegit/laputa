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

pub fn main() u8 {
    const _writer = std.io.getStdErr().writer();

    var _old_sigint_action: if (builtin.os.tag == .linux) std.os.linux.Sigaction else void = undefined;
    var _old_sigterm_action: if (builtin.os.tag == .linux) std.os.linux.Sigaction else void = undefined;

    if (builtin.os.tag == .linux) {
        const _mask = comptime b: {
            var _mask = std.os.linux.empty_sigset;
            std.os.linux.sigaddset(&_mask, std.os.linux.SIG.INT);
            std.os.linux.sigaddset(&_mask, std.os.linux.SIG.QUIT);
            std.os.linux.sigaddset(&_mask, std.os.linux.SIG.TERM);
            break :b _mask;
        };

        const _sigaction = std.os.linux.Sigaction{
            .handler = .{ .handler = &handleSignal },
            .mask = _mask,
            .flags = 0,
        };

        if (0 != std.os.linux.sigaction(std.os.linux.SIG.INT, &_sigaction, &_old_sigint_action))
            _writer.print("Unable to catch SIGINT\n", .{}) catch {};

        if (0 != std.os.linux.sigaction(std.os.linux.SIG.TERM, &_sigaction, &_old_sigterm_action))
            _writer.print("Unable to catch SIGTERM\n", .{}) catch {};
    }

    if (builtin.os.tag == .windows)
        _ = std.io.getStdErr().getOrEnableAnsiEscapeSupport();

    var debug_allocator = if (builtin.mode == .Debug) DebugAllocator.init else {};

    const _allocator = switch (builtin.mode) {
        .Debug => debug_allocator.allocator(),
        .ReleaseFast => std.heap.smp_allocator,
        else => std.heap.page_allocator,
    };

    var _ret: u8 = 0;

    {
        defer if (builtin.mode == .Debug) {
            _ = debug_allocator.deinit();
        };

        timezone = zeit.local(_allocator, null) catch zeit.utc;
        defer timezone = zeit.utc;
        defer timezone.deinit();

        laputa(_allocator) catch |_err| {
            _ret = 1;

            switch (_err) {
                error.InvalidUsername => {
                    std.log.err("Invalid username; it must be in the format of 'username@website.name'", .{});
                },
                error.ParsingJson => {
                    std.log.err("Invalid JSON detected", .{});
                },
                else => {},
            }

            std.log.err("{s}", .{@errorName(_err)});

            if (@errorReturnTrace()) |_trace|
                std.debug.dumpStackTrace(_trace.*);
        };
    }

    if (builtin.os.tag == .linux) {
        if (signal_interrupted) {
            const _pid = std.os.linux.getpid();

            if (signal_flag.sigint) {
                _writer.print("Program interrupted (SIGINT)\n", .{}) catch {};
                _ = std.os.linux.sigaction(std.os.linux.SIG.INT, &_old_sigint_action, null);
                _ = std.os.linux.kill(_pid, std.os.linux.SIG.INT);
            }

            if (signal_flag.sigterm) {
                _writer.print("Program interrupted (SIGTERM)\n", .{}) catch {};
                _ = std.os.linux.sigaction(std.os.linux.SIG.TERM, &_old_sigterm_action, null);
                _ = std.os.linux.kill(_pid, std.os.linux.SIG.TERM);
            }
        }
    }

    return _ret;
}

const Error = std.mem.Allocator.Error ||
    std.http.Client.Request.WaitError ||
    std.http.Client.Request.ReadError || error{
    ParsingArgs,
    Overflow,
    InvalidUsername,
    InvalidURL,
    BadResponseStatus,
    ParsingJson,
    BadRequest,
    BadResponse,
    Sql,
};

fn laputa(p_allocator: std.mem.Allocator) Error!void {
    var _output_path = String{};
    defer _output_path.deinit(p_allocator);

    var _user_token = std.BoundedArray(u8, 128){};
    var _positional_arg = std.BoundedArray(u8, 512){};
    var _save_account_json = true;

    var _service = Service.Mastodon;

    {
        var _iter = switch (builtin.os.tag) {
            .wasi, .windows => try std.process.ArgIterator.initWithAllocator(p_allocator),
            else => std.process.ArgIterator.init(),
        };

        defer _iter.deinit();

        const _arg0 = _iter.next() orelse "laputa";

        var _diagnostic = clap.Diagnostic{};

        var _parser = clap.streaming.Clap(@TypeOf(args.params[0].id), @TypeOf(_iter)){
            .params = &args.params,
            .iter = &_iter,
            .diagnostic = &_diagnostic,
        };

        while (_parser.next() catch |_err| {
            var _buffer: [512]u8 = undefined;
            var _fbs = std.io.fixedBufferStream(&_buffer);

            _diagnostic.report(_fbs.writer(), _err) catch {};

            // Remove the newline character.
            _fbs.seekBy(-1) catch unreachable;

            std.log.err("{s}", .{_fbs.getWritten()});
            std.log.info("Try 'laputa --help' for more information", .{});
            return error.ParsingArgs;
        }) |_arg| switch (_arg.param.id) {
            .OutputPath => {
                if (_arg.value.?.len > 0) {
                    _output_path.clear();
                    try _output_path.append(p_allocator, _arg.value.?);
                }
            },
            .UserToken => {
                if (_arg.value.?.len > 0) {
                    _user_token.clear();
                    try _user_token.appendSlice(_arg.value.?);
                }
            },
            .SaveAccountJSON => _save_account_json = true,
            .NoSaveAccountJSON => _save_account_json = false,
            .Positional => {
                if (_arg.value.?.len > 0) {
                    if (_positional_arg.len == 0)
                        try _positional_arg.appendSlice(_arg.value.?);
                }
            },
            .Help => {
                args.printHelp(_arg0);
                return;
            },
            .Version => {
                args.printVersion();
                return;
            },
        };
    }

    if (_positional_arg.len == 0) return error.InvalidUsername;

    var _user_name: []const u8 = undefined;
    var _user_name_id: []const u8 = undefined;
    var _instance_name: []const u8 = undefined;

    // The positional argument must be either:
    //  - username@website.name, or
    //  - @username@website.name
    {
        const _delimiter_count = std.mem.count(u8, _positional_arg.constSlice(), "@");

        switch (_delimiter_count) {
            1, 2 => {},
            else => return error.InvalidUsername,
        }

        var _iter = std.mem.splitScalar(u8, _positional_arg.constSlice(), '@');

        switch (_delimiter_count) {
            1 => {
                _user_name = _iter.next().?;
                _instance_name = _iter.next().?;
            },
            2 => {
                if (_iter.next().?.len != 0)
                    return error.InvalidUsername;

                _user_name = _iter.next().?;
                _instance_name = _iter.next().?;
            },
            else => unreachable,
        }
    }

    if (_user_name.len == 0 or _instance_name.len == 0)
        return error.InvalidUsername;

    var _url_buffer = String{};
    defer _url_buffer.deinit(p_allocator);

    var _auth_header_value = std.BoundedArray(u8, 256){};
    var _headers = std.BoundedArray(std.http.Header, 1){};

    var _arena_client = std.heap.ArenaAllocator.init(p_allocator);
    defer _arena_client.deinit();

    var _client = std.http.Client{ .allocator = _arena_client.allocator() };
    defer _client.deinit();

    var _response_body_buffer = try String.initCapacity(
        p_allocator,
        4_194_304, // Pre-allocate 4 MiB
    );
    defer _response_body_buffer.deinit(p_allocator);

    var _arena = std.heap.ArenaAllocator.init(p_allocator);
    defer _arena.deinit();

    var _fifo: std.fifo.LinearFifo(u8, .{ .Static = 4_096 }) = .init();
    defer _fifo.deinit();

    var _header_buffer: [4_096]u8 = undefined;
    var _request: std.http.Client.Request = undefined;

    // It would be nice if there is a timeout option.
    //
    // https://github.com/ziglang/zig/issues/19029
    var _request_options = std.http.Client.RequestOptions{
        .server_header_buffer = &_header_buffer,
    };

    {
        // Despite `/api/v1/instance` being deprecated by Mastodon, it is still
        // being used by it and Pleroma.
        //
        // In fact, Akkoma doesn't seem to support `/api/v2/instance` just yet.
        try _url_buffer.print(p_allocator, "https://{s}/api/v1/instance", .{_instance_name});

        const _uri = std.Uri.parse(_url_buffer.constSlice()) catch {
            std.log.err("Failed to parse URL '{s}'", .{_url_buffer.constSlice()});
            return error.InvalidURL;
        };

        if (signal_interrupted) return;
        _request = try _client.open(.GET, _uri, _request_options);

        defer _ = _arena_client.reset(.retain_capacity);
        defer _url_buffer.clear();
        defer _request.deinit();

        try _request.send();
        try _request.wait();

        if (_request.response.status != .ok) {
            std.log.err("Failed to connect ({?s})", .{_request.response.status.phrase()});
            return error.BadResponseStatus;
        }

        try _fifo.pump(_request.reader(), _response_body_buffer.writer(p_allocator));
        defer _response_body_buffer.clear();

        const _parsed_json = std.json.parseFromSlice(
            Instance,
            _arena.allocator(),
            _response_body_buffer.constSlice(),
            json_parse_options,
        ) catch |_err| {
            if (_err == error.OutOfMemory) return error.OutOfMemory;
            std.log.err("{s}", .{@errorName(_err)});
            return error.ParsingJson;
        };

        defer _ = _arena.reset(.retain_capacity);
        defer _parsed_json.deinit();

        const _instance = &_parsed_json.value;

        b: {
            if (_instance.version.len == 0) break :b;

            const _compatible_str = "(compatible; ";

            var _index = std.mem.indexOf(u8, _instance.version, _compatible_str) orelse break :b;
            _index = try std.math.add(usize, _index, _compatible_str.len);

            if (std.mem.startsWith(u8, _instance.version[_index..], "Pleroma"))
                _service = .Pleroma
            else if (std.mem.startsWith(u8, _instance.version[_index..], "Akkoma"))
                _service = .Akkoma;
        }
    }

    var _total_statuses: i64 = undefined;

    var _user_name_id_buffer = String{};
    defer _user_name_id_buffer.deinit(p_allocator);

    b: {
        switch (_service) {
            .Pleroma,
            .Akkoma,
            => {
                if (_user_token.len > 0) break :b;

                try _url_buffer.print(p_allocator, "https://{s}/api/v1/accounts/{s}", .{
                    _instance_name,
                    _user_name,
                });
            },
            .Mastodon,
            => {
                try _url_buffer.print(p_allocator, "https://{s}/api/v1/accounts/lookup?acct={s}", .{
                    _instance_name,
                    _user_name,
                });
            },
        }

        const _uri = std.Uri.parse(_url_buffer.constSlice()) catch unreachable;

        if (signal_interrupted) return;
        _request = try _client.open(.GET, _uri, _request_options);

        defer _ = _arena_client.reset(.retain_capacity);
        defer _url_buffer.clear();
        defer _request.deinit();

        try _request.send();
        try _request.wait();

        if (_request.response.status != .ok) {
            std.log.err("Failed to connect ({?s})", .{_request.response.status.phrase()});
            return error.BadResponseStatus;
        }

        try _fifo.pump(_request.reader(), _response_body_buffer.writer(p_allocator));
        defer _response_body_buffer.clear();

        const _parsed_json = std.json.parseFromSlice(
            Account,
            _arena.allocator(),
            _response_body_buffer.constSlice(),
            json_parse_options,
        ) catch |_err| {
            if (_err == error.OutOfMemory) return error.OutOfMemory;
            std.log.err("{s}", .{@errorName(_err)});
            return error.ParsingJson;
        };

        defer _ = _arena.reset(.retain_capacity);
        defer _parsed_json.deinit();

        const _account = &_parsed_json.value;
        if (_account.id.len == 0) return error.InvalidUsername;

        _total_statuses = _account.statuses_count;

        switch (_service) {
            .Mastodon,
            => {
                try _user_name_id_buffer.append(p_allocator, _account.id);
                _user_name_id = _user_name_id_buffer.constSlice();
            },
            .Pleroma,
            .Akkoma,
            => _user_name_id = _user_name,
        }

        c: {
            if (signal_interrupted) return;
            if (!_save_account_json) break :c;

            saveAccountJson(
                p_allocator,
                _user_name,
                _instance_name,
                _output_path.constSlice(),
                _response_body_buffer.constSlice(),
            ) catch |_err| {
                if (_err == error.OutOfMemory) return error.OutOfMemory;
                std.log.warn("Unable to save account information to a JSON file", .{});
                std.log.warn("{s}", .{@errorName(_err)});
            };
        }
    }

    if (_user_token.len > 0) {
        try _url_buffer.print(p_allocator, "https://{s}/api/v1/accounts/verify_credentials", .{_instance_name});

        _auth_header_value.writer().print("Bearer {s}", .{_user_token.constSlice()}) catch unreachable;
        _headers.append(.{ .name = "Authorization", .value = _auth_header_value.constSlice() }) catch unreachable;
        _request_options.extra_headers = _headers.constSlice();

        const _uri = std.Uri.parse(_url_buffer.constSlice()) catch unreachable;

        if (signal_interrupted) return;
        _request = try _client.open(.GET, _uri, _request_options);

        defer _ = _arena_client.reset(.retain_capacity);
        defer _url_buffer.clear();
        defer _request.deinit();

        try _request.send();
        try _request.wait();

        if (_request.response.status != .ok) {
            std.log.err("Failed to connect ({?s})", .{_request.response.status.phrase()});
            return error.BadResponseStatus;
        }

        try _fifo.pump(_request.reader(), _response_body_buffer.writer(p_allocator));
        defer _response_body_buffer.clear();

        const _parsed_json = std.json.parseFromSlice(
            Account,
            _arena.allocator(),
            _response_body_buffer.constSlice(),
            json_parse_options,
        ) catch |_err| {
            if (_err == error.OutOfMemory) return error.OutOfMemory;
            std.log.err("{s}", .{@errorName(_err)});
            return error.ParsingJson;
        };

        defer _ = _arena.reset(.retain_capacity);
        defer _parsed_json.deinit();

        const _account = &_parsed_json.value;

        _total_statuses = _account.statuses_count;

        switch (_service) {
            .Mastodon,
            => {
                if (!std.mem.eql(u8, _account.id, _user_name_id))
                    return error.InvalidUsername;
            },
            .Pleroma,
            .Akkoma,
            => {},
        }

        if (!std.mem.eql(u8, _account.username, _user_name))
            return error.InvalidUsername;

        b: {
            if (signal_interrupted) return;
            if (!_save_account_json) break :b;

            saveAccountJson(
                p_allocator,
                _user_name,
                _instance_name,
                _output_path.constSlice(),
                _response_body_buffer.constSlice(),
            ) catch |_err| {
                if (_err == error.OutOfMemory) return error.OutOfMemory;
                std.log.warn("Unable to save account information to a JSON file", .{});
                std.log.warn("{s}", .{@errorName(_err)});
            };
        }
    }

    var _ret: c_int = undefined;

    _ret = sqlite3_initialize();
    if (_ret != SQLITE_OK) {
        std.log.err("Failed to initialize SQLite ({d})", .{_ret});
        return error.Sql;
    }

    defer _ = sqlite3_shutdown();

    const _db_handle = b: {
        var _db_handle: ?*sqlite3 = undefined;

        const _db_name = try std.fmt.allocPrint(
            p_allocator,
            "laputa_{s}@{s}.db",
            .{ _user_name, _instance_name },
        );
        defer p_allocator.free(_db_name);

        const _joined = try std.fs.path.joinZ(p_allocator, &.{ _output_path.constSlice(), _db_name });
        defer p_allocator.free(_joined);

        if (signal_interrupted) return;

        // Flags:
        //   - SQLITE_OPEN_READWRITE = 0x02
        //   - SQLITE_OPEN_CREATE = 0x04
        _ret = sqlite3_open_v2(_joined.ptr, &_db_handle, 2 | 4, null);
        break :b _db_handle;
    };

    if (_ret != SQLITE_OK) {
        std.log.err("Failed to create/open SQLite database ({d})", .{_ret});
        return error.Sql;
    }
    defer _ = sqlite3_close(_db_handle);

    _ = sqlite3_extended_result_codes(_db_handle, @intFromBool(true));

    for (@import("sql.zig").init_statements) |_statement| {
        var _stmt: ?*sqlite3_stmt = null;
        defer _ = sqlite3_finalize(_stmt);

        _ret = sqlite_prepare(_db_handle, &_stmt, _statement);
        if (_ret != SQLITE_OK) return error.Sql;

        _ret = sqlite3_step(_stmt);
        if (_ret != SQLITE_DONE) return error.Sql;
    }

    var _previous_status_id = String{};
    defer _previous_status_id.deinit(p_allocator);

    var _queries = comptime b: {
        var _queries = std.BoundedArray(std.http.Header, 2){};
        _queries.append(.{ .name = "max_id", .value = "" }) catch unreachable;
        _queries.append(.{ .name = "limit", .value = "40" }) catch unreachable;
        break :b _queries.buffer;
    };

    var _ids_set = Set(i64).init();
    defer _ids_set.deinit(p_allocator);

    var _json_string = String{};
    defer _json_string.deinit(p_allocator);

    var _successfully_processed_statuses_count: usize = 0;

    const _progress_node = std.Progress.start(.{
        .root_name = "laputa - saving status json...",
        .estimated_total_items = if (_total_statuses > 0) std.math.lossyCast(usize, _total_statuses) else 0,
    });
    defer _progress_node.end();

    root: while (!signal_interrupted) {
        try _url_buffer.print(p_allocator, "https://{s}/api/v1/accounts/{s}/statuses", .{
            _instance_name,
            _user_name_id,
        });

        {
            var _i: usize = 0;

            for (_queries) |_query| {
                if (_query.value.len == 0) continue;

                try _url_buffer.appendByte(p_allocator, if (_i == 0) '?' else '&');
                try _url_buffer.print(p_allocator, "{s}={s}", .{ _query.name, _query.value });
                _i += 1;
            }
        }

        defer _url_buffer.clear();
        _previous_status_id.clear();

        const _uri = std.Uri.parse(_url_buffer.constSlice()) catch unreachable;

        _request = try _client.open(.GET, _uri, _request_options);
        defer _ = _arena_client.reset(.retain_capacity);
        defer _request.deinit();

        try _request.send();
        try _request.wait();

        if (_request.response.status != .ok) {
            std.log.err("Failed to connect ({?s})", .{_request.response.status.phrase()});
            return error.BadResponse;
        }

        try _fifo.pump(_request.reader(), _response_body_buffer.writer(p_allocator));
        defer _response_body_buffer.clear();

        const _parsed_json = std.json.parseFromSlice(
            []Status,
            _arena.allocator(),
            _response_body_buffer.constSlice(),
            json_parse_options,
        ) catch |_err| {
            if (_err == error.OutOfMemory) return error.OutOfMemory;
            std.log.err("{s}", .{@errorName(_err)});
            return error.ParsingJson;
        };

        defer _ = _arena.reset(.retain_capacity);
        defer _parsed_json.deinit();

        const _statuses_length = b: {
            const _statuses_length = _parsed_json.value.len;
            if (_statuses_length == 0) break;

            break :b _statuses_length - 1;
        };

        for (_parsed_json.value, 0..) |_status, _i| {
            if (signal_interrupted) break :root;

            defer _progress_node.completeOne();

            const _reblog = b: {
                var _reblog = struct {
                    created_at: ?i64 = null,
                    edited_at: ?i64 = null,
                }{};

                if (_status.mentions.len == 0) break :b _reblog;
                if (_status.reblog == null) break :b _reblog;
                if (_status.reblog.?.created_at.len == 0) break :b _reblog;

                if (_status.reblog.?.edited_at == null or _status.reblog.?.edited_at.?.len == 0)
                    break :b _reblog;

                var _time = zeit.Time.fromISO8601(_status.reblog.?.created_at) catch break :b _reblog;
                _reblog.created_at = _time.instant().unixTimestamp();

                _time = zeit.Time.fromISO8601(_status.reblog.?.edited_at.?) catch break :b _reblog;
                _reblog.edited_at = _time.instant().unixTimestamp();
                break :b _reblog;
            };

            const _visibility_rowid: ?i64 = b: {
                if (_status.visibility.len == 0) break :b null;

                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO visibilities(name) VALUES (?)
                    \\  ON CONFLICT(name) DO UPDATE SET name = name
                    \\  RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                var _bind = SqliteBind{ .stmt = _stmt };
                _bind.bind(_status.visibility);

                _ret = sqlite3_step(_stmt);
                if (_ret != SQLITE_ROW) return error.Sql;

                break :b sqlite3_column_int64(_stmt, 0);
            };

            const _poll_rowid: ?i64 = b: {
                if (_status.poll == null) break :b null;
                const _poll = &_status.poll.?;

                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO polls(
                    \\  expires_at,
                    \\  expired,
                    \\  multiple,
                    \\  votes_count,
                    \\  voters_count,
                    \\  options,
                    \\  voted,
                    \\  own_votes
                    \\) VALUES (
                    \\  ?, ?, ?, ?, ?, ?
                    \\) RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                _json_string.clear();

                var _bind = SqliteBind{ .stmt = _stmt };
                _bind.bind(getTimestamp(_poll.expires_at));
                _bind.bind(_poll.expired);
                _bind.bind(_poll.multiple);
                _bind.bind(_poll.votes_count);
                _bind.bind(_poll.voters_count);

                if (_poll.options.len == 0)
                    _bind.bind(null)
                else {
                    try std.json.stringify(_poll.*.options, .{}, _json_string.writer(p_allocator));
                    _bind.bindBlob(_json_string.constSlice());
                }

                _bind.bind(_poll.voted);

                if (_poll.own_votes.len == 0)
                    _bind.bind(null)
                else {
                    const _current_length = _json_string.array_list.items.len;
                    try std.json.stringify(_poll.*.own_votes, .{}, _json_string.writer(p_allocator));
                    _bind.bindBlob(_json_string.array_list.items[_current_length.._json_string.array_list.items.len]);
                }

                _ret = sqlite3_step(_stmt);
                if (_ret != SQLITE_ROW) return error.Sql;

                break :b sqlite3_column_int64(_stmt, 0);
            };

            const _status_rowid = b: {
                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO statuses(
                    \\  status_id,
                    \\  uri,
                    \\  url,
                    \\  content,
                    \\  spoiler_text,
                    \\  created_at,
                    \\  edited_at,
                    \\  visibility,
                    \\  sensitive,
                    \\  reblogs_count,
                    \\  favourites_count,
                    \\  replies_count,
                    \\  in_reply_to,
                    \\  reblog_created_at,
                    \\  reblog_edited_at,
                    \\  language,
                    \\  favourited,
                    \\  reblogged,
                    \\  muted,
                    \\  bookmarked,
                    \\  pinned,
                    \\  poll
                    \\) VALUES (
                    \\  ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
                    \\  ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
                    \\  ?, ?
                    \\) RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                var _bind = SqliteBind{ .stmt = _stmt };
                _bind.bind(_status.id);
                _bind.bind(_status.uri);
                _bind.bind(_status.url);
                _bind.bind(_status.content);
                _bind.bind(_status.spoiler_text);
                _bind.bind(getTimestamp(_status.created_at));
                _bind.bind(getTimestamp(_status.edited_at));
                _bind.bind(_visibility_rowid);
                _bind.bind(_status.sensitive);
                _bind.bind(_status.reblogs_count);
                _bind.bind(_status.favourites_count);
                _bind.bind(_status.replies_count);
                _bind.bind(_status.in_reply_to_id);
                _bind.bind(_reblog.created_at);
                _bind.bind(_reblog.edited_at);
                _bind.bind(_status.language);
                _bind.bind(_status.favourited);
                _bind.bind(_status.reblogged);
                _bind.bind(_status.muted);
                _bind.bind(_status.bookmarked);
                _bind.bind(_status.pinned);
                _bind.bind(_poll_rowid);

                _ret = sqlite3_step(_stmt);
                if (_ret != SQLITE_ROW) return error.Sql;

                break :b sqlite3_column_int64(_stmt, 0);
            };

            b: {
                if (_status.media_attachments.len == 0) break :b;

                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO media(
                    \\  media_id,
                    \\  type,
                    \\  url,
                    \\  preview_url,
                    \\  remote_url,
                    \\  description
                    \\) VALUES (
                    \\  ?, ?, ?, ?, ?, ?
                    \\) ON CONFLICT DO UPDATE SET media_id = media_id
                    \\  RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                _ids_set.clearRetainingCapacity();

                for (_status.media_attachments) |_m| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_m.id);
                    _bind.bind(_m.type);
                    _bind.bind(_m.url);
                    _bind.bind(_m.preview_url);
                    _bind.bind(_m.remote_url);
                    _bind.bind(_m.description);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_ROW) return error.Sql;

                    const _media_rowid = sqlite3_column_int64(_stmt, 0);

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);

                    _ = try _ids_set.add(p_allocator, _media_rowid);
                }

                _ = sqlite3_finalize(_stmt);
                _stmt = null;

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO status_media(
                    \\  status_id,
                    \\  media_id
                    \\) VALUES (
                    \\  ?, ?
                    \\);
                );

                if (_ret != SQLITE_OK) return error.Sql;

                var _iter = _ids_set.iterator();

                while (_iter.next()) |_media_id| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_status_rowid);
                    _bind.bind(_media_id);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_DONE) return error.Sql;

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);
                }
            }

            b: {
                if (_status.mentions.len == 0) break :b;

                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO mentions(
                    \\  acct_id,
                    \\  username,
                    \\  url,
                    \\  acct
                    \\) VALUES (
                    \\  ?, ?, ?, ?
                    \\) ON CONFLICT DO UPDATE SET acct_id = acct_id
                    \\  RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                _ids_set.clearRetainingCapacity();

                for (_status.mentions) |_m| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_m.id);
                    _bind.bind(_m.username);
                    _bind.bind(_m.url);
                    _bind.bind(_m.acct);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_ROW) return error.Sql;

                    const _mention_rowid = sqlite3_column_int64(_stmt, 0);

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);

                    _ = try _ids_set.add(p_allocator, _mention_rowid);
                }

                _ = sqlite3_finalize(_stmt);
                _stmt = null;

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO status_mention(
                    \\  status_id,
                    \\  mention_id
                    \\) VALUES (
                    \\  ?, ?
                    \\);
                );

                if (_ret != SQLITE_OK) return error.Sql;

                var _iter = _ids_set.iterator();

                while (_iter.next()) |_mention_id| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_status_rowid);
                    _bind.bind(_mention_id);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_DONE) return error.Sql;

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);
                }
            }

            b: {
                if (_status.emojis.len == 0) break :b;

                var _stmt: ?*sqlite3_stmt = null;
                defer _ = sqlite3_finalize(_stmt);

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO emojis(
                    \\  shortcode,
                    \\  url,
                    \\  static_url,
                    \\  visible_in_picker,
                    \\  category
                    \\) VALUES (
                    \\  ?, ?, ?, ?, ?
                    \\) ON CONFLICT DO UPDATE SET shortcode = shortcode
                    \\  RETURNING id;
                );

                if (_ret != SQLITE_OK) return error.Sql;

                _ids_set.clearRetainingCapacity();

                for (_status.emojis) |_e| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_e.shortcode);
                    _bind.bind(_e.url);
                    _bind.bind(_e.static_url);
                    _bind.bind(_e.visible_in_picker);
                    _bind.bind(_e.category);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_ROW) return error.Sql;

                    const _emoji_rowid = sqlite3_column_int64(_stmt, 0);

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);

                    _ = try _ids_set.add(p_allocator, _emoji_rowid);
                }

                _ = sqlite3_finalize(_stmt);
                _stmt = null;

                _ret = sqlite_prepare(_db_handle, &_stmt,
                    \\INSERT INTO status_emoji(
                    \\  status_id,
                    \\  emoji_id
                    \\) VALUES (
                    \\  ?, ?
                    \\);
                );

                if (_ret != SQLITE_OK) return error.Sql;

                var _iter = _ids_set.iterator();

                while (_iter.next()) |_emoji_id| {
                    var _bind = SqliteBind{ .stmt = _stmt };
                    _bind.bind(_status_rowid);
                    _bind.bind(_emoji_id);

                    _ret = sqlite3_step(_stmt);
                    if (_ret != SQLITE_DONE) return error.Sql;

                    _ = sqlite3_reset(_stmt);
                    _ = sqlite3_clear_bindings(_stmt);
                }
            }

            if (_i == _statuses_length)
                try _previous_status_id.append(p_allocator, _status.id);

            _successfully_processed_statuses_count +%= 1;
        }

        if (_previous_status_id.isEmpty()) return error.BadResponse;
        _queries[0].value = _previous_status_id.constSlice();
    }

    if (_successfully_processed_statuses_count > 0) {
        std.log.info("Successfully saved {d} {s} out of estimated {d}", .{
            _successfully_processed_statuses_count,
            if (_successfully_processed_statuses_count > 1) "statuses" else "status",
            std.math.lossyCast(usize, _total_statuses),
        });
    }
}

const Service = enum {
    Mastodon,
    Pleroma,
    Akkoma,
};

const Instance = struct {
    title: []const u8 = "",
    version: []const u8 = "",
    description: []const u8 = "",
};

const Account = struct {
    id: []const u8 = "",
    username: []const u8 = "",
    acct: []const u8 = "",
    url: []const u8 = "",
    uri: []const u8 = "",
    display_name: []const u8 = "",
    note: []const u8 = "",
    avatar: []const u8 = "",
    avatar_static: []const u8 = "",
    header: []const u8 = "",
    header_static: []const u8 = "",
    locked: bool = false,
    bot: bool = false,
    created_at: []const u8 = "",
    last_status_at: ?[]const u8 = null,
    statuses_count: i64 = 0,
    followers_count: i64 = 0,
    following_count: i64 = 0,
};

const Status = struct {
    id: []const u8 = "",
    uri: []const u8 = "",
    created_at: []const u8 = "",
    content: []const u8 = "",
    visibility: []const u8 = "",
    sensitive: bool = false,
    spoiler_text: []const u8 = "",
    media_attachments: []MediaAttachment = &.{},
    mentions: []Mention = &.{},
    emojis: []CustomEmoji = &.{},
    reblogs_count: i64 = 0,
    favourites_count: i64 = 0,
    replies_count: i64 = 0,
    url: ?[]const u8 = null,
    in_reply_to_id: ?[]const u8 = null,
    in_reply_to_account_id: ?[]const u8 = null,
    reblog: ?struct {
        created_at: []const u8 = "",
        edited_at: ?[]const u8 = null,
    } = null,
    poll: ?Poll = null,
    language: ?[]const u8 = null,
    edited_at: ?[]const u8 = null,
    favourited: bool = false,
    reblogged: bool = false,
    muted: bool = false,
    bookmarked: bool = false,
    pinned: bool = false,
};

const MediaAttachment = struct {
    id: []const u8 = "",
    type: []const u8 = "",
    url: []const u8 = "",
    preview_url: ?[]const u8 = null,
    remote_url: ?[]const u8 = null,
    description: ?[]const u8 = null,
    blurhash: ?[]const u8 = null,
};

const Mention = struct {
    id: []const u8 = "",
    username: []const u8 = "",
    url: []const u8 = "",
    acct: []const u8 = "",
};

const Poll = struct {
    id: []const u8 = "",
    expires_at: ?[]const u8 = null,
    expired: bool = false,
    multiple: bool = false,
    votes_count: i64 = 0,
    voters_count: ?i64 = null,
    options: []struct {
        title: []const u8 = "",
        votes_count: ?i64 = null,
    } = &.{},
    emojis: []CustomEmoji = &.{},
    voted: bool = false,
    own_votes: []i64 = &.{},
};

const CustomEmoji = struct {
    shortcode: []const u8 = "",
    url: []const u8 = "",
    static_url: []const u8 = "",
    visible_in_picker: bool = false,
    category: ?[]const u8 = null,
};

const json_parse_options = std.json.ParseOptions{
    .ignore_unknown_fields = true,
    .allocate = .alloc_if_needed,
};

fn getTimestamp(p_string: ?[]const u8) ?i64 {
    if (p_string == null) return null;
    if (p_string.?.len == 0) return null;

    const _time = zeit.Time.fromISO8601(p_string.?) catch return null;
    return _time.instant().unixTimestamp();
}

fn saveAccountJson(
    p_allocator: std.mem.Allocator,
    p_user_name: []const u8,
    p_instance_name: []const u8,
    p_output_path: []const u8,
    p_input: []const u8,
) (std.mem.Allocator.Error || std.fs.File.OpenError || std.fs.File.WriteError)!void {
    const _Static = struct {
        var has_been_called = false;
    };

    if (_Static.has_been_called) return;
    defer _Static.has_been_called = true;

    const _json_file_name = try std.fmt.allocPrint(
        p_allocator,
        "account_{s}@{s}.json",
        .{ p_user_name, p_instance_name },
    );
    defer p_allocator.free(_json_file_name);

    const _path = try std.fs.path.join(p_allocator, &.{
        p_output_path,
        _json_file_name,
    });
    defer p_allocator.free(_path);

    const _file = try std.fs.cwd().createFile(_path, .{});
    defer _file.close();

    _ = try _file.write(p_input);
    _ = try _file.write("\n");
}

var timezone: zeit.TimeZone = zeit.utc;

var signal_interrupted = false;

const Signal = packed struct {
    sigint: bool = false,
    sigterm: bool = false,
    _padding: u6 = 0,
};

var signal_flag = Signal{};

fn handleSignal(p_signal: i32) callconv(.c) void {
    switch (p_signal) {
        std.os.linux.SIG.INT, std.os.linux.SIG.TERM => {},
        else => return,
    }

    if (signal_interrupted) return;
    signal_interrupted = true;

    switch (p_signal) {
        std.os.linux.SIG.INT => {
            signal_flag.sigint = true;
            signal_flag.sigterm = false;
        },
        std.os.linux.SIG.TERM => {
            signal_flag.sigint = false;
            signal_flag.sigterm = true;
        },
        else => unreachable,
    }
}

pub const std_options = std.Options{
    .logFn = logFn,
};

fn logFn(
    comptime _message_level: std.log.Level,
    comptime _: @TypeOf(.enum_literal),
    comptime p_format: []const u8,
    p_args: anytype,
) void {
    const _stderr = std.io.getStdErr();
    const _writer = _stderr.writer();
    const _ansi_escape_support = _stderr.supportsAnsiEscapeCodes();

    b: {
        const _instant = zeit.instant(.{ .timezone = &timezone }) catch break :b;
        _instant.time().strftime(_writer, "%Y-%m-%d %H:%M:%S ") catch return;
    }

    if (!_ansi_escape_support)
        _writer.print(_message_level.asText() ++ ": ", .{}) catch return
    else {
        _writer.print(switch (_message_level) {
            .err => "\x1b[1;31m{s}\x1b[0m: ",
            .warn => "\x1b[1;33m{s}\x1b[0m: ",
            .info => "\x1b[1;32m{s}\x1b[0m: ",
            .debug => "\x1b[1;34m{s}\x1b[0m: ",
        }, .{_message_level.asText()}) catch return;
    }

    _writer.print(p_format ++ "\n", p_args) catch return;
}

const builtin = @import("builtin");
const std = @import("std");

const clap = @import("clap");
const Set = @import("ziglang_set").HashSetUnmanaged;
const zeit = @import("zeit");

const args = @import("args.zig");
const String = @import("String.zig");

const DebugAllocator = std.heap.DebugAllocator(.{
    .verbose_log = false,
});

const sqlite3 = opaque {};
const sqlite3_stmt = opaque {};
const SQLITE_OK = 0;
const SQLITE_ROW = 100;
const SQLITE_DONE = 101;

extern fn sqlite3_initialize() c_int;
extern fn sqlite3_shutdown() c_int;
extern fn sqlite3_extended_result_codes(?*sqlite3, onoff: c_int) c_int;
extern fn sqlite3_open_v2(filename: ?[*:0]const u8, ppDb: *?*sqlite3, flags: c_int, zVfs: ?[*:0]const u8) c_int;
extern fn sqlite3_close(?*sqlite3) c_int;

fn sqlite_prepare(p_db: ?*sqlite3, p_stmt: *?*sqlite3_stmt, p_sql: [:0]const u8) c_int {
    return sqlite3_prepare_v2(
        p_db,
        p_sql.ptr,
        std.math.lossyCast(c_int, p_sql.len + 1),
        p_stmt,
        null,
    );
}

extern fn sqlite3_prepare_v2(db: ?*sqlite3, zSql: ?[*:0]const u8, nByte: c_int, ppStmt: *?*sqlite3_stmt, pzTail: ?*[*:0]const u8) c_int;
extern fn sqlite3_finalize(pStmt: ?*sqlite3_stmt) c_int;
extern fn sqlite3_step(?*sqlite3_stmt) c_int;
extern fn sqlite3_bind_null(?*sqlite3_stmt, c_int) c_int;
extern fn sqlite3_bind_int(?*sqlite3_stmt, c_int, c_int) c_int;
extern fn sqlite3_bind_int64(?*sqlite3_stmt, c_int, c_longlong) c_int;
extern fn sqlite3_bind_text(?*sqlite3_stmt, c_int, ?[*]const u8, c_int, ?*const fn (?*anyopaque) callconv(.c) void) c_int;
extern fn sqlite3_bind_blob64(?*sqlite3_stmt, c_int, ?*const anyopaque, c_longlong, ?*const fn (?*anyopaque) callconv(.c) void) c_int;

const SqliteBind = struct {
    stmt: ?*sqlite3_stmt,
    index: c_int = 1,

    fn bind(self: *@This(), p_value: anytype) void {
        switch (@typeInfo(@TypeOf(p_value))) {
            .pointer => |_pointer| {
                switch (_pointer.size) {
                    .one => {
                        self.bind(p_value.*);
                        return;
                    },
                    .slice => if (_pointer.child != u8) @compileError(""),
                    else => @compileError(""),
                }

                defer self.index += 1;

                if (p_value.len == 0) {
                    _ = sqlite3_bind_null(self.stmt, self.index);
                    return;
                }

                _ = sqlite3_bind_text(
                    self.stmt,
                    self.index,
                    p_value.ptr,
                    std.math.lossyCast(c_int, p_value.len),
                    null,
                );
            },
            .int => {
                _ = sqlite3_bind_int64(self.stmt, self.index, p_value);
                self.index += 1;
            },
            .bool => {
                _ = sqlite3_bind_int(self.stmt, self.index, @intFromBool(p_value));
                self.index += 1;
            },
            .null => {
                _ = sqlite3_bind_null(self.stmt, self.index);
                self.index += 1;
            },
            .optional => if (p_value) |_value| self.bind(_value) else self.bind(null),
            else => @compileError(""),
        }
    }

    fn bindBlob(self: *@This(), p_value: anytype) void {
        switch (@typeInfo(@TypeOf(p_value))) {
            .pointer => |_pointer| {
                if (_pointer.size != .slice) @compileError("");
                if (_pointer.child != u8) @compileError("");

                defer self.index += 1;

                if (p_value.len == 0) {
                    _ = sqlite3_bind_null(self.stmt, self.index);
                    return;
                }

                _ = sqlite3_bind_blob64(
                    self.stmt,
                    self.index,
                    @ptrCast(p_value.ptr),
                    std.math.lossyCast(c_longlong, p_value.len),
                    null,
                );
            },
            else => @compileError(""),
        }
    }
};

extern fn sqlite3_column_int64(?*sqlite3_stmt, iCol: c_int) c_longlong;
extern fn sqlite3_reset(pStmt: ?*sqlite3_stmt) c_int;
extern fn sqlite3_clear_bindings(?*sqlite3_stmt) c_int;
