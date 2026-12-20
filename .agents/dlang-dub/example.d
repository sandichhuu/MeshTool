int parsePort(string value)
{
    import std.conv : to;
    import std.exception : enforce;
    auto port = value.to!int;
    enforce(port >= 1 && port <= 65535, "Invalid port");
    return port;
}

unittest
{
    import std.exception : assertThrown;
    assert(parsePort("65535") == 65535);
    assertThrown!Exception(parsePort("65536"));
    assertThrown!Exception(parsePort("abc"));
}
