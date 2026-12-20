module png_test;

import core.stdc.string;
import core.stdc.stdlib;
import png;
import util;
import harness;

private void putBE32(ubyte* p, uint v)
{
    p[0] = cast(ubyte)(v >> 24);
    p[1] = cast(ubyte)(v >> 16);
    p[2] = cast(ubyte)(v >> 8);
    p[3] = cast(ubyte) v;
}

private Bytes makeChunk(string type, const(ubyte)* data, size_t len)
{
    Bytes payload;
    payload.reserve(4 + len);
    payload.add(cast(const(ubyte)*) type.ptr, 4);
    payload.add(data, len);
    Bytes c;
    c.reserve(12 + len);
    c.addU32BE(cast(uint) len);
    c.add(payload.data, payload.len);
    c.addU32BE(crc32(payload.data, payload.len));
    return c;
}

private Bytes sigOnly()
{
    Bytes b;
    static const(ubyte)[] sig = [0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'];
    b.add(sig.ptr, 8);
    return b;
}

private Bytes pngWithHeader(uint w, uint h, uint depth, uint colorType, uint interlace)
{
    Bytes b = sigOnly();
    ubyte[13] ihdr;
    putBE32(ihdr.ptr, w);
    putBE32(ihdr.ptr + 4, h);
    ihdr[8] = cast(ubyte) depth;
    ihdr[9] = cast(ubyte) colorType;
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = cast(ubyte) interlace;
    Bytes c = makeChunk("IHDR", ihdr.ptr, 13);
    b.add(c.data, c.len);
    Bytes ie = makeChunk("IEND", null, 0);
    b.add(ie.data, ie.len);
    return b;
}

private Bytes pngRaw(uint w, uint h, uint depth, uint colorType,
    const(ubyte)* trnsData, size_t trnsLen,
    const(ubyte)* plteData, size_t plteLen,
    const(ubyte)* raw, size_t rawLen, bool withIend)
{
    Bytes b = sigOnly();
    ubyte[13] ihdr;
    putBE32(ihdr.ptr, w);
    putBE32(ihdr.ptr + 4, h);
    ihdr[8] = cast(ubyte) depth;
    ihdr[9] = cast(ubyte) colorType;
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;
    Bytes c = makeChunk("IHDR", ihdr.ptr, 13);
    b.add(c.data, c.len);
    if (plteLen)
    {
        Bytes pc = makeChunk("PLTE", plteData, plteLen);
        b.add(pc.data, pc.len);
    }
    if (trnsLen)
    {
        Bytes tc = makeChunk("tRNS", trnsData, trnsLen);
        b.add(tc.data, tc.len);
    }
    Bytes idat = zlibStore(raw, rawLen);
    Bytes ic = makeChunk("IDAT", idat.data, idat.len);
    b.add(ic.data, ic.len);
    if (withIend)
    {
        Bytes ie = makeChunk("IEND", null, 0);
        b.add(ie.data, ie.len);
    }
    return b;
}

private Bytes pngSplitIdat(uint w, uint h, const(ubyte)* rgba, bool interrupt = false)
{
    Bytes b = sigOnly();
    ubyte[13] ihdr;
    putBE32(ihdr.ptr, w);
    putBE32(ihdr.ptr + 4, h);
    ihdr[8] = 8;
    ihdr[9] = 6;
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;
    Bytes c = makeChunk("IHDR", ihdr.ptr, 13);
    b.add(c.data, c.len);
    size_t stride = cast(size_t) w * 4;
    Bytes raw;
    raw.reserve((stride + 1) * h);
    for (uint y = 0; y < h; ++y)
    {
        raw.add(0);
        raw.add(rgba + cast(size_t) y * stride, stride);
    }
    Bytes idat = zlibStore(raw.data, raw.len);
    size_t half = idat.len / 2;
    Bytes c1 = makeChunk("IDAT", idat.data, half);
    b.add(c1.data, c1.len);
    if (interrupt)
    {
        Bytes gap = makeChunk("vpAg", null, 0);
        b.add(gap.data, gap.len);
    }
    Bytes c2 = makeChunk("IDAT", idat.data + half, idat.len - half);
    b.add(c2.data, c2.len);
    Bytes ie = makeChunk("IEND", null, 0);
    b.add(ie.data, ie.len);
    return b;
}

private bool rejectsInsertedChunk(Bytes source, size_t offset, Bytes chunk)
{
    Bytes modified;
    modified.add(source.data, offset);
    modified.add(chunk.data, chunk.len);
    modified.add(source.data + offset, source.len - offset);
    PngImage image;
    string error;
    return !pngDecode(modified.data, modified.len, &image, &error);
}

extern (C) int main()
{
    ubyte[16] rgba = [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 10, 20, 30, 40];
    Bytes png = pngEncode(2, 2, rgba.ptr);
    check("encoded nonempty", png.len > 0);

    uint w = 0, h = 0;
    check("pngInfo", pngInfo(png.data, png.len, &w, &h) && w == 2 && h == 2);

    PngImage img;
    string err;
    check("decode ok", pngDecode(png.data, png.len, &img, &err));
    check("decoded dims", img.w == 2 && img.h == 2 && img.rgbaLen == 16);
    check("decoded pixels", img.rgbaLen == 16 && memcmp(img.rgba, rgba.ptr, 16) == 0);
    free(img.rgba);

    ubyte[4] rgba1 = [7, 8, 9, 10];
    Bytes png1 = pngEncode(1, 1, rgba1.ptr);
    PngImage img1;
    check("1x1 decode ok", pngDecode(png1.data, png1.len, &img1, &err));
    check("1x1 pixels", img1.rgbaLen == 4 && memcmp(img1.rgba, rgba1.ptr, 4) == 0);
    free(img1.rgba);

    ubyte[8] black2x1 = [0, 0, 0, 255, 0, 0, 0, 255];
    Bytes big2x1 = pngEncode(2, 1, black2x1.ptr);
    ubyte[4] black1x1 = [0, 0, 0, 255];
    Bytes small1x1 = pngEncode(1, 1, black1x1.ptr);

    Bytes twoHeader;
    twoHeader.reserve(33 + small1x1.len - 8);
    twoHeader.add(big2x1.data, 33);
    twoHeader.add(small1x1.data + 8, small1x1.len - 8);
    PngImage imgDup;
    Bytes interrupted = pngSplitIdat(1, 1, black1x1.ptr, true);
    check("reject nonconsecutive IDAT", !pngDecode(interrupted.data, interrupted.len, &imgDup, &err)
        && err == "nonconsecutive IDAT");
    check("duplicate IHDR rejected", !pngDecode(twoHeader.data, twoHeader.len, &imgDup, &err)
        && err == "duplicate IHDR");

    uint bigW = 0, bigH = 0;
    check("pngInfo reports 2x1 header", pngInfo(big2x1.data, big2x1.len, &bigW, &bigH)
        && bigW == 2 && bigH == 1);
    PngImage imgBig2x1;
    check("decoded dims match pngInfo",
        pngDecode(big2x1.data, big2x1.len, &imgBig2x1, &err)
        && imgBig2x1.w == bigW && imgBig2x1.h == bigH
        && imgBig2x1.rgbaLen == 8);
    free(imgBig2x1.rgba);

    Bytes badSig = sigOnly();
    badSig.data[0] = 0x00;
    PngImage img2;
    check("bad signature", !pngDecode(badSig.data, badSig.len, &img2, &err)
        && err == "not a PNG");

    Bytes gray = pngWithHeader(2, 2, 8, 1, 0);
    check("grayscale rejected", !pngDecode(gray.data, gray.len, &img2, &err)
        && err == "unsupported color type");

    Bytes c5 = pngWithHeader(2, 2, 8, 5, 0);
    check("color type 5 rejected", !pngDecode(c5.data, c5.len, &img2, &err)
        && err == "unsupported color type");

    Bytes c7 = pngWithHeader(2, 2, 8, 7, 0);
    check("color type 7 rejected", !pngDecode(c7.data, c7.len, &img2, &err)
        && err == "unsupported color type");

    Bytes noIhdr = sigOnly();
    Bytes ie = makeChunk("IEND", null, 0);
    noIhdr.add(ie.data, ie.len);
    check("missing IHDR", !pngDecode(noIhdr.data, noIhdr.len, &img2, &err)
        && err == "missing IHDR");

    Bytes corrupt = png;
    corrupt.data[30] ^= 0xFF;
    check("CRC mismatch", !pngDecode(corrupt.data, corrupt.len, &img2, &err)
        && err == "chunk CRC mismatch");

    Bytes trunc = sigOnly();
    Bytes hdr;
    hdr.reserve(12);
    hdr.addU32BE(100);
    hdr.add(cast(const(ubyte)*) "IHDR".ptr, 4);
    hdr.add(cast(const(ubyte)*) "abcd".ptr, 4);
    trunc.add(hdr.data, hdr.len);
    check("truncated chunk", !pngDecode(trunc.data, trunc.len, &img2, &err)
        && err == "truncated chunk");

    Bytes tiny;
    check("too short", !pngDecode(tiny.data, 0, &img2, &err) && err == "not a PNG");

    uint iw = 0, ih = 0;
    check("pngInfo bad signature", !pngInfo(badSig.data, badSig.len, &iw, &ih));
    check("pngInfo too short", !pngInfo(tiny.data, 0, &iw, &ih));
    check("pngInfo missing IHDR", !pngInfo(noIhdr.data, noIhdr.len, &iw, &ih));

    Bytes zero = pngWithHeader(0, 2, 8, 6, 0);
    check("zero width rejected", !pngDecode(zero.data, zero.len, &img2, &err)
        && err == "bad image size");

    Bytes interlaced = pngWithHeader(2, 2, 8, 6, 1);
    check("interlaced rejected", !pngDecode(interlaced.data, interlaced.len, &img2, &err)
        && err == "interlaced PNG is not supported");

    Bytes badComp = sigOnly();
    ubyte[13] ihdr2;
    putBE32(ihdr2.ptr, 2);
    putBE32(ihdr2.ptr + 4, 2);
    ihdr2[8] = 8;
    ihdr2[9] = 6;
    ihdr2[10] = 1;
    ihdr2[11] = 0;
    ihdr2[12] = 0;
    Bytes bc = makeChunk("IHDR", ihdr2.ptr, 13);
    badComp.add(bc.data, bc.len);
    Bytes ie2 = makeChunk("IEND", null, 0);
    badComp.add(ie2.data, ie2.len);
    check("bad compression method", !pngDecode(badComp.data, badComp.len, &img2, &err)
        && err == "bad compression method");

    ubyte[10] subRaw = [1, 9, 2, 3, 255, 0, 4, 5, 6, 255];
    Bytes subPng = pngRaw(1, 2, 8, 6, null, 0, null, 0, subRaw.ptr, 10, true);
    PngImage imgF;
    check("repro: sub filter on first row", pngDecode(subPng.data, subPng.len, &imgF, &err));
    ubyte[8] subWant = [9, 2, 3, 255, 4, 5, 6, 255];
    check("repro: sub filter pixels",
        imgF.rgbaLen == 8 && memcmp(imgF.rgba, subWant.ptr, 8) == 0);
    free(imgF.rgba);

    ubyte[10] upRaw = [2, 1, 2, 3, 255, 0, 4, 5, 6, 255];
    Bytes upPng = pngRaw(1, 2, 8, 6, null, 0, null, 0, upRaw.ptr, 10, true);
    PngImage imgU;
    check("repro: up filter on first row", pngDecode(upPng.data, upPng.len, &imgU, &err));
    ubyte[8] upWant = [1, 2, 3, 255, 4, 5, 6, 255];
    check("repro: up filter pixels",
        imgU.rgbaLen == 8 && memcmp(imgU.rgba, upWant.ptr, 8) == 0);
    free(imgU.rgba);

    ubyte[45] mixedRaw = [
        0, 10, 20, 30, 255, 40, 50, 60, 255,
        1, 1, 1, 1, 1, 1, 1, 1, 1,
        2, 0, 0, 0, 0, 0, 0, 0, 0,
        3, 0, 0, 0, 0, 0, 0, 0, 0,
        4, 0, 0, 0, 0, 0, 0, 0, 0];
    Bytes mixedPng = pngRaw(2, 5, 8, 6, null, 0, null, 0, mixedRaw.ptr, 45, true);
    PngImage imgM;
    check("mixed filters decode", pngDecode(mixedPng.data, mixedPng.len, &imgM, &err));
    ubyte[40] mixedWant = [
        10, 20, 30, 255, 40, 50, 60, 255,
        1, 1, 1, 1, 2, 2, 2, 2,
        1, 1, 1, 1, 2, 2, 2, 2,
        0, 0, 0, 0, 1, 1, 1, 1,
        0, 0, 0, 0, 1, 1, 1, 1];
    check("mixed filter pixels",
        imgM.rgbaLen == 40 && memcmp(imgM.rgba, mixedWant.ptr, 40) == 0);
    free(imgM.rgba);

    ubyte[5] noIendRaw = [0, 7, 8, 9, 10];
    Bytes noIendPng = pngRaw(1, 1, 8, 6, null, 0, null, 0, noIendRaw.ptr, 5, false);
    check("missing IEND rejected", !pngDecode(noIendPng.data, noIendPng.len, &img2, &err)
        && err == "missing IEND");

    ubyte[6] pal = [255, 0, 0, 0, 255, 0];
    ubyte[2] palRowOk = [0, 0];
    Bytes palOk = pngRaw(1, 1, 8, 3, null, 0, pal.ptr, 6, palRowOk.ptr, 2, true);
    PngImage imgP;
    check("palette decode", pngDecode(palOk.data, palOk.len, &imgP, &err));
    check("palette pixels", imgP.rgbaLen == 4
        && imgP.rgba[0] == 255 && imgP.rgba[1] == 0
        && imgP.rgba[2] == 0 && imgP.rgba[3] == 255);
    free(imgP.rgba);

    ubyte[2] palRowBad = [0, 2];
    Bytes palBad = pngRaw(1, 1, 8, 3, null, 0, pal.ptr, 6, palRowBad.ptr, 2, true);
    check("palette index out of range rejected",
        !pngDecode(palBad.data, palBad.len, &img2, &err)
        && err == "palette index out of range");

    ubyte[2] palTrns = [10, 200];
    ubyte[2] palTrnsRow = [0, 1];
    Bytes palTrnsPng = pngRaw(1, 1, 8, 3, palTrns.ptr, 2, pal.ptr, 6, palTrnsRow.ptr, 2, true);
    PngImage imgPT;
    Bytes paletteChunk = makeChunk("PLTE", pal.ptr, pal.length);
    Bytes alphaChunk = makeChunk("tRNS", palTrns.ptr, 1);
    check("reject duplicate palette", rejectsInsertedChunk(palOk, 33, paletteChunk));
    check("reject late palette", rejectsInsertedChunk(png, png.len - 12, paletteChunk));
    check("reject transparency before palette", rejectsInsertedChunk(palOk, 33, alphaChunk));
    check("reject transparency after data", rejectsInsertedChunk(palOk, palOk.len - 12, alphaChunk));
    check("reject transparency on RGBA", rejectsInsertedChunk(png, 33, alphaChunk));
    Bytes oneAlpha = pngRaw(1, 1, 8, 3, palTrns.ptr, 1, pal.ptr, 6, palRowOk.ptr, 2, true);
    check("reject duplicate transparency", rejectsInsertedChunk(oneAlpha, 33 + paletteChunk.len, alphaChunk));
    check("palette tRNS decode", pngDecode(palTrnsPng.data, palTrnsPng.len, &imgPT, &err));
    check("palette tRNS alpha", imgPT.rgbaLen == 4
        && imgPT.rgba[0] == 0 && imgPT.rgba[1] == 255
        && imgPT.rgba[2] == 0 && imgPT.rgba[3] == 200);
    free(imgPT.rgba);

    ubyte[2] grayTrns = [0, 100];
    ubyte[3] grayRow = [0, 100, 200];
    Bytes grayTrnsPng = pngRaw(2, 1, 8, 0, grayTrns.ptr, 2, null, 0, grayRow.ptr, 3, true);
    PngImage imgG;
    check("gray tRNS decode", pngDecode(grayTrnsPng.data, grayTrnsPng.len, &imgG, &err));
    check("gray tRNS pixels", imgG.rgbaLen == 8
        && imgG.rgba[0] == 100 && imgG.rgba[1] == 100
        && imgG.rgba[2] == 100 && imgG.rgba[3] == 0
        && imgG.rgba[4] == 200 && imgG.rgba[5] == 200
        && imgG.rgba[6] == 200 && imgG.rgba[7] == 255);
    free(imgG.rgba);

    ubyte[1] grayTrnsBad = [5];
    ubyte[2] grayBadRow = [0, 100];
    Bytes grayTrnsBadPng = pngRaw(1, 1, 8, 0, grayTrnsBad.ptr, 1, null, 0, grayBadRow.ptr, 2, true);
    check("bad gray tRNS length rejected",
        !pngDecode(grayTrnsBadPng.data, grayTrnsBadPng.len, &img2, &err)
        && err == "bad tRNS");

    ubyte[6] rgbTrns = [0, 50, 0, 100, 0, 200];
    ubyte[7] rgbRow = [0, 50, 100, 200, 51, 100, 200];
    Bytes rgbTrnsPng = pngRaw(2, 1, 8, 2, rgbTrns.ptr, 6, null, 0, rgbRow.ptr, 7, true);
    PngImage imgC;
    check("rgb tRNS decode", pngDecode(rgbTrnsPng.data, rgbTrnsPng.len, &imgC, &err));
    check("rgb tRNS pixels", imgC.rgbaLen == 8
        && imgC.rgba[0] == 50 && imgC.rgba[1] == 100
        && imgC.rgba[2] == 200 && imgC.rgba[3] == 0
        && imgC.rgba[4] == 51 && imgC.rgba[5] == 100
        && imgC.rgba[6] == 200 && imgC.rgba[7] == 255);
    free(imgC.rgba);

    ubyte[2] gray16Trns = [1, 0];
    ubyte[5] gray16Row = [0, 1, 0, 1, 1];
    Bytes gray16Png = pngRaw(2, 1, 16, 0, gray16Trns.ptr, 2, null, 0, gray16Row.ptr, 5, true);
    PngImage imgG16;
    check("16-bit gray tRNS decode", pngDecode(gray16Png.data, gray16Png.len, &imgG16, &err));
    check("16-bit gray tRNS pixels", imgG16.rgbaLen == 8
        && imgG16.rgba[0] == 1 && imgG16.rgba[1] == 1
        && imgG16.rgba[2] == 1 && imgG16.rgba[3] == 0
        && imgG16.rgba[4] == 1 && imgG16.rgba[7] == 255);
    free(imgG16.rgba);

    ubyte[2] gray4Trns = [0, 5];
    ubyte[2] gray4Row = [0, 0x5A];
    Bytes gray4Png = pngRaw(2, 1, 4, 0, gray4Trns.ptr, 2, null, 0, gray4Row.ptr, 2, true);
    PngImage imgG4;
    check("4-bit gray tRNS decode", pngDecode(gray4Png.data, gray4Png.len, &imgG4, &err));
    check("4-bit gray tRNS pixels", imgG4.rgbaLen == 8
        && imgG4.rgba[0] == 85 && imgG4.rgba[1] == 85
        && imgG4.rgba[2] == 85 && imgG4.rgba[3] == 0
        && imgG4.rgba[4] == 170 && imgG4.rgba[7] == 255);
    free(imgG4.rgba);

    PngSizes sizes;
    check("huge gray image rejected by budget", !pngDecodeSizes(32768, 32768, 1, 1, &sizes));
    check("1x2 RGBA8 sizes", pngDecodeSizes(1, 2, 4, 8, &sizes)
        && sizes.bytesPerLine == 5 && sizes.rawLen == 10 && sizes.rgbaLen == 8);
    check("2x2 RGBA8 sizes", pngDecodeSizes(2, 2, 4, 8, &sizes)
        && sizes.bytesPerLine == 9 && sizes.rawLen == 18 && sizes.rgbaLen == 16);
    check("rgba length overflow rejected", !pngDecodeSizes(0xFFFFFFFF, 0xFFFFFFFF, 4, 8, &sizes));
    check("raw length overflow rejected", !pngDecodeSizes(0x10000000, 0x10000000, 255, 255, &sizes));

    Bytes inter2 = pngEncode(1, 1, rgba1.ptr);
    inter2.data[28] = 2;
    putBE32(inter2.data + 29, crc32(inter2.data + 12, 17));
    PngImage imgI2;
    check("interlace 2 rejected", !pngDecode(inter2.data, inter2.len, &imgI2, &err)
        && err == "invalid interlace method");

    Bytes inter255 = pngEncode(1, 1, rgba1.ptr);
    inter255.data[28] = 255;
    putBE32(inter255.data + 29, crc32(inter255.data + 12, 17));
    PngImage imgI255;
    check("interlace 255 rejected", !pngDecode(inter255.data, inter255.len, &imgI255, &err)
        && err == "invalid interlace method");

    Bytes inter0 = pngEncode(1, 1, rgba1.ptr);
    inter0.data[28] = 0;
    putBE32(inter0.data + 29, crc32(inter0.data + 12, 17));
    PngImage imgI0;
    check("interlace 0 decodes", pngDecode(inter0.data, inter0.len, &imgI0, &err)
        && imgI0.rgbaLen == 4 && memcmp(imgI0.rgba, rgba1.ptr, 4) == 0);
    free(imgI0.rgba);

    ubyte[4] reproPixel = [1, 2, 3, 255];
    Bytes reproBase = pngEncode(1, 1, reproPixel.ptr);
    PngImage imgReproOrig;
    check("original 1x1 RGBA decodes", pngDecode(reproBase.data, reproBase.len, &imgReproOrig, &err)
        && imgReproOrig.rgbaLen == 4 && memcmp(imgReproOrig.rgba, reproPixel.ptr, 4) == 0);
    free(imgReproOrig.rgba);

    Bytes reproBad;
    reproBad.reserve(reproBase.len);
    reproBad.add(reproBase.data, reproBase.len);
    putBE32(reproBad.data + 16, 2);
    reproBad.data[24] = 4;
    putBE32(reproBad.data + 29, crc32(reproBad.data + 12, 17));
    PngImage imgRepro;
    check("2x1 RGBA depth 4 rejected", !pngDecode(reproBad.data, reproBad.len, &imgRepro, &err)
        && err == "unsupported bit depth");

    Bytes rgbD1 = pngWithHeader(2, 2, 1, 2, 0);
    check("RGB depth 1 rejected", !pngDecode(rgbD1.data, rgbD1.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes rgbD2 = pngWithHeader(2, 2, 2, 2, 0);
    check("RGB depth 2 rejected", !pngDecode(rgbD2.data, rgbD2.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes rgbD4 = pngWithHeader(2, 2, 4, 2, 0);
    check("RGB depth 4 rejected", !pngDecode(rgbD4.data, rgbD4.len, &img2, &err)
        && err == "unsupported bit depth");

    Bytes gaD1 = pngWithHeader(2, 2, 1, 4, 0);
    check("gray+alpha depth 1 rejected", !pngDecode(gaD1.data, gaD1.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes gaD2 = pngWithHeader(2, 2, 2, 4, 0);
    check("gray+alpha depth 2 rejected", !pngDecode(gaD2.data, gaD2.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes gaD4 = pngWithHeader(2, 2, 4, 4, 0);
    check("gray+alpha depth 4 rejected", !pngDecode(gaD4.data, gaD4.len, &img2, &err)
        && err == "unsupported bit depth");

    Bytes rgbaD1 = pngWithHeader(2, 2, 1, 6, 0);
    check("RGBA depth 1 rejected", !pngDecode(rgbaD1.data, rgbaD1.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes rgbaD2 = pngWithHeader(2, 2, 2, 6, 0);
    check("RGBA depth 2 rejected", !pngDecode(rgbaD2.data, rgbaD2.len, &img2, &err)
        && err == "unsupported bit depth");
    Bytes rgbaD4 = pngWithHeader(2, 2, 4, 6, 0);
    check("RGBA depth 4 rejected", !pngDecode(rgbaD4.data, rgbaD4.len, &img2, &err)
        && err == "unsupported bit depth");

    Bytes palD16 = pngWithHeader(1, 1, 16, 3, 0);
    check("palette depth 16 rejected", !pngDecode(palD16.data, palD16.len, &img2, &err)
        && err == "unsupported palette depth");

    ubyte[2] packedGray4Row = [0, 0x19];
    Bytes packedGray4Png = pngRaw(2, 1, 4, 0, null, 0, null, 0, packedGray4Row.ptr, 2, true);
    PngImage imgG4d;
    check("4-bit gray decodes", pngDecode(packedGray4Png.data, packedGray4Png.len, &imgG4d, &err));
    check("4-bit gray pixels", imgG4d.rgbaLen == 8
        && imgG4d.rgba[0] == 17 && imgG4d.rgba[1] == 17
        && imgG4d.rgba[2] == 17 && imgG4d.rgba[3] == 255
        && imgG4d.rgba[4] == 153 && imgG4d.rgba[5] == 153
        && imgG4d.rgba[6] == 153 && imgG4d.rgba[7] == 255);
    free(imgG4d.rgba);

    ubyte[2] gray2Row = [0, 0xD0];
    Bytes gray2Png = pngRaw(2, 1, 2, 0, null, 0, null, 0, gray2Row.ptr, 2, true);
    PngImage imgG2d;
    check("2-bit gray decodes", pngDecode(gray2Png.data, gray2Png.len, &imgG2d, &err));
    check("2-bit gray pixels", imgG2d.rgbaLen == 8
        && imgG2d.rgba[0] == 255 && imgG2d.rgba[1] == 255
        && imgG2d.rgba[2] == 255 && imgG2d.rgba[3] == 255
        && imgG2d.rgba[4] == 85 && imgG2d.rgba[5] == 85
        && imgG2d.rgba[6] == 85 && imgG2d.rgba[7] == 255);
    free(imgG2d.rgba);

    ubyte[12] pal4 = [255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 0];
    ubyte[2] palRow2 = [0, 0xB0];
    Bytes pal2Png = pngRaw(2, 1, 2, 3, null, 0, pal4.ptr, 12, palRow2.ptr, 2, true);
    PngImage imgPal2;
    check("2-bit indexed decodes", pngDecode(pal2Png.data, pal2Png.len, &imgPal2, &err));
    check("2-bit indexed pixels", imgPal2.rgbaLen == 8
        && imgPal2.rgba[0] == 0 && imgPal2.rgba[1] == 0
        && imgPal2.rgba[2] == 255 && imgPal2.rgba[3] == 255
        && imgPal2.rgba[4] == 255 && imgPal2.rgba[5] == 255
        && imgPal2.rgba[6] == 0 && imgPal2.rgba[7] == 255);
    free(imgPal2.rgba);

    ubyte[2] palRow4 = [0, 0x23];
    Bytes pal4Png = pngRaw(2, 1, 4, 3, null, 0, pal4.ptr, 12, palRow4.ptr, 2, true);
    PngImage imgPal4;
    check("4-bit indexed decodes", pngDecode(pal4Png.data, pal4Png.len, &imgPal4, &err));
    check("4-bit indexed pixels", imgPal4.rgbaLen == 8
        && imgPal4.rgba[0] == 0 && imgPal4.rgba[1] == 0
        && imgPal4.rgba[2] == 255 && imgPal4.rgba[3] == 255
        && imgPal4.rgba[4] == 255 && imgPal4.rgba[5] == 255
        && imgPal4.rgba[6] == 0 && imgPal4.rgba[7] == 255);
    free(imgPal4.rgba);

    ubyte[7] rgb16Row = [0, 1, 0, 2, 0, 3, 0];
    Bytes rgb16Png = pngRaw(1, 1, 16, 2, null, 0, null, 0, rgb16Row.ptr, 7, true);
    PngImage imgRgb16;
    check("16-bit RGB decodes", pngDecode(rgb16Png.data, rgb16Png.len, &imgRgb16, &err));
    check("16-bit RGB pixels", imgRgb16.rgbaLen == 4
        && imgRgb16.rgba[0] == 1 && imgRgb16.rgba[1] == 2
        && imgRgb16.rgba[2] == 3 && imgRgb16.rgba[3] == 255);
    free(imgRgb16.rgba);

    Bytes abcCritical = makeChunk("ABCD", null, 0);
    Bytes critInsert;
    critInsert.reserve(reproBase.len + abcCritical.len);
    critInsert.add(reproBase.data, 33);
    critInsert.add(abcCritical.data, abcCritical.len);
    critInsert.add(reproBase.data + 33, reproBase.len - 33);
    PngImage imgCrit;
    check("unknown critical chunk rejected",
        !pngDecode(critInsert.data, critInsert.len, &imgCrit, &err)
        && err == "unsupported critical chunk");

    Bytes abcAncillary = makeChunk("aBCD", null, 0);
    Bytes ancInsert;
    ancInsert.reserve(reproBase.len + abcAncillary.len);
    ancInsert.add(reproBase.data, 33);
    ancInsert.add(abcAncillary.data, abcAncillary.len);
    ancInsert.add(reproBase.data + 33, reproBase.len - 33);
    PngImage imgAnc;
    check("unknown ancillary chunk skipped",
        pngDecode(ancInsert.data, ancInsert.len, &imgAnc, &err)
        && imgAnc.rgbaLen == 4 && memcmp(imgAnc.rgba, reproPixel.ptr, 4) == 0);
    free(imgAnc.rgba);

    ubyte[1] iendByte = [0x42];
    Bytes iendChunk = makeChunk("IEND", iendByte.ptr, 1);
    Bytes iendBad;
    iendBad.reserve(reproBase.len - 12 + iendChunk.len);
    iendBad.add(reproBase.data, reproBase.len - 12);
    iendBad.add(iendChunk.data, iendChunk.len);
    PngImage imgIendBad;
    check("nonempty IEND rejected", !pngDecode(iendBad.data, iendBad.len, &imgIendBad, &err)
        && err == "bad IEND");

    ubyte[4] splitPixel = [1, 2, 3, 255];
    Bytes splitPng = pngSplitIdat(1, 1, splitPixel.ptr);
    PngImage imgSplit;
    check("split IDAT decodes", pngDecode(splitPng.data, splitPng.len, &imgSplit, &err)
        && imgSplit.rgbaLen == 4 && memcmp(imgSplit.rgba, splitPixel.ptr, 4) == 0);
    free(imgSplit.rgba);

    ubyte[17] finalEmptyBlock = [
        0x78, 0x01,
        0x00, 0x01, 0x00, 0xFE, 0xFF, 0x41,
        0x01, 0x00, 0x00, 0xFF, 0xFF,
        0x00, 0x42, 0x00, 0x42
    ];
    ubyte[1] outA;
    size_t outLen = 0;
    check("inflate accepts empty final block after output is full",
        inflate(finalEmptyBlock.ptr, finalEmptyBlock.length, outA.ptr, 1, &outLen)
        && outLen == 1 && outA[0] == 'A');

    ubyte[12] missingFinalEmptyBlock = [
        0x78, 0x01,
        0x00, 0x01, 0x00, 0xFE, 0xFF, 0x41,
        0x00, 0x42, 0x00, 0x42
    ];
    outLen = 99;
    check("inflate rejects missing final empty block",
        !inflate(missingFinalEmptyBlock.ptr, missingFinalEmptyBlock.length, outA.ptr, 1, &outLen));

    ubyte[13] finalBlockExceedsCapacity = [
        0x78, 0x01,
        0x01, 0x02, 0x00, 0xFD, 0xFF, 0x41, 0x42,
        0x00, 0x83, 0x00, 0x83
    ];
    check("inflate rejects final block that exceeds output capacity",
        !inflate(finalBlockExceedsCapacity.ptr, finalBlockExceedsCapacity.length, outA.ptr, 1, &outLen));

    ubyte[27] dynamicBlock = [
        120, 156, 237, 193, 1, 13, 0, 0, 0, 194, 160, 247, 79, 109,
        15, 7, 20, 0, 0, 0, 208, 185, 1, 16, 0, 0, 1
    ];
    ubyte[4096] expanded;
    check("inflate handles 18 dynamic code length entries",
        inflate(dynamicBlock.ptr, dynamicBlock.length, expanded.ptr, expanded.length, &outLen)
        && outLen == expanded.length);
    return report("png_test");
}
