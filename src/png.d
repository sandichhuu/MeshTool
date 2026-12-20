module png;

import core.stdc.stdlib;
import core.stdc.string;
import util;

uint crc32(const(ubyte)* data, size_t len)
{
    __gshared uint[256] table;
    __gshared bool tableReady = false;
    if (!tableReady)
    {
        for (uint i = 0; i < 256; ++i)
        {
            uint c = i;
            for (int k = 0; k < 8; ++k)
                c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            table[i] = c;
        }
        tableReady = true;
    }
    uint c = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; ++i)
        c = table[(c ^ data[i]) & 0xFF] ^ (c >> 8);
    return c ^ 0xFFFFFFFFu;
}

uint adler32(const(ubyte)* data, size_t len)
{
    uint a = 1;
    uint b = 0;
    for (size_t i = 0; i < len; ++i)
    {
        a = (a + data[i]) % 65521;
        b = (b + a) % 65521;
    }
    return (b << 16) | a;
}

Bytes zlibStore(const(ubyte)* data, size_t len)
{
    Bytes res;
    res.add(cast(ubyte) 0x78);
    res.add(cast(ubyte) 0x01);
    size_t i = 0;
    while (true)
    {
        size_t chunk = len - i;
        bool last = true;
        if (chunk > 65535)
        {
            chunk = 65535;
            last = false;
        }
        res.add(last ? cast(ubyte) 1 : cast(ubyte) 0);
        res.addU16LE(cast(uint) chunk);
        res.addU16LE(cast(uint) (~chunk & 0xFFFF));
        res.add(data + i, chunk);
        i += chunk;
        if (last)
            break;
    }
    uint ad = adler32(data, len);
    res.add(cast(ubyte)((ad >> 24) & 0xFF));
    res.add(cast(ubyte)((ad >> 16) & 0xFF));
    res.add(cast(ubyte)((ad >> 8) & 0xFF));
    res.add(cast(ubyte)(ad & 0xFF));
    return res;
}

private void addChunk(Bytes* res, string type, const(ubyte)* data, size_t len)
{
    res.addU32BE(cast(uint) len);
    size_t start = res.len;
    res.add(cast(const(ubyte)*) type.ptr, 4);
    res.add(data, len);
    res.addU32BE(crc32(res.data + start, res.len - start));
}

Bytes pngEncode(uint w, uint h, const(ubyte)* rgba)
{
    Bytes res;
    res.add(cast(const(ubyte)*) "\x89PNG\r\n\x1a\n", 8);
    Bytes ihdr;
    ihdr.addU32BE(w);
    ihdr.addU32BE(h);
    ihdr.add(8);
    ihdr.add(6);
    ihdr.add(0);
    ihdr.add(0);
    ihdr.add(0);
    addChunk(&res, "IHDR", ihdr.data, ihdr.len);
    size_t stride = cast(size_t) w * 4;
    size_t rawLen = (stride + 1) * cast(size_t) h;
    if (rawLen < stride + 1 || rawLen > (cast(size_t) 1) << 30)
        oom();
    Bytes raw;
    raw.reserve(rawLen);
    for (uint y = 0; y < h; ++y)
    {
        raw.add(0);
        raw.add(rgba + cast(size_t) y * stride, stride);
    }
    Bytes idat = zlibStore(raw.data, raw.len);
    addChunk(&res, "IDAT", idat.data, idat.len);
    addChunk(&res, "IEND", null, 0);
    return res;
}

private uint be32(const(ubyte)* p)
{
    return (cast(uint) p[0] << 24) | (cast(uint) p[1] << 16)
        | (cast(uint) p[2] << 8) | cast(uint) p[3];
}

private uint le16(const(ubyte)* p)
{
    return cast(uint) p[0] | (cast(uint) p[1] << 8);
}

struct Bits
{
    const(ubyte)* d;
    size_t n;
    size_t pos;
}

int readBits(Bits* b, int k)
{
    int v = 0;
    for (int i = 0; i < k; ++i)
    {
        size_t bytePos = b.pos >> 3;
        if (bytePos >= b.n)
            return -1;
        int bit = (b.d[bytePos] >> (b.pos & 7)) & 1;
        b.pos += 1;
        v |= bit << i;
    }
    return v;
}

struct Huff
{
    uint[16] counts;
    uint* symbols;
    size_t nsym;
}

void huffBuild(ref Huff h, const(uint)* lengths, size_t nsym)
{
    for (size_t i = 0; i < 16; ++i)
        h.counts[i] = 0;
    for (size_t i = 0; i < nsym; ++i)
        h.counts[lengths[i]]++;
    h.counts[0] = 0;
    uint[16] left;
    left[1] = 0;
    for (int l = 2; l <= 15; ++l)
        left[l] = left[l - 1] + h.counts[l - 1];
    h.symbols = cast(uint*) xmalloc(nsym * uint.sizeof);
    h.nsym = nsym;
    for (size_t i = 0; i < nsym; ++i)
    {
        if (lengths[i])
            h.symbols[left[lengths[i]]++] = cast(uint) i;
    }
}

int huffDecode(Bits* b, ref Huff h)
{
    int code = 0;
    int first = 0;
    int index = 0;
    for (int l = 1; l <= 15; ++l)
    {
        int bit = readBits(b, 1);
        if (bit < 0)
            return -1;
        code += bit;
        int count = cast(int) h.counts[l];
        if (code - first < count)
            return cast(int) h.symbols[index + (code - first)];
        first += count;
        first <<= 1;
        code <<= 1;
        index += count;
    }
    return -1;
}

bool inflate(const(ubyte)* src, size_t srcLen, ubyte* dst, size_t dstLen, size_t* resLen)
{
    Bits b;
    b.d = src;
    b.n = srcLen;
    b.pos = 0;
    if (srcLen < 2)
        return false;
    b.pos = 16;
    size_t op = 0;
    bool lastBlock = false;
    while (!lastBlock)
    {
        int last = readBits(&b, 1);
        int type = readBits(&b, 2);
        if (last < 0 || type < 0)
            return false;
        lastBlock = last != 0;
        if (type == 0)
        {
            b.pos = (b.pos + 7) & ~cast(size_t) 7;
            size_t bytePos = b.pos >> 3;
            if (bytePos + 4 > srcLen)
                return false;
            uint blen = le16(src + bytePos);
            uint nlen = le16(src + bytePos + 2);
            if ((~blen & 0xFFFF) != nlen)
                return false;
            if (bytePos + 4 + blen > srcLen || op + blen > dstLen)
                return false;
            memcpy(dst + op, src + bytePos + 4, blen);
            op += blen;
            b.pos = (bytePos + 4 + blen) * 8;
        }
        else if (type == 1 || type == 2)
        {
            Huff lit;
            Huff dist;
            scope (exit) free(lit.symbols);
            scope (exit) free(dist.symbols);
            if (type == 1)
            {
                uint[288] ll;
                for (size_t i = 0; i < 144; ++i)
                    ll[i] = 8;
                for (size_t i = 144; i < 256; ++i)
                    ll[i] = 9;
                for (size_t i = 256; i < 280; ++i)
                    ll[i] = 7;
                for (size_t i = 280; i < 288; ++i)
                    ll[i] = 8;
                huffBuild(lit, ll.ptr, 288);
                uint[30] dl;
                for (size_t i = 0; i < 30; ++i)
                    dl[i] = 5;
                huffBuild(dist, dl.ptr, 30);
            }
            else
            {
                static const(uint)[] clOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
                int hlit = readBits(&b, 5) + 257;
                int hdist = readBits(&b, 5) + 1;
                int hclen = readBits(&b, 4) + 4;
                if (hlit < 257 || hlit > 286 || hdist < 1 || hclen < 4)
                    return false;
                uint[19] clLens;
                for (int i = 0; i < 19; ++i)
                    clLens[i] = 0;
                for (int i = 0; i < hclen; ++i)
                {
                    int length = readBits(&b, 3);
                    if (length < 0)
                        return false;
                    clLens[clOrder[i]] = cast(uint) length;
                }
                Huff clh;
                scope (exit) free(clh.symbols);
                huffBuild(clh, clLens.ptr, 19);
                uint[288 + 30] lens;
                size_t need = cast(size_t) hlit + cast(size_t) hdist;
                size_t li = 0;
                while (li < need)
                {
                    int sym = huffDecode(&b, clh);
                    if (sym < 0)
                        return false;
                    if (sym < 16)
                    {
                        lens[li++] = cast(uint) sym;
                    }
                    else if (sym == 16)
                    {
                        if (!li)
                            return false;
                        int rep = readBits(&b, 2) + 3;
                        uint prev = lens[li - 1];
                        while (rep-- && li < need)
                            lens[li++] = prev;
                    }
                    else if (sym == 17)
                    {
                        int rep = readBits(&b, 3) + 3;
                        while (rep-- && li < need)
                            lens[li++] = 0;
                    }
                    else
                    {
                        int rep = readBits(&b, 7) + 11;
                        while (rep-- && li < need)
                            lens[li++] = 0;
                    }
                }
                huffBuild(lit, lens.ptr, cast(size_t) hlit);
                huffBuild(dist, lens.ptr + hlit, cast(size_t) hdist);
            }
            static const(int)[] lenBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
                35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
            static const(int)[] lenExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
                3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
            static const(int)[] distBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
                257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
            static const(int)[] distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
                7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
            while (true)
            {
                int sym = huffDecode(&b, lit);
                if (sym < 0)
                    return false;
                if (sym == 256)
                    break;
                if (sym < 256)
                {
                    if (op >= dstLen)
                        return false;
                    dst[op++] = cast(ubyte) sym;
                }
                else
                {
                    int idx = sym - 257;
                    if (idx < 0 || idx >= 29)
                        return false;
                    int extra = readBits(&b, lenExtra[idx]);
                    if (extra < 0)
                        return false;
                    size_t len = cast(size_t)(lenBase[idx] + extra);
                    int dsym = huffDecode(&b, dist);
                    if (dsym < 0 || dsym >= 30)
                        return false;
                    int dextra = readBits(&b, distExtra[dsym]);
                    if (dextra < 0)
                        return false;
                    size_t back = cast(size_t)(distBase[dsym] + dextra);
                    if (back == 0 || back > op)
                        return false;
                    if (op + len > dstLen)
                        return false;
                    for (size_t k = 0; k < len; ++k)
                        dst[op + k] = dst[op + k - back];
                    op += len;
                }
            }
        }
        else
        {
            return false;
        }
    }
    if (op != dstLen)
        return false;
    size_t bytePos = (b.pos + 7) >> 3;
    if (bytePos + 4 > srcLen)
        return false;
    uint ad = be32(src + bytePos);
    if (ad != adler32(dst, dstLen))
        return false;
    *resLen = op;
    return true;
}

struct PngImage
{
    uint w = 0;
    uint h = 0;
    ubyte* rgba = null;
    size_t rgbaLen = 0;
}

bool pngInfo(const(ubyte)* data, size_t len, uint* w, uint* h)
{
    if (len < 8 + 25)
        return false;
    static const(ubyte)[] sig = [0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'];
    for (size_t i = 0; i < 8; ++i)
    {
        if (data[i] != sig[i])
            return false;
    }
    size_t pos = 8;
    if (pos + 8 > len)
        return false;
    uint clen = be32(data + pos);
    if (clen != 13 || pos + 12 + clen > len)
        return false;
    if (data[pos + 4] != 'I' || data[pos + 5] != 'H' || data[pos + 6] != 'D' || data[pos + 7] != 'R')
        return false;
    *w = be32(data + pos + 8);
    *h = be32(data + pos + 12);
    return *w > 0 && *h > 0;
}

private bool channelsFor(uint colorType, uint* channels)
{
    if (colorType == 0)
        *channels = 1;
    else if (colorType == 2)
        *channels = 3;
    else if (colorType == 3)
        *channels = 1;
    else if (colorType == 4)
        *channels = 2;
    else if (colorType == 6)
        *channels = 4;
    else
        return false;
    return true;
}

private bool validDepthFor(uint colorType, uint depth)
{
    if (colorType == 0)
        return depth == 1 || depth == 2 || depth == 4 || depth == 8 || depth == 16;
    if (colorType == 2)
        return depth == 8 || depth == 16;
    if (colorType == 3)
        return depth == 1 || depth == 2 || depth == 4 || depth == 8;
    if (colorType == 4)
        return depth == 8 || depth == 16;
    if (colorType == 6)
        return depth == 8 || depth == 16;
    return false;
}

private int iabs(int v)
{
    return v < 0 ? -v : v;
}

private uint readSample(const(ubyte)* line, size_t idx, uint depth, size_t lineBytes)
{
    size_t bitPos = idx * depth;
    size_t bytePos = bitPos >> 3;
    if (bytePos >= lineBytes)
        return 0;
    if (depth >= 8)
    {
        uint v = cast(uint) line[bytePos];
        if (depth == 16)
        {
            if (bytePos + 1 >= lineBytes)
                return v << 8;
            v = (v << 8) | line[bytePos + 1];
        }
        return v;
    }
    uint shift = 8 - cast(uint) depth - cast(uint)(bitPos & 7);
    uint mask = (1u << depth) - 1;
    return (cast(uint) line[bytePos] >> shift) & mask;
}

private uint expand8(uint v, uint depth)
{
    if (depth >= 16)
        return v >> 8;
    if (depth == 8)
        return v;
    uint max = (1u << depth) - 1;
    return cast(uint)(v * 255 / max);
}

enum size_t pngDecodeMemoryBudget = (cast(size_t) 1) << 30;

struct PngSizes
{
    size_t bytesPerLine;
    size_t rawLen;
    size_t rgbaLen;
}

bool pngDecodeSizes(uint w, uint h, uint channels, uint depth, PngSizes* sizes)
{
    ulong rowBits = cast(ulong) w * cast(ulong) channels * cast(ulong) depth;
    ulong bytesPerLine = (rowBits + 7) / 8 + 1;
    ulong pixels = cast(ulong) w * cast(ulong) h;
    if (bytesPerLine > size_t.max || pixels > size_t.max / 4)
        return false;
    if (h != 0 && bytesPerLine > size_t.max / h)
        return false;
    size_t rawLen = cast(size_t) bytesPerLine * h;
    size_t rgbaLen = cast(size_t)(pixels * 4);
    if (rawLen > pngDecodeMemoryBudget || rgbaLen > pngDecodeMemoryBudget
        || rawLen + rgbaLen > pngDecodeMemoryBudget)
        return false;
    sizes.bytesPerLine = cast(size_t) bytesPerLine;
    sizes.rawLen = rawLen;
    sizes.rgbaLen = rgbaLen;
    return true;
}

bool pngDecode(const(ubyte)* src, size_t len, PngImage* res, string* err)
{
    static const(ubyte)[] sig = [0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'];
    if (len < 8)
    {
        *err = "not a PNG";
        return false;
    }
    for (size_t i = 0; i < 8; ++i)
    {
        if (src[i] != sig[i])
        {
            *err = "not a PNG";
            return false;
        }
    }
    bool haveIhdr = false;
    bool haveIend = false;
    bool haveIdat = false;
    bool endedIdat = false;
    uint w = 0, h = 0, depth = 0, colorType = 0, interlace = 0;
    Arr!ubyte idat;
    Arr!ubyte plte;
    Arr!ubyte trns;
    scope (exit)
    {
        idat.dispose();
        plte.dispose();
        trns.dispose();
    }
    size_t pos = 8;
    while (pos + 8 <= len)
    {
        uint clen = be32(src + pos);
        if (pos + 12 + clen > len)
        {
            *err = "truncated chunk";
            return false;
        }
        uint crcStored = be32(src + pos + 8 + clen);
        uint crcCalc = crc32(src + pos + 4, 4 + clen);
        if (crcStored != crcCalc)
        {
            *err = "chunk CRC mismatch";
            return false;
        }
        char c4 = cast(char) src[pos + 4];
        char c5 = cast(char) src[pos + 5];
        char c6 = cast(char) src[pos + 6];
        char c7 = cast(char) src[pos + 7];
        const(ubyte)* cdata = src + pos + 8;
        bool isIdat = c4 == 'I' && c5 == 'D' && c6 == 'A' && c7 == 'T';
        if (haveIdat && !isIdat)
            endedIdat = true;
        if (c4 == 'I' && c5 == 'H' && c6 == 'D' && c7 == 'R')
        {
            if (pos != 8)
            {
                *err = "duplicate IHDR";
                return false;
            }
            if (clen != 13)
            {
                *err = "bad IHDR";
                return false;
            }
            w = be32(cdata);
            h = be32(cdata + 4);
            depth = cdata[8];
            colorType = cdata[9];
            if (cdata[10] != 0)
            {
                *err = "bad compression method";
                return false;
            }
            if (cdata[11] != 0)
            {
                *err = "bad filter method";
                return false;
            }
            interlace = cdata[12];
            haveIhdr = true;
        }
        else if (pos == 8)
        {
            *err = "missing IHDR";
            return false;
        }
        else if (isIdat)
        {
            if (endedIdat)
            {
                *err = "nonconsecutive IDAT";
                return false;
            }
            haveIdat = true;
            idat.add(cdata, clen);
        }
        else if (c4 == 'P' && c5 == 'L' && c6 == 'T' && c7 == 'E')
        {
            if (haveIdat || plte.len || trns.len || colorType == 0 || colorType == 4
                || !clen || clen % 3 || clen > 768
                || (colorType == 3 && depth < 8 && clen / 3 > (1u << depth)))
            {
                *err = "bad palette";
                return false;
            }
            plte.add(cdata, clen);
        }
        else if (c4 == 't' && c5 == 'R' && c6 == 'N' && c7 == 'S')
        {
            if (haveIdat || trns.len || !clen || colorType == 4 || colorType == 6
                || (colorType == 3 && !plte.len))
            {
                *err = "bad tRNS";
                return false;
            }
            trns.add(cdata, clen);
        }
        else if (c4 == 'I' && c5 == 'E' && c6 == 'N' && c7 == 'D')
        {
            if (clen != 0)
            {
                *err = "bad IEND";
                return false;
            }
            haveIend = true;
            break;
        }
        else if ((src[pos + 4] & 0x20) == 0)
        {
            *err = "unsupported critical chunk";
            return false;
        }
        pos += 12 + clen;
    }
    if (!haveIhdr)
    {
        *err = "missing IHDR";
        return false;
    }
    if (!haveIend)
    {
        *err = "missing IEND";
        return false;
    }
    if (w == 0 || h == 0)
    {
        *err = "bad image size";
        return false;
    }
    if (interlace != 0)
    {
        if (interlace == 1)
        {
            *err = "interlaced PNG is not supported";
        }
        else
        {
            *err = "invalid interlace method";
        }
        return false;
    }
    uint channels;
    if (!channelsFor(colorType, &channels))
    {
        *err = "unsupported color type";
        return false;
    }
    if (!validDepthFor(colorType, depth))
    {
        *err = colorType == 3 ? "unsupported palette depth" : "unsupported bit depth";
        return false;
    }
    if (colorType == 3 && (plte.len % 3 != 0 || !plte.len))
    {
        *err = "bad palette";
        return false;
    }
    uint trnsMask = depth >= 16 ? 0xFFFFu : ((1u << depth) - 1);
    bool trnsGray = false;
    bool trnsRGB = false;
    uint trnsR = 0;
    uint trnsG = 0;
    uint trnsB = 0;
    if (colorType == 0)
    {
        if (trns.len && trns.len != 2)
        {
            *err = "bad tRNS";
            return false;
        }
        if (trns.len)
        {
            trnsGray = true;
            trnsG = ((cast(uint) trns[0] << 8) | trns[1]) & trnsMask;
        }
    }
    else if (colorType == 2)
    {
        if (trns.len && trns.len != 6)
        {
            *err = "bad tRNS";
            return false;
        }
        if (trns.len)
        {
            trnsRGB = true;
            trnsR = ((cast(uint) trns[0] << 8) | trns[1]) & trnsMask;
            trnsG = ((cast(uint) trns[2] << 8) | trns[3]) & trnsMask;
            trnsB = ((cast(uint) trns[4] << 8) | trns[5]) & trnsMask;
        }
    }
    else if (colorType == 3 && trns.len > plte.len / 3)
    {
        *err = "bad tRNS";
        return false;
    }
    PngSizes sizes;
    if (!pngDecodeSizes(w, h, channels, depth, &sizes))
    {
        *err = "image too large";
        return false;
    }
    size_t bytesPerLine = sizes.bytesPerLine;
    size_t pixelBytes = bytesPerLine - 1;
    size_t rawLen = sizes.rawLen;
    ubyte* raw = cast(ubyte*) xmalloc(rawLen);
    size_t got = 0;
    if (!inflate(idat.data, idat.len, raw, rawLen, &got) || got != rawLen)
    {
        free(raw);
        *err = "decompression failed";
        return false;
    }
    uint unit = channels * depth / 8;
    if (!unit)
        unit = 1;
    for (size_t y = 0; y < h; ++y)
    {
        ubyte* line = raw + y * bytesPerLine + 1;
        int f = raw[y * bytesPerLine];
        if (f == 1)
        {
            for (size_t x = unit; x < pixelBytes; ++x)
                line[x] = cast(ubyte)(line[x] + line[x - unit]);
        }
        else if (f == 2)
        {
            if (y > 0)
            {
                ubyte* above = raw + (y - 1) * bytesPerLine + 1;
                for (size_t x = 0; x < pixelBytes; ++x)
                    line[x] = cast(ubyte)(line[x] + above[x]);
            }
        }
        else if (f == 3)
        {
            for (size_t x = 0; x < pixelBytes; ++x)
            {
                int a = x >= unit ? line[x - unit] : 0;
                int b = y > 0 ? raw[(y - 1) * bytesPerLine + 1 + x] : 0;
                line[x] = cast(ubyte)(line[x] + (a + b) / 2);
            }
        }
        else if (f == 4)
        {
            for (size_t x = 0; x < pixelBytes; ++x)
            {
                int a = x >= unit ? line[x - unit] : 0;
                int b = y > 0 ? raw[(y - 1) * bytesPerLine + 1 + x] : 0;
                int c = (y > 0 && x >= unit) ? raw[(y - 1) * bytesPerLine + 1 + x - unit] : 0;
                int p = a + b - c;
                int pa = iabs(p - a);
                int pb = iabs(p - b);
                int pc = iabs(p - c);
                int pr = (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
                line[x] = cast(ubyte)(line[x] + pr);
            }
        }
        else if (f != 0)
        {
            *err = "bad filter";
            free(raw);
            return false;
        }
    }
    res.w = w;
    res.h = h;
    res.rgbaLen = sizes.rgbaLen;
    res.rgba = cast(ubyte*) xmalloc(res.rgbaLen);
    for (size_t y = 0; y < h; ++y)
    {
        const(ubyte)* line = raw + y * bytesPerLine + 1;
        for (size_t x = 0; x < w; ++x)
        {
            ubyte* px = res.rgba + (y * w + x) * 4;
            if (colorType == 0)
            {
                uint g = readSample(line, x, depth, pixelBytes);
                uint eg = expand8(g, depth);
                px[0] = cast(ubyte) eg;
                px[1] = cast(ubyte) eg;
                px[2] = cast(ubyte) eg;
                px[3] = (trnsGray && g == trnsG) ? cast(ubyte) 0 : cast(ubyte) 255;
            }
            else if (colorType == 2)
            {
                uint r = readSample(line, x * 3, depth, pixelBytes);
                uint g = readSample(line, x * 3 + 1, depth, pixelBytes);
                uint b = readSample(line, x * 3 + 2, depth, pixelBytes);
                px[0] = cast(ubyte) expand8(r, depth);
                px[1] = cast(ubyte) expand8(g, depth);
                px[2] = cast(ubyte) expand8(b, depth);
                px[3] = (trnsRGB && r == trnsR && g == trnsG && b == trnsB) ? cast(ubyte) 0 : cast(ubyte) 255;
            }
            else if (colorType == 4)
            {
                uint g = expand8(readSample(line, x * 2, depth, pixelBytes), depth);
                uint a = expand8(readSample(line, x * 2 + 1, depth, pixelBytes), depth);
                px[0] = cast(ubyte) g;
                px[1] = cast(ubyte) g;
                px[2] = cast(ubyte) g;
                px[3] = cast(ubyte) a;
            }
            else if (colorType == 6)
            {
                px[0] = cast(ubyte) expand8(readSample(line, x * 4, depth, pixelBytes), depth);
                px[1] = cast(ubyte) expand8(readSample(line, x * 4 + 1, depth, pixelBytes), depth);
                px[2] = cast(ubyte) expand8(readSample(line, x * 4 + 2, depth, pixelBytes), depth);
                px[3] = cast(ubyte) expand8(readSample(line, x * 4 + 3, depth, pixelBytes), depth);
            }
            else
            {
                uint idx = readSample(line, x, depth, pixelBytes);
                if (idx * 3 + 2 >= plte.len)
                {
                    free(raw);
                    free(res.rgba);
                    res.rgba = null;
                    res.rgbaLen = 0;
                    *err = "palette index out of range";
                    return false;
                }
                px[0] = plte[idx * 3];
                px[1] = plte[idx * 3 + 1];
                px[2] = plte[idx * 3 + 2];
                px[3] = (trns.len && idx < trns.len) ? trns[idx] : cast(ubyte) 255;
            }
        }
    }
    free(raw);
    return true;
}


