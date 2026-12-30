const std = @import("std");
const ValueField = @import("../ValueField.zig");

const testing = std.testing;

test "value field: typing, selecting and taking away" {
    var field: ValueField = .init("12.5");
    try testing.expectEqualStrings("12.5", field.selected());
    field.insert("-7\n");
    try testing.expectEqualStrings("-7", field.text());
    field.press(.home, false);
    field.press(.right, true);
    try testing.expectEqualStrings("-", field.selected());
    field.press(.delete, false);
    field.press(.end, false);
    field.insert("0");
    field.press(.left, false);
    field.press(.backspace, false);
    try testing.expectEqualStrings("0", field.text());
    var long: [200]u8 = @splat('9');
    field.insert(&long);
    try testing.expectEqual(ValueField.max_length, field.text().len);
}
