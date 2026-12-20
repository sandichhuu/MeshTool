bool writePair(scope ubyte[] dest, ubyte a, ubyte b)
    @safe @nogc nothrow
{
    if (dest.length < 2) return false;
    dest[0] = a;
    dest[1] = b;
    return true;
}

@safe @nogc nothrow unittest
{
    ubyte[2] data;
    assert(!writePair(data[0 .. 1], 1, 2));
    assert(data[0] == 0);
    assert(writePair(data[], 1, 2));
    assert(data[1] == 2);
}
