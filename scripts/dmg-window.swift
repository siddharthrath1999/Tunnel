// Lays out the disk image's Finder window: its size, the background picture, and where
// Tunnel and the Applications link sit. Finder keeps these in a .DS_Store file at the top
// of the volume; this writes one directly (Finder isn't asked, so no permission prompt).
//
//   swift scripts/dmg-window.swift <mounted volume>   (the image mounted read-write)
//
// The volume must hold Tunnel.app, an Applications link and .background/background.tiff.
// The .DS_Store format: a "buddy allocator" file holding a B-tree of records, as described
// by Mark Mentovai and Wim Lewis, and used by Alastair Houghton's ds_store and dmgbuild
// (MIT), which this follows; no code is copied from them.
import Foundation

// The window's frame includes its title bar (about 28 points): with Finder's usual settings the
// whole 660 x 470 picture from dmg-art.swift shows; with its tab and path bars, the top 400.
let window = (x: 200, y: 120, width: 660, height: 500)
let places = ["Applications": (x: 490, y: 222), "Tunnel.app": (x: 170, y: 222)]

let args = CommandLine.arguments
guard args.count == 2 else { print("usage: swift dmg-window.swift <mounted volume>"); exit(1) }
let volume = URL(fileURLWithPath: args[1])
let background = volume.appendingPathComponent(".background/background.tiff")

// MARK: Big-endian writing

struct Bytes {
    var data = Data()
    mutating func u8(_ v: UInt8) { data.append(v) }
    mutating func u16(_ v: UInt16) { withUnsafeBytes(of: v.bigEndian) { data.append(contentsOf: $0) } }
    mutating func i16(_ v: Int16) { u16(UInt16(bitPattern: v)) }
    mutating func u32(_ v: UInt32) { withUnsafeBytes(of: v.bigEndian) { data.append(contentsOf: $0) } }
    mutating func u64(_ v: UInt64) { withUnsafeBytes(of: v.bigEndian) { data.append(contentsOf: $0) } }
    mutating func code(_ s: String) { precondition(s.utf8.count == 4); data.append(contentsOf: Array(s.utf8)) }
    mutating func raw(_ d: Data) { data.append(d) }
    /// A Pascal string in a field of `field` bytes (length byte included).
    mutating func pascal(_ s: String, field: Int) {
        let bytes = Array(s.replacingOccurrences(of: ":", with: "/").utf8.prefix(field - 1))
        u8(UInt8(bytes.count)); data.append(contentsOf: bytes)
        data.append(contentsOf: [UInt8](repeating: 0, count: field - 1 - bytes.count))
    }
    mutating func pad(to length: Int) {
        precondition(data.count <= length, "block overflow: \(data.count) > \(length)")
        data.append(contentsOf: [UInt8](repeating: 0, count: length - data.count))
    }
}

// MARK: The background picture's alias (the classic Mac alias record Finder reads)

func attributes(_ url: URL) -> [FileAttributeKey: Any] {
    try! FileManager.default.attributesOfItem(atPath: url.path)
}
let macEpoch: TimeInterval = 2_082_844_800 // seconds from 1904 to 1970
func macTime(_ date: Date) -> Double { date.timeIntervalSince1970 + macEpoch }

func alias(to file: URL, on volume: URL) -> Data {
    let volumeName = try! volume.resourceValues(forKeys: [.volumeNameKey]).volumeName!
    let volumeCreated = macTime(attributes(volume)[.creationDate] as! Date)
    let folder = file.deletingLastPathComponent()
    let fileID = UInt32((attributes(file)[.systemFileNumber] as! NSNumber).uint32Value)
    let folderID = UInt32((attributes(folder)[.systemFileNumber] as! NSNumber).uint32Value)
    let fileCreated = macTime(attributes(file)[.creationDate] as! Date)
    let relative = String(file.path.dropFirst(volume.path.count)) // "/.background/background.tiff"

    var b = Bytes()
    b.code("\0\0\0\0")            // application info
    b.u16(0)                      // record length, filled in below
    b.u16(2)                      // version 2
    b.u16(0)                      // a file
    b.pascal(volumeName, field: 28)
    b.u32(UInt32(volumeCreated))
    b.raw(Data("H+".utf8))        // file system: Mac OS Extended
    b.u16(0)                      // a fixed disk
    b.u32(folderID)
    b.pascal(file.lastPathComponent, field: 64)
    b.u32(fileID)
    b.u32(UInt32(fileCreated))
    b.code("\0\0\0\0")            // creator
    b.code("\0\0\0\0")            // type
    b.i16(-1); b.i16(-1)          // levels from and to
    b.u32(0)                      // volume attributes
    b.u16(0)                      // file system ID
    b.raw(Data(count: 10))        // reserved
    precondition(b.data.count == 150)

    func tag(_ t: Int16, _ value: Data) {
        b.i16(t); b.u16(UInt16(value.count)); b.raw(value)
        if value.count % 2 == 1 { b.u8(0) }
    }
    func utf16(_ s: String) -> Data {
        var d = Bytes(); d.u16(UInt16(s.utf16.count)); for unit in s.utf16 { d.u16(unit) }; return d.data
    }
    tag(0, Data(folder.lastPathComponent.utf8))                         // parent folder's name
    var dates = Bytes(); dates.u64(UInt64(volumeCreated * 65536)); tag(16, dates.data) // precise dates
    dates = Bytes(); dates.u64(UInt64(fileCreated * 65536)); tag(17, dates.data)
    var ids = Bytes(); ids.u32(folderID); tag(1, ids.data)               // folder IDs on the way
    tag(2, Data("\(volumeName):\(folder.lastPathComponent):\(file.lastPathComponent)".utf8)) // Carbon path
    tag(14, utf16(file.lastPathComponent))                              // names in Unicode
    tag(15, utf16(volumeName))
    tag(18, Data(relative.utf8))                                        // path on the volume
    tag(19, Data(volume.path.utf8))                                     // where the volume was mounted
    b.i16(-1); b.u16(0)                                                 // end
    let length = UInt16(b.data.count)
    b.data[4] = UInt8(length >> 8); b.data[5] = UInt8(length & 0xFF)
    return b.data
}

// MARK: Records

enum Value { case blob(Data), long(UInt32), type(String) }
struct Record { let name: String; let code: String; let value: Value }

func plist(_ object: [String: Any]) -> Data {
    try! PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
}
func place(_ x: Int, _ y: Int) -> Data {
    var b = Bytes(); b.u32(UInt32(x)); b.u32(UInt32(y)); b.u32(0xFFFF_FFFF); b.u32(0xFFFF_0000); return b.data
}

let bookmark = try! background.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
var records = [
    Record(name: ".", code: "bwsp", value: .blob(plist([
        "ContainerShowSidebar": false, "PreviewPaneVisibility": false, "ShowPathbar": false, "ShowSidebar": false,
        "ShowStatusBar": false, "ShowTabView": false, "ShowToolbar": false, "SidebarWidth": 0,
        "WindowBounds": "{{\(window.x), \(window.y)}, {\(window.width), \(window.height)}}",
    ]))),
    Record(name: ".", code: "icvp", value: .blob(plist([
        "viewOptionsVersion": 1, "backgroundType": 2, "backgroundImageAlias": alias(to: background, on: volume),
        "backgroundColorRed": 9.0 / 255, "backgroundColorGreen": 9.0 / 255, "backgroundColorBlue": 11.0 / 255,
        "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0, "arrangeBy": "none",
        "showIconPreview": false, "showItemInfo": false, "labelOnBottom": true,
        "textSize": 13.0, "iconSize": 128.0, "scrollPositionX": 0.0, "scrollPositionY": 0.0,
    ]))),
    Record(name: ".", code: "pBBk", value: .blob(bookmark)),
    Record(name: ".", code: "vSrn", value: .long(1)),
    Record(name: ".", code: "vstl", value: .type("icnv")),
]
for (name, at) in places { records.append(Record(name: name, code: "Iloc", value: .blob(place(at.x, at.y)))) }
// Finder looks records up in order: by name ignoring case, then by code.
records.sort { a, b in
    let (x, y) = (a.name.lowercased(), b.name.lowercased())
    return x != y ? Array(x.utf16).lexicographicallyPrecedes(Array(y.utf16))
                  : Array(a.code.utf8).lexicographicallyPrecedes(Array(b.code.utf8))
}

// MARK: The file: a header, then blocks at fixed places in the buddy allocator's space
//   address 32 (32 bytes):     the B-tree's master block ("DSDB")
//   address 2048 (2048 bytes): the allocator's own block: block addresses, names, free space
//   address 4096 (4096 bytes): the B-tree's one node, holding every record

var node = Bytes()
node.u32(0)                        // a leaf: no children
node.u32(UInt32(records.count))
for r in records {
    node.u32(UInt32(r.name.utf16.count)); for unit in r.name.utf16 { node.u16(unit) }
    node.code(r.code)
    switch r.value {
    case .blob(let d): node.code("blob"); node.u32(UInt32(d.count)); node.raw(d)
    case .long(let v): node.code("long"); node.u32(v)
    case .type(let t): node.code("type"); node.code(t)
    }
}
node.pad(to: 4096)

var master = Bytes()
master.u32(2)                      // the node is block 2
master.u32(0)                      // no levels above it
master.u32(UInt32(records.count))
master.u32(1)                      // one node
master.u32(4096)                   // page size
master.pad(to: 32)

var allocator = Bytes()
allocator.u32(3); allocator.u32(0) // three blocks
for address in [UInt32(2048 | 11), UInt32(32 | 5), UInt32(4096 | 12)] { allocator.u32(address) }
for _ in 3..<256 { allocator.u32(0) }
allocator.u32(1); allocator.u8(4); allocator.code("DSDB"); allocator.u32(1) // the master is block 1
for size in 0..<32 {               // free space, by size: what the three blocks and the header leave
    let free = (6...10).contains(size) || (13...30).contains(size)
    allocator.u32(free ? 1 : 0)
    if free { allocator.u32(UInt32(1) << UInt32(size)) }
}
allocator.pad(to: 2048)

var file = Bytes()
file.u32(1); file.code("Bud1")
file.u32(2048); file.u32(2048); file.u32(2048)
file.raw(Data([0x00, 0x00, 0x10, 0x0C, 0x00, 0x00, 0x00, 0x87, 0x00, 0x00, 0x20, 0x0B, 0x00, 0x00, 0x00, 0x00]))
file.pad(to: 4 + 32); file.raw(master.data)       // address n is at file offset 4 + n
file.pad(to: 4 + 2048); file.raw(allocator.data)
file.pad(to: 4 + 4096); file.raw(node.data)

try! file.data.write(to: volume.appendingPathComponent(".DS_Store"))
print("wrote \(volume.path)/.DS_Store: \(records.count) records, \(file.data.count) bytes")
