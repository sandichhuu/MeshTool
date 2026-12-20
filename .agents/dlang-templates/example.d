import std.traits : isIntegral;

T smaller(T)(T a, T b) if (isIntegral!T)
{
    return a < b ? a : b;
}

enum limit = smaller(7, 3);
static assert(limit == 3);
static assert(!__traits(compiles, smaller(1.5, 2.5)));

unittest
{
    long x = -4;
    assert(smaller(x, 0L) == x);
}
