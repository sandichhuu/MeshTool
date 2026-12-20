module util;

import core.stdc.stdio;
import core.stdc.stdlib;
import core.stdc.string;
import core.stdc.math;
import core.sys.windows.windows;

extern (C) FILE* _wfopen(const(ushort)* filename, const(ushort)* mode);
extern (C) DWORD GetFileAttributesW(const(ushort)* pathName);
extern (C) BOOL DeleteFileW(const(ushort)* pathName);
extern (C) BOOL MoveFileExW(const(ushort)* existingName, const(ushort)* newName, DWORD flags);
extern (C) HANDLE CreateFileW(const(ushort)* fileName, DWORD access, DWORD share, void* security, DWORD creation, DWORD flagsAndAttributes, HANDLE templateFile);
extern (C) DWORD GetFullPathNameW(const(ushort)* pathName, DWORD bufferSize, ushort* buffer, ushort** filePart);
extern (C) int MultiByteToWideChar(uint codePage, DWORD flags, const(char)* mbStr, int cbMultiByte, ushort* wideStr, int cchWideChar);
extern (C) int WideCharToMultiByte(uint codePage, DWORD flags, const(ushort)* wideStr, int cchWideChar, char* mbStr, int cbMultiByte, const(char)* defChar, BOOL* usedDefaultChar);

enum EC
{
    ok = 0,
    args = 2,
    data = 3,
    file = 4
}

void oom()
{
    fputs("error: out of memory\n", stderr);
    exit(1);
}

void* xmalloc(size_t n)
{
    void* p = malloc(n);
    if (!p)
        oom();
    return p;
}

void* xcalloc(size_t n)
{
    void* p = calloc(1, n);
    if (!p)
        oom();
    return p;
}

struct Arr(T)
{
    T* data = null;
    size_t len = 0;
    size_t cap = 0;

    void reserve(size_t need)
    {
        if (need <= cap)
            return;
        if (need > size_t.max / T.sizeof)
            oom();
        size_t want = cap ? cap * 2 : 16;
        if (need > want || want < cap)
            want = need;
        if (want > size_t.max / T.sizeof)
            oom();
        T* nd = cast(T*) realloc(data, want * T.sizeof);
        if (!nd)
            oom();
        data = nd;
        cap = want;
    }

    void add(T v)
    {
        reserve(len + 1);
        data[len] = v;
        len++;
    }

    void add(const(T)* src, size_t n)
    {
        if (!n)
            return;
        if (n > size_t.max - len)
            oom();
        reserve(len + n);
        memcpy(data + len, src, n * T.sizeof);
        len += n;
    }

    ref T opIndex(size_t i)
    {
        return data[i];
    }

    void clear()
    {
        len = 0;
    }

    void dispose()
    {
        free(data);
        data = null;
        len = 0;
        cap = 0;
    }
}

struct Str
{
    char* data = null;
    size_t len = 0;
    size_t cap = 0;

    void reserve(size_t need)
    {
        if (need <= cap)
            return;
        size_t want = cap ? cap * 2 : 128;
        if (need > want || want < cap)
            want = need;
        char* nd = cast(char*) realloc(data, want);
        if (!nd)
            oom();
        data = nd;
        cap = want;
    }

    void add(const(char)[] s)
    {
        if (!s.length)
            return;
        reserve(len + s.length + 1);
        memcpy(data + len, s.ptr, s.length);
        len += s.length;
        data[len] = 0;
    }

    void addc(char c)
    {
        reserve(len + 2);
        data[len++] = c;
        data[len] = 0;
    }

    void addInt(long v)
    {
        char[24] tmp;
        size_t n = 0;
        bool neg = v < 0;
        ulong uv = neg ? cast(ulong)(-(v + 1)) + 1 : cast(ulong) v;
        do
        {
            tmp[n++] = cast(char)('0' + uv % 10);
            uv /= 10;
        } while (uv);
        if (neg)
            tmp[n++] = '-';
        while (n)
            addc(tmp[--n]);
    }

    void addReal(double v)
    {
        char[64] tmp;
        int n = fmtReal(v, tmp.ptr, tmp.length);
        if (n < 0)
            return;
        add(tmp[0 .. n]);
    }

    string str()
    {
        if (!len)
            return "";
        return cast(string) data[0 .. len];
    }
}

int fmtReal(double v, char* dst, size_t cap)
{
    if (cap == 0)
        return 0;
    if (v == 0)
    {
        dst[0] = '0';
        if (cap > 1)
            dst[1] = 0;
        return 1;
    }
    for (int p = 1; p <= 17; ++p)
    {
        int n = snprintf(dst, cap, "%.*g", p, v);
        if (n < 0)
            return n;
        if (strtod(dst, null) == v)
            return n;
    }
    return snprintf(dst, cap, "%.17g", v);
}

struct Bytes
{
    ubyte* data = null;
    size_t len = 0;
    size_t cap = 0;

    void reserve(size_t need)
    {
        if (need <= cap)
            return;
        size_t want = cap ? cap * 2 : 256;
        if (need > want || want < cap)
            want = need;
        ubyte* nd = cast(ubyte*) realloc(data, want);
        if (!nd)
            oom();
        data = nd;
        cap = want;
    }

    void add(ubyte b)
    {
        reserve(len + 1);
        data[len++] = b;
    }

    void add(const(ubyte)* src, size_t n)
    {
        if (!n)
            return;
        reserve(len + n);
        memcpy(data + len, src, n);
        len += n;
    }

    void addU16LE(uint v)
    {
        add(cast(ubyte)(v & 0xFF));
        add(cast(ubyte)((v >> 8) & 0xFF));
    }

    void addU32LE(uint v)
    {
        add(cast(ubyte)(v & 0xFF));
        add(cast(ubyte)((v >> 8) & 0xFF));
        add(cast(ubyte)((v >> 16) & 0xFF));
        add(cast(ubyte)((v >> 24) & 0xFF));
    }

    void addU32BE(uint v)
    {
        add(cast(ubyte)((v >> 24) & 0xFF));
        add(cast(ubyte)((v >> 16) & 0xFF));
        add(cast(ubyte)((v >> 8) & 0xFF));
        add(cast(ubyte)(v & 0xFF));
    }
}

private ushort* toUtf16Z(string s)
{
    for (size_t i = 0; i < s.length; ++i)
    {
        if (s[i] == 0)
            return null;
    }
    int n = MultiByteToWideChar(CP_UTF8, 0, cast(const(char)*) s.ptr, cast(int) s.length, null, 0);
    if (n <= 0)
        return null;
    ushort* buf = cast(ushort*) xmalloc((cast(size_t) n + 1) * ushort.sizeof);
    MultiByteToWideChar(CP_UTF8, 0, cast(const(char)*) s.ptr, cast(int) s.length, buf, n);
    buf[n] = 0;
    return buf;
}

private string utf16ToUtf8(const(ushort)* src, size_t n)
{
    int m = WideCharToMultiByte(CP_UTF8, 0, src, cast(int) n, null, 0, null, null);
    if (m <= 0)
        return "";
    char* buf = cast(char*) xmalloc(cast(size_t) m + 1);
    WideCharToMultiByte(CP_UTF8, 0, src, cast(int) n, buf, m, null, null);
    buf[m] = 0;
    return cast(string) buf[0 .. m];
}

private FILE* openFile(string path, string mode)
{
    ushort* wp = toUtf16Z(path);
    ushort* wm = toUtf16Z(mode);
    FILE* f = null;
    if (wp !is null && wm !is null)
        f = _wfopen(wp, wm);
    if (wp !is null)
        free(wp);
    if (wm !is null)
        free(wm);
    return f;
}

bool readFile(string path, Bytes* res)
{
    FILE* f = openFile(path, "rb");
    if (!f)
        return false;
    if (fseek(f, 0, SEEK_END) != 0)
    {
        fclose(f);
        return false;
    }
    long sz = ftell(f);
    if (sz < 0)
    {
        fclose(f);
        return false;
    }
    if (fseek(f, 0, SEEK_SET) != 0)
    {
        fclose(f);
        return false;
    }
    res.len = cast(size_t) sz;
    res.data = cast(ubyte*) xmalloc(res.len + 1);
    size_t rd = fread(res.data, 1, res.len, f);
    fclose(f);
    res.len = rd;
    res.data[rd] = 0;
    return true;
}

bool writeFile(string path, const(ubyte)* data, size_t len)
{
    FILE* f = openFile(path, "wb");
    if (!f)
        return false;
    size_t wr = fwrite(data, 1, len, f);
    if (wr != len)
    {
        fclose(f);
        return false;
    }
    if (fclose(f) != 0)
        return false;
    return true;
}

bool fileExists(string path)
{
    ushort* wp = toUtf16Z(path);
    if (wp is null)
        return false;
    DWORD attr = GetFileAttributesW(wp);
    free(wp);
    return attr != INVALID_FILE_ATTRIBUTES;
}

bool deleteFile(string path)
{
    ushort* wp = toUtf16Z(path);
    if (wp is null)
        return false;
    BOOL ok = DeleteFileW(wp);
    free(wp);
    return ok != 0;
}

bool atomicReplace(string src, string dst)
{
    ushort* ws = toUtf16Z(src);
    ushort* wd = toUtf16Z(dst);
    if (ws is null || wd is null)
    {
        if (ws !is null)
            free(ws);
        if (wd !is null)
            free(wd);
        return false;
    }
    BOOL ok = MoveFileExW(ws, wd, MOVEFILE_REPLACE_EXISTING);
    free(ws);
    free(wd);
    return ok != 0;
}

private struct LockSlot
{
    string path = null;
    HANDLE handle = INVALID_HANDLE_VALUE;
}

__gshared LockSlot[8] lockSlots;

private string lockPathOf(string path)
{
    if (!path.length || path[$ - 1] == '.' || path[$ - 1] == ' ')
        return null;
    string full;
    if (!resolveFullPath(path, &full))
        return null;
    scope (exit) free(cast(void*) full.ptr);
    Str s;
    s.add(full);
    s.add(".lock");
    return s.str();
}

private HANDLE openLock(string lockPath)
{
    ushort* wp = toUtf16Z(lockPath);
    if (wp is null)
        return INVALID_HANDLE_VALUE;
    HANDLE h = CreateFileW(wp, GENERIC_WRITE, 0, null, OPEN_EXISTING, 0, null);
    if (h == INVALID_HANDLE_VALUE && GetLastError() == ERROR_FILE_NOT_FOUND)
        h = CreateFileW(wp, GENERIC_WRITE, 0, null, CREATE_NEW, 0, null);
    free(wp);
    return h;
}

bool lockProject(string path)
{
    string lockPath = lockPathOf(path);
    if (!lockPath.length)
        return false;
    scope (exit) free(cast(void*) lockPath.ptr);
    for (int attempt = 0; attempt < 100; ++attempt)
    {
        HANDLE h = openLock(lockPath);
        if (h != INVALID_HANDLE_VALUE)
        {
            for (size_t i = 0; i < lockSlots.length; ++i)
            {
                if (lockSlots[i].handle == INVALID_HANDLE_VALUE)
                {
                    lockSlots[i].path = lockPath;
                    lockPath = null;
                    lockSlots[i].handle = h;
                    return true;
                }
            }
            CloseHandle(h);
            return false;
        }
        Sleep(20);
    }
    return false;
}

void unlockProject(string path)
{
    string lockPath = lockPathOf(path);
    if (!lockPath.length)
        return;
    scope (exit) free(cast(void*) lockPath.ptr);
    for (size_t i = 0; i < lockSlots.length; ++i)
    {
        if (lockSlots[i].handle != INVALID_HANDLE_VALUE && !strCaseCmp(lockSlots[i].path, lockPath))
        {
            CloseHandle(lockSlots[i].handle);
            lockSlots[i].handle = INVALID_HANDLE_VALUE;
            deleteFile(lockSlots[i].path);
            free(cast(void*) lockSlots[i].path.ptr);
            lockSlots[i].path = null;
            return;
        }
    }
}

string absPath(string path)
{
    if (!path.length)
        return path;
    if (driveForm(path) == 1)
        return normalizePath(path);
    ushort* wp = toUtf16Z(path);
    if (wp is null)
        return normalizePath(path);
    ushort[2048] buf;
    DWORD n = GetFullPathNameW(wp, cast(DWORD) buf.length, buf.ptr, null);
    free(wp);
    if (n == 0 || n >= buf.length)
        return normalizePath(path);
    string full = utf16ToUtf8(buf.ptr, n);
    scope (exit) free(cast(void*) full.ptr);
    return normalizePath(full);
}

string normalizePath(string path)
{
    size_t start = 0;
    bool unc = false;
    bool rooted = false;
    char drive = 0;
    if (path.length >= 2 && (path[0] == '\\' || path[0] == '/')
        && (path[1] == '\\' || path[1] == '/'))
    {
        unc = true;
        start = 2;
    }
    else if (path.length >= 1 && (path[0] == '\\' || path[0] == '/'))
    {
        rooted = true;
        start = 1;
    }
    else if (path.length >= 2 && path[1] == ':')
    {
        drive = path[0];
        if (path.length >= 3 && (path[2] == '\\' || path[2] == '/'))
        {
            rooted = true;
            start = 3;
        }
        else
            start = 2;
    }
    Arr!string parts;
    scope (exit) parts.dispose();
    size_t uncFloor = 0;
    size_t i = start;
    if (unc)
    {
        while (i < path.length && uncFloor < 2)
        {
            size_t q = i;
            while (q < path.length && path[q] != '\\' && path[q] != '/')
                q++;
            if (q > i)
            {
                parts.add(path[i .. q]);
                uncFloor++;
            }
            i = q + 1;
        }
    }
    while (i < path.length)
    {
        size_t j = i;
        while (j < path.length && path[j] != '\\' && path[j] != '/')
            j++;
        string comp = path[i .. j];
        if (comp.length && comp != ".")
        {
            if (comp == "..")
            {
                if (parts.len > uncFloor && parts.data[parts.len - 1] != "..")
                    parts.len--;
                else if (!rooted && !unc)
                    parts.add("..");
            }
            else
                parts.add(comp);
        }
        i = j + 1;
    }
    Str s;
    if (unc)
        s.add("\\\\");
    else if (drive)
    {
        s.addc(drive);
        s.addc(':');
        if (rooted)
            s.addc('\\');
    }
    else if (rooted)
        s.addc('\\');
    for (size_t k = 0; k < parts.len; ++k)
    {
        if (k)
            s.addc('\\');
        s.add(parts.data[k]);
    }
    if (!s.len)
        s.addc('.');
    return s.str();
}

string dirName(string path)
{
    bool found = false;
    size_t cut = 0;
    for (size_t i = path.length; i-- > 0;)
    {
        char c = path[i];
        if (c == '\\' || c == '/')
        {
            found = true;
            cut = i;
            break;
        }
    }
    if (!found)
        return "";
    if (cut == 1)
        return path[0 .. 1];
    if (cut == 2 && path[1] == ':')
        return path[0 .. 3];
    if (cut == 0)
        return path[0 .. 1];
    return path[0 .. cut];
}

string baseName(string path)
{
    for (size_t i = path.length; i-- > 0;)
    {
        char c = path[i];
        if (c == '\\' || c == '/')
            return path[i + 1 .. path.length];
    }
    return path;
}

string extOf(string path)
{
    string base = baseName(path);
    for (size_t i = base.length; i-- > 0;)
    {
        if (base[i] == '.')
            return base[i .. base.length];
    }
    return "";
}

string changeExt(string path, string newExt)
{
    string base = baseName(path);
    size_t dot = base.length;
    for (size_t i = base.length; i-- > 0;)
    {
        if (base[i] == '.')
        {
            dot = i;
            break;
        }
    }
    Str s;
    s.add(path[0 .. path.length - base.length + dot]);
    s.add(newExt);
    return s.str();
}

private int driveForm(string p)
{
    if (p.length < 2 || p[1] != ':')
        return 0;
    char c = p[0];
    if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')))
        return 0;
    if (p.length >= 3 && (p[2] == '\\' || p[2] == '/'))
        return 1;
    return 2;
}

private int pathStyle(string p)
{
    if (p.length >= 2 && p[1] == ':')
        return 0;
    if (p.length >= 2 && p[0] == '\\' && p[1] == '\\')
        return 1;
    if (p.length && (p[0] == '\\' || p[0] == '/'))
        return 2;
    return 3;
}

string relPath(string fromDir, string target)
{
    string a = normalizePath(fromDir);
    string b = normalizePath(target);
    scope (exit) free(cast(void*) a.ptr);
    scope (exit) free(cast(void*) b.ptr);
    return relativeFromNormalized(a, b);
}

private string relativeFromNormalized(string a, string b)
{
    string resolvedA;
    string resolvedB;
    scope (exit) free(cast(void*) resolvedA.ptr);
    scope (exit) free(cast(void*) resolvedB.ptr);
    Str s;
    if (!b.length)
        return null;
    int sa = pathStyle(a);
    int sb = pathStyle(b);
    if (sa != sb || sa == 3)
    {
        s.add(b);
        return s.str();
    }
    if (sa == 0 && strCaseCmp(a[0 .. 2], b[0 .. 2]) != 0)
    {
        s.add(b);
        return s.str();
    }
    if (driveForm(a) == 2 || driveForm(b) == 2)
    {
        if (driveForm(a) == 2)
            resolvedA = absPath(a);
        if (driveForm(b) == 2)
            resolvedB = absPath(b);
        if (driveForm(resolvedA) == 2 || driveForm(resolvedB) == 2)
        {
            s.add(b);
            return s.str();
        }
        if (resolvedA.length)
            a = resolvedA;
        if (resolvedB.length)
            b = resolvedB;
    }
    Arr!string ap;
    Arr!string bp;
    scope (exit) ap.dispose();
    scope (exit) bp.dispose();
    splitPath(a, &ap);
    splitPath(b, &bp);
    if (sa == 1 && (ap.len < 2 || bp.len < 2
        || strCaseCmp(ap.data[0], bp.data[0]) != 0
        || strCaseCmp(ap.data[1], bp.data[1]) != 0))
    {
        s.add(b);
        return s.str();
    }
    size_t common = 0;
    while (common < ap.len && common < bp.len
        && ap.data[common] != ".." && bp.data[common] != ".."
        && strCaseCmp(ap.data[common], bp.data[common]) == 0)
        common++;
    for (size_t i = common; i < ap.len; ++i)
    {
        if (s.len)
            s.addc('\\');
        s.add("..");
    }
    for (size_t i = common; i < bp.len; ++i)
    {
        if (s.len)
            s.addc('\\');
        s.add(bp.data[i]);
    }
    if (!s.len)
        return ".";
    return s.str();
}

private void splitPath(string path, Arr!(string)* res)
{
    size_t start = 0;
    if (path.length >= 1 && (path[0] == '\\' || path[0] == '/'))
        start = 1;
    else if (path.length >= 3 && path[1] == ':')
        start = 2;
    size_t i = start;
    while (i < path.length)
    {
        size_t j = i;
        while (j < path.length && path[j] != '\\' && path[j] != '/')
            j++;
        if (j > i)
            res.add(path[i .. j]);
        i = j + 1;
    }
}

private bool resolveFullPath(string path, string* res)
{
    ushort* wp = toUtf16Z(path);
    if (wp is null)
        return false;
    ushort[2048] buf;
    DWORD n = GetFullPathNameW(wp, cast(DWORD) buf.length, buf.ptr, null);
    free(wp);
    if (n == 0 || n >= buf.length)
        return false;
    string full = utf16ToUtf8(buf.ptr, n);
    if (!full.length)
        return false;
    scope (exit) free(cast(void*) full.ptr);
    *res = normalizePath(full);
    return true;
}

bool bindTexturePath(string projectDir, string target, string* storedPath, bool* isAbsolute)
{
    string proj;
    string tex;
    if (!resolveFullPath(projectDir, &proj))
        return false;
    scope (exit) free(cast(void*) proj.ptr);
    if (!resolveFullPath(target, &tex))
        return false;
    scope (exit) free(cast(void*) tex.ptr);
    string rel = relativeFromNormalized(proj, tex);
    *storedPath = rel;
    *isAbsolute = pathStyle(rel) != 3;
    return true;
}

int strCaseCmp(string a, string b)
{
    size_t n = a.length < b.length ? a.length : b.length;
    for (size_t i = 0; i < n; ++i)
    {
        char ca = a[i] >= 'A' && a[i] <= 'Z' ? cast(char)(a[i] + 32) : a[i];
        char cb = b[i] >= 'A' && b[i] <= 'Z' ? cast(char)(b[i] + 32) : b[i];
        if (ca != cb)
            return ca < cb ? -1 : 1;
    }
    if (a.length == b.length)
        return 0;
    return a.length < b.length ? -1 : 1;
}

string toLower(string s)
{
    Str r;
    for (size_t i = 0; i < s.length; ++i)
    {
        char c = s[i];
        r.addc(c >= 'A' && c <= 'Z' ? cast(char)(c + 32) : c);
    }
    return r.str();
}

string trim(string s)
{
    size_t a = 0;
    size_t b = s.length;
    while (a < b && isSpace(s[a]))
        a++;
    while (b > a && isSpace(s[b - 1]))
        b--;
    return s[a .. b];
}

private bool isSpace(char c)
{
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

private alias bool function(ubyte* buf, uint len) GenRandomFn;

__gshared ulong rngState = 0;
__gshared bool rngSeeded = false;

private void putLit(char[] buf, string s)
{
    for (size_t i = 0; i < s.length; ++i)
        buf[i] = s[i];
    buf[s.length] = 0;
}

private GenRandomFn loadGenRandom()
{
    char[16] mod;
    putLit(mod, "advapi32.dll");
    HMODULE h = GetModuleHandleA(mod.ptr);
    if (h is null)
        return null;
    char[16] fn;
    putLit(fn, "RtlGenRandom");
    FARPROC p = GetProcAddress(h, fn.ptr);
    if (p is null)
        return null;
    return cast(GenRandomFn) p;
}

private void seedRng()
{
    rngSeeded = true;
    ulong seed = 0x9E3779B97F4A7C15;
    GenRandomFn gr = loadGenRandom();
    if (gr !is null)
    {
        ubyte[64] buf;
        if (gr(buf.ptr, cast(uint) buf.length))
        {
            for (int i = 0; i < 8; ++i)
                seed ^= cast(ulong) buf[i] << (i * 8);
        }
    }
    FILETIME ft;
    GetSystemTimeAsFileTime(&ft);
    seed ^= cast(ulong) ft.dwLowDateTime;
    seed ^= cast(ulong) ft.dwHighDateTime << 32;
    seed ^= cast(ulong) GetCurrentProcessId() << 16;
    seed ^= cast(ulong) GetCurrentThreadId() << 48;
    seed ^= cast(ulong) cast(size_t) xmalloc(8);
    seed ^= cast(ulong) GetTickCount();
    rngState = seed | 1;
}

ulong rngNext()
{
    if (!rngSeeded)
        seedRng();
    rngState ^= rngState << 13;
    rngState ^= rngState >> 7;
    rngState ^= rngState << 17;
    return rngState;
}

string newProjectId()
{
    static const(char)[] hex = "0123456789abcdef";
    Str s;
    for (int i = 0; i < 16; ++i)
        s.addc(hex[rngNext() & 15]);
    return s.str();
}

bool parseDouble(string s, double* res)
{
    s = trim(s);
    if (!s.length || s.length > 63)
        return false;
    char[64] buf;
    memcpy(buf.ptr, s.ptr, s.length);
    buf[s.length] = 0;
    char* end;
    double v = strtod(buf.ptr, &end);
    if (end != buf.ptr + s.length)
        return false;
    if (!isfinite(v))
        return false;
    *res = v;
    return true;
}

bool parseVec(string s, double* res, int n)
{
    size_t start = 0;
    int count = 0;
    while (true)
    {
        size_t j = start;
        while (j < s.length && s[j] != ',')
            j++;
        double v;
        if (!parseDouble(s[start .. j], &v))
            return false;
        if (count < n)
            res[count] = v;
        count++;
        if (j == s.length)
            break;
        start = j + 1;
    }
    return count == n;
}

bool parseId(string s, uint* res)
{
    string t = trim(s);
    if (!t.length || t.length > 12)
        return false;
    char[16] buf;
    memcpy(buf.ptr, t.ptr, t.length);
    buf[t.length] = 0;
    char* end;
    long v = strtoll(buf.ptr, &end, 10);
    if (end != buf.ptr + t.length || v < 1 || cast(ulong) v > cast(ulong) uint.max)
        return false;
    *res = cast(uint) v;
    return true;
}
