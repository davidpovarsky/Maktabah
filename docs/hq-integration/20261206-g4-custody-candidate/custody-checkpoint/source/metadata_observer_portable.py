import os,sys,ctypes,stat,pathlib,hashlib,struct
sys.dont_write_bytecode=True
def require(value, message):
    if not value:
        raise ValueError(message)

def framework_extended_attributes(path, follow):
    """Read every accessible attribute; never treat an unsupported API as empty.

    CPython's os xattr functions are Linux-only. Darwin uses the original
    documented listxattr/getxattr ABI, with no writes or added dependency.
    """
    if sys.platform != 'darwin':
        require(hasattr(os, 'listxattr') and hasattr(os, 'getxattr'),
                'No complete extended-attribute reader on this host')
        raw = {name: os.getxattr(path, name, follow_symlinks=follow)
               for name in os.listxattr(path, follow_symlinks=follow)}
    else:
        import ctypes
        library = ctypes.CDLL(None, use_errno=True)
        listing, reading = library.listxattr, library.getxattr
        listing.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int]
        listing.restype = ctypes.c_ssize_t
        reading.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p,
                           ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int]
        reading.restype = ctypes.c_ssize_t
        encoded = os.fsencode(path)
        # Original sys/xattr.h: expose compression attributes, and inspect the
        # link itself when requested. No XATTR_NOSECURITY or mutation options.
        options = 0x20 | (0 if follow else 0x1)

        def read_buffer(call):
            size = call(None, 0)
            require(0 <= size <= 16 * 1024 * 1024, 'Unreadable or oversized framework attribute')
            buffer = ctypes.create_string_buffer(max(size, 1))
            actual = call(buffer, size)
            require(actual == size, 'Framework attributes changed or could not be read')
            return buffer.raw[:size]

        names = read_buffer(lambda buffer, size: listing(encoded, buffer, size, options))
        require(not names or names.endswith(b'\0'), 'Malformed Darwin attribute list')
        keys = names[:-1].split(b'\0') if names else []
        require(all(keys) and len(set(keys)) == len(keys),
                'Empty or duplicate Darwin attribute name')
        raw = {os.fsdecode(name): read_buffer(
            lambda buffer, size: reading(encoded, name, buffer, size, 0, options)) for name in keys}
    return {name: {'bytes': len(value), 'sha256': hashlib.sha256(value).hexdigest()}
            for name, value in sorted(raw.items())}

lib=ctypes.CDLL(None,use_errno=True)
lib.acl_get_file.argtypes=[ctypes.c_char_p,ctypes.c_int];lib.acl_get_file.restype=ctypes.c_void_p
lib.acl_to_text.argtypes=[ctypes.c_void_p,ctypes.POINTER(ctypes.c_ssize_t)];lib.acl_to_text.restype=ctypes.c_void_p
lib.acl_free.argtypes=[ctypes.c_void_p];lib.acl_free.restype=ctypes.c_int
def sha(path):
 h=hashlib.sha256()
 with path.open("rb") as f:
  while True:
   value=f.read(1024*1024)
   if not value:break
   h.update(value)
 return h.hexdigest()
def acl(path,ino):
 ctypes.set_errno(0);a=lib.acl_get_file(os.fsencode(path),0x100)
 if not a:
  error=ctypes.get_errno()
  assert error==2 and path.lstat().st_ino==ino,("UNREADABLE_ACL",str(path),error)
  return {"present":False,"darwin_absent_errno":2}
 size=ctypes.c_ssize_t();text=lib.acl_to_text(a,ctypes.byref(size));assert text
 try:raw=ctypes.string_at(text,size.value)
 finally:lib.acl_free(text);lib.acl_free(a)
 return {"present":True,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"text":raw.decode()}

class AttrList(ctypes.Structure):
 _fields_=[("bitmapcount",ctypes.c_uint16),("reserved",ctypes.c_uint16),("commonattr",ctypes.c_uint32),("volattr",ctypes.c_uint32),("dirattr",ctypes.c_uint32),("fileattr",ctypes.c_uint32),("forkattr",ctypes.c_uint32)]
lib.getattrlist.argtypes=[ctypes.c_char_p,ctypes.POINTER(AttrList),ctypes.c_void_p,ctypes.c_size_t,ctypes.c_ulong]
lib.getattrlist.restype=ctypes.c_int
def birthtime_ns(path,expected_mtime):
 attrs=AttrList(5,0,0x600,0,0,0,0);buffer=ctypes.create_string_buffer(64)
 rc=lib.getattrlist(os.fsencode(path),ctypes.byref(attrs),buffer,64,0x801)
 assert rc==0,("GETATTRLIST_FAILED",str(path),ctypes.get_errno())
 assert struct.unpack_from("=I",buffer.raw)[0]==36,"GETATTRLIST_LAYOUT"
 birth=struct.unpack_from("=qq",buffer.raw,4);mtime=struct.unpack_from("=qq",buffer.raw,20)
 assert mtime[0]*1000000000+mtime[1]==expected_mtime,"GETATTRLIST_STAT_MTIME_DIFFERENCE"
 assert 0<=birth[1]<1000000000
 return birth[0]*1000000000+birth[1]

def snapshot(root):
 root=pathlib.Path(root);assert root.resolve()==root and not root.is_symlink()
 rows={}
 for path in [root,*sorted(root.rglob("*"))]:
  st=path.lstat();relative=path.relative_to(root).as_posix()
  assert not stat.S_ISLNK(st.st_mode) and (stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode)),("UNEXPECTED_MEMBER",str(path))
  row={"kind":"file" if stat.S_ISREG(st.st_mode) else "directory","mode":stat.S_IMODE(st.st_mode),"uid":st.st_uid,"gid":st.st_gid,"flags":st.st_flags,"mtime_ns":st.st_mtime_ns,"birthtime_ns":birthtime_ns(path,st.st_mtime_ns),"nlink":st.st_nlink,"xattrs":framework_extended_attributes(path,False),"acl":acl(path,st.st_ino),"inode":st.st_ino}
  if stat.S_ISREG(st.st_mode):row.update(bytes=st.st_size,sha256=sha(path),allocated_bytes=st.st_blocks*512)
  rows[relative]=row
 return rows
def equivalence(rows):
 return {path:{k:v for k,v in row.items() if k not in ("inode","allocated_bytes")} for path,row in rows.items()}
