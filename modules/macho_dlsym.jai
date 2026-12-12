Mach_O_Image :: struct {
    slide: u64;
    symbol_sym: *void;
    symbol_str: *void;
    symbol_count: u32;
}

operator ! :: inline (image: Mach_O_Image) -> bool {
    return image.slide == 0;
}

macho_image :: (target: string) -> Mach_O_Image {
    image_header := macho_header(target);
    if !image_header.header return .{};

    linkedit_command, sym_tab_command := macho_commands(image_header.header);
    if !linkedit_command || !sym_tab_command return .{};

    image: Mach_O_Image;
    image.slide = image_header.slide;
    image.symbol_str = cast(*void, linkedit_command.vmaddr - linkedit_command.fileoff + sym_tab_command.stroff + image.slide);
    image.symbol_sym = cast(*void, linkedit_command.vmaddr - linkedit_command.fileoff + sym_tab_command.symoff + image.slide);
    image.symbol_count = sym_tab_command.nsyms;
    return image;
}

macho_dlsym :: (image: Mach_O_Image, symbol: string) -> *void {
    for 0..image.symbol_count-1 {
        list := cast(*nlist_64, image.symbol_sym + (it * size_of(nlist_64)));
        name := to_string(cast(*u8, image.symbol_str + list.n_un.n_strx));
        if symbol == name return cast(*void, list.n_value + image.slide);
    }

    return null;
}

#scope_file

Mach_O_Image_Header :: struct {
    slide: u64;
    header: *Mach_Header_64;
}

macho_header :: (target: string) -> Mach_O_Image_Header {
    image_count := _dyld_image_count();

    for 0..image_count-1 {
        name := to_string(_dyld_get_image_name(it));
        if !name continue;
        if target == name return .{
            _dyld_get_image_vmaddr_slide(it),
            _dyld_get_image_header(it)
        };
    }

    return .{};
}

macho_commands :: (header: *Mach_Header_64) -> *Segment_Command_64, *Sym_Tab_Command {
    linkedit_segment: *Segment_Command_64;
    sym_tab_command:  *Sym_Tab_Command;

    offset := size_of(Mach_Header_64);
    for 0..header.ncmds-1 {
        lcmd := cast(*Load_Command, cast(*u8, header) + offset);
        offset += lcmd.cmdsize;

        if lcmd.cmd == LC_SEGMENT_64 {
            if !linkedit_segment {
                segment := cast(*Segment_Command_64, lcmd);
                name := to_string(segment.segname.data);
                if name == SEG_LINKEDIT linkedit_segment = segment;
            }
        } else if lcmd.cmd == LC_SYMTAB {
            if !sym_tab_command {
                sym_tab_command = cast(*Sym_Tab_Command, lcmd);
            }
        }

        if linkedit_segment && sym_tab_command break;
    }

    return linkedit_segment, sym_tab_command;
}

Mach_Header_64 :: struct {
    magic:      u32; /* mach magic number identifier */
    cputype:    s32; /* cpu specifier */
    cpusubtype: s32; /* machine specifier */
    filetype:   u32; /* type of file */
    ncmds:      u32; /* number of load commands */
    sizeofcmds: u32; /* the size of all the load commands */
    flags:      u32; /* flags */
    reserved:   u32; /* reserved */
}

Load_Command :: struct {
    cmd:     u32; /* type of load command */
    cmdsize: u32; /* total size of command in bytes */
}

Segment_Command_64 :: struct {
    cmd:      u32; /* LC_SEGMENT_64 */
    cmdsize:  u32; /* includes sizeof section_64 structs */
    segname:  [16] u8; /* segment name */
    vmaddr:   u64; /* memory address of this segment */
    vmsize:   u64; /* memory size of this segment */
    fileoff:  u64; /* file offset of this segment */
    filesize: u64; /* amount to map from the file */
    maxprot:  s32; /* maximum VM protection */
    initprot: s32; /* initial VM protection */
    nsects:   u32; /* number of sections in segment */
    flags:    u32; /* flags */
}

Sym_Tab_Command :: struct {
    cmd:     u32; /* LC_SYMTAB */
    cmdsize: u32; /* sizeof(struct symtab_command) */
    symoff:  u32; /* symbol table offset */
    nsyms:   u32; /* number of symbol table entries */
    stroff:  u32; /* string table offset */
    strsize: u32; /* string table size in bytes */
}

nlist_64 :: struct {
    n_un: struct {
        n_strx: u32; /* index into the string table */
    };

    n_type:  u8; /* type flag, see below */
    n_sect:  u8; /* section number or NO_SECT */
    n_desc:  u16; /* see <mach-o/stab.h> */
    n_value: u64; /* value of this symbol (or stab offset) */
}

LC_SEGMENT_64 :: 0x19;
LC_SYMTAB     :: 0x2;
SEG_LINKEDIT  :: "__LINKEDIT";

_dyld_image_count :: () -> u32 #foreign libSystem;
_dyld_get_image_name :: (image_index: u32) -> *u8 #foreign libSystem;
_dyld_get_image_vmaddr_slide :: (image_index: u32) -> u64 #foreign libSystem;
_dyld_get_image_header :: (image_index: u32) -> *Mach_Header_64 #foreign libSystem;
libSystem :: #library,system "libSystem";
