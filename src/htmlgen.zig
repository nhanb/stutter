const std = @import("std");
const mem = std.mem;
const fmt = std.fmt;
const Io = std.Io;
const ArrayList = std.ArrayList;
const Allocator = std.mem.Allocator;

const Parser = @import("./Parser.zig");
const Expression = Parser.Expression;

pub const Formatting = union(enum) {
    minified: void,
    pretty: struct {
        indent_level: usize = 0,
    },

    fn indent(self: Formatting) Formatting {
        return switch (self) {
            .minified => .minified,
            .pretty => |pp| .{
                .pretty = .{ .indent_level = pp.indent_level + 1 },
            },
        };
    }

    fn clear_indent(self: Formatting) Formatting {
        return switch (self) {
            .minified => .minified,
            .pretty => .{
                .pretty = .{},
            },
        };
    }
};

pub fn writeHtml(
    arena: Allocator,
    w: *Io.Writer,
    src: []const u8,
    formatting: Formatting,
) !void {
    var parser: Parser = try .init(arena, src);
    try parser.parse(arena);
    for (parser.expressions) |expr| {
        try writeExpression(arena, w, expr, formatting);
    }
    switch (formatting) {
        .pretty => try w.writeByte('\n'),
        else => {},
    }
}

fn writeExpression(
    arena: Allocator,
    w: *Io.Writer,
    expr: Expression,
    formatting: Formatting,
) !void {
    switch (expr.kind) {
        .integer, .string => |val| {
            try indent(formatting, w);
            try writeEscaped(w, val);
        },
        .variable => |name| {
            try indent(formatting, w);
            try w.writeAll("$");
            try writeEscaped(w, name);
        },
        .list => |list| {
            if (mem.eql(u8, list.tag, "doctype")) {
                try w.writeAll("<!DOCTYPE html>\n");
                return;
            }
            // opening & attributes
            try indent(formatting, w);
            try w.writeByte('<');
            try writeEscaped(w, list.tag);
            for (list.attributes) |attr| {
                switch (attr.val) {
                    .boolean => |bool_val| {
                        if (bool_val) {
                            try w.print(" {s}", .{attr.key});
                        }
                    },
                    .text => |text_val| {
                        try w.print(" {s}=\"", .{attr.key});
                        try writeEscaped(w, text_val);
                        try w.writeByte('"');
                    },
                }
            }
            try w.writeAll(">");

            if (VoidTag.isVoid(list.tag)) return;

            // children
            for (list.children, 0..) |child, i| {
                var child_format = formatting.indent();

                switch (child_format) {
                    .pretty => {
                        // If a child is an HTML tag or adjacent to one then
                        // insert a line break, otherwise let it stick to its
                        // sibling with no whitespace inbetween.
                        //
                        // TODO: This may still insert unwanted whitespace.
                        // Try to come up with a better rule.
                        const newline_wanted =
                            i == 0 or
                            child.kind == .list or
                            list.children[i - 1].kind == .list;

                        if (newline_wanted) {
                            try w.writeAll("\n");
                        } else {
                            child_format = child_format.clear_indent();
                        }
                    },
                    .minified => {},
                }

                try writeExpression(
                    arena,
                    w,
                    child,
                    child_format,
                );
            }

            // closing
            switch (formatting) {
                .pretty => try w.writeAll("\n"),
                .minified => {},
            }
            try indent(formatting, w);
            try w.writeAll("</");
            try writeEscaped(w, list.tag);
            try w.writeByte('>');
        },
    }
}

pub const VoidTag = enum {
    doctype,
    area,
    base,
    br,
    col,
    embed,
    hr,
    img,
    input,
    link,
    meta,
    source,
    track,
    wbr,

    pub fn isVoid(name: []const u8) bool {
        return std.meta.stringToEnum(VoidTag, name) != null;
    }
};

fn printIndented(formatting: Formatting, w: *Io.Writer, comptime format: []const u8, args: anytype) !void {
    switch (formatting) {
        .pretty => |pp| {
            for (0..pp.indent_level) |_| {
                try w.writeAll("  ");
            }
        },
        .minified => {},
    }
    try w.print(format, args);
}

fn indent(formatting: Formatting, w: *Io.Writer) !void {
    switch (formatting) {
        .pretty => |pp| {
            for (0..pp.indent_level) |_| {
                try w.writeAll("  ");
            }
        },
        .minified => {},
    }
}

fn writeEscaped(w: *Io.Writer, bytes: []const u8) !void {
    for (bytes) |byte| switch (byte) {
        '&' => try w.writeAll("&amp;"),
        '<' => try w.writeAll("&lt;"),
        '>' => try w.writeAll("&gt;"),
        '"' => try w.writeAll("&quot;"),
        '\'' => try w.writeAll("&#39;"),
        else => try w.writeByte(byte),
    };
}

test "htmlgen" {
    const t = std.testing;
    t.log_level = .info;

    var arena_impl = std.heap.ArenaAllocator.init(t.allocator);
    defer arena_impl.deinit();
    const arena = arena_impl.allocator();

    const input = @embedFile("htmlgen_test_input.txt");

    var pretty_w = Io.Writer.Allocating.init(arena);
    try writeHtml(arena, &pretty_w.writer, input, .{ .pretty = .{} });
    try t.expectEqualSlices(u8,
        \\<!DOCTYPE html>
        \\<html lang="en">
        \\  <head>
        \\    <meta charset="utf-8">
        \\    <title>
        \\      $title
        \\    </title>
        \\  </head>
        \\  <body>
        \\    <h1 class="foo" id="bar">
        \\      Title: $title
        \\    </h1>
        \\    <input disabled>
        \\    <p escaped="&amp;&lt;&gt;&#39;&quot;\">
        \\      &amp;&lt;&gt;&#39;&quot;\
        \\    </p>
        \\    free textmore free text
        \\  </body>
        \\</html>
        \\
    , pretty_w.written());

    var minified_w = Io.Writer.Allocating.init(arena);
    try writeHtml(arena, &minified_w.writer, input, .minified);
    try t.expectEqualSlices(u8,
        \\<!DOCTYPE html>
        \\<html lang="en"><head><meta charset="utf-8"><title>$title</title></head><body><h1 class="foo" id="bar">Title: $title</h1><input disabled><p escaped="&amp;&lt;&gt;&#39;&quot;\">&amp;&lt;&gt;&#39;&quot;\</p>free textmore free text</body></html>
    , minified_w.written());
    // TODO: the minifier could do better.
    // See https://j9t.github.io/html-minifier-next/
}
