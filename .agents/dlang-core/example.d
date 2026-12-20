int[] sortedCopy(const(int)[] input) @safe
{
    import std.algorithm.sorting : sort;
    auto result = input.dup;
    result.sort();
    return result;
}

unittest
{
    int[] a = [3, 1, 1];
    assert(sortedCopy(a) == [1, 1, 3]);
    assert(a == [3, 1, 1]);
    assert(sortedCopy(null).length == 0);
}
