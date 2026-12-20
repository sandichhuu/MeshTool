auto firstEvens(R)(R source, size_t n)
{
    import std.algorithm.iteration : filter;
    import std.range : take;
    return source.filter!(x => x % 2 == 0).take(n);
}

unittest
{
    import std.range : iota, repeat;
    import std.algorithm.comparison : equal;
    assert(firstEvens(iota(1, 9), 2).equal([2, 4]));
    assert(firstEvens([1, 3], 1).empty);
    assert(firstEvens(repeat(2), 3).equal([2, 2, 2]));
}
