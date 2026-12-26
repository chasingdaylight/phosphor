"""Writes src/gpu/vk.zig: the part of Vulkan that Phosphor uses, from the Khronos registry (vk.xml).

usage: python tools/vk_bindings.py path/to/vk.xml
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

GLOBAL = "vkCreateInstance vkEnumerateInstanceVersion".split()
INSTANCE = """
vkDestroyInstance vkEnumeratePhysicalDevices vkGetPhysicalDeviceProperties vkGetPhysicalDeviceMemoryProperties
vkGetPhysicalDeviceQueueFamilyProperties vkGetPhysicalDeviceFormatProperties vkGetPhysicalDeviceFeatures2
vkEnumerateDeviceExtensionProperties vkCreateDevice vkGetDeviceProcAddr
""".split()
# Null where the instance has no window extensions.
SURFACE = """
vkCreateWin32SurfaceKHR vkDestroySurfaceKHR vkGetPhysicalDeviceSurfaceSupportKHR vkGetPhysicalDeviceSurfaceCapabilitiesKHR
vkGetPhysicalDeviceSurfaceFormatsKHR
""".split()
DEVICE = """
vkDestroyDevice vkGetDeviceQueue vkDeviceWaitIdle vkQueueSubmit2 vkCreateFence vkDestroyFence vkWaitForFences vkResetFences
vkCreateSemaphore vkDestroySemaphore vkAllocateMemory vkFreeMemory vkMapMemory
vkCreateBuffer vkDestroyBuffer vkGetBufferMemoryRequirements vkBindBufferMemory
vkCreateImage vkDestroyImage vkGetImageMemoryRequirements vkBindImageMemory vkCreateImageView vkDestroyImageView
vkCreateSampler vkDestroySampler vkCreateShaderModule vkDestroyShaderModule
vkCreateDescriptorSetLayout vkDestroyDescriptorSetLayout vkCreateDescriptorPool vkDestroyDescriptorPool
vkAllocateDescriptorSets vkUpdateDescriptorSets vkCreatePipelineLayout vkDestroyPipelineLayout
vkCreateGraphicsPipelines vkDestroyPipeline vkCreateCommandPool vkDestroyCommandPool vkAllocateCommandBuffers
vkBeginCommandBuffer vkEndCommandBuffer vkResetCommandPool
vkCmdBeginRendering vkCmdEndRendering vkCmdBindPipeline vkCmdBindDescriptorSets vkCmdBindVertexBuffers
vkCmdPushConstants vkCmdSetViewport vkCmdSetScissor vkCmdDraw vkCmdPipelineBarrier2 vkCmdCopyBufferToImage
vkCmdCopyImageToBuffer vkCmdBlitImage vkFreeDescriptorSets
""".split()
SWAPCHAIN = "vkCreateSwapchainKHR vkDestroySwapchainKHR vkGetSwapchainImagesKHR vkAcquireNextImageKHR vkQueuePresentKHR".split()
EXTRA = """
VkPhysicalDeviceVulkan13Features VkShaderModuleCreateInfo VkPipelineRenderingCreateInfo
""".split()

BASE = {
    "void": "anyopaque", "char": "u8", "float": "f32", "double": "f64", "uint8_t": "u8", "uint16_t": "u16",
    "uint32_t": "u32", "uint64_t": "u64", "int32_t": "i32", "int64_t": "i64", "size_t": "usize", "int": "c_int",
    "HINSTANCE": "?*anyopaque", "HWND": "?*anyopaque",
}
KEYWORDS = {"type", "error", "align", "opaque", "packed"}


def snake(name):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])", "_", name).lower()


def for_vulkan(node):
    return "vulkan" in node.get("api", "vulkan").split(",")


class Registry:
    def __init__(self, path):
        root = ET.parse(path).getroot()
        self.types, self.commands, self.enums, self.extra, self.constants = {}, {}, {}, {}, {}
        for t in root.find("types"):
            name = t.get("name") or t.findtext("name") or t.findtext("proto/name")
            if name and for_vulkan(t):
                self.types[name] = t
        for c in root.find("commands"):
            name = c.get("name") or c.findtext("proto/name")
            if for_vulkan(c):
                self.commands[name] = c
        for e in root.findall("enums"):
            if e.get("type") in ("enum", "bitmask"):
                self.enums[e.get("name")] = e
            else:
                self.constants.update({v.get("name"): v.get("value") for v in e if v.get("value")})
        for group in root.findall("feature") + root.findall("extensions/extension"):
            for e in group.findall("require/enum"):
                if e.get("extends") and for_vulkan(e):
                    self.extra.setdefault(e.get("extends"), []).append((e, e.get("extnumber") or group.get("number")))
        version = [t for t in root.find("types") if t.findtext("name") == "VK_HEADER_VERSION"]
        self.version = re.search(r"VK_HEADER_VERSION\s+(\d+)", "".join(version[0].itertext())).group(1)

    def values(self, name):
        """Name and number of each value of an enum; aliases are left out."""
        found = {}
        entries = [(e, None) for e in self.enums.get(name, []) if e.tag == "enum"] + self.extra.get(name, [])
        for e, number in entries:
            if e.get("alias") or not for_vulkan(e):
                continue
            if e.get("bitpos"):
                value = 1 << int(e.get("bitpos"))
            elif e.get("value"):
                value = int(e.get("value"), 0)
            else:
                value = 1000000000 + (int(number) - 1) * 1000 + int(e.get("offset"))
                value = -value if e.get("dir") == "-" else value
            found[e.get("name")] = value
        return found


class Writer:
    def __init__(self, registry, used_values):
        self.registry, self.used_values = registry, used_values
        self.done, self.out = set(), []

    def zig_name(self, c):
        return BASE.get(c) or c.removeprefix("Vk")

    def spell(self, node, field):
        """The Zig type of a member or parameter."""
        c = node.findtext("type")
        for note in node.findall("comment"):
            note.text = ""
        text = "".join(node.itertext())
        stars = text.count("*")
        self.need(c)
        name = self.zig_name(c)
        optional = node.get("optional", "").startswith("true")
        lengths = (node.get("len") or "").split(",")
        if stars:
            many = lengths[0] not in ("", "1")
            const = "const " if text.strip().startswith("const") else ""
            if c == "char" and "null-terminated" in lengths:
                one = "[*:0]const u8"
                return f"?[*]const {one}" if stars == 2 else ("?" if field or optional else "") + one
            if c == "void" and stars == 1:
                return f"?*{const}anyopaque"
            if stars == 2:
                return f"?*?*{name}" if c == "void" else f"?[*]const *const {name}"
            return ("?" if field or optional else "") + (f"[*]{const}{name}" if many else f"*{const}{name}")
        sizes = re.findall(r"\[(\w+)\]", text)
        for size in reversed(sizes):
            size = self.registry.constants.get(size, size)
            name = f"[{size}]{name}" if field else f"*const [{size}]{name}"
        return name

    def need(self, c):
        if c in BASE or c in self.done:
            return
        self.done.add(c)
        t = self.registry.types[c]
        name = self.zig_name(c)
        if t.get("alias"):
            self.need(t.get("alias"))
            self.out.append(f"pub const {name} = {self.zig_name(t.get('alias'))};")
            return
        kind = t.get("category")
        if kind == "handle":
            self.out.append(f"pub const {name} = ?*opaque {{}};" if "NON_DISPATCHABLE" not in t.findtext("type") else f"pub const {name} = enum(u64) {{ none = 0, _ }};")
        elif kind == "basetype":
            self.out.append(f"pub const {name} = {BASE[t.findtext('type')]};")
        elif kind == "bitmask":
            wide = t.findtext("type") == "VkFlags64"
            self.out.append(f"pub const {name} = u{64 if wide else 32};")
            bits = t.get("requires") or t.get("bitvalues")
            if bits:
                self.enum_values(bits)
        elif kind == "enum":
            self.out.append(f"pub const {name} = {'i32' if 'FlagBits' not in c else ('u64' if c.endswith('FlagBits2') else 'u32')};")
            self.enum_values(c)
        elif kind == "funcpointer":
            self.out.append(f"pub const {name} = ?*const anyopaque;")
        elif kind in ("struct", "union"):
            lines = [f"pub const {name} = extern {kind} {{"]
            for m in t.findall("member"):
                if not for_vulkan(m):
                    continue
                field = snake(m.findtext("name"))
                field = f'@"{field}"' if field in KEYWORDS else field
                zig = self.spell(m, True)
                if m.get("values"):
                    self.used_values.add(m.get("values"))
                    default = f" = {m.get('values')}"
                elif kind == "union":
                    default = ""
                elif zig.startswith("?"):
                    default = " = null"
                elif self.registry.types.get(m.findtext("type"), t).get("category") == "handle":
                    default = " = .none" if "NON_DISPATCHABLE" in self.registry.types[m.findtext("type")].findtext("type") else " = null"
                elif zig in ("f32", "f64") or re.fullmatch(r"[iu]\d+", self.plain(m)) and "[" not in zig:
                    default = " = 0"
                elif "[" not in zig and self.registry.types.get(m.findtext("type"), t).get("category") == "struct":
                    default = " = .{}"
                else:
                    default = " = undefined"
                lines.append(f"    {field}: {zig}{default},")
            self.out.append("\n".join(lines + ["};"]))

    def plain(self, m):
        """What a plain member comes down to: a number, or its C name."""
        c = m.findtext("type")
        kind = self.registry.types[c].get("category") if c in self.registry.types and c not in BASE else None
        return "u32" if kind in ("enum", "bitmask", "basetype") else BASE.get(c, c)

    def enum_values(self, c):
        for name, value in self.registry.values(c).items():
            if name in self.used_values:
                self.constants[name] = value

    constants = {}

    def command(self, c):
        node = self.registry.commands[c]
        while node.get("alias"):
            node = self.registry.commands[node.get("alias")]
        result = node.findtext("proto/type")
        self.need(result) if result != "void" else None
        args = ", ".join(self.spell(p, False) for p in node.findall("param") if for_vulkan(p))
        return f"*const fn ({args}) callconv(call) {'void' if result == 'void' else self.zig_name(result)}"


def table(writer, title, comment, names, optional=False):
    mark, default = ("?", " = null") if optional else ("", "")
    lines = [f"/// {comment}", f"pub const {title} = struct {{"]
    lines += [f"    {n}: {mark}{writer.command(n)}{default}," for n in names]
    return "\n".join(lines + ["};"])


def main():
    registry = Registry(sys.argv[1])
    source = Path(__file__).resolve().parent.parent / "src" / "gpu"
    used = set()
    for file in source.parent.rglob("*.zig"):
        if file.name != "vk.zig":
            used |= set(re.findall(r"\bvk\.(VK_\w+)", file.read_text(encoding="utf-8")))
    for _ in range(2):  # The second time every sType value is known.
        writer = Writer(registry, used)
        writer.constants = {}
        tables = [
            table(writer, "GlobalCalls", "Found without an instance.", GLOBAL),
            table(writer, "InstanceCalls", "Found through the instance.", INSTANCE),
            table(writer, "SurfaceCalls", "The same, only there with the window extensions.", SURFACE, True),
            table(writer, "DeviceCalls", "Found through the device.", DEVICE),
            table(writer, "SwapchainCalls", "The same, only there with the swapchain extension.", SWAPCHAIN, True),
        ]
        for name in EXTRA:
            writer.need(name)
        for name in list(registry.enums):
            writer.enum_values(name)
    strings = {}
    for name in sorted(used - set(writer.constants)):
        value = registry.constants.get(name)
        if value is None:
            sys.exit(f"unknown constant {name}")
        strings[name] = re.sub(r"\(?~(\d)U(LL)?\)?", lambda m: ("0xffffffffffffffff" if m.group(2) else "0xffffffff"), value)
    text = [
        "//! The part of Vulkan that Phosphor uses. Generated by tools/vk_bindings.py from the",
        f"//! Khronos registry vk.xml, header version 1.4.{registry.version} (Apache-2.0 OR MIT); regenerate, do not edit.",
        "",
        'const std = @import("std");',
        'const sysinfo = @import("builtin");',
        "",
        "/// How Vulkan's functions are called.",
        "const call: std.lang.CallingConvention = if (sysinfo.target.os.tag == .windows) .winapi else .c;",
        "",
        *writer.out, "", *tables, "",
        *[f"pub const {k} = {v};" for k, v in {**dict(sorted(writer.constants.items())), **strings}.items()], "",
    ]
    (source / "vk.zig").write_text("\n".join(text), encoding="utf-8", newline="\n")


main()
